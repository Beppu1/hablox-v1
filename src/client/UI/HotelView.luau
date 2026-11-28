--!strict
--[[
	HotelView.luau
	Authentic October 2005 Habbo UK Hotel View exterior screen.
	Renders the real 1:1 ported hh_entry_uk.cst artwork (Habbo tower, dome, HABBO sign,
	hedge maze garden, London bus, black cab, city skyline, clouds) via RealV7SpriteCache
	alongside the classic Habbo welcome navigation box.
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type HotelViewCallbacks = {
	onEnterWelcomeLounge: () -> (),
	onOpenNavigator: () -> (),
	onOpenWardrobe: () -> (),
}

export type HotelViewInstance = {
	setVisible: (self: HotelViewInstance, visible: boolean) -> (),
	setHotelStats: (self: HotelViewInstance, totalUsers: number, roomCount: number) -> (),
	destroy: (self: HotelViewInstance) -> (),
}

type HotelViewState = {
	_root: Frame,
	_statsLabel: TextLabel,
}

local HotelView = {}
HotelView.__index = HotelView

function HotelView.new(parent: Instance, callbacks: HotelViewCallbacks): HotelViewInstance
	local root = Instance.new("Frame")
	root.Name = "HotelView"
	root.Size = UDim2.new(1, 0, 1, -46)
	root.Position = UDim2.fromOffset(0, 0)
	-- Exact entry.visual Habbo UK sky color (#84CCE8 left / #6FAECA right)
	root.BackgroundColor3 = Color3.fromRGB(111, 174, 202)
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.ZIndex = 100
	root.Visible = false
	root.Parent = parent

	-- Left sky continuation band so ultrawide monitors match entry.visual seamlessly
	local leftSky = Instance.new("Frame")
	leftSky.Name = "LeftSky"
	leftSky.Size = UDim2.new(0.48, 0, 1, 0)
	leftSky.Position = UDim2.fromOffset(0, 0)
	leftSky.BackgroundColor3 = Color3.fromRGB(132, 204, 232)
	leftSky.BorderSizePixel = 0
	leftSky.ZIndex = 101
	leftSky.Parent = root

	-- Lower grass horizon continuation for tall monitors
	local grassBase = Instance.new("Frame")
	grassBase.Name = "GrassContinuation"
	grassBase.Size = UDim2.new(1, 0, 0.35, 0)
	grassBase.Position = UDim2.new(0, 0, 0.65, 0)
	grassBase.BackgroundColor3 = Color3.fromRGB(98, 152, 0)
	grassBase.BorderSizePixel = 0
	grassBase.ZIndex = 101
	grassBase.Parent = root

	-- REAL 1:1 October 2005 Habbo UK Hotel View artwork (720x434 from hh_entry_uk.cst!)
	local backdrop = Instance.new("ImageLabel")
	backdrop.Name = "HabboUKBackdrop"
	backdrop.AnchorPoint = Vector2.new(0.5, 1)
	backdrop.Position = UDim2.new(0.5, 0, 1, 0)
	backdrop.Size = UDim2.new(1, 0, 1, 0)
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 105
	RealV7SpriteCache.applySprite(backdrop, "hotel_view", "backdrop")
	backdrop.ScaleType = Enum.ScaleType.Fit
	backdrop.Parent = root

	-- Classic Habbo UK floating Welcome Card on right side over the skyline (leaves the orange tower & HABBO sign 100% clear!)
	local card = ClassicTheme.createPanel(
		root,
		"WelcomeCard",
		UDim2.fromOffset(310, 214),
		UDim2.new(1, -334, 0, 22),
		ClassicTheme.Colors.WindowBg
	)
	card.ZIndex = 120

	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, 0, 0, 24)
	titleBar.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	titleBar.BorderSizePixel = 0
	titleBar.ZIndex = 121
	titleBar.Parent = card

	local titleHi = Instance.new("Frame")
	titleHi.Size = UDim2.new(1, 0, 0, 2)
	titleHi.BackgroundColor3 = ClassicTheme.Colors.TitleBarHighlight
	titleHi.BorderSizePixel = 0
	titleHi.ZIndex = 122
	titleHi.Parent = titleBar

	local titleLbl = ClassicTheme.createLabel(
		titleBar,
		"Title",
		"Welcome to Hablox Hotel!",
		UDim2.new(1, -12, 1, 0),
		UDim2.fromOffset(8, 0),
		12,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Left
	)
	titleLbl.ZIndex = 123

	-- Real Habbo Hotel icon badge inside card header
	local iconImg = Instance.new("ImageLabel")
	iconImg.Name = "HotelBadgeIcon"
	iconImg.Position = UDim2.fromOffset(10, 34)
	iconImg.ZIndex = 122
	local iconRect = RealV7SpriteCache.applySprite(iconImg, "ui_chrome", "icon_nav")
	iconImg.Size = if iconRect ~= nil then UDim2.fromOffset(iconRect.w, iconRect.h) else UDim2.fromOffset(32, 32)
	iconImg.Parent = card

	local introLbl = ClassicTheme.createLabel(
		card,
		"Intro",
		"Check in to the classic 2005 hotel!\nMeet friends, decorate rooms, and hang out.",
		UDim2.new(1, -60, 0, 36),
		UDim2.fromOffset(52, 32),
		11,
		false,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Left
	)
	introLbl.TextWrapped = true
	introLbl.ZIndex = 122

	local statsBox = ClassicTheme.createPanel(
		card,
		"StatsBox",
		UDim2.new(1, -20, 0, 24),
		UDim2.fromOffset(10, 74),
		ClassicTheme.Colors.PanelInset
	)
	statsBox.ZIndex = 121

	local statsLabel = ClassicTheme.createLabel(
		statsBox,
		"StatsText",
		"Hotel online — 1 Habbo in 1 active room",
		UDim2.new(1, -12, 1, 0),
		UDim2.fromOffset(6, 0),
		11,
		true,
		ClassicTheme.Colors.BlueLink,
		Enum.TextXAlignment.Left
	)
	statsLabel.ZIndex = 122

	local enterBtn = ClassicTheme.createButton(
		card,
		"EnterWelcomeBtn",
		"Enter Welcome Lounge",
		UDim2.new(1, -20, 0, 30),
		UDim2.fromOffset(10, 108),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	enterBtn.TextSize = 12
	enterBtn.ZIndex = 122
	enterBtn.MouseButton1Click:Connect(function()
		callbacks.onEnterWelcomeLounge()
	end)

	local navBtn = ClassicTheme.createButton(
		card,
		"OpenNavBtn",
		"Hotel Navigator",
		UDim2.fromOffset(140, 28),
		UDim2.fromOffset(10, 146),
		ClassicTheme.Colors.GoldAccent,
		ClassicTheme.Colors.TextDark
	)
	navBtn.ZIndex = 122
	navBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenNavigator()
	end)

	local lookBtn = ClassicTheme.createButton(
		card,
		"OpenLookBtn",
		"Change Look",
		UDim2.fromOffset(140, 28),
		UDim2.fromOffset(160, 146),
		ClassicTheme.Colors.ButtonBg,
		ClassicTheme.Colors.TextDark
	)
	lookBtn.ZIndex = 122
	lookBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenWardrobe()
	end)

	local footerLbl = ClassicTheme.createLabel(
		card,
		"Footer",
		"Original 2005 Habbo Shockwave assets ported 1:1",
		UDim2.new(1, -20, 0, 18),
		UDim2.fromOffset(10, 184),
		10,
		false,
		ClassicTheme.Colors.TextMuted,
		Enum.TextXAlignment.Center
	)
	footerLbl.ZIndex = 122

	local self: HotelViewState = {
		_root = root,
		_statsLabel = statsLabel,
	}
	setmetatable(self :: any, HotelView)
	return (self :: any) :: HotelViewInstance
end

function HotelView.setVisible(self: HotelViewState, visible: boolean)
	self._root.Visible = visible
end

function HotelView.setHotelStats(self: HotelViewState, totalUsers: number, roomCount: number)
	local userWord = if totalUsers == 1 then "Habbo" else "Habbos"
	local roomWord = if roomCount == 1 then "room" else "rooms"
	self._statsLabel.Text = string.format("Hotel online — %d %s in %d %s", totalUsers, userWord, roomCount, roomWord)
end

function HotelView.destroy(self: HotelViewState)
	self._root:Destroy()
end

return HotelView
