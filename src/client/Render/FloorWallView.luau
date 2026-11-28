--!strict
--[[
	FloorWallView.luau
	Renders classic 2005 Habbo isometric room floors, bevelled floor slabs, raised stair risers,
	V7-shaded walls (left wall = right wall - RGB(16,16,16)), recessed door alcove, and hover hiliter.

	Supports BOTH:
	1. Uploaded pixel-art sprite atlases via AssetManifest (ResampleMode.Pixelated)
	2. Pixel-exact built-in 2:1 dimetric scanline fallback (crisp integer pixels with zero external uploads)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Constants = require(Shared.Config.Constants)
local AssetManifest = require(Shared.Config.AssetManifest)
local DepthSortEngine = require(Shared.Isometric.DepthSortEngine)
local RoomGeometry = require(Shared.Room.RoomGeometry)
local SpritePool = require(script.Parent.SpritePool)

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local COLOR_FLOOR_TOP = rgb(Constants.COLORS.FLOOR_TOP)
local COLOR_FLOOR_OUTLINE = rgb(Constants.COLORS.FLOOR_OUTLINE)
local COLOR_FLOOR_LEFT = rgb(Constants.COLORS.FLOOR_EDGE_LEFT)
local COLOR_FLOOR_RIGHT = rgb(Constants.COLORS.FLOOR_EDGE_RIGHT)
local COLOR_WALL_RIGHT = rgb(Constants.COLORS.WALL_RIGHT)
local COLOR_WALL_LEFT = rgb(Constants.COLORS.WALL_LEFT)
local COLOR_WALL_TOP = rgb(Constants.COLORS.WALL_TOP)
local COLOR_WALL_TRIM = rgb(Constants.COLORS.WALL_TRIM)
local COLOR_DOOR_SHADOW = Color3.fromRGB(38, 40, 48)
local COLOR_HILITER = rgb(Constants.COLORS.HILITER_BORDER)

export type FloorWallViewInstance = {
	build: (self: FloorWallViewInstance, geom: RoomGeometry.BuiltRoomGeometry, zoom: number) -> (),
	updateHiliter: (self: FloorWallViewInstance, stageX: number?, stageY: number?, zoom: number) -> (),
	clear: (self: FloorWallViewInstance) -> (),
	destroy: (self: FloorWallViewInstance) -> (),
}

type FloorWallState = {
	_pool: SpritePool.SpritePoolInstance,
	_stage: Frame,
	_activeFrames: { Frame },
	_activeImages: { ImageLabel },
	_hiliterFrames: { Frame },
	_hiliterVisible: boolean,
	_lastZoom: number,
}

local FloorWallView = {}
FloorWallView.__index = FloorWallView

function FloorWallView.new(pool: SpritePool.SpritePoolInstance, stage: Frame): FloorWallViewInstance
	local self: FloorWallState = {
		_pool = pool,
		_stage = stage,
		_activeFrames = {},
		_activeImages = {},
		_hiliterFrames = {},
		_hiliterVisible = false,
		_lastZoom = 1,
	}
	setmetatable(self :: any, FloorWallView)
	return (self :: any) :: FloorWallViewInstance
end

local function addRect(
	self: FloorWallState,
	x: number,
	y: number,
	w: number,
	h: number,
	color: Color3,
	zIndex: number,
	transparency: number?
): Frame
	local f = self._pool:acquireFrame(self._stage)
	f.Position = UDim2.fromOffset(math.round(x), math.round(y))
	f.Size = UDim2.fromOffset(math.max(1, math.round(w)), math.max(1, math.round(h)))
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.ZIndex = zIndex
	table.insert(self._activeFrames, f)
	return f
end

-- Draws a razor-sharp 64x32 (scaled by zoom) 2:1 dimetric diamond tile using 16 horizontal scanlines
local function drawProceduralTile(
	self: FloorWallState,
	tile: RoomGeometry.FloorTileDesc,
	zoom: number
)
	local cx = tile.stageX * zoom
	local cy = tile.stageY * zoom
	local baseZ = DepthSortEngine.floorZIndex(tile.x, tile.y, 0)
	local topColor = if tile.isDoor then Color3.fromRGB(134, 134, 92) else COLOR_FLOOR_TOP

	-- 16 horizontal bands (2px each at 1x -> 32px total height, 64px max width: exact 2:1 staircase!)
	for row = 0, 15 do
		local halfWidthPx: number
		if row < 8 then
			halfWidthPx = (row + 1) * 4
		else
			halfWidthPx = (16 - row) * 4
		end
		local stripW = halfWidthPx * 2 * zoom
		local stripH = 2 * zoom
		local stripX = cx - halfWidthPx * zoom
		local stripY = cy + (row * 2 - 16) * zoom

		-- Subtle 1px dark perimeter outline along top/bottom vertices, interior olive-tan
		if row == 0 or row == 15 then
			addRect(self, stripX, stripY, stripW, stripH, COLOR_FLOOR_OUTLINE, baseZ + 2)
		else
			addRect(self, stripX, stripY, stripW, stripH, COLOR_FLOOR_OUTLINE, baseZ + 1)
			local innerW = stripW - 4 * zoom
			if innerW > 0 then
				addRect(self, stripX + 2 * zoom, stripY, innerW, stripH, topColor, baseZ + 2)
			end
		end
	end

	-- Exposed bevelled floor slab edges & stair risers (8 vertical columns per side for crisp 2:1 slope)
	local slabH = Constants.FLOOR_THICKNESS * zoom
	if tile.drawLeftEdge then
		local extraDrop = math.round(tile.leftDropHeight * Constants.Z_PIXELS_PER_UNIT * zoom)
		local totalH = slabH + extraDrop
		for step = 0, 7 do
			local colX = cx + (-32 + step * 4) * zoom
			local colY = cy + (step * 2) * zoom
			addRect(self, colX, colY, 4 * zoom, totalH, COLOR_FLOOR_LEFT, baseZ)
		end
	end

	if tile.drawRightEdge then
		local extraDrop = math.round(tile.rightDropHeight * Constants.Z_PIXELS_PER_UNIT * zoom)
		local totalH = slabH + extraDrop
		for step = 0, 7 do
			local colX = cx + (step * 4) * zoom
			local colY = cy + (14 - step * 2) * zoom
			addRect(self, colX, colY, 4 * zoom, totalH, COLOR_FLOOR_RIGHT, baseZ)
		end
	end
end

-- Draws classic Habbo bevelled isometric left/right walls (exact V7 -16 RGB shading on left wall)
local function drawProceduralWall(
	self: FloorWallState,
	wall: RoomGeometry.WallSegmentDesc,
	zoom: number
)
	local cx = wall.stageX * zoom
	local cy = wall.stageY * zoom
	local wallH = Constants.WALL_HEIGHT * zoom
	local capH = 6 * zoom
	local trimH = 3 * zoom
	local baseZ = DepthSortEngine.wallZIndex(wall.x, wall.y, 0)

	if wall.side == "left" then
		-- Spans from top-left vertex (cx - 32, cy) up-right to top vertex (cx, cy - 16)
		for step = 0, 7 do
			local colX = cx + (-32 + step * 4) * zoom
			local bottomY = cy - (step * 2) * zoom
			local topY = bottomY - wallH

			if wall.isDoorCutout and step >= 1 and step <= 6 then
				-- Classic recessed doorway arch on entry tile
				local lintelH = math.round(wallH * 0.28)
				addRect(self, colX, topY - capH, 4 * zoom, capH, COLOR_WALL_TOP, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, lintelH, COLOR_WALL_LEFT, baseZ + 1)
				addRect(self, colX, topY + lintelH, 4 * zoom, wallH - lintelH, COLOR_DOOR_SHADOW, baseZ)
			else
				addRect(self, colX, topY - capH, 4 * zoom, capH, COLOR_WALL_TOP, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, wallH, COLOR_WALL_LEFT, baseZ + 1)
				addRect(self, colX, bottomY - trimH, 4 * zoom, trimH, COLOR_WALL_TRIM, baseZ + 2)
			end
		end
	elseif wall.side == "right" then
		-- Spans from top vertex (cx, cy - 16) down-right to right vertex (cx + 32, cy)
		for step = 0, 7 do
			local colX = cx + (step * 4) * zoom
			local bottomY = cy + (-16 + step * 2) * zoom
			local topY = bottomY - wallH

			if wall.isDoorCutout and step >= 1 and step <= 6 then
				local lintelH = math.round(wallH * 0.28)
				addRect(self, colX, topY - capH, 4 * zoom, capH, COLOR_WALL_TOP, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, lintelH, COLOR_WALL_RIGHT, baseZ + 1)
				addRect(self, colX, topY + lintelH, 4 * zoom, wallH - lintelH, COLOR_DOOR_SHADOW, baseZ)
			else
				addRect(self, colX, topY - capH, 4 * zoom, capH, COLOR_WALL_TOP, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, wallH, COLOR_WALL_RIGHT, baseZ + 1)
				addRect(self, colX, bottomY - trimH, 4 * zoom, trimH, COLOR_WALL_TRIM, baseZ + 2)
			end
		end
	elseif wall.side == "corner" then
		-- Crisp 2px vertical seam where left and right walls meet at the north apex
		local topY = cy - 16 * zoom - wallH
		addRect(self, cx - zoom, topY - capH, 2 * zoom, wallH + capH, COLOR_WALL_TRIM, baseZ + 3)
	end
end

local function ensureHiliter(self: FloorWallState, zoom: number)
	if #self._hiliterFrames > 0 and self._lastZoom == zoom then
		return
	end
	for _, f in self._hiliterFrames do
		self._pool:releaseFrame(f)
	end
	table.clear(self._hiliterFrames)
	self._lastZoom = zoom

	-- Build crisp 2:1 diamond outline hiliter (16 edge segments, matching V7 Room Hiliter Class)
	local zIndex = DepthSortEngine.overlayZIndex(10)
	for row = 0, 15 do
		local halfWidthPx = if row < 8 then (row + 1) * 4 else (16 - row) * 4
		local leftEdge = self._pool:acquireFrame(self._stage)
		leftEdge.BackgroundColor3 = COLOR_HILITER
		leftEdge.BackgroundTransparency = 0.25
		leftEdge.Size = UDim2.fromOffset(4 * zoom, 2 * zoom)
		leftEdge.ZIndex = zIndex
		leftEdge.Visible = false
		leftEdge:SetAttribute("RelX", -halfWidthPx)
		leftEdge:SetAttribute("RelY", row * 2 - 16)
		table.insert(self._hiliterFrames, leftEdge)

		local rightEdge = self._pool:acquireFrame(self._stage)
		rightEdge.BackgroundColor3 = COLOR_HILITER
		rightEdge.BackgroundTransparency = 0.25
		rightEdge.Size = UDim2.fromOffset(4 * zoom, 2 * zoom)
		rightEdge.ZIndex = zIndex
		rightEdge.Visible = false
		rightEdge:SetAttribute("RelX", halfWidthPx - 4)
		rightEdge:SetAttribute("RelY", row * 2 - 16)
		table.insert(self._hiliterFrames, rightEdge)
	end
end

function FloorWallView.clear(self: FloorWallState)
	for _, f in self._activeFrames do
		self._pool:releaseFrame(f)
	end
	for _, img in self._activeImages do
		self._pool:releaseImage(img)
	end
	table.clear(self._activeFrames)
	table.clear(self._activeImages)
end

function FloorWallView.build(self: FloorWallState, geom: RoomGeometry.BuiltRoomGeometry, zoom: number)
	FloorWallView.clear(self)
	ensureHiliter(self, zoom)

	local useAtlas = AssetManifest.hasUploadedAtlas("room_tiles")
	if useAtlas then
		local tileRect, tileAtlas = AssetManifest.getSprite("tile_default")
		if tileRect ~= nil and tileAtlas ~= nil then
			for _, tile in geom.tiles do
				local img = self._pool:acquireImage(self._stage)
				img.Image = tileAtlas.assetId
				img.ImageRectOffset = Vector2.new(tileRect.x, tileRect.y)
				img.ImageRectSize = Vector2.new(tileRect.w, tileRect.h)
				img.Size = UDim2.fromOffset(tileRect.w * zoom, tileRect.h * zoom)
				img.Position = UDim2.fromOffset(
					math.round((tile.stageX - tileRect.regX) * zoom),
					math.round((tile.stageY - tileRect.regY) * zoom)
				)
				img.ZIndex = DepthSortEngine.floorZIndex(tile.x, tile.y, 0)
				table.insert(self._activeImages, img)
			end
			return
		end
	end

	-- Pixel-exact built-in isometric rendering
	for _, wall in geom.walls do
		drawProceduralWall(self, wall, zoom)
	end
	for _, tile in geom.tiles do
		drawProceduralTile(self, tile, zoom)
	end
end

function FloorWallView.updateHiliter(
	self: FloorWallState,
	stageX: number?,
	stageY: number?,
	zoom: number
)
	ensureHiliter(self, zoom)
	if stageX == nil or stageY == nil then
		if self._hiliterVisible then
			self._hiliterVisible = false
			for _, f in self._hiliterFrames do
				f.Visible = false
			end
		end
		return
	end

	self._hiliterVisible = true
	local cx = stageX * zoom
	local cy = stageY * zoom
	for _, f in self._hiliterFrames do
		local rx = (f:GetAttribute("RelX") :: number) or 0
		local ry = (f:GetAttribute("RelY") :: number) or 0
		f.Position = UDim2.fromOffset(math.round(cx + rx * zoom), math.round(cy + ry * zoom))
		f.Visible = true
	end
end

function FloorWallView.destroy(self: FloorWallState)
	FloorWallView.clear(self)
	for _, f in self._hiliterFrames do
		self._pool:releaseFrame(f)
	end
	table.clear(self._hiliterFrames)
end

return FloorWallView
