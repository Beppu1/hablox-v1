--!strict
--[[
	CatalogWindow.luau
	Authentic 1:1 2005-2007 Habbo Hotel Spiral-Bound Catalogue
	(pixel-exact match to hh_cat_gfx_all.cst `.window` specs + reference images 28-39):
	- Exact 446x447 `habbo_catalogue.window` chrome:
	  * Left (325x436): `#EFEFEF` spiral-bound notebook with real metal spiral coil (`cat_beam`),
	    dithered spiral shadow (`cat_beam_sd`), authentic stacked bottom page edge (`cat_page_btm`),
	    and exact `305x403` content clientrect at `(10, 31)`
	  * Right (`x=301..442`, `y=14..426`): steel-blue `#6794A7` drawer with dotted drag grille,
	    single `[X]` close button at `(419, 21)`, 18-row (`378px`) scrollable classic tab index at
	    `(325, 40)`, authentic 15px Habbo pixel scrollbar (`▲` / `≡` thumb / `▼`) at `(424, 40)`,
	    and seamless `#EFEFEF` active-tab paper bridge
	- 100% Volter (Goldfish) 9px Regular & Bold typography across every label, button, tab & TextBox
	- Complete 21 authentic classic Habbo categories (Frontpage, Spaces, Rares, Habbo Club, Area,
	  Candy, Iced, Lodge, Mode, Plastic, Pura, Love, Bathroom, Asian, Plants, Rugs, Accessories,
	  Trophies, Sports, Teleports, Rollers)
	- Exact 1:1 Sulake `.window` layouts:
	  1. `ctlg_frontpage2`: Hero banner, yellow starburst ("Need some Funky Furni for your Habbo room?"),
	     paint/wallpaper art (`cat_fp_pic4`), gold coins (`cat_fp_coins`), and authentic copy + Buy Credits link
	  2. `ctlg_spaces`: Authentic Sulake chrome (`cat_sp_bg_left/mid/right`, `cat_pl_bg_bar`, `cat_sp_prev_mask`),
	     pure solid Plain walls + all 19 authentic wall patterns (140+ colours) & 6 floor patterns (64 colours),
	     exact `VirtualRoomPreview` (`wall_l (1,1)`, `wall_r (67,1)`, `floor (1,59)`), instant live room apply
	  3. `ctlg_plasto`: Authentic Sulake chrome (`cat_pl_bg_left/mid/right/bar`), 3x2 shapes + 4x3 colour swatches
	  4. `ctlg_trophies`: Trophy model carousel + Gold/Silver/Bronze seals + engraved Volter dedication TextBox
	  5. `ctlg_layout2`: 3x5 (15-slot) `40x40` grid at 39px pitch, `< page X/Y >` arrows (only when >15 items),
	     frameless 1:1 furni preview (with Club Shop HC starburst), wrapped Name/Desc, and single `cat_price_box`
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local FurniCatalog = require(Shared.Furniture.FurniCatalog)
local RoomStyles = require(Shared.Config.RoomStyles)
local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type CatalogCallbacks = {
	onAcquireFurni: (defId: string) -> (),
	onApplyWall: (wallId: string) -> (),
	onApplyFloor: (floorId: string) -> (),
}

export type CatalogWindowInstance = {
	window: WindowManager.WindowHandle,
	setCredits: (self: CatalogWindowInstance, credits: number) -> (),
	toggle: (self: CatalogWindowInstance) -> (),
	show: (self: CatalogWindowInstance) -> (),
	hide: (self: CatalogWindowInstance) -> (),
	destroy: (self: CatalogWindowInstance) -> (),
}

type PlastoShapeSpec = {
	id: string,
	label: string,
	iconDefId: string,
	variants: { [string]: string },
	defaultColor: string,
}

type TrophyModelSpec = {
	label: string,
	hasMetals: boolean,
	goldDefId: string,
	silverDefId: string?,
	bronzeDefId: string?,
}

type CatalogState = {
	window: WindowManager.WindowHandle,
	_callbacks: CatalogCallbacks,
	_activeTab: string,
	_activePage: number,
	_selectedDefId: string?,
	_credits: number,
	_tabButtons: { [string]: TextButton },
	_tabsWrap: ScrollingFrame,
	_activeTabBridge: Frame,
	_scrollThumb: Frame,
	_headlineImg: ImageLabel,
	_frontpageArea: Frame,
	_spacesArea: Frame,
	_plastoArea: Frame,
	_trophiesArea: Frame,
	_furniArea: Frame,
	-- Standard furni page widgets
	_lineIntroLabel: TextLabel,
	_teaserWrap: Frame,
	_teaserImg: ImageLabel,
	_teaserStarburst: ImageLabel,
	_teaserHint: TextLabel,
	_gridSlots: { { btn: TextButton, bg: ImageLabel, thumb: ImageLabel } },
	_pageNavWrap: Frame,
	_pageLabel: TextLabel,
	_pagePrevBtn: ImageButton,
	_pageNextBtn: ImageButton,
	_previewBox: Frame,
	_previewImg: ImageLabel,
	_previewName: TextLabel,
	_previewDesc: TextLabel,
	_priceLabel: TextLabel,
	_buyBtn: TextButton,
	_slotDefIds: { [number]: string },
	-- Spaces virtual room widgets (independent Pattern x Colour!)
	_wallPatIdx: number,
	_wallColIdx: number,
	_floorPatIdx: number,
	_floorColIdx: number,
	_wallSwatchImg: ImageLabel,
	_floorSwatchImg: ImageLabel,
	_wallInfoLbl: TextLabel,
	_floorInfoLbl: TextLabel,
	_roomWallL: ImageLabel,
	_roomWallR: ImageLabel,
	_roomFloor: ImageLabel,
	-- Plasto shape+colour picker widgets
	_plastoShapeIdx: number,
	_plastoColorId: string,
	_plastoShapeBgs: { Frame },
	_plastoShapeStrokes: { UIStroke },
	_plastoColorBtns: { [string]: { btn: TextButton, img: ImageLabel, ring: Frame } },
	_plastoPreviewImg: ImageLabel,
	_plastoNameLbl: TextLabel,
	_plastoDescLbl: TextLabel,
	_plastoPriceLbl: TextLabel,
	-- Trophies builder widgets
	_trophyModelIdx: number,
	_trophyMetal: "gold" | "silver" | "bronze",
	_trophyPreviewImg: ImageLabel,
	_trophyModelLbl: TextLabel,
	_trophyPriceLbl: TextLabel,
	_trophySealRings: { [string]: Frame },
	_trophyNoteBox: TextBox,
	-- Lazy cat_pages hydration
	_catPagesHydrated: boolean,
	_hydrateCatPages: () -> (),
}

local CatalogWindow = {}
CatalogWindow.__index = CatalogWindow

-- Complete authentic 2005-2007 Habbo Catalogue tab index (21 tabs, scrollable via authentic 15px pixel scrollbar)
local TABS = {
	"Frontpage",
	"Spaces",
	"Rares",
	"Habbo Club",
	"Area",
	"Candy",
	"Iced",
	"Lodge",
	"Mode",
	"Plasto",
	"Pura",
	"Love",
	"Bathroom",
	"Asian",
	"Plants",
	"Rugs",
	"Deco",
	"Trophies",
	"Sports",
	"Teleports",
	"Rollers",
}

local TAB_LABELS: { [string]: string } = {
	Frontpage = "Frontpage",
	Spaces = "Spaces",
	Rares = "Rares",
	["Habbo Club"] = "Habbo Club",
	Area = "Area",
	Candy = "Candy",
	Iced = "Iced",
	Lodge = "Lodge",
	Mode = "Mode",
	Plasto = "Plastic",
	Pura = "Pura",
	Love = "Love",
	Bathroom = "Bathroom",
	Asian = "Asian",
	Plants = "Plants",
	Rugs = "Rugs",
	Deco = "Accessories",
	Trophies = "Trophies",
	Sports = "Sports",
	Teleports = "Teleports",
	Rollers = "Rollers",
}

-- Authentic classic tabs that curate specialized items directly from FurniCatalog
local VIRTUAL_TAB_ITEMS: { [string]: { string } } = {
	Pura = {
		"classic_lamp",
		"purity_fridge",
		"budget_bed",
		"basic_bookcase",
		"red_tv",
		"wood_tv",
		"plasma_tv",
		"habbo_cake",
		"drinks_tray",
	},
	Love = {
		"heart_sofa",
		"love_screen",
		"love_doormat",
		"love_duck",
		"gift_roses",
		"pink_hyacinth",
		"blue_hyacinth",
	},
	Teleports = {
		"tele_wardrobe",
		"tele_phonebox",
		"tele_loo",
		"scifi_port",
		"scifi_door",
		"scifi_rocket",
	},
}

local TAB_HEADLINES: { [string]: string } = {
	Frontpage = "cat_hdr_frontpage",
	["Habbo Club"] = "cat_hdr_club",
	Rares = "cat_hdr_rares",
	Spaces = "cat_hdr_spaces",
	Mode = "cat_hdr_mode",
	Area = "cat_hdr_area",
	Iced = "cat_hdr_iced",
	Lodge = "cat_hdr_lodge",
	Candy = "cat_hdr_candy",
	Plasto = "cat_hdr_plasto",
	Pura = "cat_hdr_extra",
	Love = "cat_hdr_love",
	Bathroom = "cat_hdr_bath",
	Asian = "cat_hdr_asian",
	Rugs = "cat_hdr_rugs",
	Plants = "cat_hdr_plants",
	Deco = "cat_hdr_extra",
	Trophies = "cat_hdr_trophies",
	Sports = "cat_hdr_sports",
	Teleports = "cat_hdr_doors",
	Rollers = "cat_hdr_roller",
}

local TAB_TEASERS: { [string]: string } = {
	["Habbo Club"] = "cat_teaser_club",
	Rares = "cat_fp_pic1",
	Mode = "cat_teaser_mode",
	Area = "cat_teaser_area",
	Iced = "cat_teaser_iced",
	Lodge = "cat_teaser_lodge",
	Candy = "cat_teaser_candy",
	Plasto = "cat_teaser_iced",
	Pura = "cat_teaser_extra",
	Love = "cat_teaser_love",
	Bathroom = "cat_teaser_bath",
	Asian = "cat_teaser_asian",
	Rugs = "cat_teaser_rugs",
	Plants = "cat_teaser_plants",
	Deco = "cat_teaser_extra",
	Trophies = "cat_teaser_trophies",
	Sports = "cat_teaser_sports",
	Teleports = "cat_teaser_tele_phone",
	Rollers = "cat_teaser_tele_phone",
}

local TAB_INTROS: { [string]: string } = {
	["Habbo Club"] = "Welcome to the Habbo Club Shop! Exclusive VIP classics including the Club Sofa, Majestic Chair and Mocchamaster.",
	Rares = "Ultra-rare classic Habbo collectibles - Thrones, Dragon Lamps, Parasols, Pillows, Bird Baths & Snow Globes!",
	Mode = "Introducing the Mode Collection... Steely grey functionality combined with sleek designer upholstery.",
	Area = "Introducing the Area Collection... Warm natural timber and cozy cushions for relaxed living-room style.",
	Iced = "Cool, crisp and ultra-clean! Build frosty lounges, bars and trade corners with the classic Iced collection.",
	Lodge = "Introducing the Lodge Collection... Do you appreciate the beauty of wood? Great for that ski lodge effect!",
	Candy = "Introducing the Candy Collection... Combining the clean lines of Mode with a softer, brighter style.",
	Plasto = "Introducing The Plastic Collection... Can you feel that 1970s vibe? Add a splash of colour to your room!",
	Pura = "Simple, fresh and pure! Stock your room with classic Pura Lamps, Purity Fridges, TVs and everyday essentials.",
	Love = "Spread the love! Decorate with Heart Sofas, Love Screens, Doormats, Roses and sweet Love Ducks.",
	Bathroom = "Rubber Duckies, Bubble Baths, Bathroom Sinks, Classic Loo Seats and glossy bathroom tiles!",
	Asian = "Bring Far Eastern elegance to your room with the Asian Sofa, Lantern, Bookcase and Oriental Screen.",
	Rugs = "Roll out the style! Soft Polar Bear Rugs, Fluffy Rugs, Lodge Carpets and vibrant woven mats.",
	Plants = "Bring your Habbo room to life with Yuccas, Bonsai Trees, Sunflowers, Cacti and Fruit Trees!",
	Deco = "Is your room missing something? Add the finishing touches that express your true personality.",
	Trophies = "Reward your Habbo friends or yourself with our glittering array of bronze, silver and gold trophies.",
	Sports = "Build your own Habbo stadium! Tracks, Basketball Courts, Stadium Benches, Scoreboards & Hockey Lights.",
	Teleports = "Link your Habbo rooms together! Step through Wardrobes, Phoneboxes, Port-a-Loos & Sci-Fi Doors.",
	Rollers = "Keep things moving with coloured Habbo Rollers, plus classic room teleports and effects!",
}

local PLASTO_COLORS: { { id: string, rgb: Color3 } } = {
	{ id = "white", rgb = Color3.fromRGB(238, 238, 238) },
	{ id = "red", rgb = Color3.fromRGB(218, 42, 36) },
	{ id = "pink", rgb = Color3.fromRGB(236, 140, 174) },
	{ id = "purple", rgb = Color3.fromRGB(168, 42, 138) },
	{ id = "aqua", rgb = Color3.fromRGB(142, 202, 192) },
	{ id = "yellow", rgb = Color3.fromRGB(246, 218, 36) },
	{ id = "sky", rgb = Color3.fromRGB(166, 190, 224) },
	{ id = "green", rgb = Color3.fromRGB(98, 200, 44) },
	{ id = "blue", rgb = Color3.fromRGB(48, 86, 226) },
	{ id = "orange", rgb = Color3.fromRGB(236, 128, 26) },
	{ id = "gold", rgb = Color3.fromRGB(186, 146, 48) },
	{ id = "brown", rgb = Color3.fromRGB(114, 78, 32) },
}

local PLASTO_SHAPES: { PlastoShapeSpec } = {
	{
		id = "chair",
		label = "Chair",
		iconDefId = "plasto_chair_white",
		defaultColor = "white",
		variants = {
			white = "plasto_chair_white",
			red = "plasto_chair_red",
			pink = "plasto_chair_pink",
			yellow = "plasto_chair_yellow",
			green = "plasto_chair_green",
			blue = "plasto_chair_blue",
		},
	},
	{
		id = "pod",
		label = "Pod Chair",
		iconDefId = "plasto_pod_green",
		defaultColor = "green",
		variants = {
			red = "plasto_pod_red",
			pink = "plasto_pod_pink",
			purple = "plasto_pod_purple",
			yellow = "plasto_pod_yellow",
			green = "plasto_pod_green",
			blue = "plasto_pod_blue",
		},
	},
	{
		id = "dining",
		label = "4-Leg Table",
		iconDefId = "plasto_dining_table",
		defaultColor = "white",
		variants = { white = "plasto_dining_table" },
	},
	{
		id = "square",
		label = "Square Table",
		iconDefId = "plasto_square_table",
		defaultColor = "white",
		variants = { white = "plasto_square_table" },
	},
	{
		id = "round",
		label = "Round Table",
		iconDefId = "plasto_round_table",
		defaultColor = "white",
		variants = {
			white = "plasto_round_table",
			red = "plasto_round_red",
			blue = "plasto_round_blue",
		},
	},
	{
		id = "big",
		label = "Big Table",
		iconDefId = "plasto_big_table",
		defaultColor = "white",
		variants = { white = "plasto_big_table" },
	},
}

local TROPHY_MODELS: { TrophyModelSpec } = {
	{
		label = "Classic Trophy",
		hasMetals = true,
		goldDefId = "gold_trophy",
		silverDefId = "silver_trophy",
		bronzeDefId = "bronze_trophy",
	},
	{ label = "Classic Cup", hasMetals = false, goldDefId = "trophy_cup" },
	{ label = "Fish Trophy", hasMetals = false, goldDefId = "trophy_fish" },
	{ label = "Duck Trophy", hasMetals = false, goldDefId = "trophy_duck" },
	{ label = "Globe Trophy", hasMetals = false, goldDefId = "trophy_globe" },
	{ label = "Habbo Statue", hasMetals = false, goldDefId = "trophy_habbo" },
	{ label = "Duo Trophy", hasMetals = false, goldDefId = "trophy_duo" },
	{ label = "Football Trophy", hasMetals = false, goldDefId = "trophy_football" },
}

local ITEMS_PER_PAGE = 15
local PAPER_BG = Color3.fromRGB(239, 239, 239)
local TAB_IDLE_BG = Color3.fromRGB(217, 217, 217)
local TAB_ROW_H = 21
local TAB_VIEW_H = 18 * TAB_ROW_H -- 378px exact `habbo_catalogue.window` height

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function formatCredits(price: number): string
	if price == 1 then
		return "1 Credit"
	end
	return string.format("%d Credits", price)
end

-- Crisp Volter 9px label helper with explicit pixel dimensions (prevents hidden 0x0 misalignment!)
local function makeVolterLabel(
	parent: Instance,
	name: string,
	text: string,
	w: number,
	h: number,
	x: number,
	y: number,
	bold: boolean,
	color: Color3,
	xAlign: Enum.TextXAlignment,
	yAlign: Enum.TextYAlignment,
	wrapped: boolean,
	zOff: number
): TextLabel
	local lbl = ClassicTheme.createLabel(
		parent,
		name,
		text,
		UDim2.fromOffset(w, h),
		UDim2.fromOffset(x, y),
		10,
		bold,
		color,
		xAlign
	)
	lbl.TextYAlignment = yAlign
	lbl.TextWrapped = wrapped
	lbl.TextTruncate = if wrapped then Enum.TextTruncate.None else Enum.TextTruncate.AtEnd
	if bold then
		lbl:SetAttribute("VolterBold", true)
	end
	lbl:SetAttribute("ZOffset", zOff)
	return lbl
end

-- Crisp 1:1 authentic Habbo white rounded [Buy] button (`56x18` per Sulake `.window` spec)
local function makeCatalogBuyBtn(
	parent: Instance,
	name: string,
	width: number,
	pos: UDim2,
	zOff: number
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Text = ""
	btn.Size = UDim2.fromOffset(width, 18)
	btn.Position = pos
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn:SetAttribute("ZOffset", zOff)
	btn.Parent = parent

	local bg = Instance.new("Frame")
	bg.Name = "BtnBg"
	bg.Size = UDim2.fromOffset(width, 18)
	bg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	bg.BorderSizePixel = 0
	bg:SetAttribute("ZOffset", zOff)
	bg.Parent = btn

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 3)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 0, 0)
	stroke.Thickness = 1
	stroke.Parent = bg

	local bevel = Instance.new("Frame")
	bevel.Name = "Bevel"
	bevel.Size = UDim2.fromOffset(width - 4, 1)
	bevel.Position = UDim2.fromOffset(2, 16)
	bevel.BackgroundColor3 = Color3.fromRGB(198, 198, 198)
	bevel.BorderSizePixel = 0
	bevel:SetAttribute("ZOffset", zOff + 1)
	bevel.Parent = bg

	makeVolterLabel(
		btn,
		"Label",
		"Buy",
		width,
		18,
		0,
		0,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center,
		Enum.TextYAlignment.Center,
		false,
		zOff + 2
	)

	btn.MouseEnter:Connect(function()
		bg.BackgroundColor3 = Color3.fromRGB(234, 234, 234)
	end)
	btn.MouseLeave:Connect(function()
		bg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	end)
	btn.MouseButton1Down:Connect(function()
		bg.BackgroundColor3 = Color3.fromRGB(214, 214, 214)
	end)
	btn.MouseButton1Up:Connect(function()
		bg.BackgroundColor3 = Color3.fromRGB(234, 234, 234)
	end)

	return btn
end

-- Crisp 13x13 pixel Habbo arrow button (`catalog_spaces_arrow_rect`, exact `ctlg_spaces.window` 13x13!)
local function makeSpacesArrowBtn(
	parent: Instance,
	name: string,
	isRight: boolean,
	pos: UDim2,
	zOff: number
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Text = ""
	btn.Size = UDim2.fromOffset(13, 13)
	btn.Position = pos
	btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	btn.BorderSizePixel = 1
	btn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	btn.AutoButtonColor = false
	btn:SetAttribute("ZOffset", zOff)
	btn.Parent = parent

	-- Pixel-crisp 1:1 triangle arrow (4px wide, 7px tall centered inside 13x13)
	for col = 0, 3 do
		local h = 7 - col * 2
		local px = if isRight then (4 + col) else (7 - col)
		local bar = Instance.new("Frame")
		bar.Name = "Tri" .. tostring(col)
		bar.Size = UDim2.fromOffset(1, h)
		bar.Position = UDim2.fromOffset(px, 3 + col)
		bar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		bar.BorderSizePixel = 0
		bar:SetAttribute("ZOffset", zOff + 1)
		bar.Parent = btn
	end

	btn.MouseEnter:Connect(function()
		btn.BackgroundColor3 = Color3.fromRGB(232, 232, 232)
	end)
	btn.MouseLeave:Connect(function()
		btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	end)
	return btn
end

-- Crisp pixel triangle arrow for the authentic 15px Habbo scrollbar buttons (up/down)
local function makeScrollArrowBtn(
	parent: Instance,
	name: string,
	isDown: boolean,
	pos: UDim2,
	zOff: number
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Text = ""
	btn.Size = UDim2.fromOffset(15, 15)
	btn.Position = pos
	btn.BackgroundColor3 = Color3.fromRGB(236, 236, 236)
	btn.BorderSizePixel = 1
	btn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	btn.AutoButtonColor = false
	btn:SetAttribute("ZOffset", zOff)
	btn.Parent = parent

	local hi = Instance.new("Frame")
	hi.Size = UDim2.fromOffset(13, 1)
	hi.Position = UDim2.fromOffset(1, 1)
	hi.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hi.BorderSizePixel = 0
	hi:SetAttribute("ZOffset", zOff + 1)
	hi.Parent = btn

	for row = 0, 3 do
		local w = 7 - row * 2
		local py = if isDown then (5 + row) else (8 - row)
		local bar = Instance.new("Frame")
		bar.Name = "Tri" .. tostring(row)
		bar.Size = UDim2.fromOffset(w, 1)
		bar.Position = UDim2.fromOffset(4 + row, py)
		bar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		bar.BorderSizePixel = 0
		bar:SetAttribute("ZOffset", zOff + 2)
		bar.Parent = btn
	end

	btn.MouseEnter:Connect(function()
		btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	end)
	btn.MouseLeave:Connect(function()
		btn.BackgroundColor3 = Color3.fromRGB(236, 236, 236)
	end)
	return btn
end

local function makeThinBorderFrame(
	parent: Instance,
	name: string,
	size: UDim2,
	pos: UDim2,
	bgColor: Color3,
	zOff: number
): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.Size = size
	f.Position = pos
	f.BackgroundColor3 = bgColor
	f.BorderSizePixel = 1
	f.BorderColor3 = Color3.fromRGB(0, 0, 0)
	f:SetAttribute("ZOffset", zOff)
	f.Parent = parent
	return f
end

local function applyScaledFurniPreview(img: ImageLabel, defId: string, maxW: number, maxH: number)
	local candidates = { defId .. "_2_0", defId .. "_4_0", defId .. "_0_0", defId .. "_6_0" }
	local chosenKey: string? = nil
	for _, k in candidates do
		if RealV7SpriteCache.getRect("furni", k) ~= nil then
			chosenKey = k
			break
		end
	end
	if chosenKey == nil then
		img.Visible = false
		return
	end
	local rect = RealV7SpriteCache.applySprite(img, "furni", chosenKey)
	if rect ~= nil then
		local sw, sh = rect.w, rect.h
		local scale = math.min(1, (maxW - 4) / math.max(1, sw), (maxH - 4) / math.max(1, sh))
		local rw = math.max(14, math.round(sw * scale))
		local rh = math.max(14, math.round(sh * scale))
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.Size = UDim2.fromOffset(rw, rh)
		img.Position = UDim2.fromOffset(math.floor((maxW - rw) * 0.5), math.floor((maxH - rh) * 0.5))
		img.Visible = true
	else
		img.Visible = false
	end
end

local function applyCrispFurniIcon(img: ImageLabel, defId: string, boxSize: number)
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	local rect = RealV7SpriteCache.applySprite(img, "furni_small", defId .. "_small")
	if rect ~= nil then
		local sw = rect.w
		local sh = rect.h
		img.Size = UDim2.fromOffset(sw, sh)
		img.Position = UDim2.fromOffset(math.floor((boxSize - sw) * 0.5), math.floor((boxSize - sh) * 0.5))
		img.Visible = true
		return
	end
	applyScaledFurniPreview(img, defId, boxSize - 4, boxSize - 4)
end

local function formatTodayDMY(): string
	local ok, result = pcall(function()
		return os.date("%d-%m-%Y")
	end)
	if ok and type(result) == "string" and result ~= "" then
		return result
	end
	return "28-11-2026"
end

local function getCategoryItems(tab: string): { FurniCatalog.FurniDef }
	local curated = VIRTUAL_TAB_ITEMS[tab]
	if curated ~= nil then
		local out: { FurniCatalog.FurniDef } = {}
		for _, defId in curated do
			local def = FurniCatalog.get(defId)
			if def ~= nil then
				table.insert(out, def)
			end
		end
		return out
	end
	return FurniCatalog.getByCategory(tab)
end

function CatalogWindow.new(
	windowManager: WindowManager.WindowManagerInstance,
	callbacks: CatalogCallbacks
): CatalogWindowInstance
	-- Exact `habbo_catalogue.window` bounding size: 446x447 (325px notebook + 121px drawer)
	local win = windowManager:createCustomWindow("catalog", 446, 447, 175, 42)
	local body = win.body

	-- Lazy `cat_pages` hydration hook (0 extra boot EditableImages!)
	local lazySpriteBindings: { () -> () } = {}
	local function bindCatPageSprite(img: ImageLabel | ImageButton, key: string, tint: Color3?)
		table.insert(lazySpriteBindings, function()
			RealV7SpriteCache.applySprite(img, "cat_pages", key, tint)
		end)
	end

	-- =========================================================================
	-- 1. OUTER DROP SHADOW & RIGHT STEEL-BLUE DRAWER (`habbo_catalogue.window`)
	-- =========================================================================
	local pageShadow = Instance.new("Frame")
	pageShadow.Name = "PageShadow"
	pageShadow.Size = UDim2.fromOffset(320, 434)
	pageShadow.Position = UDim2.fromOffset(8, 12)
	pageShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	pageShadow.BackgroundTransparency = 0.72
	pageShadow.BorderSizePixel = 0
	pageShadow:SetAttribute("ZOffset", 0)
	pageShadow.Parent = body

	local drawerShadow = Instance.new("Frame")
	drawerShadow.Name = "DrawerShadow"
	drawerShadow.Size = UDim2.fromOffset(122, 412)
	drawerShadow.Position = UDim2.fromOffset(324, 18)
	drawerShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	drawerShadow.BackgroundTransparency = 0.72
	drawerShadow.BorderSizePixel = 0
	drawerShadow:SetAttribute("ZOffset", 0)
	drawerShadow.Parent = body
	local dshCorner = Instance.new("UICorner")
	dshCorner.CornerRadius = UDim.new(0, 8)
	dshCorner.Parent = drawerShadow

	-- Right steel-blue `#6794A7` drawer (`x=301..442`, `y=14..426`)
	local rightDrawer = Instance.new("Frame")
	rightDrawer.Name = "RightDrawer"
	rightDrawer.Size = UDim2.fromOffset(141, 413)
	rightDrawer.Position = UDim2.fromOffset(301, 14)
	rightDrawer.BackgroundColor3 = Color3.fromRGB(103, 148, 167)
	rightDrawer.BorderSizePixel = 0
	rightDrawer:SetAttribute("ZOffset", 1)
	rightDrawer.Parent = body
	local rdCorner = Instance.new("UICorner")
	rdCorner.CornerRadius = UDim.new(0, 8)
	rdCorner.Parent = rightDrawer
	local rdStroke = Instance.new("UIStroke")
	rdStroke.Color = Color3.fromRGB(0, 0, 0)
	rdStroke.Thickness = 1
	rdStroke.Parent = rightDrawer

	local rdTopHi = Instance.new("Frame")
	rdTopHi.Name = "DrawerTopHi"
	rdTopHi.Size = UDim2.fromOffset(110, 1)
	rdTopHi.Position = UDim2.fromOffset(24, 1)
	rdTopHi.BackgroundColor3 = Color3.fromRGB(145, 183, 199)
	rdTopHi.BorderSizePixel = 0
	rdTopHi:SetAttribute("ZOffset", 2)
	rdTopHi.Parent = rightDrawer

	-- Authentic Sulake dotted titlebar drag grille on right drawer (`x=327, y=19, w=96, h=17`)
	local drawerDragBar = Instance.new("Frame")
	drawerDragBar.Name = "DrawerDragBar"
	drawerDragBar.Size = UDim2.fromOffset(112, 21)
	drawerDragBar.Position = UDim2.fromOffset(327, 17)
	drawerDragBar.BackgroundTransparency = 1
	drawerDragBar.Active = true
	drawerDragBar:SetAttribute("ZOffset", 4)
	drawerDragBar.Parent = body

	local grilleImg = Instance.new("ImageLabel")
	grilleImg.Name = "DrawerGrille"
	grilleImg.Size = UDim2.fromOffset(96, 17)
	grilleImg.Position = UDim2.fromOffset(0, 2)
	grilleImg.BackgroundTransparency = 1
	grilleImg:SetAttribute("ZOffset", 4)
	grilleImg.Parent = drawerDragBar
	local grilleTile = RealV7SpriteCache.getRect("ui_chrome", "grid_tm_tile")
	if grilleTile ~= nil then
		RealV7SpriteCache.applyAtlasRect(grilleImg, "ui_chrome", grilleTile.x, grilleTile.y, 96, 17)
	else
		RealV7SpriteCache.applySprite(grilleImg, "ui_chrome", "grid_tm")
	end

	-- Authentic single `[X]` close button at `(419, 21)` `13x13`
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.Text = ""
	closeBtn.Size = UDim2.fromOffset(13, 13)
	closeBtn.Position = UDim2.fromOffset(419, 21)
	closeBtn.BackgroundColor3 = Color3.fromRGB(103, 148, 167)
	closeBtn.BorderSizePixel = 1
	closeBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	closeBtn.AutoButtonColor = false
	closeBtn:SetAttribute("ZOffset", 8)
	closeBtn.Parent = body

	local closeImg = Instance.new("ImageLabel")
	closeImg.Name = "Icon"
	closeImg.Size = UDim2.fromOffset(13, 13)
	closeImg.BackgroundTransparency = 1
	closeImg:SetAttribute("ZOffset", 9)
	closeImg.Parent = closeBtn
	RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "btn_close_up")
	closeBtn.MouseButton1Click:Connect(function()
		win:hide()
	end)

	-- =========================================================================
	-- 2. LEFT SPIRAL-BOUND NOTEBOOK PAGE (`x=0, y=7, w=325, h=436`)
	-- =========================================================================
	local pageFrame = Instance.new("Frame")
	pageFrame.Name = "NotebookPage"
	pageFrame.Size = UDim2.fromOffset(325, 431)
	pageFrame.Position = UDim2.fromOffset(0, 7)
	pageFrame.BackgroundColor3 = PAPER_BG
	pageFrame.BorderSizePixel = 1
	pageFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	pageFrame.ClipsDescendants = true
	pageFrame:SetAttribute("ZOffset", 3)
	pageFrame.Parent = body

	-- Authentic Sulake stacked-paper bottom edge (`cat_page_btm` at `y=438`, `325x5`)
	local pageBottomStack = Instance.new("ImageLabel")
	pageBottomStack.Name = "PageBottomStack"
	pageBottomStack.Size = UDim2.fromOffset(325, 5)
	pageBottomStack.Position = UDim2.fromOffset(0, 438)
	pageBottomStack.BackgroundColor3 = Color3.fromRGB(220, 220, 220)
	pageBottomStack.BorderSizePixel = 0
	pageBottomStack:SetAttribute("ZOffset", 4)
	pageBottomStack.Parent = body
	bindCatPageSprite(pageBottomStack, "cat_page_btm")

	-- Authentic spiral metal coil (`cat_beam` at `(8, 0) 309x29`) + dotted top shadow (`cat_beam_sd`)
	local beamShadow = Instance.new("ImageLabel")
	beamShadow.Name = "SpiralBeamShadow"
	beamShadow.Size = UDim2.fromOffset(309, 6)
	beamShadow.Position = UDim2.fromOffset(9, 7)
	beamShadow.BackgroundTransparency = 1
	beamShadow:SetAttribute("ZOffset", 4)
	beamShadow.Parent = body
	RealV7SpriteCache.applySprite(beamShadow, "ui_chrome", "cat_beam_sd")

	local spiralBeam = Instance.new("ImageLabel")
	spiralBeam.Name = "SpiralBeam"
	spiralBeam.Size = UDim2.fromOffset(309, 29)
	spiralBeam.Position = UDim2.fromOffset(8, 0)
	spiralBeam.BackgroundTransparency = 1
	spiralBeam.Active = true
	spiralBeam:SetAttribute("ZOffset", 7)
	spiralBeam.Parent = body
	RealV7SpriteCache.applySprite(spiralBeam, "ui_chrome", "cat_beam")

	win:attachDragHandle(spiralBeam)
	win:attachDragHandle(drawerDragBar)

	-- Exact `habbo_catalogue.window` content clientrect: `(10, 31, 305, 403)` relative to win.frame
	-- Inside pageFrame (which starts at y=7): `(10, 24)` size `305x403`!
	local contentRect = Instance.new("Frame")
	contentRect.Name = "PageClientRect"
	contentRect.Size = UDim2.fromOffset(305, 403)
	contentRect.Position = UDim2.fromOffset(10, 24)
	contentRect.BackgroundTransparency = 1
	contentRect.BorderSizePixel = 0
	contentRect.ClipsDescendants = true
	contentRect:SetAttribute("ZOffset", 4)
	contentRect.Parent = pageFrame

	-- Shared page headline banner (`(9, 4) 286x60` inside clientrect for every non-frontpage tab!)
	local headlineImg = Instance.new("ImageLabel")
	headlineImg.Name = "HeadlineBanner"
	headlineImg.Size = UDim2.fromOffset(286, 60)
	headlineImg.Position = UDim2.fromOffset(9, 4)
	headlineImg.BackgroundTransparency = 1
	headlineImg.ScaleType = Enum.ScaleType.Fit
	headlineImg.Visible = false
	headlineImg:SetAttribute("ZOffset", 5)
	headlineImg.Parent = contentRect

	-- =========================================================================
	-- 3. SCROLLABLE CLASSIC TAB INDEX + AUTHENTIC 15PX PIXEL SCROLLBAR
	-- =========================================================================
	local totalCanvasH = #TABS * TAB_ROW_H
	local needsScroll = totalCanvasH > TAB_VIEW_H
	local tabColW = if needsScroll then 97 else 109

	local tabsWrap = Instance.new("ScrollingFrame")
	tabsWrap.Name = "TabsWrap"
	tabsWrap.Size = UDim2.fromOffset(tabColW, TAB_VIEW_H)
	tabsWrap.Position = UDim2.fromOffset(325, 40)
	tabsWrap.BackgroundTransparency = 1
	tabsWrap.BorderSizePixel = 0
	tabsWrap.ScrollBarThickness = 0 -- Replaced by authentic 15px Habbo pixel scrollbar!
	tabsWrap.CanvasSize = UDim2.fromOffset(0, totalCanvasH)
	tabsWrap.CanvasPosition = Vector2.new(0, 0)
	tabsWrap.ClipsDescendants = true
	tabsWrap:SetAttribute("ZOffset", 5)
	tabsWrap.Parent = body

	-- Seamless 3px `#EFEFEF` bridge over the pageFrame right border so active tab flows seamlessly into open paper!
	local activeTabBridge = Instance.new("Frame")
	activeTabBridge.Name = "ActiveTabBridge"
	activeTabBridge.Size = UDim2.fromOffset(3, TAB_ROW_H - 2)
	activeTabBridge.Position = UDim2.fromOffset(323, 41)
	activeTabBridge.BackgroundColor3 = PAPER_BG
	activeTabBridge.BorderSizePixel = 0
	activeTabBridge:SetAttribute("ZOffset", 11)
	activeTabBridge.Parent = body

	-- Authentic 15px Habbo classic vertical pixel scrollbar (`x=424, y=40, w=15, h=378`)
	local scrollWrap = Instance.new("Frame")
	scrollWrap.Name = "TabScrollbar"
	scrollWrap.Size = UDim2.fromOffset(15, TAB_VIEW_H)
	scrollWrap.Position = UDim2.fromOffset(424, 40)
	scrollWrap.BackgroundColor3 = Color3.fromRGB(214, 214, 214)
	scrollWrap.BorderSizePixel = 1
	scrollWrap.BorderColor3 = Color3.fromRGB(0, 0, 0)
	scrollWrap.Visible = needsScroll
	scrollWrap:SetAttribute("ZOffset", 6)
	scrollWrap.Parent = body

	local scrollUpBtn = makeScrollArrowBtn(scrollWrap, "ScrollUpBtn", false, UDim2.fromOffset(0, 0), 7)
	local scrollDownBtn = makeScrollArrowBtn(scrollWrap, "ScrollDownBtn", true, UDim2.fromOffset(0, TAB_VIEW_H - 15), 7)

	local trackH = TAB_VIEW_H - 30
	local scrollTrack = Instance.new("TextButton")
	scrollTrack.Name = "ScrollTrack"
	scrollTrack.Text = ""
	scrollTrack.Size = UDim2.fromOffset(13, trackH)
	scrollTrack.Position = UDim2.fromOffset(1, 15)
	scrollTrack.BackgroundColor3 = Color3.fromRGB(214, 214, 214)
	scrollTrack.BorderSizePixel = 0
	scrollTrack.AutoButtonColor = false
	scrollTrack:SetAttribute("ZOffset", 7)
	scrollTrack.Parent = scrollWrap

	local thumbH = math.max(36, math.floor(trackH * (TAB_VIEW_H / math.max(1, totalCanvasH))))
	local scrollThumb = Instance.new("Frame")
	scrollThumb.Name = "ScrollThumb"
	scrollThumb.Size = UDim2.fromOffset(13, thumbH)
	scrollThumb.Position = UDim2.fromOffset(0, 0)
	scrollThumb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	scrollThumb.BorderSizePixel = 1
	scrollThumb.BorderColor3 = Color3.fromRGB(0, 0, 0)
	scrollThumb:SetAttribute("ZOffset", 8)
	scrollThumb.Parent = scrollTrack

	-- Classic 3 centered horizontal `≡` grip bars inside the scrollbar thumb (1:1 image-39.png!)
	local gripStartY = math.floor((thumbH - 7) / 2)
	for g = 0, 2 do
		local bar = Instance.new("Frame")
		bar.Size = UDim2.fromOffset(7, 1)
		bar.Position = UDim2.fromOffset(3, gripStartY + g * 3)
		bar.BackgroundColor3 = Color3.fromRGB(110, 110, 110)
		bar.BorderSizePixel = 0
		bar:SetAttribute("ZOffset", 9)
		bar.Parent = scrollThumb
	end

	local tabButtons: { [string]: TextButton } = {}
	local tabIndices: { [string]: number } = {}
	for i, tabName in TABS do
		tabIndices[tabName] = i
		local tabBtn = Instance.new("TextButton")
		tabBtn.Name = "Tab_" .. tabName
		tabBtn.Size = UDim2.fromOffset(tabColW, TAB_ROW_H)
		tabBtn.Position = UDim2.fromOffset(0, (i - 1) * TAB_ROW_H)
		tabBtn.BackgroundColor3 = TAB_IDLE_BG
		tabBtn.BorderSizePixel = 1
		tabBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
		tabBtn.Font = ClassicTheme.FontMain
		tabBtn.Text = TAB_LABELS[tabName] or tabName
		tabBtn.TextSize = 10
		tabBtn.TextColor3 = Color3.fromRGB(0, 0, 0)
		tabBtn.TextXAlignment = Enum.TextXAlignment.Left
		tabBtn.TextYAlignment = Enum.TextYAlignment.Center
		tabBtn.TextTruncate = Enum.TextTruncate.AtEnd
		tabBtn.AutoButtonColor = false
		tabBtn:SetAttribute("ZOffset", 6)

		local pad = Instance.new("UIPadding")
		pad.Name = "UIPadding"
		pad.PaddingLeft = UDim.new(0, 6)
		pad.PaddingRight = UDim.new(0, 4)
		pad.Parent = tabBtn

		tabBtn.Parent = tabsWrap
		tabButtons[tabName] = tabBtn
	end

	-- =========================================================================
	-- 4. LAYOUT 1: FRONTPAGE (`ctlg_frontpage2.window` + exact `image-39.png`)
	-- =========================================================================
	local frontpageArea = Instance.new("Frame")
	frontpageArea.Name = "FrontpageArea"
	frontpageArea.Size = UDim2.fromOffset(305, 403)
	frontpageArea.Position = UDim2.fromOffset(0, 0)
	frontpageArea.BackgroundTransparency = 1
	frontpageArea:SetAttribute("ZOffset", 5)
	frontpageArea.Parent = contentRect

	local fpHeader = Instance.new("ImageLabel")
	fpHeader.Name = "FrontpageHeader"
	fpHeader.Size = UDim2.fromOffset(292, 150)
	fpHeader.Position = UDim2.fromOffset(6, 4)
	fpHeader.BackgroundTransparency = 1
	fpHeader.ScaleType = Enum.ScaleType.Fit
	fpHeader:SetAttribute("ZOffset", 6)
	fpHeader.Parent = frontpageArea
	bindCatPageSprite(fpHeader, "cat_fp_header")

	-- Exact yellow starburst at `(164, 104) 140x64` ("Need some Funky Furni for your Habbo room?" per image-39.png!)
	local fpStar = Instance.new("ImageLabel")
	fpStar.Name = "FunkyStarburst"
	fpStar.Size = UDim2.fromOffset(140, 64)
	fpStar.Position = UDim2.fromOffset(164, 104)
	fpStar.BackgroundTransparency = 1
	fpStar:SetAttribute("ZOffset", 8)
	fpStar.Parent = frontpageArea
	bindCatPageSprite(fpStar, "cat_star_funky")

	makeVolterLabel(
		fpStar,
		"StarText",
		"Need some Funky\nFurni for your\nHabbo room?",
		132,
		54,
		4,
		6,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center,
		Enum.TextYAlignment.Center,
		true,
		9
	)

	-- Teaser 1: Paint bucket + wallpaper rolls (`(7, 171) 104x104`)
	local fpPaint = Instance.new("ImageLabel")
	fpPaint.Name = "FrontpagePaint"
	fpPaint.Size = UDim2.fromOffset(104, 104)
	fpPaint.Position = UDim2.fromOffset(7, 171)
	fpPaint.BackgroundTransparency = 1
	fpPaint.ScaleType = Enum.ScaleType.Fit
	fpPaint:SetAttribute("ZOffset", 6)
	fpPaint.Parent = frontpageArea
	bindCatPageSprite(fpPaint, "cat_fp_pic4")

	-- Exact `image-39.png` paragraph 1 at `(120, 173) 175x102`
	makeVolterLabel(
		frontpageArea,
		"FpBody1",
		"Welcome to the Habbo Catalogue. Use the tabs on the right to browse through all the cool Furni that you can buy for your Habbo room.\n\nIf you want to buy something just click on the 'Buy' button and the Furni will appear in your Hand.",
		175,
		106,
		120,
		171,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		6
	)

	-- Exact `image-39.png` paragraph 2 at `(8, 280) 163x96`
	makeVolterLabel(
		frontpageArea,
		"FpBody2",
		"To buy Furni you need Habbo Credits. Click on the link below to find out how to get some. Remember to ALWAYS ask the bill payer's permission first!",
		163,
		88,
		8,
		280,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		6
	)

	-- Authentic underlined blue "Buy Credits" link right below paragraph 2 (1:1 image-39.png!)
	local buyCredLbl = makeVolterLabel(
		frontpageArea,
		"BuyCreditsLink",
		"Buy Credits",
		86,
		14,
		8,
		368,
		true,
		Color3.fromRGB(34, 98, 140),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		false,
		6
	)
	local buyCredUl = Instance.new("Frame")
	buyCredUl.Size = UDim2.fromOffset(64, 1)
	buyCredUl.Position = UDim2.fromOffset(0, 10)
	buyCredUl.BackgroundColor3 = Color3.fromRGB(34, 98, 140)
	buyCredUl.BorderSizePixel = 0
	buyCredUl:SetAttribute("ZOffset", 6)
	buyCredUl.Parent = buyCredLbl

	-- Teaser 2: Gold coins pile (`(176, 281) 120x100`)
	local fpCoins = Instance.new("ImageLabel")
	fpCoins.Name = "FrontpageCoins"
	fpCoins.Size = UDim2.fromOffset(120, 100)
	fpCoins.Position = UDim2.fromOffset(176, 281)
	fpCoins.BackgroundTransparency = 1
	fpCoins.ScaleType = Enum.ScaleType.Fit
	fpCoins:SetAttribute("ZOffset", 6)
	fpCoins.Parent = frontpageArea
	bindCatPageSprite(fpCoins, "cat_fp_coins")

	-- =========================================================================
	-- 5. LAYOUT 2: SPACES (`ctlg_spaces.window` + exact `image-29.png` 1:1!)
	-- =========================================================================
	local spacesArea = Instance.new("Frame")
	spacesArea.Name = "SpacesArea"
	spacesArea.Size = UDim2.fromOffset(305, 403)
	spacesArea.Position = UDim2.fromOffset(0, 0)
	spacesArea.BackgroundTransparency = 1
	spacesArea.Visible = false
	spacesArea:SetAttribute("ZOffset", 5)
	spacesArea.Parent = contentRect

	-- Exact `ctlg_spaces.window` intro paragraph at `(12, 74) 285x90` (Top-Left, Volter 9px Regular!)
	makeVolterLabel(
		spacesArea,
		"SpacesIntro",
		"Fed up with your four walls? Floors a bit boring? Add some pizzazz to your room with a dash of colour and pattern! Select a pattern and colour, then see how it looks on the right. When you're happy, click 'Buy' and the wallpaper or flooring will be dropped into your Hand.",
		285,
		92,
		12,
		74,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		6
	)

	-- White box interior fills behind authentic Sulake chrome strips (ZERO UICorner clipping!)
	local spWallFill = Instance.new("Frame")
	spWallFill.Name = "WallBoxFill"
	spWallFill.Size = UDim2.fromOffset(137, 87)
	spWallFill.Position = UDim2.fromOffset(12, 188)
	spWallFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	spWallFill.BorderSizePixel = 0
	spWallFill:SetAttribute("ZOffset", 6)
	spWallFill.Parent = spacesArea

	local spFloorFill = Instance.new("Frame")
	spFloorFill.Name = "FloorBoxFill"
	spFloorFill.Size = UDim2.fromOffset(137, 96)
	spFloorFill.Position = UDim2.fromOffset(12, 294)
	spFloorFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	spFloorFill.BorderSizePixel = 0
	spFloorFill:SetAttribute("ZOffset", 6)
	spFloorFill.Parent = spacesArea

	local spPrevFill = Instance.new("Frame")
	spPrevFill.Name = "PreviewBoxFill"
	spPrevFill.Size = UDim2.fromOffset(140, 202)
	spPrevFill.Position = UDim2.fromOffset(153, 188)
	spPrevFill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	spPrevFill.BorderSizePixel = 0
	spPrevFill:SetAttribute("ZOffset", 6)
	spPrevFill.Parent = spacesArea

	-- Authentic Sulake `ctlg_spaces.window` chrome pieces (`cat_sp_bg_left/mid/right`, `cat_pl_bg_bar`, bottom line)
	local spBgLeft = Instance.new("ImageLabel")
	spBgLeft.Name = "SpBgLeft"
	spBgLeft.Size = UDim2.fromOffset(5, 220)
	spBgLeft.Position = UDim2.fromOffset(7, 170)
	spBgLeft.BackgroundTransparency = 1
	spBgLeft:SetAttribute("ZOffset", 7)
	spBgLeft.Parent = spacesArea
	bindCatPageSprite(spBgLeft, "cat_sp_bg_left")

	local spBgMid = Instance.new("ImageLabel")
	spBgMid.Name = "SpBgMid"
	spBgMid.Size = UDim2.fromOffset(5, 222)
	spBgMid.Position = UDim2.fromOffset(148, 169)
	spBgMid.BackgroundTransparency = 1
	spBgMid:SetAttribute("ZOffset", 7)
	spBgMid.Parent = spacesArea
	bindCatPageSprite(spBgMid, "cat_sp_bg_mid")

	local spBgRight = Instance.new("ImageLabel")
	spBgRight.Name = "SpBgRight"
	spBgRight.Size = UDim2.fromOffset(5, 220)
	spBgRight.Position = UDim2.fromOffset(293, 170)
	spBgRight.BackgroundTransparency = 1
	spBgRight:SetAttribute("ZOffset", 7)
	spBgRight.Parent = spacesArea
	bindCatPageSprite(spBgRight, "cat_sp_bg_right")

	local spBarWall = Instance.new("ImageLabel")
	spBarWall.Name = "WallBar"
	spBarWall.Size = UDim2.fromOffset(137, 19)
	spBarWall.Position = UDim2.fromOffset(12, 169)
	spBarWall.BackgroundTransparency = 1
	spBarWall.ScaleType = Enum.ScaleType.Stretch
	spBarWall:SetAttribute("ZOffset", 7)
	spBarWall.Parent = spacesArea
	bindCatPageSprite(spBarWall, "cat_pl_bg_bar")

	local spBarFloor = Instance.new("ImageLabel")
	spBarFloor.Name = "FloorBar"
	spBarFloor.Size = UDim2.fromOffset(137, 19)
	spBarFloor.Position = UDim2.fromOffset(12, 275)
	spBarFloor.BackgroundTransparency = 1
	spBarFloor.ScaleType = Enum.ScaleType.Stretch
	spBarFloor:SetAttribute("ZOffset", 7)
	spBarFloor.Parent = spacesArea
	bindCatPageSprite(spBarFloor, "cat_pl_bg_bar")

	local spBarPrev = Instance.new("ImageLabel")
	spBarPrev.Name = "PreviewBar"
	spBarPrev.Size = UDim2.fromOffset(140, 19)
	spBarPrev.Position = UDim2.fromOffset(153, 169)
	spBarPrev.BackgroundTransparency = 1
	spBarPrev.ScaleType = Enum.ScaleType.Stretch
	spBarPrev:SetAttribute("ZOffset", 7)
	spBarPrev.Parent = spacesArea
	bindCatPageSprite(spBarPrev, "cat_pl_bg_bar")

	local spBottomLine = Instance.new("Frame")
	spBottomLine.Name = "SpBottomLine"
	spBottomLine.Size = UDim2.fromOffset(281, 1)
	spBottomLine.Position = UDim2.fromOffset(12, 390)
	spBottomLine.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	spBottomLine.BorderSizePixel = 0
	spBottomLine:SetAttribute("ZOffset", 8)
	spBottomLine.Parent = spacesArea

	makeVolterLabel(spacesArea, "WallTitle", "Wall", 136, 19, 13, 169, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 9)
	makeVolterLabel(spacesArea, "FloorTitle", "Floor", 136, 19, 13, 275, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 9)
	makeVolterLabel(spacesArea, "PreviewTitle", "Preview", 140, 19, 153, 169, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 9)

	-- WALL CONTROLS (exact `ctlg_spaces.window` coordinates!)
	local wallSwatchImg = Instance.new("ImageLabel")
	wallSwatchImg.Name = "WallSwatch"
	wallSwatchImg.Size = UDim2.fromOffset(34, 34)
	wallSwatchImg.Position = UDim2.fromOffset(15, 193)
	wallSwatchImg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	wallSwatchImg.BorderSizePixel = 0
	wallSwatchImg:SetAttribute("ZOffset", 8)
	wallSwatchImg.Parent = spacesArea

	local wallPatPrev = makeSpacesArrowBtn(spacesArea, "WallPatternPrev", false, UDim2.fromOffset(57, 193), 8)
	makeVolterLabel(spacesArea, "WallPatternLbl", "Pattern", 61, 13, 70, 193, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 8)
	local wallPatNext = makeSpacesArrowBtn(spacesArea, "WallPatternNext", true, UDim2.fromOffset(131, 193), 8)

	local wallColPrev = makeSpacesArrowBtn(spacesArea, "WallColourPrev", false, UDim2.fromOffset(57, 212), 8)
	makeVolterLabel(spacesArea, "WallColourLbl", "Colour", 61, 13, 70, 212, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 8)
	local wallColNext = makeSpacesArrowBtn(spacesArea, "WallColourNext", true, UDim2.fromOffset(131, 212), 8)

	local buyWallBtn = makeCatalogBuyBtn(spacesArea, "BuyWallBtn", 56, UDim2.fromOffset(15, 232), 8)
	makeVolterLabel(spacesArea, "WallPrice", "3 Credits", 64, 14, 17, 255, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, false, 8)
	local wallInfoLbl = makeVolterLabel(spacesArea, "WallInfoLbl", "Plain\nWhite", 68, 36, 76, 233, false, Color3.fromRGB(80, 80, 80), Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, 8)

	-- FLOOR CONTROLS (exact `ctlg_spaces.window` coordinates!)
	local floorSwatchImg = Instance.new("ImageLabel")
	floorSwatchImg.Name = "FloorSwatch"
	floorSwatchImg.Size = UDim2.fromOffset(34, 34)
	floorSwatchImg.Position = UDim2.fromOffset(15, 299)
	floorSwatchImg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	floorSwatchImg.BorderSizePixel = 0
	floorSwatchImg:SetAttribute("ZOffset", 8)
	floorSwatchImg.Parent = spacesArea

	local floorPatPrev = makeSpacesArrowBtn(spacesArea, "FloorPatternPrev", false, UDim2.fromOffset(57, 299), 8)
	makeVolterLabel(spacesArea, "FloorPatternLbl", "Pattern", 61, 13, 70, 299, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 8)
	local floorPatNext = makeSpacesArrowBtn(spacesArea, "FloorPatternNext", true, UDim2.fromOffset(131, 299), 8)

	local floorColPrev = makeSpacesArrowBtn(spacesArea, "FloorColourPrev", false, UDim2.fromOffset(57, 318), 8)
	makeVolterLabel(spacesArea, "FloorColourLbl", "Colour", 61, 13, 70, 318, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 8)
	local floorColNext = makeSpacesArrowBtn(spacesArea, "FloorColourNext", true, UDim2.fromOffset(131, 318), 8)

	local buyFloorBtn = makeCatalogBuyBtn(spacesArea, "BuyFloorBtn", 56, UDim2.fromOffset(15, 339), 8)
	makeVolterLabel(spacesArea, "FloorPrice", "2 Credits", 64, 14, 17, 362, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, false, 8)
	local floorInfoLbl = makeVolterLabel(spacesArea, "FloorInfoLbl", "Classic Tile\nWarm Cream", 68, 36, 76, 340, false, Color3.fromRGB(80, 80, 80), Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, 8)

	-- VIRTUAL ROOM PREVIEW (`(158, 193) 132x132` — exact `ctlg_spaces.window` pixel geometry!)
	-- Wall L: (1, 1) 66x91, Wall R: (67, 1) 64x91, Floor: (1, 59) 130x73, Mask: (0, 0) 132x132!
	local roomPrevBox = Instance.new("Frame")
	roomPrevBox.Name = "VirtualRoomPreview"
	roomPrevBox.Size = UDim2.fromOffset(132, 132)
	roomPrevBox.Position = UDim2.fromOffset(158, 193)
	roomPrevBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	roomPrevBox.BorderSizePixel = 0
	roomPrevBox.ClipsDescendants = true
	roomPrevBox:SetAttribute("ZOffset", 8)
	roomPrevBox.Parent = spacesArea

	local roomWallL = Instance.new("ImageLabel")
	roomWallL.Name = "RoomWallL"
	roomWallL.Size = UDim2.fromOffset(66, 91)
	roomWallL.Position = UDim2.fromOffset(1, 1)
	roomWallL.BackgroundTransparency = 1
	roomWallL:SetAttribute("ZOffset", 9)
	roomWallL.Parent = roomPrevBox

	local roomWallR = Instance.new("ImageLabel")
	roomWallR.Name = "RoomWallR"
	roomWallR.Size = UDim2.fromOffset(64, 91)
	roomWallR.Position = UDim2.fromOffset(67, 1)
	roomWallR.BackgroundTransparency = 1
	roomWallR:SetAttribute("ZOffset", 9)
	roomWallR.Parent = roomPrevBox

	local roomFloor = Instance.new("ImageLabel")
	roomFloor.Name = "RoomFloor"
	roomFloor.Size = UDim2.fromOffset(130, 73)
	roomFloor.Position = UDim2.fromOffset(1, 59)
	roomFloor.BackgroundTransparency = 1
	roomFloor:SetAttribute("ZOffset", 10)
	roomFloor.Parent = roomPrevBox

	local roomPrevMask = Instance.new("ImageLabel")
	roomPrevMask.Name = "RoomPrevMask"
	roomPrevMask.Size = UDim2.fromOffset(132, 132)
	roomPrevMask.Position = UDim2.fromOffset(0, 0)
	roomPrevMask.BackgroundTransparency = 1
	roomPrevMask:SetAttribute("ZOffset", 11)
	roomPrevMask.Parent = roomPrevBox
	bindCatPageSprite(roomPrevMask, "cat_sp_prev_mask")

	-- =========================================================================
	-- 6. LAYOUT 3: PLASTO (`ctlg_plasto.window` + exact `image-35.png` 1:1!)
	-- =========================================================================
	local plastoArea = Instance.new("Frame")
	plastoArea.Name = "PlastoArea"
	plastoArea.Size = UDim2.fromOffset(305, 403)
	plastoArea.Position = UDim2.fromOffset(0, 0)
	plastoArea.BackgroundTransparency = 1
	plastoArea.Visible = false
	plastoArea:SetAttribute("ZOffset", 5)
	plastoArea.Parent = contentRect

	makeVolterLabel(
		plastoArea,
		"PlastoIntro",
		"Introducing The Plastic Collection... Can you feel that 1970s vibe? Add a splash of colour to your room with our retro furniture. Select a shape and colour below, then click 'Buy'!",
		283,
		66,
		12,
		74,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		6
	)

	-- White fills inside authentic Sulake `ctlg_plasto.window` chrome
	local plFillProd = Instance.new("Frame")
	plFillProd.Size = UDim2.fromOffset(137, 85)
	plFillProd.Position = UDim2.fromOffset(12, 162)
	plFillProd.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	plFillProd.BorderSizePixel = 0
	plFillProd:SetAttribute("ZOffset", 6)
	plFillProd.Parent = plastoArea

	local plFillCol = Instance.new("Frame")
	plFillCol.Size = UDim2.fromOffset(137, 94)
	plFillCol.Position = UDim2.fromOffset(12, 266)
	plFillCol.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	plFillCol.BorderSizePixel = 0
	plFillCol:SetAttribute("ZOffset", 6)
	plFillCol.Parent = plastoArea

	local plFillPrev = Instance.new("Frame")
	plFillPrev.Size = UDim2.fromOffset(140, 198)
	plFillPrev.Position = UDim2.fromOffset(153, 162)
	plFillPrev.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	plFillPrev.BorderSizePixel = 0
	plFillPrev:SetAttribute("ZOffset", 6)
	plFillPrev.Parent = plastoArea

	local plBgL = Instance.new("ImageLabel")
	plBgL.Size = UDim2.fromOffset(5, 216)
	plBgL.Position = UDim2.fromOffset(7, 144)
	plBgL.BackgroundTransparency = 1
	plBgL:SetAttribute("ZOffset", 7)
	plBgL.Parent = plastoArea
	bindCatPageSprite(plBgL, "cat_pl_bg_left")

	local plBgM = Instance.new("ImageLabel")
	plBgM.Size = UDim2.fromOffset(5, 218)
	plBgM.Position = UDim2.fromOffset(148, 143)
	plBgM.BackgroundTransparency = 1
	plBgM:SetAttribute("ZOffset", 7)
	plBgM.Parent = plastoArea
	bindCatPageSprite(plBgM, "cat_pl_bg_mid")

	local plBgR = Instance.new("ImageLabel")
	plBgR.Size = UDim2.fromOffset(5, 216)
	plBgR.Position = UDim2.fromOffset(293, 144)
	plBgR.BackgroundTransparency = 1
	plBgR:SetAttribute("ZOffset", 7)
	plBgR.Parent = plastoArea
	bindCatPageSprite(plBgR, "cat_pl_bg_right")

	local plBarProd = Instance.new("ImageLabel")
	plBarProd.Size = UDim2.fromOffset(137, 19)
	plBarProd.Position = UDim2.fromOffset(12, 143)
	plBarProd.BackgroundTransparency = 1
	plBarProd.ScaleType = Enum.ScaleType.Stretch
	plBarProd:SetAttribute("ZOffset", 7)
	plBarProd.Parent = plastoArea
	bindCatPageSprite(plBarProd, "cat_pl_bg_bar")

	local plBarCol = Instance.new("ImageLabel")
	plBarCol.Size = UDim2.fromOffset(137, 19)
	plBarCol.Position = UDim2.fromOffset(12, 247)
	plBarCol.BackgroundTransparency = 1
	plBarCol.ScaleType = Enum.ScaleType.Stretch
	plBarCol:SetAttribute("ZOffset", 7)
	plBarCol.Parent = plastoArea
	bindCatPageSprite(plBarCol, "cat_pl_bg_bar")

	local plBarPrev = Instance.new("ImageLabel")
	plBarPrev.Size = UDim2.fromOffset(140, 19)
	plBarPrev.Position = UDim2.fromOffset(153, 143)
	plBarPrev.BackgroundTransparency = 1
	plBarPrev.ScaleType = Enum.ScaleType.Stretch
	plBarPrev:SetAttribute("ZOffset", 7)
	plBarPrev.Parent = plastoArea
	bindCatPageSprite(plBarPrev, "cat_pl_bg_bar")

	local plBottomLine = Instance.new("Frame")
	plBottomLine.Size = UDim2.fromOffset(281, 1)
	plBottomLine.Position = UDim2.fromOffset(12, 360)
	plBottomLine.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	plBottomLine.BorderSizePixel = 0
	plBottomLine:SetAttribute("ZOffset", 8)
	plBottomLine.Parent = plastoArea

	makeVolterLabel(plastoArea, "PlProdTitle", "Product", 136, 19, 13, 143, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 9)
	makeVolterLabel(plastoArea, "PlColTitle", "Colour", 136, 19, 13, 247, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 9)
	makeVolterLabel(plastoArea, "PlPrevTitle", "Preview", 140, 19, 153, 143, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 9)

	-- 3x2 Plasto shape slots (`(22, 166)`, 39px pitch!)
	local plastoShapeBtns: { TextButton } = {}
	local plastoShapeBgs: { Frame } = {}
	local plastoShapeStrokes: { UIStroke } = {}
	for i, spec in PLASTO_SHAPES do
		local col = (i - 1) % 3
		local row = math.floor((i - 1) / 3)
		local sBtn = Instance.new("TextButton")
		sBtn.Name = "PlastoShape_" .. spec.id
		sBtn.Text = ""
		sBtn.Size = UDim2.fromOffset(36, 36)
		sBtn.Position = UDim2.fromOffset(22 + col * 39, 166 + row * 39)
		sBtn.BackgroundTransparency = 1
		sBtn.BorderSizePixel = 0
		sBtn.AutoButtonColor = false
		sBtn:SetAttribute("ZOffset", 8)
		sBtn.Parent = plastoArea

		local sBg = Instance.new("Frame")
		sBg.Size = UDim2.fromOffset(36, 36)
		sBg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		sBg.BorderSizePixel = 0
		sBg:SetAttribute("ZOffset", 8)
		sBg.Parent = sBtn

		local sStroke = Instance.new("UIStroke")
		sStroke.Color = Color3.fromRGB(210, 210, 210)
		sStroke.Thickness = 1
		sStroke.Parent = sBg

		local sIcon = Instance.new("ImageLabel")
		sIcon.Name = "Icon"
		sIcon.BackgroundTransparency = 1
		sIcon:SetAttribute("ZOffset", 9)
		sIcon.Parent = sBtn
		applyCrispFurniIcon(sIcon, spec.iconDefId, 36)

		table.insert(plastoShapeBtns, sBtn)
		table.insert(plastoShapeBgs, sBg)
		table.insert(plastoShapeStrokes, sStroke)
	end

	-- 4x3 Plasto colour swatches (`x=17, 50, 83, 116`, `y=270, 300, 330`, `24x24`!)
	local plastoColorBtns: { [string]: { btn: TextButton, img: ImageLabel, ring: Frame } } = {}
	for i, cSpec in PLASTO_COLORS do
		local col = (i - 1) % 4
		local row = math.floor((i - 1) / 4)
		local cBtn = Instance.new("TextButton")
		cBtn.Name = "PlastoColor_" .. cSpec.id
		cBtn.Text = ""
		cBtn.Size = UDim2.fromOffset(24, 24)
		cBtn.Position = UDim2.fromOffset(17 + col * 33, 270 + row * 30)
		cBtn.BackgroundTransparency = 1
		cBtn.BorderSizePixel = 0
		cBtn.AutoButtonColor = false
		cBtn:SetAttribute("ZOffset", 8)
		cBtn.Parent = plastoArea

		local cImg = Instance.new("ImageLabel")
		cImg.Name = "Swatch"
		cImg.Size = UDim2.fromOffset(22, 22)
		cImg.Position = UDim2.fromOffset(1, 1)
		cImg.BackgroundColor3 = cSpec.rgb
		cImg.BorderSizePixel = 1
		cImg.BorderColor3 = Color3.fromRGB(90, 90, 90)
		cImg:SetAttribute("ZOffset", 8)
		cImg.Parent = cBtn
		bindCatPageSprite(cImg, "cat_plasto_swatch", cSpec.rgb)

		local cRing = Instance.new("Frame")
		cRing.Name = "ActiveRing"
		cRing.Size = UDim2.fromOffset(24, 24)
		cRing.BackgroundTransparency = 1
		cRing.BorderSizePixel = 0
		cRing.Visible = false
		cRing:SetAttribute("ZOffset", 9)
		cRing.Parent = cBtn
		local rStroke = Instance.new("UIStroke")
		rStroke.Color = Color3.fromRGB(0, 0, 0)
		rStroke.Thickness = 2
		rStroke.Parent = cRing

		plastoColorBtns[cSpec.id] = { btn = cBtn, img = cImg, ring = cRing }
	end

	-- Plasto right-column preview & details
	local plastoPreviewStage = Instance.new("Frame")
	plastoPreviewStage.Name = "PlastoPreviewStage"
	plastoPreviewStage.Size = UDim2.fromOffset(132, 128)
	plastoPreviewStage.Position = UDim2.fromOffset(157, 168)
	plastoPreviewStage.BackgroundTransparency = 1
	plastoPreviewStage:SetAttribute("ZOffset", 8)
	plastoPreviewStage.Parent = plastoArea

	local plastoPreviewImg = Instance.new("ImageLabel")
	plastoPreviewImg.Name = "PlastoPreviewImg"
	plastoPreviewImg.BackgroundTransparency = 1
	plastoPreviewImg:SetAttribute("ZOffset", 9)
	plastoPreviewImg.Parent = plastoPreviewStage

	local plastoNameLbl = makeVolterLabel(plastoArea, "PlastoName", "White Chair", 132, 13, 158, 300, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, false, 8)
	local plastoDescLbl = makeVolterLabel(plastoArea, "PlastoDesc", "Classic retro plastic seat.", 132, 24, 158, 313, false, Color3.fromRGB(34, 34, 34), Enum.TextXAlignment.Left, Enum.TextYAlignment.Top, true, 8)
	local plastoPriceLbl = makeVolterLabel(plastoArea, "PlastoPrice", "3 Credits", 72, 14, 158, 341, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Left, Enum.TextYAlignment.Center, false, 8)
	local plastoBuyBtn = makeCatalogBuyBtn(plastoArea, "PlastoBuyBtn", 54, UDim2.fromOffset(235, 338), 8)

	-- =========================================================================
	-- 7. LAYOUT 4: TROPHIES (`ctlg_trophies.window` + exact `image-31.png` 1:1!)
	-- =========================================================================
	local trophiesArea = Instance.new("Frame")
	trophiesArea.Name = "TrophiesArea"
	trophiesArea.Size = UDim2.fromOffset(305, 403)
	trophiesArea.Position = UDim2.fromOffset(0, 0)
	trophiesArea.BackgroundTransparency = 1
	trophiesArea.Visible = false
	trophiesArea:SetAttribute("ZOffset", 5)
	trophiesArea.Parent = contentRect

	local trStage = Instance.new("Frame")
	trStage.Name = "TrophyStage"
	trStage.Size = UDim2.fromOffset(80, 114)
	trStage.Position = UDim2.fromOffset(18, 70)
	trStage.BackgroundTransparency = 1
	trStage:SetAttribute("ZOffset", 6)
	trStage.Parent = trophiesArea

	local trophyPreviewImg = Instance.new("ImageLabel")
	trophyPreviewImg.Name = "TrophyPreview"
	trophyPreviewImg.BackgroundTransparency = 1
	trophyPreviewImg:SetAttribute("ZOffset", 7)
	trophyPreviewImg.Parent = trStage

	local trPrevBtn = Instance.new("ImageButton")
	trPrevBtn.Name = "TrophyModelPrev"
	trPrevBtn.Size = UDim2.fromOffset(30, 30)
	trPrevBtn.Position = UDim2.fromOffset(3, 120)
	trPrevBtn.BackgroundTransparency = 1
	trPrevBtn.AutoButtonColor = false
	trPrevBtn:SetAttribute("ZOffset", 8)
	trPrevBtn.Parent = trophiesArea
	bindCatPageSprite(trPrevBtn, "cat_btn_left")

	local trNextBtn = Instance.new("ImageButton")
	trNextBtn.Name = "TrophyModelNext"
	trNextBtn.Size = UDim2.fromOffset(30, 30)
	trNextBtn.Position = UDim2.fromOffset(82, 120)
	trNextBtn.BackgroundTransparency = 1
	trNextBtn.AutoButtonColor = false
	trNextBtn:SetAttribute("ZOffset", 8)
	trNextBtn.Parent = trophiesArea
	bindCatPageSprite(trNextBtn, "cat_btn_right")

	local trophyModelLbl = makeVolterLabel(trophiesArea, "TrophyModelLbl", "Classic Trophy", 110, 13, 3, 178, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center, Enum.TextYAlignment.Center, false, 7)

	-- Gold / Silver / Bronze ribbon medal seals (`y=194`)
	local trophySealRings: { [string]: Frame } = {}
	local trophySealBtns: { { metal: "gold" | "silver" | "bronze", btn: TextButton } } = {}
	local medalSpecs: { { id: "gold" | "silver" | "bronze", x: number, rgb: Color3 } } = {
		{ id = "gold", x = 10, rgb = Color3.fromRGB(238, 198, 42) },
		{ id = "silver", x = 46, rgb = Color3.fromRGB(210, 214, 222) },
		{ id = "bronze", x = 82, rgb = Color3.fromRGB(196, 124, 58) },
	}
	for _, mSpec in medalSpecs do
		local mBtn = Instance.new("TextButton")
		mBtn.Name = "TrophyMetal_" .. mSpec.id
		mBtn.Text = ""
		mBtn.Size = UDim2.fromOffset(26, 28)
		mBtn.Position = UDim2.fromOffset(mSpec.x, 194)
		mBtn.BackgroundTransparency = 1
		mBtn.BorderSizePixel = 0
		mBtn.AutoButtonColor = false
		mBtn:SetAttribute("ZOffset", 7)
		mBtn.Parent = trophiesArea

		local mImg = Instance.new("ImageLabel")
		mImg.Size = UDim2.fromOffset(26, 26)
		mImg.BackgroundTransparency = 1
		mImg:SetAttribute("ZOffset", 7)
		mImg.Parent = mBtn
		bindCatPageSprite(mImg, "cat_trophy_seal", mSpec.rgb)

		local mRing = Instance.new("Frame")
		mRing.Size = UDim2.fromOffset(26, 26)
		mRing.BackgroundTransparency = 1
		mRing.BorderSizePixel = 0
		mRing.Visible = (mSpec.id == "gold")
		mRing:SetAttribute("ZOffset", 8)
		mRing.Parent = mBtn
		local mrStroke = Instance.new("UIStroke")
		mrStroke.Color = Color3.fromRGB(0, 0, 0)
		mrStroke.Thickness = 2
		mrStroke.Parent = mRing

		trophySealRings[mSpec.id] = mRing
		table.insert(trophySealBtns, { metal = mSpec.id, btn = mBtn })
	end

	makeVolterLabel(
		trophiesArea,
		"TrophyCopy",
		"Reward your Habbo friends or yourself with our glittering array of bronze, silver and gold trophies.\n\nChoose the style of trophy using the arrows and click on the colour you want.",
		174,
		146,
		122,
		72,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		6
	)

	makeVolterLabel(
		trophiesArea,
		"EngraveLabel",
		"Write the inscription you would like to appear on the trophy. Once bought, this inscription is permanent!",
		276,
		26,
		13,
		234,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		6
	)

	local plaqueBox = makeThinBorderFrame(
		trophiesArea,
		"PlaqueBox",
		UDim2.fromOffset(286, 100),
		UDim2.fromOffset(8, 266),
		Color3.fromRGB(255, 255, 255),
		6
	)

	local trophyNoteBox = Instance.new("TextBox")
	trophyNoteBox.Name = "TrophyInscription"
	trophyNoteBox.Size = UDim2.fromOffset(268, 66)
	trophyNoteBox.Position = UDim2.fromOffset(9, 6)
	trophyNoteBox.BackgroundTransparency = 1
	trophyNoteBox.BorderSizePixel = 0
	trophyNoteBox.Font = ClassicTheme.FontBold
	trophyNoteBox.Text = ""
	trophyNoteBox.PlaceholderText = "Type your dedication message here..."
	trophyNoteBox.PlaceholderColor3 = Color3.fromRGB(150, 150, 150)
	trophyNoteBox.TextColor3 = Color3.fromRGB(0, 0, 0)
	trophyNoteBox.TextSize = 10
	trophyNoteBox.TextWrapped = true
	trophyNoteBox.MultiLine = true
	trophyNoteBox.ClearTextOnFocus = false
	trophyNoteBox.TextXAlignment = Enum.TextXAlignment.Left
	trophyNoteBox.TextYAlignment = Enum.TextYAlignment.Top
	trophyNoteBox:SetAttribute("VolterBold", true)
	trophyNoteBox:SetAttribute("ZOffset", 7)
	trophyNoteBox.Parent = plaqueBox

	local plaqueDiv = Instance.new("Frame")
	plaqueDiv.Size = UDim2.fromOffset(268, 1)
	plaqueDiv.Position = UDim2.fromOffset(9, 75)
	plaqueDiv.BackgroundColor3 = Color3.fromRGB(185, 185, 185)
	plaqueDiv.BorderSizePixel = 0
	plaqueDiv:SetAttribute("ZOffset", 7)
	plaqueDiv.Parent = plaqueBox

	local localName = if Players.LocalPlayer ~= nil then Players.LocalPlayer.Name else "Habbo"
	makeVolterLabel(plaqueBox, "TrophyDate", formatTodayDMY(), 96, 16, 10, 80, true, Color3.fromRGB(51, 51, 51), Enum.TextXAlignment.Left, Enum.TextYAlignment.Center, false, 7)
	makeVolterLabel(plaqueBox, "TrophySignature", "- " .. localName, 168, 16, 108, 80, true, Color3.fromRGB(51, 51, 51), Enum.TextXAlignment.Right, Enum.TextYAlignment.Center, false, 7)

	local trophyPriceLbl = makeVolterLabel(trophiesArea, "TrophyPrice", "12 Credits", 92, 18, 146, 375, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Left, Enum.TextYAlignment.Center, false, 7)
	local trophyBuyBtn = makeCatalogBuyBtn(trophiesArea, "TrophyBuyBtn", 56, UDim2.fromOffset(242, 375), 7)

	-- =========================================================================
	-- 8. LAYOUT 5: STANDARD PRODUCT GRID (`ctlg_layout2.window` 1:1!)
	-- =========================================================================
	local furniArea = Instance.new("Frame")
	furniArea.Name = "FurniArea"
	furniArea.Size = UDim2.fromOffset(305, 403)
	furniArea.Position = UDim2.fromOffset(0, 0)
	furniArea.BackgroundTransparency = 1
	furniArea.Visible = false
	furniArea:SetAttribute("ZOffset", 5)
	furniArea.Parent = contentRect

	local lineIntroLabel = makeVolterLabel(
		furniArea,
		"LineIntro",
		"",
		287,
		54,
		10,
		70,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		6
	)

	makeVolterLabel(
		furniArea,
		"SelectProductLbl",
		"Select product:",
		124,
		12,
		10,
		126,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		false,
		6
	)

	-- Exact `ctlg_layout2.window` 3x5 slot grid (`40x40` slots at `39px` pitch: x=10,49,88; y=139,178,217,256,295)
	local gridSlots: { { btn: TextButton, bg: ImageLabel, thumb: ImageLabel } } = {}
	for i = 1, ITEMS_PER_PAGE do
		local col = (i - 1) % 3
		local row = math.floor((i - 1) / 3)
		local sBtn = Instance.new("TextButton")
		sBtn.Name = "Slot_" .. tostring(i)
		sBtn.Text = ""
		sBtn.Size = UDim2.fromOffset(40, 40)
		sBtn.Position = UDim2.fromOffset(10 + col * 39, 139 + row * 39)
		sBtn.BackgroundTransparency = 1
		sBtn.BorderSizePixel = 0
		sBtn.AutoButtonColor = false
		sBtn.Visible = false
		sBtn:SetAttribute("ZOffset", 7)
		sBtn.Parent = furniArea

		local sBg = Instance.new("ImageLabel")
		sBg.Name = "SlotBg"
		sBg.Size = UDim2.fromOffset(40, 40)
		sBg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		sBg.BorderSizePixel = 1
		sBg.BorderColor3 = Color3.fromRGB(145, 145, 145)
		sBg:SetAttribute("ZOffset", 7)
		sBg.Parent = sBtn
		bindCatPageSprite(sBg, "cat_slot")

		local thumb = Instance.new("ImageLabel")
		thumb.Name = "Thumb"
		thumb.BackgroundTransparency = 1
		thumb:SetAttribute("ZOffset", 8)
		thumb.Parent = sBtn

		table.insert(gridSlots, { btn = sBtn, bg = sBg, thumb = thumb })
	end

	-- Exact `ctlg_layout2.window` circular `< page X/Y >` pagination (ONLY visible when >15 items!)
	local pageNavWrap = Instance.new("Frame")
	pageNavWrap.Name = "PageNav"
	pageNavWrap.Size = UDim2.fromOffset(118, 36)
	pageNavWrap.Position = UDim2.fromOffset(10, 352)
	pageNavWrap.BackgroundTransparency = 1
	pageNavWrap.Visible = false
	pageNavWrap:SetAttribute("ZOffset", 7)
	pageNavWrap.Parent = furniArea

	local pagePrevBtn = Instance.new("ImageButton")
	pagePrevBtn.Name = "PagePrev"
	pagePrevBtn.Size = UDim2.fromOffset(34, 34)
	pagePrevBtn.Position = UDim2.fromOffset(1, 0)
	pagePrevBtn.BackgroundTransparency = 1
	pagePrevBtn.AutoButtonColor = false
	pagePrevBtn:SetAttribute("ZOffset", 8)
	pagePrevBtn.Parent = pageNavWrap
	bindCatPageSprite(pagePrevBtn, "cat_btn_left")

	local pageLabel = makeVolterLabel(
		pageNavWrap,
		"PageLabel",
		"page\n1/1",
		44,
		26,
		37,
		5,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center,
		Enum.TextYAlignment.Center,
		true,
		8
	)

	local pageNextBtn = Instance.new("ImageButton")
	pageNextBtn.Name = "PageNext"
	pageNextBtn.Size = UDim2.fromOffset(34, 34)
	pageNextBtn.Position = UDim2.fromOffset(81, 0)
	pageNextBtn.BackgroundTransparency = 1
	pageNextBtn.AutoButtonColor = false
	pageNextBtn:SetAttribute("ZOffset", 8)
	pageNextBtn.Parent = pageNavWrap
	bindCatPageSprite(pageNextBtn, "cat_btn_right")

	-- Right side A: Category teaser illustration before selection (includes Club Shop HC starburst!)
	local teaserWrap = Instance.new("Frame")
	teaserWrap.Name = "TeaserWrap"
	teaserWrap.Size = UDim2.fromOffset(162, 240)
	teaserWrap.Position = UDim2.fromOffset(140, 146)
	teaserWrap.BackgroundTransparency = 1
	teaserWrap.Visible = false
	teaserWrap:SetAttribute("ZOffset", 6)
	teaserWrap.Parent = furniArea

	local teaserImg = Instance.new("ImageLabel")
	teaserImg.Name = "TeaserArt"
	teaserImg.Size = UDim2.fromOffset(152, 168)
	teaserImg.Position = UDim2.fromOffset(5, 10)
	teaserImg.BackgroundTransparency = 1
	teaserImg.ScaleType = Enum.ScaleType.Fit
	teaserImg:SetAttribute("ZOffset", 7)
	teaserImg.Parent = teaserWrap

	local teaserStarburst = Instance.new("ImageLabel")
	teaserStarburst.Name = "ClubStarburst"
	teaserStarburst.Size = UDim2.fromOffset(118, 56)
	teaserStarburst.Position = UDim2.fromOffset(42, 0)
	teaserStarburst.BackgroundTransparency = 1
	teaserStarburst.Visible = false
	teaserStarburst:SetAttribute("ZOffset", 9)
	teaserStarburst.Parent = teaserWrap
	bindCatPageSprite(teaserStarburst, "cat_star_hc")

	makeVolterLabel(
		teaserStarburst,
		"ClubStarText",
		"For Habbo Club\nmembers only!",
		110,
		46,
		4,
		6,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center,
		Enum.TextYAlignment.Center,
		true,
		10
	)

	local teaserHint = makeVolterLabel(
		teaserWrap,
		"TeaserHint",
		"Click a product on the left to inspect and buy it.",
		152,
		34,
		5,
		186,
		false,
		Color3.fromRGB(68, 68, 68),
		Enum.TextXAlignment.Center,
		Enum.TextYAlignment.Top,
		true,
		7
	)

	-- Right side B: Frameless 1:1 furni preview + Name + Description + single `cat_price_box` (`ctlg_layout2.window`)
	local previewBox = Instance.new("Frame")
	previewBox.Name = "PreviewBox"
	previewBox.Size = UDim2.fromOffset(164, 250)
	previewBox.Position = UDim2.fromOffset(139, 142)
	previewBox.BackgroundTransparency = 1
	previewBox.Visible = false
	previewBox:SetAttribute("ZOffset", 6)
	previewBox.Parent = furniArea

	local previewStage = Instance.new("Frame")
	previewStage.Name = "PreviewStage"
	previewStage.Size = UDim2.fromOffset(158, 162)
	previewStage.Position = UDim2.fromOffset(3, 6)
	previewStage.BackgroundTransparency = 1
	previewStage.BorderSizePixel = 0
	previewStage:SetAttribute("ZOffset", 7)
	previewStage.Parent = previewBox

	local previewImg = Instance.new("ImageLabel")
	previewImg.Name = "PreviewFurni"
	previewImg.BackgroundTransparency = 1
	previewImg:SetAttribute("ZOffset", 8)
	previewImg.Parent = previewStage

	local previewName = makeVolterLabel(
		previewBox,
		"PreviewName",
		"",
		154,
		14,
		10,
		172,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		false,
		7
	)

	local previewDesc = makeVolterLabel(
		previewBox,
		"PreviewDesc",
		"",
		154,
		24,
		10,
		186,
		false,
		Color3.fromRGB(38, 38, 38),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Top,
		true,
		7
	)

	local priceBar = Instance.new("ImageLabel")
	priceBar.Name = "PriceBar"
	priceBar.Size = UDim2.fromOffset(159, 34)
	priceBar.Position = UDim2.fromOffset(5, 212)
	priceBar.BackgroundColor3 = Color3.fromRGB(224, 224, 224)
	priceBar.BorderSizePixel = 0
	priceBar:SetAttribute("ZOffset", 7)
	priceBar.Parent = previewBox
	bindCatPageSprite(priceBar, "cat_price_box")

	local priceLabel = makeVolterLabel(
		priceBar,
		"PriceLabel",
		"3 Credits",
		86,
		18,
		10,
		8,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left,
		Enum.TextYAlignment.Center,
		false,
		8
	)

	local buyBtn = makeCatalogBuyBtn(priceBar, "BuyBtn", 56, UDim2.fromOffset(97, 8), 8)

	-- =========================================================================
	-- 9. STATE & INTERACTION WIRING
	-- =========================================================================
	local selfObj: CatalogState = {
		window = win,
		_callbacks = callbacks,
		_activeTab = "Frontpage",
		_activePage = 1,
		_selectedDefId = nil,
		_credits = 500,
		_tabButtons = tabButtons,
		_tabsWrap = tabsWrap,
		_activeTabBridge = activeTabBridge,
		_scrollThumb = scrollThumb,
		_headlineImg = headlineImg,
		_frontpageArea = frontpageArea,
		_spacesArea = spacesArea,
		_plastoArea = plastoArea,
		_trophiesArea = trophiesArea,
		_furniArea = furniArea,
		_lineIntroLabel = lineIntroLabel,
		_teaserWrap = teaserWrap,
		_teaserImg = teaserImg,
		_teaserStarburst = teaserStarburst,
		_teaserHint = teaserHint,
		_gridSlots = gridSlots,
		_pageNavWrap = pageNavWrap,
		_pageLabel = pageLabel,
		_pagePrevBtn = pagePrevBtn,
		_pageNextBtn = pageNextBtn,
		_previewBox = previewBox,
		_previewImg = previewImg,
		_previewName = previewName,
		_previewDesc = previewDesc,
		_priceLabel = priceLabel,
		_buyBtn = buyBtn,
		_slotDefIds = {},
		_wallPatIdx = 1,
		_wallColIdx = 1,
		_floorPatIdx = 1,
		_floorColIdx = 1,
		_wallSwatchImg = wallSwatchImg,
		_floorSwatchImg = floorSwatchImg,
		_wallInfoLbl = wallInfoLbl,
		_floorInfoLbl = floorInfoLbl,
		_roomWallL = roomWallL,
		_roomWallR = roomWallR,
		_roomFloor = roomFloor,
		_plastoShapeIdx = 1,
		_plastoColorId = "white",
		_plastoShapeBgs = plastoShapeBgs,
		_plastoShapeStrokes = plastoShapeStrokes,
		_plastoColorBtns = plastoColorBtns,
		_plastoPreviewImg = plastoPreviewImg,
		_plastoNameLbl = plastoNameLbl,
		_plastoDescLbl = plastoDescLbl,
		_plastoPriceLbl = plastoPriceLbl,
		_trophyModelIdx = 1,
		_trophyMetal = "gold",
		_trophyPreviewImg = trophyPreviewImg,
		_trophyModelLbl = trophyModelLbl,
		_trophyPriceLbl = trophyPriceLbl,
		_trophySealRings = trophySealRings,
		_trophyNoteBox = trophyNoteBox,
		_catPagesHydrated = false,
		_hydrateCatPages = function() end,
	}

	local self = setmetatable(selfObj, CatalogWindow) :: any

	local function getCanvasY(): number
		local cp = tabsWrap.CanvasPosition
		return if cp ~= nil then cp.Y else 0
	end

	local function syncScrollThumbAndBridge()
		local maxScroll = math.max(0, totalCanvasH - TAB_VIEW_H)
		local curY = math.clamp(getCanvasY(), 0, maxScroll)
		if maxScroll > 0 then
			local thumbTravel = math.max(0, trackH - thumbH)
			scrollThumb.Position = UDim2.fromOffset(0, math.floor((curY / maxScroll) * thumbTravel + 0.5))
		else
			scrollThumb.Position = UDim2.fromOffset(0, 0)
		end

		local idx = tabIndices[self._activeTab] or 1
		local bridgeY = 41 + (idx - 1) * TAB_ROW_H - curY
		if bridgeY >= 40 and bridgeY <= (40 + TAB_VIEW_H - TAB_ROW_H + 2) then
			activeTabBridge.Position = UDim2.fromOffset(323, bridgeY)
			activeTabBridge.Visible = true
		else
			activeTabBridge.Visible = false
		end
	end

	local function scrollTabsBy(deltaY: number)
		local maxScroll = math.max(0, totalCanvasH - TAB_VIEW_H)
		local nextY = math.clamp(getCanvasY() + deltaY, 0, maxScroll)
		tabsWrap.CanvasPosition = Vector2.new(0, nextY)
		syncScrollThumbAndBridge()
	end

	scrollUpBtn.MouseButton1Click:Connect(function()
		scrollTabsBy(-TAB_ROW_H)
	end)
	scrollDownBtn.MouseButton1Click:Connect(function()
		scrollTabsBy(TAB_ROW_H)
	end)
	scrollTrack.MouseButton1Click:Connect(function()
		local maxScroll = math.max(0, totalCanvasH - TAB_VIEW_H)
		if getCanvasY() < maxScroll * 0.5 then
			tabsWrap.CanvasPosition = Vector2.new(0, maxScroll)
		else
			tabsWrap.CanvasPosition = Vector2.new(0, 0)
		end
		syncScrollThumbAndBridge()
	end)
	tabsWrap:GetPropertyChangedSignal("CanvasPosition"):Connect(syncScrollThumbAndBridge)

	self._hydrateCatPages = function()
		if self._catPagesHydrated then
			return
		end
		self._catPagesHydrated = true
		for _, fn in lazySpriteBindings do
			fn()
		end
		local hdrKey = TAB_HEADLINES[self._activeTab]
		if hdrKey ~= nil and self._activeTab ~= "Frontpage" then
			RealV7SpriteCache.applySprite(self._headlineImg, "cat_pages", hdrKey)
		end
		local teaserKey = TAB_TEASERS[self._activeTab]
		if teaserKey ~= nil then
			RealV7SpriteCache.applySprite(self._teaserImg, "cat_pages", teaserKey)
		end
		self:_refreshSpacesPreview()
		self.window:focus()
	end

	-- Connect tabs
	for _, tabName in TABS do
		tabButtons[tabName].MouseButton1Click:Connect(function()
			self:_selectTab(tabName)
		end)
	end

	-- Connect grid slots
	for i = 1, ITEMS_PER_PAGE do
		gridSlots[i].btn.MouseButton1Click:Connect(function()
			local defId = self._slotDefIds[i]
			if defId ~= nil then
				self:_selectFurni(defId)
			end
		end)
	end

	pagePrevBtn.MouseButton1Click:Connect(function()
		if self._activePage > 1 then
			self._activePage -= 1
			self:_populateGridPage()
		end
	end)
	pageNextBtn.MouseButton1Click:Connect(function()
		local items = getCategoryItems(self._activeTab)
		local totalPages = math.max(1, math.ceil(#items / ITEMS_PER_PAGE))
		if self._activePage < totalPages then
			self._activePage += 1
			self:_populateGridPage()
		end
	end)

	buyBtn.MouseButton1Click:Connect(function()
		if self._selectedDefId ~= nil then
			self._callbacks.onAcquireFurni(self._selectedDefId)
		end
	end)

	-- Connect Spaces independent Pattern & Colour steppers across ALL 19 wall & 6 floor patterns!
	wallPatPrev.MouseButton1Click:Connect(function()
		local n = #RoomStyles.WallPatterns
		self._wallPatIdx = ((self._wallPatIdx - 2) % n) + 1
		self._wallColIdx = 1
		self:_refreshSpacesPreview()
	end)
	wallPatNext.MouseButton1Click:Connect(function()
		local n = #RoomStyles.WallPatterns
		self._wallPatIdx = (self._wallPatIdx % n) + 1
		self._wallColIdx = 1
		self:_refreshSpacesPreview()
	end)
	wallColPrev.MouseButton1Click:Connect(function()
		local pat = RoomStyles.WallPatterns[self._wallPatIdx]
		local n = #pat.colors
		self._wallColIdx = ((self._wallColIdx - 2) % n) + 1
		self:_refreshSpacesPreview()
	end)
	wallColNext.MouseButton1Click:Connect(function()
		local pat = RoomStyles.WallPatterns[self._wallPatIdx]
		local n = #pat.colors
		self._wallColIdx = (self._wallColIdx % n) + 1
		self:_refreshSpacesPreview()
	end)
	floorPatPrev.MouseButton1Click:Connect(function()
		local n = #RoomStyles.FloorPatterns
		self._floorPatIdx = ((self._floorPatIdx - 2) % n) + 1
		self._floorColIdx = 1
		self:_refreshSpacesPreview()
	end)
	floorPatNext.MouseButton1Click:Connect(function()
		local n = #RoomStyles.FloorPatterns
		self._floorPatIdx = (self._floorPatIdx % n) + 1
		self._floorColIdx = 1
		self:_refreshSpacesPreview()
	end)
	floorColPrev.MouseButton1Click:Connect(function()
		local pat = RoomStyles.FloorPatterns[self._floorPatIdx]
		local n = #pat.colors
		self._floorColIdx = ((self._floorColIdx - 2) % n) + 1
		self:_refreshSpacesPreview()
	end)
	floorColNext.MouseButton1Click:Connect(function()
		local pat = RoomStyles.FloorPatterns[self._floorPatIdx]
		local n = #pat.colors
		self._floorColIdx = (self._floorColIdx % n) + 1
		self:_refreshSpacesPreview()
	end)
	buyWallBtn.MouseButton1Click:Connect(function()
		local pat = RoomStyles.WallPatterns[self._wallPatIdx]
		local col = pat.colors[self._wallColIdx] or pat.colors[1]
		self._callbacks.onApplyWall(col.styleId)
	end)
	buyFloorBtn.MouseButton1Click:Connect(function()
		local pat = RoomStyles.FloorPatterns[self._floorPatIdx]
		local col = pat.colors[self._floorColIdx] or pat.colors[1]
		self._callbacks.onApplyFloor(col.styleId)
	end)

	-- Connect Plasto shape & colour picker
	for i, sBtn in plastoShapeBtns do
		sBtn.MouseButton1Click:Connect(function()
			self._plastoShapeIdx = i
			local spec = PLASTO_SHAPES[i]
			if spec.variants[self._plastoColorId] == nil then
				self._plastoColorId = spec.defaultColor
			end
			self:_refreshPlastoPreview()
		end)
	end
	for colorId, entry in plastoColorBtns do
		entry.btn.MouseButton1Click:Connect(function()
			local spec = PLASTO_SHAPES[self._plastoShapeIdx]
			if spec.variants[colorId] ~= nil then
				self._plastoColorId = colorId
				self:_refreshPlastoPreview()
			end
		end)
	end
	plastoBuyBtn.MouseButton1Click:Connect(function()
		local spec = PLASTO_SHAPES[self._plastoShapeIdx]
		local defId = spec.variants[self._plastoColorId] or spec.iconDefId
		self._callbacks.onAcquireFurni(defId)
	end)

	-- Connect Trophies builder
	trPrevBtn.MouseButton1Click:Connect(function()
		local n = #TROPHY_MODELS
		self._trophyModelIdx = ((self._trophyModelIdx - 2) % n) + 1
		self:_refreshTrophyPreview()
	end)
	trNextBtn.MouseButton1Click:Connect(function()
		local n = #TROPHY_MODELS
		self._trophyModelIdx = (self._trophyModelIdx % n) + 1
		self:_refreshTrophyPreview()
	end)
	for _, entry in trophySealBtns do
		entry.btn.MouseButton1Click:Connect(function()
			self._trophyMetal = entry.metal
			self:_refreshTrophyPreview()
		end)
	end
	trophyBuyBtn.MouseButton1Click:Connect(function()
		local m = TROPHY_MODELS[self._trophyModelIdx]
		local defId = m.goldDefId
		if m.hasMetals then
			if self._trophyMetal == "silver" and m.silverDefId ~= nil then
				defId = m.silverDefId
			elseif self._trophyMetal == "bronze" and m.bronzeDefId ~= nil then
				defId = m.bronzeDefId
			end
		end
		self._callbacks.onAcquireFurni(defId)
	end)

	self._syncScrollThumbAndBridge = syncScrollThumbAndBridge
	self:_selectTab("Frontpage")
	return self :: CatalogWindowInstance
end

function CatalogWindow._refreshSpacesPreview(self: any)
	local wallPat = RoomStyles.WallPatterns[self._wallPatIdx] or RoomStyles.WallPatterns[1]
	local wallEntry = wallPat.colors[self._wallColIdx] or wallPat.colors[1]
	local wallPal = RoomStyles.getWallPalette(wallEntry.styleId)

	local floorPat = RoomStyles.FloorPatterns[self._floorPatIdx] or RoomStyles.FloorPatterns[1]
	local floorEntry = floorPat.colors[self._floorColIdx] or floorPat.colors[1]
	local floorDef = RoomStyles.getFloorStyle(floorEntry.styleId)

	local wallLeftCol = rgb(wallPal.leftRGB)
	local wallRightCol = rgb(wallPal.rightRGB)
	local floorCol = rgb(floorDef.topRGB)

	-- Pure solid `cat_sp_wall_plain_*` for Plain walls (1:1 image-29.png!), patterned sprites for Stripes/Damask/Tiles!
	local wallSwatchKey = "cat_sp_wall_plain_pat"
	local wallLKey = "cat_sp_wall_plain_l"
	local wallRKey = "cat_sp_wall_plain_r"
	if wallPat.previewKind == "stripe" then
		wallSwatchKey = "cat_sp_wall1_pat"
		wallLKey = "cat_sp_wall_l"
		wallRKey = "cat_sp_wall_r"
	elseif wallPat.previewKind == "damask" then
		wallSwatchKey = "cat_sp_wall0_pat"
		wallLKey = "cat_sp_wall0_l"
		wallRKey = "cat_sp_wall0_r"
	elseif wallPat.previewKind == "plaid" then
		wallSwatchKey = "cat_sp_wall3_pat"
		wallLKey = "cat_sp_wall3_l"
		wallRKey = "cat_sp_wall3_r"
	end

	local floorSwatchKey = "cat_sp_floor0_pat"
	local floorRoomKey = "cat_sp_floor_tile"
	if floorPat.previewKind == "carpet" then
		floorSwatchKey = "cat_sp_floor1_pat"
		floorRoomKey = "cat_sp_floor_carpet"
	elseif floorPat.previewKind == "wood" then
		floorSwatchKey = "cat_sp_floor2_pat"
		floorRoomKey = "cat_sp_floor_wood"
	end

	if self._catPagesHydrated then
		RealV7SpriteCache.applySprite(self._wallSwatchImg, "cat_pages", wallSwatchKey, wallRightCol)
		RealV7SpriteCache.applySprite(self._floorSwatchImg, "cat_pages", floorSwatchKey, floorCol)
		RealV7SpriteCache.applySprite(self._roomWallL, "cat_pages", wallLKey, wallLeftCol)
		RealV7SpriteCache.applySprite(self._roomWallR, "cat_pages", wallRKey, wallRightCol)
		RealV7SpriteCache.applySprite(self._roomFloor, "cat_pages", floorRoomKey, floorCol)
	else
		self._wallSwatchImg.BackgroundColor3 = wallRightCol
		self._floorSwatchImg.BackgroundColor3 = floorCol
		self._roomWallL.ImageColor3 = wallLeftCol
		self._roomWallR.ImageColor3 = wallRightCol
		self._roomFloor.ImageColor3 = floorCol
	end

	self._wallInfoLbl.Text = string.format("%s\n%s", wallPat.name, wallEntry.colorName)
	self._floorInfoLbl.Text = string.format("%s\n%s", floorPat.name, floorEntry.colorName)
end

function CatalogWindow._refreshPlastoPreview(self: any)
	local spec = PLASTO_SHAPES[self._plastoShapeIdx]
	local defId = spec.variants[self._plastoColorId] or spec.iconDefId
	local def = FurniCatalog.get(defId)

	for i, sBg in self._plastoShapeBgs do
		local active = (i == self._plastoShapeIdx)
		sBg.BackgroundColor3 = if active then Color3.fromRGB(230, 240, 248) else Color3.fromRGB(255, 255, 255)
		local stroke = self._plastoShapeStrokes[i]
		stroke.Color = if active then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(210, 210, 210)
		stroke.Thickness = if active then 2 else 1
	end

	for colorId, entry in self._plastoColorBtns do
		local available = (spec.variants[colorId] ~= nil)
		entry.img.ImageTransparency = if available then 0 else 0.72
		entry.img.BackgroundTransparency = if available then 0 else 0.72
		entry.ring.Visible = available and (colorId == self._plastoColorId)
	end

	if def ~= nil then
		applyScaledFurniPreview(self._plastoPreviewImg, def.defId, 128, 124)
		self._plastoNameLbl.Text = def.name
		self._plastoDescLbl.Text = def.description
		self._plastoPriceLbl.Text = formatCredits(def.priceCredits)
	end
end

function CatalogWindow._refreshTrophyPreview(self: any)
	local m = TROPHY_MODELS[self._trophyModelIdx]
	local defId = m.goldDefId
	if m.hasMetals then
		if self._trophyMetal == "silver" and m.silverDefId ~= nil then
			defId = m.silverDefId
		elseif self._trophyMetal == "bronze" and m.bronzeDefId ~= nil then
			defId = m.bronzeDefId
		end
	end
	local def = FurniCatalog.get(defId)
	if def ~= nil then
		applyScaledFurniPreview(self._trophyPreviewImg, def.defId, 78, 108)
		self._trophyModelLbl.Text = def.name
		self._trophyPriceLbl.Text = formatCredits(def.priceCredits)
	end
	for metalId, ring in self._trophySealRings do
		ring.Visible = (not m.hasMetals and metalId == "gold") or (m.hasMetals and metalId == self._trophyMetal)
	end
end

function CatalogWindow._populateGridPage(self: any)
	local items = getCategoryItems(self._activeTab)
	local totalPages = math.max(1, math.ceil(#items / ITEMS_PER_PAGE))
	if self._activePage > totalPages then
		self._activePage = totalPages
	end
	local startIdx = (self._activePage - 1) * ITEMS_PER_PAGE

	table.clear(self._slotDefIds)
	for i = 1, ITEMS_PER_PAGE do
		local slot = self._gridSlots[i]
		local def = items[startIdx + i]
		if def ~= nil then
			self._slotDefIds[i] = def.defId
			slot.btn.Name = "Slot_" .. def.defId
			slot.btn.Visible = true
			applyCrispFurniIcon(slot.thumb, def.defId, 40)
			local isSel = (def.defId == self._selectedDefId)
			slot.bg.ImageColor3 = if isSel then Color3.fromRGB(220, 234, 246) else Color3.fromRGB(255, 255, 255)
			slot.bg.BorderColor3 = if isSel then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(145, 145, 145)
		else
			slot.btn.Name = "Slot_empty_" .. tostring(i)
			slot.btn.Visible = false
		end
	end

	self._pageNavWrap.Visible = (#items > ITEMS_PER_PAGE)
	self._pageLabel.Text = string.format("page\n%d/%d", self._activePage, totalPages)
	self._pagePrevBtn.ImageTransparency = if self._activePage > 1 then 0 else 0.55
	self._pageNextBtn.ImageTransparency = if self._activePage < totalPages then 0 else 0.55
end

function CatalogWindow._selectFurni(self: any, defId: string)
	self._selectedDefId = defId
	local def = FurniCatalog.get(defId)
	if def == nil then
		return
	end

	self._teaserWrap.Visible = false
	self._previewBox.Visible = true
	self._previewName.Text = def.name
	self._previewDesc.Text = def.description
	self._priceLabel.Text = formatCredits(def.priceCredits)
	applyScaledFurniPreview(self._previewImg, defId, 152, 156)

	for i = 1, ITEMS_PER_PAGE do
		local slot = self._gridSlots[i]
		local isSel = (self._slotDefIds[i] == defId)
		slot.bg.ImageColor3 = if isSel then Color3.fromRGB(220, 234, 246) else Color3.fromRGB(255, 255, 255)
		slot.bg.BorderColor3 = if isSel then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(145, 145, 145)
	end
end

function CatalogWindow._selectTab(self: any, tab: string)
	self._activeTab = tab
	self._activePage = 1
	self._selectedDefId = nil

	for i, name in TABS do
		local btn = self._tabButtons[name]
		local isActive = (name == tab)
		btn.BackgroundColor3 = if isActive then PAPER_BG else TAB_IDLE_BG
		btn.Font = if isActive then ClassicTheme.FontBold else ClassicTheme.FontMain
		btn:SetAttribute("VolterBold", isActive)
		if isActive then
			-- Auto-scroll into view if active tab is outside visible 18-row window
			local rowTop = (i - 1) * TAB_ROW_H
			local rowBot = rowTop + TAB_ROW_H
			local cp = self._tabsWrap.CanvasPosition
			local curY = if cp ~= nil then cp.Y else 0
			if rowTop < curY then
				self._tabsWrap.CanvasPosition = Vector2.new(0, rowTop)
			elseif rowBot > curY + TAB_VIEW_H then
				self._tabsWrap.CanvasPosition = Vector2.new(0, rowBot - TAB_VIEW_H)
			end
		end
	end
	self._syncScrollThumbAndBridge()

	local isFront = (tab == "Frontpage")
	local isSpaces = (tab == "Spaces")
	local isPlasto = (tab == "Plasto")
	local isTrophies = (tab == "Trophies")
	local isStandard = not isFront and not isSpaces and not isPlasto and not isTrophies

	self._frontpageArea.Visible = isFront
	self._spacesArea.Visible = isSpaces
	self._plastoArea.Visible = isPlasto
	self._trophiesArea.Visible = isTrophies
	self._furniArea.Visible = isStandard
	self._headlineImg.Visible = not isFront

	if not isFront then
		local hdrKey = TAB_HEADLINES[tab] or "cat_hdr_rares"
		if self._catPagesHydrated then
			RealV7SpriteCache.applySprite(self._headlineImg, "cat_pages", hdrKey)
		end
	end

	if isSpaces then
		self:_refreshSpacesPreview()
	elseif isPlasto then
		self:_refreshPlastoPreview()
	elseif isTrophies then
		self:_refreshTrophyPreview()
	elseif isStandard then
		self._lineIntroLabel.Text = TAB_INTROS[tab] or ""
		self._previewBox.Visible = false
		self._teaserWrap.Visible = true
		self._teaserStarburst.Visible = (tab == "Habbo Club")
		local teaserKey = TAB_TEASERS[tab]
		if self._catPagesHydrated and teaserKey ~= nil then
			RealV7SpriteCache.applySprite(self._teaserImg, "cat_pages", teaserKey)
		end
		self:_populateGridPage()
	end
end

function CatalogWindow.setCredits(self: any, credits: number)
	self._credits = credits
end

function CatalogWindow.toggle(self: any)
	if self.window:isVisible() then
		self:hide()
	else
		self:show()
	end
end

function CatalogWindow.show(self: any)
	self._hydrateCatPages()
	self.window:show()
	self._syncScrollThumbAndBridge()
	if self._activeTab == "Spaces" then
		self:_refreshSpacesPreview()
	elseif self._activeTab == "Plasto" then
		self:_refreshPlastoPreview()
	elseif self._activeTab == "Trophies" then
		self:_refreshTrophyPreview()
	end
end

function CatalogWindow.hide(self: any)
	self.window:hide()
end

function CatalogWindow.destroy(self: any)
	self.window:destroy()
end

return CatalogWindow
