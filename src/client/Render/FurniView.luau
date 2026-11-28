--!strict
--[[
	FurniView.luau
	Authentic 1:1 Habbo Shockwave isometric furniture renderer.
	Renders all 20 classic 2005-2006 Habbo furniture items (Plasto, Mode, Area, Iced, Deco & Rugs)
	directly from the ported hh_furni_drken.cst & hh_furni_armas.cst sprites in RealV7SpriteCache
	with exact Shockwave tile anchors, rotations, interactive states, ghost tinting, and hit-testing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local IsoCoord = require(Shared.Isometric.IsoCoord)
local FurniCatalog = require(Shared.Furniture.FurniCatalog)
local RealV7AtlasMeta = require(Shared.Assets.RealV7AtlasMeta)
local RealV7SpriteCache = require(script.Parent.RealV7SpriteCache)

export type FurniViewInstance = {
	itemId: string,
	defId: string,
	ownerUserId: number,
	ownerName: string,
	x: number,
	y: number,
	z: number,
	dir: number,
	state: number,
	updateData: (self: FurniViewInstance, data: any) -> (),
	setSelected: (self: FurniViewInstance, selected: boolean) -> (),
	setGhostValid: (self: FurniViewInstance, valid: boolean) -> (),
	setVisible: (self: FurniViewInstance, visible: boolean) -> (),
	getBounds3D: (self: FurniViewInstance) -> (number, number, number, number, number, number),
	hitTestStage: (self: FurniViewInstance, stageX: number, stageY: number) -> boolean,
	render: (self: FurniViewInstance, zoom: number, baseZIndex: number) -> (),
	destroy: (self: FurniViewInstance) -> (),
}

type FurniViewState = {
	itemId: string,
	defId: string,
	ownerUserId: number,
	ownerName: string,
	x: number,
	y: number,
	z: number,
	dir: number,
	state: number,
	_def: FurniCatalog.FurniDef,
	_isGhost: boolean,
	_ghostValid: boolean,
	_selected: boolean,
	_visible: boolean,
	_container: Frame,
	_sprite: ImageLabel,
	_rect: RealV7AtlasMeta.SpriteRect?,
	_lastZoom: number,
	_lastBaseZ: number,
	_dirtySprite: boolean,
	_hitLeft: number,
	_hitTop: number,
	_hitRight: number,
	_hitBottom: number,
}

local FurniView = {}
FurniView.__index = FurniView

local COLOR_WHITE = Color3.fromRGB(255, 255, 255)
local COLOR_SELECTED = Color3.fromRGB(255, 242, 178)
local COLOR_GHOST_OK = Color3.fromRGB(130, 245, 155)
local COLOR_GHOST_BAD = Color3.fromRGB(245, 118, 118)

local function resolveSpriteKey(defId: string, dir: number, state: number): string
	local exact = string.format("%s_%d_%d", defId, dir, state)
	if RealV7SpriteCache.getRect("furni", exact) ~= nil then
		return exact
	end
	local fallbackState = string.format("%s_%d_0", defId, dir)
	if RealV7SpriteCache.getRect("furni", fallbackState) ~= nil then
		return fallbackState
	end
	-- Try nearest valid direction (e.g. red_tv uses 2/4, tables/lamps/plants use 0)
	for _, tryDir in { 2, 0, 4, 6 } do
		local tryKey = string.format("%s_%d_%d", defId, tryDir, state)
		if RealV7SpriteCache.getRect("furni", tryKey) ~= nil then
			return tryKey
		end
		local tryKey0 = string.format("%s_%d_0", defId, tryDir)
		if RealV7SpriteCache.getRect("furni", tryKey0) ~= nil then
			return tryKey0
		end
	end
	return exact
end

local function refreshSprite(self: FurniViewState)
	local key = resolveSpriteKey(self.defId, self.dir, self.state)
	local tint = COLOR_WHITE
	if self._isGhost then
		tint = if self._ghostValid then COLOR_GHOST_OK else COLOR_GHOST_BAD
	elseif self._selected then
		tint = COLOR_SELECTED
	end

	local rect = RealV7SpriteCache.applySprite(self._sprite, "furni", key, tint)
	self._rect = rect
	self._sprite.ImageTransparency = if self._isGhost then 0.42 else 0
	self._dirtySprite = false
	self._lastZoom = -1
end

function FurniView.new(parent: Frame, data: any, isGhost: boolean?): FurniViewInstance?
	local def = FurniCatalog.get(data.defId)
	if def == nil then
		return nil
	end

	local container = Instance.new("Frame")
	container.Name = (if isGhost then "GhostFurni_" else "Furni_") .. tostring(data.itemId)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Size = UDim2.fromOffset(0, 0)
	container.Parent = parent

	local sprite = Instance.new("ImageLabel")
	sprite.Name = "Sprite"
	sprite.BackgroundTransparency = 1
	sprite.BorderSizePixel = 0
	sprite.ResampleMode = Enum.ResamplerMode.Pixelated
	sprite.Parent = container

	local self: FurniViewState = {
		itemId = data.itemId,
		defId = data.defId,
		ownerUserId = data.ownerUserId or 0,
		ownerName = data.ownerName or "Hotel Staff",
		x = data.x or 0,
		y = data.y or 0,
		z = data.z or 0,
		dir = data.dir or 0,
		state = data.state or 0,
		_def = def,
		_isGhost = isGhost == true,
		_ghostValid = true,
		_selected = false,
		_visible = true,
		_container = container,
		_sprite = sprite,
		_rect = nil,
		_lastZoom = -1,
		_lastBaseZ = -1,
		_dirtySprite = true,
		_hitLeft = 0,
		_hitTop = 0,
		_hitRight = 0,
		_hitBottom = 0,
	}

	setmetatable(self :: any, FurniView)
	return (self :: any) :: FurniViewInstance
end

function FurniView.updateData(self: FurniViewState, data: any)
	if data.defId ~= nil and data.defId ~= self.defId then
		local nextDef = FurniCatalog.get(data.defId)
		if nextDef ~= nil then
			self.defId = data.defId
			self._def = nextDef
			self._dirtySprite = true
		end
	end
	if data.x ~= nil then
		self.x = data.x
	end
	if data.y ~= nil then
		self.y = data.y
	end
	if data.z ~= nil then
		self.z = data.z
	end
	if data.dir ~= nil and data.dir ~= self.dir then
		self.dir = data.dir
		self._dirtySprite = true
	end
	if data.state ~= nil and data.state ~= self.state then
		self.state = data.state
		self._dirtySprite = true
	end
end

function FurniView.setSelected(self: FurniViewState, selected: boolean)
	if self._selected ~= selected then
		self._selected = selected
		self._dirtySprite = true
	end
end

function FurniView.setGhostValid(self: FurniViewState, valid: boolean)
	if self._ghostValid ~= valid then
		self._ghostValid = valid
		self._dirtySprite = true
	end
end

function FurniView.setVisible(self: FurniViewState, visible: boolean)
	self._visible = visible
	self._container.Visible = visible
end

function FurniView.getBounds3D(self: FurniViewState): (number, number, number, number, number, number)
	local def = self._def
	local w, l = IsoCoord.rotateFootprint(def.width, def.length, self.dir)
	local topZ = self.z + math.max(0.05, def.stackHeight)
	return self.x, self.x + w, self.y, self.y + l, self.z, topZ
end

function FurniView.hitTestStage(self: FurniViewState, stageX: number, stageY: number): boolean
	if not self._visible or self._isGhost then
		return false
	end
	return stageX >= self._hitLeft
		and stageX <= self._hitRight
		and stageY >= self._hitTop
		and stageY <= self._hitBottom
end

function FurniView.render(self: FurniViewState, zoom: number, baseZIndex: number)
	if not self._visible then
		return
	end
	if self._dirtySprite then
		refreshSprite(self)
	end

	local sx, sy = IsoCoord.gridToStage(self.x, self.y, self.z)
	self._container.Position = UDim2.fromOffset(math.round(sx * zoom), math.round(sy * zoom))

	local rect = self._rect
	if rect ~= nil then
		-- Shockwave furni tile origin is top-left of the 64x32 tile bounding box = (-32, -16) from IsoCoord diamond center
		local relX = -32 - rect.ax
		local relY = -16 - rect.ay
		local padX = math.min(6, math.floor(rect.w * 0.12))
		local padY = math.min(6, math.floor(rect.h * 0.12))
		self._hitLeft = sx + relX + padX
		self._hitTop = sy + relY + padY
		self._hitRight = sx + relX + rect.w - padX
		self._hitBottom = sy + relY + rect.h - padY

		if self._lastZoom ~= zoom or self._lastBaseZ ~= baseZIndex then
			self._lastZoom = zoom
			self._lastBaseZ = baseZIndex
			self._sprite.Position = UDim2.fromOffset(math.round(relX * zoom), math.round(relY * zoom))
			self._sprite.Size = UDim2.fromOffset(math.round(rect.w * zoom), math.round(rect.h * zoom))
			self._sprite.ZIndex = baseZIndex + 1
		end
	end
end

function FurniView.destroy(self: FurniViewState)
	self._container:Destroy()
end

return FurniView
