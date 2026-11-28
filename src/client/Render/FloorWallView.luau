--!strict
--[[
	FloorWallView.luau
	Authentic 1:1 Habbo Shockwave isometric room floor, wall, wall end-cap, recessed doorway,
	and yellow-gold tile hiliter renderer backed by real hh_room_private.cst sprites via RealV7SpriteCache.
	Supports all classic Spaces RoomStyles wallpapers & floor palettes with V7 LeftRGB = RightRGB - 16 shading.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local RoomStyles = require(Shared.Config.RoomStyles)
local DepthSortEngine = require(Shared.Isometric.DepthSortEngine)
local RoomGeometry = require(Shared.Room.RoomGeometry)
local SpritePool = require(script.Parent.SpritePool)
local RealV7SpriteCache = require(script.Parent.RealV7SpriteCache)

local function rgb(tuple: { number }): Color3
	return Color3.fromRGB(tuple[1], tuple[2], tuple[3])
end

type ActivePalette = {
	floorTopA: Color3,
	floorTopB: Color3,
	floorPattern: "solid" | "checker" | "wood",
	wallRight: Color3,
	wallLeft: Color3,
	hasStripe: boolean,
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
	_hiliterImg: ImageLabel?,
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
		floorPattern = fs.pattern,
		wallRight = rgb(wp.rightRGB),
		wallLeft = rgb(wp.leftRGB),
		hasStripe = (wp.stripeRightRGB ~= nil),
	}
end

function FloorWallView.new(pool: SpritePool.SpritePoolInstance, stage: Frame): FloorWallViewInstance
	local self: FloorWallState = {
		_pool = pool,
		_stage = stage,
		_activeFrames = {},
		_activeImages = {},
		_hiliterImg = nil,
		_hiliterVisible = false,
		_lastZoom = 1,
	}
	setmetatable(self :: any, FloorWallView)
	return (self :: any) :: FloorWallViewInstance
end

local function placeArchSprite(
	self: FloorWallState,
	spriteKey: string,
	stageX: number,
	stageY: number,
	zoom: number,
	zIndex: number,
	tint: Color3?
): ImageLabel?
	local img = self._pool:acquireImage(self._stage)
	local rect = RealV7SpriteCache.applySprite(img, "room_arch", spriteKey, tint)
	if rect == nil then
		self._pool:releaseImage(img)
		return nil
	end
	img.Position = UDim2.fromOffset(
		math.round((stageX - rect.ax) * zoom),
		math.round((stageY - rect.ay) * zoom)
	)
	img.Size = UDim2.fromOffset(math.round(rect.w * zoom), math.round(rect.h * zoom))
	img.ZIndex = zIndex
	table.insert(self._activeImages, img)
	return img
end

local function ensureHiliter(self: FloorWallState, zoom: number)
	local img = self._hiliterImg
	if img == nil then
		img = self._pool:acquireImage(self._stage)
		img.Name = "BlockHilite"
		img.ZIndex = DepthSortEngine.overlayZIndex(10)
		img.Visible = false
		RealV7SpriteCache.applySprite(img, "room_arch", "blockhilite")
		self._hiliterImg = img
	end
	local rect = RealV7SpriteCache.getRect("room_arch", "blockhilite")
	if rect ~= nil then
		img.Size = UDim2.fromOffset(math.round(rect.w * zoom), math.round(rect.h * zoom))
	end
	self._lastZoom = zoom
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

	local pal = resolvePalette(wallId, floorId)
	local leftWallKey = if pal.hasStripe then "wall_left_stripe" else "wall_left_solid"
	local rightWallKey = if pal.hasStripe then "wall_right_stripe" else "wall_right_solid"
	local floorKey = if pal.floorPattern == "wood" then "floor_tile_wood" else "floor_tile"

	-- Index wall segments so exposed wall ends (including L-shaped rooms!) get real Habbo 3D wall end-caps
	local leftWallAt: { [string]: boolean } = {}
	local rightWallAt: { [string]: boolean } = {}
	local tileAt: { [string]: boolean } = {}
	for _, tile in geom.tiles do
		tileAt[tostring(tile.x) .. "," .. tostring(tile.y)] = true
	end
	for _, wall in geom.walls do
		local k = tostring(wall.x) .. "," .. tostring(wall.y)
		if wall.side == "left" then
			leftWallAt[k] = true
		elseif wall.side == "right" then
			rightWallAt[k] = true
		end
	end

	for _, wall in geom.walls do
		local baseZ = DepthSortEngine.wallZIndex(wall.x, wall.y, 0)
		if wall.side == "left" then
			-- Left wall sits on the NW edge of tile (x, y); Shockwave anchor offset is (-32, -16) from tile center
			placeArchSprite(self, leftWallKey, wall.stageX - 32, wall.stageY - 16, zoom, baseZ + 1, pal.wallLeft)
			if wall.isDoorCutout then
				placeArchSprite(self, "door_left_open", wall.stageX - 10, wall.stageY - 16, zoom, baseZ + 3, nil)
			end
			-- Place real wall_end_left cap if wall ends here (no left wall continues at (x, y+1) and no inner corner tile at (x-1, y+1))
			local nextLeftKey = tostring(wall.x) .. "," .. tostring(wall.y + 1)
			local innerLeftKey = tostring(wall.x - 1) .. "," .. tostring(wall.y + 1)
			if not leftWallAt[nextLeftKey] and not tileAt[innerLeftKey] then
				placeArchSprite(self, "wall_end_left", wall.stageX - 32, wall.stageY - 16, zoom, baseZ + 4, nil)
			end
		elseif wall.side == "right" then
			placeArchSprite(self, rightWallKey, wall.stageX, wall.stageY - 16, zoom, baseZ + 1, pal.wallRight)
			-- Place real wall_end_right cap if wall ends here (no right wall continues at (x+1, y) and no inner corner tile at (x+1, y-1))
			local nextRightKey = tostring(wall.x + 1) .. "," .. tostring(wall.y)
			local innerRightKey = tostring(wall.x + 1) .. "," .. tostring(wall.y - 1)
			if not rightWallAt[nextRightKey] and not tileAt[innerRightKey] then
				placeArchSprite(self, "wall_end_right", wall.stageX, wall.stageY - 16, zoom, baseZ + 4, nil)
			end
		end
	end

	-- Draw real hh_room_private.cst isometric floor tiles (back-to-front order from geom.tiles!)
	for _, tile in geom.tiles do
		local tileTint = pal.floorTopA
		if tile.isDoor then
			tileTint = pal.floorTopB:Lerp(Color3.fromRGB(122, 126, 94), 0.35)
		elseif pal.floorPattern == "checker" and (tile.x + tile.y) % 2 == 1 then
			tileTint = pal.floorTopB
		end

		local baseZ = DepthSortEngine.floorZIndex(tile.x, tile.y, 0)
		placeArchSprite(self, floorKey, tile.stageX, tile.stageY, zoom, baseZ, tileTint)

		-- If elevated stair tile drops down onto lower floor, stack real slab risers cleanly below
		local drop = math.max(tile.leftDropHeight, tile.rightDropHeight)
		if drop > 0 then
			local steps = math.min(4, math.ceil(drop * 2))
			for step = 1, steps do
				placeArchSprite(
					self,
					floorKey,
					tile.stageX,
					tile.stageY + step * 8,
					zoom,
					baseZ - step,
					tileTint:Lerp(Color3.fromRGB(70, 70, 56), 0.25)
				)
			end
		end
	end
end

function FloorWallView.updateHiliter(
	self: FloorWallState,
	stageX: number?,
	stageY: number?,
	zoom: number
)
	ensureHiliter(self, zoom)
	local img = self._hiliterImg
	if img == nil then
		return
	end
	if stageX == nil or stageY == nil then
		if self._hiliterVisible then
			self._hiliterVisible = false
			img.Visible = false
		end
		return
	end

	self._hiliterVisible = true
	local rect = RealV7SpriteCache.getRect("room_arch", "blockhilite")
	local ax = if rect ~= nil then rect.ax else 0
	local ay = if rect ~= nil then rect.ay else 15
	img.Position = UDim2.fromOffset(
		math.round((stageX - 32 - ax) * zoom),
		math.round((stageY - 1 - ay) * zoom)
	)
	img.Visible = true
end

function FloorWallView.destroy(self: FloorWallState)
	FloorWallView.clear(self)
	if self._hiliterImg ~= nil then
		self._pool:releaseImage(self._hiliterImg)
		self._hiliterImg = nil
	end
end

return FloorWallView
