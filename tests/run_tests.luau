--!strict
--[[
	run_tests.luau
	Standalone Luau VM test suite for Hablox v1 (Milestones 1, 2 & 3).
	Executes pure-Luau shared and server modules directly via `.tools/bin/luau`.
]]

local TestHarness = require("./TestHarness")

local Constants = require("../src/shared/Config/Constants")
local RoomModels = require("../src/shared/Config/RoomModels")
local RoomStyles = require("../src/shared/Config/RoomStyles")
local IsoCoord = require("../src/shared/Isometric/IsoCoord")
local DepthSortEngine = require("../src/shared/Isometric/DepthSortEngine")
local HeightmapParser = require("../src/shared/Room/HeightmapParser")
local RoomGeometry = require("../src/shared/Room/RoomGeometry")
local OccupancyGrid = require("../src/shared/Navigation/OccupancyGrid")
local Pathfinder = require("../src/shared/Navigation/Pathfinder")
local FigureCodec = require("../src/shared/Avatar/FigureCodec")
local AvatarAnimator = require("../src/shared/Avatar/AvatarAnimator")
local BadgeCatalog = require("../src/shared/Avatar/BadgeCatalog")
local FurniCatalog = require("../src/shared/Furniture/FurniCatalog")
local FurniPlacement = require("../src/shared/Furniture/FurniPlacement")
local ChatLogic = require("../src/shared/Social/ChatLogic")
local WindowLayoutLogic = require("../src/shared/UI/WindowLayoutLogic")
local PacketSchemas = require("../src/shared/Net/PacketSchemas")

local RoomManager = require("../src/server/Room/RoomManager")
local ChatService = require("../src/server/Social/ChatService")
local RoomConfigStore = require("../src/server/Persistence/RoomConfigStore")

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
			RoomStyles = RoomStyles,
			IsoCoord = IsoCoord,
			HeightmapParser = HeightmapParser,
			OccupancyGrid = OccupancyGrid,
			Pathfinder = Pathfinder,
			FigureCodec = FigureCodec,
			AvatarAnimator = AvatarAnimator,
			BadgeCatalog = BadgeCatalog,
			FurniCatalog = FurniCatalog,
			FurniPlacement = FurniPlacement,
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

