--!strict
--[[
	HotelView.luau
	100% Authentic 1:1 Habbo Hotel View (exact pixel layout matching reference `image-11.png`
	& classic Shockwave `hh_entry_uk.cst` / `entry.visual`):
	- Pure-black 52px top letterbox band (`TopBlackBar`) with gold hotel spire tip poking above horizon
	- Full-width seamless sky band (`#84CCE8` left / `#6FAECA` right) with real Shockwave drifting pixel clouds
	- Exact aspect-preserving 720x434 Habbo UK isometric Hotel Tower, Gardens, Red Bus & Hedge Maze
	  anchored left so the entire tower, spire, and front red-awning entrance remain 100% uncropped
	  on every screen size (4:3, 16:9, 4K, Mobile)
	- Iconic flush top-left yellow diagonal HABBO HOTEL corner ribbon (`corner_element`, 182x168)
	  overlapping TopBlackBar & hotel sky
	- Exact 56px pure-black bottom dock (`HotelBlackBar`) with ALL 6 authentic functional elements:
	    1. Real layered V7 player avatar head portrait + Username + underlined `Update my Habbo ID >>` (opens Wardrobe)
	    2. Yellow Handheld Console PDA (`icon_console`) + live `N New Message(s)` / `N Friend Request(s)` (opens Console)
	    3. Leather Purse (`icon_purse`) + live `N Credits` / underlined `How to get?` (opens Purse)
	    4. Blue/Gold 4-Arrow Navigator icon (`icon_hotel`) (toggles Hotel Navigator)
	    5. Gold/Brown Habbo Club crest (`icon_hc`) + `Habbo Club` / `Join!` (opens Badges / HC)
	    6. Blue pixel Help `?` button (`icon_help`) (opens classic Habbo Help window)
	- Rendered cleanly at ZIndex = 550000..550020 (strictly BELOW WindowManager 601000+ so Navigator,
	  Console, Purse, Wardrobe, Badges, and Help float crisp & interactive on top of the Hotel View!)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local FigureCodec = require(Shared.Avatar.FigureCodec)
local ClassicTheme = require("./ClassicTheme")
local RealV7SpriteCache = require("../Render/RealV7SpriteCache")

export type HotelViewCallbacks = {
	onEnterWelcomeLounge: () -> (),
	onOpenNavigator: () -> (),
	onOpenConsole: (() -> ())?,
	onOpenPurse: (() -> ())?,
	onOpenWardrobe: (() -> ())?,
	onOpenBadges: (() -> ())?,
	onOpenHelp: (() -> ())?,
}

export type HotelViewInstance = {
	setVisible: (self: HotelViewInstance, visible: boolean) -> (),
	setHotelStats: (self: HotelViewInstance, totalUsers: number, roomCount: number) -> (),
	setPlayerInfo: (
		self: HotelViewInstance,
		name: string,
		motto: string?,
		credits: number?,
		unreadPMs: number?,
		friendRequests: number?
	) -> (),
	setAvatarLook: (self: HotelViewInstance, figure: string, gender: ("M" | "F")?) -> (),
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
	_sceneBand: Frame,
	_bgArt: ImageLabel,
	_doorHotspot: TextButton,
	_headPortrait: Frame,
	_nameLabel: TextLabel,
	_creditsLine: TextLabel,
	_msgLine1: TextLabel,
	_msgLine2: TextLabel,
	_hcLine2: TextLabel,
	_clouds: { CloudItem },
	_lastFigure: string,
	_lastGender: "M" | "F",
}

local HotelView = {}
HotelView.__index = HotelView

local HV_Z = 550000 -- Strictly below InfoStand (580000) & WindowManager floating windows (601000+)!
local TOP_BAR_H = 52
local BOT_BAR_H = 56
local BACKDROP_W = 720
local BACKDROP_H = 434

local WHITE = Color3.fromRGB(255, 255, 255)
local HOVER_GOLD = Color3.fromRGB(255, 204, 51)

local function rgbColor(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

-- Renders the real front-facing (dir=3) Habbo V7 Avatar Head Portrait into the bottom-left dock slot
local function populateHeadPortrait(box: Frame, figure: string, gender: "M" | "F")
	for _, ch in box:GetChildren() do
		ch:Destroy()
	end

	local decoded = FigureCodec.decode(figure)
		or FigureCodec.decode(if gender == "F" then FigureCodec.DEFAULT_FIGURE_F else FigureCodec.DEFAULT_FIGURE_M)
	if decoded == nil then
		return
	end

	local isFem = (gender == "F") or (decoded.hr.setId >= 500)
	local skin = rgbColor(FigureCodec.resolvePartRGB("hd", decoded.hd.colorId))
	local hair = rgbColor(FigureCodec.resolvePartRGB("hr", decoded.hr.colorId))
	local shirt = rgbColor(FigureCodec.resolvePartRGB("ch", decoded.ch.colorId))

	local hdMod = if isFem then "002" else "001"
	local eyMod = if isFem then "002" else "001"
	local maleHairs = { "001", "002", "003", "004" }
	local femaleHairs = { "501", "502", "503", "504" }
	local hairList = if isFem then femaleHairs else maleHairs
	local hrMod = hairList[((math.max(0, math.floor(decoded.hr.setId / 5))) % #hairList) + 1]

	local parts: { { key: string, tint: Color3?, zOff: number } } = {
		{ key = "std_bd_001_3_0", tint = skin, zOff = 0 },
		{ key = "std_ch_001_3_0", tint = shirt, zOff = 1 },
		{ key = "std_hd_" .. hdMod .. "_3_0", tint = skin, zOff = 2 },
		{ key = "std_fc_001_3_0", tint = skin, zOff = 3 },
		{ key = "std_ey_" .. eyMod .. "_3_0", tint = nil, zOff = 4 },
		{ key = "std_hr_" .. hrMod .. "_3_0", tint = hair, zOff = 5 },
	}

	local anchorX = 19
	local anchorY = 74
	for _, p in parts do
		local img = Instance.new("ImageLabel")
		img.Name = "Head_" .. p.key
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.ZIndex = HV_Z + 8 + p.zOff
		local rect = RealV7SpriteCache.applySprite(img, "avatars", p.key, p.tint)
		if rect == nil then
			-- Fallback to base 001 model if variant missing
			local fallbackKey = string.gsub(p.key, "_%d%d%d_", "_001_")
			rect = RealV7SpriteCache.applySprite(img, "avatars", fallbackKey, p.tint)
		end
		if rect ~= nil then
			img.Size = UDim2.fromOffset(rect.w, rect.h)
			img.Position = UDim2.fromOffset(anchorX - rect.ax, anchorY - rect.ay)
			img.Parent = box
		else
			img:Destroy()
		end
	end
end

local function updateSceneLayout(self: HotelViewState)
	local abs = self._sceneBand.AbsoluteSize
	local sw = if abs ~= nil and abs.X > 0 then abs.X else 720
	local sh = if abs ~= nil and abs.Y > 0 then abs.Y else 432

	-- Exact 720:434 aspect ratio fitted to 100% of SceneBand height, anchored flush left!
	local bgH = math.max(1, math.floor(sh))
	local bgW = math.max(sw, math.floor(bgH * BACKDROP_W / BACKDROP_H + 0.5))
	-- On widescreen (sw > bgH * 720/434), preserve exact uncropped 720:434 proportions anchored left
	local naturalW = math.floor(bgH * BACKDROP_W / BACKDROP_H + 0.5)
	if sw >= naturalW then
		bgW = naturalW
	end

	self._bgArt.Size = UDim2.fromOffset(bgW, bgH)
	self._bgArt.Position = UDim2.fromOffset(0, 0)

	-- Keep clickable front-door hotspot aligned over the Hotel's red front entrance awning (216..260, 374..416)!
	self._doorHotspot.Position = UDim2.fromOffset(
		math.floor(bgW * (214 / BACKDROP_W)),
		math.floor(bgH * (372 / BACKDROP_H))
	)
	self._doorHotspot.Size = UDim2.fromOffset(
		math.max(36, math.floor(bgW * (48 / BACKDROP_W))),
		math.max(32, math.floor(bgH * (46 / BACKDROP_H)))
	)
end

function HotelView.new(parent: Instance, callbacks: HotelViewCallbacks): HotelViewInstance
	-- Full-viewport Hotel View rooted in pure #000000 for seamless top & bottom Shockwave bars
	local root = Instance.new("Frame")
	root.Name = "HotelView"
	root.Size = UDim2.fromScale(1, 1)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	root.BorderSizePixel = 0
	root.ZIndex = HV_Z
	root.Parent = parent

	-- =========================================================================
	-- 1. AUTHENTIC 52PX PURE-BLACK TOP BAND (`image-11.png` exact!)
	-- =========================================================================
	local topBlackBar = Instance.new("Frame")
	topBlackBar.Name = "TopBlackBar"
	topBlackBar.Size = UDim2.new(1, 0, 0, TOP_BAR_H)
	topBlackBar.Position = UDim2.fromOffset(0, 0)
	topBlackBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	topBlackBar.BorderSizePixel = 0
	topBlackBar.ZIndex = HV_Z + 4
	topBlackBar.Parent = root

	-- =========================================================================
	-- 2. MIDDLE HOTEL SCENE BAND (y=52 to 1,-56): SKY + CLOUDS + 720x434 BACKDROP
	-- =========================================================================
	local sceneBand = Instance.new("Frame")
	sceneBand.Name = "HotelSceneBand"
	sceneBand.Size = UDim2.new(1, 0, 1, -(TOP_BAR_H + BOT_BAR_H))
	sceneBand.Position = UDim2.fromOffset(0, TOP_BAR_H)
	sceneBand.BackgroundColor3 = Color3.fromRGB(111, 174, 202) -- Exact #6FAECA right sky continuation
	sceneBand.BorderSizePixel = 0
	sceneBand.ClipsDescendants = true
	sceneBand.ZIndex = HV_Z + 1
	sceneBand.Parent = root

	-- Left sky fill (#84CCE8) matching left half of hh_entry_uk backdrop
	local leftSky = Instance.new("Frame")
	leftSky.Name = "LeftSkyFill"
	leftSky.Size = UDim2.fromScale(0.45, 1)
	leftSky.Position = UDim2.fromOffset(0, 0)
	leftSky.BackgroundColor3 = Color3.fromRGB(132, 204, 232)
	leftSky.BorderSizePixel = 0
	leftSky.ZIndex = HV_Z + 1
	leftSky.Parent = sceneBand

	-- Pixel-measured right-edge (x=719) horizon continuations for seamless widescreen (16:9 / 4K)!
	local function addRightBand(name: string, y0: number, y1: number, col: Color3)
		local band = Instance.new("Frame")
		band.Name = name
		band.Size = UDim2.fromScale(0.55, y1 - y0)
		band.Position = UDim2.fromScale(0.45, y0)
		band.BackgroundColor3 = col
		band.BorderSizePixel = 0
		band.ZIndex = HV_Z + 1
		band.Parent = sceneBand
	end
	addRightBand("RightHorizonLine", 0.772, 0.774, Color3.fromRGB(0, 0, 0))
	addRightBand("RightGrassContinuation", 0.774, 0.908, Color3.fromRGB(102, 153, 0))
	addRightBand("RightCurbLine", 0.908, 0.910, Color3.fromRGB(0, 0, 0))
	addRightBand("RightSidewalkContinuation", 0.910, 0.926, Color3.fromRGB(170, 170, 170))
	addRightBand("RightStreetLine", 0.926, 0.929, Color3.fromRGB(0, 0, 0))
	addRightBand("RightRoadContinuation", 0.929, 1.000, Color3.fromRGB(136, 136, 136))

	-- REAL 720x434 October 2005 Habbo UK Isometric Hotel View artwork (`hh_entry_uk.cst`)
	local bgArt = Instance.new("ImageLabel")
	bgArt.Name = "HabboUKBackdrop"
	bgArt.Size = UDim2.fromOffset(BACKDROP_W, BACKDROP_H)
	bgArt.Position = UDim2.fromOffset(0, 0)
	bgArt.BackgroundTransparency = 1
	bgArt.ScaleType = Enum.ScaleType.Stretch
	bgArt.ResampleMode = Enum.ResamplerMode.Pixelated
	bgArt.ZIndex = HV_Z + 2
	RealV7SpriteCache.applySprite(bgArt, "hotel_view", "backdrop")
	bgArt.Parent = sceneBand

	-- Real Shockwave drifting pixel-art clouds (`cloud_0/1/2`) drifting smoothly across the upper sky
	local clouds: { CloudItem } = {}
	local cloudConfigs = {
		{ spriteKey = "cloud_0_left",  x = 0.08, y = 14, speed = 0.0042 },
		{ spriteKey = "cloud_1_left",  x = 0.44, y = 10, speed = 0.0032 },
		{ spriteKey = "cloud_0_right", x = 0.72, y = 24, speed = 0.0048 },
		{ spriteKey = "cloud_2_right", x = 0.88, y = 34, speed = 0.0026 },
	}
	for i, cfg in ipairs(cloudConfigs) do
		local cImg = Instance.new("ImageLabel")
		cImg.Name = "SkyCloud_" .. tostring(i)
		cImg.BackgroundTransparency = 1
		cImg.BorderSizePixel = 0
		cImg.ResampleMode = Enum.ResamplerMode.Pixelated
		cImg.ZIndex = HV_Z + 3
		local rect = RealV7SpriteCache.applySprite(cImg, "ui_chrome", cfg.spriteKey)
		if rect ~= nil then
			cImg.Size = UDim2.fromOffset(rect.w, rect.h)
		else
			cImg.Size = UDim2.fromOffset(42, 31)
		end
		cImg.Position = UDim2.new(cfg.x, 0, 0, cfg.y)
		cImg.Parent = sceneBand
		table.insert(clouds, {
			sprite = cImg,
			xScale = cfg.x,
			yOffset = cfg.y,
			speed = cfg.speed,
		})
	end

	-- Interactive Hotel Front Door hotspot (clicking the Hotel's red entrance awning enters Welcome Lounge!)
	local doorHotspot = Instance.new("TextButton")
	doorHotspot.Name = "EnterWelcomeBtn"
	doorHotspot.Text = ""
	doorHotspot.AutoButtonColor = false
	doorHotspot.BackgroundTransparency = 1
	doorHotspot.BorderSizePixel = 0
	doorHotspot.Size = UDim2.fromOffset(48, 46)
	doorHotspot.Position = UDim2.fromOffset(214, 372)
	doorHotspot.ZIndex = HV_Z + 4
	doorHotspot.Parent = sceneBand

	doorHotspot.MouseButton1Click:Connect(function()
		callbacks.onEnterWelcomeLounge()
	end)

	-- =========================================================================
	-- 3. ICONIC TOP-LEFT YELLOW DIAGONAL `HABBO HOTEL` CORNER RIBBON (182x168 at 0,0)
	-- =========================================================================
	local cornerRibbon = Instance.new("ImageLabel")
	cornerRibbon.Name = "HabboCornerRibbon"
	cornerRibbon.Size = UDim2.fromOffset(182, 168)
	cornerRibbon.Position = UDim2.fromOffset(0, 0)
	cornerRibbon.BackgroundTransparency = 1
	cornerRibbon.BorderSizePixel = 0
	cornerRibbon.ResampleMode = Enum.ResamplerMode.Pixelated
	cornerRibbon.ZIndex = HV_Z + 6
	RealV7SpriteCache.applySprite(cornerRibbon, "ui_chrome", "corner_element")
	cornerRibbon.Parent = root

	-- =========================================================================
	-- 4. EXACT 1:1 `image-11.png` 56PX PURE-BLACK BOTTOM DOCK (`HotelBlackBar`)
	-- =========================================================================
	local blackBar = Instance.new("Frame")
	blackBar.Name = "HotelBlackBar"
	blackBar.Size = UDim2.new(1, 0, 0, BOT_BAR_H)
	blackBar.Position = UDim2.new(0, 0, 1, -BOT_BAR_H)
	blackBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	blackBar.BorderSizePixel = 0
	blackBar.ZIndex = HV_Z + 6
	blackBar.Parent = root

	-- Element 1 (Left, ~2%): Real Layered V7 Avatar Head Portrait + Name + underlined "Update my Habbo ID >>"
	local profileZone = Instance.new("TextButton")
	profileZone.Name = "HotelProfileZone"
	profileZone.Size = UDim2.fromOffset(186, 48)
	profileZone.Position = UDim2.new(0.018, 0, 0, 4)
	profileZone.BackgroundTransparency = 1
	profileZone.BorderSizePixel = 0
	profileZone.AutoButtonColor = false
	profileZone.Text = ""
	profileZone.ZIndex = HV_Z + 7
	profileZone.Parent = blackBar

	local headPortrait = Instance.new("Frame")
	headPortrait.Name = "HotelHeadPortrait"
	headPortrait.Size = UDim2.fromOffset(38, 48)
	headPortrait.Position = UDim2.fromOffset(0, 0)
	headPortrait.BackgroundTransparency = 1
	headPortrait.ClipsDescendants = true
	headPortrait.ZIndex = HV_Z + 8
	headPortrait.Parent = profileZone

	local nameLabel = ClassicTheme.createLabel(
		profileZone,
		"PlayerName",
		"Habbo",
		UDim2.fromOffset(142, 14),
		UDim2.fromOffset(42, 6),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	nameLabel.ZIndex = HV_Z + 8

	local updateIdLabel = ClassicTheme.createLabel(
		profileZone,
		"UpdateIdLink",
		"Update my Habbo ID >>",
		UDim2.fromOffset(144, 14),
		UDim2.fromOffset(42, 26),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	updateIdLabel.ZIndex = HV_Z + 8

	local updateIdUnderline = Instance.new("Frame")
	updateIdUnderline.Name = "UpdateIdUnderline"
	updateIdUnderline.Size = UDim2.fromOffset(115, 1)
	updateIdUnderline.Position = UDim2.fromOffset(42, 39)
	updateIdUnderline.BackgroundColor3 = WHITE
	updateIdUnderline.BorderSizePixel = 0
	updateIdUnderline.ZIndex = HV_Z + 8
	updateIdUnderline.Parent = profileZone

	profileZone.MouseEnter:Connect(function()
		updateIdLabel.TextColor3 = HOVER_GOLD
		updateIdUnderline.BackgroundColor3 = HOVER_GOLD
	end)
	profileZone.MouseLeave:Connect(function()
		updateIdLabel.TextColor3 = WHITE
		updateIdUnderline.BackgroundColor3 = WHITE
	end)
	profileZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenWardrobe ~= nil then
			callbacks.onOpenWardrobe()
		end
	end)

	-- Element 2 (~28.5%): Yellow Console PDA (`icon_console`) + "0 New Message(s)" / "0 Friend Request(s)"
	local consoleZone = Instance.new("TextButton")
	consoleZone.Name = "HotelConsoleZone"
	consoleZone.Size = UDim2.fromOffset(146, 48)
	consoleZone.Position = UDim2.new(0.285, 0, 0, 4)
	consoleZone.BackgroundTransparency = 1
	consoleZone.BorderSizePixel = 0
	consoleZone.AutoButtonColor = false
	consoleZone.Text = ""
	consoleZone.ZIndex = HV_Z + 7
	consoleZone.Parent = blackBar

	local conIco = Instance.new("ImageLabel")
	conIco.Name = "ConsoleIcon"
	conIco.Size = UDim2.fromOffset(20, 35)
	conIco.Position = UDim2.fromOffset(0, 7)
	conIco.BackgroundTransparency = 1
	conIco.ResampleMode = Enum.ResamplerMode.Pixelated
	conIco.ZIndex = HV_Z + 8
	RealV7SpriteCache.applySprite(conIco, "ui_chrome", "icon_console")
	conIco.Parent = consoleZone

	local msgLine1 = ClassicTheme.createLabel(
		consoleZone,
		"HotelMsgLine1",
		"0 New Message(s)",
		UDim2.fromOffset(120, 14),
		UDim2.fromOffset(26, 10),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	msgLine1.ZIndex = HV_Z + 8

	local msgLine2 = ClassicTheme.createLabel(
		consoleZone,
		"HotelMsgLine2",
		"0 Friend Request(s)",
		UDim2.fromOffset(120, 14),
		UDim2.fromOffset(26, 25),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	msgLine2.ZIndex = HV_Z + 8

	consoleZone.MouseEnter:Connect(function()
		msgLine1.TextColor3 = HOVER_GOLD
		msgLine2.TextColor3 = HOVER_GOLD
	end)
	consoleZone.MouseLeave:Connect(function()
		msgLine1.TextColor3 = WHITE
		msgLine2.TextColor3 = WHITE
	end)
	consoleZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenConsole ~= nil then
			callbacks.onOpenConsole()
		end
	end)

	-- Element 3 (~49.5%): Leather Purse (`icon_purse`) + "200 Credits" / underlined "How to get?"
	local purseZone = Instance.new("TextButton")
	purseZone.Name = "HotelPurseZone"
	purseZone.Size = UDim2.fromOffset(122, 48)
	purseZone.Position = UDim2.new(0.495, 0, 0, 4)
	purseZone.BackgroundTransparency = 1
	purseZone.BorderSizePixel = 0
	purseZone.AutoButtonColor = false
	purseZone.Text = ""
	purseZone.ZIndex = HV_Z + 7
	purseZone.Parent = blackBar

	local purseIco = Instance.new("ImageLabel")
	purseIco.Name = "PurseIcon"
	purseIco.Size = UDim2.fromOffset(27, 31)
	purseIco.Position = UDim2.fromOffset(0, 9)
	purseIco.BackgroundTransparency = 1
	purseIco.ResampleMode = Enum.ResamplerMode.Pixelated
	purseIco.ZIndex = HV_Z + 8
	RealV7SpriteCache.applySprite(purseIco, "ui_chrome", "icon_purse")
	purseIco.Parent = purseZone

	local creditsLine = ClassicTheme.createLabel(
		purseZone,
		"HotelCreditsText",
		"200 Credits",
		UDim2.fromOffset(88, 14),
		UDim2.fromOffset(33, 10),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	creditsLine.ZIndex = HV_Z + 8

	local howToGetLabel = ClassicTheme.createLabel(
		purseZone,
		"HowToGetLink",
		"How to get?",
		UDim2.fromOffset(88, 14),
		UDim2.fromOffset(33, 25),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	howToGetLabel.ZIndex = HV_Z + 8

	local howToGetUnderline = Instance.new("Frame")
	howToGetUnderline.Name = "HowToGetUnderline"
	howToGetUnderline.Size = UDim2.fromOffset(62, 1)
	howToGetUnderline.Position = UDim2.fromOffset(33, 38)
	howToGetUnderline.BackgroundColor3 = WHITE
	howToGetUnderline.BorderSizePixel = 0
	howToGetUnderline.ZIndex = HV_Z + 8
	howToGetUnderline.Parent = purseZone

	purseZone.MouseEnter:Connect(function()
		howToGetLabel.TextColor3 = HOVER_GOLD
		howToGetUnderline.BackgroundColor3 = HOVER_GOLD
	end)
	purseZone.MouseLeave:Connect(function()
		howToGetLabel.TextColor3 = WHITE
		howToGetUnderline.BackgroundColor3 = WHITE
	end)
	purseZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenPurse ~= nil then
			callbacks.onOpenPurse()
		end
	end)

	-- Element 4 (~69.0%): Authentic Blue/Gold 4-Arrow Navigator Icon (`icon_hotel`, 35x35)
	local navZone = Instance.new("TextButton")
	navZone.Name = "OpenNavBtn"
	navZone.Size = UDim2.fromOffset(42, 44)
	navZone.Position = UDim2.new(0.690, 0, 0, 6)
	navZone.BackgroundTransparency = 1
	navZone.BorderSizePixel = 0
	navZone.AutoButtonColor = false
	navZone.Text = ""
	navZone.ZIndex = HV_Z + 7
	navZone.Parent = blackBar

	local navIco = Instance.new("ImageLabel")
	navIco.Name = "NavigatorIcon"
	navIco.Size = UDim2.fromOffset(35, 35)
	navIco.Position = UDim2.fromOffset(3, 5)
	navIco.BackgroundTransparency = 1
	navIco.ResampleMode = Enum.ResamplerMode.Pixelated
	navIco.ZIndex = HV_Z + 8
	RealV7SpriteCache.applySprite(navIco, "ui_chrome", "icon_hotel")
	navIco.Parent = navZone

	navZone.MouseButton1Click:Connect(function()
		callbacks.onOpenNavigator()
	end)

	-- Element 5 (~76.5%): Authentic Habbo Club Crest (`icon_hc`, 33x39) + "Habbo Club" / "Join!"
	local hcZone = Instance.new("TextButton")
	hcZone.Name = "HotelHCZone"
	hcZone.Size = UDim2.fromOffset(112, 48)
	hcZone.Position = UDim2.new(0.765, 0, 0, 4)
	hcZone.BackgroundTransparency = 1
	hcZone.BorderSizePixel = 0
	hcZone.AutoButtonColor = false
	hcZone.Text = ""
	hcZone.ZIndex = HV_Z + 7
	hcZone.Parent = blackBar

	local hcIco = Instance.new("ImageLabel")
	hcIco.Name = "HCIcon"
	hcIco.Size = UDim2.fromOffset(33, 39)
	hcIco.Position = UDim2.fromOffset(0, 5)
	hcIco.BackgroundTransparency = 1
	hcIco.ResampleMode = Enum.ResamplerMode.Pixelated
	hcIco.ZIndex = HV_Z + 8
	RealV7SpriteCache.applySprite(hcIco, "ui_chrome", "icon_hc")
	hcIco.Parent = hcZone

	local hcLine1 = ClassicTheme.createLabel(
		hcZone,
		"HCLine1",
		"Habbo Club",
		UDim2.fromOffset(74, 14),
		UDim2.fromOffset(40, 10),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	hcLine1.ZIndex = HV_Z + 8

	local hcLine2 = ClassicTheme.createLabel(
		hcZone,
		"HCLine2",
		"Join!",
		UDim2.fromOffset(74, 14),
		UDim2.fromOffset(40, 25),
		11,
		false,
		WHITE,
		Enum.TextXAlignment.Left
	)
	hcLine2.ZIndex = HV_Z + 8

	hcZone.MouseEnter:Connect(function()
		hcLine1.TextColor3 = HOVER_GOLD
		hcLine2.TextColor3 = HOVER_GOLD
	end)
	hcZone.MouseLeave:Connect(function()
		hcLine1.TextColor3 = WHITE
		hcLine2.TextColor3 = WHITE
	end)
	hcZone.MouseButton1Click:Connect(function()
		if callbacks.onOpenBadges ~= nil then
			callbacks.onOpenBadges()
		end
	end)

	-- Element 6 (Far Right): Clickable Blue Pixel Help `?` Button (`icon_help`, 20x30)
	local helpBtn = Instance.new("TextButton")
	helpBtn.Name = "HotelHelpBtn"
	helpBtn.Size = UDim2.fromOffset(28, 40)
	helpBtn.Position = UDim2.new(1, -34, 0, 8)
	helpBtn.BackgroundTransparency = 1
	helpBtn.BorderSizePixel = 0
	helpBtn.AutoButtonColor = false
	helpBtn.Text = ""
	helpBtn.ZIndex = HV_Z + 7
	helpBtn.Parent = blackBar

	local helpIco = Instance.new("ImageLabel")
	helpIco.Name = "HotelHelpIcon"
	helpIco.Size = UDim2.fromOffset(20, 30)
	helpIco.Position = UDim2.fromOffset(4, 5)
	helpIco.BackgroundTransparency = 1
	helpIco.ResampleMode = Enum.ResamplerMode.Pixelated
	helpIco.ZIndex = HV_Z + 8
	RealV7SpriteCache.applySprite(helpIco, "ui_chrome", "icon_help")
	helpIco.Parent = helpBtn

	helpBtn.MouseButton1Click:Connect(function()
		if callbacks.onOpenHelp ~= nil then
			callbacks.onOpenHelp()
		end
	end)

	local self: HotelViewState = {
		_root = root,
		_sceneBand = sceneBand,
		_bgArt = bgArt,
		_doorHotspot = doorHotspot,
		_headPortrait = headPortrait,
		_nameLabel = nameLabel,
		_creditsLine = creditsLine,
		_msgLine1 = msgLine1,
		_msgLine2 = msgLine2,
		_hcLine2 = hcLine2,
		_clouds = clouds,
		_lastFigure = "",
		_lastGender = "M",
	}
	setmetatable(self :: any, HotelView)

	-- Initial avatar head portrait & responsive backdrop layout
	populateHeadPortrait(headPortrait, FigureCodec.DEFAULT_FIGURE_M, "M")
	self._lastFigure = FigureCodec.DEFAULT_FIGURE_M
	updateSceneLayout(self)

	sceneBand:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		updateSceneLayout(self)
	end)

	return (self :: any) :: HotelViewInstance
end

function HotelView.setVisible(self: HotelViewState, visible: boolean)
	self._root.Visible = visible
	if visible then
		updateSceneLayout(self)
	end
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

function HotelView.setHotelStats(_self: HotelViewState, _totalUsers: number, _roomCount: number)
	-- Authentic 1:1 `image-11.png` keeps "Habbo Club / Join!" clean on the bottom dock
end

function HotelView.setPlayerInfo(
	self: HotelViewState,
	name: string,
	_motto: string?,
	credits: number?,
	unreadPMs: number?,
	friendRequests: number?
)
	if name ~= "" then
		self._nameLabel.Text = name
	end
	if credits ~= nil then
		self._creditsLine.Text = string.format("%d Credits", math.max(0, math.floor(credits)))
	end
	if unreadPMs ~= nil then
		self._msgLine1.Text = string.format("%d New Message(s)", math.max(0, math.floor(unreadPMs)))
	end
	if friendRequests ~= nil then
		self._msgLine2.Text = string.format("%d Friend Request(s)", math.max(0, math.floor(friendRequests)))
	end
end

function HotelView.setAvatarLook(self: HotelViewState, figure: string, gender: ("M" | "F")?)
	local g: "M" | "F" = if gender == "F" then "F" else "M"
	if figure ~= "" and (figure ~= self._lastFigure or g ~= self._lastGender) then
		self._lastFigure = figure
		self._lastGender = g
		populateHeadPortrait(self._headPortrait, figure, g)
	end
end

function HotelView.destroy(self: HotelViewState)
	self._root:Destroy()
end

return HotelView
