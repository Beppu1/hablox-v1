--!strict
--[[
	FurniStand.luau
	Authentic 1:1 2005-2007 Habbo Hotel Floating Furni InfoStand
	(exact `info_stand.window` + `object_interface.window` from hh_room.cst!):
	- Floating isometric stone tile (`info_plate`, 94x50) in bottom-right above toolbar
	- Real V7 furni sprite resting cleanly on top of the isometric tile!
	- Translucent dark rounded name pill (`info_name_bg`, 162x19)
	- Translucent dark description & state box (`info_stand_txt_bg`, 160x36)
	- Detached classic command buttons (`Move` with `act_move`, `Rotate` with `act_rotate`,
	  `Pick up` with `act_delete`, plus `Use/Roll/Open` when interactive)!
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

local function makeActionBtn(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2,
	pos: UDim2,
	iconKey: string?,
	bgColor: Color3?,
	fgColor: Color3?
): TextButton
	local btn = ClassicTheme.createButton(
		parent,
		name,
		if iconKey ~= nil then ("   " .. text) else text,
		size,
		pos,
		bgColor or Color3.fromRGB(232, 232, 232),
		fgColor or Color3.fromRGB(0, 0, 0)
	)
	btn.TextSize = 10
	btn.ZIndex = 108

	if iconKey ~= nil then
		local ico = Instance.new("ImageLabel")
		ico.Name = "ActIcon"
		ico.Size = UDim2.fromOffset(12, 12)
		ico.Position = UDim2.fromOffset(4, 3)
		ico.BackgroundTransparency = 1
		ico.ZIndex = 109
		RealV7SpriteCache.applySprite(ico, "ui_chrome", iconKey)
		ico.Parent = btn
	end
	return btn
end

function FurniStand.new(parent: Instance, callbacks: FurniStandCallbacks): FurniStandInstance
	-- Floating transparent container in bottom-right above the 54px bottom bar
	local frame = Instance.new("Frame")
	frame.Name = "FurniInfoStand"
	frame.Size = UDim2.fromOffset(192, 224)
	frame.Position = UDim2.new(1, -200, 1, -284)
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.ZIndex = 100
	frame.Parent = parent

	-- Floating isometric stone tile (`info_plate`, 94x50)
	local plateImg = Instance.new("ImageLabel")
	plateImg.Name = "InfoPlate"
	plateImg.Size = UDim2.fromOffset(94, 50)
	plateImg.Position = UDim2.fromOffset(50, 62)
	plateImg.BackgroundTransparency = 1
	plateImg.ZIndex = 101
	RealV7SpriteCache.applySprite(plateImg, "ui_chrome", "info_plate")
	plateImg.Parent = frame

	-- Real V7 Furni Sprite resting on top of the isometric tile!
	local spriteStage = Instance.new("Frame")
	spriteStage.Name = "FurniStage"
	spriteStage.Size = UDim2.fromOffset(112, 92)
	spriteStage.Position = UDim2.fromOffset(40, 12)
	spriteStage.BackgroundTransparency = 1
	spriteStage.ZIndex = 102
	spriteStage.Parent = frame

	local furniSprite = Instance.new("ImageLabel")
	furniSprite.Name = "FurniSprite"
	furniSprite.BackgroundTransparency = 1
	furniSprite.ZIndex = 103
	furniSprite.Parent = spriteStage

	-- Real `info_name_bg` (translucent dark rounded name pill)
	local namePill = Instance.new("Frame")
	namePill.Name = "NamePill"
	namePill.Size = UDim2.fromOffset(180, 20)
	namePill.Position = UDim2.fromOffset(6, 102)
	namePill.BackgroundTransparency = 1
	namePill.ZIndex = 111
	namePill.Parent = frame

	local nameBg = Instance.new("ImageLabel")
	nameBg.Size = UDim2.fromScale(1, 1)
	nameBg.BackgroundTransparency = 1
	nameBg.ImageTransparency = 0.18
	nameBg.ZIndex = 111
	RealV7SpriteCache.applySprite(nameBg, "ui_chrome", "info_name_bg")
	nameBg.Parent = namePill

	local titleLabel = ClassicTheme.createLabel(
		namePill,
		"FurniTitle",
		"Furniture",
		UDim2.new(1, -24, 1, 0),
		UDim2.fromOffset(10, 0),
		11,
		true,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Center
	)
	titleLabel.ZIndex = 112

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "Close"
	closeBtn.Text = "×"
	closeBtn.Size = UDim2.fromOffset(16, 16)
	closeBtn.Position = UDim2.new(1, -18, 0, 2)
	closeBtn.BackgroundTransparency = 1
	closeBtn.Font = ClassicTheme.FontBold
	closeBtn.TextSize = 13
	closeBtn.TextColor3 = Color3.fromRGB(220, 220, 220)
	closeBtn.ZIndex = 113
	closeBtn.Parent = namePill

	-- Real `info_stand_txt_bg` (translucent dark info & state box)
	local descWrap = Instance.new("Frame")
	descWrap.Name = "DescWrap"
	descWrap.Size = UDim2.fromOffset(178, 38)
	descWrap.Position = UDim2.fromOffset(7, 124)
	descWrap.BackgroundTransparency = 1
	descWrap.ZIndex = 111
	descWrap.Parent = frame

	local descBg = Instance.new("ImageLabel")
	descBg.Size = UDim2.fromScale(1, 1)
	descBg.BackgroundTransparency = 1
	descBg.ImageTransparency = 0.25
	descBg.ZIndex = 111
	RealV7SpriteCache.applySprite(descBg, "ui_chrome", "info_stand_txt_bg")
	descBg.Parent = descWrap

	local descLabel = ClassicTheme.createLabel(
		descWrap,
		"Desc",
		"",
		UDim2.new(1, -10, 0, 22),
		UDim2.fromOffset(5, 2),
		9,
		false,
		Color3.fromRGB(236, 236, 236),
		Enum.TextXAlignment.Right
	)
	descLabel.TextWrapped = true
	descLabel.ZIndex = 112

	local stateLabel = ClassicTheme.createLabel(
		descWrap,
		"State",
		"",
		UDim2.new(1, -10, 0, 12),
		UDim2.fromOffset(5, 24),
		9,
		true,
		Color3.fromRGB(255, 224, 110),
		Enum.TextXAlignment.Right
	)
	stateLabel.ZIndex = 112

	-- Detached classic `object_interface.window` command buttons (`Move`, `Rotate`, `Pick up`, `Use`)!
	local moveBtn = makeActionBtn(frame, "Move", "Move", UDim2.fromOffset(58, 19), UDim2.fromOffset(6, 166), "act_move")
	local rotateBtn = makeActionBtn(frame, "Rotate", "Rotate", UDim2.fromOffset(60, 19), UDim2.fromOffset(67, 166), "act_rotate")
	local pickupBtn = makeActionBtn(frame, "Pickup", "Pick up", UDim2.fromOffset(58, 19), UDim2.fromOffset(130, 166), "act_delete")

	local useBtn = makeActionBtn(
		frame,
		"Use",
		"Use",
		UDim2.fromOffset(182, 20),
		UDim2.fromOffset(6, 189),
		nil,
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)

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
	self._descLabel.Text = string.format("%s · %s", tostring(data.ownerName or "Habbo"), def.description)

	-- Render real V7 Furni sprite centered on top of `info_plate`!
	local key = string.format("%s_%d_%d", def.defId, data.dir or 2, data.state or 0)
	if RealV7SpriteCache.getRect("furni", key) == nil then
		key = def.defId .. "_2_0"
	end
	if RealV7SpriteCache.getRect("furni", key) == nil then
		key = def.defId .. "_0_0"
	end
	local rect = RealV7SpriteCache.applySprite(self._furniSprite, "furni", key)
	if rect ~= nil then
		local scale = math.min(96 / math.max(1, rect.w), 82 / math.max(1, rect.h), 1.25)
		local sw = math.max(16, math.round(rect.w * scale))
		local sh = math.max(16, math.round(rect.h * scale))
		self._furniSprite.Size = UDim2.fromOffset(sw, sh)
		self._furniSprite.Position = UDim2.fromOffset(math.floor((112 - sw) * 0.5), math.max(2, 84 - sh))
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
		self._stateLabel.Text = "Dispenser · Click to grab!"
		self._useBtn.Text = "Get " .. itemName
		self._useBtn.Visible = true
	elseif def.interactionType == "gate" then
		self._stateLabel.Text = if data.state == 1 then "State: OPEN" else "State: CLOSED"
		self._useBtn.Text = if data.state == 1 then "Close Gate" else "Open Gate"
		self._useBtn.Visible = canModify
	elseif def.interactionType == "dice" then
		self._stateLabel.Text = if data.state >= 1 then ("Rolled: " .. tostring(data.state)) else "Click Roll!"
		self._useBtn.Text = "Roll Dice"
		self._useBtn.Visible = true
	elseif isInteractive then
		self._stateLabel.Text = if data.state == 1 then "Power: ON" else "Power: OFF"
		self._useBtn.Text = if data.state == 1 then "Turn Off" else "Turn On"
		self._useBtn.Visible = true
	else
		self._stateLabel.Text = string.format("%dx%d · %s", def.width, def.length, def.category)
		self._useBtn.Visible = false
	end

	self._moveBtn.Visible = canModify
	self._rotateBtn.Visible = canModify and #def.allowedDirs > 1
	self._pickupBtn.Visible = canModify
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
