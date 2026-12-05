--!strict
--[[
	FloorWallView.luau
	100% authentic 2005 Habbo V7 Shockwave room architecture renderer (hh_room_private.cst).
	Every sprite in atlas `room_arch` has its exact tile-center relative anchor (ax, ay)
	derived directly from Sulake's model_d.room / model_g.room:
	  - Floor diamonds (`floor_top_plain`, `floor_top_wood`, `floor_top_parquet`) at (stageX, stageY)
	  - Exposed 8px beveled 3D slab edges (`floor_slab_left`, `floor_slab_right`) ONLY on perimeter/cliff edges
	  - Real 4-step Shockwave isometric stairs (`stair_left`, `stair_right`) on elevation drops
	  - Patterned normal (32x132/133) + tall (32x164/165) walls (`solid`, `stripe`, `tile`, `ornament`)
	    keeping wall tops 100% uniform across multi-level & public rooms (anchored to geom.maxZ)
	  - Exact Sulake wall shading: leftRGB = rightRGB - (16, 16, 16)
	  - Authentic recessed doorway cutout wall (`wall_left_door_*`) + `door_left_open` + `door_left_mask` (20% shadow)
	  - Flush wall end-caps (`wall_end_left/right` + `_tall`) at every exposed wall termination
	  - Classic double window (`window_double`) centered on long right-wall runs
	  - Crisp yellow-gold `blockhilite` hover/target tile indicator
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RoomGeometry = require(Shared.Room.RoomGeometry)
local RoomStyles = require(Shared.Config.RoomStyles)
local DepthSortEngine = require(Shared.Isometric.DepthSortEngine)
local RealV7SpriteCache = require("./RealV7SpriteCache")

export type FloorWallViewInstance = {
	build: (
		self: FloorWallViewInstance,
		geom: RoomGeometry.BuiltRoomGeometry,
		zoom: number,
		wallId: string?,
		floorId: string?
	) -> (),
	setZoom: (self: FloorWallViewInstance, zoom: number) -> (),
	setStyles: (self: FloorWallViewInstance, wallId: string, floorId: string) -> (),
	setHoverTile: (self: FloorWallViewInstance, x: number?, y: number?, z: number?, stageX: number?, stageY: number?) -> (),
	updateHiliter: (self: FloorWallViewInstance, stageX: number?, stageY: number?, zoom: number?) -> (),
	setFootprintHighlight: (self: FloorWallViewInstance, tiles: { { sx: number, sy: number } }?, valid: boolean, zoom: number?) -> (),
	clear: (self: FloorWallViewInstance) -> (),
	destroy: (self: FloorWallViewInstance) -> (),
}

type FloorWallViewState = {
	_parent: Frame,
	_wallLayer: Frame,
	_floorLayer: Frame,
	_hoverLabel: ImageLabel?,
	_footprintLabels: { ImageLabel },
	_geom: RoomGeometry.BuiltRoomGeometry?,
	_zoom: number,
	_wallId: string,
	_floorId: string,
	_hoverStageX: number?,
	_hoverStageY: number?,
}

local FloorWallView = {}
FloorWallView.__index = FloorWallView

local function rgbColor(rgb: { number }): Color3
	return Color3.fromRGB(
		math.clamp(math.round(rgb[1]), 0, 255),
		math.clamp(math.round(rgb[2]), 0, 255),
		math.clamp(math.round(rgb[3]), 0, 255)
	)
end

local function placeArchSprite(
	parent: Instance,
	name: string,
	spriteKey: string,
	stageX: number,
	stageY: number,
	zoom: number,
	zIndex: number,
	tint: Color3?,
	transparency: number?
): ImageLabel?
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.ZIndex = zIndex
	if transparency ~= nil then
		img.ImageTransparency = transparency
	end
	local rect = RealV7SpriteCache.applySprite(img, "room_arch", spriteKey, tint)
	if rect == nil then
		img:Destroy()
		return nil
	end
	-- Exact tile-center anchor placement: (stageX - rect.ax, stageY - rect.ay)
	img.Position = UDim2.fromOffset(
		math.round((stageX - rect.ax) * zoom),
		math.round((stageY - rect.ay) * zoom)
	)
	img.Size = UDim2.fromOffset(math.round(rect.w * zoom), math.round(rect.h * zoom))
	img.Parent = parent
	return img
end

local function placeArchSpriteMirrored(
	parent: Instance,
	name: string,
	spriteKey: string,
	stageX: number,
	stageY: number,
	zoom: number,
	zIndex: number,
	tint: Color3?,
	transparency: number?
): ImageLabel?
	local rect = RealV7SpriteCache.getRect("room_arch", spriteKey)
	if rect == nil then
		return nil
	end
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.ZIndex = zIndex
	if transparency ~= nil then
		img.ImageTransparency = transparency
	end
	RealV7SpriteCache.applyAtlasRect(img, "room_arch", rect.x + rect.w, rect.y, -rect.w, rect.h, tint)
	local mirroredAx = rect.w - rect.ax
	img.Position = UDim2.fromOffset(
		math.round((stageX - mirroredAx) * zoom),
		math.round((stageY - rect.ay) * zoom)
	)
	img.Size = UDim2.fromOffset(math.round(rect.w * zoom), math.round(rect.h * zoom))
	img.Parent = parent
	return img
end

function FloorWallView.new(_pool: any, stageFrame: Frame): FloorWallViewInstance
	local wallLayer = Instance.new("Frame")
	wallLayer.Name = "WallLayer"
	wallLayer.BackgroundTransparency = 1
	wallLayer.BorderSizePixel = 0
	wallLayer.Size = UDim2.fromScale(1, 1)
	wallLayer.ZIndex = 1
	wallLayer.Parent = stageFrame

	local floorLayer = Instance.new("Frame")
	floorLayer.Name = "FloorLayer"
	floorLayer.BackgroundTransparency = 1
	floorLayer.BorderSizePixel = 0
	floorLayer.Size = UDim2.fromScale(1, 1)
	floorLayer.ZIndex = 2
	floorLayer.Parent = stageFrame

	local hover = Instance.new("ImageLabel")
	hover.Name = "TileHoverHighlight"
	hover.BackgroundTransparency = 1
	hover.BorderSizePixel = 0
	hover.ScaleType = Enum.ScaleType.Stretch
	hover.ResampleMode = Enum.ResamplerMode.Pixelated
	hover.Visible = false
	-- Strictly above floors (10000..18999), walls (20000..29999), and flat rugs (40000..44999),
	-- and strictly below 3D furniture & avatars (ENTITY_MIN = 50000+), matching classic Habbo Shockwave.
	hover.ZIndex = 49000
	RealV7SpriteCache.applySprite(hover, "room_arch", "blockhilite")
	hover.Parent = floorLayer

	local footprintLabels: { ImageLabel } = {}
	for i = 1, 16 do
		local fp = Instance.new("ImageLabel")
		fp.Name = "FootprintHighlight_" .. tostring(i)
		fp.BackgroundTransparency = 1
		fp.BorderSizePixel = 0
		fp.ScaleType = Enum.ScaleType.Stretch
		fp.ResampleMode = Enum.ResamplerMode.Pixelated
		fp.Visible = false
		fp.ZIndex = 49100 + i
		RealV7SpriteCache.applySprite(fp, "room_arch", "blockhilite")
		fp.Parent = floorLayer
		table.insert(footprintLabels, fp)
	end

	local self: FloorWallViewState = {
		_parent = stageFrame,
		_wallLayer = wallLayer,
		_floorLayer = floorLayer,
		_hoverLabel = hover,
		_footprintLabels = footprintLabels,
		_geom = nil,
		_zoom = 1,
		_wallId = "201",
		_floorId = "203",
		_hoverStageX = nil,
		_hoverStageY = nil,
	}
	setmetatable(self :: any, FloorWallView)
	return (self :: any) :: FloorWallViewInstance
end

function FloorWallView.clear(self: FloorWallViewState)
	for _, child in ipairs(self._wallLayer:GetChildren()) do
		child:Destroy()
	end
	local keepSet: { [Instance]: boolean } = {}
	if self._hoverLabel ~= nil then
		keepSet[self._hoverLabel] = true
	end
	for _, fp in ipairs(self._footprintLabels) do
		keepSet[fp] = true
		fp.Visible = false
	end
	for _, child in ipairs(self._floorLayer:GetChildren()) do
		if not keepSet[child] then
			child:Destroy()
		end
	end
	if self._hoverLabel ~= nil then
		self._hoverLabel.Visible = false
	end
end

local function updateHoverGeometry(self: FloorWallViewState)
	local hover = self._hoverLabel
	if hover == nil then
		return
	end
	if self._hoverStageX == nil or self._hoverStageY == nil then
		hover.Visible = false
		return
	end
	local rect = RealV7SpriteCache.getRect("room_arch", "blockhilite")
	if rect == nil then
		hover.Visible = false
		return
	end
	hover.Visible = true
	hover.Position = UDim2.fromOffset(
		math.round((self._hoverStageX - rect.ax) * self._zoom),
		math.round((self._hoverStageY - rect.ay) * self._zoom)
	)
	hover.Size = UDim2.fromOffset(math.round(rect.w * self._zoom), math.round(rect.h * self._zoom))
end

local function rebuildVisuals(self: FloorWallViewState)
	self:clear()
	local geom = self._geom
	if geom == nil then
		return
	end

	local zoom = self._zoom
	local wp = RoomStyles.getWallPalette(self._wallId)
	local fs = RoomStyles.getFloorStyle(self._floorId)

	local wallLeftColor = rgbColor(wp.leftRGB)
	local wallRightColor = rgbColor(wp.rightRGB)
	local wallPat = wp.wallPattern or "solid"

	local leftNormalKey = "wall_left_" .. wallPat
	local rightNormalKey = "wall_right_" .. wallPat
	local leftTallKey = leftNormalKey .. "_tall"
	local rightTallKey = rightNormalKey .. "_tall"
	local leftDoorKey = "wall_left_door_" .. wallPat

	local floorPattern = fs.floorPattern or "plain"
	local topColorA = rgbColor(fs.topRGB)
	local topColorB = rgbColor(fs.altTopRGB)
	local maxZ = geom.maxZ or 0

	-- Index walls by (side, x, y) so we detect exact exposed wall ends
	local leftWallMap: { [string]: RoomGeometry.WallSegmentDesc } = {}
	local rightWallMap: { [string]: RoomGeometry.WallSegmentDesc } = {}

	for _, wall in ipairs(geom.walls) do
		local key = string.format("%d_%d", wall.x, wall.y)
		if wall.side == "left" then
			leftWallMap[key] = wall
		elseif wall.side == "right" then
			rightWallMap[key] = wall
		end
	end

	-- 1. REAL SHOCKWAVE WALLS (normal + tall so top trim is 100% uniform across multi-level & public rooms!)
	for _, wall in ipairs(geom.walls) do
		local zIdx = DepthSortEngine.wallZIndex(wall.x, wall.y)
		local dropLevels = math.max(0, math.floor(maxZ - wall.z + 0.5))

		if wall.side == "left" then
			if wall.isDoorCutout then
				-- Authentic recessed doorway: door frame + 20% shadow mask behind the patterned doorway wall cutout!
				placeArchSprite(
					self._wallLayer,
					string.format("DoorOpen_%d_%d", wall.x, wall.y),
					"door_left_open",
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 1,
					nil
				)
				placeArchSprite(
					self._wallLayer,
					string.format("DoorMask_%d_%d", wall.x, wall.y),
					"door_left_mask",
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 2,
					nil,
					0.80
				)
				-- WallDoorCut sits at zIdx + 40 (above avatars standing inside recessed doorway at zIdx + 5..25,
				-- strictly below ENTITY_MIN = 50000 for avatars inside the room), matching Wall Door Class.ls!
				placeArchSprite(
					self._wallLayer,
					string.format("WallDoorCut_%d_%d", wall.x, wall.y),
					leftDoorKey,
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 40,
					wallLeftColor
				)
				-- If doorway sits below room maxZ (multi-level rooms), extend header flush up to maxZ
				-- Clipped strictly above the door opening (y = -102) so it covers the old top molding without blocking the doorway!
				if dropLevels >= 1 then
					local topY = wall.stageY - 132 - dropLevels * 32
					local clipH = (wall.stageY - 102) - topY
					local clip = Instance.new("Frame")
					clip.Name = string.format("WallDoorTopClip_%d_%d", wall.x, wall.y)
					clip.BackgroundTransparency = 1
					clip.BorderSizePixel = 0
					clip.ClipsDescendants = true
					clip.Position = UDim2.fromOffset(math.round((wall.stageX - 32) * zoom), math.round(topY * zoom))
					clip.Size = UDim2.fromOffset(math.round(33 * zoom), math.round(clipH * zoom))
					clip.ZIndex = zIdx + 41
					clip.Parent = self._wallLayer

					local hdr = Instance.new("ImageLabel")
					hdr.Name = string.format("WallDoorTop_%d_%d", wall.x, wall.y)
					hdr.BackgroundTransparency = 1
					hdr.BorderSizePixel = 0
					hdr.ScaleType = Enum.ScaleType.Stretch
					hdr.ResampleMode = Enum.ResamplerMode.Pixelated
					hdr.ZIndex = zIdx + 41
					local hdrKey = if dropLevels >= 2 then leftTallKey else leftNormalKey
					local hRect = RealV7SpriteCache.applySprite(hdr, "room_arch", hdrKey, wallLeftColor)
					if hRect ~= nil then
						hdr.Position = UDim2.fromOffset(0, 0)
						hdr.Size = UDim2.fromOffset(math.round(33 * zoom), math.round(hRect.h * zoom))
						hdr.Parent = clip
					else
						clip:Destroy()
					end
				end
			else
				local key = if dropLevels >= 1 then leftTallKey else leftNormalKey
				placeArchSprite(
					self._wallLayer,
					string.format("WallL_%d_%d", wall.x, wall.y),
					key,
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx,
					wallLeftColor
				)
				-- For deep drops (dropLevels >= 2, e.g. 2-level lido/stairs), seamlessly extend top to match maxZ!
				-- Clipped above its bottom baseboard so it covers the lower piece's top trim bar with ZERO mid-wall dark seam!
				if dropLevels >= 2 then
					local topY = wall.stageY - 132 - dropLevels * 32
					local clipH = (dropLevels - 1) * 32 + 40
					local clip = Instance.new("Frame")
					clip.Name = string.format("WallLHiClip_%d_%d", wall.x, wall.y)
					clip.BackgroundTransparency = 1
					clip.BorderSizePixel = 0
					clip.ClipsDescendants = true
					clip.Position = UDim2.fromOffset(math.round((wall.stageX - 32) * zoom), math.round(topY * zoom))
					clip.Size = UDim2.fromOffset(math.round(32 * zoom), math.round(clipH * zoom))
					clip.ZIndex = zIdx + 1
					clip.Parent = self._wallLayer

					local hi = Instance.new("ImageLabel")
					hi.Name = string.format("WallLHi_%d_%d", wall.x, wall.y)
					hi.BackgroundTransparency = 1
					hi.BorderSizePixel = 0
					hi.ScaleType = Enum.ScaleType.Stretch
					hi.ResampleMode = Enum.ResamplerMode.Pixelated
					hi.ZIndex = zIdx + 1
					local hiKey = if dropLevels >= 3 then leftTallKey else leftNormalKey
					local hRect = RealV7SpriteCache.applySprite(hi, "room_arch", hiKey, wallLeftColor)
					if hRect ~= nil then
						hi.Position = UDim2.fromOffset(0, 0)
						hi.Size = UDim2.fromOffset(math.round(hRect.w * zoom), math.round(hRect.h * zoom))
						hi.Parent = clip
					else
						clip:Destroy()
					end
				end
			end

			-- Authentic Habbo untinted concrete end-cap ONLY on true exterior wall terminations
			-- (suppress at inner convex corners where a right-wall chain joins at (x-1, y+1) or (x, y+1))
			local nextLeft = leftWallMap[string.format("%d_%d", wall.x, wall.y + 1)]
			local cornerJoinL = rightWallMap[string.format("%d_%d", wall.x - 1, wall.y + 1)]
				or rightWallMap[string.format("%d_%d", wall.x, wall.y + 1)]
			if nextLeft == nil and cornerJoinL == nil then
				local endKey = if dropLevels >= 1 then "wall_end_left_tall" else "wall_end_left"
				placeArchSprite(
					self._wallLayer,
					string.format("WallEndL_%d_%d", wall.x, wall.y),
					endKey,
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 4,
					nil
				)
				if dropLevels >= 2 then
					local hiEndKey = if dropLevels >= 3 then "wall_end_left_tall" else "wall_end_left"
					local hiOffsetY = if dropLevels >= 3 then (dropLevels - 1) * 32 else dropLevels * 32
					placeArchSprite(
						self._wallLayer,
						string.format("WallEndLHi_%d_%d", wall.x, wall.y),
						hiEndKey,
						wall.stageX,
						wall.stageY - hiOffsetY,
						zoom,
						zIdx + 5,
						nil
					)
				end
			end
		elseif wall.side == "right" then
			if wall.isDoorCutout then
				-- Authentic recessed right-wall doorway cutout (horizontally mirrored from left-wall door assets)
				placeArchSpriteMirrored(
					self._wallLayer,
					string.format("DoorOpenR_%d_%d", wall.x, wall.y),
					"door_left_open",
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 1,
					nil
				)
				placeArchSpriteMirrored(
					self._wallLayer,
					string.format("DoorMaskR_%d_%d", wall.x, wall.y),
					"door_left_mask",
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 2,
					nil,
					0.80
				)
				placeArchSpriteMirrored(
					self._wallLayer,
					string.format("WallDoorCutR_%d_%d", wall.x, wall.y),
					leftDoorKey,
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 40,
					wallRightColor
				)
			else
				local key = if dropLevels >= 1 then rightTallKey else rightNormalKey
				placeArchSprite(
					self._wallLayer,
					string.format("WallR_%d_%d", wall.x, wall.y),
					key,
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx,
					wallRightColor
				)
				if dropLevels >= 2 then
					local topY = wall.stageY - 133 - dropLevels * 32
					local clipH = (dropLevels - 1) * 32 + 40
					local clip = Instance.new("Frame")
					clip.Name = string.format("WallRHiClip_%d_%d", wall.x, wall.y)
					clip.BackgroundTransparency = 1
					clip.BorderSizePixel = 0
					clip.ClipsDescendants = true
					clip.Position = UDim2.fromOffset(math.round(wall.stageX * zoom), math.round(topY * zoom))
					clip.Size = UDim2.fromOffset(math.round(32 * zoom), math.round(clipH * zoom))
					clip.ZIndex = zIdx + 1
					clip.Parent = self._wallLayer

					local hi = Instance.new("ImageLabel")
					hi.Name = string.format("WallRHi_%d_%d", wall.x, wall.y)
					hi.BackgroundTransparency = 1
					hi.BorderSizePixel = 0
					hi.ScaleType = Enum.ScaleType.Stretch
					hi.ResampleMode = Enum.ResamplerMode.Pixelated
					hi.ZIndex = zIdx + 1
					local hiKey = if dropLevels >= 3 then rightTallKey else rightNormalKey
					local hRect = RealV7SpriteCache.applySprite(hi, "room_arch", hiKey, wallRightColor)
					if hRect ~= nil then
						hi.Position = UDim2.fromOffset(0, 0)
						hi.Size = UDim2.fromOffset(math.round(hRect.w * zoom), math.round(hRect.h * zoom))
						hi.Parent = clip
					else
						clip:Destroy()
					end
				end
			end

			-- Authentic Habbo untinted concrete end-cap ONLY on true exterior wall terminations
			-- (suppress at inner convex corners where a left-wall chain joins at (x+1, y-1) or (x+1, y))
			local nextRight = rightWallMap[string.format("%d_%d", wall.x + 1, wall.y)]
			local cornerJoinR = leftWallMap[string.format("%d_%d", wall.x + 1, wall.y - 1)]
				or leftWallMap[string.format("%d_%d", wall.x + 1, wall.y)]
			if nextRight == nil and cornerJoinR == nil then
				local endKey = if dropLevels >= 1 then "wall_end_right_tall" else "wall_end_right"
				placeArchSprite(
					self._wallLayer,
					string.format("WallEndR_%d_%d", wall.x, wall.y),
					endKey,
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 4,
					nil
				)
				if dropLevels >= 2 then
					local hiEndKey = if dropLevels >= 3 then "wall_end_right_tall" else "wall_end_right"
					local hiOffsetY = if dropLevels >= 3 then (dropLevels - 1) * 32 else dropLevels * 32
					placeArchSprite(
						self._wallLayer,
						string.format("WallEndRHi_%d_%d", wall.x, wall.y),
						hiEndKey,
						wall.stageX,
						wall.stageY - hiOffsetY,
						zoom,
						zIdx + 5,
						nil
					)
				end
			end
		end
	end

	-- 2. REAL SHOCKWAVE FLOOR TILES + PERIMETER 3D SLABS + REAL 4-STEP STAIRS
	local doorAlcoveTint = Color3.fromRGB(
		math.round(topColorA.R * 255 * 0.82),
		math.round(topColorA.G * 255 * 0.82),
		math.round(topColorA.B * 255 * 0.82)
	)
	for _, tile in ipairs(geom.tiles) do
		-- Elevate floor ZIndex per elevation tier (+1000 per Z level, strictly < WALL_MIN=20000) so upper floors
		-- cleanly meet and clip the top edge of lower-tier stair sprites along a razor-sharp 2:1 isometric line!
		local zTier = math.clamp(math.floor(tile.z + 0.5), 0, 8)
		local zIdx = DepthSortEngine.floorZIndex(tile.x, tile.y, 0) + zTier * 1000

		-- Authentic Habbo recessed doorway threshold floor tile placed in _wallLayer behind WallDoorCut
		-- so the left wall cleanly masks the outer half and reveals ONLY the recessed hallway threshold!
		if tile.isDoor then
			placeArchSprite(
				self._wallLayer,
				string.format("DoorTile_%d_%d", tile.x, tile.y),
				"floor_top_plain",
				tile.stageX,
				tile.stageY,
				zoom,
				1,
				doorAlcoveTint
			)
			continue
		end

		local useAlt = ((tile.x + tile.y) % 2 == 1)
		local tileTint = if useAlt then topColorB else topColorA

		-- Select authentic Habbo per-pattern 64x32 floor diamond (seamless carpet, staggered wood planks,
		-- 4x4 classic mini-tiles, 2x2 stone parquet, or crisp plain tiles!)
		local floorTopKey: string
		if floorPattern == "carpet" then
			floorTopKey = "floor_top_carpet"
		elseif floorPattern == "wood" then
			floorTopKey = if useAlt then "floor_top_wood_b" else "floor_top_wood_a"
		elseif floorPattern == "tiles" then
			floorTopKey = "floor_top_wood"
		elseif floorPattern == "parquet" then
			floorTopKey = "floor_top_parquet"
		else
			floorTopKey = "floor_top_plain"
		end

		-- Crisp 64x32 isometric interior tile diamond (zero overlapping slab bleed between interior tiles!)
		placeArchSprite(
			self._floorLayer,
			string.format("Tile_%d_%d", tile.x, tile.y),
			floorTopKey,
			tile.stageX,
			tile.stageY,
			zoom,
			zIdx,
			tileTint
		)

		-- Real 4-step Shockwave staircase rendered flush at stageY - 16 (pixel-perfect tread alignment
		-- bridging upper tier z+1 down to lower tier z, with plain floor diamond backing underneath!)
		if tile.stairDir == "x" or tile.stairDir == "xy" then
			placeArchSprite(
				self._floorLayer,
				string.format("StairX_%d_%d", tile.x, tile.y),
				"stair_left",
				tile.stageX,
				tile.stageY - 16,
				zoom,
				zIdx + 3,
				topColorA
			)
		end
		if tile.stairDir == "y" or tile.stairDir == "xy" then
			placeArchSprite(
				self._floorLayer,
				string.format("StairY_%d_%d", tile.x, tile.y),
				"stair_right",
				tile.stageX,
				tile.stageY - 16,
				zoom,
				zIdx + 4,
				topColorA
			)
		end

		-- Exposed 3D beveled slab edges on outer perimeter & elevation drops tinted to match THIS tile's exact colour!
		if tile.drawLeftEdge then
			placeArchSprite(
				self._floorLayer,
				string.format("SlabL_%d_%d", tile.x, tile.y),
				"floor_slab_left",
				tile.stageX,
				tile.stageY,
				zoom,
				zIdx + 1,
				tileTint
			)
		end

		if tile.drawRightEdge then
			placeArchSprite(
				self._floorLayer,
				string.format("SlabR_%d_%d", tile.x, tile.y),
				"floor_slab_right",
				tile.stageX,
				tile.stageY,
				zoom,
				zIdx + 1,
				tileTint
			)
		end
	end

	updateHoverGeometry(self)
end

function FloorWallView.build(
	self: FloorWallViewState,
	geom: RoomGeometry.BuiltRoomGeometry,
	zoom: number,
	wallId: string?,
	floorId: string?
)
	self._geom = geom
	self._zoom = zoom
	if wallId ~= nil then
		self._wallId = wallId
	end
	if floorId ~= nil then
		self._floorId = floorId
	end
	rebuildVisuals(self)
end

function FloorWallView.setZoom(self: FloorWallViewState, zoom: number)
	if self._zoom == zoom then
		return
	end
	self._zoom = zoom
	rebuildVisuals(self)
end

function FloorWallView.setStyles(self: FloorWallViewState, wallId: string, floorId: string)
	if self._wallId == wallId and self._floorId == floorId then
		return
	end
	self._wallId = wallId
	self._floorId = floorId
	rebuildVisuals(self)
end

function FloorWallView.setHoverTile(
	self: FloorWallViewState,
	_x: number?,
	_y: number?,
	_z: number?,
	stageX: number?,
	stageY: number?
)
	self._hoverStageX = stageX
	self._hoverStageY = stageY
	updateHoverGeometry(self)
end

function FloorWallView.updateHiliter(
	self: FloorWallViewState,
	stageX: number?,
	stageY: number?,
	zoom: number?
)
	if zoom ~= nil then
		self._zoom = zoom
	end
	self._hoverStageX = stageX
	self._hoverStageY = stageY
	updateHoverGeometry(self)
end

function FloorWallView.setFootprintHighlight(
	self: FloorWallViewState,
	tiles: { { sx: number, sy: number } }?,
	valid: boolean,
	zoom: number?
)
	if zoom ~= nil then
		self._zoom = zoom
	end
	local rect = RealV7SpriteCache.getRect("room_arch", "blockhilite")
	local tint = if valid then Color3.fromRGB(110, 255, 130) else Color3.fromRGB(255, 92, 92)
	local z = self._zoom
	local count = if tiles ~= nil then #tiles else 0
	for i, fp in ipairs(self._footprintLabels) do
		if rect ~= nil and tiles ~= nil and i <= count then
			local t = tiles[i]
			fp.ImageColor3 = tint
			fp.Position = UDim2.fromOffset(
				math.round((t.sx - rect.ax) * z),
				math.round((t.sy - rect.ay) * z)
			)
			fp.Size = UDim2.fromOffset(math.round(rect.w * z), math.round(rect.h * z))
			fp.Visible = true
		else
			fp.Visible = false
		end
	end
end

function FloorWallView.destroy(self: FloorWallViewState)
	self._wallLayer:Destroy()
	self._floorLayer:Destroy()
end

return FloorWallView
