--!strict
--[[
	run_tests.luau
	Standalone Luau VM test suite for Hablox v1 (Milestones 1 & 2).
	Executes pure-Luau shared and server modules directly via `.tools/bin/luau`.
]]

local TestHarness = require("./TestHarness")

local Constants = require("../src/shared/Config/Constants")
local RoomModels = require("../src/shared/Config/RoomModels")
local IsoCoord = require("../src/shared/Isometric/IsoCoord")
local DepthSortEngine = require("../src/shared/Isometric/DepthSortEngine")
local HeightmapParser = require("../src/shared/Room/HeightmapParser")
local RoomGeometry = require("../src/shared/Room/RoomGeometry")
local OccupancyGrid = require("../src/shared/Navigation/OccupancyGrid")
local Pathfinder = require("../src/shared/Navigation/Pathfinder")
local FigureCodec = require("../src/shared/Avatar/FigureCodec")
local AvatarAnimator = require("../src/shared/Avatar/AvatarAnimator")
local BadgeCatalog = require("../src/shared/Avatar/BadgeCatalog")
local ChatLogic = require("../src/shared/Social/ChatLogic")
local WindowLayoutLogic = require("../src/shared/UI/WindowLayoutLogic")
local PacketSchemas = require("../src/shared/Net/PacketSchemas")

local RoomManager = require("../src/server/Room/RoomManager")
local ChatService = require("../src/server/Social/ChatService")

local t = TestHarness.new()

-- =========================================================================
-- 1. Isometric Coordinate Math & Picking (V7 Room Geometry Class.ls parity)
-- =========================================================================
t:suite("IsoCoord", function()
	t:test("gridToStage matches exact V7 64x32 projection", function()
		local x0, y0 = IsoCoord.gridToStage(0, 0, 0)
		t:assertEqual(x0, 0, "origin X")
		t:assertEqual(y0, 0, "origin Y")

		local x1, y1 = IsoCoord.gridToStage(1, 0, 0)
		t:assertEqual(x1, 32, "(1,0,0) X")
		t:assertEqual(y1, 16, "(1,0,0) Y")

		local x2, y2 = IsoCoord.gridToStage(0, 1, 0)
		t:assertEqual(x2, -32, "(0,1,0) X")
		t:assertEqual(y2, 16, "(0,1,0) Y")

		local x3, y3 = IsoCoord.gridToStage(2, 3, 2)
		t:assertEqual(x3, -32, "(2,3,2) X")
		t:assertEqual(y3, 5 * 16 - 2 * 32, "(2,3,2) Y with height=2")
	end)

	t:test("stageToTilePlane round-trips across tile centers and interior points", function()
		for gx = 0, 12 do
			for gy = 0, 12 do
				local cx, cy = IsoCoord.gridToStage(gx, gy, 0)
				local rx, ry = IsoCoord.stageToTilePlane(cx, cy, 0)
				t:assertEqual(rx, gx, "center X round-trip")
				t:assertEqual(ry, gy, "center Y round-trip")

				local rx2, ry2 = IsoCoord.stageToTilePlane(cx + 12, cy + 4, 0)
				t:assertEqual(rx2, gx, "offset X inside diamond")
				t:assertEqual(ry2, gy, "offset Y inside diamond")
			end
		end
	end)

	t:test("pickTile accurately resolves multi-elevation model_d stairs", function()
		local modelD = RoomModels.get("model_d")
		assert(modelD ~= nil, "model_d exists")
		local parsed = HeightmapParser.parse(modelD.heightmap)
		local query = function(x: number, y: number): number?
			return parsed:getHeight(x, y)
		end

		local wxHigh, wyHigh = IsoCoord.gridToStage(2, 2, 2)
		local pxHigh, pyHigh = IsoCoord.pickTile(wxHigh, wyHigh, parsed.distinctHeightsDesc, query)
		t:assertEqual(pxHigh, 2, "high tile X")
		t:assertEqual(pyHigh, 2, "high tile Y")

		local wxLow, wyLow = IsoCoord.gridToStage(7, 7, 0)
		local pxLow, pyLow = IsoCoord.pickTile(wxLow, wyLow, parsed.distinctHeightsDesc, query)
		t:assertEqual(pxLow, 7, "low tile X")
		t:assertEqual(pyLow, 7, "low tile Y")
	end)

	t:test("getMirroredDirection matches V7 pFlipList = [0,1,2,3,2,1,0,7]", function()
		local expectedSprite = { [0] = 0, [1] = 1, [2] = 2, [3] = 3, [4] = 2, [5] = 1, [6] = 0, [7] = 7 }
		local expectedFlip = { [0] = false, [1] = false, [2] = false, [3] = false, [4] = true, [5] = true, [6] = true, [7] = false }
		for dir = 0, 7 do
			local spriteDir, flipX = IsoCoord.getMirroredDirection(dir)
			t:assertEqual(spriteDir, expectedSprite[dir], "spriteDir for " .. tostring(dir))
			t:assertEqual(flipX, expectedFlip[dir], "flipX for " .. tostring(dir))
		end
	end)
end)

