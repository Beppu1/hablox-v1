--!strict
--[[
	InfoStand.luau
	Classic 2005-2006 Habbo bottom-right Info Stand (avatar inspection card).
	Appears when clicking any avatar in the room:
	- Shows avatar name, badge emblem, motto (editable inline for self!), and classic action buttons:
	  - Self: Wave, Sit/Stand, Dance (cycles 1-4), Look, Badges
	  - Other: Whisper, Wave, Ignore / Unignore (V7 Ignore List)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local BadgeCatalog = require(Shared.Avatar.BadgeCatalog)
local FigureCodec = require(Shared.Avatar.FigureCodec)
local ClassicTheme = require(script.Parent.ClassicTheme)

export type AvatarInspectData = {
	userId: number,
	name: string,
	figure: string,
	motto: string,
	badgeCode: string,
	badgeVisible: boolean,
	action: string,
	danceStyle: number,
}

export type InfoStandCallbacks = {
	onClose: () -> (),
	onUpdateMotto: (motto: string) -> (),
	onAction: (actionType: string, param: number?) -> (),
	onOpenWardrobe: () -> (),
	onOpenBadges: () -> (),
	onStartWhisper: (userId: number, name: string) -> (),
	onStartTrade: ((userId: number, name: string) -> ())?,
	onAddFriend: ((userId: number, name: string) -> ())?,
	onToggleIgnore: (userId: number, name: string) -> boolean,
	isIgnored: (userId: number) -> boolean,
}

export type InfoStandInstance = {
	showAvatar: (self: InfoStandInstance, data: AvatarInspectData, isSelf: boolean) -> (),
	refreshIfShowing: (self: InfoStandInstance, data: AvatarInspectData, isSelf: boolean) -> (),
	hide: (self: InfoStandInstance) -> (),
	getSelectedUserId: (self: InfoStandInstance) -> number?,
	destroy: (self: InfoStandInstance) -> (),
}

type InfoStandState = {
	_callbacks: InfoStandCallbacks,
	_root: Frame,
	_nameLabel: TextLabel,
	_badgeBox: Frame,
	_badgeText: TextLabel,
	_portraitHead: Frame,
	_portraitHair: Frame,
	_portraitShirt: Frame,
	_mottoLabel: TextLabel,
	_mottoBox: TextBox,
	_mottoSaveBtn: TextButton,
	_selfRow: Frame,
	_otherRow: Frame,
	_sitBtn: TextButton,
	_danceBtn: TextButton,
	_ignoreBtn: TextButton,
	_selectedUserId: number?,
	_selectedName: string,
	_isSelf: boolean,
	_isSitting: boolean,
	_danceIndex: number,
}

local InfoStand = {}
InfoStand.__index = InfoStand

local function rgbColor(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

function InfoStand.new(parent: Instance, callbacks: InfoStandCallbacks): InfoStandInstance
	local root = ClassicTheme.createPanel(
		parent,
		"InfoStand",
		UDim2.fromOffset(232, 168),
		UDim2.new(1, -242, 1, -222),
		ClassicTheme.Colors.WindowBg
	)
	root.Active = true
	root.Visible = false
	root.ZIndex = 580000

	local header = ClassicTheme.createPanel(
		root,
		"Header",
		UDim2.new(1, 0, 0, 22),
		UDim2.fromOffset(0, 0),
		ClassicTheme.Colors.TitleBarBg
	)
	header.ZIndex = 580001

	local nameLabel = ClassicTheme.createLabel(
		header,
		"Name",
		"Habbo",
		UDim2.new(1, -28, 1, 0),
		UDim2.fromOffset(6, 0),
		12,
		true,
		ClassicTheme.Colors.TitleText
	)
	nameLabel.ZIndex = 580002

	local closeBtn = ClassicTheme.createButton(
		header,
		"Close",
		"X",
		UDim2.fromOffset(18, 16),
		UDim2.new(1, -20, 0, 3),
		ClassicTheme.Colors.GoldAccent
	)
	closeBtn.ZIndex = 580002

	-- Mini pixel portrait + badge
	local portrait = ClassicTheme.createPanel(
		root,
		"Portrait",
		UDim2.fromOffset(52, 62),
		UDim2.fromOffset(8, 28),
		Color3.fromRGB(198, 218, 232)
	)
	portrait.ZIndex = 580001

	local portraitShirt = Instance.new("Frame")
	portraitShirt.Size = UDim2.fromOffset(26, 22)
	portraitShirt.Position = UDim2.fromOffset(13, 36)
	portraitShirt.BorderSizePixel = 1
	portraitShirt.BorderColor3 = Color3.fromRGB(24, 24, 24)
	portraitShirt.ZIndex = 580002
	portraitShirt.Parent = portrait

	local portraitHead = Instance.new("Frame")
	portraitHead.Size = UDim2.fromOffset(26, 26)
	portraitHead.Position = UDim2.fromOffset(13, 12)
	portraitHead.BorderSizePixel = 1
	portraitHead.BorderColor3 = Color3.fromRGB(24, 24, 24)
	portraitHead.ZIndex = 580003
	portraitHead.Parent = portrait

	local portraitHair = Instance.new("Frame")
	portraitHair.Size = UDim2.fromOffset(28, 9)
	portraitHair.Position = UDim2.fromOffset(12, 7)
	portraitHair.BorderSizePixel = 1
	portraitHair.BorderColor3 = Color3.fromRGB(24, 24, 24)
	portraitHair.ZIndex = 580004
	portraitHair.Parent = portrait

	local badgeBox = ClassicTheme.createPanel(
		root,
		"Badge",
		UDim2.fromOffset(36, 22),
		UDim2.fromOffset(68, 28),
		ClassicTheme.Colors.GoldAccent
	)
	badgeBox.ZIndex = 580001

	local badgeText = ClassicTheme.createLabel(
		badgeBox,
		"Code",
		"NEW",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		10,
		true,
		ClassicTheme.Colors.BorderDark,
		Enum.TextXAlignment.Center
	)
	badgeText.ZIndex = 580002

	local mottoTitle = ClassicTheme.createLabel(
		root,
		"MottoHdr",
		"Motto:",
		UDim2.fromOffset(110, 14),
		UDim2.fromOffset(68, 54),
		10,
		true,
		ClassicTheme.Colors.TextMuted
	)
	mottoTitle.ZIndex = 580001

	local mottoLabel = ClassicTheme.createLabel(
		root,
		"MottoText",
		"",
		UDim2.fromOffset(156, 34),
		UDim2.fromOffset(68, 68),
		10,
		false,
		ClassicTheme.Colors.TextDark
	)
	mottoLabel.TextWrapped = true
	mottoLabel.ZIndex = 580001

	local mottoBox = ClassicTheme.createTextBox(
		root,
		"MottoInput",
		"Enter your motto...",
		UDim2.fromOffset(118, 22),
		UDim2.fromOffset(68, 68)
	)
	mottoBox.TextSize = 10
	mottoBox.ZIndex = 580002
	mottoBox.Visible = false

	local mottoSaveBtn = ClassicTheme.createButton(
		root,
		"MottoSave",
		"OK",
		UDim2.fromOffset(34, 22),
		UDim2.fromOffset(190, 68),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	mottoSaveBtn.ZIndex = 580002
	mottoSaveBtn.Visible = false

	-- Self actions row
	local selfRow = Instance.new("Frame")
	selfRow.Name = "SelfActions"
	selfRow.BackgroundTransparency = 1
	selfRow.Size = UDim2.new(1, -16, 0, 56)
	selfRow.Position = UDim2.fromOffset(8, 104)
	selfRow.ZIndex = 580001
	selfRow.Visible = false
	selfRow.Parent = root

	local waveSelfBtn = ClassicTheme.createButton(selfRow, "Wave", "Wave", UDim2.fromOffset(68, 24), UDim2.fromOffset(0, 0))
	waveSelfBtn.ZIndex = 580002
	local sitBtn = ClassicTheme.createButton(selfRow, "Sit", "Sit", UDim2.fromOffset(68, 24), UDim2.fromOffset(74, 0))
	sitBtn.ZIndex = 580002
	local danceBtn = ClassicTheme.createButton(selfRow, "Dance", "Dance", UDim2.fromOffset(68, 24), UDim2.fromOffset(148, 0))
	danceBtn.ZIndex = 580002

	local lookBtn = ClassicTheme.createButton(
		selfRow,
		"Look",
		"Change Look",
		UDim2.fromOffset(105, 24),
		UDim2.fromOffset(0, 30),
		ClassicTheme.Colors.GoldAccent
	)
	lookBtn.ZIndex = 580002
	local badgeBtn = ClassicTheme.createButton(
		selfRow,
		"Badges",
		"My Badges",
		UDim2.fromOffset(105, 24),
		UDim2.fromOffset(111, 30),
		ClassicTheme.Colors.ButtonBg
	)
	badgeBtn.ZIndex = 580002

	-- Other player actions row (Milestone 4: Whisper, Trade, +Friend, Ignore)
	local otherRow = Instance.new("Frame")
	otherRow.Name = "OtherActions"
	otherRow.BackgroundTransparency = 1
	otherRow.Size = UDim2.new(1, -16, 0, 56)
	otherRow.Position = UDim2.fromOffset(8, 104)
	otherRow.ZIndex = 580001
	otherRow.Visible = false
	otherRow.Parent = root

	local whisperBtn = ClassicTheme.createButton(
		otherRow,
		"Whisper",
		"Whisper",
		UDim2.fromOffset(105, 24),
		UDim2.fromOffset(0, 0),
		ClassicTheme.Colors.GoldAccent
	)
	whisperBtn.ZIndex = 580002

	local tradeBtn = ClassicTheme.createButton(
		otherRow,
		"Trade",
		"Trade",
		UDim2.fromOffset(105, 24),
		UDim2.fromOffset(111, 0),
		Color3.fromRGB(238, 224, 174)
	)
	tradeBtn.ZIndex = 580002

	local friendBtn = ClassicTheme.createButton(
		otherRow,
		"AddFriend",
		"+ Friend",
		UDim2.fromOffset(105, 24),
		UDim2.fromOffset(0, 30),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	friendBtn.ZIndex = 580002

	local ignoreBtn = ClassicTheme.createButton(
		otherRow,
		"Ignore",
		"Ignore",
		UDim2.fromOffset(105, 24),
		UDim2.fromOffset(111, 30),
		ClassicTheme.Colors.ButtonBg
	)
	ignoreBtn.ZIndex = 580002

	local self: InfoStandState = {
		_callbacks = callbacks,
		_root = root,
		_nameLabel = nameLabel,
		_badgeBox = badgeBox,
		_badgeText = badgeText,
		_portraitHead = portraitHead,
		_portraitHair = portraitHair,
		_portraitShirt = portraitShirt,
		_mottoLabel = mottoLabel,
		_mottoBox = mottoBox,
		_mottoSaveBtn = mottoSaveBtn,
		_selfRow = selfRow,
		_otherRow = otherRow,
		_sitBtn = sitBtn,
		_danceBtn = danceBtn,
		_ignoreBtn = ignoreBtn,
		_selectedUserId = nil,
		_selectedName = "",
		_isSelf = false,
		_isSitting = false,
		_danceIndex = 0,
	}

	closeBtn.MouseButton1Click:Connect(function()
		root.Visible = false
		self._selectedUserId = nil
		callbacks.onClose()
	end)

	local function submitMotto()
		callbacks.onUpdateMotto(mottoBox.Text)
	end
	mottoSaveBtn.MouseButton1Click:Connect(submitMotto)
	mottoBox.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitMotto()
		end
	end)

	waveSelfBtn.MouseButton1Click:Connect(function()
		callbacks.onAction("wave", nil)
	end)
	tradeBtn.MouseButton1Click:Connect(function()
		if self._selectedUserId ~= nil and callbacks.onStartTrade ~= nil then
			callbacks.onStartTrade(self._selectedUserId, self._selectedName)
		end
	end)
	friendBtn.MouseButton1Click:Connect(function()
		if self._selectedUserId ~= nil and callbacks.onAddFriend ~= nil then
			callbacks.onAddFriend(self._selectedUserId, self._selectedName)
		end
	end)

	sitBtn.MouseButton1Click:Connect(function()
		if self._isSitting then
			callbacks.onAction("stand", nil)
		else
			callbacks.onAction("sit", nil)
		end
	end)

	danceBtn.MouseButton1Click:Connect(function()
		if self._danceIndex >= 4 then
			self._danceIndex = 0
			callbacks.onAction("stand", nil)
		else
			self._danceIndex += 1
			callbacks.onAction("dance", self._danceIndex)
		end
	end)

	lookBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenWardrobe()
	end)
	badgeBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenBadges()
	end)

	whisperBtn.MouseButton1Click:Connect(function()
		if self._selectedUserId ~= nil then
			callbacks.onStartWhisper(self._selectedUserId, self._selectedName)
		end
	end)

	ignoreBtn.MouseButton1Click:Connect(function()
		if self._selectedUserId ~= nil then
			local nowIgnored = callbacks.onToggleIgnore(self._selectedUserId, self._selectedName)
			ignoreBtn.Text = if nowIgnored then "Unignore" else "Ignore"
		end
	end)

	setmetatable(self :: any, InfoStand)
	return (self :: any) :: InfoStandInstance
end

local function populate(self: InfoStandState, data: AvatarInspectData, isSelf: boolean)
	self._selectedUserId = data.userId
	self._selectedName = data.name
	self._isSelf = isSelf
	self._isSitting = (data.action == "sit")
	self._danceIndex = if data.action == "dance" then math.max(1, data.danceStyle) else 0

	self._nameLabel.Text = data.name

	local parsed = FigureCodec.decode(data.figure) or FigureCodec.decode(FigureCodec.DEFAULT_FIGURE_M)
	assert(parsed ~= nil, "default figure valid")
	self._portraitHair.BackgroundColor3 = rgbColor(FigureCodec.resolvePartRGB("hr", parsed.hr.colorId))
	self._portraitHead.BackgroundColor3 = rgbColor(FigureCodec.resolvePartRGB("hd", parsed.hd.colorId))
	self._portraitShirt.BackgroundColor3 = rgbColor(FigureCodec.resolvePartRGB("ch", parsed.ch.colorId))

	local showBadge = data.badgeVisible and data.badgeCode ~= ""
	self._badgeBox.Visible = showBadge
	if showBadge then
		local def = BadgeCatalog.get(data.badgeCode)
		if def ~= nil then
			self._badgeBox.BackgroundColor3 = rgbColor(def.bgRGB)
			self._badgeBox.BorderColor3 = rgbColor(def.borderRGB)
			self._badgeText.Text = def.glyph
			self._badgeText.TextColor3 = rgbColor(def.fgRGB)
		else
			self._badgeBox.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
			self._badgeText.Text = data.badgeCode
		end
	end

	self._mottoLabel.Visible = not isSelf
	self._mottoBox.Visible = isSelf
	self._mottoSaveBtn.Visible = isSelf
	if isSelf then
		if not self._mottoBox:IsFocused() then
			self._mottoBox.Text = data.motto
		end
	else
		self._mottoLabel.Text = if data.motto ~= "" then data.motto else "(No motto)"
	end

	self._selfRow.Visible = isSelf
	self._otherRow.Visible = not isSelf
	if isSelf then
		self._sitBtn.Text = if self._isSitting then "Stand" else "Sit"
		self._danceBtn.Text = if self._danceIndex > 0 then string.format("Dance %d", self._danceIndex) else "Dance"
	else
		local ignored = self._callbacks.isIgnored(data.userId)
		self._ignoreBtn.Text = if ignored then "Unignore" else "Ignore"
	end
end

function InfoStand.showAvatar(self: InfoStandState, data: AvatarInspectData, isSelf: boolean)
	populate(self, data, isSelf)
	self._root.Visible = true
end

function InfoStand.refreshIfShowing(self: InfoStandState, data: AvatarInspectData, isSelf: boolean)
	if self._root.Visible and self._selectedUserId == data.userId then
		populate(self, data, isSelf)
	end
end

function InfoStand.hide(self: InfoStandState)
	self._root.Visible = false
	self._selectedUserId = nil
end

function InfoStand.getSelectedUserId(self: InfoStandState): number?
	return if self._root.Visible then self._selectedUserId else nil
end

function InfoStand.destroy(self: InfoStandState)
	self._root:Destroy()
end

return InfoStand
