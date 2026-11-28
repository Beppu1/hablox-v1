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
	update: (self: HotelViewInstance, dt: number) -> (),
	destroy: (self: HotelViewInstance) -> (),
}

type CloudDrift = {
	frame: Frame,
	speed: number,
	xScale: number,
	yOffset: number,
}

type HotelViewState = {
	_root: Frame,
	_statsLabel: TextLabel,
	_clouds: { CloudDrift },
}

local HotelView = {}
HotelView.__index = HotelView

function HotelView.new(parent: Instance, callbacks: HotelViewCallbacks): HotelViewInstance
	local root = Instance.new("Frame")
	root.Name = "HotelView"
	root.Size = UDim2.new(1, 0, 1, -54)
	root.Position = UDim2.fromOffset(0, 0)
	-- Exact entry.visual Habbo UK sky color (#84CCE8)
	root.BackgroundColor3 = Color3.fromRGB(132, 204, 232)
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Active = true
	root.ZIndex = 100
	root.Visible = false
	root.Parent = parent

	-- REAL 1:1 October 2005 Habbo UK Hotel View artwork (720x434 from hh_entry_uk.cst!)
	-- Full-bleed Crop anchored at bottom-center keeps the orange Habbo tower, HABBO sign,
	-- hedge maze garden, London bus & black cab completely visible edge-to-edge on all aspect ratios.
	local backdrop = Instance.new("ImageLabel")
	backdrop.Name = "HabboUKBackdrop"
	backdrop.AnchorPoint = Vector2.new(0.5, 1)
	backdrop.Position = UDim2.new(0.5, 0, 1, 0)
	backdrop.Size = UDim2.new(1, 0, 1, 0)
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 105
	RealV7SpriteCache.applySprite(backdrop, "hotel_view", "backdrop")
	backdrop.ScaleType = Enum.ScaleType.Crop
	backdrop.Parent = root

	-- Exact `habbo_full.window` +4px 30% drop shadow behind Welcome Card
	local cardShadow = Instance.new("Frame")
	cardShadow.Name = "WelcomeShadow"
	cardShadow.Size = UDim2.fromOffset(310, 218)
	cardShadow.Position = UDim2.new(1, -330, 0, 26)
	cardShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	cardShadow.BackgroundTransparency = 0.70
	cardShadow.BorderSizePixel = 0
	cardShadow.ZIndex = 119
	cardShadow.Parent = root

	-- Classic Habbo UK floating Welcome Card on right side over the skyline (leaves the orange tower & HABBO sign 100% clear!)
	local card = ClassicTheme.createPanel(
		root,
		"WelcomeCard",
		UDim2.fromOffset(310, 218),
		UDim2.new(1, -334, 0, 22),
		ClassicTheme.Colors.TitleBarBg
	)
	card.ZIndex = 120

	-- Exact `habbo_full.window` dotted titlebar grille (`grid_tl`, `grid_tm`, `grid_tr`)
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, -4, 0, 22)
	titleBar.Position = UDim2.fromOffset(2, 2)
	titleBar.BackgroundTransparency = 1
	titleBar.BorderSizePixel = 0
	titleBar.ZIndex = 121
	titleBar.Parent = card

	local gL = Instance.new("ImageLabel")
	gL.Size = UDim2.fromOffset(17, 17)
	gL.Position = UDim2.fromOffset(2, 2)
	gL.BackgroundTransparency = 1
	gL.ZIndex = 121
	RealV7SpriteCache.applySprite(gL, "ui_chrome", "grid_tl")
	gL.Parent = titleBar

	local gM = Instance.new("ImageLabel")
	gM.Size = UDim2.new(1, -38, 0, 17)
	gM.Position = UDim2.fromOffset(19, 2)
	gM.BackgroundTransparency = 1
	gM.ScaleType = Enum.ScaleType.Tile
	gM.TileSize = UDim2.fromOffset(2, 17)
	gM.ZIndex = 121
	RealV7SpriteCache.applySprite(gM, "ui_chrome", "grid_tm")
	gM.Parent = titleBar

	local gR = Instance.new("ImageLabel")
	gR.Size = UDim2.fromOffset(17, 17)
	gR.Position = UDim2.new(1, -19, 0, 2)
	gR.BackgroundTransparency = 1
	gR.ZIndex = 121
	RealV7SpriteCache.applySprite(gR, "ui_chrome", "grid_tr")
	gR.Parent = titleBar

	local titlePill = Instance.new("Frame")
	titlePill.Size = UDim2.fromOffset(168, 15)
	titlePill.Position = UDim2.new(0.5, -84, 0, 3)
	titlePill.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	titlePill.BorderSizePixel = 0
	titlePill.ZIndex = 122
	titlePill.Parent = titleBar

	local titleLbl = ClassicTheme.createLabel(
		titlePill,
		"Title",
		"Welcome to Hablox Hotel!",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		11,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Center
	)
	titleLbl.ZIndex = 123

	-- Inset light-grey `#EEEEEE` interior well matching `habbo_full.window`
	local cardInner = ClassicTheme.createPanel(
		card,
		"CardBody",
		UDim2.new(1, -10, 1, -31),
		UDim2.fromOffset(5, 26),
		ClassicTheme.Colors.WindowBg
	)
	cardInner.ZIndex = 121

	-- Real Habbo Hotel icon badge inside card header
	local iconImg = Instance.new("ImageLabel")
	iconImg.Name = "HotelBadgeIcon"
	iconImg.Position = UDim2.fromOffset(8, 8)
	iconImg.BackgroundTransparency = 1
	iconImg.ZIndex = 122
	local iconRect = RealV7SpriteCache.applySprite(iconImg, "ui_chrome", "icon_nav")
	iconImg.Size = if iconRect ~= nil then UDim2.fromOffset(iconRect.w, iconRect.h) else UDim2.fromOffset(32, 32)
	iconImg.Parent = cardInner

	local introLbl = ClassicTheme.createLabel(
		cardInner,
		"Intro",
		"Check in to the classic 2005 hotel!\nMeet friends, decorate rooms, and hang out.",
		UDim2.new(1, -56, 0, 36),
		UDim2.fromOffset(48, 6),
		10,
		false,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Left
	)
	introLbl.TextWrapped = true
	introLbl.ZIndex = 122

	local statsBox = ClassicTheme.createPanel(
		cardInner,
		"StatsBox",
		UDim2.new(1, -16, 0, 24),
		UDim2.fromOffset(8, 48),
		ClassicTheme.Colors.PanelInset
	)
	statsBox.ZIndex = 121

	local statsLabel = ClassicTheme.createLabel(
		statsBox,
		"StatsText",
		"Hotel online — 1 Habbo in 1 active room",
		UDim2.new(1, -12, 1, 0),
		UDim2.fromOffset(6, 0),
		10,
		true,
		ClassicTheme.Colors.BlueLink,
		Enum.TextXAlignment.Left
	)
	statsLabel.ZIndex = 122

	local enterBtn = ClassicTheme.createButton(
		cardInner,
		"EnterWelcomeBtn",
		"Enter Welcome Lounge",
		UDim2.new(1, -16, 0, 28),
		UDim2.fromOffset(8, 80),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	enterBtn.TextSize = 11
	enterBtn.ZIndex = 122
	enterBtn.MouseButton1Click:Connect(function()
		callbacks.onEnterWelcomeLounge()
	end)

	local navBtn = ClassicTheme.createButton(
		cardInner,
		"OpenNavBtn",
		"Hotel Navigator",
		UDim2.fromOffset(138, 26),
		UDim2.fromOffset(8, 116),
		ClassicTheme.Colors.GoldAccent,
		ClassicTheme.Colors.TextDark
	)
	navBtn.ZIndex = 122
	navBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenNavigator()
	end)

	local lookBtn = ClassicTheme.createButton(
		cardInner,
		"OpenLookBtn",
		"Change Look",
		UDim2.fromOffset(138, 26),
		UDim2.fromOffset(152, 116),
		ClassicTheme.Colors.ButtonBg,
		ClassicTheme.Colors.TextDark
	)
	lookBtn.ZIndex = 122
	lookBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenWardrobe()
	end)

	local footerLbl = ClassicTheme.createLabel(
		cardInner,
		"Footer",
		"Original 2005 Habbo Shockwave assets ported 1:1",
		UDim2.new(1, -16, 0, 16),
		UDim2.fromOffset(8, 152),
		9,
		false,
		ClassicTheme.Colors.TextMuted,
		Enum.TextXAlignment.Center
	)
	footerLbl.ZIndex = 122

	-- Subtle animated classic pixel sky clouds drifting softly across the top horizon
	local clouds: { CloudDrift } = {}
	local cloudSpecs = {
		{ x = 0.08, y = 18, w = 86, h = 16, speed = 0.008 },
		{ x = 0.42, y = 38, w = 112, h = 18, speed = 0.005 },
		{ x = 0.74, y = 14, w = 74, h = 14, speed = 0.010 },
	}
	for idx, spec in cloudSpecs do
		local cFrame = Instance.new("Frame")
		cFrame.Name = "SkyCloud_" .. tostring(idx)
		cFrame.Size = UDim2.fromOffset(spec.w, spec.h)
		cFrame.Position = UDim2.new(spec.x, 0, 0, spec.y)
		cFrame.BackgroundColor3 = Color3.fromRGB(246, 252, 255)
		cFrame.BackgroundTransparency = 0.35
		cFrame.BorderSizePixel = 0
		cFrame.ZIndex = 107
		cFrame.Parent = root
		table.insert(clouds, { frame = cFrame, speed = spec.speed, xScale = spec.x, yOffset = spec.y })
	end

	local self: HotelViewState = {
		_root = root,
		_statsLabel = statsLabel,
		_clouds = clouds,
	}
	setmetatable(self :: any, HotelView)
	return (self :: any) :: HotelViewInstance
end

function HotelView.setVisible(self: HotelViewState, visible: boolean)
	self._root.Visible = visible
end

function HotelView.update(self: HotelViewState, dt: number)
	if not self._root.Visible then
		return
	end
	for _, c in self._clouds do
		c.xScale += c.speed * dt
		if c.xScale > 1.12 then
			c.xScale = -0.18
		end
		c.frame.Position = UDim2.new(c.xScale, 0, 0, c.yOffset)
	end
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
