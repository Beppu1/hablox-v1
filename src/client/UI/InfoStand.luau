--!strict
--[[
	InfoStand.luau
	Authentic 1:1 2005-2007 Habbo Hotel Floating InfoStand
	(exact layout & bitmaps from hh_room.cst `info_stand.window` + `object_interface.window`
	+ Habborator Infomatic reference):
	- Floating isometric stone tile (`info_plate`, 94x50) — NO clunky opaque box!
	- Real layered V7 Habbo avatar standing directly on the isometric tile!
	- Equipped classic badge top-right of the tile
	- Translucent dark rounded name pill (`info_name_bg`, 162x19) overlapping tile front
	- Translucent dark motto box (`info_stand_txt_bg`, 160x36) with inline edit for self
	- Detached classic bottom-right command buttons (`Wave` with `act_wave`, `Dance` with `act_dance`,
	  `Sit`, `Look`, `Badge`, or `Whisper`, `Ignore` for other Habbos)!
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local BadgeCatalog = require(Shared.Avatar.BadgeCatalog)
local FigureCodec = require(Shared.Avatar.FigureCodec)
local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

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
	onUpdateMotto: (newMotto: string) -> (),
	onAction: (action: string, danceStyle: number?) -> (),
	onOpenWardrobe: () -> (),
	onOpenBadges: () -> (),
	onStartWhisper: (targetUserId: number, targetName: string) -> (),
	onToggleIgnore: (targetUserId: number, targetName: string) -> boolean,
	isIgnored: (targetUserId: number) -> boolean,
}

export type InfoStandInstance = {
	showAvatar: (self: InfoStandInstance, data: AvatarInspectData, isSelf: boolean) -> (),
	refreshIfShowing: (self: InfoStandInstance, data: AvatarInspectData, isSelf: boolean) -> (),
	hide: (self: InfoStandInstance) -> (),
	getSelectedUserId: (self: InfoStandInstance) -> number?,
	destroy: (self: InfoStandInstance) -> (),
}

type AvatarPreviewLayer = {
	part: string,
	key: string,
	img: ImageLabel,
}

type InfoStandState = {
	_root: Frame,
	_callbacks: InfoStandCallbacks,
	_selectedUserId: number?,
	_selectedName: string,
	_isSelf: boolean,
	_isSitting: boolean,
	_danceIndex: number,
	_nameLabel: TextLabel,
	_avatarLayers: { AvatarPreviewLayer },
	_badgeBox: Frame,
	_badgeImg: ImageLabel,
	_badgeText: TextLabel,
	_mottoLabel: TextLabel,
	_mottoBox: TextBox,
	_mottoSaveBtn: TextButton,
	_selfRow: Frame,
	_otherRow: Frame,
	_sitBtn: TextButton,
	_danceBtn: TextButton,
	_ignoreBtn: TextButton,
}

local InfoStand = {}
InfoStand.__index = InfoStand

local function rgbColor(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function makeDetachedActionBtn(
	parent: Instance,
	name: string,
	labelText: string,
	size: UDim2,
	pos: UDim2,
	iconKey: string?,
	bgColor: Color3?
): TextButton
	local btn = ClassicTheme.createButton(
		parent,
		name,
		if iconKey ~= nil then ("   " .. labelText) else labelText,
		size,
		pos,
		bgColor or Color3.fromRGB(232, 232, 232),
		Color3.fromRGB(0, 0, 0)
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

function InfoStand.new(parent: Instance, callbacks: InfoStandCallbacks): InfoStandInstance
	-- Floating transparent container in bottom-right right above the 54px bottom bar!
	local root = Instance.new("Frame")
	root.Name = "InfoStand"
	root.Size = UDim2.fromOffset(192, 224)
	root.Position = UDim2.new(1, -200, 1, -284)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ZIndex = 100
	root.Visible = false
	root.Parent = parent

	-- =========================================================================
	-- FLOATING ISOMETRIC STONE TILE (`info_plate`, 94x50 from hh_room.cst!)
	-- =========================================================================
	local plateImg = Instance.new("ImageLabel")
	plateImg.Name = "InfoPlate"
	plateImg.Size = UDim2.fromOffset(94, 50)
	plateImg.Position = UDim2.fromOffset(50, 62)
	plateImg.BackgroundTransparency = 1
	plateImg.ZIndex = 101
	RealV7SpriteCache.applySprite(plateImg, "ui_chrome", "info_plate")
	plateImg.Parent = root

	-- Real layered V7 Habbo avatar standing right on top of `info_plate`!
	local avatarStage = Instance.new("Frame")
	avatarStage.Name = "AvatarStage"
	avatarStage.Size = UDim2.fromOffset(90, 108)
	avatarStage.Position = UDim2.fromOffset(52, 0)
	avatarStage.BackgroundTransparency = 1
	avatarStage.ZIndex = 102
	avatarStage.Parent = root

	local layerSpecs = {
		{ part = "lh", key = "std_lh_001_2_0", z = 102 },
		{ part = "ls", key = "std_ls_001_2_0", z = 103 },
		{ part = "bd", key = "std_bd_001_2_0", z = 104 },
		{ part = "sh", key = "std_sh_001_2_0", z = 105 },
		{ part = "lg", key = "std_lg_001_2_0", z = 106 },
		{ part = "ch", key = "std_ch_001_2_0", z = 107 },
		{ part = "hd", key = "std_hd_001_2_0", z = 108 },
		{ part = "fc", key = "std_fc_001_2_0", z = 109 },
		{ part = "ey", key = "std_ey_001_2_0", z = 110 },
		{ part = "hr", key = "std_hr_001_2_0", z = 111 },
		{ part = "rh", key = "std_rh_001_2_0", z = 112 },
		{ part = "rs", key = "std_rs_001_2_0", z = 113 },
	}
	local avatarLayers: { AvatarPreviewLayer } = {}
	for _, spec in layerSpecs do
		local img = Instance.new("ImageLabel")
		img.Name = "Part_" .. spec.part
		img.BackgroundTransparency = 1
		img.ZIndex = spec.z
		local rect = RealV7SpriteCache.applySprite(img, "avatars", spec.key)
		if rect ~= nil then
			img.Size = UDim2.fromOffset(rect.w, rect.h)
			img.Position = UDim2.fromOffset(45 - rect.ax, 92 - rect.ay)
		end
		img.Parent = avatarStage
		table.insert(avatarLayers, { part = spec.part, key = spec.key, img = img })
	end

	-- Equipped classic badge floating top-right of the avatar tile (real V7 pixel-art badge!)
	local badgeBox = Instance.new("Frame")
	badgeBox.Name = "BadgeBox"
	badgeBox.Size = UDim2.fromOffset(38, 42)
	badgeBox.Position = UDim2.fromOffset(146, 32)
	badgeBox.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
	badgeBox.BackgroundTransparency = 1
	badgeBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
	badgeBox.BorderSizePixel = 0
	badgeBox.ZIndex = 105
	badgeBox.Visible = false
	badgeBox.Parent = root

	local badgeImg = Instance.new("ImageLabel")
	badgeImg.Name = "RealBadgeSprite"
	badgeImg.Size = UDim2.fromOffset(33, 39)
	badgeImg.Position = UDim2.fromOffset(2, 1)
	badgeImg.BackgroundTransparency = 1
	badgeImg.ZIndex = 106
	badgeImg.Visible = false
	badgeImg.Parent = badgeBox

	local badgeText = ClassicTheme.createLabel(
		badgeBox,
		"BadgeGlyph",
		"HC",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		12,
		true,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Center
	)
	badgeText.ZIndex = 106

	-- =========================================================================
	-- REAL `info_name_bg` (162x19 translucent dark rounded caption pill!)
	-- =========================================================================
	local namePill = Instance.new("Frame")
	namePill.Name = "NamePill"
	namePill.Size = UDim2.fromOffset(180, 20)
	namePill.Position = UDim2.fromOffset(6, 102)
	namePill.BackgroundTransparency = 1
	namePill.ZIndex = 111
	namePill.Parent = root

	local nameBg = Instance.new("ImageLabel")
	nameBg.Size = UDim2.fromScale(1, 1)
	nameBg.BackgroundTransparency = 1
	nameBg.ImageTransparency = 0.18
	nameBg.ZIndex = 111
	RealV7SpriteCache.applySprite(nameBg, "ui_chrome", "info_name_bg")
	nameBg.Parent = namePill

	local nameLabel = ClassicTheme.createLabel(
		namePill,
		"AvatarName",
		"Habbo",
		UDim2.new(1, -24, 1, 0),
		UDim2.fromOffset(10, 0),
		11,
		true,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Center
	)
	nameLabel.ZIndex = 112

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

	-- =========================================================================
	-- REAL `info_stand_txt_bg` (160x36 dark translucent motto area!)
	-- =========================================================================
	local mottoWrap = Instance.new("Frame")
	mottoWrap.Name = "MottoWrap"
	mottoWrap.Size = UDim2.fromOffset(178, 38)
	mottoWrap.Position = UDim2.fromOffset(7, 124)
	mottoWrap.BackgroundTransparency = 1
	mottoWrap.ZIndex = 111
	mottoWrap.Parent = root

	local mottoBg = Instance.new("ImageLabel")
	mottoBg.Size = UDim2.fromScale(1, 1)
	mottoBg.BackgroundTransparency = 1
	mottoBg.ImageTransparency = 0.25
	mottoBg.ZIndex = 111
	RealV7SpriteCache.applySprite(mottoBg, "ui_chrome", "info_stand_txt_bg")
	mottoBg.Parent = mottoWrap

	local mottoLabel = ClassicTheme.createLabel(
		mottoWrap,
		"MottoText",
		"",
		UDim2.new(1, -10, 1, -6),
		UDim2.fromOffset(5, 3),
		10,
		false,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Right
	)
	mottoLabel.TextWrapped = true
	mottoLabel.ZIndex = 112

	local mottoBox = ClassicTheme.createTextBox(
		mottoWrap,
		"MottoEdit",
		"Edit your motto...",
		UDim2.fromOffset(132, 22),
		UDim2.fromOffset(5, 8)
	)
	mottoBox.Visible = false
	mottoBox.ZIndex = 112

	local mottoSaveBtn = ClassicTheme.createButton(
		mottoWrap,
		"MottoSave",
		"OK",
		UDim2.fromOffset(32, 22),
		UDim2.fromOffset(141, 8),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	mottoSaveBtn.TextSize = 10
	mottoSaveBtn.Visible = false
	mottoSaveBtn.ZIndex = 112

	-- =========================================================================
	-- DETACHED COMMAND BUTTONS (EXACT `object_interface.window`!)
	-- =========================================================================
	local selfRow = Instance.new("Frame")
	selfRow.Name = "SelfActions"
	selfRow.Size = UDim2.fromOffset(180, 44)
	selfRow.Position = UDim2.fromOffset(6, 166)
	selfRow.BackgroundTransparency = 1
	selfRow.ZIndex = 107
	selfRow.Parent = root

	local waveBtn = makeDetachedActionBtn(selfRow, "Wave", "Wave", UDim2.fromOffset(58, 19), UDim2.fromOffset(0, 0), "act_wave")
	local sitBtn = makeDetachedActionBtn(selfRow, "Sit", "Sit", UDim2.fromOffset(56, 19), UDim2.fromOffset(61, 0), nil)
	local danceBtn = makeDetachedActionBtn(selfRow, "Dance", "Dance", UDim2.fromOffset(60, 19), UDim2.fromOffset(120, 0), "act_dance")

	local lookBtn = makeDetachedActionBtn(selfRow, "Look", "Change Look", UDim2.fromOffset(92, 19), UDim2.fromOffset(0, 23), nil, ClassicTheme.Colors.GoldAccent)
	local badgeBtn = makeDetachedActionBtn(selfRow, "Badges", "Badges", UDim2.fromOffset(85, 19), UDim2.fromOffset(95, 23), nil)

	local otherRow = Instance.new("Frame")
	otherRow.Name = "OtherActions"
	otherRow.Size = UDim2.fromOffset(180, 24)
	otherRow.Position = UDim2.fromOffset(6, 166)
	otherRow.BackgroundTransparency = 1
	otherRow.Visible = false
	otherRow.ZIndex = 107
	otherRow.Parent = root

	local whisperBtn = makeDetachedActionBtn(otherRow, "Whisper", "Whisper", UDim2.fromOffset(88, 20), UDim2.fromOffset(0, 0), nil, ClassicTheme.Colors.GoldAccent)
	local ignoreBtn = makeDetachedActionBtn(otherRow, "Ignore", "Ignore", UDim2.fromOffset(88, 20), UDim2.fromOffset(92, 0), nil)

	local self: InfoStandState = {
		_root = root,
		_callbacks = callbacks,
		_selectedUserId = nil,
		_selectedName = "",
		_isSelf = false,
		_isSitting = false,
		_danceIndex = 0,
		_nameLabel = nameLabel,
		_avatarLayers = avatarLayers,
		_badgeBox = badgeBox,
		_badgeImg = badgeImg,
		_badgeText = badgeText,
		_mottoLabel = mottoLabel,
		_mottoBox = mottoBox,
		_mottoSaveBtn = mottoSaveBtn,
		_selfRow = selfRow,
		_otherRow = otherRow,
		_sitBtn = sitBtn,
		_danceBtn = danceBtn,
		_ignoreBtn = ignoreBtn,
	}

	closeBtn.MouseButton1Click:Connect(function()
		root.Visible = false
		self._selectedUserId = nil
	end)

	local function commitMotto()
		if self._isSelf then
			callbacks.onUpdateMotto(mottoBox.Text)
		end
	end
	mottoSaveBtn.MouseButton1Click:Connect(commitMotto)
	mottoBox.FocusLost:Connect(function(enterPressed)
		if enterPressed then
			commitMotto()
		end
	end)

	waveBtn.MouseButton1Click:Connect(function()
		callbacks.onAction("wave", nil)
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

	-- Tint real V7 Habbo avatar layers standing on `info_plate`!
	local parsed = FigureCodec.decode(data.figure) or FigureCodec.decode(FigureCodec.DEFAULT_FIGURE_M)
	if parsed ~= nil then
		local skinColor = rgbColor(FigureCodec.resolvePartRGB("hd", parsed.hd.colorId))
		local hairColor = rgbColor(FigureCodec.resolvePartRGB("hr", parsed.hr.colorId))
		local shirtColor = rgbColor(FigureCodec.resolvePartRGB("ch", parsed.ch.colorId))
		local legColor = rgbColor(FigureCodec.resolvePartRGB("lg", parsed.lg.colorId))
		local shoeColor = rgbColor(FigureCodec.resolvePartRGB("sh", parsed.sh.colorId))

		for _, layer in self._avatarLayers do
			if layer.part == "hr" then
				layer.img.ImageColor3 = hairColor
			elseif layer.part == "ch" or layer.part == "ls" or layer.part == "rs" then
				layer.img.ImageColor3 = shirtColor
			elseif layer.part == "lg" then
				layer.img.ImageColor3 = legColor
			elseif layer.part == "sh" then
				layer.img.ImageColor3 = shoeColor
			elseif layer.part == "hd" or layer.part == "bd" or layer.part == "fc" or layer.part == "lh" or layer.part == "rh" then
				layer.img.ImageColor3 = skinColor
			else
				layer.img.ImageColor3 = Color3.fromRGB(255, 255, 255)
			end
		end
	end

	local showBadge = data.badgeVisible and data.badgeCode ~= ""
	self._badgeBox.Visible = showBadge
	if showBadge then
		local spriteKey = BadgeCatalog.getSpriteKey(data.badgeCode)
		local rect = if spriteKey ~= nil
			then RealV7SpriteCache.applySprite(self._badgeImg, "ui_chrome", spriteKey)
			else nil
		if rect ~= nil then
			self._badgeImg.Size = UDim2.fromOffset(math.min(36, rect.w), math.min(40, rect.h))
			self._badgeImg.Visible = true
			self._badgeText.Visible = false
			self._badgeBox.BackgroundTransparency = 1
			self._badgeBox.BorderSizePixel = 0
		else
			self._badgeImg.Visible = false
			self._badgeText.Visible = true
			self._badgeBox.BackgroundTransparency = 0
			self._badgeBox.BorderSizePixel = 1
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
		self._danceBtn.Text = if self._danceIndex > 0 then string.format("   Dance %d", self._danceIndex) else "   Dance"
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
