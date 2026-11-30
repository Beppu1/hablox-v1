--!strict
--[[
	CatalogWindow.luau
	Authentic 1:1 2005-2007 Habbo Hotel Spiral-Bound Catalogue
	(pixel-exact match to hh_cat_gfx_all.cst & reference images 28-38):
	- Left (325px): Light-gray (#EFEFEF) spiral-bound notebook with real metal spiral coil
	  (`cat_beam`), dotted spiral shadow (`cat_beam_sd`), authentic stacked-paper bottom edge
	  (`cat_page_btm`), and real Sulake section headline banner (`cat_hdr_*`)
	- Right (127px, offset +14px down): Attached steel-blue `#6794A7` tabbed index drawer with
	  dotted titlebar grille, [X] close button only, scrollable classic gray/white index tabs,
	  and seamless `#EFEFEF` active-tab paper bridge (zero seam between active tab & open page!)
	- Dedicated authentic page layouts matching real Habbo Hotel:
	  1. Frontpage: Hero banner + yellow starburst + paint/wallpaper (`cat_fp_pic4`) + gold coins (`cat_fp_coins`)
	  2. Spaces: Independent Wall & Floor `< Pattern >` + `< Colour >` steppers across ALL authentic
	     Habbo wall patterns (19 patterns, 140+ colours) & floor patterns (6 patterns, 64 colours),
	     real 34x34 patterned swatches, live isometric room preview, and instant room application
	  3. Plasto (Plastic): 6-shape icon selector + 12-swatch bevelled colour picker covering all 18 Plasto items
	  4. Trophies: `<` `>` trophy model carousel + Gold/Silver/Bronze ribbon medal seals + permanent
	     engraved inscription TextBox with today's date & player signature + Buy button
	  5. Standard Lines & Rares: Fixed 3x5 (15-slot) `cat_slot` grid with `< page X/Y >` circular
	     pagination arrows (when >15 items), authentic line teaser illustration before selection
	     (with Club Shop HC starburst), and clean frameless 1:1 furni preview + wrapped Name +
	     Description + single `cat_price_box` with price on left & crisp white [Buy] button on right!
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
	_spacesPreviewLbl: TextLabel,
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

-- Exact classic 2005-2007 Habbo Catalogue tab order (all 18 pages, 100% of 188 items reachable!)
local TABS = {
	"Frontpage",
	"Spaces",
	"Rares",
	"Habbo Club",
	"Sports",
	"Rollers",
	"Plasto",
	"Lodge",
	"Iced",
	"Area",
	"Mode",
	"Candy",
	"Rugs",
	"Bathroom",
	"Asian",
	"Plants",
	"Deco",
	"Trophies",
}

local TAB_LABELS: { [string]: string } = {
	Frontpage = "Frontpage",
	Spaces = "Spaces",
	Rares = "Rares",
	["Habbo Club"] = "Habbo Club",
	Sports = "Sports",
	Rollers = "Rollers",
	Plasto = "Plasto",
	Lodge = "Lodge",
	Iced = "Iced",
	Area = "Area",
	Mode = "Mode",
	Candy = "Candy",
	Rugs = "Rugs",
	Bathroom = "Bathroom",
	Asian = "Asian",
	Plants = "Plants",
	Deco = "Accessories",
	Trophies = "Trophies",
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
	Bathroom = "cat_hdr_bath",
	Asian = "cat_hdr_asian",
	Rugs = "cat_hdr_rugs",
	Plants = "cat_hdr_plants",
	Deco = "cat_hdr_extra",
	Trophies = "cat_hdr_trophies",
	Sports = "cat_hdr_sports",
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
	Bathroom = "cat_teaser_bath",
	Asian = "cat_teaser_asian",
	Rugs = "cat_teaser_rugs",
	Plants = "cat_teaser_plants",
	Deco = "cat_teaser_extra",
	Trophies = "cat_teaser_trophies",
	Sports = "cat_teaser_sports",
	Rollers = "cat_teaser_tele_phone",
}

-- Concise authentic Habbo descriptions calibrated to always fit cleanly in 2-3 lines (zero clipping!)
local TAB_INTROS: { [string]: string } = {
	["Habbo Club"] = "Welcome to the Habbo Club Shop! Exclusive VIP classics including the Club Sofa, Majestic Chair and Mocchamaster.",
	Rares = "Ultra-rare classic Habbo collectibles — Thrones, Dragon Lamps, Parasols, Pillows, Bird Baths & Snow Globes!",
	Mode = "Introducing the Mode Collection... Steely grey functionality combined with sleek designer upholstery.",
	Area = "Introducing the Area Collection... Warm natural timber and cozy cushions for relaxed living-room style.",
	Iced = "Cool, crisp and ultra-clean! Build frosty lounges, bars and trade corners with the classic Iced collection.",
	Lodge = "Introducing the Lodge Collection... Do you appreciate the beauty of wood? Great for that ski lodge effect!",
	Candy = "Introducing the Candy Collection... Combining the clean lines of Mode with a softer, brighter style.",
	Plasto = "Introducing The Plastic Collection... Can you feel that 1970s vibe? Add a splash of colour to your room!",
	Bathroom = "Rubber Duckies, Bubble Baths, Bathroom Sinks, Classic Loo Seats and glossy bathroom tiles!",
	Asian = "Bring Far Eastern elegance to your room with the Asian Sofa, Lantern, Bookcase and Oriental Screen.",
	Rugs = "Roll out the style! Soft Polar Bear Rugs, Fluffy Rugs, Lodge Carpets and vibrant woven mats.",
	Plants = "Bring your Habbo room to life with Yuccas, Bonsai Trees, Sunflowers, Cacti and Fruit Trees!",
	Deco = "Is your room missing something? Add the finishing touches that express your true personality.",
	Trophies = "Reward your Habbo friends or yourself with our glittering array of bronze, silver and gold trophies.",
	Sports = "Build your own Habbo stadium! Tracks, Basketball Courts, Stadium Benches, Scoreboards & Hockey Lights.",
	Rollers = "Keep things moving with coloured Habbo Rollers, plus Phonebox, Wardrobe, Port-a-Loo & Sci-Fi Teleports!",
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
local HEADER_GREY = Color3.fromRGB(194, 194, 194)

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function formatCredits(price: number): string
	if price == 1 then
		return "1 Credit"
	end
	return string.format("%d Credits", price)
end

-- Crisp 1:1 authentic Habbo white rounded [Buy] pill button (child Frame keeps true 1px black UIStroke!)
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
	btn.Size = UDim2.fromOffset(width, 20)
	btn.Position = pos
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn:SetAttribute("ZOffset", zOff)
	btn.Parent = parent

	local bg = Instance.new("Frame")
	bg.Name = "BtnBg"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	bg.BorderSizePixel = 0
	bg:SetAttribute("ZOffset", zOff)
	bg.Parent = btn

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = bg

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 0, 0)
	stroke.Thickness = 1
	stroke.Parent = bg

	local bevel = Instance.new("Frame")
	bevel.Name = "Bevel"
	bevel.Size = UDim2.new(1, -4, 0, 1)
	bevel.Position = UDim2.new(0, 2, 1, -2)
	bevel.BackgroundColor3 = Color3.fromRGB(198, 198, 198)
	bevel.BorderSizePixel = 0
	bevel:SetAttribute("ZOffset", zOff + 1)
	bevel.Parent = bg

	local lbl = ClassicTheme.createLabel(
		btn,
		"Label",
		"Buy",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, -1),
		11,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	lbl:SetAttribute("ZOffset", zOff + 2)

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

-- Crisp 1:1 native pixel scale full-size furni preview (capped at 1.0x so pixel art NEVER blurs!)
local function applyFurniSprite(img: ImageLabel, defId: string, boxW: number, boxH: number)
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
		local scale = math.min((boxW - 4) / math.max(1, rect.w), (boxH - 4) / math.max(1, rect.h), 1.0)
		local sw = math.max(14, math.round(rect.w * scale))
		local sh = math.max(14, math.round(rect.h * scale))
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.Size = UDim2.fromOffset(sw, sh)
		img.Position = UDim2.fromOffset(math.floor((boxW - sw) * 0.5), math.floor((boxH - sh) * 0.5))
		img.Visible = true
	else
		img.Visible = false
	end
end

-- Exact 1:1 native hh_furni_small.cst icon for Catalogue 38x38 grid slots & Plasto shape selector
local function applyFurniThumb(img: ImageLabel, defId: string, boxW: number, boxH: number)
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	local rect = RealV7SpriteCache.applySprite(img, "furni_small", defId .. "_small")
	if rect ~= nil then
		local sw = rect.w
		local sh = rect.h
		img.Size = UDim2.fromOffset(sw, sh)
		img.Position = UDim2.fromOffset(math.floor((boxW - sw) * 0.5), math.floor((boxH - sh) * 0.5))
		img.Visible = true
		return
	end
	applyFurniSprite(img, defId, boxW, boxH)
end

-- Keep the 2px active-tab paper bridge seamlessly aligned over the page border (1:1 image-38.png!)
local function syncActiveTabBridge(self: CatalogState)
	local activeBtn = self._tabButtons[self._activeTab]
	if activeBtn == nil then
		self._activeTabBridge.Visible = false
		return
	end
	local cp = self._tabsWrap.CanvasPosition
	local scrollY = if cp ~= nil then cp.Y else 0
	local relY = activeBtn.Position.Y.Offset - scrollY
	local visible = relY >= 0 and (relY + 20) <= self._tabsWrap.Size.Y.Offset
	self._activeTabBridge.Visible = visible
	if visible then
		-- drawer y=14, tabsWrap y=26 -> absolute y = 41 + relY
		self._activeTabBridge.Position = UDim2.fromOffset(324, 41 + relY)
	end
end

-- =========================================================================
-- SPACES VIRTUAL ROOM REFRESH (1:1 image-29.png + ALL Habbo Wall & Floor Patterns/Colours!)
-- =========================================================================
local function getActiveSpacesWall(self: CatalogState): (RoomStyles.SpacesWallPatternGroup, RoomStyles.SpacesColorEntry)
	local pat = RoomStyles.WallPatterns[self._wallPatIdx] or RoomStyles.WallPatterns[1]
	self._wallColIdx = math.clamp(self._wallColIdx, 1, #pat.colors)
	return pat, pat.colors[self._wallColIdx]
end

local function getActiveSpacesFloor(self: CatalogState): (RoomStyles.SpacesFloorPatternGroup, RoomStyles.SpacesColorEntry)
	local pat = RoomStyles.FloorPatterns[self._floorPatIdx] or RoomStyles.FloorPatterns[1]
	self._floorColIdx = math.clamp(self._floorColIdx, 1, #pat.colors)
	return pat, pat.colors[self._floorColIdx]
end

local function refreshSpacesPreview(self: CatalogState)
	local wPat, wCol = getActiveSpacesWall(self)
	local fPat, fCol = getActiveSpacesFloor(self)

	local wpPal = RoomStyles.getWallPalette(wCol.styleId)
	local fs = RoomStyles.getFloorStyle(fCol.styleId)

	-- Patterned 34x34 swatches tinted with exact selected Sulake RGB
	local wallSwatchKey = if wPat.previewKind == "damask"
		then "cat_sp_wall0_pat"
		elseif wPat.previewKind == "plaid" then "cat_sp_wall3_pat"
		else "cat_sp_wall1_pat"
	RealV7SpriteCache.applySprite(self._wallSwatchImg, "cat_pages", wallSwatchKey, rgb(wpPal.rightRGB))

	local floorSwatchKey = if fPat.previewKind == "carpet"
		then "cat_sp_floor1_pat"
		elseif fPat.previewKind == "wood" then "cat_sp_floor2_pat"
		else "cat_sp_floor0_pat"
	RealV7SpriteCache.applySprite(self._floorSwatchImg, "cat_pages", floorSwatchKey, rgb(fs.topRGB))

	-- Live isometric virtual room walls (exact -16 left-wall shading + pattern!) & floor
	local wallLeftKey = if wPat.previewKind == "damask"
		then "cat_sp_wall0_l"
		elseif wPat.previewKind == "plaid" then "cat_sp_wall3_l"
		else "cat_sp_wall_l"
	local wallRightKey = if wPat.previewKind == "damask"
		then "cat_sp_wall0_r"
		elseif wPat.previewKind == "plaid" then "cat_sp_wall3_r"
		else "cat_sp_wall_r"

	RealV7SpriteCache.applySprite(self._roomWallL, "cat_pages", wallLeftKey, rgb(wpPal.leftRGB))
	RealV7SpriteCache.applySprite(self._roomWallR, "cat_pages", wallRightKey, rgb(wpPal.rightRGB))

	local floorSpr = if fPat.previewKind == "carpet"
		then "cat_sp_floor_carpet"
		elseif fPat.previewKind == "wood" then "cat_sp_floor_wood"
		else "cat_sp_floor_tile"
	RealV7SpriteCache.applySprite(self._roomFloor, "cat_pages", floorSpr, rgb(fs.topRGB))

	self._wallInfoLbl.Text = string.format("%s: %s (%d/%d)", wPat.name, wCol.colorName, self._wallColIdx, #wPat.colors)
	self._floorInfoLbl.Text = string.format("%s: %s (%d/%d)", fPat.name, fCol.colorName, self._floorColIdx, #fPat.colors)
	self._spacesPreviewLbl.Text = string.format("Wall: %s %s\nFloor: %s %s", wPat.name, wCol.colorName, fPat.name, fCol.colorName)
end

-- =========================================================================
-- PLASTO SHAPE + COLOUR PICKER REFRESH (image-35.png)
-- =========================================================================
local function getActivePlastoDefId(self: CatalogState): string
	local shape = PLASTO_SHAPES[self._plastoShapeIdx] or PLASTO_SHAPES[1]
	return shape.variants[self._plastoColorId] or shape.variants[shape.defaultColor] or shape.iconDefId
end

local function refreshPlastoView(self: CatalogState)
	local shape = PLASTO_SHAPES[self._plastoShapeIdx] or PLASTO_SHAPES[1]
	if shape.variants[self._plastoColorId] == nil then
		self._plastoColorId = shape.defaultColor
	end

	for idx, bg in self._plastoShapeBgs do
		local sel = (idx == self._plastoShapeIdx)
		bg.BackgroundTransparency = if sel then 0 else 1
		local st = self._plastoShapeStrokes[idx]
		if st ~= nil then
			st.Transparency = if sel then 0 else 1
		end
	end

	for _, colSpec in PLASTO_COLORS do
		local entry = self._plastoColorBtns[colSpec.id]
		if entry ~= nil then
			local available = (shape.variants[colSpec.id] ~= nil)
			local isSel = available and (colSpec.id == self._plastoColorId)
			entry.img.ImageTransparency = if available then 0 else 0.72
			entry.ring.Visible = isSel
		end
	end

	local defId = getActivePlastoDefId(self)
	local def = FurniCatalog.get(defId)
	if def ~= nil then
		applyFurniSprite(self._plastoPreviewImg, def.defId, 150, 122)
		self._plastoNameLbl.Text = def.name
		self._plastoDescLbl.Text = def.description
		self._plastoPriceLbl.Text = formatCredits(def.priceCredits or 3)
	end
end

-- =========================================================================
-- TROPHIES ENGRAVING BUILDER REFRESH (image-36.png & ctlg_trophies.window)
-- =========================================================================
local function getActiveTrophyDefId(self: CatalogState): string
	local spec = TROPHY_MODELS[self._trophyModelIdx] or TROPHY_MODELS[1]
	if spec.hasMetals then
		if self._trophyMetal == "silver" and spec.silverDefId ~= nil then
			return spec.silverDefId
		elseif self._trophyMetal == "bronze" and spec.bronzeDefId ~= nil then
			return spec.bronzeDefId
		end
	end
	return spec.goldDefId
end

local function refreshTrophiesView(self: CatalogState)
	local spec = TROPHY_MODELS[self._trophyModelIdx] or TROPHY_MODELS[1]
	local defId = getActiveTrophyDefId(self)
	local def = FurniCatalog.get(defId)
	if def ~= nil then
		applyFurniSprite(self._trophyPreviewImg, def.defId, 74, 86)
		self._trophyModelLbl.Text = def.name
		self._trophyPriceLbl.Text = formatCredits(def.priceCredits or 12)
	end
	for metalKey, ring in self._trophySealRings do
		ring.Visible = (spec.hasMetals and metalKey == self._trophyMetal) or (not spec.hasMetals and metalKey == "gold")
	end
end

-- =========================================================================
-- STANDARD PRODUCT GRID + TEASER / FRAMELESS PREVIEW (images 30, 32, 33, 34, 37)
-- =========================================================================
local function refreshSelectedProduct(self: CatalogState)
	for idx, slot in self._gridSlots do
		local slotDefId = self._slotDefIds[idx]
		local isSel = (slotDefId ~= nil and slotDefId == self._selectedDefId)
		RealV7SpriteCache.applySprite(slot.bg, "ui_chrome", if isSel then "cat_slot_sel" else "cat_slot")
	end

	local defId = self._selectedDefId
	local def = if defId ~= nil then FurniCatalog.get(defId) else nil
	if def == nil then
		self._previewBox.Visible = false
		self._teaserWrap.Visible = true
		local teaserKey = TAB_TEASERS[self._activeTab]
		local rect = if teaserKey ~= nil then RealV7SpriteCache.applySprite(self._teaserImg, "ui_chrome", teaserKey) else nil
		if rect ~= nil then
			local maxH = if self._activeTab == "Habbo Club" then 148 else 168
			local topOffset = if self._activeTab == "Habbo Club" then 56 else 22
			local scale = math.min(156 / math.max(1, rect.w), maxH / math.max(1, rect.h), 1.0)
			local tw = math.round(rect.w * scale)
			local th = math.round(rect.h * scale)
			self._teaserImg.ResampleMode = Enum.ResamplerMode.Pixelated
			self._teaserImg.Size = UDim2.fromOffset(tw, th)
			self._teaserImg.Position = UDim2.fromOffset(math.floor((164 - tw) * 0.5), topOffset + math.floor((maxH - th) * 0.5))
			self._teaserImg.Visible = true
		else
			self._teaserImg.Visible = false
		end
		-- Club Shop shows the iconic yellow "For Habbo Club members only!" starburst above Frank (image-30.png!)
		self._teaserStarburst.Visible = (self._activeTab == "Habbo Club")
		self._teaserHint.Visible = true
		return
	end

	-- Selected item view: 1:1 with image-37.png (frameless 1:1 furni -> Name -> Description -> single cat_price_box with price left & [Buy] right!)
	self._teaserWrap.Visible = false
	self._previewBox.Visible = true

	applyFurniSprite(self._previewImg, def.defId, 160, 148)
	self._previewName.Text = def.name
	self._previewDesc.Text = def.description
	self._priceLabel.Text = formatCredits(def.priceCredits or 0)
	self._buyBtn.Visible = true
end

local function renderFurniPage(self: CatalogState)
	local items = FurniCatalog.getByCategory(self._activeTab)
	local totalPages = math.max(1, math.ceil(#items / ITEMS_PER_PAGE))
	self._activePage = math.clamp(self._activePage, 1, totalPages)

	table.clear(self._slotDefIds)
	local startIdx = (self._activePage - 1) * ITEMS_PER_PAGE

	for slotIdx = 1, ITEMS_PER_PAGE do
		local slot = self._gridSlots[slotIdx]
		local def = items[startIdx + slotIdx]
		if def ~= nil then
			slot.btn.Name = "Slot_" .. def.defId
			slot.btn.Active = true
			self._slotDefIds[slotIdx] = def.defId
			applyFurniThumb(slot.thumb, def.defId, 38, 38)
		else
			slot.btn.Name = "EmptySlot_" .. tostring(slotIdx)
			slot.btn.Active = false
			slot.thumb.Visible = false
		end
	end

	-- Circular pagination arrows (`< page 1/2 >`): ONLY shown when category has > 15 items (exact match to images 30, 32, 33, 34, 37!)
	local multiPage = totalPages > 1
	self._pageNavWrap.Visible = multiPage
	if multiPage then
		self._pageLabel.Text = string.format("page\n%d/%d", self._activePage, totalPages)
		self._pagePrevBtn.ImageTransparency = if self._activePage > 1 then 0 else 0.55
		self._pageNextBtn.ImageTransparency = if self._activePage < totalPages then 0 else 0.55
	end

	refreshSelectedProduct(self)
end

local function renderTab(self: CatalogState)
	-- Authentic Habbo attached right-hand drawer tabs: #D9D9D9 idle, #EFEFEF active seamlessly merging with page (image-38.png!)
	for tabName, btn in self._tabButtons do
		local active = (tabName == self._activeTab)
		btn.BackgroundColor3 = if active then PAPER_BG else TAB_IDLE_BG
		btn.TextColor3 = Color3.fromRGB(0, 0, 0)
	end
	syncActiveTabBridge(self)

	local isFront = (self._activeTab == "Frontpage")
	local isSpaces = (self._activeTab == "Spaces")
	local isPlasto = (self._activeTab == "Plasto")
	local isTrophies = (self._activeTab == "Trophies")
	local isStandard = not isFront and not isSpaces and not isPlasto and not isTrophies

	self._frontpageArea.Visible = isFront
	self._spacesArea.Visible = isSpaces
	self._plastoArea.Visible = isPlasto
	self._trophiesArea.Visible = isTrophies
	self._furniArea.Visible = isStandard
	self._headlineImg.Visible = not isFront

	if isFront then
		return
	end

	-- Real Sulake category headline banner at top of notebook page
	local hdrKey = TAB_HEADLINES[self._activeTab] or "cat_hdr_plasto"
	local hdrRect = RealV7SpriteCache.applySprite(self._headlineImg, "ui_chrome", hdrKey)
	if hdrRect ~= nil then
		local scale = math.min(296 / math.max(1, hdrRect.w), 58 / math.max(1, hdrRect.h), 1.0)
		local rw = math.round(hdrRect.w * scale)
		local rh = math.round(hdrRect.h * scale)
		self._headlineImg.ResampleMode = Enum.ResamplerMode.Pixelated
		self._headlineImg.Size = UDim2.fromOffset(rw, rh)
		self._headlineImg.Position = UDim2.fromOffset(14 + math.floor((296 - rw) * 0.5), 31 + math.floor((58 - rh) * 0.5))
		self._headlineImg.Visible = true
	else
		self._headlineImg.Visible = false
	end

	if isSpaces then
		refreshSpacesPreview(self)
		return
	elseif isPlasto then
		refreshPlastoView(self)
		return
	elseif isTrophies then
		refreshTrophiesView(self)
		return
	end

	self._lineIntroLabel.Text = TAB_INTROS[self._activeTab] or "Click on the item you want for more information."
	self._activePage = 1
	self._selectedDefId = nil
	renderFurniPage(self)
end

function CatalogWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: CatalogCallbacks): CatalogWindowInstance
	-- Exact `habbo_catalogue.window` silhouette: 452 x 454
	local win = wm:createCustomWindow("catalog", 452, 454, 128, 30)
	local body = win.body

	-- =========================================================================
	-- RIGHT ATTACHED STEEL-BLUE TAB DRAWER (x=324..451, y=14..436, exact match to image-38.png!)
	-- =========================================================================
	local drawerShadow = Instance.new("Frame")
	drawerShadow.Size = UDim2.fromOffset(127, 422)
	drawerShadow.Position = UDim2.fromOffset(328, 18)
	drawerShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	drawerShadow.BackgroundTransparency = 0.72
	drawerShadow.BorderSizePixel = 0
	drawerShadow:SetAttribute("ZOffset", 0)
	drawerShadow.Parent = body

	local drawer = Instance.new("Frame")
	drawer.Name = "TabDrawer"
	drawer.Size = UDim2.fromOffset(127, 422)
	drawer.Position = UDim2.fromOffset(324, 14)
	drawer.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	drawer.BorderSizePixel = 0
	drawer:SetAttribute("ZOffset", 2)
	drawer.Parent = body

	local drawerCorner = Instance.new("UICorner")
	drawerCorner.CornerRadius = UDim.new(0, 8)
	drawerCorner.Parent = drawer

	local drawerStroke = Instance.new("UIStroke")
	drawerStroke.Color = Color3.fromRGB(0, 0, 0)
	drawerStroke.Thickness = 1
	drawerStroke.Parent = drawer

	-- Top dotted steel-blue drag bar with ONLY the [X] close button (no cluttering title pill!)
	local drawerDrag = Instance.new("Frame")
	drawerDrag.Name = "DrawerTitleBar"
	drawerDrag.Size = UDim2.new(1, -2, 0, 22)
	drawerDrag.Position = UDim2.fromOffset(1, 2)
	drawerDrag.BackgroundTransparency = 1
	drawerDrag.Active = true
	drawerDrag:SetAttribute("ZOffset", 3)
	drawerDrag.Parent = drawer
	win:attachDragHandle(drawerDrag)

	local gM = Instance.new("ImageLabel")
	gM.Size = UDim2.fromOffset(105, 17)
	gM.Position = UDim2.fromOffset(1, 2)
	gM.BackgroundTransparency = 1
	gM:SetAttribute("ZOffset", 3)
	local catTile = RealV7SpriteCache.getRect("ui_chrome", "grid_tm_tile")
	if catTile ~= nil then
		RealV7SpriteCache.applyAtlasRect(gM, "ui_chrome", catTile.x, catTile.y, 105, 17)
	else
		RealV7SpriteCache.applySprite(gM, "ui_chrome", "grid_tm")
	end
	gM.Parent = drawerDrag

	local gR = Instance.new("ImageLabel")
	gR.Size = UDim2.fromOffset(17, 17)
	gR.Position = UDim2.fromOffset(106, 2)
	gR.BackgroundTransparency = 1
	gR:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gR, "ui_chrome", "grid_tr")
	gR.Parent = drawerDrag

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.Text = ""
	closeBtn.Size = UDim2.fromOffset(15, 15)
	closeBtn.Position = UDim2.new(1, -19, 0, 3)
	closeBtn.BackgroundTransparency = 1
	closeBtn.BorderSizePixel = 0
	closeBtn:SetAttribute("ZOffset", 6)
	closeBtn.Parent = drawerDrag

	local closeImg = Instance.new("ImageLabel")
	closeImg.Size = UDim2.fromOffset(13, 13)
	closeImg.Position = UDim2.fromOffset(1, 1)
	closeImg.BackgroundTransparency = 1
	closeImg:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "btn_close_up")
	closeImg.Parent = closeBtn
	closeBtn.MouseButton1Click:Connect(function()
		win:hide()
	end)

	-- Scrollable classic gray/white right-hand index tabs (104px clean text lane + 14px classic scrollbar, zero clipping!)
	local tabsWrap = Instance.new("ScrollingFrame")
	tabsWrap.Name = "IndexTabs"
	tabsWrap.Size = UDim2.fromOffset(120, 386)
	tabsWrap.Position = UDim2.fromOffset(1, 26)
	tabsWrap.BackgroundColor3 = TAB_IDLE_BG
	tabsWrap.BorderSizePixel = 1
	tabsWrap.BorderColor3 = Color3.fromRGB(0, 0, 0)
	tabsWrap.ScrollBarThickness = 14
	tabsWrap.ScrollBarImageColor3 = Color3.fromRGB(148, 148, 148)
	tabsWrap.CanvasPosition = Vector2.new(0, 0)
	tabsWrap.CanvasSize = UDim2.fromOffset(0, #TABS * 21 + 1)
	tabsWrap:SetAttribute("ZOffset", 4)
	tabsWrap.Parent = drawer

	local tabButtons: { [string]: TextButton } = {}
	for idx, tabName in TABS do
		local tb = Instance.new("TextButton")
		tb.Name = "Tab_" .. tabName
		tb.Text = (TAB_LABELS[tabName] or tabName)
		tb.Size = UDim2.fromOffset(105, 20)
		tb.Position = UDim2.fromOffset(0, (idx - 1) * 21)
		tb.BackgroundColor3 = TAB_IDLE_BG
		tb.BorderSizePixel = 0
		tb.Font = ClassicTheme.FontBold
		tb.TextSize = 11
		tb.TextColor3 = Color3.fromRGB(0, 0, 0)
		tb.TextXAlignment = Enum.TextXAlignment.Left
		tb.TextTruncate = Enum.TextTruncate.AtEnd
		tb.AutoButtonColor = false
		tb:SetAttribute("ZOffset", 6)
		tb.Parent = tabsWrap

		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0, 6)
		pad.PaddingRight = UDim.new(0, 3)
		pad.Parent = tb

		local div = Instance.new("Frame")
		div.Size = UDim2.new(1, 0, 0, 1)
		div.Position = UDim2.new(0, 0, 1, 0)
		div.BackgroundColor3 = Color3.fromRGB(134, 134, 134)
		div.BorderSizePixel = 0
		div:SetAttribute("ZOffset", 6)
		div.Parent = tb

		tabButtons[tabName] = tb
	end

	-- =========================================================================
	-- LEFT PANEL: SPIRAL-BOUND NOTEBOOK PAGE (`x=0..325, y=7..447`, #EFEFEF paper)
	-- =========================================================================
	local pageShadow = Instance.new("Frame")
	pageShadow.Size = UDim2.fromOffset(325, 441)
	pageShadow.Position = UDim2.fromOffset(4, 11)
	pageShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	pageShadow.BackgroundTransparency = 0.72
	pageShadow.BorderSizePixel = 0
	pageShadow:SetAttribute("ZOffset", 0)
	pageShadow.Parent = body

	local page = Instance.new("Frame")
	page.Name = "SpiralNotebookPage"
	page.Size = UDim2.fromOffset(325, 437)
	page.Position = UDim2.fromOffset(0, 7)
	page.BackgroundColor3 = PAPER_BG
	page.BorderSizePixel = 1
	page.BorderColor3 = Color3.fromRGB(0, 0, 0)
	page:SetAttribute("ZOffset", 3)
	page.Parent = body

	-- Authentic Sulake stacked-paper bottom edge (`cat_page_btm`, 325x5, exact match to image-38.png!)
	local pageBottomImg = Instance.new("ImageLabel")
	pageBottomImg.Name = "PageBottomStack"
	pageBottomImg.Size = UDim2.fromOffset(325, 5)
	pageBottomImg.Position = UDim2.fromOffset(0, 443)
	pageBottomImg.BackgroundColor3 = Color3.fromRGB(168, 168, 168)
	pageBottomImg.BackgroundTransparency = 1
	pageBottomImg.ResampleMode = Enum.ResamplerMode.Pixelated
	pageBottomImg:SetAttribute("ZOffset", 4)
	pageBottomImg.Parent = body

	-- Seamless 2px `#EFEFEF` bridge over the vertical seam at the active tab (1:1 image-38.png!)
	local activeTabBridge = Instance.new("Frame")
	activeTabBridge.Name = "ActiveTabBridge"
	activeTabBridge.Size = UDim2.fromOffset(3, 20)
	activeTabBridge.Position = UDim2.fromOffset(324, 41)
	activeTabBridge.BackgroundColor3 = PAPER_BG
	activeTabBridge.BorderSizePixel = 0
	activeTabBridge:SetAttribute("ZOffset", 10)
	activeTabBridge.Parent = body

	-- REAL METAL SPIRAL WIRE BINDING (`cat_beam`, 309x29 at x=8, y=0 — draggable!)
	local spiralDrag = Instance.new("Frame")
	spiralDrag.Name = "SpiralDrag"
	spiralDrag.Size = UDim2.fromOffset(309, 29)
	spiralDrag.Position = UDim2.fromOffset(8, 0)
	spiralDrag.BackgroundTransparency = 1
	spiralDrag.Active = true
	spiralDrag:SetAttribute("ZOffset", 8)
	spiralDrag.Parent = body
	win:attachDragHandle(spiralDrag)

	local spiralImg = Instance.new("ImageLabel")
	spiralImg.Name = "SpiralBinding"
	spiralImg.Size = UDim2.fromOffset(309, 29)
	spiralImg.Position = UDim2.fromOffset(0, 0)
	spiralImg.BackgroundTransparency = 1
	spiralImg.ResampleMode = Enum.ResamplerMode.Pixelated
	spiralImg:SetAttribute("ZOffset", 9)
	RealV7SpriteCache.applySprite(spiralImg, "ui_chrome", "cat_beam")
	spiralImg.Parent = spiralDrag

	local spiralSd = Instance.new("ImageLabel")
	spiralSd.Name = "SpiralShadow"
	spiralSd.Size = UDim2.fromOffset(309, 6)
	spiralSd.Position = UDim2.fromOffset(8, 22)
	spiralSd.BackgroundTransparency = 1
	spiralSd.ImageTransparency = 0.25
	spiralSd.ResampleMode = Enum.ResamplerMode.Pixelated
	spiralSd:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(spiralSd, "ui_chrome", "cat_beam_sd")
	spiralSd.Parent = page

	-- Real Sulake Category Headline Banner
	local headlineImg = Instance.new("ImageLabel")
	headlineImg.Name = "HeadlineArt"
	headlineImg.Size = UDim2.fromOffset(296, 58)
	headlineImg.Position = UDim2.fromOffset(14, 31)
	headlineImg.BackgroundTransparency = 1
	headlineImg.ResampleMode = Enum.ResamplerMode.Pixelated
	headlineImg:SetAttribute("ZOffset", 5)
	headlineImg.Parent = page

	-- =========================================================================
	-- 1. FRONTPAGE (1:1 match to image-38.png & image-28.png!)
	-- =========================================================================
	local frontpageArea = Instance.new("Frame")
	frontpageArea.Name = "FrontpageArea"
	frontpageArea.Size = UDim2.fromOffset(305, 402)
	frontpageArea.Position = UDim2.fromOffset(10, 30)
	frontpageArea.BackgroundTransparency = 1
	frontpageArea:SetAttribute("ZOffset", 5)
	frontpageArea.Parent = page

	local fpHero = Instance.new("ImageLabel")
	fpHero.Name = "FrontpageHero"
	fpHero.Size = UDim2.fromOffset(292, 147)
	fpHero.Position = UDim2.fromOffset(6, 4)
	fpHero.BackgroundTransparency = 1
	fpHero.ResampleMode = Enum.ResamplerMode.Pixelated
	fpHero:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(fpHero, "ui_chrome", "cat_hdr_frontpage")
	fpHero.Parent = frontpageArea

	local starburst = Instance.new("ImageLabel")
	starburst.Name = "FunkyStarburst"
	starburst.Size = UDim2.fromOffset(135, 61)
	starburst.Position = UDim2.fromOffset(158, 106)
	starburst.BackgroundTransparency = 1
	starburst.ResampleMode = Enum.ResamplerMode.Pixelated
	starburst:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(starburst, "ui_chrome", "cat_starburst")
	starburst.Parent = frontpageArea

	local starTxt = ClassicTheme.createLabel(
		starburst,
		"StarText",
		"Home sweet\nhome!",
		UDim2.fromOffset(112, 34),
		UDim2.fromOffset(12, 14),
		10,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	starTxt.TextWrapped = true
	starTxt:SetAttribute("ZOffset", 8)

	-- Paint bucket + yellow wallpaper roll (`cat_fp_pic4`, 74x52) on middle-left (image-38.png!)
	local fpPicPaint = Instance.new("ImageLabel")
	fpPicPaint.Name = "FrontpagePaint"
	fpPicPaint.Size = UDim2.fromOffset(74, 52)
	fpPicPaint.Position = UDim2.fromOffset(16, 202)
	fpPicPaint.BackgroundTransparency = 1
	fpPicPaint.ResampleMode = Enum.ResamplerMode.Pixelated
	fpPicPaint:SetAttribute("ZOffset", 6)
	RealV7SpriteCache.applySprite(fpPicPaint, "ui_chrome", "cat_fp_pic4")
	fpPicPaint.Parent = frontpageArea

	local fpBody1 = ClassicTheme.createLabel(
		frontpageArea,
		"FpBody1",
		"Welcome to the Hotel Catalogue. It's packed full of fab things for your room - there's something for everyone! Browse the ranges by clicking the tabs on the right.\n\nSome ranges are seasonal, so check back regularly for new items.",
		UDim2.fromOffset(194, 118),
		UDim2.fromOffset(102, 174),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	fpBody1.TextWrapped = true
	fpBody1:SetAttribute("ZOffset", 6)

	local fpBody2 = ClassicTheme.createLabel(
		frontpageArea,
		"FpBody2",
		"How do I buy stuff? You'll need Habbo Credits to buy things from the Catalogue - check your Habbo Purse for more info.",
		UDim2.fromOffset(168, 82),
		UDim2.fromOffset(12, 302),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	fpBody2.TextWrapped = true
	fpBody2:SetAttribute("ZOffset", 6)

	-- Pile of golden Habbo coins (`cat_fp_coins`, 93x59) at bottom-right (image-38.png!)
	-- Hydrated lazily on first Catalogue open so boot EditableImage count stays strictly 7!
	local fpCoins = Instance.new("ImageLabel")
	fpCoins.Name = "FrontpageCoins"
	fpCoins.Size = UDim2.fromOffset(93, 59)
	fpCoins.Position = UDim2.fromOffset(194, 314)
	fpCoins.BackgroundTransparency = 1
	fpCoins.ResampleMode = Enum.ResamplerMode.Pixelated
	fpCoins:SetAttribute("ZOffset", 6)
	fpCoins.Parent = frontpageArea

	-- =========================================================================
	-- 2. SPACES VIRTUAL ROOM PREVIEWER (1:1 image-29.png + ALL 19 Wall & 6 Floor Patterns!)
	-- =========================================================================
	local spacesArea = Instance.new("Frame")
	spacesArea.Name = "SpacesArea"
	spacesArea.Size = UDim2.fromOffset(305, 342)
	spacesArea.Position = UDim2.fromOffset(10, 92)
	spacesArea.BackgroundTransparency = 1
	spacesArea.Visible = false
	spacesArea:SetAttribute("ZOffset", 5)
	spacesArea.Parent = page

	local spIntro = ClassicTheme.createLabel(
		spacesArea,
		"SpacesIntro",
		"Are your walls looking a little grey? A splash of colour on the walls and a nice floor can make all the difference. Use our virtual room below to test out combinations before you buy.",
		UDim2.fromOffset(298, 56),
		UDim2.fromOffset(4, 2),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	spIntro.TextWrapped = true
	spIntro:SetAttribute("ZOffset", 5)

	local spBox = Instance.new("Frame")
	spBox.Name = "SpacesBox"
	spBox.Size = UDim2.fromOffset(298, 256)
	spBox.Position = UDim2.fromOffset(4, 68)
	spBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	spBox.BorderSizePixel = 0
	spBox:SetAttribute("ZOffset", 5)
	spBox.Parent = spacesArea

	local spCorner = Instance.new("UICorner")
	spCorner.CornerRadius = UDim.new(0, 8)
	spCorner.Parent = spBox

	local spStroke = Instance.new("UIStroke")
	spStroke.Color = Color3.fromRGB(0, 0, 0)
	spStroke.Thickness = 1
	spStroke.Parent = spBox

	-- Top gray bar: Wall | Preview
	local spTopBar = Instance.new("Frame")
	spTopBar.Size = UDim2.new(1, 0, 0, 20)
	spTopBar.BackgroundColor3 = HEADER_GREY
	spTopBar.BorderSizePixel = 0
	spTopBar:SetAttribute("ZOffset", 6)
	spTopBar.Parent = spBox
	local spTopCorner = Instance.new("UICorner")
	spTopCorner.CornerRadius = UDim.new(0, 7)
	spTopCorner.Parent = spTopBar

	local spTopLine = Instance.new("Frame")
	spTopLine.Size = UDim2.new(1, 0, 0, 1)
	spTopLine.Position = UDim2.fromOffset(0, 20)
	spTopLine.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	spTopLine.BorderSizePixel = 0
	spTopLine:SetAttribute("ZOffset", 7)
	spTopLine.Parent = spBox

	local spVertDiv = Instance.new("Frame")
	spVertDiv.Size = UDim2.new(0, 1, 1, 0)
	spVertDiv.Position = UDim2.fromOffset(146, 0)
	spVertDiv.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	spVertDiv.BorderSizePixel = 0
	spVertDiv:SetAttribute("ZOffset", 7)
	spVertDiv.Parent = spBox

	ClassicTheme.createLabel(spTopBar, "WallHdr", "Wall", UDim2.fromOffset(146, 20), UDim2.fromOffset(0, 0), 11, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center):SetAttribute("ZOffset", 7)
	ClassicTheme.createLabel(spTopBar, "PrevHdr", "Preview", UDim2.fromOffset(152, 20), UDim2.fromOffset(146, 0), 11, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center):SetAttribute("ZOffset", 7)

	-- Wall patterned 34x34 swatch
	local wallSwatchFrame = Instance.new("Frame")
	wallSwatchFrame.Name = "WallSwatch"
	wallSwatchFrame.Size = UDim2.fromOffset(34, 34)
	wallSwatchFrame.Position = UDim2.fromOffset(8, 28)
	wallSwatchFrame.BackgroundColor3 = Color3.fromRGB(220, 220, 220)
	wallSwatchFrame.BorderSizePixel = 1
	wallSwatchFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	wallSwatchFrame:SetAttribute("ZOffset", 7)
	wallSwatchFrame.Parent = spBox

	local wallSwatchImg = Instance.new("ImageLabel")
	wallSwatchImg.Name = "WallSwatchImg"
	wallSwatchImg.Size = UDim2.fromScale(1, 1)
	wallSwatchImg.BackgroundTransparency = 1
	wallSwatchImg.ResampleMode = Enum.ResamplerMode.Pixelated
	wallSwatchImg:SetAttribute("ZOffset", 8)
	wallSwatchImg.Parent = wallSwatchFrame

	local smallArrowBindings: { { img: ImageButton, key: string } } = {}
	local function makeSmallArrowRow(parent: Instance, y: number, prefix: string, label: string, onStep: (delta: number) -> ())
		local prevBtn = Instance.new("ImageButton")
		prevBtn.Name = prefix .. label .. "Prev"
		prevBtn.Size = UDim2.fromOffset(13, 15)
		prevBtn.Position = UDim2.fromOffset(48, y)
		prevBtn.BackgroundTransparency = 1
		prevBtn.ResampleMode = Enum.ResamplerMode.Pixelated
		prevBtn:SetAttribute("ZOffset", 8)
		prevBtn.Parent = parent
		table.insert(smallArrowBindings, { img = prevBtn, key = "cat_sm_prev" })

		local txt = ClassicTheme.createLabel(parent, prefix .. label .. "Lbl", label, UDim2.fromOffset(60, 15), UDim2.fromOffset(63, y), 10, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center)
		txt:SetAttribute("ZOffset", 7)

		local nextBtn = Instance.new("ImageButton")
		nextBtn.Name = prefix .. label .. "Next"
		nextBtn.Size = UDim2.fromOffset(13, 15)
		nextBtn.Position = UDim2.fromOffset(125, y)
		nextBtn.BackgroundTransparency = 1
		nextBtn.ResampleMode = Enum.ResamplerMode.Pixelated
		nextBtn:SetAttribute("ZOffset", 8)
		nextBtn.Parent = parent
		table.insert(smallArrowBindings, { img = nextBtn, key = "cat_sm_next" })

		prevBtn.MouseButton1Click:Connect(function() onStep(-1) end)
		nextBtn.MouseButton1Click:Connect(function() onStep(1) end)
	end

	local wallInfoLbl = ClassicTheme.createLabel(spBox, "WallInfoLbl", "Plain: Classic Plaster (1/18)", UDim2.fromOffset(132, 14), UDim2.fromOffset(8, 70), 9, false, Color3.fromRGB(48, 48, 48))
	wallInfoLbl.TextTruncate = Enum.TextTruncate.AtEnd
	wallInfoLbl:SetAttribute("ZOffset", 7)

	local buyWallBtn = makeCatalogBuyBtn(spBox, "BuyWallBtn", 44, UDim2.fromOffset(8, 92), 8)
	local wallCostLbl = ClassicTheme.createLabel(spBox, "WallCost", "3 Credits", UDim2.fromOffset(80, 18), UDim2.fromOffset(58, 93), 10, false, Color3.fromRGB(0, 0, 0))
	wallCostLbl:SetAttribute("ZOffset", 7)

	-- Floor sub-header bar
	local floorMidBar = Instance.new("Frame")
	floorMidBar.Size = UDim2.fromOffset(146, 20)
	floorMidBar.Position = UDim2.fromOffset(0, 124)
	floorMidBar.BackgroundColor3 = HEADER_GREY
	floorMidBar.BorderSizePixel = 1
	floorMidBar.BorderColor3 = Color3.fromRGB(0, 0, 0)
	floorMidBar:SetAttribute("ZOffset", 6)
	floorMidBar.Parent = spBox
	ClassicTheme.createLabel(floorMidBar, "FloorHdr", "Floor", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), 11, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center):SetAttribute("ZOffset", 7)

	-- Floor patterned 34x34 swatch
	local floorSwatchFrame = Instance.new("Frame")
	floorSwatchFrame.Name = "FloorSwatch"
	floorSwatchFrame.Size = UDim2.fromOffset(34, 34)
	floorSwatchFrame.Position = UDim2.fromOffset(8, 152)
	floorSwatchFrame.BackgroundColor3 = Color3.fromRGB(220, 220, 220)
	floorSwatchFrame.BorderSizePixel = 1
	floorSwatchFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
	floorSwatchFrame:SetAttribute("ZOffset", 7)
	floorSwatchFrame.Parent = spBox

	local floorSwatchImg = Instance.new("ImageLabel")
	floorSwatchImg.Name = "FloorSwatchImg"
	floorSwatchImg.Size = UDim2.fromScale(1, 1)
	floorSwatchImg.BackgroundTransparency = 1
	floorSwatchImg.ResampleMode = Enum.ResamplerMode.Pixelated
	floorSwatchImg:SetAttribute("ZOffset", 8)
	floorSwatchImg.Parent = floorSwatchFrame

	local floorInfoLbl = ClassicTheme.createLabel(spBox, "FloorInfoLbl", "Plain: Classic Olive (1/12)", UDim2.fromOffset(132, 14), UDim2.fromOffset(8, 194), 9, false, Color3.fromRGB(48, 48, 48))
	floorInfoLbl.TextTruncate = Enum.TextTruncate.AtEnd
	floorInfoLbl:SetAttribute("ZOffset", 7)

	local buyFloorBtn = makeCatalogBuyBtn(spBox, "BuyFloorBtn", 44, UDim2.fromOffset(8, 216), 8)
	local floorCostLbl = ClassicTheme.createLabel(spBox, "FloorCost", "2 Credits", UDim2.fromOffset(80, 18), UDim2.fromOffset(58, 217), 10, false, Color3.fromRGB(0, 0, 0))
	floorCostLbl:SetAttribute("ZOffset", 7)

	-- Right live virtual isometric room corner stage (`132x142`, exact match to image-29.png!)
	local roomStage = Instance.new("Frame")
	roomStage.Name = "VirtualRoomPreview"
	roomStage.Size = UDim2.fromOffset(132, 142)
	roomStage.Position = UDim2.fromOffset(156, 36)
	roomStage.BackgroundColor3 = Color3.fromRGB(240, 240, 240)
	roomStage.BorderSizePixel = 1
	roomStage.BorderColor3 = Color3.fromRGB(0, 0, 0)
	roomStage.ClipsDescendants = true
	roomStage:SetAttribute("ZOffset", 6)
	roomStage.Parent = spBox

	local roomWallL = Instance.new("ImageLabel")
	roomWallL.Name = "PreviewWallLeft"
	roomWallL.Size = UDim2.fromOffset(66, 91)
	roomWallL.Position = UDim2.fromOffset(1, 1)
	roomWallL.BackgroundTransparency = 1
	roomWallL.ResampleMode = Enum.ResamplerMode.Pixelated
	roomWallL:SetAttribute("ZOffset", 7)
	roomWallL.Parent = roomStage

	local roomWallR = Instance.new("ImageLabel")
	roomWallR.Name = "PreviewWallRight"
	roomWallR.Size = UDim2.fromOffset(64, 91)
	roomWallR.Position = UDim2.fromOffset(67, 1)
	roomWallR.BackgroundTransparency = 1
	roomWallR.ResampleMode = Enum.ResamplerMode.Pixelated
	roomWallR:SetAttribute("ZOffset", 7)
	roomWallR.Parent = roomStage

	local roomFloor = Instance.new("ImageLabel")
	roomFloor.Name = "PreviewFloor"
	roomFloor.Size = UDim2.fromOffset(130, 73)
	roomFloor.Position = UDim2.fromOffset(1, 68)
	roomFloor.BackgroundTransparency = 1
	roomFloor.ResampleMode = Enum.ResamplerMode.Pixelated
	roomFloor:SetAttribute("ZOffset", 8)
	roomFloor.Parent = roomStage

	local spacesPreviewLbl = ClassicTheme.createLabel(
		spBox,
		"SpacesComboLbl",
		"Wall: Plain Classic Plaster\nFloor: Plain Classic Olive",
		UDim2.fromOffset(142, 46),
		UDim2.fromOffset(151, 188),
		9,
		false,
		Color3.fromRGB(48, 48, 48),
		Enum.TextXAlignment.Center
	)
	spacesPreviewLbl.TextWrapped = true
	spacesPreviewLbl:SetAttribute("ZOffset", 7)

	-- =========================================================================
	-- 3. PLASTIC (PLASTO) SHAPE + 12-COLOUR PICKER (1:1 match to image-35.png!)
	-- =========================================================================
	local plastoArea = Instance.new("Frame")
	plastoArea.Name = "PlastoArea"
	plastoArea.Size = UDim2.fromOffset(305, 342)
	plastoArea.Position = UDim2.fromOffset(10, 92)
	plastoArea.BackgroundTransparency = 1
	plastoArea.Visible = false
	plastoArea:SetAttribute("ZOffset", 5)
	plastoArea.Parent = page

	local plIntro = ClassicTheme.createLabel(
		plastoArea,
		"PlastoIntro",
		"Introducing The Plastic Collection... Can you feel that 1970s vibe? Decorate with Plastic and add some colour to your life. Choose an item and pick your favourite shade.",
		UDim2.fromOffset(298, 48),
		UDim2.fromOffset(4, 2),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	plIntro.TextWrapped = true
	plIntro:SetAttribute("ZOffset", 5)

	local plBox = Instance.new("Frame")
	plBox.Name = "PlastoBox"
	plBox.Size = UDim2.fromOffset(298, 256)
	plBox.Position = UDim2.fromOffset(4, 62)
	plBox.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	plBox.BorderSizePixel = 0
	plBox:SetAttribute("ZOffset", 5)
	plBox.Parent = plastoArea

	local plCorner = Instance.new("UICorner")
	plCorner.CornerRadius = UDim.new(0, 8)
	plCorner.Parent = plBox

	local plStroke = Instance.new("UIStroke")
	plStroke.Color = Color3.fromRGB(0, 0, 0)
	plStroke.Thickness = 1
	plStroke.Parent = plBox

	local plTopBar = Instance.new("Frame")
	plTopBar.Size = UDim2.new(1, 0, 0, 20)
	plTopBar.BackgroundColor3 = HEADER_GREY
	plTopBar.BorderSizePixel = 0
	plTopBar:SetAttribute("ZOffset", 6)
	plTopBar.Parent = plBox
	local plTopCorner = Instance.new("UICorner")
	plTopCorner.CornerRadius = UDim.new(0, 7)
	plTopCorner.Parent = plTopBar

	local plTopLine = Instance.new("Frame")
	plTopLine.Size = UDim2.new(1, 0, 0, 1)
	plTopLine.Position = UDim2.fromOffset(0, 20)
	plTopLine.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	plTopLine.BorderSizePixel = 0
	plTopLine:SetAttribute("ZOffset", 7)
	plTopLine.Parent = plBox

	local plVertDiv = Instance.new("Frame")
	plVertDiv.Size = UDim2.new(0, 1, 1, 0)
	plVertDiv.Position = UDim2.fromOffset(132, 0)
	plVertDiv.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	plVertDiv.BorderSizePixel = 0
	plVertDiv:SetAttribute("ZOffset", 7)
	plVertDiv.Parent = plBox

	ClassicTheme.createLabel(plTopBar, "ChooseHdr", "Choose An Item", UDim2.fromOffset(132, 20), UDim2.fromOffset(0, 0), 10, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center):SetAttribute("ZOffset", 7)
	ClassicTheme.createLabel(plTopBar, "PrevHdr", "Preview", UDim2.fromOffset(166, 20), UDim2.fromOffset(132, 0), 10, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center):SetAttribute("ZOffset", 7)

	-- 3x2 Plasto shape selector buttons with crisp active highlight border
	local plastoShapeBgs: { Frame } = {}
	local plastoShapeStrokes: { UIStroke } = {}
	local plastoShapeBtns: { TextButton } = {}
	for idx, shapeSpec in PLASTO_SHAPES do
		local col = (idx - 1) % 3
		local row = math.floor((idx - 1) / 3)
		local sBtn = Instance.new("TextButton")
		sBtn.Name = "PlastoShape_" .. shapeSpec.id
		sBtn.Text = ""
		sBtn.Size = UDim2.fromOffset(38, 38)
		sBtn.Position = UDim2.fromOffset(7 + col * 40, 26 + row * 40)
		sBtn.BackgroundTransparency = 1
		sBtn.BorderSizePixel = 0
		sBtn:SetAttribute("ZOffset", 7)
		sBtn.Parent = plBox

		local sBg = Instance.new("Frame")
		sBg.Size = UDim2.fromScale(1, 1)
		sBg.BackgroundColor3 = Color3.fromRGB(224, 224, 224)
		sBg.BackgroundTransparency = 1
		sBg.BorderSizePixel = 0
		sBg:SetAttribute("ZOffset", 7)
		sBg.Parent = sBtn
		local sc = Instance.new("UICorner")
		sc.CornerRadius = UDim.new(0, 5)
		sc.Parent = sBg
		local ss = Instance.new("UIStroke")
		ss.Color = Color3.fromRGB(0, 0, 0)
		ss.Thickness = 1
		ss.Transparency = 1
		ss.Parent = sBg

		local sThumb = Instance.new("ImageLabel")
		sThumb.BackgroundTransparency = 1
		sThumb:SetAttribute("ZOffset", 8)
		applyFurniThumb(sThumb, shapeSpec.iconDefId, 38, 38)
		sThumb.Parent = sBtn

		table.insert(plastoShapeBgs, sBg)
		table.insert(plastoShapeStrokes, ss)
		table.insert(plastoShapeBtns, sBtn)
	end

	-- Middle sub-header: Select The Colour
	local plColorHdr = Instance.new("Frame")
	plColorHdr.Size = UDim2.fromOffset(132, 20)
	plColorHdr.Position = UDim2.fromOffset(0, 114)
	plColorHdr.BackgroundColor3 = HEADER_GREY
	plColorHdr.BorderSizePixel = 1
	plColorHdr.BorderColor3 = Color3.fromRGB(0, 0, 0)
	plColorHdr:SetAttribute("ZOffset", 6)
	plColorHdr.Parent = plBox
	ClassicTheme.createLabel(plColorHdr, "ColHdr", "Select The Colour", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), 10, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center):SetAttribute("ZOffset", 7)

	-- 4x3 Plasto colour swatches (`cat_plasto_swatch`, 24x24 tinted cleanly!)
	local plastoColorBtns: { [string]: { btn: TextButton, img: ImageLabel, ring: Frame } } = {}
	for idx, colSpec in PLASTO_COLORS do
		local col = (idx - 1) % 4
		local row = math.floor((idx - 1) / 4)
		local cBtn = Instance.new("TextButton")
		cBtn.Name = "PlastoColor_" .. colSpec.id
		cBtn.Text = ""
		cBtn.Size = UDim2.fromOffset(26, 26)
		cBtn.Position = UDim2.fromOffset(8 + col * 30, 144 + row * 33)
		cBtn.BackgroundTransparency = 1
		cBtn.BorderSizePixel = 0
		cBtn:SetAttribute("ZOffset", 7)
		cBtn.Parent = plBox

		local ring = Instance.new("Frame")
		ring.Size = UDim2.fromOffset(28, 28)
		ring.Position = UDim2.fromOffset(-1, -1)
		ring.BackgroundTransparency = 1
		ring.Visible = false
		ring:SetAttribute("ZOffset", 7)
		ring.Parent = cBtn
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(0, 5)
		rc.Parent = ring
		local rs = Instance.new("UIStroke")
		rs.Color = Color3.fromRGB(0, 0, 0)
		rs.Thickness = 2
		rs.Parent = ring

		local cImg = Instance.new("ImageLabel")
		cImg.Size = UDim2.fromOffset(24, 24)
		cImg.Position = UDim2.fromOffset(1, 1)
		cImg.BackgroundTransparency = 1
		cImg.ResampleMode = Enum.ResamplerMode.Pixelated
		cImg:SetAttribute("ZOffset", 8)
		cImg.Parent = cBtn

		plastoColorBtns[colSpec.id] = { btn = cBtn, img = cImg, ring = ring }
	end

	-- Right preview column inside PlastoBox (1:1 with image-35.png, wrapped Name + Desc so zero text ever clips!)
	local plStage = Instance.new("Frame")
	plStage.Size = UDim2.fromOffset(150, 122)
	plStage.Position = UDim2.fromOffset(140, 26)
	plStage.BackgroundTransparency = 1
	plStage:SetAttribute("ZOffset", 6)
	plStage.Parent = plBox

	local plastoPreviewImg = Instance.new("ImageLabel")
	plastoPreviewImg.Name = "PlastoPreview"
	plastoPreviewImg.BackgroundTransparency = 1
	plastoPreviewImg.ResampleMode = Enum.ResamplerMode.Pixelated
	plastoPreviewImg:SetAttribute("ZOffset", 7)
	plastoPreviewImg.Parent = plStage

	local plastoNameLbl = ClassicTheme.createLabel(plBox, "PlastoName", "Chair", UDim2.fromOffset(154, 26), UDim2.fromOffset(138, 152), 11, true, Color3.fromRGB(0, 0, 0))
	plastoNameLbl.TextWrapped = true
	plastoNameLbl:SetAttribute("ZOffset", 7)
	local plastoDescLbl = ClassicTheme.createLabel(plBox, "PlastoDesc", "Hip plastic furniture", UDim2.fromOffset(154, 34), UDim2.fromOffset(138, 180), 10, false, Color3.fromRGB(32, 32, 32))
	plastoDescLbl.TextWrapped = true
	plastoDescLbl:SetAttribute("ZOffset", 7)
	local plastoPriceLbl = ClassicTheme.createLabel(plBox, "PlastoPrice", "3 Credits", UDim2.fromOffset(88, 20), UDim2.fromOffset(138, 224), 10, false, Color3.fromRGB(0, 0, 0))
	plastoPriceLbl:SetAttribute("ZOffset", 7)
	local plastoBuyBtn = makeCatalogBuyBtn(plBox, "PlastoBuyBtn", 46, UDim2.fromOffset(244, 224), 8)

	-- =========================================================================
	-- 4. TROPHIES ENGRAVED TROPHY BUILDER (1:1 match to image-36.png & ctlg_trophies.window!)
	-- =========================================================================
	local trophiesArea = Instance.new("Frame")
	trophiesArea.Name = "TrophiesArea"
	trophiesArea.Size = UDim2.fromOffset(305, 342)
	trophiesArea.Position = UDim2.fromOffset(10, 92)
	trophiesArea.BackgroundTransparency = 1
	trophiesArea.Visible = false
	trophiesArea:SetAttribute("ZOffset", 5)
	trophiesArea.Parent = page

	local trPrevBtn = Instance.new("ImageButton")
	trPrevBtn.Name = "TrophyPrev"
	trPrevBtn.Size = UDim2.fromOffset(30, 30)
	trPrevBtn.Position = UDim2.fromOffset(2, 34)
	trPrevBtn.BackgroundTransparency = 1
	trPrevBtn.ResampleMode = Enum.ResamplerMode.Pixelated
	trPrevBtn:SetAttribute("ZOffset", 7)
	trPrevBtn.Parent = trophiesArea

	local trStage = Instance.new("Frame")
	trStage.Size = UDim2.fromOffset(74, 86)
	trStage.Position = UDim2.fromOffset(32, 4)
	trStage.BackgroundTransparency = 1
	trStage:SetAttribute("ZOffset", 6)
	trStage.Parent = trophiesArea

	local trophyPreviewImg = Instance.new("ImageLabel")
	trophyPreviewImg.Name = "TrophyPreview"
	trophyPreviewImg.BackgroundTransparency = 1
	trophyPreviewImg.ResampleMode = Enum.ResamplerMode.Pixelated
	trophyPreviewImg:SetAttribute("ZOffset", 7)
	trophyPreviewImg.Parent = trStage

	local trNextBtn = Instance.new("ImageButton")
	trNextBtn.Name = "TrophyNext"
	trNextBtn.Size = UDim2.fromOffset(30, 30)
	trNextBtn.Position = UDim2.fromOffset(106, 34)
	trNextBtn.BackgroundTransparency = 1
	trNextBtn.ResampleMode = Enum.ResamplerMode.Pixelated
	trNextBtn:SetAttribute("ZOffset", 7)
	trNextBtn.Parent = trophiesArea

	local trophyModelLbl = ClassicTheme.createLabel(
		trophiesArea,
		"TrophyModelLbl",
		"Gold Trophy",
		UDim2.fromOffset(134, 14),
		UDim2.fromOffset(2, 92),
		9,
		true,
		Color3.fromRGB(32, 32, 32),
		Enum.TextXAlignment.Center
	)
	trophyModelLbl.TextTruncate = Enum.TextTruncate.AtEnd
	trophyModelLbl:SetAttribute("ZOffset", 6)

	-- 3 Gold / Silver / Bronze ribbon seals directly below the trophy (image-36.png!)
	local ribbonsImg = Instance.new("ImageLabel")
	ribbonsImg.Size = UDim2.fromOffset(94, 11)
	ribbonsImg.Position = UDim2.fromOffset(18, 132)
	ribbonsImg.BackgroundTransparency = 1
	ribbonsImg.ResampleMode = Enum.ResamplerMode.Pixelated
	ribbonsImg:SetAttribute("ZOffset", 6)
	ribbonsImg.Parent = trophiesArea

	local trophySealRings: { [string]: Frame } = {}
	local trophySealBtns: { [string]: TextButton } = {}
	local trophySealImgs: { { img: ImageLabel, rgb: Color3 } } = {}
	local sealSpecs: { { id: "gold" | "silver" | "bronze", x: number, rgb: Color3 } } = {
		{ id = "gold", x = 10, rgb = Color3.fromRGB(236, 198, 48) },
		{ id = "silver", x = 52, rgb = Color3.fromRGB(224, 224, 224) },
		{ id = "bronze", x = 94, rgb = Color3.fromRGB(168, 108, 42) },
	}
	for _, spec in sealSpecs do
		local sBtn = Instance.new("TextButton")
		sBtn.Name = "TrophyMetal_" .. spec.id
		sBtn.Text = ""
		sBtn.Size = UDim2.fromOffset(26, 26)
		sBtn.Position = UDim2.fromOffset(spec.x, 110)
		sBtn.BackgroundTransparency = 1
		sBtn.BorderSizePixel = 0
		sBtn:SetAttribute("ZOffset", 7)
		sBtn.Parent = trophiesArea

		local sImg = Instance.new("ImageLabel")
		sImg.Size = UDim2.fromOffset(26, 26)
		sImg.BackgroundTransparency = 1
		sImg.ResampleMode = Enum.ResamplerMode.Pixelated
		sImg:SetAttribute("ZOffset", 7)
		sImg.Parent = sBtn
		table.insert(trophySealImgs, { img = sImg, rgb = spec.rgb })

		local ring = Instance.new("Frame")
		ring.Size = UDim2.fromOffset(28, 28)
		ring.Position = UDim2.fromOffset(-1, -1)
		ring.BackgroundTransparency = 1
		ring.Visible = (spec.id == "gold")
		ring:SetAttribute("ZOffset", 8)
		ring.Parent = sBtn
		local rc = Instance.new("UICorner")
		rc.CornerRadius = UDim.new(1, 0)
		rc.Parent = ring
		local rs = Instance.new("UIStroke")
		rs.Color = Color3.fromRGB(0, 0, 0)
		rs.Thickness = 2
		rs.Parent = ring

		trophySealRings[spec.id] = ring
		trophySealBtns[spec.id] = sBtn
	end

	local trCopy = ClassicTheme.createLabel(
		trophiesArea,
		"TrophyCopy",
		"Reward your Habbo friends or yourself with a bronze, silver or gold trophy.\n\nChoose a model with the arrows, pick the metal below, then type your inscription and we'll engrave it with your name and today's date.",
		UDim2.fromOffset(158, 142),
		UDim2.fromOffset(142, 4),
		9,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	trCopy.TextWrapped = true
	trCopy:SetAttribute("ZOffset", 6)

	local trNoteLbl = ClassicTheme.createLabel(
		trophiesArea,
		"TrophyNoteLbl",
		"Type your inscription CAREFULLY, it's permanent!",
		UDim2.fromOffset(296, 16),
		UDim2.fromOffset(6, 160),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	trNoteLbl:SetAttribute("ZOffset", 6)

	-- Rounded engraved inscription TextBox with authentic date + signature (1:1 ctlg_trophies.window!)
	local noteWrap = Instance.new("Frame")
	noteWrap.Name = "InscriptionWrap"
	noteWrap.Size = UDim2.fromOffset(296, 102)
	noteWrap.Position = UDim2.fromOffset(4, 182)
	noteWrap.BackgroundColor3 = Color3.fromRGB(223, 223, 223)
	noteWrap.BorderSizePixel = 0
	noteWrap:SetAttribute("ZOffset", 5)
	noteWrap.Parent = trophiesArea

	local nwCorner = Instance.new("UICorner")
	nwCorner.CornerRadius = UDim.new(0, 8)
	nwCorner.Parent = noteWrap

	local nwStroke = Instance.new("UIStroke")
	nwStroke.Color = Color3.fromRGB(0, 0, 0)
	nwStroke.Thickness = 1
	nwStroke.Parent = noteWrap

	local trophyNoteBox = Instance.new("TextBox")
	trophyNoteBox.Name = "TrophyInscription"
	trophyNoteBox.Size = UDim2.fromOffset(276, 66)
	trophyNoteBox.Position = UDim2.fromOffset(10, 8)
	trophyNoteBox.BackgroundTransparency = 1
	trophyNoteBox.BorderSizePixel = 0
	trophyNoteBox.ClearTextOnFocus = false
	trophyNoteBox.MultiLine = true
	trophyNoteBox.TextWrapped = true
	trophyNoteBox.Font = ClassicTheme.FontBold
	trophyNoteBox.TextSize = 11
	trophyNoteBox.TextColor3 = Color3.fromRGB(0, 0, 0)
	trophyNoteBox.PlaceholderText = "Write your trophy inscription here..."
	trophyNoteBox.PlaceholderColor3 = Color3.fromRGB(110, 110, 110)
	trophyNoteBox.Text = ""
	trophyNoteBox.TextXAlignment = Enum.TextXAlignment.Left
	trophyNoteBox.TextYAlignment = Enum.TextYAlignment.Top
	trophyNoteBox:SetAttribute("ZOffset", 7)
	trophyNoteBox.Parent = noteWrap

	local sigLine = Instance.new("Frame")
	sigLine.Size = UDim2.new(1, -20, 0, 1)
	sigLine.Position = UDim2.fromOffset(10, 78)
	sigLine.BackgroundColor3 = Color3.fromRGB(148, 148, 148)
	sigLine.BorderSizePixel = 0
	sigLine:SetAttribute("ZOffset", 6)
	sigLine.Parent = noteWrap

	local todayStr = os.date("%d-%m-%Y")
	local dateLbl = ClassicTheme.createLabel(
		noteWrap,
		"TrophyDate",
		tostring(todayStr),
		UDim2.fromOffset(92, 14),
		UDim2.fromOffset(12, 83),
		10,
		true,
		Color3.fromRGB(51, 51, 51),
		Enum.TextXAlignment.Left
	)
	dateLbl:SetAttribute("ZOffset", 7)

	local localName = if Players.LocalPlayer ~= nil then Players.LocalPlayer.Name else "Habbo"
	local sigLbl = ClassicTheme.createLabel(
		noteWrap,
		"TrophySignature",
		"- " .. localName,
		UDim2.fromOffset(168, 14),
		UDim2.fromOffset(116, 83),
		10,
		true,
		Color3.fromRGB(51, 51, 51),
		Enum.TextXAlignment.Right
	)
	sigLbl.TextTruncate = Enum.TextTruncate.AtEnd
	sigLbl:SetAttribute("ZOffset", 7)

	local trophyPriceLbl = ClassicTheme.createLabel(trophiesArea, "TrophyPrice", "15 Credits", UDim2.fromOffset(110, 20), UDim2.fromOffset(118, 298), 11, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center)
	trophyPriceLbl:SetAttribute("ZOffset", 6)
	local trophyBuyBtn = makeCatalogBuyBtn(trophiesArea, "TrophyBuyBtn", 48, UDim2.fromOffset(252, 298), 8)

	-- =========================================================================
	-- 5. STANDARD FURNITURE & RARES 2-COLUMN PAGE (1:1 match to images 30, 32, 33, 34, 37!)
	-- =========================================================================
	local furniArea = Instance.new("Frame")
	furniArea.Name = "FurniArea"
	furniArea.Size = UDim2.fromOffset(305, 342)
	furniArea.Position = UDim2.fromOffset(10, 92)
	furniArea.BackgroundTransparency = 1
	furniArea:SetAttribute("ZOffset", 4)
	furniArea.Parent = page

	local lineIntroLabel = ClassicTheme.createLabel(
		furniArea,
		"LineIntro",
		"",
		UDim2.fromOffset(298, 42),
		UDim2.fromOffset(4, 0),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	lineIntroLabel.TextWrapped = true
	lineIntroLabel:SetAttribute("ZOffset", 5)

	local selHdr = ClassicTheme.createLabel(
		furniArea,
		"SelectHdr",
		"Select product:",
		UDim2.fromOffset(132, 16),
		UDim2.fromOffset(4, 46),
		10,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	selHdr:SetAttribute("ZOffset", 5)

	-- Fixed 3x5 (15-slot) product grid — NO scrollbar, empty slots stay clean light-gray `cat_slot` tiles!
	local gridFrame = Instance.new("Frame")
	gridFrame.Name = "ProductGrid"
	gridFrame.Size = UDim2.fromOffset(128, 212)
	gridFrame.Position = UDim2.fromOffset(4, 64)
	gridFrame.BackgroundTransparency = 1
	gridFrame.BorderSizePixel = 0
	gridFrame:SetAttribute("ZOffset", 5)
	gridFrame.Parent = furniArea

	local gridSlots: { { btn: TextButton, bg: ImageLabel, thumb: ImageLabel } } = {}
	for slotIdx = 1, ITEMS_PER_PAGE do
		local col = (slotIdx - 1) % 3
		local row = math.floor((slotIdx - 1) / 3)

		local cellBtn = Instance.new("TextButton")
		cellBtn.Name = "EmptySlot_" .. tostring(slotIdx)
		cellBtn.Text = ""
		cellBtn.Size = UDim2.fromOffset(40, 40)
		cellBtn.Position = UDim2.fromOffset(col * 42, row * 42)
		cellBtn.BackgroundTransparency = 1
		cellBtn.BorderSizePixel = 0
		cellBtn:SetAttribute("ZOffset", 6)
		cellBtn.Parent = gridFrame

		local slotBg = Instance.new("ImageLabel")
		slotBg.Name = "SlotBg"
		slotBg.Size = UDim2.fromOffset(38, 38)
		slotBg.Position = UDim2.fromOffset(1, 1)
		slotBg.BackgroundTransparency = 1
		slotBg.ResampleMode = Enum.ResamplerMode.Pixelated
		slotBg:SetAttribute("ZOffset", 6)
		RealV7SpriteCache.applySprite(slotBg, "ui_chrome", "cat_slot")
		slotBg.Parent = cellBtn

		local thumb = Instance.new("ImageLabel")
		thumb.Name = "Thumb"
		thumb.BackgroundTransparency = 1
		thumb.Visible = false
		thumb:SetAttribute("ZOffset", 8)
		thumb.Parent = cellBtn

		table.insert(gridSlots, { btn = cellBtn, bg = slotBg, thumb = thumb })
	end

	-- Circular pagination arrows (`< page 1/2 >`, exact match to images 32, 34, 37!)
	local pageNavWrap = Instance.new("Frame")
	pageNavWrap.Name = "PageNav"
	pageNavWrap.Size = UDim2.fromOffset(126, 36)
	pageNavWrap.Position = UDim2.fromOffset(4, 284)
	pageNavWrap.BackgroundTransparency = 1
	pageNavWrap.Visible = false
	pageNavWrap:SetAttribute("ZOffset", 6)
	pageNavWrap.Parent = furniArea

	local pagePrevBtn = Instance.new("ImageButton")
	pagePrevBtn.Name = "PagePrev"
	pagePrevBtn.Size = UDim2.fromOffset(34, 34)
	pagePrevBtn.Position = UDim2.fromOffset(2, 1)
	pagePrevBtn.BackgroundTransparency = 1
	pagePrevBtn.ResampleMode = Enum.ResamplerMode.Pixelated
	pagePrevBtn:SetAttribute("ZOffset", 7)
	pagePrevBtn.Parent = pageNavWrap

	local pageLabel = ClassicTheme.createLabel(
		pageNavWrap,
		"PageLabel",
		"page\n1/2",
		UDim2.fromOffset(50, 32),
		UDim2.fromOffset(38, 2),
		10,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	pageLabel.TextWrapped = true
	pageLabel:SetAttribute("ZOffset", 7)

	local pageNextBtn = Instance.new("ImageButton")
	pageNextBtn.Name = "PageNext"
	pageNextBtn.Size = UDim2.fromOffset(34, 34)
	pageNextBtn.Position = UDim2.fromOffset(90, 1)
	pageNextBtn.BackgroundTransparency = 1
	pageNextBtn.ResampleMode = Enum.ResamplerMode.Pixelated
	pageNextBtn:SetAttribute("ZOffset", 7)
	pageNextBtn.Parent = pageNavWrap

	-- Right Column: Teaser when unselected, Frameless 1:1 preview + single cat_price_box when selected!
	local prevCol = Instance.new("Frame")
	prevCol.Name = "PreviewCol"
	prevCol.Size = UDim2.fromOffset(164, 292)
	prevCol.Position = UDim2.fromOffset(138, 46)
	prevCol.BackgroundTransparency = 1
	prevCol:SetAttribute("ZOffset", 5)
	prevCol.Parent = furniArea

	local teaserWrap = Instance.new("Frame")
	teaserWrap.Name = "TeaserWrap"
	teaserWrap.Size = UDim2.fromScale(1, 1)
	teaserWrap.BackgroundTransparency = 1
	teaserWrap:SetAttribute("ZOffset", 5)
	teaserWrap.Parent = prevCol

	local teaserImg = Instance.new("ImageLabel")
	teaserImg.Name = "LineTeaser"
	teaserImg.BackgroundTransparency = 1
	teaserImg.Size = UDim2.fromOffset(140, 150)
	teaserImg.Position = UDim2.fromOffset(12, 18)
	teaserImg.ResampleMode = Enum.ResamplerMode.Pixelated
	teaserImg:SetAttribute("ZOffset", 6)
	teaserImg.Parent = teaserWrap

	-- Club Shop yellow starburst above Frank (1:1 match to image-30.png!)
	local teaserStarburst = Instance.new("ImageLabel")
	teaserStarburst.Name = "ClubStarburst"
	teaserStarburst.Size = UDim2.fromOffset(135, 61)
	teaserStarburst.Position = UDim2.fromOffset(14, 0)
	teaserStarburst.BackgroundTransparency = 1
	teaserStarburst.ResampleMode = Enum.ResamplerMode.Pixelated
	teaserStarburst.Visible = false
	teaserStarburst:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(teaserStarburst, "ui_chrome", "cat_starburst")
	teaserStarburst.Parent = teaserWrap

	local clubStarTxt = ClassicTheme.createLabel(
		teaserStarburst,
		"ClubStarText",
		"For Habbo Club\nmembers only!",
		UDim2.fromOffset(112, 34),
		UDim2.fromOffset(12, 13),
		9,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	clubStarTxt.TextWrapped = true
	clubStarTxt:SetAttribute("ZOffset", 8)

	local teaserHint = ClassicTheme.createLabel(
		teaserWrap,
		"TeaserHint",
		"Click on the item you want\nfor more information.",
		UDim2.fromOffset(160, 34),
		UDim2.fromOffset(2, 236),
		10,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	teaserHint.TextWrapped = true
	teaserHint:SetAttribute("ZOffset", 6)

	-- Selected product view (1:1 with image-37.png: NO bordered gray box, NO blue tags, NO Purse line!)
	local previewBox = Instance.new("Frame")
	previewBox.Name = "ProductPreviewBox"
	previewBox.Size = UDim2.fromScale(1, 1)
	previewBox.BackgroundTransparency = 1
	previewBox.Visible = false
	previewBox:SetAttribute("ZOffset", 5)
	previewBox.Parent = prevCol

	local stageBox = Instance.new("Frame")
	stageBox.Name = "PreviewStage"
	stageBox.Size = UDim2.fromOffset(160, 148)
	stageBox.Position = UDim2.fromOffset(2, 14)
	stageBox.BackgroundTransparency = 1
	stageBox.BorderSizePixel = 0
	stageBox:SetAttribute("ZOffset", 5)
	stageBox.Parent = previewBox

	local previewImg = Instance.new("ImageLabel")
	previewImg.Name = "PreviewFurni"
	previewImg.BackgroundTransparency = 1
	previewImg.ResampleMode = Enum.ResamplerMode.Pixelated
	previewImg:SetAttribute("ZOffset", 6)
	previewImg.Parent = stageBox

	local previewName = ClassicTheme.createLabel(
		previewBox,
		"PreviewName",
		"Bronze Trophy",
		UDim2.fromOffset(156, 26),
		UDim2.fromOffset(4, 170),
		11,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	previewName.TextWrapped = true
	previewName:SetAttribute("ZOffset", 6)

	local previewDesc = ClassicTheme.createLabel(
		previewBox,
		"PreviewDesc",
		"A weighty award",
		UDim2.fromOffset(156, 38),
		UDim2.fromOffset(4, 198),
		10,
		false,
		Color3.fromRGB(16, 16, 16)
	)
	previewDesc.TextWrapped = true
	previewDesc:SetAttribute("ZOffset", 6)

	-- Authentic single `cat_price_box` (`159x34`) with price on left AND crisp [Buy] pill inside right (1:1 image-37.png!)
	local priceWrap = Instance.new("Frame")
	priceWrap.Name = "PriceWrap"
	priceWrap.Size = UDim2.fromOffset(159, 34)
	priceWrap.Position = UDim2.fromOffset(2, 242)
	priceWrap.BackgroundTransparency = 1
	priceWrap:SetAttribute("ZOffset", 5)
	priceWrap.Parent = previewBox

	local priceBg = Instance.new("ImageLabel")
	priceBg.Size = UDim2.fromOffset(159, 34)
	priceBg.BackgroundTransparency = 1
	priceBg.ResampleMode = Enum.ResamplerMode.Pixelated
	priceBg:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(priceBg, "ui_chrome", "cat_price_box")
	priceBg.Parent = priceWrap

	local priceLabel = ClassicTheme.createLabel(
		priceWrap,
		"PriceLabel",
		"3 Credits",
		UDim2.fromOffset(90, 34),
		UDim2.fromOffset(10, 0),
		11,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left
	)
	priceLabel:SetAttribute("ZOffset", 6)

	local buyBtn = makeCatalogBuyBtn(priceWrap, "BuyBtn", 46, UDim2.fromOffset(106, 7), 7)

	local self: CatalogState = {
		window = win,
		_callbacks = callbacks,
		_activeTab = "Frontpage",
		_activePage = 1,
		_selectedDefId = nil,
		_credits = 200,
		_tabButtons = tabButtons,
		_tabsWrap = tabsWrap,
		_activeTabBridge = activeTabBridge,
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
		_spacesPreviewLbl = spacesPreviewLbl,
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
	setmetatable(self :: any, CatalogWindow)

	-- Lazy one-time hydration of `cat_pages` sprites when the user opens or clicks inside the Catalogue
	-- (guarantees strictly 7 EditableImages on boot and <= 8 peak when Catalogue is open!)
	self._hydrateCatPages = function()
		if self._catPagesHydrated then
			return
		end
		self._catPagesHydrated = true
		RealV7SpriteCache.applySprite(pageBottomImg, "cat_pages", "cat_page_btm")
		RealV7SpriteCache.applySprite(fpCoins, "cat_pages", "cat_fp_coins")
		RealV7SpriteCache.applySprite(pagePrevBtn, "cat_pages", "cat_page_prev")
		RealV7SpriteCache.applySprite(pageNextBtn, "cat_pages", "cat_page_next")
		RealV7SpriteCache.applySprite(trPrevBtn, "cat_pages", "cat_trophy_prev")
		RealV7SpriteCache.applySprite(trNextBtn, "cat_pages", "cat_trophy_next")
		RealV7SpriteCache.applySprite(ribbonsImg, "cat_pages", "cat_trophy_ribbons")
		for _, item in smallArrowBindings do
			RealV7SpriteCache.applySprite(item.img, "cat_pages", item.key)
		end
		for _, colSpec in PLASTO_COLORS do
			local entry = plastoColorBtns[colSpec.id]
			if entry ~= nil then
				RealV7SpriteCache.applySprite(entry.img, "cat_pages", "cat_plasto_swatch", colSpec.rgb)
			end
		end
		for _, seal in trophySealImgs do
			RealV7SpriteCache.applySprite(seal.img, "cat_pages", "cat_trophy_seal", seal.rgb)
		end
	end

	-- Keep seamless active-tab paper bridge synced on right-drawer scroll
	tabsWrap:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
		syncActiveTabBridge(self)
	end)

	-- Wire right-hand drawer tabs
	for tabName, btn in tabButtons do
		btn.MouseButton1Click:Connect(function()
			self._hydrateCatPages()
			self._activeTab = tabName
			renderTab(self)
		end)
	end

	-- Wire standard 3x5 slot clicks & pagination arrows
	for slotIdx, slot in gridSlots do
		local capIdx = slotIdx
		slot.btn.MouseButton1Click:Connect(function()
			local defId = self._slotDefIds[capIdx]
			if defId ~= nil then
				self._selectedDefId = defId
				refreshSelectedProduct(self)
			end
		end)
	end

	pagePrevBtn.MouseButton1Click:Connect(function()
		if self._activePage > 1 then
			self._activePage -= 1
			renderFurniPage(self)
		end
	end)

	pageNextBtn.MouseButton1Click:Connect(function()
		local items = FurniCatalog.getByCategory(self._activeTab)
		local totalPages = math.max(1, math.ceil(#items / ITEMS_PER_PAGE))
		if self._activePage < totalPages then
			self._activePage += 1
			renderFurniPage(self)
		end
	end)

	buyBtn.MouseButton1Click:Connect(function()
		if self._selectedDefId ~= nil then
			callbacks.onAcquireFurni(self._selectedDefId)
		end
	end)

	-- Wire Spaces INDEPENDENT Pattern & Colour steppers across ALL 19 Wall & 6 Floor patterns!
	local function stepWallPattern(delta: number)
		local n = #RoomStyles.WallPatterns
		self._wallPatIdx = ((self._wallPatIdx - 1 + delta) % n) + 1
		self._wallColIdx = 1
		refreshSpacesPreview(self)
	end
	local function stepWallColour(delta: number)
		local pat = RoomStyles.WallPatterns[self._wallPatIdx] or RoomStyles.WallPatterns[1]
		local n = #pat.colors
		self._wallColIdx = ((self._wallColIdx - 1 + delta) % n) + 1
		refreshSpacesPreview(self)
	end
	local function stepFloorPattern(delta: number)
		local n = #RoomStyles.FloorPatterns
		self._floorPatIdx = ((self._floorPatIdx - 1 + delta) % n) + 1
		self._floorColIdx = 1
		refreshSpacesPreview(self)
	end
	local function stepFloorColour(delta: number)
		local pat = RoomStyles.FloorPatterns[self._floorPatIdx] or RoomStyles.FloorPatterns[1]
		local n = #pat.colors
		self._floorColIdx = ((self._floorColIdx - 1 + delta) % n) + 1
		refreshSpacesPreview(self)
	end

	makeSmallArrowRow(spBox, 28, "Wall", "Pattern", stepWallPattern)
	makeSmallArrowRow(spBox, 48, "Wall", "Colour", stepWallColour)
	makeSmallArrowRow(spBox, 152, "Floor", "Pattern", stepFloorPattern)
	makeSmallArrowRow(spBox, 172, "Floor", "Colour", stepFloorColour)

	buyWallBtn.MouseButton1Click:Connect(function()
		local _, col = getActiveSpacesWall(self)
		callbacks.onApplyWall(col.styleId)
	end)

	buyFloorBtn.MouseButton1Click:Connect(function()
		local _, col = getActiveSpacesFloor(self)
		callbacks.onApplyFloor(col.styleId)
	end)

	-- Wire Plasto shape selector, colour swatches & Buy button
	for idx, sBtn in plastoShapeBtns do
		local capIdx = idx
		sBtn.MouseButton1Click:Connect(function()
			self._plastoShapeIdx = capIdx
			refreshPlastoView(self)
		end)
	end
	for colId, entry in plastoColorBtns do
		local capCol = colId
		entry.btn.MouseButton1Click:Connect(function()
			local shape = PLASTO_SHAPES[self._plastoShapeIdx] or PLASTO_SHAPES[1]
			if shape.variants[capCol] ~= nil then
				self._plastoColorId = capCol
				refreshPlastoView(self)
			end
		end)
	end
	plastoBuyBtn.MouseButton1Click:Connect(function()
		callbacks.onAcquireFurni(getActivePlastoDefId(self))
	end)

	-- Wire Trophies carousel arrows, Gold/Silver/Bronze seals & Buy button
	trPrevBtn.MouseButton1Click:Connect(function()
		local n = #TROPHY_MODELS
		self._trophyModelIdx = ((self._trophyModelIdx - 1 - 1) % n) + 1
		refreshTrophiesView(self)
	end)
	trNextBtn.MouseButton1Click:Connect(function()
		local n = #TROPHY_MODELS
		self._trophyModelIdx = (self._trophyModelIdx % n) + 1
		refreshTrophiesView(self)
	end)
	for metalKey, sBtn in trophySealBtns do
		local capMetal = metalKey :: ("gold" | "silver" | "bronze")
		sBtn.MouseButton1Click:Connect(function()
			self._trophyMetal = capMetal
			if not (TROPHY_MODELS[self._trophyModelIdx] and TROPHY_MODELS[self._trophyModelIdx].hasMetals) then
				self._trophyModelIdx = 1
			end
			refreshTrophiesView(self)
		end)
	end
	trophyBuyBtn.MouseButton1Click:Connect(function()
		callbacks.onAcquireFurni(getActiveTrophyDefId(self))
	end)

	renderTab(self)
	return (self :: any) :: CatalogWindowInstance
end

function CatalogWindow.setCredits(self: CatalogState, credits: number)
	self._credits = credits
end

function CatalogWindow.toggle(self: CatalogState)
	if not self.window.visible then
		self._hydrateCatPages()
	end
	self.window:toggle()
end

function CatalogWindow.show(self: CatalogState)
	self._hydrateCatPages()
	self.window:show()
end

function CatalogWindow.hide(self: CatalogState)
	self.window:hide()
end

function CatalogWindow.destroy(self: CatalogState)
	self.window.root:Destroy()
end

return CatalogWindow
