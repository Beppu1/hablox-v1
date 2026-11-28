--!strict
--[[
	FurniStand.luau
	Classic Habbo bottom-right Furni Stand (analogous to InfoStand for placed furniture).
	Displays item name, owner, description, interactive state, and owner-gated actions:
	  [Use / Roll / Open]  [Move]  [Rotate]  [Pick Up]
]]

local ClassicTheme = require(script.Parent.ClassicTheme)

export type FurniStandCallbacks = {
	onClose: () -> (),
	onMove: (itemId: string, defId: string, dir: number) -> (),
	onRotate: (itemId: string, x: number, y: number, nextDir: number) -> (),
	onPickup: (itemId: string) -> (),
	onToggle: (itemId: string) -> (),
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
	_ownerLabel: TextLabel,
	_descLabel: TextLabel,
	_stateLabel: TextLabel,
	_swatch: Frame,
	_useBtn: TextButton,
	_moveBtn: TextButton,
	_rotateBtn: TextButton,
	_pickupBtn: TextButton,
}

local FurniStand = {}
FurniStand.__index = FurniStand

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

function FurniStand.new(parent: Instance, callbacks: FurniStandCallbacks): FurniStandInstance
	local frame = Instance.new("Frame")
	frame.Name = "FurniStand"
	frame.Size = UDim2.fromOffset(224, 178)
	frame.Position = UDim2.new(1, -236, 1, -234)
	frame.BackgroundColor3 = ClassicTheme.Colors.PanelBg
	frame.BorderColor3 = ClassicTheme.Colors.BorderDark
	frame.BorderSizePixel = 2
	frame.Visible = false
	frame.Active = true
	frame.ZIndex = 690000
	frame.Parent = parent

	local header = Instance.new("Frame")
	header.Size = UDim2.new(1, 0, 0, 22)
	header.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	header.BorderSizePixel = 0
	header.ZIndex = 690001
	header.Parent = frame

	local titleLabel = ClassicTheme.createLabel(
		header,
		"Title",
		"Furni",
		UDim2.new(1, -28, 1, 0),
		UDim2.fromOffset(8, 0),
		12,
		true,
		ClassicTheme.Colors.TitleText
	)
	titleLabel.ZIndex = 690002

	local closeBtn = ClassicTheme.createButton(
		header,
		"Close",
		"X",
		UDim2.fromOffset(18, 16),
		UDim2.new(1, -21, 0, 3),
		ClassicTheme.Colors.RedFull
	)
	closeBtn.TextColor3 = ClassicTheme.Colors.TextLight
	closeBtn.TextSize = 10
	closeBtn.ZIndex = 690002

	local swatch = Instance.new("Frame")
	swatch.Size = UDim2.fromOffset(48, 38)
	swatch.Position = UDim2.fromOffset(10, 30)
	swatch.BackgroundColor3 = ClassicTheme.Colors.PanelInset
	swatch.BorderColor3 = ClassicTheme.Colors.BorderDark
	swatch.BorderSizePixel = 1
	swatch.ZIndex = 690001
	swatch.Parent = frame

	local ownerLabel = ClassicTheme.createLabel(
		frame,
		"Owner",
		"Owner: Habbo",
		UDim2.fromOffset(152, 16),
		UDim2.fromOffset(64, 30),
		10,
		true
	)
	ownerLabel.ZIndex = 690001

	local stateLabel = ClassicTheme.createLabel(
		frame,
		"State",
		"",
		UDim2.fromOffset(152, 16),
		UDim2.fromOffset(64, 48),
		10,
		false,
		ClassicTheme.Colors.TitleBarBg
	)
	stateLabel.ZIndex = 690001

	local descLabel = ClassicTheme.createLabel(
		frame,
		"Desc",
		"",
		UDim2.new(1, -20, 0, 36),
		UDim2.fromOffset(10, 74),
		10,
		false,
		ClassicTheme.Colors.TextMuted
	)
	descLabel.TextWrapped = true
	descLabel.TextYAlignment = Enum.TextYAlignment.Top
	descLabel.ZIndex = 690001

	local useBtn = ClassicTheme.createButton(
		frame,
		"UseBtn",
		"Use",
		UDim2.fromOffset(98, 24),
		UDim2.fromOffset(10, 116),
		ClassicTheme.Colors.GoldAccent
	)
	useBtn.ZIndex = 690002

	local moveBtn = ClassicTheme.createButton(
		frame,
		"MoveBtn",
		"Move",
		UDim2.fromOffset(98, 24),
		UDim2.fromOffset(116, 116)
	)
	moveBtn.ZIndex = 690002

	local rotateBtn = ClassicTheme.createButton(
		frame,
		"RotateBtn",
		"Rotate",
		UDim2.fromOffset(98, 24),
		UDim2.fromOffset(10, 146)
	)
	rotateBtn.ZIndex = 690002

	local pickupBtn = ClassicTheme.createButton(
		frame,
		"PickupBtn",
		"Pick Up",
		UDim2.fromOffset(98, 24),
		UDim2.fromOffset(116, 146),
		ClassicTheme.Colors.ButtonPrimary
	)
	pickupBtn.TextColor3 = ClassicTheme.Colors.TextLight
	pickupBtn.ZIndex = 690002

	local self: StandState = {
		_callbacks = callbacks,
		_frame = frame,
		_selectedItemId = nil,
		_currentData = nil,
		_titleLabel = titleLabel,
		_ownerLabel = ownerLabel,
		_descLabel = descLabel,
		_stateLabel = stateLabel,
		_swatch = swatch,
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
	self._ownerLabel.Text = "Owner: " .. tostring(data.ownerName or "Habbo")
	self._descLabel.Text = def.description
	self._swatch.BackgroundColor3 = rgb(def.primaryRGB)

	local isInteractive = (def.interactionType ~= "none" and def.stateCount > 1)
	if def.interactionType == "gate" then
		self._stateLabel.Text = if data.state == 1 then "State: OPEN" else "State: CLOSED"
		self._useBtn.Text = if data.state == 1 then "Close" else "Open"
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
