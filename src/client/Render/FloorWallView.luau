--!strict
--[[
	FloorWallView.luau
	Renders classic 2005 Habbo isometric room floors, bevelled floor slabs, raised stair risers,
	V7-shaded walls (left wall = right wall - RGB(16,16,16)), recessed door alcove, and hover hiliter.
	Milestone 3: supports dynamic classic Spaces wallpaper & floor palettes via RoomStyles!
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Constants = require(Shared.Config.Constants)
local AssetManifest = require(Shared.Config.AssetManifest)
local RoomStyles = require(Shared.Config.RoomStyles)
local DepthSortEngine = require(Shared.Isometric.DepthSortEngine)
local RoomGeometry = require(Shared.Room.RoomGeometry)
local SpritePool = require(script.Parent.SpritePool)

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

local COLOR_DOOR_SHADOW = Color3.fromRGB(38, 40, 48)
local COLOR_HILITER = rgb(Constants.COLORS.HILITER_BORDER)

type ActivePalette = {
	floorTopA: Color3,
	floorTopB: Color3,
	floorOutline: Color3,
	floorLeft: Color3,
	floorRight: Color3,
	floorPattern: "solid" | "checker" | "wood",
	wallRight: Color3,
	wallLeft: Color3,
	wallTop: Color3,
	wallTrim: Color3,
	wallStripeRight: Color3?,
	wallStripeLeft: Color3?,
}

export type FloorWallViewInstance = {
	build: (self: FloorWallViewInstance, geom: RoomGeometry.BuiltRoomGeometry, zoom: number, wallId: string?, floorId: string?) -> (),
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

local function resolvePalette(wallId: string?, floorId: string?): ActivePalette
	local wp = RoomStyles.getWallPalette(wallId)
	local fs = RoomStyles.getFloorStyle(floorId)
	return {
		floorTopA = rgb(fs.topRGB),
		floorTopB = rgb(fs.altTopRGB),
		floorOutline = rgb(fs.outlineRGB),
		floorLeft = rgb(fs.edgeLeftRGB),
		floorRight = rgb(fs.edgeRightRGB),
		floorPattern = fs.pattern,
		wallRight = rgb(wp.rightRGB),
		wallLeft = rgb(wp.leftRGB),
		wallTop = rgb(wp.topRGB),
		wallTrim = rgb(wp.trimRGB),
		wallStripeRight = if wp.stripeRightRGB ~= nil then rgb(wp.stripeRightRGB) else nil,
		wallStripeLeft = if wp.stripeLeftRGB ~= nil then rgb(wp.stripeLeftRGB) else nil,
	}
end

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

local function drawProceduralTile(
	self: FloorWallState,
	tile: RoomGeometry.FloorTileDesc,
	zoom: number,
	pal: ActivePalette
)
	local cx = tile.stageX * zoom
	local cy = tile.stageY * zoom
	local baseZ = DepthSortEngine.floorZIndex(tile.x, tile.y, 0)

	local topColor = pal.floorTopA
	if tile.isDoor then
		topColor = pal.floorTopB:Lerp(Color3.fromRGB(118, 122, 92), 0.35)
	elseif pal.floorPattern == "checker" then
		if (tile.x + tile.y) % 2 == 1 then
			topColor = pal.floorTopB
		end
	elseif pal.floorPattern == "wood" then
		if tile.y % 2 == 1 then
			topColor = pal.floorTopB
		end
	end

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

		if row == 0 or row == 15 then
			addRect(self, stripX, stripY, stripW, stripH, pal.floorOutline, baseZ + 2)
		else
			addRect(self, stripX, stripY, stripW, stripH, pal.floorOutline, baseZ + 1)
			local innerW = stripW - 4 * zoom
			if innerW > 0 then
				local rowColor = topColor
				if pal.floorPattern == "wood" and (row == 5 or row == 10) then
					rowColor = pal.floorOutline:Lerp(topColor, 0.55)
				end
				addRect(self, stripX + 2 * zoom, stripY, innerW, stripH, rowColor, baseZ + 2)
			end
		end
	end

	local slabH = Constants.FLOOR_THICKNESS * zoom
	if tile.drawLeftEdge then
		local extraDrop = math.round(tile.leftDropHeight * Constants.Z_PIXELS_PER_UNIT * zoom)
		local totalH = slabH + extraDrop
		for step = 0, 7 do
			local colX = cx + (-32 + step * 4) * zoom
			local colY = cy + (step * 2) * zoom
			addRect(self, colX, colY, 4 * zoom, totalH, pal.floorLeft, baseZ)
		end
	end

	if tile.drawRightEdge then
		local extraDrop = math.round(tile.rightDropHeight * Constants.Z_PIXELS_PER_UNIT * zoom)
		local totalH = slabH + extraDrop
		for step = 0, 7 do
			local colX = cx + (step * 4) * zoom
			local colY = cy + (14 - step * 2) * zoom
			addRect(self, colX, colY, 4 * zoom, totalH, pal.floorRight, baseZ)
		end
	end
end

local function drawProceduralWall(
	self: FloorWallState,
	wall: RoomGeometry.WallSegmentDesc,
	zoom: number,
	pal: ActivePalette
)
	local cx = wall.stageX * zoom
	local cy = wall.stageY * zoom
	local wallH = Constants.WALL_HEIGHT * zoom
	local capH = 6 * zoom
	local trimH = 3 * zoom
	local baseZ = DepthSortEngine.wallZIndex(wall.x, wall.y, 0)

	if wall.side == "left" then
		for step = 0, 7 do
			local colX = cx + (-32 + step * 4) * zoom
			local bottomY = cy - (step * 2) * zoom
			local topY = bottomY - wallH
			local colColor = pal.wallLeft
			if pal.wallStripeLeft ~= nil and (step == 2 or step == 6) then
				colColor = pal.wallStripeLeft
			end

			if wall.isDoorCutout and step >= 1 and step <= 6 then
				local lintelH = math.round(wallH * 0.28)
				addRect(self, colX, topY - capH, 4 * zoom, capH, pal.wallTop, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, lintelH, colColor, baseZ + 1)
				addRect(self, colX, topY + lintelH, 4 * zoom, wallH - lintelH, COLOR_DOOR_SHADOW, baseZ)
			else
				addRect(self, colX, topY - capH, 4 * zoom, capH, pal.wallTop, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, wallH, colColor, baseZ + 1)
				addRect(self, colX, bottomY - trimH, 4 * zoom, trimH, pal.wallTrim, baseZ + 2)
			end
		end
	elseif wall.side == "right" then
		for step = 0, 7 do
			local colX = cx + (step * 4) * zoom
			local bottomY = cy + (-16 + step * 2) * zoom
			local topY = bottomY - wallH
			local colColor = pal.wallRight
			if pal.wallStripeRight ~= nil and (step == 2 or step == 6) then
				colColor = pal.wallStripeRight
			end

			if wall.isDoorCutout and step >= 1 and step <= 6 then
				local lintelH = math.round(wallH * 0.28)
				addRect(self, colX, topY - capH, 4 * zoom, capH, pal.wallTop, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, lintelH, colColor, baseZ + 1)
				addRect(self, colX, topY + lintelH, 4 * zoom, wallH - lintelH, COLOR_DOOR_SHADOW, baseZ)
			else
				addRect(self, colX, topY - capH, 4 * zoom, capH, pal.wallTop, baseZ + 2)
				addRect(self, colX, topY, 4 * zoom, wallH, colColor, baseZ + 1)
				addRect(self, colX, bottomY - trimH, 4 * zoom, trimH, pal.wallTrim, baseZ + 2)
			end
		end
	elseif wall.side == "corner" then
		local topY = cy - 16 * zoom - wallH
		addRect(self, cx - zoom, topY - capH, 2 * zoom, wallH + capH, pal.wallTrim, baseZ + 3)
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

function FloorWallView.build(
	self: FloorWallState,
	geom: RoomGeometry.BuiltRoomGeometry,
	zoom: number,
	wallId: string?,
	floorId: string?
)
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

	local pal = resolvePalette(wallId, floorId)
	for _, wall in geom.walls do
		drawProceduralWall(self, wall, zoom, pal)
	end
	for _, tile in geom.tiles do
		drawProceduralTile(self, tile, zoom, pal)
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
