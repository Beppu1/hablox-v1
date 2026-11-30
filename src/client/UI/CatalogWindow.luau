--!strict
--[[
	CatalogWindow.luau
	Authentic 1:1 2005-2007 Habbo Hotel Spiral-Bound Catalogue
	(pixel-exact match to hh_cat_gfx_all.cst & reference images 28-37):
	- Left (325px): Light-gray (#EFEFEF) spiral-bound notebook with real metal spiral coil
	  (`cat_beam`), stacked-page bottom edge, real Sulake section headline banner (`cat_hdr_*`)
	- Right (123px, offset +14px down): Attached steel-blue `#6794A7` tabbed index drawer with
	  dotted titlebar grille, [X] close button (no cluttering title pill), and scrollable
	  classic gray/white index tabs seamlessly merging with the open page
	- Dedicated authentic page layouts matching real Habbo Hotel:
	  1. Frontpage: Hero banner + Funky starburst + paint/wallpaper (`cat_fp_pic4`) + gold coins (`cat_fp_coins`)
	  2. Spaces: Interactive virtual isometric room corner (`cat_sp_wall_l/r` + `cat_sp_floor_*`) with
	     live Wall & Floor Pattern/Colour `<` `>` steppers and Buy buttons
	  3. Plastic (Plasto): 6-shape icon selector + 12-swatch bevelled colour picker + live 1:1 preview
	  4. Trophies: `<` `>` trophy model carousel + Gold/Silver/Bronze ribbon medal seals + permanent
	     engraved inscription TextBox + signature + Buy button
	  5. Standard Lines & Rares: Fixed 3x5 (15-slot) `cat_slot` grid with `< page X/Y >` circular
	     pagination arrows (when >15 items), authentic line teaser illustration before selection
	     (with Club Shop HC starburst), and clean frameless 1:1 furni preview + Name + Description +
	     single `cat_price_box` containing price on left & crisp white [Buy] button on right!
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
	variants: { [string]: string }, -- colorId -> defId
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
	-- Spaces virtual room widgets
	_wallIdx: number,
	_floorIdx: number,
	_wallSwatch: Frame,
	_floorSwatch: Frame,
	_roomWallL: ImageLabel,
	_roomWallR: ImageLabel,
	_roomFloor: ImageLabel,
	_spacesPreviewLbl: TextLabel,
	-- Plasto shape+colour picker widgets
	_plastoShapeIdx: number,
	_plastoColorId: string,
	_plastoShapeBgs: { Frame },
	_plastoColorBtns: { [string]: { btn: TextButton, img: ImageLabel, ring: Frame } },
	_plastoPreviewImg: ImageLabel,
	_plastoNameLbl: TextLabel,
	_plastoDescLbl: TextLabel,
	_plastoPriceLbl: TextLabel,
	-- Trophies builder widgets
	_trophyModelIdx: number,
	_trophyMetal: "gold" | "silver" | "bronze",
	_trophyPreviewImg: ImageLabel,
	_trophyPriceLbl: TextLabel,
	_trophySealRings: { [string]: Frame },
	_trophyNoteBox: TextBox,
	_catPagesHydrated: boolean,
	_hydrateCatPages: () -> (),
}

local CatalogWindow = {}
CatalogWindow.__index = CatalogWindow

-- Exact classic 2005-2007 Habbo Catalogue tab order (18 authentic pages)
local TABS = {
	"Frontpage",
	"Rares",
	"Spaces",
	"Habbo Club",
	"Area",
	"Candy",
	"Iced",
	"Lodge",
	"Mode",
	"Plasto",
	"Bathroom",
	"Asian",
	"Plants",
	"Rugs",
	"Deco",
	"Trophies",
	"Sports",
	"Rollers",
}

local TAB_LABELS: { [string]: string } = {
	Frontpage = "Frontpage",
	Rares = "Rares",
	Spaces = "Spaces",
	["Habbo Club"] = "Club Shop",
	Area = "Area",
	Candy = "Candy",
	Iced = "Iced",
	Lodge = "Lodge",
	Mode = "Mode",
	Plasto = "Plastic",
	Bathroom = "Bathroom",
	Asian = "Asian",
	Plants = "Plants",
	Rugs = "Rugs",
	Deco = "Accessories",
	Trophies = "Trophies",
	Sports = "Sports",
	Rollers = "Rollers",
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
	Rares = "cat_fp_pic4",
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

local TAB_INTROS: { [string]: string } = {
	["Habbo Club"] = "Welcome to the Habbo Club Shop! Exclusive VIP classics — HC Sofa, Majestic Chair, Mocchamaster, Tubmaster and more.",
	Rares = "Ultra-rare classic Habbo collectibles — Thrones, Dragon Lamps, Parasols, Silk Pillows, Bird Baths & Snow Globes!",
	Mode = "Introducing the Mode Collection... Steely grey functionality combined with sleek designer upholstery. Streetwise, sassy and slightly untouchable.",
	Area = "Introducing the Area Collection... Warm natural timber and cozy cushions that bring relaxed living-room style to any room.",
	Iced = "Cool, crisp and ultra-clean! Build frosty lounges, bars and trade corners with the classic white Iced collection.",
	Lodge = "Introducing the Lodge Collection... Do you appreciate the beauty of wood? For that ski lodge effect or open fire!",
	Candy = "Introducing the Candy Collection... Candy combines the cool, clean lines of the Mode collection with a softer, more soothing style.",
	Plasto = "Introducing The Plastic Collection... Can you feel that 1970s vibe? Decorate with Plastic and add some colour to your life.",
	Bathroom = "Rubber Duckies, Bubble Baths, Bathroom Sinks, Classic Loo Seats and glossy bathroom floor tiles!",
	Asian = "Bring timeless Far Eastern elegance to your room with the Asian Sofa, Chinese Lantern, Bookcase and Oriental Screen.",
	Rugs = "Roll out the style! Soft Polar Bear Rugs, Fluffy Rugs, Lodge Carpets and vibrant woven mats for any floor.",
	Plants = "Bring your Habbo room to life with Yuccas, Bonsai Trees, Sunflowers, Cacti, Pineapple Plants and Fruit Trees!",
	Deco = "Is your room missing something? Well, now you can add the finishing touches that express your true personality.",
	Trophies = "Reward your Habbo friends, or yourself with one of our fabulous glittering array of bronze, silver and gold trophies.",
	Sports = "Build your own Habbo stadium! Athletics Tracks, Basketball Courts, Stadium Benches, Scoreboards & Hockey Lights.",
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
		label = "Habbo Trophy",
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

-- Crisp 1:1 authentic Habbo white rounded [Buy] pill button (uses child Frame for true 1px black UIStroke!)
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

-- =========================================================================
-- SPACES VIRTUAL ROOM REFRESH (image-29.png)
-- =========================================================================
local function refreshSpacesPreview(self: CatalogState)
	local wallId = RoomStyles.WallOrder[self._wallIdx] or RoomStyles.WallOrder[1]
	local floorId = RoomStyles.FloorOrder[self._floorIdx] or RoomStyles.FloorOrder[1]
	local wp = RoomStyles.WallStyles[wallId]
	local wpPal = RoomStyles.getWallPalette(wallId)
	local fs = RoomStyles.FloorStyles[floorId]

	self._wallSwatch.BackgroundColor3 = rgb(wpPal.rightRGB)
	self._floorSwatch.BackgroundColor3 = rgb(fs.topRGB)

	RealV7SpriteCache.applySprite(self._roomWallL, "cat_pages", "cat_sp_wall_l", rgb(wpPal.leftRGB))
	RealV7SpriteCache.applySprite(self._roomWallR, "cat_pages", "cat_sp_wall_r", rgb(wpPal.rightRGB))

	local floorSpr = "cat_sp_floor_wood"
	if fs.pattern == "carpet" then
		floorSpr = "cat_sp_floor_carpet"
	elseif fs.pattern == "tile" or fs.pattern == "check" then
		floorSpr = "cat_sp_floor_tile"
	end
	RealV7SpriteCache.applySprite(self._roomFloor, "cat_pages", floorSpr, rgb(fs.topRGB))
	self._spacesPreviewLbl.Text = string.format("%s · %s", wp.name, fs.name)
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
		applyFurniSprite(self._plastoPreviewImg, def.defId, 152, 128)
		self._plastoNameLbl.Text = def.name
		self._plastoDescLbl.Text = def.description
		self._plastoPriceLbl.Text = formatCredits(def.priceCredits or 3)
	end
end

-- =========================================================================
-- TROPHIES ENGRAVING BUILDER REFRESH (image-36.png)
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
	local defId = getActiveTrophyDefId(self)
	local def = FurniCatalog.get(defId)
	if def ~= nil then
		applyFurniSprite(self._trophyPreviewImg, def.defId, 74, 88)
		self._trophyPriceLbl.Text = formatCredits(def.priceCredits or 12)
	end
	local spec = TROPHY_MODELS[self._trophyModelIdx] or TROPHY_MODELS[1]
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
			local maxH = if self._activeTab == "Habbo Club" then 154 else 172
			local topOffset = if self._activeTab == "Habbo Club" then 52 else 18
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

	applyFurniSprite(self._previewImg, def.defId, 160, 150)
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

	-- Pagination arrows (`< page 1/2 >`): ONLY shown when category has > 15 items (exact match to images 30, 32, 33, 34, 37!)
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
	-- Authentic Habbo attached right-hand drawer tabs: #DFDFDF idle, pure #FFFFFF active seamlessly merging with page!
	for tabName, btn in self._tabButtons do
		local active = (tabName == self._activeTab)
		btn.BackgroundColor3 = if active then PAPER_BG else Color3.fromRGB(223, 223, 223)
		btn.TextColor3 = Color3.fromRGB(0, 0, 0)
		btn.Position = UDim2.fromOffset(if active then 0 else 1, btn.Position.Y.Offset)
		btn.Size = UDim2.fromOffset(if active then 101 else 100, 20)
	end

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
		self._headlineImg.Position = UDim2.fromOffset(14 + math.floor((296 - rw) * 0.5), 32 + math.floor((58 - rh) * 0.5))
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
	-- Exact `habbo_catalogue.window` silhouette: 452 x 456
	local win = wm:createCustomWindow("catalog", 452, 456, 128, 30)
	local body = win.body

	-- =========================================================================
	-- RIGHT ATTACHED STEEL-BLUE TAB DRAWER (x=324..447, y=14..438, exact match to images 28-37!)
	-- =========================================================================
	local drawerShadow = Instance.new("Frame")
	drawerShadow.Size = UDim2.fromOffset(124, 422)
	drawerShadow.Position = UDim2.fromOffset(328, 18)
	drawerShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	drawerShadow.BackgroundTransparency = 0.72
	drawerShadow.BorderSizePixel = 0
	drawerShadow:SetAttribute("ZOffset", 0)
	drawerShadow.Parent = body

	local drawer = Instance.new("Frame")
	drawer.Name = "TabDrawer"
	drawer.Size = UDim2.fromOffset(124, 422)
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
	gM.Size = UDim2.fromOffset(102, 17)
	gM.Position = UDim2.fromOffset(1, 2)
	gM.BackgroundTransparency = 1
	gM:SetAttribute("ZOffset", 3)
	local catTile = RealV7SpriteCache.getRect("ui_chrome", "grid_tm_tile")
	if catTile ~= nil then
		RealV7SpriteCache.applyAtlasRect(gM, "ui_chrome", catTile.x, catTile.y, 102, 17)
	else
		RealV7SpriteCache.applySprite(gM, "ui_chrome", "grid_tm")
	end
	gM.Parent = drawerDrag

	local gR = Instance.new("ImageLabel")
	gR.Size = UDim2.fromOffset(17, 17)
	gR.Position = UDim2.fromOffset(103, 2)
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

	-- Scrollable classic gray/white right-hand index tabs (1:1 with images 28-37!)
	local tabsWrap = Instance.new("ScrollingFrame")
	tabsWrap.Name = "IndexTabs"
	tabsWrap.Size = UDim2.fromOffset(115, 386)
	tabsWrap.Position = UDim2.fromOffset(1, 26)
	tabsWrap.BackgroundColor3 = Color3.fromRGB(223, 223, 223)
	tabsWrap.BorderSizePixel = 1
	tabsWrap.BorderColor3 = Color3.fromRGB(0, 0, 0)
	tabsWrap.ScrollBarThickness = 12
	tabsWrap.ScrollBarImageColor3 = Color3.fromRGB(160, 160, 160)
	tabsWrap.CanvasSize = UDim2.fromOffset(0, #TABS * 21 + 2)
	tabsWrap:SetAttribute("ZOffset", 4)
	tabsWrap.Parent = drawer

	local tabButtons: { [string]: TextButton } = {}
	for idx, tabName in TABS do
		local tb = Instance.new("TextButton")
		tb.Name = "Tab_" .. tabName
		tb.Text = "  " .. (TAB_LABELS[tabName] or tabName)
		tb.Size = UDim2.fromOffset(100, 20)
		tb.Position = UDim2.fromOffset(1, (idx - 1) * 21)
		tb.BackgroundColor3 = Color3.fromRGB(223, 223, 223)
		tb.BorderSizePixel = 0
		tb.Font = ClassicTheme.FontBold
		tb.TextSize = 11
		tb.TextColor3 = Color3.fromRGB(0, 0, 0)
		tb.TextXAlignment = Enum.TextXAlignment.Left
		tb.TextTruncate = Enum.TextTruncate.AtEnd
		tb.AutoButtonColor = false
		tb:SetAttribute("ZOffset", 6)
		tb.Parent = tabsWrap

		local div = Instance.new("Frame")
		div.Size = UDim2.new(1, 0, 0, 1)
		div.Position = UDim2.new(0, 0, 1, 0)
		div.BackgroundColor3 = Color3.fromRGB(142, 142, 142)
		div.BorderSizePixel = 0
		div:SetAttribute("ZOffset", 6)
		div.Parent = tb

		tabButtons[tabName] = tb
	end

	-- =========================================================================
	-- LEFT PANEL: SPIRAL-BOUND NOTEBOOK PAGE (`x=0..325, y=7..451`, #EFEFEF paper)
	-- =========================================================================
	local pageShadow = Instance.new("Frame")
	pageShadow.Size = UDim2.fromOffset(325, 444)
	pageShadow.Position = UDim2.fromOffset(4, 11)
	pageShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	pageShadow.BackgroundTransparency = 0.72
	pageShadow.BorderSizePixel = 0
	pageShadow:SetAttribute("ZOffset", 0)
	pageShadow.Parent = body

	local page = Instance.new("Frame")
	page.Name = "SpiralNotebookPage"
	page.Size = UDim2.fromOffset(325, 444)
	page.Position = UDim2.fromOffset(0, 7)
	page.BackgroundColor3 = PAPER_BG
	page.BorderSizePixel = 1
	page.BorderColor3 = Color3.fromRGB(0, 0, 0)
	page:SetAttribute("ZOffset", 3)
	page.Parent = body

	-- Authentic stacked-notepad double-line bottom page thickness edge (visible at bottom of images 28-36!)
	local stackLine1 = Instance.new("Frame")
	stackLine1.Size = UDim2.new(1, 0, 0, 1)
	stackLine1.Position = UDim2.new(0, 0, 1, -3)
	stackLine1.BackgroundColor3 = Color3.fromRGB(168, 168, 168)
	stackLine1.BorderSizePixel = 0
	stackLine1:SetAttribute("ZOffset", 4)
	stackLine1.Parent = page

	local stackLine2 = Instance.new("Frame")
	stackLine2.Size = UDim2.new(1, 0, 0, 1)
	stackLine2.Position = UDim2.new(0, 0, 1, -1)
	stackLine2.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
	stackLine2.BorderSizePixel = 0
	stackLine2:SetAttribute("ZOffset", 4)
	stackLine2.Parent = page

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
	spiralSd.ImageTransparency = 0.55
	spiralSd.ResampleMode = Enum.ResamplerMode.Pixelated
	spiralSd:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(spiralSd, "ui_chrome", "cat_beam_sd")
	spiralSd.Parent = page

	-- Real Sulake Category Headline Banner
	local headlineImg = Instance.new("ImageLabel")
	headlineImg.Name = "HeadlineArt"
	headlineImg.Size = UDim2.fromOffset(296, 58)
	headlineImg.Position = UDim2.fromOffset(14, 32)
	headlineImg.BackgroundTransparency = 1
	headlineImg.ResampleMode = Enum.ResamplerMode.Pixelated
	headlineImg:SetAttribute("ZOffset", 5)
	headlineImg.Parent = page

	-- =========================================================================
	-- 1. FRONTPAGE (1:1 match to image-28.png!)
	-- =========================================================================
	local frontpageArea = Instance.new("Frame")
	frontpageArea.Name = "FrontpageArea"
	frontpageArea.Size = UDim2.fromOffset(305, 408)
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
	starburst.Position = UDim2.fromOffset(162, 108)
	starburst.BackgroundTransparency = 1
	starburst.ResampleMode = Enum.ResamplerMode.Pixelated
	starburst:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(starburst, "ui_chrome", "cat_starburst")
	starburst.Parent = frontpageArea

	local starTxt = ClassicTheme.createLabel(
		starburst,
		"StarText",
		"Need some Funky\nFurni for your\nHabbo room?",
		UDim2.fromOffset(112, 44),
		UDim2.fromOffset(12, 8),
		9,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	starTxt.TextWrapped = true
	starTxt:SetAttribute("ZOffset", 8)

	-- Paint bucket + yellow wallpaper roll (`cat_fp_pic4`, 74x52) on middle-left (image-28.png!)
	local fpPicPaint = Instance.new("ImageLabel")
	fpPicPaint.Name = "FrontpagePaint"
	fpPicPaint.Size = UDim2.fromOffset(74, 52)
	fpPicPaint.Position = UDim2.fromOffset(16, 204)
	fpPicPaint.BackgroundTransparency = 1
	fpPicPaint.ResampleMode = Enum.ResamplerMode.Pixelated
	fpPicPaint:SetAttribute("ZOffset", 6)
	RealV7SpriteCache.applySprite(fpPicPaint, "ui_chrome", "cat_fp_pic4")
	fpPicPaint.Parent = frontpageArea

	local fpBody1 = ClassicTheme.createLabel(
		frontpageArea,
		"FpBody1",
		"Need some Furni for your Habbo room? Well, you're in the right place! This Catalogue is packed FULL of funky Furni, just click the tabs on the right to browse.\n\nWe regularly add and remove Furni, so check back regularly for new items.",
		UDim2.fromOffset(192, 114),
		UDim2.fromOffset(104, 178),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	fpBody1.TextWrapped = true
	fpBody1:SetAttribute("ZOffset", 6)

	local fpBody2 = ClassicTheme.createLabel(
		frontpageArea,
		"FpBody2",
		"You need Habbo Credits to buy Furni for your room, click the Purse at the bottom of your screen for more information about Credits.",
		UDim2.fromOffset(172, 78),
		UDim2.fromOffset(12, 306),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	fpBody2.TextWrapped = true
	fpBody2:SetAttribute("ZOffset", 6)

	-- Pile of golden Habbo coins (`cat_fp_coins`, 93x59) at bottom-right (image-28.png!)
	-- Hydrated lazily on first Catalogue open so boot EditableImage count stays strictly 7!
	local fpCoins = Instance.new("ImageLabel")
	fpCoins.Name = "FrontpageCoins"
	fpCoins.Size = UDim2.fromOffset(93, 59)
	fpCoins.Position = UDim2.fromOffset(194, 316)
	fpCoins.BackgroundTransparency = 1
	fpCoins.ResampleMode = Enum.ResamplerMode.Pixelated
	fpCoins:SetAttribute("ZOffset", 6)
	fpCoins.Parent = frontpageArea

	-- =========================================================================
	-- 2. SPACES VIRTUAL ROOM PREVIEWER (1:1 match to image-29.png!)
	-- =========================================================================
	local spacesArea = Instance.new("Frame")
	spacesArea.Name = "SpacesArea"
	spacesArea.Size = UDim2.fromOffset(305, 344)
	spacesArea.Position = UDim2.fromOffset(10, 94)
	spacesArea.BackgroundTransparency = 1
	spacesArea.Visible = false
	spacesArea:SetAttribute("ZOffset", 5)
	spacesArea.Parent = page

	local spIntro = ClassicTheme.createLabel(
		spacesArea,
		"SpacesIntro",
		"Are your walls looking a little grey? What you need is a splash of paint and this is the place to get it! A splash of colour on the walls and a nice carpet can make all the difference. Use our virtual room below to test out the combinations before you buy.",
		UDim2.fromOffset(298, 66),
		UDim2.fromOffset(4, 2),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	spIntro.TextWrapped = true
	spIntro:SetAttribute("ZOffset", 5)

	local spBox = Instance.new("Frame")
	spBox.Name = "SpacesBox"
	spBox.Size = UDim2.fromOffset(298, 240)
	spBox.Position = UDim2.fromOffset(4, 84)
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

	local wallHdrLbl = ClassicTheme.createLabel(spTopBar, "WallHdr", "Wall", UDim2.fromOffset(146, 20), UDim2.fromOffset(0, 0), 11, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center)
	wallHdrLbl:SetAttribute("ZOffset", 7)
	local prevHdrLbl = ClassicTheme.createLabel(spTopBar, "PrevHdr", "Preview", UDim2.fromOffset(152, 20), UDim2.fromOffset(146, 0), 11, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center)
	prevHdrLbl:SetAttribute("ZOffset", 7)

	-- Wall Swatch & Pattern/Colour stepper arrows
	local wallSwatch = Instance.new("Frame")
	wallSwatch.Name = "WallSwatch"
	wallSwatch.Size = UDim2.fromOffset(34, 34)
	wallSwatch.Position = UDim2.fromOffset(8, 28)
	wallSwatch.BackgroundColor3 = Color3.fromRGB(184, 122, 60)
	wallSwatch.BorderSizePixel = 1
	wallSwatch.BorderColor3 = Color3.fromRGB(0, 0, 0)
	wallSwatch:SetAttribute("ZOffset", 7)
	wallSwatch.Parent = spBox

	local smallArrowBindings: { { img: ImageButton, key: string } } = {}
	local function makeSmallArrowRow(parent: Instance, y: number, label: string, onStep: (delta: number) -> ())
		local prevBtn = Instance.new("ImageButton")
		prevBtn.Name = label .. "Prev"
		prevBtn.Size = UDim2.fromOffset(13, 15)
		prevBtn.Position = UDim2.fromOffset(48, y)
		prevBtn.BackgroundTransparency = 1
		prevBtn.ResampleMode = Enum.ResamplerMode.Pixelated
		prevBtn:SetAttribute("ZOffset", 8)
		prevBtn.Parent = parent
		table.insert(smallArrowBindings, { img = prevBtn, key = "cat_sm_prev" })

		local txt = ClassicTheme.createLabel(parent, label .. "Lbl", label, UDim2.fromOffset(60, 15), UDim2.fromOffset(63, y), 10, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center)
		txt:SetAttribute("ZOffset", 7)

		local nextBtn = Instance.new("ImageButton")
		nextBtn.Name = label .. "Next"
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

	local buyWallBtn = makeCatalogBuyBtn(spBox, "BuyWallBtn", 42, UDim2.fromOffset(8, 70), 8)
	local wallCostLbl = ClassicTheme.createLabel(spBox, "WallCost", "3 Credits", UDim2.fromOffset(80, 14), UDim2.fromOffset(8, 94), 10, false, Color3.fromRGB(0, 0, 0))
	wallCostLbl:SetAttribute("ZOffset", 7)

	-- Floor sub-header bar
	local floorMidBar = Instance.new("Frame")
	floorMidBar.Size = UDim2.fromOffset(146, 20)
	floorMidBar.Position = UDim2.fromOffset(0, 118)
	floorMidBar.BackgroundColor3 = HEADER_GREY
	floorMidBar.BorderSizePixel = 1
	floorMidBar.BorderColor3 = Color3.fromRGB(0, 0, 0)
	floorMidBar:SetAttribute("ZOffset", 6)
	floorMidBar.Parent = spBox
	local floorHdrLbl = ClassicTheme.createLabel(floorMidBar, "FloorHdr", "Floor", UDim2.fromScale(1, 1), UDim2.fromOffset(0, 0), 11, true, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center)
	floorHdrLbl:SetAttribute("ZOffset", 7)

	local floorSwatch = Instance.new("Frame")
	floorSwatch.Name = "FloorSwatch"
	floorSwatch.Size = UDim2.fromOffset(34, 34)
	floorSwatch.Position = UDim2.fromOffset(8, 146)
	floorSwatch.BackgroundColor3 = Color3.fromRGB(236, 212, 152)
	floorSwatch.BorderSizePixel = 1
	floorSwatch.BorderColor3 = Color3.fromRGB(0, 0, 0)
	floorSwatch:SetAttribute("ZOffset", 7)
	floorSwatch.Parent = spBox

	local buyFloorBtn = makeCatalogBuyBtn(spBox, "BuyFloorBtn", 42, UDim2.fromOffset(8, 188), 8)
	local floorCostLbl = ClassicTheme.createLabel(spBox, "FloorCost", "2 Credits", UDim2.fromOffset(80, 14), UDim2.fromOffset(8, 212), 10, false, Color3.fromRGB(0, 0, 0))
	floorCostLbl:SetAttribute("ZOffset", 7)

	-- Right live virtual isometric room corner stage (`130x140` inside bordered frame, exact match to image-29.png!)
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
		"Classic Plaster · Oak Parquet",
		UDim2.fromOffset(144, 34),
		UDim2.fromOffset(150, 188),
		9,
		false,
		Color3.fromRGB(52, 52, 52),
		Enum.TextXAlignment.Center
	)
	spacesPreviewLbl.TextWrapped = true
	spacesPreviewLbl:SetAttribute("ZOffset", 7)

	-- =========================================================================
	-- 3. PLASTIC (PLASTO) SHAPE + 12-COLOUR PICKER (1:1 match to image-35.png!)
	-- =========================================================================
	local plastoArea = Instance.new("Frame")
	plastoArea.Name = "PlastoArea"
	plastoArea.Size = UDim2.fromOffset(305, 344)
	plastoArea.Position = UDim2.fromOffset(10, 94)
	plastoArea.BackgroundTransparency = 1
	plastoArea.Visible = false
	plastoArea:SetAttribute("ZOffset", 5)
	plastoArea.Parent = page

	local plIntro = ClassicTheme.createLabel(
		plastoArea,
		"PlastoIntro",
		"Introducing The Plastic Collection... Can you feel that 1970s vibe? Decorate with Plastic and add some colour to your life. Choose a colour that reflect your mood, or just pick your favourite shade.",
		UDim2.fromOffset(298, 52),
		UDim2.fromOffset(4, 2),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	plIntro.TextWrapped = true
	plIntro:SetAttribute("ZOffset", 5)

	local plBox = Instance.new("Frame")
	plBox.Name = "PlastoBox"
	plBox.Size = UDim2.fromOffset(298, 252)
	plBox.Position = UDim2.fromOffset(4, 68)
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

	-- 3x2 Plasto shape selector buttons
	local plastoShapeBgs: { Frame } = {}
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

		local sThumb = Instance.new("ImageLabel")
		sThumb.BackgroundTransparency = 1
		sThumb:SetAttribute("ZOffset", 8)
		applyFurniThumb(sThumb, shapeSpec.iconDefId, 38, 38)
		sThumb.Parent = sBtn

		table.insert(plastoShapeBgs, sBg)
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
		cBtn.Position = UDim2.fromOffset(8 + col * 30, 144 + row * 32)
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

	-- Right preview column inside PlastoBox (1:1 with image-35.png!)
	local plStage = Instance.new("Frame")
	plStage.Size = UDim2.fromOffset(152, 128)
	plStage.Position = UDim2.fromOffset(140, 28)
	plStage.BackgroundTransparency = 1
	plStage:SetAttribute("ZOffset", 6)
	plStage.Parent = plBox

	local plastoPreviewImg = Instance.new("ImageLabel")
	plastoPreviewImg.Name = "PlastoPreview"
	plastoPreviewImg.BackgroundTransparency = 1
	plastoPreviewImg.ResampleMode = Enum.ResamplerMode.Pixelated
	plastoPreviewImg:SetAttribute("ZOffset", 7)
	plastoPreviewImg.Parent = plStage

	local plastoNameLbl = ClassicTheme.createLabel(plBox, "PlastoName", "Chair", UDim2.fromOffset(154, 16), UDim2.fromOffset(138, 164), 11, true, Color3.fromRGB(0, 0, 0))
	plastoNameLbl:SetAttribute("ZOffset", 7)
	local plastoDescLbl = ClassicTheme.createLabel(plBox, "PlastoDesc", "Hip plastic furniture", UDim2.fromOffset(154, 30), UDim2.fromOffset(138, 180), 10, false, Color3.fromRGB(32, 32, 32))
	plastoDescLbl.TextWrapped = true
	plastoDescLbl:SetAttribute("ZOffset", 7)
	local plastoPriceLbl = ClassicTheme.createLabel(plBox, "PlastoPrice", "3 Credits", UDim2.fromOffset(80, 18), UDim2.fromOffset(138, 224), 10, false, Color3.fromRGB(0, 0, 0))
	plastoPriceLbl:SetAttribute("ZOffset", 7)
	local plastoBuyBtn = makeCatalogBuyBtn(plBox, "PlastoBuyBtn", 46, UDim2.fromOffset(244, 222), 8)

	-- =========================================================================
	-- 4. TROPHIES ENGRAVED TROPHY BUILDER (1:1 match to image-36.png!)
	-- =========================================================================
	local trophiesArea = Instance.new("Frame")
	trophiesArea.Name = "TrophiesArea"
	trophiesArea.Size = UDim2.fromOffset(305, 344)
	trophiesArea.Position = UDim2.fromOffset(10, 94)
	trophiesArea.BackgroundTransparency = 1
	trophiesArea.Visible = false
	trophiesArea:SetAttribute("ZOffset", 5)
	trophiesArea.Parent = page

	local trPrevBtn = Instance.new("ImageButton")
	trPrevBtn.Name = "TrophyPrev"
	trPrevBtn.Size = UDim2.fromOffset(30, 30)
	trPrevBtn.Position = UDim2.fromOffset(4, 34)
	trPrevBtn.BackgroundTransparency = 1
	trPrevBtn.ResampleMode = Enum.ResamplerMode.Pixelated
	trPrevBtn:SetAttribute("ZOffset", 7)
	trPrevBtn.Parent = trophiesArea

	local trStage = Instance.new("Frame")
	trStage.Size = UDim2.fromOffset(74, 88)
	trStage.Position = UDim2.fromOffset(34, 6)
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
	trNextBtn.Position = UDim2.fromOffset(108, 34)
	trNextBtn.BackgroundTransparency = 1
	trNextBtn.ResampleMode = Enum.ResamplerMode.Pixelated
	trNextBtn:SetAttribute("ZOffset", 7)
	trNextBtn.Parent = trophiesArea

	-- 3 Gold / Silver / Bronze ribbon seals directly below the trophy (image-36.png!)
	local ribbonsImg = Instance.new("ImageLabel")
	ribbonsImg.Size = UDim2.fromOffset(94, 11)
	ribbonsImg.Position = UDim2.fromOffset(18, 126)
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
		sBtn.Position = UDim2.fromOffset(spec.x, 104)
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
		"Reward your Habbo friends, or yourself with one of our fabulous glittering array of bronze, silver and gold trophies.\n\nFirst choose the trophy model (click on the arrows to see all the different styles) and then the metal (click on the seal below the trophy). Type your inscription below and we'll engrave it on the trophy along with your name and today's date.",
		UDim2.fromOffset(156, 146),
		UDim2.fromOffset(146, 2),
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
		UDim2.fromOffset(6, 164),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	trNoteLbl:SetAttribute("ZOffset", 6)

	-- Rounded engraved inscription TextBox (1:1 with image-36.png!)
	local noteWrap = Instance.new("Frame")
	noteWrap.Name = "InscriptionWrap"
	noteWrap.Size = UDim2.fromOffset(296, 98)
	noteWrap.Position = UDim2.fromOffset(4, 186)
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
	trophyNoteBox.Size = UDim2.fromOffset(276, 62)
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

	local localName = if Players.LocalPlayer ~= nil then Players.LocalPlayer.Name else "Habbo"
	local sigLbl = ClassicTheme.createLabel(
		noteWrap,
		"TrophySignature",
		"- " .. localName,
		UDim2.fromOffset(140, 14),
		UDim2.fromOffset(142, 70),
		10,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Right
	)
	sigLbl:SetAttribute("ZOffset", 7)

	local sigLine = Instance.new("Frame")
	sigLine.Size = UDim2.new(1, -20, 0, 1)
	sigLine.Position = UDim2.fromOffset(10, 86)
	sigLine.BackgroundColor3 = Color3.fromRGB(148, 148, 148)
	sigLine.BorderSizePixel = 0
	sigLine:SetAttribute("ZOffset", 6)
	sigLine.Parent = noteWrap

	local trophyPriceLbl = ClassicTheme.createLabel(trophiesArea, "TrophyPrice", "15 Credits", UDim2.fromOffset(110, 18), UDim2.fromOffset(116, 304), 11, false, Color3.fromRGB(0, 0, 0), Enum.TextXAlignment.Center)
	trophyPriceLbl:SetAttribute("ZOffset", 6)
	local trophyBuyBtn = makeCatalogBuyBtn(trophiesArea, "TrophyBuyBtn", 48, UDim2.fromOffset(252, 302), 8)

	-- =========================================================================
	-- 5. STANDARD FURNITURE & RARES 2-COLUMN PAGE (1:1 match to images 30, 32, 33, 34, 37!)
	-- =========================================================================
	local furniArea = Instance.new("Frame")
	furniArea.Name = "FurniArea"
	furniArea.Size = UDim2.fromOffset(305, 344)
	furniArea.Position = UDim2.fromOffset(10, 94)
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
		UDim2.fromOffset(4, 48),
		10,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	selHdr:SetAttribute("ZOffset", 5)

	-- Fixed 3x5 (15-slot) product grid — NO scrollbar, empty slots stay clean light-gray `cat_slot` tiles!
	local gridFrame = Instance.new("Frame")
	gridFrame.Name = "ProductGrid"
	gridFrame.Size = UDim2.fromOffset(128, 212)
	gridFrame.Position = UDim2.fromOffset(4, 66)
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
	pageNavWrap.Position = UDim2.fromOffset(4, 286)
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
	prevCol.Size = UDim2.fromOffset(164, 294)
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
		UDim2.fromOffset(2, 238),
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
	stageBox.Size = UDim2.fromOffset(160, 150)
	stageBox.Position = UDim2.fromOffset(2, 16)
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
		UDim2.fromOffset(156, 16),
		UDim2.fromOffset(6, 184),
		11,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	previewName.TextTruncate = Enum.TextTruncate.AtEnd
	previewName:SetAttribute("ZOffset", 6)

	local previewDesc = ClassicTheme.createLabel(
		previewBox,
		"PreviewDesc",
		"A weighty award",
		UDim2.fromOffset(156, 36),
		UDim2.fromOffset(6, 200),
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
		_wallIdx = 1,
		_floorIdx = 1,
		_wallSwatch = wallSwatch,
		_floorSwatch = floorSwatch,
		_roomWallL = roomWallL,
		_roomWallR = roomWallR,
		_roomFloor = roomFloor,
		_spacesPreviewLbl = spacesPreviewLbl,
		_plastoShapeIdx = 1,
		_plastoColorId = "white",
		_plastoShapeBgs = plastoShapeBgs,
		_plastoColorBtns = plastoColorBtns,
		_plastoPreviewImg = plastoPreviewImg,
		_plastoNameLbl = plastoNameLbl,
		_plastoDescLbl = plastoDescLbl,
		_plastoPriceLbl = plastoPriceLbl,
		_trophyModelIdx = 1,
		_trophyMetal = "gold",
		_trophyPreviewImg = trophyPreviewImg,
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

	-- Wire Spaces stepper arrows & Buy Wall / Buy Floor buttons
	local function stepWall(delta: number)
		local n = #RoomStyles.WallOrder
		self._wallIdx = ((self._wallIdx - 1 + delta) % n) + 1
		refreshSpacesPreview(self)
	end
	local function stepFloor(delta: number)
		local n = #RoomStyles.FloorOrder
		self._floorIdx = ((self._floorIdx - 1 + delta) % n) + 1
		refreshSpacesPreview(self)
	end
	makeSmallArrowRow(spBox, 28, "Pattern", stepWall)
	makeSmallArrowRow(spBox, 48, "Colour", stepWall)
	makeSmallArrowRow(spBox, 146, "Pattern", stepFloor)
	makeSmallArrowRow(spBox, 166, "Colour", stepFloor)

	buyWallBtn.MouseButton1Click:Connect(function()
		local wallId = RoomStyles.WallOrder[self._wallIdx]
		if wallId ~= nil then
			callbacks.onApplyWall(wallId)
		end
	end)

	buyFloorBtn.MouseButton1Click:Connect(function()
		local floorId = RoomStyles.FloorOrder[self._floorIdx]
		if floorId ~= nil then
			callbacks.onApplyFloor(floorId)
		end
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
			-- Selecting a metal switches to the 3-metal Classic Habbo Trophy if currently on a single-metal model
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
