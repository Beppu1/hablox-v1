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
	clear: (self: FloorWallViewInstance) -> (),
	destroy: (self: FloorWallViewInstance) -> (),
}

type FloorWallViewState = {
	_parent: Frame,
	_wallLayer: Frame,
	_floorLayer: Frame,
	_hoverLabel: ImageLabel?,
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
	hover.Visible = false
	hover.ZIndex = 900
	RealV7SpriteCache.applySprite(hover, "room_arch", "blockhilite")
	hover.Parent = floorLayer

	local self: FloorWallViewState = {
		_parent = stageFrame,
		_wallLayer = wallLayer,
		_floorLayer = floorLayer,
		_hoverLabel = hover,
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
	for _, child in ipairs(self._floorLayer:GetChildren()) do
		if child ~= self._hoverLabel then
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
	local floorTopKey = if floorPattern == "wood"
		then "floor_top_wood"
		elseif floorPattern == "parquet" then "floor_top_parquet"
		else "floor_top_plain"

	local topColorA = rgbColor(fs.topRGB)
	local topColorB = rgbColor(fs.altTopRGB)
	local slabTint = rgbColor(fs.topRGB)
	local maxZ = geom.maxZ or 0

	-- Index walls by (side, x, y) so we detect exact exposed wall ends + longest clean right-wall run for windows
	local leftWallMap: { [string]: RoomGeometry.WallSegmentDesc } = {}
	local rightWallMap: { [string]: RoomGeometry.WallSegmentDesc } = {}
	local rightWallRows: { [number]: { RoomGeometry.WallSegmentDesc } } = {}

	for _, wall in ipairs(geom.walls) do
		local key = string.format("%d_%d", wall.x, wall.y)
		if wall.side == "left" then
			leftWallMap[key] = wall
		elseif wall.side == "right" then
			rightWallMap[key] = wall
			local row = rightWallRows[wall.y]
			if row == nil then
				row = {}
				rightWallRows[wall.y] = row
			end
			table.insert(row, wall)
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
				placeArchSprite(
					self._wallLayer,
					string.format("WallDoorCut_%d_%d", wall.x, wall.y),
					leftDoorKey,
					wall.stageX,
					wall.stageY,
					zoom,
					zIdx + 3,
					wallLeftColor
				)
				-- If doorway sits below room maxZ (multi-level rooms), extend header flush up to maxZ
				if dropLevels >= 1 then
					placeArchSprite(
						self._wallLayer,
						string.format("WallDoorTop_%d_%d", wall.x, wall.y),
						leftNormalKey,
						wall.stageX,
						wall.stageY - dropLevels * 32,
						zoom,
						zIdx,
						wallLeftColor
					)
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
				if dropLevels >= 2 then
					placeArchSprite(
						self._wallLayer,
						string.format("WallLHi_%d_%d", wall.x, wall.y),
						leftNormalKey,
						wall.stageX,
						wall.stageY - (dropLevels - 1) * 32,
						zoom,
						zIdx - 1,
						wallLeftColor
					)
				end
			end

			-- Flush left wall end-cap whenever there is no adjacent left-wall continuation at (x, y+1)
			local nextLeft = leftWallMap[string.format("%d_%d", wall.x, wall.y + 1)]
			if nextLeft == nil then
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
			end
		elseif wall.side == "right" then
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
				placeArchSprite(
					self._wallLayer,
					string.format("WallRHi_%d_%d", wall.x, wall.y),
					rightNormalKey,
					wall.stageX,
					wall.stageY - (dropLevels - 1) * 32,
					zoom,
					zIdx - 1,
					wallRightColor
				)
			end

			-- Flush right wall end-cap whenever there is no adjacent right-wall continuation at (x+1, y)
			local nextRight = rightWallMap[string.format("%d_%d", wall.x + 1, wall.y)]
			if nextRight == nil then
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
			end
		end
	end

	-- 2. CLASSIC DOUBLE WINDOW ON LONG CLEAN RIGHT-WALL RUNS (just like model_a / image-2 / image-3!)
	local bestRun: { RoomGeometry.WallSegmentDesc } = {}
	for _, row in pairs(rightWallRows) do
		table.sort(row, function(a, b)
			return a.x < b.x
		end)
		local current: { RoomGeometry.WallSegmentDesc } = {}
		for _, seg in ipairs(row) do
			if not seg.isDoorCutout then
				if #current == 0 or (seg.x == current[#current].x + 1 and seg.z == current[#current].z) then
					table.insert(current, seg)
				else
					if #current > #bestRun then
						bestRun = current
					end
					current = { seg }
				end
			end
		end
		if #current > #bestRun then
			bestRun = current
		end
	end
	if #bestRun >= 5 then
		-- Center double window cleanly across 2 contiguous right-wall tiles
		local winTile = bestRun[math.floor(#bestRun * 0.5)]
		local winZIdx = DepthSortEngine.wallZIndex(winTile.x, winTile.y) + 8
		placeArchSprite(
			self._wallLayer,
			string.format("WindowDouble_%d_%d", winTile.x, winTile.y),
			"window_double",
			winTile.stageX,
			winTile.stageY,
			zoom,
			winZIdx,
			nil
		)
	end

	-- 3. REAL SHOCKWAVE FLOOR TILES + PERIMETER 3D SLABS + REAL 4-STEP STAIRS
	for _, tile in ipairs(geom.tiles) do
		-- Recessed doorway tile sits INSIDE the left doorway threshold (no protruding tile outside wall!)
		if tile.isDoor then
			continue
		end

		local zIdx = DepthSortEngine.floorZIndex(tile.x, tile.y, tile.z)
		local useAlt = ((tile.x + tile.y) % 2 == 1)
		local tileTint = if useAlt then topColorB else topColorA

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

		-- Exposed 3D beveled slab edges ONLY on outer perimeter / cliff drop-offs!
		if tile.drawLeftEdge then
			if tile.leftDropHeight >= 1 then
				-- Real 4-step Shockwave staircase descending down-left (+Y)
				placeArchSprite(
					self._floorLayer,
					string.format("StairL_%d_%d", tile.x, tile.y),
					"stair_left",
					tile.stageX - 16,
					tile.stageY + 24,
					zoom,
					zIdx + 2,
					slabTint
				)
			else
				placeArchSprite(
					self._floorLayer,
					string.format("SlabL_%d_%d", tile.x, tile.y),
					"floor_slab_left",
					tile.stageX,
					tile.stageY,
					zoom,
					zIdx + 1,
					slabTint
				)
			end
		end

		if tile.drawRightEdge then
			if tile.rightDropHeight >= 1 then
				-- Real 4-step Shockwave staircase descending down-right (+X)
				placeArchSprite(
					self._floorLayer,
					string.format("StairR_%d_%d", tile.x, tile.y),
					"stair_right",
					tile.stageX + 16,
					tile.stageY + 24,
					zoom,
					zIdx + 2,
					slabTint
				)
			else
				placeArchSprite(
					self._floorLayer,
					string.format("SlabR_%d_%d", tile.x, tile.y),
					"floor_slab_right",
					tile.stageX,
					tile.stageY,
					zoom,
					zIdx + 1,
					slabTint
				)
			end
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

function FloorWallView.destroy(self: FloorWallViewState)
	self._wallLayer:Destroy()
	self._floorLayer:Destroy()
end

return FloorWallView
