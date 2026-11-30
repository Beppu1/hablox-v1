--!strict
--[[
	FurniStand.luau
	Authentic 1:1 2005-2006 Habbo Shockwave Bottom-Right Furni Info-Stand
	(matching classic `info_stand.window` + `object_interface.window` & reference image-23.png):
	- Floating transparent container anchored bottom-right above the 50px bottom toolbar
	- Right-aligned isometric gray display pedestal (`info_plate`, 94x50 pixelated)
	- Real V7 pixel-art furni sprite standing centered right on top of the isometric pedestal
	  (exact 1x native pixel art whenever it fits, crisp Pixelated downscale for oversized furni)
	- Rounded dark-gray nameplate pill with crisp 1px #FFFFFF white border overlapping the front corner
	- Crisp right-aligned white Volter pixel description floating cleanly below the pill (no clunky box)
	- Right-aligned classic dark pill action buttons (`Move`, `Rotate`, `Pick up`, plus `Use` when interactive)
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type FurniStandCallbacks = {
	onMove: (itemId: string, defId: string, dir: number) -> (),
	onRotate: (itemId: string, x: number, y: number, nextDir: number) -> (),
	onPickup: (itemId: string) -> (),
	onToggle: (itemId: string) -> (),
	onClose: () -> (),
}

export type FurniStandInstance = {
	showFurni: (self: FurniStandInstance, data: any, canModify: boolean) -> (),
	refreshIfShowing: (self: FurniStandInstance, data: any, canModify: boolean) -> (),
	getSelectedItemId: (self: FurniStandInstance) -> string?,
	hide: (self: FurniStandInstance) -> (),
	destroy: (self: FurniStandInstance) -> (),
}

type StandState = {
	_callbacks: FurniStandCallbacks,
	_frame: Frame,
	_selectedItemId: string?,
	_currentData: any?,
	_titleLabel: TextLabel,
	_descLabel: TextLabel,
	_stateLabel: TextLabel,
	_furniSprite: ImageLabel,
	_useBtn: TextButton,
	_moveBtn: TextButton,
	_rotateBtn: TextButton,
	_pickupBtn: TextButton,
}

local FurniStand = {}
FurniStand.__index = FurniStand

local Z_BASE = 580000
local STAND_W = 226
local STAND_H = 208
-- Center of the right-aligned isometric gray pedestal (`info_plate` 94x50 at x=122, y=44 -> center x=169, top-center y=72)
local PLATE_X = 122
local PLATE_Y = 44
local PLATE_W = 94
local PLATE_H = 50
local SPRITE_BASE_CX = PLATE_X + math.floor(PLATE_W * 0.5)
local SPRITE_BASE_Y = PLATE_Y + 33

local function setPillText(btn: TextButton, txt: string)
	local lbl = btn:FindFirstChild("Label")
	if lbl ~= nil and lbl:IsA("TextLabel") then
		lbl.Text = txt
	else
		btn.Text = txt
	end
end

local function makeActionBtn(
	parent: Instance,
	name: string,
	text: string,
	width: number,
	pos: UDim2,
	iconKey: string?
): TextButton
	local btn = ClassicTheme.createPillButton(
		parent,
		name,
		text,
		width,
		pos,
		iconKey,
		Z_BASE + 22
	)
	btn.Size = UDim2.fromOffset(width, 19)
	return btn
end

local function resolvePreviewSpriteKey(defId: string, dir: number?, state: number?): string
	local st = state or 0
	local d = dir or 2
	local candidates = {
		string.format("%s_%d_%d", defId, d, st),
		string.format("%s_%d_0", defId, d),
		string.format("%s_2_%d", defId, st),
		string.format("%s_2_0", defId),
		string.format("%s_4_%d", defId, st),
		string.format("%s_4_0", defId),
		string.format("%s_0_%d", defId, st),
		string.format("%s_0_0", defId),
	}
	for _, k in ipairs(candidates) do
		if RealV7SpriteCache.getRect("furni", k) ~= nil then
			return k
		end
	end
	return defId .. "_0_0"
end

function FurniStand.new(parent: Instance, callbacks: FurniStandCallbacks): FurniStandInstance
	-- Floating transparent container anchored bottom-right cleanly above the 50px bottom bar
	local frame = Instance.new("Frame")
	frame.Name = "FurniInfoStand"
	frame.Size = UDim2.fromOffset(STAND_W, STAND_H)
	frame.Position = UDim2.new(1, -(STAND_W + 10), 1, -(STAND_H + 56))
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.ZIndex = Z_BASE
	frame.Parent = parent

	-- Right-aligned isometric gray display pedestal (`info_plate`, native 94x50 pixelated)
	local plateImg = Instance.new("ImageLabel")
	plateImg.Name = "InfoPlate"
	plateImg.Size = UDim2.fromOffset(PLATE_W, PLATE_H)
	plateImg.Position = UDim2.fromOffset(PLATE_X, PLATE_Y)
	plateImg.BackgroundTransparency = 1
	plateImg.ScaleType = Enum.ScaleType.Stretch
	plateImg.ResampleMode = Enum.ResamplerMode.Pixelated
	plateImg.ZIndex = Z_BASE + 2
	RealV7SpriteCache.applySprite(plateImg, "ui_chrome", "info_plate")
	plateImg.Parent = frame

	-- Crisp V7 Furni sprite standing directly on top of `InfoPlate`!
	local furniSprite = Instance.new("ImageLabel")
	furniSprite.Name = "FurniSprite"
	furniSprite.BackgroundTransparency = 1
	furniSprite.ScaleType = Enum.ScaleType.Stretch
	furniSprite.ResampleMode = Enum.ResamplerMode.Pixelated
	furniSprite.ZIndex = Z_BASE + 5
	furniSprite.Parent = frame

	-- Iconic rounded dark-gray nameplate pill with crisp 1px #FFFFFF white border overlapping front corner of pedestal
	local namePill = Instance.new("Frame")
	namePill.Name = "NamePill"
	namePill.Size = UDim2.fromOffset(216, 21)
	namePill.Position = UDim2.fromOffset(6, 78)
	namePill.BackgroundColor3 = Color3.fromRGB(78, 78, 78)
	namePill.BackgroundTransparency = 0.14
	namePill.BorderSizePixel = 0
	namePill.ZIndex = Z_BASE + 11
	namePill.Parent = frame

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(0, 10)
	pillCorner.Parent = namePill

	local pillStroke = Instance.new("UIStroke")
	pillStroke.Color = Color3.fromRGB(255, 255, 255)
	pillStroke.Thickness = 1
	pillStroke.Parent = namePill

	local titleLabel = ClassicTheme.createLabel(
		namePill,
		"FurniTitle",
		"Furniture",
		UDim2.new(1, -28, 1, 0),
		UDim2.fromOffset(10, 0),
		11,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Left
	)
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.ZIndex = Z_BASE + 12

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "Close"
	closeBtn.Text = "×"
	closeBtn.Size = UDim2.fromOffset(18, 18)
	closeBtn.Position = UDim2.new(1, -20, 0, 1)
	closeBtn.BackgroundTransparency = 1
	closeBtn.Font = ClassicTheme.FontBold
	closeBtn.TextSize = 13
	closeBtn.TextColor3 = Color3.fromRGB(232, 232, 232)
	closeBtn.ZIndex = Z_BASE + 13
	closeBtn.Parent = namePill

	-- Crisp white right-aligned Volter description floating directly below the pill (matching image-23.png!)
	local descLabel = ClassicTheme.createLabel(
		frame,
		"Desc",
		"",
		UDim2.fromOffset(210, 30),
		UDim2.fromOffset(10, 103),
		10,
		false,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Right
	)
	descLabel.TextWrapped = true
	descLabel.TextYAlignment = Enum.TextYAlignment.Top
	descLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	descLabel.TextStrokeTransparency = 0.15
	descLabel.ZIndex = Z_BASE + 12

	-- Compact interactive state readout (right-aligned warm gold, only visible for interactive furni)
	local stateLabel = ClassicTheme.createLabel(
		frame,
		"State",
		"",
		UDim2.fromOffset(210, 14),
		UDim2.fromOffset(10, 134),
		9,
		true,
		Color3.fromRGB(255, 224, 110),
		Enum.TextXAlignment.Right
	)
	stateLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	stateLabel.TextStrokeTransparency = 0.15
	stateLabel.ZIndex = Z_BASE + 12

	-- Right-aligned classic command buttons (`Move`, `Rotate`, `Pick up`, plus `Use` when interactive)
	local moveBtn = makeActionBtn(frame, "Move", "Move", 62, UDim2.fromOffset(24, 152), "act_move")
	local rotateBtn = makeActionBtn(frame, "Rotate", "Rotate", 66, UDim2.fromOffset(90, 152), "act_rotate")
	local pickupBtn = makeActionBtn(frame, "Pickup", "Pick up", 62, UDim2.fromOffset(160, 152), "act_delete")
	local useBtn = makeActionBtn(frame, "Use", "Use", 132, UDim2.fromOffset(90, 176), nil)

	local self: StandState = {
		_callbacks = callbacks,
		_frame = frame,
		_selectedItemId = nil,
		_currentData = nil,
		_titleLabel = titleLabel,
		_descLabel = descLabel,
		_stateLabel = stateLabel,
		_furniSprite = furniSprite,
		_useBtn = useBtn,
		_moveBtn = moveBtn,
		_rotateBtn = rotateBtn,
		_pickupBtn = pickupBtn,
	}

	closeBtn.MouseButton1Click:Connect(function()
		self._selectedItemId = nil
		self._currentData = nil
		frame.Visible = false
		callbacks.onClose()
	end)

	useBtn.MouseButton1Click:Connect(function()
		if self._selectedItemId ~= nil then
			callbacks.onToggle(self._selectedItemId)
		end
	end)

	moveBtn.MouseButton1Click:Connect(function()
		local d = self._currentData
		if d ~= nil then
			callbacks.onMove(d.itemId, d.defId, d.dir)
		end
	end)

	rotateBtn.MouseButton1Click:Connect(function()
		local d = self._currentData
		if d ~= nil and d.def ~= nil then
			local dirs = d.def.allowedDirs
			local nextDir = dirs[1] or 0
			for i, allowed in dirs do
				if allowed == d.dir then
					nextDir = dirs[(i % #dirs) + 1]
					break
				end
			end
			callbacks.onRotate(d.itemId, d.x, d.y, nextDir)
		end
	end)

	pickupBtn.MouseButton1Click:Connect(function()
		if self._selectedItemId ~= nil then
			callbacks.onPickup(self._selectedItemId)
		end
	end)

	setmetatable(self :: any, FurniStand)
	return (self :: any) :: FurniStandInstance
end

function FurniStand.showFurni(self: StandState, data: any, canModify: boolean)
	local def = data.def
	if def == nil then
		return
	end
	self._selectedItemId = data.itemId
	self._currentData = data
	self._titleLabel.Text = def.name
	self._descLabel.Text = def.description

	-- Render crisp V7 Furni sprite centered on top of the right-aligned isometric gray pedestal!
	-- Prefer native 1.0x pixel art (zero upscale blur); only scale down cleanly for oversized items.
	local key = resolvePreviewSpriteKey(def.defId, data.dir, data.state)
	local rect = RealV7SpriteCache.applySprite(self._furniSprite, "furni", key)
	if rect ~= nil then
		local maxW = 86
		local maxH = 74
		local scale = math.min(1.0, maxW / math.max(1, rect.w), maxH / math.max(1, rect.h))
		local sw = math.max(16, math.round(rect.w * scale))
		local sh = math.max(16, math.round(rect.h * scale))
		self._furniSprite.Size = UDim2.fromOffset(sw, sh)
		-- Plant sprite bottom cleanly on the center of `info_plate`!
		local baseOffset = if def.isRug then 10 else 2
		local px = math.round(SPRITE_BASE_CX - sw * 0.5)
		local py = math.max(2, SPRITE_BASE_Y + baseOffset - sh)
		self._furniSprite.Position = UDim2.fromOffset(px, py)
		self._furniSprite.Visible = true
	else
		self._furniSprite.Visible = false
	end

	local isInteractive = (def.interactionType ~= "none" and def.stateCount > 1)
	if def.interactionType == "dispenser" then
		local itemName = if def.dispenseItem == "cola"
			then "Habbo Cola"
			elseif def.dispenseItem == "tea" then "Hot Tea"
			elseif def.dispenseItem == "icecream" then "Ice Cream"
			else "Drink"
		self._stateLabel.Text = ""
		self._stateLabel.Visible = false
		setPillText(self._useBtn, "Get " .. itemName)
		self._useBtn.Visible = true
	elseif def.interactionType == "gate" then
		self._stateLabel.Text = if data.state == 1 then "Gate: OPEN" else "Gate: CLOSED"
		self._stateLabel.Visible = true
		setPillText(self._useBtn, if data.state == 1 then "Close Gate" else "Open Gate")
		self._useBtn.Visible = canModify
	elseif def.interactionType == "dice" then
		self._stateLabel.Text = if data.state >= 1 then ("Rolled: " .. tostring(data.state)) else "Click Roll!"
		self._stateLabel.Visible = true
		setPillText(self._useBtn, "Roll Dice")
		self._useBtn.Visible = true
	elseif isInteractive then
		self._stateLabel.Text = if data.state == 1 then "Power: ON" else "Power: OFF"
		self._stateLabel.Visible = true
		setPillText(self._useBtn, if data.state == 1 then "Turn Off" else "Turn On")
		self._useBtn.Visible = true
	else
		self._stateLabel.Text = ""
		self._stateLabel.Visible = false
		self._useBtn.Visible = false
	end

	self._moveBtn.Visible = canModify
	self._rotateBtn.Visible = canModify and #def.allowedDirs > 1
	self._pickupBtn.Visible = canModify
	-- Compact vertical layout when owner controls are hidden (e.g. public room dispensers!)
	if canModify then
		self._useBtn.Position = UDim2.fromOffset(90, 176)
	else
		self._useBtn.Position = UDim2.fromOffset(90, 152)
	end
	self._frame.Visible = true
end

function FurniStand.refreshIfShowing(self: StandState, data: any, canModify: boolean)
	if self._frame.Visible and self._selectedItemId == data.itemId then
		FurniStand.showFurni(self, data, canModify)
	end
end

function FurniStand.getSelectedItemId(self: StandState): string?
	return self._selectedItemId
end

function FurniStand.hide(self: StandState)
	self._selectedItemId = nil
	self._currentData = nil
	self._frame.Visible = false
end

function FurniStand.destroy(self: StandState)
	self._frame:Destroy()
end

return FurniStand
