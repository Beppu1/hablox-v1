--!strict
--[[
	HotelView.luau
	Exact 1:1 2005-2007 Habbo UK Hotel View Screen (matching Habborator / Habbo Ages screenshots!):
	- Full-bleed sky (#84CCE8) + crisp 720x434 authentic hh_entry_uk.cst Hotel View exterior
	  (orange Habbo tower, yellow HABBO HOTEL rooftop sign, hedge maze garden, London bus & cab)
	  with gentle drifting pixel clouds.
	- Authentic 56px SOLID BLACK `#000000` Hotel View bottom status bar:
	  [Avatar Head + Username/Motto/"Update My Habbo ID >>"]
	  [Console Icon + "0 New Message(s) / 0 Friend Request(s)"]
	  [Coins Icon + "X Credits / How To get?"]
	  [Navigator Icon + "Enter Welcome Lounge"]
	  [HC Badge + "Habbo Club"] [? Help]
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type HotelViewCallbacks = {
	onEnterWelcomeLounge: () -> (),
	onOpenNavigator: () -> (),
	onOpenWardrobe: () -> (),
	onOpenConsole: (() -> ())?,
	onOpenPurse: (() -> ())?,
	onOpenBadges: (() -> ())?,
}

export type HotelViewInstance = {
	setVisible: (self: HotelViewInstance, visible: boolean) -> (),
	setHotelStats: (self: HotelViewInstance, totalUsers: number, roomCount: number) -> (),
	setPlayerInfo: (self: HotelViewInstance, name: string, motto: string?, credits: number?, unreadPMs: number?) -> (),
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
	_nameLabel: TextLabel,
	_mottoLabel: TextLabel,
	_creditsLabel: TextLabel,
	_msgLabel: TextLabel,
	_clouds: { CloudDrift },
}

local HotelView = {}
HotelView.__index = HotelView

local BOTTOM_BAR_H = 56
local TOP_HEADER_H = 26

function HotelView.new(parent: Instance, callbacks: HotelViewCallbacks): HotelViewInstance
	local root = Instance.new("Frame")
	root.Name = "HotelView"
	root.Size = UDim2.new(1, 0, 1, -TOP_HEADER_H)
	root.Position = UDim2.fromOffset(0, TOP_HEADER_H)
	-- Exact entry.visual Habbo UK sky color (#84CCE8)
	root.BackgroundColor3 = Color3.fromRGB(132, 204, 232)
	root.BorderSizePixel = 0
	root.ClipsDescendants = true
	root.Active = true
	root.ZIndex = 100
	root.Visible = false
	root.Parent = parent

	-- REAL 1:1 October 2005 Habbo UK Hotel View artwork (720x434 from hh_entry_uk.cst!)
	local backdrop = Instance.new("ImageLabel")
	backdrop.Name = "HabboUKBackdrop"
	backdrop.AnchorPoint = Vector2.new(0.5, 1)
	backdrop.Position = UDim2.new(0.5, 0, 1, -BOTTOM_BAR_H)
	backdrop.Size = UDim2.new(1, 0, 1, -BOTTOM_BAR_H)
	backdrop.BackgroundTransparency = 1
	backdrop.BorderSizePixel = 0
	backdrop.ZIndex = 105
	RealV7SpriteCache.applySprite(backdrop, "hotel_view", "backdrop")
	backdrop.ScaleType = Enum.ScaleType.Crop
	backdrop.Parent = root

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

	-- =========================================================================
	-- EXACT SOLID BLACK `#000000` 56px HOTEL VIEW BOTTOM BAR (Habborator 1:1!)
	-- =========================================================================
	local blackBar = Instance.new("Frame")
	blackBar.Name = "HotelBlackBar"
	blackBar.Size = UDim2.new(1, 0, 0, BOTTOM_BAR_H)
	blackBar.Position = UDim2.new(0, 0, 1, -BOTTOM_BAR_H)
	blackBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	blackBar.BorderSizePixel = 0
	blackBar.Active = true
	blackBar.ZIndex = 700005
	blackBar.Parent = root

	local barTopLine = Instance.new("Frame")
	barTopLine.Size = UDim2.new(1, 0, 0, 1)
	barTopLine.BackgroundColor3 = Color3.fromRGB(48, 48, 48)
	barTopLine.BorderSizePixel = 0
	barTopLine.ZIndex = 700006
	barTopLine.Parent = blackBar

	-- 1. Left: Real layered Habbo Avatar Head + Username + Motto + "Update My Habbo ID >>"
	local headWrap = Instance.new("Frame")
	headWrap.Name = "MiniHead"
	headWrap.Size = UDim2.fromOffset(40, 44)
	headWrap.Position = UDim2.fromOffset(10, 6)
	headWrap.BackgroundTransparency = 1
	headWrap.ZIndex = 700006
	headWrap.Parent = blackBar

	local headParts = {
		{ k = "std_hd_001_2_0", c = Color3.fromRGB(248, 206, 170), z = 700007 },
		{ k = "std_fc_001_2_0", c = Color3.fromRGB(248, 206, 170), z = 700008 },
		{ k = "std_ey_001_2_0", c = Color3.fromRGB(255, 255, 255), z = 700009 },
		{ k = "std_hr_001_2_0", c = Color3.fromRGB(116, 72, 36), z = 700010 },
	}
	for _, p in headParts do
		local img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.ImageColor3 = p.c
		img.ZIndex = p.z
		local r = RealV7SpriteCache.applySprite(img, "avatars", p.k)
		if r ~= nil then
			img.Size = UDim2.fromOffset(r.w, r.h)
			img.Position = UDim2.fromOffset(20 - r.ax, 48 - r.ay)
		end
		img.Parent = headWrap
	end

	local nameLabel = ClassicTheme.createLabel(
		blackBar,
		"HotelPlayerName",
		"Habbo",
		UDim2.fromOffset(145, 14),
		UDim2.fromOffset(54, 6),
		11,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Left
	)
	nameLabel.ZIndex = 700007

	local mottoLabel = ClassicTheme.createLabel(
		blackBar,
		"HotelPlayerMotto",
		"Classic 2005 Habbo!",
		UDim2.fromOffset(145, 13),
		UDim2.fromOffset(54, 21),
		10,
		false,
		Color3.fromRGB(186, 186, 186),
		Enum.TextXAlignment.Left
	)
	mottoLabel.ZIndex = 700007

	local updateIdBtn = Instance.new("TextButton")
	updateIdBtn.Name = "OpenLookBtn"
	updateIdBtn.Size = UDim2.fromOffset(145, 14)
	updateIdBtn.Position = UDim2.fromOffset(54, 36)
	updateIdBtn.BackgroundTransparency = 1
	updateIdBtn.BorderSizePixel = 0
	updateIdBtn.Font = ClassicTheme.FontMain
	updateIdBtn.Text = "Update My Habbo ID >>"
	updateIdBtn.TextSize = 10
	updateIdBtn.TextColor3 = Color3.fromRGB(238, 238, 238)
	updateIdBtn.TextXAlignment = Enum.TextXAlignment.Left
	updateIdBtn.ZIndex = 700008
	updateIdBtn.Parent = blackBar
	updateIdBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenWardrobe()
	end)

	-- 2. Console Block: Yellow Console icon + "0 New Message(s) / 0 Friend Request(s)"
	local consoleZone = Instance.new("TextButton")
	consoleZone.Name = "HotelConsoleZone"
	consoleZone.Size = UDim2.fromOffset(150, 44)
	consoleZone.Position = UDim2.fromOffset(210, 6)
	consoleZone.BackgroundTransparency = 1
	consoleZone.Text = ""
	consoleZone.ZIndex = 700007
	consoleZone.Parent = blackBar

	local conIco = Instance.new("ImageLabel")
	conIco.Size = UDim2.fromOffset(20, 35)
	conIco.Position = UDim2.fromOffset(2, 4)
	conIco.BackgroundTransparency = 1
	conIco.ZIndex = 700008
	RealV7SpriteCache.applySprite(conIco, "ui_chrome", "icon_console_dark")
	conIco.Parent = consoleZone

	local msgLabel = ClassicTheme.createLabel(
		consoleZone,
		"HotelMsgCount",
		"0 New Message(s)\n0 Friend Request(s)",
		UDim2.fromOffset(122, 34),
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

	-- 3. Purse Block: Gold Coins icon + "200 Credits / How To get?"
	local purseZone = Instance.new("TextButton")
	purseZone.Name = "HotelPurseZone"
	purseZone.Size = UDim2.fromOffset(126, 44)
	purseZone.Position = UDim2.fromOffset(368, 6)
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

	-- 4. Navigator + Quick Enter Welcome Lounge button
	local navZone = Instance.new("TextButton")
	navZone.Name = "OpenNavBtn"
	navZone.Size = UDim2.fromOffset(42, 42)
	navZone.Position = UDim2.fromOffset(502, 7)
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
		UDim2.fromOffset(552, 16),
		700008
	)
	enterBtn.MouseButton1Click:Connect(function()
		callbacks.onEnterWelcomeLounge()
	end)

	-- 5. Right: Real Habbo Club Crest (`icon_hc`) + status + Help `?` icon
	local hcZone = Instance.new("TextButton")
	hcZone.Name = "HotelHCZone"
	hcZone.Size = UDim2.fromOffset(108, 44)
	hcZone.Position = UDim2.new(1, -148, 0, 6)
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
		"Habbo Club\nClassic VIP",
		UDim2.fromOffset(72, 34),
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
		c.frame.Position = UDim2.new(c.xScale, 0, 0, c.yOffset)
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
		self._creditsLabel.Text = string.format("%d Credits\nHow To get?", credits)
	end
	if unreadPMs ~= nil then
		self._msgLabel.Text = string.format("%d New Message(s)\n0 Friend Request(s)", unreadPMs)
	end
end

function HotelView.destroy(self: HotelViewState)
	self._root:Destroy()
end

return HotelView