-- =========================================================================
-- 12. Milestone 3: Furniture Catalog & Classic Room Styles
-- =========================================================================
t:suite("FurniCatalog & RoomStyles (M3)", function()
	t:test("catalog defines 20 classic items across 5 lines and valid rotation helpers", function()
		t:assertEqual(#FurniCatalog.Categories, 5, "5 classic furniture lines")
		local total = 0
		for _, cat in FurniCatalog.Categories do
			local list = FurniCatalog.getByCategory(cat)
			t:assertTrue(#list >= 2, "each line has items: " .. cat)
			total += #list
		end
		t:assertEqual(total, 20, "20 classic furni items defined")
		t:assertEqual(#FurniCatalog.StarterHandItems, 10, "10 starter Hand items")

		for _, defId in FurniCatalog.StarterHandItems do
			t:assertNotNil(FurniCatalog.get(defId), "starter item exists: " .. defId)
		end

		local sofa = FurniCatalog.get("mode_sofa")
		assert(sofa ~= nil)
		t:assertEqual(sofa.width, 2, "mode_sofa width")
		t:assertEqual(sofa.length, 1, "mode_sofa length")
		t:assertTrue(sofa.canSit, "mode_sofa is sittable")
		t:assertEqual(FurniCatalog.nextAllowedDirection(sofa, 0), 2, "0 -> 2")
		t:assertEqual(FurniCatalog.nextAllowedDirection(sofa, 6), 0, "6 -> 0 wrap")
	end)

	t:test("RoomStyles preserves V7 exact -16 RGB left-wall shading across all 8 wallpapers", function()
		t:assertEqual(#RoomStyles.WallOrder, 8, "8 classic wallpapers")
		t:assertEqual(#RoomStyles.FloorOrder, 8, "8 classic floor patterns")
		for _, wallId in RoomStyles.WallOrder do
			local wp = RoomStyles.getWallPalette(wallId)
			t:assertEqual(wp.leftRGB[1], math.max(0, wp.rightRGB[1] - 16), wallId .. " left R = right R - 16")
			t:assertEqual(wp.leftRGB[2], math.max(0, wp.rightRGB[2] - 16), wallId .. " left G = right G - 16")
			t:assertEqual(wp.leftRGB[3], math.max(0, wp.rightRGB[3] - 16), wallId .. " left B = right B - 16")
		end
		t:assertTrue(RoomStyles.isValidWallId("201"), "default wall 201 valid")
		t:assertTrue(RoomStyles.isValidFloorId("203"), "default floor 203 valid")
		t:assertTrue(not RoomStyles.isValidWallId("999"), "invalid wall rejected")
	end)
end)

-- =========================================================================
-- 13. Milestone 3: Multi-Tile Placement, Stacking & Bounds Validation
-- =========================================================================
t:suite("FurniPlacement (M3)", function()
	t:test("multi-tile footprints rotate correctly and block doorways, void, stairs & avatars", function()
		local modelD = RoomModels.get("model_d")
		assert(modelD ~= nil)
		local hm = HeightmapParser.parse(modelD.heightmap)
		local sofa = FurniCatalog.get("mode_sofa")
		local chair = FurniCatalog.get("plasto_chair_red")
		local tableDef = FurniCatalog.get("area_table")
		local lamp = FurniCatalog.get("classic_lamp")
		local rug = FurniCatalog.get("classic_rug_red")
		assert(sofa ~= nil and chair ~= nil and tableDef ~= nil and lamp ~= nil and rug ~= nil)

		-- Footprint orientation check: dir 0/4 -> 2x1 along X; dir 2/6 -> 1x2 along Y
		local fp0 = FurniPlacement.getFootprintTiles(3, 3, 2, 1, 0)
		t:assertEqual(#fp0, 2, "dir 0 has 2 tiles")
		t:assertEqual(fp0[2].x, 4, "dir 0 extends +X")
		t:assertEqual(fp0[2].y, 3, "dir 0 same Y")

		local fp2 = FurniPlacement.getFootprintTiles(3, 3, 2, 1, 2)
		t:assertEqual(fp2[2].x, 3, "dir 2 same X")
		t:assertEqual(fp2[2].y, 4, "dir 2 extends +Y")

		-- Reject doorway placement
		local okDoor, _, rDoor = FurniPlacement.validatePlacement(hm, {}, nil, chair, modelD.doorX, modelD.doorY, 0, modelD.doorX, modelD.doorY)
		t:assertTrue(not okDoor and rDoor == "DOORWAY_BLOCKED", "doorway blocked")

		-- Reject uneven stair tiles (model_d transitions from z=2 at x=5 to z=1 at x=6)
		local okStair, _, rStair = FurniPlacement.validatePlacement(hm, {}, nil, sofa, 5, 2, 0, modelD.doorX, modelD.doorY)
		t:assertTrue(not okStair and rStair == "UNEVEN_SURFACE", "multi-tile rejected across stair elevation drop")

		-- Reject avatar occupancy
		local okAv, _, rAv = FurniPlacement.validatePlacement(hm, {}, { [1] = { x = 3, y = 8 } }, chair, 3, 8, 0, modelD.doorX, modelD.doorY)
		t:assertTrue(not okAv and rAv == "AVATAR_BLOCKING", "avatar blocks solid furni placement")

		-- Valid stacking: rug (z=0) -> table on rug (z=0.05) -> lamp on table (z=1.05)
		local placed: { [string]: any } = {}
		local okRug, zRug = FurniPlacement.validatePlacement(hm, placed, nil, rug, 2, 8, 0, modelD.doorX, modelD.doorY)
		t:assertTrue(okRug, "2x2 rug fits on lower flat floor")
		t:assertNear(zRug, 0, 1e-4, "rug base z=0")
		placed["r1"] = { itemId = "r1", defId = "classic_rug_red", x = 2, y = 8, z = zRug, dir = 0, state = 0 }

		local okTbl, zTbl = FurniPlacement.validatePlacement(hm, placed, nil, tableDef, 2, 8, 0, modelD.doorX, modelD.doorY)
		t:assertTrue(okTbl, "table stacks on rug")
		t:assertNear(zTbl, 0.05, 1e-4, "table z = rug stackHeight 0.05")
		placed["t1"] = { itemId = "t1", defId = "area_table", x = 2, y = 8, z = zTbl, dir = 0, state = 0 }

		local okLamp, zLamp = FurniPlacement.validatePlacement(hm, placed, nil, lamp, 2, 8, 0, modelD.doorX, modelD.doorY)
		t:assertTrue(okLamp, "lamp stacks on table")
		t:assertNear(zLamp, 1.05, 1e-4, "lamp z = 0.05 + area_table stackHeight 1.0")
		placed["l1"] = { itemId = "l1", defId = "classic_lamp", x = 2, y = 8, z = zLamp, dir = 0, state = 0 }

		-- Cannot stack on top of non-stackable lamp
		local okTop, _, rTop = FurniPlacement.validatePlacement(hm, placed, nil, chair, 2, 8, 0, modelD.doorX, modelD.doorY)
		t:assertTrue(not okTop and rTop == "CANNOT_STACK_HERE", "cannot stack on non-stackable item")
	end)
end)

-- =========================================================================
-- 14. Milestone 3: Dynamic Occupancy, Gates, Auto-Sit/Lay & Unified Depth Sort
-- =========================================================================
t:suite("Furni Occupancy & Unified Depth Sort (M3)", function()
	t:test("closed gate blocks path, open gate allows passage, seat/bed allow goal-only arrival", function()
		local modelA = RoomModels.get("model_a")
		assert(modelA ~= nil)
		local hm = HeightmapParser.parse(modelA.heightmap)
		local occ = OccupancyGrid.new(hm, modelA.doorX, modelA.doorY)

		-- Place a closed Mode Hatch at (5,3), solid Mode Bar Desk at (5,2), chair at (6,4) dir=2, bed at (7,5) dir=0
		local placed: { [string]: any } = {
			g1 = { itemId = "g1", defId = "mode_hatch", x = 5, y = 3, z = 0, dir = 0, state = 0 },
			d1 = { itemId = "d1", defId = "mode_bar_desk", x = 5, y = 2, z = 0, dir = 0, state = 0 },
			c1 = { itemId = "c1", defId = "plasto_chair_red", x = 6, y = 4, z = 0, dir = 2, state = 0 },
			b1 = { itemId = "b1", defId = "mode_bed", x = 7, y = 5, z = 0, dir = 0, state = 0 },
		}
		occ:rebuildFurniture(placed)

		t:assertTrue(not occ:isWalkable(5, 3, true), "closed gate is blocked")
		t:assertTrue(not occ:isWalkable(5, 2, true), "divider is blocked")
		t:assertTrue(not occ:isWalkable(6, 4, false), "chair not walkable as intermediate tile")
		t:assertTrue(occ:isWalkable(6, 4, true), "chair IS walkable as destination goal")
		local seatInter = occ:getTileInteraction(6, 4)
		assert(seatInter ~= nil)
		t:assertEqual(seatInter.kind, "seat", "chair interaction kind")
		t:assertEqual(seatInter.dir, 2, "chair facing dir=2")

		t:assertTrue(occ:isWalkable(7, 5, true), "bed tile 1 goal-walkable")
		t:assertTrue(occ:isWalkable(7, 6, true), "bed tile 2 goal-walkable")
		local bedInter = occ:getTileInteraction(7, 5)
		assert(bedInter ~= nil)
		t:assertEqual(bedInter.kind, "lay", "bed interaction kind")

		-- Open the gate!
		placed.g1.state = 1
		occ:rebuildFurniture(placed)
		t:assertTrue(occ:isWalkable(5, 3, false), "open gate is walkable as pass-through tile")
	end)

	t:test("unified DepthSortEngine cleanly layers rug < chair < seated avatar < stacked lamp in front", function()
		local engine = DepthSortEngine.new()
		-- Rug under (4,4), Chair at (4,4), Seated avatar on (4,4), Table+Lamp in front at (5,5)
		engine:upsert({ id = "f:rug", minX = 4, maxX = 6, minY = 4, maxY = 6, minZ = 0, maxZ = 0.05, zShift = -1 })
		engine:upsert({ id = "f:chair", minX = 4, maxX = 5, minY = 4, maxY = 5, minZ = 0.05, maxZ = 0.85, zShift = 0 })
		engine:upsert({ id = "a:101", minX = 4, maxX = 5, minY = 4, maxY = 5, minZ = 0.05, maxZ = 1.85, zShift = 1 })
		engine:upsert({ id = "f:table", minX = 5, maxX = 6, minY = 5, maxY = 6, minZ = 0.05, maxZ = 0.90, zShift = 0 })
		engine:upsert({ id = "f:lamp", minX = 5, maxX = 6, minY = 5, maxY = 6, minZ = 0.90, maxZ = 1.90, zShift = 0 })

		local res = engine:solve()
		t:assertTrue(not res.hadCycle, "unified furni+avatar DAG is acyclic")
		t:assertTrue(res.zIndexById["f:rug"] < res.zIndexById["f:chair"], "rug behind chair")
		t:assertTrue(res.zIndexById["f:chair"] < res.zIndexById["a:101"], "chair behind seated avatar")
		t:assertTrue(res.zIndexById["a:101"] < res.zIndexById["f:table"], "avatar behind foreground table")
		t:assertTrue(res.zIndexById["f:table"] < res.zIndexById["f:lamp"], "table behind lamp stacked on top")
	end)
end)

-- =========================================================================
-- 15. Milestone 3: End-to-End Server Building, Ownership & Config Persistence
-- =========================================================================
t:suite("Server Room Building & Persistence (M3)", function()
	local function makeDeps()
		return {
			Constants = Constants,
			RoomModels = RoomModels,
			RoomStyles = RoomStyles,
			IsoCoord = IsoCoord,
			HeightmapParser = HeightmapParser,
			OccupancyGrid = OccupancyGrid,
			Pathfinder = Pathfinder,
			FigureCodec = FigureCodec,
			AvatarAnimator = AvatarAnimator,
			BadgeCatalog = BadgeCatalog,
			FurniCatalog = FurniCatalog,
			FurniPlacement = FurniPlacement,
			PacketSchemas = PacketSchemas,
		}
	end

	t:test("catalog acquire -> place/stack/move/toggle/style -> owner-only security -> sit on chair -> reboot persistence reload", function()
		local persistedDb: { [string]: any } = {}
		local backend: RoomConfigStore.StorageBackend = {
			save = function(key: string, payload: RoomConfigStore.SavedRoomConfig): boolean
				persistedDb[key] = payload
				return true
			end,
			load = function(key: string): RoomConfigStore.SavedRoomConfig?
				return persistedDb[key]
			end,
		}

		local events: { { target: number, event: string, payload: any } } = {}
		local transport = {
			sendToUser = function(userId: number, eventName: string, payload: any)
				table.insert(events, { target = userId, event = eventName, payload = payload })
			end,
			broadcastToUsers = function(userIds: { number }, eventName: string, payload: any)
				for _, uid in userIds do
					table.insert(events, { target = uid, event = eventName, payload = payload })
				end
			end,
		}

		local mgr = RoomManager.new(makeDeps(), transport, { roomConfigBackend = backend })
		mgr:onPlayerAdded(501, "OwnerAlice")
		mgr:onPlayerAdded(502, "VisitorBob")

		-- Verify starter Hand inventory (10 items) + Catalog acquire (+1 = 11)
		t:assertEqual(#mgr:getPlayerInventory(501), 10, "starter Hand has 10 items")
		local okAcq, diceId = mgr:handleCatalogAcquireRequest(501, "holodice", 1.0)
		t:assertTrue(okAcq and diceId ~= nil, "acquired holodice from Catalogue")
		t:assertEqual(#mgr:getPlayerInventory(501), 11, "Hand grew to 11 items")

		-- Public space modification must be strictly rejected!
		local firstItemId = mgr:getPlayerInventory(501)[1].itemId
		t:assertTrue(not mgr:handlePlaceFurniRequest(501, firstItemId, 3, 3, 0, 1.5), "cannot place in Public Space")
		t:assertTrue(not mgr:handleSetRoomStyleRequest(501, "204", "104", 1.6), "cannot restyle Public Space")

		-- OwnerAlice creates her own private Guest Room
		local okRoom, roomId = mgr:handleCreateRoomRequest(501, "Alice Studio", "Cozy!", "model_a", 25, 2.0)
		t:assertTrue(okRoom and roomId ~= nil, "Guest Room created")
		assert(roomId ~= nil)
		mgr:handleSwitchRoomRequest(502, roomId, 2.5)

		-- Find a plasto chair, area table, classic lamp, and iced gate in Alice's Hand
		local function findHandItem(uid: number, defId: string): string
			for _, it in mgr:getPlayerInventory(uid) do
				if it.defId == defId then
					return it.itemId
				end
			end
			error("missing item in hand: " .. defId)
		end

		local chairId = findHandItem(501, "plasto_chair_red")
		local tableId = findHandItem(501, "area_table")
		local lampId = findHandItem(501, "classic_lamp")
		local okGateAcq, gateId = mgr:handleCatalogAcquireRequest(501, "mode_hatch", 2.8)
		t:assertTrue(okGateAcq and gateId ~= nil, "acquired mode_hatch from Catalogue")
		assert(gateId ~= nil)

		-- Place chair at (5,5) dir=2, table at (6,4), stack lamp on table at (6,4), place gate at (7,3)
		t:assertTrue(mgr:handlePlaceFurniRequest(501, chairId, 5, 5, 2, 3.0), "place chair")
		t:assertTrue(mgr:handlePlaceFurniRequest(501, tableId, 6, 4, 0, 3.1), "place table")
		t:assertTrue(mgr:handlePlaceFurniRequest(501, lampId, 6, 4, 0, 3.2), "stack lamp on table")
		t:assertTrue(mgr:handlePlaceFurniRequest(501, gateId, 7, 3, 0, 3.3), "place gate")
		assert(diceId ~= nil)
		t:assertTrue(mgr:handlePlaceFurniRequest(501, diceId, 8, 4, 0, 3.4), "place holodice")
		t:assertEqual(#mgr:getPlayerInventory(501), 7, "5 items removed from Hand (12 -> 7)")

		local room = mgr:getRoom(roomId)
		assert(room ~= nil)
		local placedLamp = room:getFurni(lampId)
		assert(placedLamp ~= nil)
		t:assertNear(placedLamp.z, 1.0, 1e-4, "lamp stacked cleanly at z=1.0 on area_table")

		-- Toggle lamp ON, roll holodice (1..6), open gate
		t:assertTrue(mgr:handleToggleFurniRequest(501, lampId, 4.0), "toggle lamp on")
		t:assertEqual(placedLamp.state, 1, "lamp state == 1 (ON)")
		t:assertTrue(mgr:handleToggleFurniRequest(501, diceId, 4.1), "roll holodice")
		local placedDice = room:getFurni(diceId)
		assert(placedDice ~= nil)
		t:assertTrue(placedDice.state >= 1 and placedDice.state <= 6, "dice rolled 1..6")
		t:assertTrue(mgr:handleToggleFurniRequest(501, gateId, 4.2), "owner opens gate")

		-- Apply classic wallpaper & floor style
		t:assertTrue(mgr:handleSetRoomStyleRequest(501, "208", "104", 4.5), "apply wall 208 + floor 104")
		t:assertEqual(room.wallId, "208", "wallId updated")
		t:assertEqual(room.floorId, "104", "floorId updated")

		-- Non-owner VisitorBob MUST be strictly blocked from building, moving, pickup, gate toggle, and styling!
		local bobItem = mgr:getPlayerInventory(502)[1].itemId
		t:assertTrue(not mgr:handlePlaceFurniRequest(502, bobItem, 8, 6, 0, 5.0), "visitor cannot place")
		t:assertTrue(not mgr:handleMoveFurniRequest(502, chairId, 8, 6, 4, 5.1), "visitor cannot move")
		t:assertTrue(not mgr:handlePickupFurniRequest(502, chairId, 5.2), "visitor cannot pickup")
		t:assertTrue(not mgr:handleToggleFurniRequest(502, gateId, 5.3), "visitor cannot toggle private gate")
		t:assertTrue(not mgr:handleSetRoomStyleRequest(502, "301", "118", 5.4), "visitor cannot restyle")
		-- Visitor CAN still toggle non-gate interactive lamp/dice
		t:assertTrue(mgr:handleToggleFurniRequest(502, lampId, 5.5), "visitor can toggle lamp")

		-- Walk OwnerAlice onto her chair at (5,5) -> automatically sits facing dir=2!
		t:assertTrue(mgr:handleWalkRequest(501, 5, 5, 6.0), "walk toward chair")
		for step = 1, 15 do
			mgr:tick(6.0 + step * 0.55)
		end
		local alice = room:getAvatar(501)
		assert(alice ~= nil)
		t:assertEqual(alice.x, 5, "arrived at chair X")
		t:assertEqual(alice.y, 5, "arrived at chair Y")
		t:assertEqual(alice.action, "sit", "auto-sat on chair arrival!")
		t:assertEqual(alice.bodyDir, 2, "snapped to chair facing dir=2!")

		-- Owner moves holodice to (8,5) and picks up gate back into Hand
		t:assertTrue(mgr:handleMoveFurniRequest(501, diceId, 8, 5, 0, 15.0), "move dice")
		t:assertTrue(mgr:handlePickupFurniRequest(501, gateId, 15.2), "pickup gate")
		t:assertEqual(#mgr:getPlayerInventory(501), 8, "picked-up gate returned to Hand (7 -> 8)")
		t:assertEqual(room.furniCount, 4, "4 items remain placed in room")

		-- Simulate fresh server restart loading from persisted RoomConfigStore backend!
		local mgr2 = RoomManager.new(makeDeps(), transport, { roomConfigBackend = backend })
		local reloaded = mgr2:createRoomFromModel(roomId, "Alice Studio", "Cozy!", 501, "OwnerAlice", "model_a", 25)
		assert(reloaded ~= nil)
		t:assertEqual(reloaded.wallId, "208", "reloaded persisted wallId")
		t:assertEqual(reloaded.floorId, "104", "reloaded persisted floorId")
		t:assertEqual(reloaded.furniCount, 4, "reloaded all 4 placed furniture items")
		local reloadedLamp = reloaded:getFurni(lampId)
		assert(reloadedLamp ~= nil)
		t:assertNear(reloadedLamp.z, 1.0, 1e-4, "reloaded stacked lamp height preserved")
	end)
end)

-- =============================================================================
-- SUITE 16: Real 1:1 Habbo Shockwave Asset Packs & SpriteCodec Verification
-- =============================================================================
local SpriteCodec = require("../src/shared/Assets/SpriteCodec")
local RealV7AtlasMeta = require("../src/shared/Assets/RealV7AtlasMeta")
local PackHotelView = require("../src/shared/Assets/RealV7Pack_HotelView")
local PackRoomArch = require("../src/shared/Assets/RealV7Pack_RoomArch")
local PackUIChrome = require("../src/shared/Assets/RealV7Pack_UIChrome")
local PackFurni = require("../src/shared/Assets/RealV7Pack_Furni")
local PackAvatars = require("../src/shared/Assets/RealV7Pack_Avatars")

t:suite("16. Real 1:1 Habbo Shockwave Asset Packs & SpriteCodec", function()
	t:test("All 5 embedded 1:1 Shockwave atlases decode cleanly via SpriteCodec", function()
		local packs = { PackHotelView, PackRoomArch, PackUIChrome, PackFurni, PackAvatars }
		for _, pack in packs do
			local dec = SpriteCodec.decodeAtlas(pack.dataB64)
			t:assertEqual(dec.width, pack.width, pack.name .. " width matches")
			t:assertEqual(dec.height, pack.height, pack.name .. " height matches")
			t:assertEqual(buffer.len(dec.pixels), dec.width * dec.height * 4, pack.name .. " RGBA buffer byte length exact")
			t:assertTrue(dec.paletteCount >= 10, pack.name .. " has rich Shockwave palette")
			-- Verify atlas contains non-transparent pixel data
			local opaqueCount = 0
			local totalPx = dec.width * dec.height
			local stride = math.max(1, math.floor(totalPx / 2000))
			for px = 0, totalPx - 1, stride do
				if buffer.readu8(dec.pixels, px * 4 + 3) > 0 then
					opaqueCount += 1
				end
			end
			t:assertTrue(opaqueCount > 20, pack.name .. " contains real opaque pixel art")
		end
	end)

	t:test("RealV7AtlasMeta covers Hotel View, Room Arch, UI Chrome, all 20 Furni & Avatars", function()
		t:assertTrue(RealV7AtlasMeta.getRect("hotel_view", "backdrop") ~= nil, "hotel_view backdrop present")
		for _, k in { "floor_tile", "wall_left_solid", "wall_right_solid", "wall_end_left", "wall_end_right", "door_left_open", "blockhilite" } do
			t:assertTrue(RealV7AtlasMeta.getRect("room_arch", k) ~= nil, "room_arch has " .. k)
		end
		for _, k in { "toolbar_bg", "icon_hotel", "icon_nav", "icon_hand", "icon_catalog", "balloon_left", "balloon_middle", "btn_close_up", "badge_ADM", "badge_HBA" } do
			t:assertTrue(RealV7AtlasMeta.getRect("ui_chrome", k) ~= nil, "ui_chrome has " .. k)
		end
		-- All 20 catalogue furniture items have real Shockwave sprites
		local furniCount = 0
		for defId in FurniCatalog.Definitions do
			furniCount += 1
			local hasSprite = (RealV7AtlasMeta.getRect("furni", defId .. "_2_0") ~= nil)
				or (RealV7AtlasMeta.getRect("furni", defId .. "_0_0") ~= nil)
			t:assertTrue(hasSprite, "furni atlas has real 1:1 sprite for " .. defId)
		end
		t:assertEqual(furniCount, 20, "verified all 20 furniture definitions")
		-- Stateful interactive frames
		t:assertTrue(RealV7AtlasMeta.getRect("furni", "classic_lamp_0_1") ~= nil, "lamp ON state present")
		t:assertTrue(RealV7AtlasMeta.getRect("furni", "red_tv_2_1") ~= nil, "red_tv ON state present")
		t:assertTrue(RealV7AtlasMeta.getRect("furni", "holodice_0_6") ~= nil, "holodice pip 6 present")
		t:assertTrue(RealV7AtlasMeta.getRect("furni", "mode_hatch_0_1") ~= nil, "mode_hatch OPEN state present")
		-- Core avatar layers across directions & actions
		for _, k in { "std_sd_001_0_0", "std_bd_001_2_0", "std_hd_001_2_0", "std_hr_001_2_0", "std_hr_501_2_0", "wlk_bd_001_2_3", "sit_bd_001_2_0", "lay_bd_001_2_0", "wav_lh_001_2_1", "spk_fc_001_2_1" } do
			t:assertTrue(RealV7AtlasMeta.getRect("avatars", k) ~= nil, "avatars atlas has " .. k)
		end
	end)
end)

local _, failed = t:summary()
if failed > 0 then
	error("Automated test suite failed!")
end
