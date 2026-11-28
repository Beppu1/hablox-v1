--!strict
--[[
	HotelView.luau
	100% Authentic October 2005 Habbo UK Hotel View (`hh_entry_uk.cst` + `entry.visual`).
	Matches reference image-1.png:
	  - Full-viewport sky (#84CCE8 upper + #6FAECA horizon) with real Shockwave pixel clouds (`cloud_0/1/2`)
	  - Crisp 720x434 original Habbo UK isometric Hotel Tower, Gardens, Bus & Flags
	  - Iconic top-left yellow diagonal HABBO HOTEL corner ribbon (`corner_element`, 182x168)
	  - Authentic 56px pure-black bottom dock (`HotelBlackBar`) with Console, Purse, Navigator,
	    Enter Welcome Lounge, Habbo Club & Help icons
]]

local ClassicTheme = require("./ClassicTheme")
local RealV7SpriteCache = require("../Render/RealV7SpriteCache")

export type HotelViewCallbacks = {
	onEnterWelcomeLounge: () -> (),
	onOpenNavigator: () -> (),
	onOpenConsole: (() -> ())?,
	onOpenPurse: (() -> ())?,
	onOpenWardrobe: (() -> ())?,
	onOpenBadges: (() -> ())?,
}

export type HotelViewInstance = {
	setVisible: (self: HotelViewInstance, visible: boolean) -> (),
	setHotelStats: (self: HotelViewInstance, totalUsers: number, roomCount: number) -> (),
	setPlayerInfo: (self: HotelViewInstance, name: string, motto: string?, credits: number?, unreadPMs: number?) -> (),
	update: (self: HotelViewInstance, dt: number) -> (),
	destroy: (self: HotelViewInstance) -> (),
}

type CloudItem = {
	sprite: ImageLabel,
	xScale: number,
	yOffset: number,
	speed: number,
}

type HotelViewState = {
	_root: Frame,
	_statsLabel: TextLabel,
	_nameLabel: TextLabel,
	_mottoLabel: TextLabel,
	_creditsLabel: TextLabel,
	_msgLabel: TextLabel,
	_clouds: { CloudItem },
}

local HotelView = {}
HotelView.__index = HotelView

function HotelView.new(parent: Instance, callbacks: HotelViewCallbacks): HotelViewInstance
	-- Full-viewport Hotel View (zero gray header bar above!)
	local root = Instance.new("Frame")
	root.Name = "HotelView"
	root.Size = UDim2.fromScale(1, 1)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = Color3.fromRGB(132, 204, 232) -- Exact entry.visual #84CCE8 sky
	root.BorderSizePixel = 0
	root.ZIndex = 700000
	root.Parent = parent

	-- Horizon sky tint matching entry.visual #6FAECA lower sky band
	local horizon = Instance.new("Frame")
	horizon.Name = "SkyHorizon"
	horizon.Size = UDim2.new(1, 0, 0.44, 0)
	horizon.Position = UDim2.new(0, 0, 0.56, -56)
	horizon.BackgroundColor3 = Color3.fromRGB(111, 174, 202)
	horizon.BorderSizePixel = 0
	horizon.ZIndex = 700001
	horizon.Parent = root

	-- Real Shockwave pixel-art drifting clouds from hh_entry_uk.cst (`cloud_0_left`, `cloud_0_right`, `cloud_1_left`, `cloud_2_right`)
	local clouds: { CloudItem } = {}
	local cloudConfigs = {
		{ spriteKey = "cloud_0_left",  x = 0.08, y = 26,  speed = 0.0045 },
		{ spriteKey = "cloud_1_left",  x = 0.42, y = 18,  speed = 0.0034 },
		{ spriteKey = "cloud_0_right", x = 0.74, y = 44,  speed = 0.0052 },
		{ spriteKey = "cloud_2_right", x = 0.24, y = 68,  speed = 0.0028 },
	}
	for i, cfg in ipairs(cloudConfigs) do
		local cImg = Instance.new("ImageLabel")
		cImg.Name = "SkyCloud_" .. tostring(i)
		cImg.BackgroundTransparency = 1
		cImg.BorderSizePixel = 0
		cImg.ZIndex = 700002
		local rect = RealV7SpriteCache.applySprite(cImg, "ui_chrome", cfg.spriteKey)
		if rect ~= nil then
			cImg.Size = UDim2.fromOffset(rect.w, rect.h)
		else
			cImg.Size = UDim2.fromOffset(64, 24)
		end
		cImg.Position = UDim2.new(cfg.x, 0, 0, cfg.y)
		cImg.Parent = root
		table.insert(clouds, {
			sprite = cImg,
			xScale = cfg.x,
			yOffset = cfg.y,
			speed = cfg.speed,
		})
	end

	-- REAL 720x434 October 2005 Habbo UK Isometric Hotel View artwork (hh_entry_uk.cst)
	local bgArt = Instance.new("ImageLabel")
	bgArt.Name = "HabboUKBackdrop"
	bgArt.Size = UDim2.new(1, 0, 1, -56)
	bgArt.Position = UDim2.fromOffset(0, 0)
	bgArt.BackgroundTransparency = 1
	bgArt.ScaleType = Enum.ScaleType.Fit
	bgArt.ZIndex = 700003
	RealV7SpriteCache.applySprite(bgArt, "hotel_view", "backdrop")
	bgArt.Parent = root

	-- Iconic top-left yellow diagonal HABBO HOTEL corner ribbon (`hh_entry_uk.cst :: corner_element`, 182x168!)
	local cornerRibbon = Instance.new("ImageLabel")
	cornerRibbon.Name = "HabboCornerRibbon"
	cornerRibbon.Size = UDim2.fromOffset(182, 168)
	cornerRibbon.Position = UDim2.fromOffset(0, 0)
	cornerRibbon.BackgroundTransparency = 1
	cornerRibbon.BorderSizePixel = 0
	cornerRibbon.ZIndex = 700005
	RealV7SpriteCache.applySprite(cornerRibbon, "ui_chrome", "corner_element")
	cornerRibbon.Parent = root

	-- =========================================================================
	-- EXACT 2005 HABBO HOTEL VIEW PURE-BLACK 56PX BOTTOM DOCK (image-1.png!)
	-- =========================================================================
	local blackBar = Instance.new("Frame")
	blackBar.Name = "HotelBlackBar"
	blackBar.Size = UDim2.new(1, 0, 0, 56)
	blackBar.Position = UDim2.new(0, 0, 1, -56)
	blackBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	blackBar.BorderSizePixel = 0
	blackBar.ZIndex = 700006
	blackBar.Parent = root

	local topEdge = Instance.new("Frame")
	topEdge.Name = "BlackBarTopEdge"
	topEdge.Size = UDim2.new(1, 0, 0, 1)
	topEdge.Position = UDim2.fromOffset(0, 0)
	topEdge.BackgroundColor3 = Color3.fromRGB(38, 44, 52)
	topEdge.BorderSizePixel = 0
	topEdge.ZIndex = 700007
	topEdge.Parent = blackBar

	-- 1. Left: Player Habbo name & motto (click to open Wardrobe)
	local profileZone = Instance.new("TextButton")
	profileZone.Name = "HotelProfileZone"
	profileZone.Size = UDim2.fromOffset(172, 44)
	profileZone.Position = UDim2.fromOffset(14, 6)
	profileZone.BackgroundTransparency = 1
	profileZone.Text = ""
	profileZone.ZIndex = 700007
	profileZone.Parent = blackBar

	local nameLabel = ClassicTheme.createLabel(
		profileZone,
		"PlayerName",
		"Habbo Guest",
		UDim2.fromOffset(168, 16),
		UDim2.fromOffset(0, 4),
		12,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Left
	)
	nameLabel.ZIndex = 700008

	local mottoLabel = ClassicTheme.createLabel(
		profileZone,
		"PlayerMotto",
		"Welcome to Habbo Hotel!",
		UDim2.fromOffset(168, 14),
		UDim2.fromOffset(0, 22),
		10,
		false,
		Color3.fromRGB(186, 206, 224),
		Enum.TextXAlignment.Left
	)
	mottoLabel.ZIndex = 700008

	profileZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenWardrobe ~= nil then
			callbacks.onOpenWardrobe()
		end
	end)

	-- 2. Console Block: Yellow PDA icon + "0 New Message(s) / 0 Friend Request(s)"
	local consoleZone = Instance.new("TextButton")
	consoleZone.Name = "HotelConsoleZone"
	consoleZone.Size = UDim2.fromOffset(156, 44)
	consoleZone.Position = UDim2.fromOffset(196, 6)
	consoleZone.BackgroundTransparency = 1
	consoleZone.Text = ""
	consoleZone.ZIndex = 700007
	consoleZone.Parent = blackBar

	local conIco = Instance.new("ImageLabel")
	conIco.Size = UDim2.fromOffset(22, 33)
	conIco.Position = UDim2.fromOffset(0, 5)
	conIco.BackgroundTransparency = 1
	conIco.ZIndex = 700008
	RealV7SpriteCache.applySprite(conIco, "ui_chrome", "icon_console")
	conIco.Parent = consoleZone

	local msgLabel = ClassicTheme.createLabel(
		consoleZone,
		"HotelMsgCount",
		"0 New Message(s)\n0 Friend Request(s)",
		UDim2.fromOffset(124, 34),
		UDim2.fromOffset(28, 6),
		10,
		false,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Left
	)
	msgLabel.TextWrapped = true
	msgLabel.ZIndex = 700008

	consoleZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenConsole ~= nil then
			callbacks.onOpenConsole()
		end
	end)

	-- 3. Purse Block: Leather Purse + Gold Coins + "200 Credits / How To get?"
	local purseZone = Instance.new("TextButton")
	purseZone.Name = "HotelPurseZone"
	purseZone.Size = UDim2.fromOffset(126, 44)
	purseZone.Position = UDim2.fromOffset(362, 6)
	purseZone.BackgroundTransparency = 1
	purseZone.Text = ""
	purseZone.ZIndex = 700007
	purseZone.Parent = blackBar

	local purseIco = Instance.new("ImageLabel")
	purseIco.Size = UDim2.fromOffset(27, 31)
	purseIco.Position = UDim2.fromOffset(0, 6)
	purseIco.BackgroundTransparency = 1
	purseIco.ZIndex = 700008
	RealV7SpriteCache.applySprite(purseIco, "ui_chrome", "icon_purse")
	purseIco.Parent = purseZone

	local creditsLabel = ClassicTheme.createLabel(
		purseZone,
		"HotelCreditsText",
		"200 Credits\nHow To get?",
		UDim2.fromOffset(92, 34),
		UDim2.fromOffset(33, 6),
		10,
		true,
		Color3.fromRGB(255, 224, 102),
		Enum.TextXAlignment.Left
	)
	creditsLabel.TextWrapped = true
	creditsLabel.ZIndex = 700008

	purseZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenPurse ~= nil then
			callbacks.onOpenPurse()
		end
	end)

	-- 4. Navigator icon + Quick Enter Welcome Lounge pill button
	local navZone = Instance.new("TextButton")
	navZone.Name = "OpenNavBtn"
	navZone.Size = UDim2.fromOffset(42, 42)
	navZone.Position = UDim2.fromOffset(496, 7)
	navZone.BackgroundTransparency = 1
	navZone.Text = ""
	navZone.ZIndex = 700007
	navZone.Parent = blackBar

	local navIco = Instance.new("ImageLabel")
	navIco.Size = UDim2.fromOffset(35, 35)
	navIco.Position = UDim2.fromOffset(3, 3)
	navIco.BackgroundTransparency = 1
	navIco.ZIndex = 700008
	RealV7SpriteCache.applySprite(navIco, "ui_chrome", "icon_hotel")
	navIco.Parent = navZone
	navZone.MouseButton1Click:Connect(function()
		callbacks.onOpenNavigator()
	end)

	local enterBtn = ClassicTheme.createRealButton(
		blackBar,
		"EnterWelcomeBtn",
		"Enter Welcome Lounge",
		146,
		UDim2.fromOffset(546, 16),
		700008
	)
	enterBtn.MouseButton1Click:Connect(function()
		callbacks.onEnterWelcomeLounge()
	end)

	-- 5. Right: Real Habbo Club Crest (`icon_hc`) + status + Help `?` icon
	local hcZone = Instance.new("TextButton")
	hcZone.Name = "HotelHCZone"
	hcZone.Size = UDim2.fromOffset(112, 44)
	hcZone.Position = UDim2.new(1, -150, 0, 6)
	hcZone.BackgroundTransparency = 1
	hcZone.Text = ""
	hcZone.ZIndex = 700007
	hcZone.Parent = blackBar

	local hcIco = Instance.new("ImageLabel")
	hcIco.Size = UDim2.fromOffset(33, 39)
	hcIco.Position = UDim2.fromOffset(0, 2)
	hcIco.BackgroundTransparency = 1
	hcIco.ZIndex = 700008
	RealV7SpriteCache.applySprite(hcIco, "ui_chrome", "icon_hc")
	hcIco.Parent = hcZone

	local statsLabel = ClassicTheme.createLabel(
		hcZone,
		"StatsText",
		"Habbo Club\nJoin!",
		UDim2.fromOffset(74, 34),
		UDim2.fromOffset(36, 6),
		10,
		false,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Left
	)
	statsLabel.TextWrapped = true
	statsLabel.ZIndex = 700008

	hcZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenBadges ~= nil then
			callbacks.onOpenBadges()
		end
	end)

	local helpIco = Instance.new("ImageLabel")
	helpIco.Name = "HotelHelpIcon"
	helpIco.Size = UDim2.fromOffset(20, 30)
	helpIco.Position = UDim2.new(1, -30, 0, 12)
	helpIco.BackgroundTransparency = 1
	helpIco.ZIndex = 700008
	RealV7SpriteCache.applySprite(helpIco, "ui_chrome", "icon_help")
	helpIco.Parent = blackBar

	local self: HotelViewState = {
		_root = root,
		_statsLabel = statsLabel,
		_nameLabel = nameLabel,
		_mottoLabel = mottoLabel,
		_creditsLabel = creditsLabel,
		_msgLabel = msgLabel,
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
		c.sprite.Position = UDim2.new(c.xScale, 0, 0, c.yOffset)
	end
end

function HotelView.setHotelStats(self: HotelViewState, totalUsers: number, roomCount: number)
	self._statsLabel.Text = string.format("Habbo Club\n%d online · %d rms", math.max(1, totalUsers), math.max(1, roomCount))
end

function HotelView.setPlayerInfo(self: HotelViewState, name: string, motto: string?, credits: number?, unreadPMs: number?)
	self._nameLabel.Text = name
	if motto ~= nil then
		self._mottoLabel.Text = if motto ~= "" then motto else "Classic 2005 Habbo!"
	end
	if credits ~= nil then
		self._creditsLabel.Text = string.format("%d Credits\nHow To get?", math.max(0, math.floor(credits)))
	end
	if unreadPMs ~= nil then
		self._msgLabel.Text = string.format("%d New Message(s)\n0 Friend Request(s)", math.max(0, unreadPMs))
	end
end

function HotelView.destroy(self: HotelViewState)
	self._root:Destroy()
end

return HotelView
