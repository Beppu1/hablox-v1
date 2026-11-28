--!strict
--[[
	BadgeWindow.luau
	Authentic 1:1 2005-2006 Habbo Hotel Badge Chooser (`hh_room.cst` :: `habbo_badge_select.window`):
	- Real `char_part_viewer` (74x65) badge preview pedestal
	- Real `char_btn_left` / `char_btn_right` selector arrows
	- Real `radio_on` / `radio_off` Show / Hide Badge options
	- Real 3-slice `button.a` [Save Badge] button
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local BadgeCatalog = require(Shared.Avatar.BadgeCatalog)
local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

local REAL_BADGE_SPRITES: { [string]: string } = {
	ADM = "badge_ADM",
	HBA = "badge_HBA",
	GLD = "badge_HBA",
	NWB = "badge_NWB",
	NEW = "badge_NWB",
	SHA = "badge_SHA",
	HC1 = "badge_HC1",
	HC2 = "badge_HC2",
}

export type BadgeCallbacks = {
	onApplyBadge: (badgeCode: string, visible: boolean) -> (),
}

export type BadgeWindowInstance = {
	window: WindowManager.WindowHandle,
	openWithBadges: (self: BadgeWindowInstance, ownedBadges: { string }, currentCode: string, isVisible: boolean) -> (),
	toggleWithBadges: (self: BadgeWindowInstance, ownedBadges: { string }, currentCode: string, isVisible: boolean) -> (),
}

type BadgeWindowState = {
	window: WindowManager.WindowHandle,
	_callbacks: BadgeCallbacks,
	_owned: { string },
	_index: number,
	_visible: boolean,
	_emblemImg: ImageLabel,
	_emblemText: TextLabel,
	_nameLabel: TextLabel,
	_descLabel: TextLabel,
	_countLabel: TextLabel,
	_showRadioImg: ImageLabel,
	_hideRadioImg: ImageLabel,
}

local BadgeWindow = {}
BadgeWindow.__index = BadgeWindow

local function refreshView(self: BadgeWindowState)
	local code = self._owned[self._index] or "NEW"
	local def = BadgeCatalog.get(code)
	local spriteKey = REAL_BADGE_SPRITES[code]
	local shownSprite = false
	if spriteKey ~= nil then
		local rect = RealV7SpriteCache.applySprite(self._emblemImg, "ui_chrome", spriteKey)
		if rect ~= nil then
			local scale = math.min(48 / math.max(1, rect.w), 46 / math.max(1, rect.h), 1.5)
			local rw = math.round(rect.w * scale)
			local rh = math.round(rect.h * scale)
			self._emblemImg.Size = UDim2.fromOffset(rw, rh)
			self._emblemImg.Position = UDim2.fromOffset(math.floor((74 - rw) * 0.5), math.floor((65 - rh) * 0.5))
			self._emblemImg.Visible = true
			self._emblemText.Visible = false
			shownSprite = true
		end
	end
	if not shownSprite then
		self._emblemImg.Visible = false
		self._emblemText.Visible = true
	end
	if def ~= nil then
		if not shownSprite then
			self._emblemText.Text = def.glyph
		end
		self._nameLabel.Text = def.title
		self._descLabel.Text = def.description
	else
		if not shownSprite then
			self._emblemText.Text = code
		end
		self._nameLabel.Text = code
		self._descLabel.Text = "Classic Habbo badge."
	end
	self._countLabel.Text = string.format("%d / %d", self._index, math.max(1, #self._owned))

	RealV7SpriteCache.applySprite(self._showRadioImg, "ui_chrome", if self._visible then "radio_on" else "radio_off")
	RealV7SpriteCache.applySprite(self._hideRadioImg, "ui_chrome", if not self._visible then "radio_on" else "radio_off")
end

function BadgeWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: BadgeCallbacks): BadgeWindowInstance
	local win = wm:createWindow("badges", "My Badges", 282, 232, 460, 120, nil)
	local body = win.body

	local card = ClassicTheme.createContentBox(
		body,
		"BadgeCard",
		UDim2.new(1, 0, 0, 118),
		UDim2.fromOffset(0, 0),
		Color3.fromRGB(255, 255, 255),
		4
	)

	-- Real `char_btn_left` + `char_part_viewer` (74x65) + `char_btn_right`!
	local prevBtn = Instance.new("TextButton")
	prevBtn.Name = "Prev"
	prevBtn.Text = ""
	prevBtn.Size = UDim2.fromOffset(17, 17)
	prevBtn.Position = UDim2.fromOffset(8, 30)
	prevBtn.BackgroundTransparency = 1
	prevBtn:SetAttribute("ZOffset", 6)
	prevBtn.Parent = card
	local prevImg = Instance.new("ImageLabel")
	prevImg.Size = UDim2.fromOffset(17, 17)
	prevImg.BackgroundTransparency = 1
	prevImg:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(prevImg, "ui_chrome", "char_btn_left")
	prevImg.Parent = prevBtn

	local viewer = Instance.new("ImageLabel")
	viewer.Name = "EmblemViewer"
	viewer.Size = UDim2.fromOffset(74, 65)
	viewer.Position = UDim2.fromOffset(30, 8)
	viewer.BackgroundTransparency = 1
	viewer:SetAttribute("ZOffset", 6)
	RealV7SpriteCache.applySprite(viewer, "ui_chrome", "char_part_viewer")
	viewer.Parent = card

	local emblemImg = Instance.new("ImageLabel")
	emblemImg.Name = "RealBadgeSprite"
	emblemImg.BackgroundTransparency = 1
	emblemImg.BorderSizePixel = 0
	emblemImg.Visible = false
	emblemImg:SetAttribute("ZOffset", 7)
	emblemImg.Parent = viewer

	local emblemText = ClassicTheme.createLabel(
		viewer,
		"Code",
		"NEW",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		14,
		true,
		ClassicTheme.Colors.BorderDark,
		Enum.TextXAlignment.Center
	)
	emblemText:SetAttribute("ZOffset", 7)

	local nextBtn = Instance.new("TextButton")
	nextBtn.Name = "Next"
	nextBtn.Text = ""
	nextBtn.Size = UDim2.fromOffset(17, 17)
	nextBtn.Position = UDim2.fromOffset(109, 30)
	nextBtn.BackgroundTransparency = 1
	nextBtn:SetAttribute("ZOffset", 6)
	nextBtn.Parent = card
	local nextImg = Instance.new("ImageLabel")
	nextImg.Size = UDim2.fromOffset(17, 17)
	nextImg.BackgroundTransparency = 1
	nextImg:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(nextImg, "ui_chrome", "char_btn_right")
	nextImg.Parent = nextBtn

	local nameLabel = ClassicTheme.createLabel(card, "Name", "New Arrival", UDim2.fromOffset(124, 20), UDim2.fromOffset(134, 14), 12, true)
	nameLabel:SetAttribute("ZOffset", 6)

	local countLabel = ClassicTheme.createLabel(
		card,
		"Count",
		"1 / 4",
		UDim2.fromOffset(124, 16),
		UDim2.fromOffset(134, 36),
		10,
		false,
		ClassicTheme.Colors.TextMuted
	)
	countLabel:SetAttribute("ZOffset", 6)

	local descLabel = ClassicTheme.createLabel(
		card,
		"Desc",
		"Classic hotel badge.",
		UDim2.new(1, -16, 0, 34),
		UDim2.fromOffset(8, 78),
		10,
		false,
		ClassicTheme.Colors.TextDark
	)
	descLabel.TextWrapped = true
	descLabel:SetAttribute("ZOffset", 6)

	-- Real `radio_on` / `radio_off` Show / Hide Badge buttons!
	local function makeRadio(name: string, label: string, x: number): (TextButton, ImageLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Text = ""
		btn.Size = UDim2.fromOffset(126, 22)
		btn.Position = UDim2.fromOffset(x, 126)
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn:SetAttribute("ZOffset", 6)
		btn.Parent = body

		local rImg = Instance.new("ImageLabel")
		rImg.Size = UDim2.fromOffset(16, 16)
		rImg.Position = UDim2.fromOffset(4, 3)
		rImg.BackgroundTransparency = 1
		rImg:SetAttribute("ZOffset", 7)
		RealV7SpriteCache.applySprite(rImg, "ui_chrome", "radio_off")
		rImg.Parent = btn

		local lbl = ClassicTheme.createLabel(btn, "Lbl", label, UDim2.fromOffset(100, 16), UDim2.fromOffset(24, 3), 10, true)
		lbl:SetAttribute("ZOffset", 7)
		return btn, rImg
	end

	local showBtn, showRadioImg = makeRadio("ShowOpt", "Show Badge", 4)
	local hideBtn, hideRadioImg = makeRadio("HideOpt", "Hide Badge", 136)

	local applyBtn = ClassicTheme.createRealButton(body, "Apply", "Save Badge", 266, UDim2.fromOffset(0, 156), 6)

	local self: BadgeWindowState = {
		window = win,
		_callbacks = callbacks,
		_owned = { "NEW" },
		_index = 1,
		_visible = true,
		_emblemImg = emblemImg,
		_emblemText = emblemText,
		_nameLabel = nameLabel,
		_descLabel = descLabel,
		_countLabel = countLabel,
		_showRadioImg = showRadioImg,
		_hideRadioImg = hideRadioImg,
	}

	prevBtn.MouseButton1Click:Connect(function()
		if #self._owned > 0 then
			self._index = ((self._index - 2) % #self._owned) + 1
			refreshView(self)
		end
	end)
	nextBtn.MouseButton1Click:Connect(function()
		if #self._owned > 0 then
			self._index = (self._index % #self._owned) + 1
			refreshView(self)
		end
	end)
	showBtn.MouseButton1Click:Connect(function()
		self._visible = true
		refreshView(self)
	end)
	hideBtn.MouseButton1Click:Connect(function()
		self._visible = false
		refreshView(self)
	end)
	applyBtn.MouseButton1Click:Connect(function()
		local code = self._owned[self._index] or "NEW"
		callbacks.onApplyBadge(code, self._visible)
		win:hide()
	end)

	setmetatable(self :: any, BadgeWindow)
	return (self :: any) :: BadgeWindowInstance
end

function BadgeWindow.openWithBadges(
	self: BadgeWindowState,
	ownedBadges: { string },
	currentCode: string,
	isVisible: boolean
)
	self._owned = if #ownedBadges > 0 then ownedBadges else { "NEW" }
	self._index = 1
	for idx, c in self._owned do
		if c == currentCode then
			self._index = idx
			break
		end
	end
	self._visible = isVisible
	refreshView(self)
	self.window:show()
end

function BadgeWindow.toggleWithBadges(
	self: BadgeWindowState,
	ownedBadges: { string },
	currentCode: string,
	isVisible: boolean
)
	if self.window:isVisible() then
		self.window:hide()
	else
		BadgeWindow.openWithBadges(self, ownedBadges, currentCode, isVisible)
	end
end

return BadgeWindow
