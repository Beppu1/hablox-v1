--!strict
--[[
	FurniView.luau
	Pixel-exact isometric 2D procedural furniture renderer (Milestone 3).
	Renders all 11 classic Habbo 2005-2006 furni shapes:
	  chair, sofa, table, bed, rug, lamp, plant, divider, gate, tv, dice
	Supports:
	- Multi-tile footprints & 4-way/2-way directional orientations (0, 2, 4, 6)
	- Interactive state visuals (glowing lamp, animated TV screen, open/closed gate, 1-6 dice pips)
	- Placement/move ghost preview mode (valid green / invalid red tint at 0.55 transparency)
	- Selection outline & accurate screen/stage hit-testing
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local IsoCoord = require(Shared.Isometric.IsoCoord)
local FurniCatalog = require(Shared.Furniture.FurniCatalog)
local FurniPlacement = require(Shared.Furniture.FurniPlacement)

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

type RectPart = {
	frame: Frame,
	rx: number,
	ry: number,
	w: number,
	h: number,
	zOff: number,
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
	_parts: { RectPart },
	_lastZoom: number,
	_lastBaseZ: number,
	_dirtyGeometry: boolean,
	_stageCenterX: number,
	_stageCenterY: number,
	_hitHalfW: number,
	_hitTopY: number,
	_hitBottomY: number,
}

local FurniView = {}
FurniView.__index = FurniView

local INK_OUTLINE = Color3.fromRGB(28, 28, 34)
local SELECT_GOLD = Color3.fromRGB(255, 224, 96)
local GHOST_VALID = Color3.fromRGB(96, 224, 128)
local GHOST_INVALID = Color3.fromRGB(236, 86, 86)

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function tintColor(base: Color3, isGhost: boolean, ghostValid: boolean): Color3
	if not isGhost then
		return base
	end
	return base:Lerp(if ghostValid then GHOST_VALID else GHOST_INVALID, 0.52)
end

local function clearParts(self: FurniViewState)
	for _, p in self._parts do
		p.frame:Destroy()
	end
	table.clear(self._parts)
end

local function addPart(
	self: FurniViewState,
	rx: number,
	ry: number,
	w: number,
	h: number,
	color: Color3,
	zOff: number,
	extraTransp: number?,
	bordered: boolean?
)
	local f = Instance.new("Frame")
	f.BorderSizePixel = if bordered then 1 else 0
	f.BorderColor3 = if self._selected then SELECT_GOLD else INK_OUTLINE
	f.BackgroundColor3 = tintColor(color, self._isGhost, self._ghostValid)
	local baseT = extraTransp or 0
	f.BackgroundTransparency = if self._isGhost then math.clamp(baseT + 0.45, 0, 0.92) else baseT
	f.Parent = self._container
	table.insert(self._parts, {
		frame = f,
		rx = rx,
		ry = ry,
		w = w,
		h = h,
		zOff = zOff,
	})
end

-- Draws an isometric rectangular prism anchored around (ox, oy) = floor tile center
local function addIsoBox(
	self: FurniViewState,
	ox: number,
	oy: number,
	halfW: number,
	halfD: number,
	heightPx: number,
	topCol: Color3,
	leftCol: Color3,
	rightCol: Color3,
	zBase: number
)
	-- Soft ground drop shadow
	addPart(self, ox - halfW + 2, oy - halfD + 3, halfW * 2 - 4, halfD * 2 - 2, Color3.fromRGB(16, 18, 22), zBase, 0.80, false)
	-- Left front face (darker)
	addPart(self, ox - halfW, oy - heightPx, halfW, heightPx + math.floor(halfD * 0.65), leftCol, zBase + 1, 0, true)
	-- Right front face (lit)
	addPart(self, ox, oy - heightPx, halfW, heightPx + math.floor(halfD * 0.65), rightCol, zBase + 1, 0, true)
	-- Top deck
	addPart(
		self,
		ox - halfW,
		oy - heightPx - math.floor(halfD * 0.7),
		halfW * 2,
		math.max(6, math.floor(halfD * 1.15)),
		topCol,
		zBase + 2,
		0,
		true
	)
end

local function rebuildShapeParts(self: FurniViewState)
	clearParts(self)
	local def = self._def
	local cPri = rgb(def.primaryRGB)
	local cSec = rgb(def.secondaryRGB)
	local cAcc = rgb(def.accentRGB)
	local cDark = cSec:Lerp(INK_OUTLINE, 0.25)

	local tiles = FurniPlacement.getFootprintTiles(self.x, self.y, def.width, def.length, self.dir)
	-- Compute average footprint center in stage-local coordinates relative to anchor (self.x, self.y)
	local anchorSX, anchorSY = IsoCoord.gridToStage(self.x, self.y, self.z)
	local sumRelX = 0
	local sumRelY = 0
	for _, t in tiles do
		local tsx, tsy = IsoCoord.gridToStage(t.x, t.y, self.z)
		sumRelX += (tsx - anchorSX)
		sumRelY += (tsy - anchorSY)
	end
	local cx = sumRelX / math.max(1, #tiles)
	local cy = sumRelY / math.max(1, #tiles)

	local shape = def.shape
	self._hitHalfW = 24
	self._hitTopY = -36
	self._hitBottomY = 14

	if shape == "rug" then
		-- Flat woven carpet across every footprint tile
		for idx, t in tiles do
			local tsx, tsy = IsoCoord.gridToStage(t.x, t.y, self.z)
			local rx = tsx - anchorSX
			local ry = tsy - anchorSY
			for row = 0, 11 do
				local hw = if row < 6 then (row + 1) * 4 else (12 - row) * 4
				local col = if row == 0 or row == 11 then cAcc elseif (row % 3 == 0) then cSec else cPri
				addPart(self, rx - hw, ry + (row * 2 - 12), hw * 2, 2, col, idx, 0, false)
			end
		end
		self._hitHalfW = 36
		self._hitTopY = -18
		self._hitBottomY = 18

	elseif shape == "chair" then
		-- 4 crisp legs + molded seat + directional backrest
		addPart(self, cx - 13, cy - 2, 4, 12, cDark, 1, 0, false)
		addPart(self, cx + 9, cy - 2, 4, 12, cDark, 1, 0, false)
		addPart(self, cx - 2, cy + 2, 4, 12, cDark, 1, 0, false)
		addIsoBox(self, cx, cy - 4, 16, 9, 8, cPri, cSec, cPri:Lerp(cSec, 0.3), 2)
		-- Backrest flips side depending on dir (0/6 back-left, 2/4 back-right)
		local backLeft = (self.dir == 2 or self.dir == 4)
		local backX = if backLeft then cx - 16 else cx + 2
		addPart(self, backX, cy - 30, 14, 22, if backLeft then cSec else cPri, 5, 0, true)
		addPart(self, backX + 2, cy - 28, 10, 4, cAcc, 6, 0, false)
		self._hitHalfW = 20
		self._hitTopY = -34
		self._hitBottomY = 12

	elseif shape == "sofa" then
		-- 2-tile classic Habbo sofa with plush cushions & armrests
		for idx, t in tiles do
			local tsx, tsy = IsoCoord.gridToStage(t.x, t.y, self.z)
			local rx = tsx - anchorSX
			local ry = tsy - anchorSY
			addIsoBox(self, rx, ry - 4, 20, 11, 10, cPri, cSec, cPri:Lerp(cSec, 0.25), idx * 4)
			local backOffsetX = if self.dir == 4 or self.dir == 2 then -18 else 2
			addPart(self, rx + backOffsetX, ry - 30, 16, 20, cSec, idx * 4 + 3, 0, true)
			addPart(self, rx + backOffsetX + 2, ry - 28, 12, 5, cAcc, idx * 4 + 4, 0, false)
		end
		-- Armrest caps
		addPart(self, cx - 28, cy - 20, 8, 18, cAcc, 14, 0, true)
		addPart(self, cx + 20, cy - 20, 8, 18, cAcc, 14, 0, true)
		self._hitHalfW = 36
		self._hitTopY = -36
		self._hitBottomY = 16

	elseif shape == "table" then
		local isMulti = (#tiles > 1)
		local halfW = if isMulti then 30 else 21
		local halfD = if isMulti then 14 else 11
		local legH = math.max(10, math.round(def.stackHeight * 20))
		addPart(self, cx - halfW + 4, cy - legH + 4, 4, legH + 4, cDark, 1, 0, false)
		addPart(self, cx + halfW - 8, cy - legH + 4, 4, legH + 4, cDark, 1, 0, false)
		addPart(self, cx - 2, cy - legH + 8, 4, legH + 4, cDark, 1, 0, false)
		addIsoBox(self, cx, cy - legH + 6, halfW, halfD, 6, cPri, cSec, cAcc, 3)
		self._hitHalfW = halfW + 4
		self._hitTopY = -(legH + 14)
		self._hitBottomY = 14

	elseif shape == "bed" then
		-- 2-tile bed frame, cozy blanket, pillow at headboard
		for idx, t in tiles do
			local tsx, tsy = IsoCoord.gridToStage(t.x, t.y, self.z)
			local rx = tsx - anchorSX
			local ry = tsy - anchorSY
			local topCol = if idx == 1 then cAcc else cPri
			addIsoBox(self, rx, ry - 3, 20, 12, 10, topCol, cSec, cPri, idx * 4)
		end
		-- Headboard & pillow on tile 1
		addPart(self, -18, -32, 36, 16, cSec, 12, 0, true)
		addPart(self, -10, -22, 18, 9, Color3.fromRGB(244, 244, 238), 13, 0, true)
		self._hitHalfW = 34
		self._hitTopY = -36
		self._hitBottomY = 18

	elseif shape == "lamp" then
		-- Wooden/brass pedestal + classic shade + warm glow when state == 1
		addPart(self, cx - 6, cy - 2, 12, 8, cDark, 1, 0, true)
		addPart(self, cx - 2, cy - 26, 4, 24, cSec, 2, 0, false)
		local isLit = (self.state == 1)
		local shadeCol = if isLit then Color3.fromRGB(255, 244, 156) else cPri
		if isLit then
			addPart(self, cx - 20, cy - 52, 40, 34, Color3.fromRGB(255, 238, 128), 0, 0.72, false)
		end
		addPart(self, cx - 13, cy - 42, 26, 18, shadeCol, 4, 0, true)
		addPart(self, cx - 9, cy - 46, 18, 5, cAcc, 5, 0, true)
		self._hitHalfW = 18
		self._hitTopY = -48
		self._hitBottomY = 10

	elseif shape == "plant" then
		-- Terracotta pot + layered pixel yucca leaves
		addIsoBox(self, cx, cy - 2, 11, 7, 14, cDark, cSec, cAcc, 1)
		addPart(self, cx - 3, cy - 30, 6, 18, cSec, 4, 0, false)
		addPart(self, cx - 18, cy - 44, 16, 10, cPri, 5, 0, true)
		addPart(self, cx + 2, cy - 42, 16, 10, cPri:Lerp(Color3.fromRGB(110, 210, 96), 0.35), 5, 0, true)
		addPart(self, cx - 11, cy - 54, 22, 12, cPri, 6, 0, true)
		addPart(self, cx - 6, cy - 60, 12, 8, cPri:Lerp(Color3.fromRGB(140, 232, 118), 0.45), 7, 0, true)
		self._hitHalfW = 20
		self._hitTopY = -62
		self._hitBottomY = 10

	elseif shape == "divider" then
		-- Classic Iced / Mode room bar divider
		addIsoBox(self, cx, cy - 2, 20, 10, 26, cAcc, cSec, cPri, 1)
		addPart(self, cx - 16, cy - 24, 32, 4, Color3.fromRGB(255, 255, 255), 5, 0.45, false)
		self._hitHalfW = 22
		self._hitTopY = -36
		self._hitBottomY = 12

	elseif shape == "gate" then
		local isOpen = (self.state == 1)
		-- Gate posts
		addPart(self, cx - 22, cy - 32, 6, 36, cSec, 2, 0, true)
		addPart(self, cx + 16, cy - 32, 6, 36, cSec, 2, 0, true)
		if isOpen then
			-- Open indicator beacons (green light on posts, clear center!)
			addPart(self, cx - 21, cy - 36, 4, 4, Color3.fromRGB(76, 224, 96), 4, 0, false)
			addPart(self, cx + 17, cy - 36, 4, 4, Color3.fromRGB(76, 224, 96), 4, 0, false)
			addPart(self, cx - 16, cy - 4, 32, 4, cAcc, 1, 0.55, false)
		else
			-- Closed translucent iced barrier panel + red beacon
			addPart(self, cx - 16, cy - 28, 32, 26, cPri, 3, 0.2, true)
			addPart(self, cx - 12, cy - 20, 24, 4, cAcc, 4, 0, false)
			addPart(self, cx - 21, cy - 36, 4, 4, Color3.fromRGB(232, 72, 72), 5, 0, false)
			addPart(self, cx + 17, cy - 36, 4, 4, Color3.fromRGB(232, 72, 72), 5, 0, false)
		end
		self._hitHalfW = 24
		self._hitTopY = -38
		self._hitBottomY = 12

	elseif shape == "tv" then
		-- Retro CRT TV cabinet + antenna + glowing screen when state == 1
		addPart(self, cx - 6, cy - 48, 2, 12, cAcc, 1, 0, false)
		addPart(self, cx + 4, cy - 50, 2, 14, cAcc, 1, 0, false)
		addIsoBox(self, cx, cy - 2, 18, 10, 28, cSec, cDark, cPri, 2)
		local isOn = (self.state == 1)
		local screenCol = if isOn then Color3.fromRGB(84, 212, 246) else Color3.fromRGB(28, 34, 42)
		addPart(self, cx - 13, cy - 28, 20, 16, screenCol, 5, 0, true)
		if isOn then
			addPart(self, cx - 11, cy - 24, 16, 3, Color3.fromRGB(210, 248, 255), 6, 0, false)
			addPart(self, cx - 11, cy - 18, 12, 3, Color3.fromRGB(255, 224, 102), 6, 0, false)
		end
		-- Power LED
		addPart(self, cx + 10, cy - 16, 4, 4, if isOn then Color3.fromRGB(80, 232, 92) else Color3.fromRGB(168, 46, 46), 6, 0, false)
		self._hitHalfW = 22
		self._hitTopY = -50
		self._hitBottomY = 12

	elseif shape == "dice" then
		-- Holodice classic 1-6 pixel cube
		addIsoBox(self, cx, cy - 2, 13, 8, 18, cPri, cSec, cPri:Lerp(cSec, 0.25), 1)
		local pipCount = if self.state >= 1 and self.state <= 6 then self.state else 0
		local pipCoords: { { number } } = {}
		if pipCount == 1 then
			pipCoords = { { 0, -14 } }
		elseif pipCount == 2 then
			pipCoords = { { -5, -18 }, { 5, -10 } }
		elseif pipCount == 3 then
			pipCoords = { { -5, -18 }, { 0, -14 }, { 5, -10 } }
		elseif pipCount == 4 then
			pipCoords = { { -5, -18 }, { 5, -18 }, { -5, -10 }, { 5, -10 } }
		elseif pipCount == 5 then
			pipCoords = { { -5, -18 }, { 5, -18 }, { 0, -14 }, { -5, -10 }, { 5, -10 } }
		elseif pipCount == 6 then
			pipCoords = { { -5, -19 }, { 5, -19 }, { -5, -14 }, { 5, -14 }, { -5, -9 }, { 5, -9 } }
		end
		for _, p in pipCoords do
			addPart(self, cx + p[1] - 2, cy + p[2] - 2, 4, 4, cAcc, 6, 0, false)
		end
		self._hitHalfW = 16
		self._hitTopY = -28
		self._hitBottomY = 10
	end

	-- Golden selection corner brackets if selected
	if self._selected and not self._isGhost then
		addPart(self, cx - self._hitHalfW, cy + self._hitTopY, 8, 2, SELECT_GOLD, 20, 0, false)
		addPart(self, cx + self._hitHalfW - 8, cy + self._hitTopY, 8, 2, SELECT_GOLD, 20, 0, false)
		addPart(self, cx - self._hitHalfW, cy + self._hitBottomY, 8, 2, SELECT_GOLD, 20, 0, false)
		addPart(self, cx + self._hitHalfW - 8, cy + self._hitBottomY, 8, 2, SELECT_GOLD, 20, 0, false)
	end

	self._stageCenterX = anchorSX + cx
	self._stageCenterY = anchorSY + cy
	self._dirtyGeometry = false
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
		_parts = {},
		_lastZoom = -1,
		_lastBaseZ = -1,
		_dirtyGeometry = true,
		_stageCenterX = 0,
		_stageCenterY = 0,
		_hitHalfW = 24,
		_hitTopY = -36,
		_hitBottomY = 14,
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
			self._dirtyGeometry = true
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
		self._dirtyGeometry = true
	end
	if data.state ~= nil and data.state ~= self.state then
		self.state = data.state
		self._dirtyGeometry = true
	end
	self._dirtyGeometry = true
end

function FurniView.setSelected(self: FurniViewState, selected: boolean)
	if self._selected ~= selected then
		self._selected = selected
		self._dirtyGeometry = true
	end
end

function FurniView.setGhostValid(self: FurniViewState, valid: boolean)
	if self._ghostValid ~= valid then
		self._ghostValid = valid
		self._dirtyGeometry = true
	end
end

function FurniView.setVisible(self: FurniViewState, visible: boolean)
	self._visible = visible
	self._container.Visible = visible
end

function FurniView.getBounds3D(self: FurniViewState): (number, number, number, number, number, number)
	local def = self._def
	local w, l = FurniPlacement.getOrientedDimensions(def.width, def.length, self.dir)
	local topZ = self.z + math.max(0.05, def.stackHeight)
	return self.x, self.x + w, self.y, self.y + l, self.z, topZ
end

function FurniView.hitTestStage(self: FurniViewState, stageX: number, stageY: number): boolean
	if not self._visible or self._isGhost then
		return false
	end
	local dx = stageX - self._stageCenterX
	local dy = stageY - self._stageCenterY
	return math.abs(dx) <= self._hitHalfW and dy >= self._hitTopY and dy <= self._hitBottomY
end

function FurniView.render(self: FurniViewState, zoom: number, baseZIndex: number)
	if not self._visible then
		return
	end
	if self._dirtyGeometry then
		rebuildShapeParts(self)
	end

	local sx, sy = IsoCoord.gridToStage(self.x, self.y, self.z)
	self._container.Position = UDim2.fromOffset(math.round(sx * zoom), math.round(sy * zoom))

	if self._lastZoom ~= zoom or self._lastBaseZ ~= baseZIndex then
		self._lastZoom = zoom
		self._lastBaseZ = baseZIndex
		for _, p in self._parts do
			p.frame.Position = UDim2.fromOffset(math.round(p.rx * zoom), math.round(p.ry * zoom))
			p.frame.Size = UDim2.fromOffset(math.max(1, math.round(p.w * zoom)), math.max(1, math.round(p.h * zoom)))
			p.frame.ZIndex = baseZIndex + p.zOff
		end
	end
end

function FurniView.destroy(self: FurniViewState)
	clearParts(self)
	self._container:Destroy()
end

return FurniView