-- =========================================================================
-- 2. Heightmap Parser & ALL Room Models (Guest + Public Spaces)
-- =========================================================================
t:suite("HeightmapParser & RoomModels", function()
	t:test("parses V7 characters ('x', 'y', '0'-'9', 'A'-'H') accurately", function()
		local parsed = HeightmapParser.parse("xxy\r012\rABC")
		t:assertEqual(parsed.width, 3, "width")
		t:assertEqual(parsed.height, 3, "height")

		t:assertTrue(parsed:isVoid(0, 0), "x is void")
		t:assertTrue(not parsed:isVoid(2, 0), "y not void")
		t:assertTrue(not parsed:isPlaceable(2, 0), "y unplaceable")
		t:assertEqual(parsed:getHeight(2, 0), 0, "y height 0")

		t:assertTrue(parsed:isPlaceable(2, 1), "2 placeable")
		t:assertEqual(parsed:getHeight(2, 1), 2, "2 height 2")

		t:assertTrue(not parsed:isPlaceable(2, 2), "C unplaceable")
		t:assertEqual(parsed:getHeight(2, 2), 2, "C height 2")
	end)

	t:test("ALL 7 models (guest + public) have valid doorways and walkable interior entry", function()
		t:assertEqual(#RoomModels.OrderedIds, 7, "4 guest + 3 public models")
		for _, modelId in RoomModels.OrderedIds do
			local model = RoomModels.get(modelId)
			assert(model ~= nil, "model " .. modelId)
			local parsed = HeightmapParser.parse(model.heightmap)
			t:assertTrue(not parsed:isVoid(model.doorX, model.doorY), modelId .. " door not void")
			t:assertEqual(parsed:getHeight(model.doorX, model.doorY), model.doorZ, modelId .. " door height matches doorZ")

			local occ = OccupancyGrid.new(parsed, model.doorX, model.doorY)
			local vec = IsoCoord.DIRECTION_VECTORS[model.doorDir]
			local stepX = model.doorX + vec.dx
			local stepY = model.doorY + vec.dy
			local path = Pathfinder.findPath(occ, model.doorX, model.doorY, stepX, stepY)
			t:assertNotNil(path, modelId .. " must allow walking out of doorway into room")
		end
	end)
end)

-- =========================================================================
-- 3. Room Geometry Generator
-- =========================================================================
t:suite("RoomGeometry", function()
	t:test("generates floor tiles, wall segments, door cutout, and stair drops", function()
		local modelD = RoomModels.get("model_d")
		assert(modelD ~= nil)
		local parsed = HeightmapParser.parse(modelD.heightmap)
		local geom = RoomGeometry.build(parsed, modelD.doorX, modelD.doorY)

		t:assertTrue(#geom.tiles > 40, "model_d has >40 floor tiles")
		t:assertTrue(#geom.walls > 10, "model_d has wall segments")

		local sawDoor = false
		for _, w in geom.walls do
			if w.isDoorCutout then
				sawDoor = true
				break
			end
		end
		t:assertTrue(sawDoor, "door cutout marked on wall")
	end)
end)

-- =========================================================================
-- 4. Depth Sorting Engine & Performance Benchmark
-- =========================================================================
t:suite("DepthSortEngine", function()
	t:test("sorts painter's order back-to-front with 3D AABB precedence", function()
		local sorter = DepthSortEngine.new()
		sorter:upsert({ id = "front", minX = 5, maxX = 6, minY = 5, maxY = 6, minZ = 0, maxZ = 1.8 })
		sorter:upsert({ id = "back", minX = 2, maxX = 3, minY = 2, maxY = 3, minZ = 0, maxZ = 1.8 })
		sorter:upsert({ id = "mid", minX = 3, maxX = 4, minY = 4, maxY = 5, minZ = 0, maxZ = 1.8 })
		local res = sorter:solve()

		t:assertEqual(res.orderedIds[1], "back", "back first")
		t:assertEqual(res.orderedIds[2], "mid", "mid second")
		t:assertEqual(res.orderedIds[3], "front", "front last")
		t:assertTrue(res.zIndexById["back"] < res.zIndexById["mid"], "monotone ZIndex 1<2")
		t:assertTrue(res.zIndexById["mid"] < res.zIndexById["front"], "monotone ZIndex 2<3")
	end)

	t:test("correctly orders multi-tile furniture vs avatar standing behind and in front", function()
		local s1 = DepthSortEngine.new()
		s1:upsert({ id = "sofa", minX = 4, maxX = 6, minY = 4, maxY = 5, minZ = 0, maxZ = 1 })
		s1:upsert({ id = "av_behind", minX = 4, maxX = 5, minY = 3, maxY = 4, minZ = 0, maxZ = 1.8 })
		local r1 = s1:solve()
		t:assertEqual(r1.orderedIds[1], "av_behind", "avatar behind sofa renders first")
		t:assertEqual(r1.orderedIds[2], "sofa", "sofa occludes avatar behind")

		local s2 = DepthSortEngine.new()
		s2:upsert({ id = "sofa", minX = 4, maxX = 6, minY = 4, maxY = 5, minZ = 0, maxZ = 1 })
		s2:upsert({ id = "av_front", minX = 5, maxX = 6, minY = 5, maxY = 6, minZ = 0, maxZ = 1.8 })
		local r2 = s2:solve()
		t:assertEqual(r2.orderedIds[1], "sofa", "sofa renders first")
		t:assertEqual(r2.orderedIds[2], "av_front", "avatar in front occludes sofa")
	end)

	t:test("150-entity depth-sort benchmark completes well under 20ms", function()
		local sorter = DepthSortEngine.new()
		for i = 1, 150 do
			local x = (i * 7) % 16
			local y = (i * 11) % 16
			local z = (i % 3) * 0.5
			local w = if i % 5 == 0 then 2 else 1
			sorter:upsert({
				id = "e_" .. tostring(i),
				minX = x,
				maxX = x + w,
				minY = y,
				maxY = y + 1,
				minZ = z,
				maxZ = z + 1.2,
			})
		end
		local t0 = os.clock()
		local res = sorter:solve()
		local elapsedMs = (os.clock() - t0) * 1000
		t:assertEqual(#res.orderedIds, 150, "all 150 entities sorted")
		t:assertTrue(elapsedMs < 20.0, string.format("150-entity sort took %.3fms", elapsedMs))
		print(string.format("    [BENCH] DepthSortEngine 150 entities: %.3f ms", elapsedMs))
	end)
end)

-- =========================================================================
-- 5. OccupancyGrid & 8-Direction A* Pathfinder
-- =========================================================================
t:suite("Pathfinder", function()
	t:test("finds shortest 8-dir path and enforces strict diagonal corner blocking", function()
		local raw = table.concat({
			"00000",
			"00x00",
			"0x000",
			"00000",
			"00000",
		}, "\r")
		local parsed = HeightmapParser.parse(raw)
		local occ = OccupancyGrid.new(parsed, 0, 0)

		local path = Pathfinder.findPath(occ, 1, 1, 2, 2)
		assert(path ~= nil, "path exists around diagonal pinch")
		t:assertTrue(#path > 1, "cannot squeeze diagonally through (2,1) & (1,2) voids")
		t:assertEqual(path[#path].x, 2, "reaches goal X")
		t:assertEqual(path[#path].y, 2, "reaches goal Y")
	end)

	t:test("respects climbable step limit (<= 1.5) and blocks cliffs (> 1.5)", function()
		local parsed = HeightmapParser.parse("012\r004")
		local occ = OccupancyGrid.new(parsed, 0, 0)

		local okPath = Pathfinder.findPath(occ, 0, 0, 2, 0)
		assert(okPath ~= nil, "can climb 0 -> 1 -> 2 stairs")
		t:assertEqual(okPath[#okPath].z, 2, "final height 2")

		local blockedPath = Pathfinder.findPath(occ, 0, 0, 2, 1)
		t:assertNil(blockedPath, "cannot climb cliff 2 -> 4 (dz=2.0 > 1.5)")
	end)

	t:test("blocks walking through other avatars but permits stepping on doorway overlap", function()
		local parsed = HeightmapParser.parse("y00\r000\r000")
		local occ = OccupancyGrid.new(parsed, 0, 0)
		occ:addOccupant(1, 0, 99)
		occ:addOccupant(0, 0, 88)

		t:assertTrue(occ:isWalkable(0, 0, true, 77), "doorway allows multiple avatars")
		t:assertTrue(not occ:isWalkable(1, 0, true, 77), "occupied interior tile blocks other user")
		t:assertTrue(occ:isWalkable(1, 0, true, 99), "tile allows same user")
	end)
end)

-- =========================================================================
-- 6. V7 25-Digit Figure Codec
-- =========================================================================
t:suite("FigureCodec", function()
	t:test("round-trips authentic V7 25-digit figure strings and clamps pure white", function()
		local orig = "1004518001270642906121065"
		local decoded = FigureCodec.decode(orig)
		assert(decoded ~= nil, "decoded valid figure")
		t:assertEqual(decoded.hr.setId, 100, "hr set")
		t:assertEqual(decoded.hr.colorId, 45, "hr color")
		t:assertEqual(decoded.ch.setId, 210, "ch set")
		t:assertEqual(decoded.ch.colorId, 65, "ch color")

		local encoded = FigureCodec.encode(decoded)
		t:assertEqual(encoded, orig, "exact 25-digit round-trip")

		local r, g, b = FigureCodec.clampV7White(255, 255, 255)
		t:assertEqual(r, 238, "V7 #EEEEEE clamp R")
		t:assertEqual(g, 238, "V7 #EEEEEE clamp G")
		t:assertEqual(b, 238, "V7 #EEEEEE clamp B")
	end)
end)

-- =========================================================================
-- 7. M2 AvatarAnimator (V7 12 FPS State Machine & Layering)
-- =========================================================================
t:suite("AvatarAnimator", function()
	t:test("drives walk stride, 4 dances locking headDir, wave, speak mouth/eyeYFix, and idle Zzz", function()
		local anim = AvatarAnimator.new(2)
		anim:setPosture("wlk", 0)
		local fWalk = anim:step(1 / 12)
		t:assertEqual(fWalk.posture, "wlk", "walk posture")
		t:assertTrue(fWalk.walkFrame >= 0 and fWalk.walkFrame <= 3, "4-frame walk cycle")

		anim:setPosture("std", 0)
		anim:triggerSpeak(1.5)
		local fSpeakOdd = anim:getSnapshot()
		t:assertTrue(fSpeakOdd.isSpeaking, "speaking active")
		t:assertEqual(fSpeakOdd.speakFrame, 1, "odd frame mouth open")
		t:assertEqual(fSpeakOdd.eyeYFix, 0, "odd frame eyeYFix = 0")
		local fSpeakEven = anim:step(1 / 12)
		t:assertEqual(fSpeakEven.speakFrame, 0, "even frame mouth closed")
		t:assertEqual(fSpeakEven.eyeYFix, -1, "V7 even-frame eyeYFix = -1")

		anim:triggerWave(1.5)
		local fWave = anim:getSnapshot()
		t:assertTrue(fWave.isWaving, "wave active")

		anim:setDirections(2, 3)
		anim:setPosture("dance", 2)
		local fDance = anim:getSnapshot()
		t:assertEqual(fDance.danceStyle, 2, "dance style 2")
		t:assertEqual(fDance.headDir, 2, "dancing locks headDir to bodyDir")

		-- Idle Zzz triggers after standing still past 90s threshold
		anim:setPosture("std", 0)
		for _ = 1, 400 do
			anim:step(0.25)
		end
		local fSleep = anim:getSnapshot()
		t:assertTrue(fSleep.isIdleSleep, "idle Zzz after prolonged standing")
		anim:triggerWave(1.0)
		t:assertTrue(not anim:getSnapshot().isIdleSleep, "waving wakes avatar from Zzz")
	end)

	t:test("clampHeadDirection enforces authentic +/-1 wrap-around and V7 layer ordering", function()
		t:assertEqual(AvatarAnimator.clampHeadDirection(0, 7), 7, "0 -> 7 (-1 wrap)")
		t:assertEqual(AvatarAnimator.clampHeadDirection(0, 1), 1, "0 -> 1 (+1)")
		t:assertEqual(AvatarAnimator.clampHeadDirection(0, 4), 1, "0 -> 4 clamped to +1")
		t:assertEqual(AvatarAnimator.clampHeadDirection(7, 0), 0, "7 -> 0 (+1 wrap)")
		t:assertEqual(AvatarAnimator.clampHeadDirection(2, 6), 3, "2 -> 6 clamped")

		local frontOrder = AvatarAnimator.getV7LayerOrder(2, "std", "none")
		local backOrder = AvatarAnimator.getV7LayerOrder(7, "std", "none")
		t:assertEqual(frontOrder[1], "sd", "shadow always bottom")
		t:assertEqual(backOrder[1], "sd", "shadow always bottom back-facing")
		t:assertEqual(#frontOrder, #backOrder, "same layer count")
	end)
end)

-- =========================================================================
-- 8. M2 ChatLogic (V7 Balloons, Metadata, Emotes, FloodBlocker, IgnoreList)
-- =========================================================================
t:suite("ChatLogic", function()
	t:test("computes V7 shirt-tinted balloon RGB and clamps bright colors (R+G+B >= 600)", function()
		local bright = ChatLogic.computeBalloonRGB({ 255, 255, 255 })
		t:assertTrue(bright[1] < 255, "R+G+B>=600 scaled down by 0.9")

		local normal = ChatLogic.computeBalloonRGB({ 100, 150, 200 })
		t:assertEqual(normal[1], 100, "below 600 preserves exact shirt R")
		t:assertEqual(normal[2], 150, "below 600 preserves exact shirt G")
		t:assertEqual(normal[3], 200, "below 600 preserves exact shirt B")
	end)

	t:test("round-trips TextChatService metadata and detects emotes & colon commands", function()
		local metaW = ChatLogic.encodeMetadata("WHISPER", 4201)
		local decW = ChatLogic.decodeMetadata(metaW)
		t:assertEqual(decW.mode, "WHISPER", "whisper mode")
		t:assertEqual(decW.whisperTargetUserId, 4201, "whisper target userId")

		local metaS = ChatLogic.encodeMetadata("SHOUT", nil)
		t:assertEqual(ChatLogic.decodeMetadata(metaS).mode, "SHOUT", "shout mode")

		local g1, w1 = ChatLogic.detectEmotes("Hello everyone o/")
		t:assertEqual(g1, "none", "o/ no facial gesture")
		t:assertTrue(w1, "o/ triggers wave")

		local g2, _ = ChatLogic.detectEmotes("That is awesome :)")
		t:assertEqual(g2, "sml", ":) triggers smile")

		local g3, _ = ChatLogic.detectEmotes("Whoa :o")
		t:assertEqual(g3, "srp", ":o triggers surprised")

		local cmd1 = ChatLogic.parseCommand(":dance 3")
		t:assertTrue(cmd1.isCommand, ":dance 3 recognized")
		t:assertEqual(cmd1.action, "dance", "dance action")
		t:assertEqual(cmd1.param, 3, "dance style 3")

		local cmd2 = ChatLogic.parseCommand(":sit")
		t:assertTrue(cmd2.isCommand, ":sit recognized")
		t:assertEqual(cmd2.action, "sit", "sit action")
	end)

	t:test("FloodBlocker mutes after burst and IgnoreList toggles cleanly", function()
		local fb = ChatLogic.newFloodBlocker(3, 4.0, 10.0)
		t:assertTrue(fb:checkAndRecord(10, 1.0), "msg 1 allowed")
		t:assertTrue(fb:checkAndRecord(10, 1.5), "msg 2 allowed")
		t:assertTrue(fb:checkAndRecord(10, 2.0), "msg 3 allowed")
		t:assertTrue(not fb:checkAndRecord(10, 2.5), "msg 4 triggers flood mute")
		t:assertTrue(not fb:checkAndRecord(10, 8.0), "still muted inside 10s cooldown")
		t:assertTrue(fb:checkAndRecord(10, 13.0), "unmuted after cooldown")

		local ig = ChatLogic.newIgnoreList()
		t:assertTrue(not ig:isIgnored(55), "not ignored initially")
		t:assertTrue(ig:toggleIgnored(55), "toggle adds user")
		t:assertTrue(ig:isIgnored(55), "now ignored")
		t:assertTrue(not ig:toggleIgnored(55), "toggle removes user")
		t:assertTrue(not ig:isIgnored(55), "unignored")
	end)
end)

-- =========================================================================
-- 9. M2 WindowLayoutLogic (Z-Stack & Viewport Safe-Area Clamping)
-- =========================================================================
t:suite("WindowLayoutLogic", function()
	t:test("focuses windows to top of Z-stack and clamps coordinates inside viewport", function()
		local stack = WindowLayoutLogic.new()
		stack:register("nav", 20, 40, 340, 300)
		stack:register("look", 100, 60, 340, 300)
		stack:register("badges", 200, 80, 260, 220)
		stack:setVisible("nav", true)
		stack:setVisible("look", true)
		stack:setVisible("badges", true)

		t:assertEqual(stack:getTopVisibleWindowId(), "badges", "last shown on top")
		stack:bringToFront("nav")
		t:assertEqual(stack:getTopVisibleWindowId(), "nav", "focused window promoted to top")
		local navRect = stack:getWindow("nav")
		local badgesRect = stack:getWindow("badges")
		assert(navRect ~= nil and badgesRect ~= nil)
		t:assertTrue(navRect.zBase > badgesRect.zBase, "nav Z > badges Z")

		local cx, cy = WindowLayoutLogic.clampPosition(-100, 9999, 340, 300, 1280, 720)
		t:assertEqual(cx, 6, "X clamped to left margin")
		t:assertEqual(cy, 720 - 46 - 300, "Y clamped above bottom toolbar")
	end)
end)

-- =========================================================================
-- 10. M2 Server ChatService (Whisper Privacy, Commands, Emotes, Flood)
-- =========================================================================
t:suite("Server ChatService", function()
	t:test("enforces room scope, whisper privacy, colon commands, and emote bridges", function()
		local spoken: { any } = {}
		local actions: { any } = {}
		local rooms: { [number]: string? } = { [1] = "pub_welcome_lounge", [2] = "pub_welcome_lounge", [3] = "pub_welcome_lounge" }

		local cs = ChatService.new({ ChatLogic = ChatLogic }, {
			getPlayerRoomId = function(uid: number): string?
				return rooms[uid]
			end,
			triggerAvatarSpeak = function(uid: number, gesture: string, triggerWave: boolean)
				table.insert(spoken, { uid = uid, gesture = gesture, wave = triggerWave })
			end,
			triggerAvatarAction = function(uid: number, actionType: string, param: number?)
				table.insert(actions, { uid = uid, action = actionType, param = param })
			end,
		})

		local ok1 = cs:evaluateDelivery(1, 2, "pub_welcome_lounge", "m1", "Hi! :)", ChatLogic.encodeMetadata("CHAT"), 1.0)
		local ok2 = cs:evaluateDelivery(1, 3, "pub_welcome_lounge", "m1", "Hi! :)", ChatLogic.encodeMetadata("CHAT"), 1.0)
		t:assertTrue(ok1 and ok2, "normal chat delivered to all room occupants")
		t:assertEqual(#spoken, 1, "speak emote triggered ONCE per messageId")
		t:assertEqual(spoken[1].gesture, "sml", "smile detected")

		local wMeta = ChatLogic.encodeMetadata("WHISPER", 2)
		t:assertTrue(cs:evaluateDelivery(1, 1, "pub_welcome_lounge", "m2", "psst", wMeta, 2.0), "sender sees own whisper")
		t:assertTrue(cs:evaluateDelivery(1, 2, "pub_welcome_lounge", "m2", "psst", wMeta, 2.0), "target receives whisper")
		t:assertTrue(not cs:evaluateDelivery(1, 3, "pub_welcome_lounge", "m2", "psst", wMeta, 2.0), "bystander blocked from whisper")

		local cmdDelivered = cs:evaluateDelivery(1, 2, "pub_welcome_lounge", "m3", ":dance 2", ChatLogic.encodeMetadata("CHAT"), 3.0)
		t:assertTrue(not cmdDelivered, "colon command suppressed from chat bubbles")
		t:assertEqual(#actions, 1, "action executed")
		t:assertEqual(actions[1].action, "dance", "dance command")
		t:assertEqual(actions[1].param, 2, "dance style 2")
	end)
end)

-- =========================================================================
-- 11. Server RoomManager Simulation (Milestones 1 & 2 Full Integration)
-- =========================================================================
t:suite("Server RoomManager (M1 + M2)", function()
	local function makeDeps()
		return {
			Constants = Constants,
			RoomModels = RoomModels,
			IsoCoord = IsoCoord,
			HeightmapParser = HeightmapParser,
			OccupancyGrid = OccupancyGrid,
			Pathfinder = Pathfinder,
			FigureCodec = FigureCodec,
			AvatarAnimator = AvatarAnimator,
			BadgeCatalog = BadgeCatalog,
			PacketSchemas = PacketSchemas,
		}
	end

	t:test("spawns in Welcome Lounge, walks at 500ms/tile, switches rooms, and leaves to Hotel View", function()
		local sent: { { target: number, event: string, payload: any } } = {}
		local channelMoves: { { uid: number, oldR: string?, newR: string? } } = {}
		local transport = {
			sendToUser = function(userId: number, eventName: string, payload: any)
				table.insert(sent, { target = userId, event = eventName, payload = payload })
			end,
			broadcastToUsers = function(userIds: { number }, eventName: string, payload: any)
				for _, uid in userIds do
					table.insert(sent, { target = uid, event = eventName, payload = payload })
				end
			end,
		}

		local mgr = RoomManager.new(makeDeps(), transport, {
			onPlayerRoomChanged = function(uid: number, oldR: string?, newR: string?)
				table.insert(channelMoves, { uid = uid, oldR = oldR, newR = newR })
			end,
		})

		mgr:onPlayerAdded(101, "HabboAlice")
		t:assertEqual(mgr:getPlayerRoomId(101), "pub_welcome_lounge", "default spawn in Welcome Lounge")
		t:assertEqual(#channelMoves, 1, "channel hook fired on join")

		t:assertTrue(mgr:handleSwitchRoomRequest(101, "test_model_a", 1.0), "switch to model_a")
		local roomA = mgr:getRoom("test_model_a")
		assert(roomA ~= nil)
		local av = roomA:getAvatar(101)
		assert(av ~= nil)
		t:assertEqual(av.x, 3, "spawn X")
		t:assertEqual(av.y, 5, "spawn Y")

		t:assertTrue(mgr:handleWalkRequest(101, 5, 5, 1.5), "walk accepted")
		t:assertEqual(av.x, 4, "step 1 X")
		mgr:tick(1.8)
		t:assertEqual(av.x, 4, "not yet 500ms")
		mgr:tick(2.05)
		t:assertEqual(av.x, 5, "step 2 X at +500ms")
		mgr:tick(2.6)
		t:assertTrue(not av.isMoving, "stopped at goal")

		t:assertTrue(mgr:handleLeaveRoomRequest(101), "leave room succeeds")
		t:assertNil(mgr:getPlayerRoomId(101), "player now in Hotel View")
		t:assertEqual(roomA.occupantCount, 0, "room occupant count decremented")
	end)

	t:test("handles M2 look, filtered motto, badge ownership, actions, head lookAt, and private room creation", function()
		local updates: { any } = {}
		local transport = {
			sendToUser = function(_userId: number, _eventName: string, _payload: any) end,
			broadcastToUsers = function(_userIds: { number }, eventName: string, payload: any)
				if eventName == PacketSchemas.RemoteNames.AvatarUpdated then
					table.insert(updates, payload)
				end
			end,
		}

		local mgr = RoomManager.new(makeDeps(), transport, {
			filterPersistentText = function(rawText: string, _fromUserId: number): string
				local replaced = string.gsub(rawText, "badword", "###")
				return replaced
			end,
		})

		mgr:onPlayerAdded(202, "HabboBob")

		t:assertTrue(not mgr:handleUpdateLookRequest(202, "invalid", "M", 1.0), "reject invalid figure")
		t:assertTrue(
			mgr:handleUpdateLookRequest(202, "1204218003275802956122074", "F", 1.1),
			"accept valid 25-digit figure"
		)

		t:assertTrue(mgr:handleUpdateMottoRequest(202, "Hello badword world!", 1.2), "motto accepted")
		local lounge = mgr:getRoom("pub_welcome_lounge")
		assert(lounge ~= nil)
		local bob = lounge:getAvatar(202)
		assert(bob ~= nil)
		t:assertEqual(bob.motto, "Hello ### world!", "persistent TextService filter applied to motto")

		t:assertTrue(not mgr:handleSetBadgeRequest(202, "ADM", true, 1.3), "reject unowned ADM badge")
		t:assertTrue(mgr:handleSetBadgeRequest(202, "HC1", true, 1.4), "accept owned HC1 badge")
		t:assertEqual(bob.badgeCode, "HC1", "badge updated")

		t:assertTrue(mgr:handleAvatarActionRequest(202, "wave", nil, 1.5), "wave ok")
		t:assertTrue(mgr:handleAvatarActionRequest(202, "sit", nil, 1.6), "sit ok")
		t:assertEqual(bob.action, "sit", "sitting posture")
		t:assertTrue(mgr:handleAvatarActionRequest(202, "dance", 3, 1.7), "dance 3 ok")
		t:assertEqual(bob.danceStyle, 3, "dance style 3")
		t:assertTrue(mgr:handleAvatarActionRequest(202, "stand", nil, 1.8), "stand ok")

		t:assertTrue(mgr:handleLookAtRequest(202, bob.x + 3, bob.y - 2, 1.9), "lookAt ok")

		local badOk, _ = mgr:handleCreateRoomRequest(202, "Fake Public", "desc", "public_cafe", 25, 2.0)
		t:assertTrue(not badOk, "cannot create guest room using public space model")

		local okCreate, newRoomId = mgr:handleCreateRoomRequest(202, "Bob badword Den", "Chill spot", "model_c", 35, 3.0)
		t:assertTrue(okCreate, "guest room created")
		assert(newRoomId ~= nil)
		t:assertEqual(mgr:getPlayerRoomId(202), newRoomId, "creator automatically entered new guest room")
		local createdRoom = mgr:getRoom(newRoomId)
		assert(createdRoom ~= nil)
		t:assertEqual(createdRoom.name, "Bob ### Den", "room name filtered via TextService hook")
		t:assertEqual(createdRoom.ownerUserId, 202, "owner recorded")
		t:assertEqual(createdRoom.maxUsers, 35, "capacity 35")
		t:assertTrue(#updates >= 6, "multiple AvatarUpdated deltas broadcast")
	end)

	t:test("rejects malformed/NaN coordinates and enforces rate limits", function()
		local transport = {
			sendToUser = function(_userId: number, _eventName: string, _payload: any) end,
			broadcastToUsers = function(_userIds: { number }, _eventName: string, _payload: any) end,
		}
		local mgr = RoomManager.new(makeDeps(), transport)
		mgr:onPlayerAdded(303, "HabboTest")
		mgr:handleSwitchRoomRequest(303, "test_model_a", 1.0)

		t:assertTrue(not mgr:handleWalkRequest(303, 0 / 0, 5, 1.1), "reject NaN")
		t:assertTrue(not mgr:handleWalkRequest(303, -1, 5, 1.2), "reject negative")
		t:assertTrue(not mgr:handleWalkRequest(303, 999, 5, 1.3), "reject OOB")
		t:assertTrue(not mgr:handleWalkRequest(303, "5", 5, 1.4), "reject string")

		local accepted = 0
		for i = 1, 15 do
			if mgr:handleWalkRequest(303, 5 + (i % 3), 5, 2.0) then
				accepted += 1
			end
		end
		t:assertTrue(accepted <= 6, "walk rate limit enforced")
	end)
end)

local _, failed = t:summary()
if failed > 0 then
	error("Automated test suite failed!")
end
