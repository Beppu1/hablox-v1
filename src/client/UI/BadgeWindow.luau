--!strict
--[[
	BadgeWindow.luau
	Classic Habbo V7 Badge Chooser modeled directly on `Badge Manager Class.ls`.
	Browse owned badges (< / >), preview emblem + title + description, and toggle Show/Hide.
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
	_emblemBox: Frame,
	_emblemImg: ImageLabel,
	_emblemText: TextLabel,
	_nameLabel: TextLabel,
	_descLabel: TextLabel,
	_countLabel: TextLabel,
	_showBtn: TextButton,
	_hideBtn: TextButton,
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
			local scale = math.min(40 / math.max(1, rect.w), 36 / math.max(1, rect.h), 1.5)
			local rw = math.round(rect.w * scale)
			local rh = math.round(rect.h * scale)
			self._emblemImg.Size = UDim2.fromOffset(rw, rh)
			self._emblemImg.Position = UDim2.fromOffset(math.floor((48 - rw) * 0.5), math.floor((44 - rh) * 0.5))
			self._emblemImg.Visible = true
			self._emblemText.Visible = false
			self._emblemBox.BackgroundColor3 = ClassicTheme.Colors.PanelBg
			shownSprite = true
		end
	end
	if not shownSprite then
		self._emblemImg.Visible = false
		self._emblemText.Visible = true
	end
	if def ~= nil then
		if not shownSprite then
			self._emblemBox.BackgroundColor3 = Color3.fromRGB(def.bgRGB[1], def.bgRGB[2], def.bgRGB[3])
			self._emblemBox.BorderColor3 = Color3.fromRGB(def.borderRGB[1], def.borderRGB[2], def.borderRGB[3])
			self._emblemText.Text = def.glyph
			self._emblemText.TextColor3 = Color3.fromRGB(def.fgRGB[1], def.fgRGB[2], def.fgRGB[3])
		end
		self._nameLabel.Text = def.title
		self._descLabel.Text = def.description
	else
		if not shownSprite then
			self._emblemBox.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
			self._emblemText.Text = code
			self._emblemText.TextColor3 = ClassicTheme.Colors.BorderDark
		end
		self._nameLabel.Text = code
		self._descLabel.Text = "Classic Habbo badge."
	end
	self._countLabel.Text = string.format("%d / %d", self._index, math.max(1, #self._owned))

	self._showBtn.BackgroundColor3 = if self._visible
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonBg
	self._hideBtn.BackgroundColor3 = if not self._visible
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonBg
end

function BadgeWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: BadgeCallbacks): BadgeWindowInstance
	local win = wm:createWindow("badges", "My Badges", 268, 224, 460, 120, nil)
	local body = win.body

	local card = ClassicTheme.createPanel(
		body,
		"BadgeCard",
		UDim2.new(1, 0, 0, 114),
		UDim2.fromOffset(0, 0),
		ClassicTheme.Colors.PanelInset
	)
	card:SetAttribute("ZOffset", 4)

	local prevBtn = ClassicTheme.createButton(card, "Prev", "<", UDim2.fromOffset(24, 34), UDim2.fromOffset(8, 16))
	prevBtn:SetAttribute("ZOffset", 5)

	local emblemBox = ClassicTheme.createPanel(
		card,
		"Emblem",
		UDim2.fromOffset(48, 44),
		UDim2.fromOffset(40, 12),
		ClassicTheme.Colors.GoldAccent
	)
	emblemBox:SetAttribute("ZOffset", 5)

	local emblemImg = Instance.new("ImageLabel")
	emblemImg.Name = "RealBadgeSprite"
	emblemImg.BackgroundTransparency = 1
	emblemImg.BorderSizePixel = 0
	emblemImg.Visible = false
	emblemImg:SetAttribute("ZOffset", 6)
	emblemImg.Parent = emblemBox

	local emblemText = ClassicTheme.createLabel(
		emblemBox,
		"Code",
		"NEW",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		14,
		true,
		ClassicTheme.Colors.BorderDark,
		Enum.TextXAlignment.Center
	)
	emblemText:SetAttribute("ZOffset", 6)

	local nextBtn = ClassicTheme.createButton(card, "Next", ">", UDim2.fromOffset(24, 34), UDim2.fromOffset(96, 16))
	nextBtn:SetAttribute("ZOffset", 5)

	local nameLabel = ClassicTheme.createLabel(card, "Name", "New Arrival", UDim2.fromOffset(124, 20), UDim2.fromOffset(128, 12), 12, true)
	nameLabel:SetAttribute("ZOffset", 5)

	local countLabel = ClassicTheme.createLabel(
		card,
		"Count",
		"1 / 4",
		UDim2.fromOffset(124, 16),
		UDim2.fromOffset(128, 34),
		10,
		false,
		ClassicTheme.Colors.TextMuted
	)
	countLabel:SetAttribute("ZOffset", 5)

	local descLabel = ClassicTheme.createLabel(
		card,
		"Desc",
		"Classic hotel badge.",
		UDim2.new(1, -16, 0, 38),
		UDim2.fromOffset(8, 66),
		10,
		false,
		ClassicTheme.Colors.TextDark
	)
	descLabel.TextWrapped = true
	descLabel:SetAttribute("ZOffset", 5)

	local showBtn = ClassicTheme.createButton(body, "ShowOpt", "Show Badge", UDim2.fromOffset(124, 24), UDim2.fromOffset(0, 122))
	showBtn:SetAttribute("ZOffset", 5)
	local hideBtn = ClassicTheme.createButton(body, "HideOpt", "Hide Badge", UDim2.fromOffset(124, 24), UDim2.fromOffset(132, 122))
	hideBtn:SetAttribute("ZOffset", 5)

	local applyBtn = ClassicTheme.createButton(
		body,
		"Apply",
		"Save Badge",
		UDim2.new(1, 0, 0, 28),
		UDim2.fromOffset(0, 154),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	applyBtn:SetAttribute("ZOffset", 5)

	local self: BadgeWindowState = {
		window = win,
		_callbacks = callbacks,
		_owned = { "NEW" },
		_index = 1,
		_visible = true,
		_emblemBox = emblemBox,
		_emblemImg = emblemImg,
		_emblemText = emblemText,
		_nameLabel = nameLabel,
		_descLabel = descLabel,
		_countLabel = countLabel,
		_showBtn = showBtn,
		_hideBtn = hideBtn,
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

	refreshView(self)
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
	self._visible = isVisible
	self._index = 1
	for i, code in self._owned do
		if code == currentCode then
			self._index = i
			break
		end
	end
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
