--!strict
--[[
	InfoStand.luau
	100% Authentic 1:1 2005-2006 Habbo Hotel Shockwave V7 Floating InfoStand
	(exact hh_room.cst `info_stand.window` + `object_interface.window`):
	- Floating isometric stone tile (`info_plate`, native 94x50 — zero stretching)
	- Real layered V7 Habbo avatar (with decoded hair/shirt/legs/shoes/gender models + drop shadow `sd`)
	  facing front-left (dir=4) squarely centered on `info_plate` via `AvatarAnimator.getV7LayerOrder`
	- Equipped classic pixel-art badge floating top-right of the avatar tile
	- Native 162x19 `info_name_bg` black rounded pill with crisp 1px white outline + centered Volter Bold name
	- Native 160x36 `info_stand_txt_bg` translucent dark motto box with centered crisp white Volter text
	  (click-to-edit dark inline editor for self so the motto box stays authentic!)
	- Authentic crisp white beveled Habbo detached action buttons (`Wave`, `Dance`, `Sit`, `Change Look`,
	  `Badges` for self; `Whisper`, `Add Friend`, `Trade`, `Ignore` for other Habbos)
	- Rendered cleanly at ZIndex = 580000+ (always above RoomStage entities, below floating windows & bars)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local AvatarAnimator = require(Shared.Avatar.AvatarAnimator)
local BadgeCatalog = require(Shared.Avatar.BadgeCatalog)
local FigureCodec = require(Shared.Avatar.FigureCodec)
local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type AvatarInspectData = {
	userId: number,
	name: string,
	figure: string,
	gender: ("M" | "F")?,
	motto: string,
	badgeCode: string,
	badgeVisible: boolean,
	action: string,
	danceStyle: number,
}

export type InfoStandCallbacks = {
	onClose: (() -> ())?,
	onUpdateMotto: (newMotto: string) -> (),
	onAction: (action: string, danceStyle: number?) -> (),
	onOpenWardrobe: () -> (),
	onOpenBadges: () -> (),
	onStartWhisper: (targetUserId: number, targetName: string) -> (),
	onStartTrade: ((targetUserId: number, targetName: string) -> ())?,
	onAddFriend: ((targetUserId: number, targetName: string) -> ())?,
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

type AvatarModels = {
	hd: string,
	ey: string,
	hr: string,
	ch: string,
	lg: string,
	sh: string,
}

type InfoStandState = {
	_root: Frame,
	_callbacks: InfoStandCallbacks,
	_selectedUserId: number?,
	_selectedName: string,
	_isSelf: boolean,
	_isEditingMotto: boolean,
	_isSitting: boolean,
	_danceIndex: number,
	_nameLabel: TextLabel,
	_avatarLayers: { [string]: ImageLabel },
	_badgeBox: Frame,
	_badgeImg: ImageLabel,
	_badgeText: TextLabel,
	_mottoLabel: TextLabel,
	_mottoClickBtn: TextButton,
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

local Z_BASE = 580000
local INFO_DIR = 4 -- Authentic V7 front-left facing toward room from bottom-right InfoStand!
local PART_KEYS = { "sd", "lh", "ls", "bd", "sh", "lg", "ch", "hd", "fc", "ey", "hr", "rh", "rs" }
local HAIR_M = { "001", "002", "003", "004" }
local HAIR_F = { "501", "502", "503", "504" }
local SHIRT_M = { "001", "002", "003" }
local SHIRT_F = { "200", "201", "202" }
local LEG_M = { "001", "002" }
local LEG_F = { "200", "201" }
local SHOE_ALL = { "001", "002" }

local FOOT_X = 47
local FOOT_Y = 77 -- Centers avatar shoes + drop shadow squarely on `info_plate`!

local function rgbColor(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function pickModel(list: { string }, setId: number): string
	local idx = (math.abs(setId) % #list) + 1
	return list[idx]
end

local function decodeAppearance(figure: string, gender: ("M" | "F")?)
	local g: "M" | "F" = if gender == "F" then "F" else "M"
	local parsed = FigureCodec.decode(figure)
		or FigureCodec.decode(if g == "F" then FigureCodec.DEFAULT_FIGURE_F else FigureCodec.DEFAULT_FIGURE_M)
	assert(parsed ~= nil, "default figure valid")

	local isFem = (g == "F") or (parsed.hr.setId >= 500)
	local palette = {
		hair = rgbColor(FigureCodec.resolvePartRGB("hr", parsed.hr.colorId)),
		skin = rgbColor(FigureCodec.resolvePartRGB("hd", parsed.hd.colorId)),
		shirt = rgbColor(FigureCodec.resolvePartRGB("ch", parsed.ch.colorId)),
		pants = rgbColor(FigureCodec.resolvePartRGB("lg", parsed.lg.colorId)),
		shoes = rgbColor(FigureCodec.resolvePartRGB("sh", parsed.sh.colorId)),
	}
	local models: AvatarModels = {
		hd = if isFem then "002" else "001",
		ey = if isFem then "002" else "001",
		hr = pickModel(if isFem then HAIR_F else HAIR_M, math.floor(parsed.hr.setId / 5)),
		ch = pickModel(if isFem then SHIRT_F else SHIRT_M, math.floor(parsed.ch.setId / 5)),
		lg = pickModel(if isFem then LEG_F else LEG_M, math.floor(parsed.lg.setId / 5)),
		sh = pickModel(SHOE_ALL, math.floor(parsed.sh.setId / 5)),
	}
	return palette, models
end

local function setActionBtnText(btn: TextButton, txt: string)
	local lbl = btn:FindFirstChild("Label")
	if lbl ~= nil and lbl:IsA("TextLabel") then
		lbl.Text = txt
	else
		btn.Text = txt
	end
end

-- Authentic 2005-2006 Habbo Shockwave crisp white-bevel rounded action button (`object_interface.window`)
local function makeClassicActionBtn(
	parent: Instance,
	name: string,
	labelText: string,
	w: number,
	pos: UDim2,
	iconKey: string?
): TextButton
	local h = 18
	local shadow = Instance.new("Frame")
	shadow.Name = name .. "_Sh"
	shadow.Size = UDim2.fromOffset(w, h)
	shadow.Position = UDim2.fromOffset(pos.X.Offset + 1, pos.Y.Offset + 1)
	shadow.BackgroundColor3 = Color3.fromRGB(48, 48, 48)
	shadow.BackgroundTransparency = 0.25
	shadow.BorderSizePixel = 0
	shadow.ZIndex = Z_BASE + 22
	local shC = Instance.new("UICorner")
	shC.CornerRadius = UDim.new(0, 4)
	shC.Parent = shadow
	shadow.Parent = parent

	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Text = ""
	btn.AutoButtonColor = false
	btn.Size = UDim2.fromOffset(w, h)
	btn.Position = pos
	btn.BackgroundColor3 = Color3.fromRGB(232, 232, 232)
	btn.BorderSizePixel = 0
	btn.ZIndex = Z_BASE + 23
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = btn
	btn.Parent = parent

	-- Crisp 1px top highlight + 1px bottom bevel + 1px black border overlay
	local hi = Instance.new("Frame")
	hi.Name = "Hi"
	hi.Size = UDim2.new(1, -4, 0, 1)
	hi.Position = UDim2.fromOffset(2, 1)
	hi.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hi.BorderSizePixel = 0
	hi.ZIndex = Z_BASE + 24
	hi.Parent = btn

	local lo = Instance.new("Frame")
	lo.Name = "Lo"
	lo.Size = UDim2.new(1, -4, 0, 1)
	lo.Position = UDim2.new(0, 2, 1, -2)
	lo.BackgroundColor3 = Color3.fromRGB(184, 184, 184)
	lo.BorderSizePixel = 0
	lo.ZIndex = Z_BASE + 24
	lo.Parent = btn

	local borderOverlay = Instance.new("Frame")
	borderOverlay.Name = "BorderOverlay"
	borderOverlay.Size = UDim2.fromScale(1, 1)
	borderOverlay.BackgroundTransparency = 1
	borderOverlay.BorderSizePixel = 0
	borderOverlay.ZIndex = Z_BASE + 25
	local bCorner = Instance.new("UICorner")
	bCorner.CornerRadius = UDim.new(0, 4)
	bCorner.Parent = borderOverlay
	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(0, 0, 0)
	bStroke.Thickness = 1
	bStroke.Parent = borderOverlay
	borderOverlay.Parent = btn

	local textOffX = 4
	if iconKey ~= nil then
		local ico = Instance.new("ImageLabel")
		ico.Name = "Icon"
		ico.BackgroundTransparency = 1
		ico.ZIndex = Z_BASE + 25
		local rect = RealV7SpriteCache.applySprite(ico, "ui_chrome", iconKey)
		if rect ~= nil then
			ico.Size = UDim2.fromOffset(rect.w, rect.h)
			ico.Position = UDim2.fromOffset(5, math.floor((h - rect.h) * 0.5))
			textOffX = 8 + rect.w
		end
		ico.Parent = btn
	end

	local lbl = ClassicTheme.createLabel(
		btn,
		"Label",
		labelText,
		UDim2.new(1, -(textOffX + 3), 1, 0),
		UDim2.fromOffset(textOffX, 0),
		10,
		true,
		Color3.fromRGB(0, 0, 0),
		if iconKey ~= nil then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	)
	lbl.ZIndex = Z_BASE + 26

	btn.MouseButton1Down:Connect(function()
		btn.BackgroundColor3 = Color3.fromRGB(206, 206, 206)
	end)
	local function resetBg()
		btn.BackgroundColor3 = Color3.fromRGB(232, 232, 232)
	end
	btn.MouseButton1Up:Connect(resetBg)
	btn.MouseLeave:Connect(resetBg)

	return btn
end

function InfoStand.new(parent: Instance, callbacks: InfoStandCallbacks): InfoStandInstance
	-- Floating transparent InfoStand anchored cleanly bottom-right above the 50px room bar!
	local root = Instance.new("Frame")
	root.Name = "InfoStand"
	root.Size = UDim2.fromOffset(174, 212)
	root.Position = UDim2.new(1, -184, 1, -266)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.ZIndex = Z_BASE
	root.Visible = false
	root.Parent = parent

	-- =========================================================================
	-- FLOATING ISOMETRIC STONE TILE (`info_plate`, exact 94x50 from hh_room.cst!)
	-- =========================================================================
	local plateImg = Instance.new("ImageLabel")
	plateImg.Name = "InfoPlate"
	plateImg.Size = UDim2.fromOffset(94, 50)
	plateImg.Position = UDim2.fromOffset(40, 54)
	plateImg.BackgroundTransparency = 1
	plateImg.ZIndex = Z_BASE + 1
	RealV7SpriteCache.applySprite(plateImg, "ui_chrome", "info_plate")
	plateImg.Parent = root

	-- Real layered V7 Habbo avatar standing squarely centered on `info_plate`!
	local avatarStage = Instance.new("Frame")
	avatarStage.Name = "AvatarStage"
	avatarStage.Size = UDim2.fromOffset(94, 108)
	avatarStage.Position = UDim2.fromOffset(40, 0)
	avatarStage.BackgroundTransparency = 1
	avatarStage.ZIndex = Z_BASE + 2
	avatarStage.Parent = root

	local avatarLayers: { [string]: ImageLabel } = {}
	for _, part in PART_KEYS do
		local img = Instance.new("ImageLabel")
		img.Name = "Part_" .. part
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.ZIndex = Z_BASE + 4
		img.Visible = false
		img.Parent = avatarStage
		avatarLayers[part] = img
	end

	-- Equipped classic V7 pixel-art badge floating top-right of the avatar tile!
	local badgeBox = Instance.new("Frame")
	badgeBox.Name = "BadgeBox"
	badgeBox.Size = UDim2.fromOffset(38, 42)
	badgeBox.Position = UDim2.fromOffset(132, 22)
	badgeBox.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
	badgeBox.BackgroundTransparency = 1
	badgeBox.BorderColor3 = Color3.fromRGB(0, 0, 0)
	badgeBox.BorderSizePixel = 0
	badgeBox.ZIndex = Z_BASE + 18
	badgeBox.Visible = false
	badgeBox.Parent = root

	local badgeImg = Instance.new("ImageLabel")
	badgeImg.Name = "RealBadgeSprite"
	badgeImg.Size = UDim2.fromOffset(33, 39)
	badgeImg.Position = UDim2.fromOffset(2, 1)
	badgeImg.BackgroundTransparency = 1
	badgeImg.ZIndex = Z_BASE + 19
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
	badgeText.ZIndex = Z_BASE + 19

	-- =========================================================================
	-- NATIVE 162x19 `info_name_bg` (crisp black rounded pill + 1px white outline!)
	-- =========================================================================
	local namePill = Instance.new("Frame")
	namePill.Name = "NamePill"
	namePill.Size = UDim2.fromOffset(162, 19)
	namePill.Position = UDim2.fromOffset(6, 100)
	namePill.BackgroundTransparency = 1
	namePill.ZIndex = Z_BASE + 20
	namePill.Parent = root

	local nameBg = Instance.new("ImageLabel")
	nameBg.Name = "NameBg"
	nameBg.Size = UDim2.fromOffset(162, 19)
	nameBg.Position = UDim2.fromOffset(0, 0)
	nameBg.BackgroundTransparency = 1
	nameBg.ImageTransparency = 0
	nameBg.ZIndex = Z_BASE + 20
	RealV7SpriteCache.applySprite(nameBg, "ui_chrome", "info_name_bg")
	nameBg.Parent = namePill

	local nameLabel = ClassicTheme.createLabel(
		namePill,
		"AvatarName",
		"Habbo",
		UDim2.new(1, -24, 1, 0),
		UDim2.fromOffset(12, 0),
		11,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	nameLabel.ZIndex = Z_BASE + 21

	-- Clean right-edge dismiss target on the name pill (hover-revealed subtle x)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "Close"
	closeBtn.Text = ""
	closeBtn.Size = UDim2.fromOffset(16, 17)
	closeBtn.Position = UDim2.new(1, -18, 0, 1)
	closeBtn.BackgroundTransparency = 1
	closeBtn.ZIndex = Z_BASE + 22
	closeBtn.Parent = namePill

	local closeLbl = ClassicTheme.createLabel(
		closeBtn,
		"CloseTxt",
		"x",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		10,
		true,
		Color3.fromRGB(165, 165, 165),
		Enum.TextXAlignment.Center
	)
	closeLbl.ZIndex = Z_BASE + 23
	closeLbl.Visible = false
	closeBtn.MouseEnter:Connect(function()
		closeLbl.Visible = true
	end)
	closeBtn.MouseLeave:Connect(function()
		closeLbl.Visible = false
	end)

	-- =========================================================================
	-- NATIVE 160x36 `info_stand_txt_bg` (translucent dark motto area, centered white text!)
	-- =========================================================================
	local mottoWrap = Instance.new("Frame")
	mottoWrap.Name = "MottoWrap"
	mottoWrap.Size = UDim2.fromOffset(160, 36)
	mottoWrap.Position = UDim2.fromOffset(7, 121)
	mottoWrap.BackgroundTransparency = 1
	mottoWrap.ZIndex = Z_BASE + 20
	mottoWrap.Parent = root

	local mottoBg = Instance.new("ImageLabel")
	mottoBg.Name = "MottoBg"
	mottoBg.Size = UDim2.fromOffset(160, 36)
	mottoBg.Position = UDim2.fromOffset(0, 0)
	mottoBg.BackgroundTransparency = 1
	mottoBg.ImageTransparency = 0.48
	mottoBg.ZIndex = Z_BASE + 20
	RealV7SpriteCache.applySprite(mottoBg, "ui_chrome", "info_stand_txt_bg")
	mottoBg.Parent = mottoWrap

	local mottoLabel = ClassicTheme.createLabel(
		mottoWrap,
		"MottoText",
		"",
		UDim2.new(1, -12, 1, -6),
		UDim2.fromOffset(6, 3),
		10,
		false,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	mottoLabel.TextWrapped = true
	mottoLabel.ZIndex = Z_BASE + 21

	-- Click motto text when viewing self to edit inline in authentic dark Habbo style!
	local mottoClickBtn = Instance.new("TextButton")
	mottoClickBtn.Name = "MottoClickEdit"
	mottoClickBtn.Text = ""
	mottoClickBtn.Size = UDim2.fromScale(1, 1)
	mottoClickBtn.BackgroundTransparency = 1
	mottoClickBtn.ZIndex = Z_BASE + 22
	mottoClickBtn.Visible = false
	mottoClickBtn.Parent = mottoWrap

	local mottoBox = Instance.new("TextBox")
	mottoBox.Name = "MottoEdit"
	mottoBox.Text = ""
	mottoBox.PlaceholderText = "Click to set motto..."
	mottoBox.PlaceholderColor3 = Color3.fromRGB(170, 170, 170)
	mottoBox.Size = UDim2.fromOffset(120, 22)
	mottoBox.Position = UDim2.fromOffset(5, 7)
	mottoBox.BackgroundColor3 = Color3.fromRGB(28, 28, 28)
	mottoBox.BorderColor3 = Color3.fromRGB(160, 160, 160)
	mottoBox.BorderSizePixel = 1
	mottoBox.Font = ClassicTheme.FontMain
	mottoBox.TextSize = 11
	mottoBox.TextColor3 = Color3.fromRGB(255, 255, 255)
	mottoBox.TextXAlignment = Enum.TextXAlignment.Left
	mottoBox.ClearTextOnFocus = false
	mottoBox.Visible = false
	mottoBox.ZIndex = Z_BASE + 23
	mottoBox.Parent = mottoWrap

	local mottoSaveBtn = makeClassicActionBtn(mottoWrap, "MottoSave", "OK", 28, UDim2.fromOffset(128, 9), nil)
	mottoSaveBtn.Visible = false
	local saveSh = mottoWrap:FindFirstChild("MottoSave_Sh")
	if saveSh ~= nil and saveSh:IsA("GuiObject") then
		saveSh.Visible = false
	end

	-- =========================================================================
	-- AUTHENTIC CLASSIC WHITE BEVEL ACTION BUTTONS (`object_interface.window`)
	-- =========================================================================
	local selfRow = Instance.new("Frame")
	selfRow.Name = "SelfActions"
	selfRow.Size = UDim2.fromOffset(164, 42)
	selfRow.Position = UDim2.fromOffset(5, 161)
	selfRow.BackgroundTransparency = 1
	selfRow.ZIndex = Z_BASE + 20
	selfRow.Parent = root

	local waveBtn = makeClassicActionBtn(selfRow, "Wave", "Wave", 56, UDim2.fromOffset(0, 0), "act_wave")
	local danceBtn = makeClassicActionBtn(selfRow, "Dance", "Dance", 60, UDim2.fromOffset(59, 0), "act_dance")
	local sitBtn = makeClassicActionBtn(selfRow, "Sit", "Sit", 42, UDim2.fromOffset(122, 0), nil)

	local lookBtn = makeClassicActionBtn(selfRow, "Look", "Change Look", 92, UDim2.fromOffset(0, 22), nil)
	local badgeBtn = makeClassicActionBtn(selfRow, "Badges", "Badges", 68, UDim2.fromOffset(96, 22), nil)

	local otherRow = Instance.new("Frame")
	otherRow.Name = "OtherActions"
	otherRow.Size = UDim2.fromOffset(164, 42)
	otherRow.Position = UDim2.fromOffset(5, 161)
	otherRow.BackgroundTransparency = 1
	otherRow.Visible = false
	otherRow.ZIndex = Z_BASE + 20
	otherRow.Parent = root

	local whisperBtn = makeClassicActionBtn(otherRow, "Whisper", "Whisper", 78, UDim2.fromOffset(0, 0), nil)
	local friendBtn = makeClassicActionBtn(otherRow, "AddFriend", "Add Friend", 82, UDim2.fromOffset(82, 0), nil)
	local tradeBtn = makeClassicActionBtn(otherRow, "Trade", "Trade", 78, UDim2.fromOffset(0, 22), nil)
	local ignoreBtn = makeClassicActionBtn(otherRow, "Ignore", "Ignore", 82, UDim2.fromOffset(82, 22), nil)

	local self: InfoStandState = {
		_root = root,
		_callbacks = callbacks,
		_selectedUserId = nil,
		_selectedName = "",
		_isSelf = false,
		_isEditingMotto = false,
		_isSitting = false,
		_danceIndex = 0,
		_nameLabel = nameLabel,
		_avatarLayers = avatarLayers,
		_badgeBox = badgeBox,
		_badgeImg = badgeImg,
		_badgeText = badgeText,
		_mottoLabel = mottoLabel,
		_mottoClickBtn = mottoClickBtn,
		_mottoBox = mottoBox,
		_mottoSaveBtn = mottoSaveBtn,
		_selfRow = selfRow,
		_otherRow = otherRow,
		_sitBtn = sitBtn,
		_danceBtn = danceBtn,
		_ignoreBtn = ignoreBtn,
	}

	local function setMottoEditMode(editing: boolean)
		self._isEditingMotto = editing and self._isSelf
		self._mottoLabel.Visible = not self._isEditingMotto
		self._mottoClickBtn.Visible = self._isSelf and not self._isEditingMotto
		self._mottoBox.Visible = self._isEditingMotto
		self._mottoSaveBtn.Visible = self._isEditingMotto
		if saveSh ~= nil and saveSh:IsA("GuiObject") then
			saveSh.Visible = self._isEditingMotto
		end
	end

	closeBtn.MouseButton1Click:Connect(function()
		root.Visible = false
		self._selectedUserId = nil
		setMottoEditMode(false)
		if callbacks.onClose ~= nil then
			callbacks.onClose()
		end
	end)

	mottoClickBtn.MouseButton1Click:Connect(function()
		if self._isSelf then
			setMottoEditMode(true)
		end
	end)

	local function commitMotto()
		if self._isSelf then
			callbacks.onUpdateMotto(mottoBox.Text)
			self._mottoLabel.Text = if mottoBox.Text ~= "" then mottoBox.Text else "(Click to set motto)"
			setMottoEditMode(false)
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

	friendBtn.MouseButton1Click:Connect(function()
		if self._selectedUserId ~= nil and callbacks.onAddFriend ~= nil then
			callbacks.onAddFriend(self._selectedUserId, self._selectedName)
		end
	end)

	tradeBtn.MouseButton1Click:Connect(function()
		if self._selectedUserId ~= nil and callbacks.onStartTrade ~= nil then
			callbacks.onStartTrade(self._selectedUserId, self._selectedName)
		end
	end)

	ignoreBtn.MouseButton1Click:Connect(function()
		if self._selectedUserId ~= nil then
			local nowIgnored = callbacks.onToggleIgnore(self._selectedUserId, self._selectedName)
			setActionBtnText(ignoreBtn, if nowIgnored then "Unignore" else "Ignore")
		end
	end)

	setmetatable(self :: any, InfoStand)
	return (self :: any) :: InfoStandInstance
end

local function resolvePartModel(models: AvatarModels, part: string): string
	if part == "hd" or part == "fc" then
		return models.hd
	elseif part == "ey" then
		return models.ey
	elseif part == "hr" then
		return models.hr
	elseif part == "ch" or part == "ls" or part == "rs" then
		return models.ch
	elseif part == "lg" then
		return models.lg
	elseif part == "sh" then
		return models.sh
	end
	return "001"
end

local function populate(self: InfoStandState, data: AvatarInspectData, isSelf: boolean)
	local switchedTarget = (self._selectedUserId ~= data.userId)
	self._selectedUserId = data.userId
	self._selectedName = data.name
	self._isSelf = isSelf
	self._isSitting = (data.action == "sit")
	self._danceIndex = if data.action == "dance" then math.max(1, data.danceStyle) else 0

	self._nameLabel.Text = data.name

	-- Render authentic layered V7 Habbo avatar using player's REAL decoded figure & models!
	local palette, models = decodeAppearance(data.figure, data.gender)
	local order = AvatarAnimator.getV7LayerOrder(INFO_DIR, "std", "none")
	local zRank: { [string]: number } = { sd = 0 }
	for idx, key in order do
		zRank[key] = idx
	end

	for _, part in PART_KEYS do
		local img = self._avatarLayers[part]
		local key: string
		if part == "sd" then
			key = "std_sd_001_0_0"
		else
			local model = resolvePartModel(models, part)
			local exact = string.format("std_%s_%s_%d_0", part, model, INFO_DIR)
			if RealV7SpriteCache.getRect("avatars", exact) ~= nil then
				key = exact
			else
				key = string.format("std_%s_001_%d_0", part, INFO_DIR)
			end
		end

		local tint: Color3 = Color3.fromRGB(255, 255, 255)
		if part == "hr" then
			tint = palette.hair
		elseif part == "ch" or part == "ls" or part == "rs" then
			tint = palette.shirt
		elseif part == "lg" then
			tint = palette.pants
		elseif part == "sh" then
			tint = palette.shoes
		elseif part == "hd" or part == "bd" or part == "fc" or part == "lh" or part == "rh" then
			tint = palette.skin
		end

		local rect = RealV7SpriteCache.applySprite(img, "avatars", key, tint)
		if rect ~= nil then
			img.Size = UDim2.fromOffset(rect.w, rect.h)
			img.Position = UDim2.fromOffset(FOOT_X - rect.ax, FOOT_Y - rect.ay)
			img.ZIndex = Z_BASE + 3 + (zRank[part] or 5)
			img.Visible = true
		else
			img.Visible = false
		end
	end

	-- Equipped classic V7 badge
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

	-- Motto display: crisp centered white text inside `info_stand_txt_bg` (click to edit for self!)
	if switchedTarget or not isSelf then
		self._isEditingMotto = false
	end
	local showEdit = isSelf and self._isEditingMotto
	self._mottoLabel.Visible = not showEdit
	self._mottoClickBtn.Visible = isSelf and not showEdit
	self._mottoBox.Visible = showEdit
	self._mottoSaveBtn.Visible = showEdit
	local saveSh = self._mottoBox.Parent and self._mottoBox.Parent:FindFirstChild("MottoSave_Sh")
	if saveSh ~= nil and saveSh:IsA("GuiObject") then
		saveSh.Visible = showEdit
	end

	if not self._mottoBox:IsFocused() then
		self._mottoBox.Text = data.motto
	end
	if data.motto ~= "" then
		self._mottoLabel.Text = data.motto
	else
		self._mottoLabel.Text = if isSelf then "(Click to set motto)" else ""
	end

	self._selfRow.Visible = isSelf
	self._otherRow.Visible = not isSelf
	if isSelf then
		setActionBtnText(self._sitBtn, if self._isSitting then "Stand" else "Sit")
		setActionBtnText(self._danceBtn, if self._danceIndex > 0 then string.format("Dance %d", self._danceIndex) else "Dance")
	else
		local ignored = self._callbacks.isIgnored(data.userId)
		setActionBtnText(self._ignoreBtn, if ignored then "Unignore" else "Ignore")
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
	self._isEditingMotto = false
end

function InfoStand.getSelectedUserId(self: InfoStandState): number?
	return if self._root.Visible then self._selectedUserId else nil
end

function InfoStand.destroy(self: InfoStandState)
	self._root:Destroy()
end

return InfoStand
