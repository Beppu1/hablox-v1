--!strict
--[[
	CatalogWindow.luau
	Authentic 1:1 2005-2007 Habbo Hotel Spiral-Bound Catalogue
	(exact layout & bitmaps from hh_cat_gfx_all.cst `habbo_catalogue.window` +
	hh_patch_uk.cst category headline banners + Habbo Ages 2007 Catalogue reference).
	- Left (325px): White spiral-bound notebook with real metal spiral coil binding (`cat_beam`),
	  real Sulake section headline banner (`cat_hdr_*`), "Select product:" 3-column `cat_slot`
	  thumbnail grid, right-hand full furni preview, `cat_price_box`, and [Buy] button!
	- Right (123px, offset +14px down): Attached steel-blue `#6794A7` tabbed index drawer with
	  dotted titlebar grille, real 13x13 [X] close button, and seamlessly-merging white active tab!
]]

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

type CatalogState = {
	window: WindowManager.WindowHandle,
	_callbacks: CatalogCallbacks,
	_activeTab: string,
	_selectedDefId: string?,
	_credits: number,
	_tabButtons: { [string]: TextButton },
	_headlineImg: ImageLabel,
	_frontpageArea: Frame,
	_furniArea: Frame,
	_lineIntroLabel: TextLabel,
	_teaserImg: ImageLabel,
	_teaserHint: TextLabel,
	_gridWrap: ScrollingFrame,
	_spacesScroll: ScrollingFrame,
	_previewBox: Frame,
	_previewImg: ImageLabel,
	_previewName: TextLabel,
	_previewTags: TextLabel,
	_previewDesc: TextLabel,
	_priceLabel: TextLabel,
	_balanceLabel: TextLabel,
	_buyBtn: TextButton,
	_slotBgs: { [string]: ImageLabel },
}

local CatalogWindow = {}
CatalogWindow.__index = CatalogWindow

-- Exact 2005-2007 Official Habbo Hotel Catalogue tab order (18 dedicated official pages)!
local TABS = {
	"Frontpage",
	"Habbo Club",
	"Rares",
	"Spaces",
	"Mode",
	"Area",
	"Iced",
	"Lodge",
	"Candy",
	"Plasto",
	"Bathroom",
	"Asian",
	"Rugs",
	"Plants",
	"Deco",
	"Trophies",
	"Sports",
	"Rollers",
}

local TAB_LABELS: { [string]: string } = {
	Frontpage = "Frontpage",
	["Habbo Club"] = "Habbo Club",
	Rares = "Rare Furni",
	Spaces = "Spaces",
	Mode = "Mode",
	Area = "Area",
	Iced = "Iced",
	Lodge = "Lodge",
	Candy = "Candy",
	Plasto = "Plasto",
	Bathroom = "Bathroom",
	Asian = "Asian",
	Rugs = "Rugs",
	Plants = "Plants",
	Deco = "Accessories",
	Trophies = "Trophies",
	Sports = "Sports",
	Rollers = "Rollers & Tele",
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
	Candy = "cat_teaser_love",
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
	["Habbo Club"] = "Exclusive VIP Habbo Club classics! Collect the iconic HC Sofa, Majestic Chair, Mocchamaster, Tubmaster and more.",
	Rares = "Ultra-rare 2005-2006 Habbo collectibles — Thrones, Fire-Breathing Dragons, Parasols, Silk Pillows, Bird Baths & Patches!",
	Mode = "Sleek industrial steel and cool slate upholstery — Mode is the timeless classic for modern Habbo rooms.",
	Area = "Warm natural timber and cozy cushions. Area brings relaxed living-room style to any guest room.",
	Iced = "Cool, crisp and ultra-clean! Build frosty lounges, bars and trade corners with the classic Iced collection.",
	Lodge = "Introducing the Lodge Collection... Do you appreciate the beauty of wood? For that ski lodge effect or open fire!",
	Candy = "Sweet pastel pink comfort & Valentine romance — Candy sofas, Heart Sofas, Love Screens, Ducks and Hyacinths.",
	Plasto = "Bright, bold, colourful 1970s retro plastic! Chairs, Pods, Round & Dining Tables in every classic Habbo colour.",
	Bathroom = "Rubber Duckies, Bubble Baths, Bathroom Sinks, Classic Loo Seats and glossy bathroom floor tiles!",
	Asian = "Bring timeless Far Eastern elegance to your room with the Asian Sofa, Paper Lantern, Bookcase and Oriental Screen.",
	Rugs = "Roll out the style! Soft Polar Bear Rugs, Fluffy Rugs, Lodge Carpets and vibrant woven mats for any floor.",
	Plants = "Bring your Habbo room to life with Yuccas, Bonsai Trees, Sunflowers, Cacti, Pineapple Plants and Fruit Trees!",
	Deco = "Must-have room accessories — Classic Lamps, Holodice, Plasma TVs, DJ Turntables, Fridges, Typewriters & Sci-Fi gear.",
	Trophies = "Celebrate Habbo champions with gleaming Gold, Silver, Bronze, Fish, Duck, Globe, Cup & Football Trophies!",
	Sports = "Build your own Habbo stadium! Athletics Tracks, Basketball Courts, Stadium Benches, Scoreboards & Hockey Lights.",
	Rollers = "Keep things moving with coloured Habbo Rollers, plus Phonebox, Wardrobe, Port-a-Loo & Sci-Fi Teleports!",
}

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function applyFurniSprite(img: ImageLabel, defId: string, boxW: number, boxH: number)
	local key = defId .. "_2_0"
	if RealV7SpriteCache.getRect("furni", key) == nil then
		key = defId .. "_0_0"
	end
	local rect = RealV7SpriteCache.applySprite(img, "furni", key)
	if rect ~= nil then
		local scale = math.min((boxW - 6) / math.max(1, rect.w), (boxH - 6) / math.max(1, rect.h), 1.5)
		local sw = math.max(14, math.round(rect.w * scale))
		local sh = math.max(14, math.round(rect.h * scale))
		img.Size = UDim2.fromOffset(sw, sh)
		img.Position = UDim2.fromOffset(math.floor((boxW - sw) * 0.5), math.floor((boxH - sh) * 0.5))
		img.Visible = true
	else
		img.Visible = false
	end
end

-- Crisp 1:1 official hh_furni_small.cst icon for Catalogue 38x38 grid thumbnails (fallback to room sprite)
local function applyFurniThumb(img: ImageLabel, defId: string, boxW: number, boxH: number)
	local rect = RealV7SpriteCache.applySprite(img, "furni_small", defId .. "_small")
	if rect ~= nil then
		local scale = math.min(1.0, (boxW - 4) / math.max(1, rect.w), (boxH - 4) / math.max(1, rect.h))
		local sw = math.max(12, math.round(rect.w * scale))
		local sh = math.max(12, math.round(rect.h * scale))
		img.Size = UDim2.fromOffset(sw, sh)
		img.Position = UDim2.fromOffset(math.floor((boxW - sw) * 0.5), math.floor((boxH - sh) * 0.5))
		img.Visible = true
		return
	end
	applyFurniSprite(img, defId, boxW, boxH)
end

local function refreshSelectedProduct(self: CatalogState)
	for defId, slotBg in self._slotBgs do
		local isSel = (defId == self._selectedDefId)
		RealV7SpriteCache.applySprite(slotBg, "ui_chrome", if isSel then "cat_slot_sel" else "cat_slot")
	end

	local defId = self._selectedDefId
	local def = if defId ~= nil then FurniCatalog.get(defId) else nil
	if def == nil then
		self._previewBox.Visible = false
		local teaserKey = TAB_TEASERS[self._activeTab]
		local rect = if teaserKey ~= nil then RealV7SpriteCache.applySprite(self._teaserImg, "ui_chrome", teaserKey) else nil
		if rect ~= nil then
			local scale = math.min(152 / math.max(1, rect.w), 165 / math.max(1, rect.h), 1)
			local tw = math.round(rect.w * scale)
			local th = math.round(rect.h * scale)
			self._teaserImg.Size = UDim2.fromOffset(tw, th)
			self._teaserImg.Position = UDim2.fromOffset(math.floor((160 - tw) * 0.5), 24 + math.floor((165 - th) * 0.5))
			self._teaserImg.Visible = true
		else
			self._teaserImg.Visible = false
		end
		self._teaserHint.Visible = true
		return
	end

	self._teaserImg.Visible = false
	self._teaserHint.Visible = false
	self._previewBox.Visible = true

	applyFurniSprite(self._previewImg, def.defId, 148, 126)
	self._previewName.Text = def.name
	local tags: { string } = { string.format("%dx%d", def.width, def.length) }
	if def.canSit then
		table.insert(tags, "Seat")
	elseif def.canLay then
		table.insert(tags, "Bed")
	elseif def.isRug then
		table.insert(tags, "Rug")
	elseif def.canStack then
		table.insert(tags, "Stackable")
	end
	if def.interactionType ~= "none" then
		table.insert(tags, "Interactive")
	end
	self._previewTags.Text = table.concat(tags, " · ")
	self._previewDesc.Text = def.description
	local price = def.priceCredits or 0
	self._priceLabel.Text = string.format("Cost: %d Credits", price)
	self._buyBtn.Visible = true
	local buyLbl = self._buyBtn:FindFirstChild("Label")
	if buyLbl ~= nil and buyLbl:IsA("TextLabel") then
		buyLbl.Text = string.format("Buy (%dc)", price)
	else
		self._buyBtn.Text = string.format("Buy (%dc)", price)
	end
end

local function renderTab(self: CatalogState)
	-- Update right-hand attached steel-blue drawer tabs (exact Habborator crisp white active vs #E4E4E4 idle!)
	for tabName, btn in self._tabButtons do
		local active = (tabName == self._activeTab)
		btn.BackgroundColor3 = if active then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(224, 224, 224)
		btn.TextColor3 = Color3.fromRGB(0, 0, 0)
		btn.Position = UDim2.fromOffset(if active then -1 else 1, btn.Position.Y.Offset)
		btn.Size = UDim2.fromOffset(if active then 112 else 110, 19)
	end

	local isFront = (self._activeTab == "Frontpage")
	local isSpaces = (self._activeTab == "Spaces")

	self._frontpageArea.Visible = isFront
	self._furniArea.Visible = (not isFront and not isSpaces)
	self._spacesScroll.Visible = isSpaces
	self._headlineImg.Visible = not isFront

	if isFront then
		return
	end

	-- Apply real Sulake category headline bitmap from hh_patch_uk.cst!
	local hdrKey = TAB_HEADLINES[self._activeTab] or "cat_hdr_plasto"
	local hdrRect = RealV7SpriteCache.applySprite(self._headlineImg, "ui_chrome", hdrKey)
	if hdrRect ~= nil then
		local scale = math.min(296 / math.max(1, hdrRect.w), 54 / math.max(1, hdrRect.h), 1)
		local rw = math.round(hdrRect.w * scale)
		local rh = math.round(hdrRect.h * scale)
		self._headlineImg.Size = UDim2.fromOffset(rw, rh)
		self._headlineImg.Position = UDim2.fromOffset(14 + math.floor((296 - rw) * 0.5), 34 + math.floor((54 - rh) * 0.5))
		self._headlineImg.Visible = true
	else
		self._headlineImg.Visible = false
	end

	if isSpaces then
		return
	end

	self._lineIntroLabel.Text = TAB_INTROS[self._activeTab] or "Click on the item you want for more information."

	-- Populate 3-column `cat_slot` product grid for this category
	for _, child in self._gridWrap:GetChildren() do
		child:Destroy()
	end
	table.clear(self._slotBgs)

	local items = FurniCatalog.getByCategory(self._activeTab)
	local colCount = 3
	local cellW = 40
	local cellH = 40
	local gap = 3

	for idx, def in items do
		local col = (idx - 1) % colCount
		local row = math.floor((idx - 1) / colCount)

		local cellBtn = Instance.new("TextButton")
		cellBtn.Name = "Slot_" .. def.defId
		cellBtn.Text = ""
		cellBtn.Size = UDim2.fromOffset(cellW, cellH)
		cellBtn.Position = UDim2.fromOffset(2 + col * (cellW + gap), 2 + row * (cellH + gap))
		cellBtn.BackgroundTransparency = 1
		cellBtn.BorderSizePixel = 0
		cellBtn:SetAttribute("ZOffset", 6)
		cellBtn.Parent = self._gridWrap

		local slotBg = Instance.new("ImageLabel")
		slotBg.Name = "SlotBg"
		slotBg.Size = UDim2.fromOffset(38, 38)
		slotBg.Position = UDim2.fromOffset(1, 1)
		slotBg.BackgroundTransparency = 1
		slotBg:SetAttribute("ZOffset", 6)
		RealV7SpriteCache.applySprite(slotBg, "ui_chrome", "cat_slot")
		slotBg.Parent = cellBtn
		self._slotBgs[def.defId] = slotBg

		local thumb = Instance.new("ImageLabel")
		thumb.Name = "Thumb"
		thumb.BackgroundTransparency = 1
		thumb:SetAttribute("ZOffset", 8)
		applyFurniThumb(thumb, def.defId, 38, 38)
		thumb.Parent = cellBtn

		local captureId = def.defId
		cellBtn.MouseButton1Click:Connect(function()
			self._selectedDefId = captureId
			refreshSelectedProduct(self)
		end)
	end

	local totalRows = math.max(1, math.ceil(#items / colCount))
	self._gridWrap.CanvasSize = UDim2.fromOffset(0, totalRows * (cellH + gap) + 8)
	-- Show authentic line teaser illustration first (just like Habborator lodge.gif!) until user clicks a tile!
	self._selectedDefId = nil
	refreshSelectedProduct(self)
end

function CatalogWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: CatalogCallbacks): CatalogWindowInstance
	-- Exact `habbo_catalogue.window` silhouette: 452 x 452
	local win = wm:createCustomWindow("catalog", 452, 452, 128, 34)
	local body = win.body

	-- =========================================================================
	-- RIGHT ATTACHED STEEL-BLUE TAB DRAWER (x=325..448, y=14..432)
	-- =========================================================================
	local drawerShadow = Instance.new("Frame")
	drawerShadow.Size = UDim2.fromOffset(123, 418)
	drawerShadow.Position = UDim2.fromOffset(329, 18)
	drawerShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	drawerShadow.BackgroundTransparency = 0.70
	drawerShadow.BorderSizePixel = 0
	drawerShadow:SetAttribute("ZOffset", 0)
	drawerShadow.Parent = body

	local drawer = Instance.new("Frame")
	drawer.Name = "TabDrawer"
	drawer.Size = UDim2.fromOffset(123, 418)
	drawer.Position = UDim2.fromOffset(325, 14)
	drawer.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	drawer.BorderSizePixel = 1
	drawer.BorderColor3 = Color3.fromRGB(0, 0, 0)
	drawer:SetAttribute("ZOffset", 2)
	drawer.Parent = body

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
	gM.Size = UDim2.fromOffset(100, 17)
	gM.Position = UDim2.fromOffset(2, 2)
	gM.BackgroundTransparency = 1
	gM:SetAttribute("ZOffset", 3)
	local catTile = RealV7SpriteCache.getRect("ui_chrome", "grid_tm_tile")
	if catTile ~= nil then
		RealV7SpriteCache.applyAtlasRect(gM, "ui_chrome", catTile.x, catTile.y, 100, 17)
	else
		RealV7SpriteCache.applySprite(gM, "ui_chrome", "grid_tm")
	end
	gM.Parent = drawerDrag

	local gR = Instance.new("ImageLabel")
	gR.Size = UDim2.fromOffset(17, 17)
	gR.Position = UDim2.fromOffset(102, 2)
	gR.BackgroundTransparency = 1
	gR:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gR, "ui_chrome", "grid_tr")
	gR.Parent = drawerDrag

	local dTitlePill = Instance.new("Frame")
	dTitlePill.Size = UDim2.fromOffset(66, 14)
	dTitlePill.Position = UDim2.fromOffset(16, 4)
	dTitlePill.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	dTitlePill.BorderSizePixel = 0
	dTitlePill:SetAttribute("ZOffset", 4)
	dTitlePill.Parent = drawerDrag

	local dTitle = ClassicTheme.createLabel(
		dTitlePill,
		"CatTitle",
		"Catalogue",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		10,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Center
	)
	dTitle:SetAttribute("ZOffset", 5)

	-- Real 13x13 [X] close button in top-right of attached drawer
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.Text = ""
	closeBtn.Size = UDim2.fromOffset(15, 15)
	closeBtn.Position = UDim2.new(1, -20, 0, 3)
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

	-- Stacked index tabs inside drawer
	local tabsWrap = Instance.new("Frame")
	tabsWrap.Name = "IndexTabs"
	tabsWrap.Size = UDim2.fromOffset(114, 376)
	tabsWrap.Position = UDim2.fromOffset(0, 30)
	tabsWrap.BackgroundColor3 = Color3.fromRGB(132, 162, 176)
	tabsWrap.BorderSizePixel = 1
	tabsWrap.BorderColor3 = Color3.fromRGB(56, 86, 100)
	tabsWrap:SetAttribute("ZOffset", 4)
	tabsWrap.Parent = drawer

	-- =========================================================================
	-- LEFT PANEL: WHITE SPIRAL-BOUND NOTEBOOK (`x=0..325, y=7..445`)
	-- =========================================================================
	local pageShadow = Instance.new("Frame")
	pageShadow.Size = UDim2.fromOffset(325, 438)
	pageShadow.Position = UDim2.fromOffset(4, 11)
	pageShadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	pageShadow.BackgroundTransparency = 0.70
	pageShadow.BorderSizePixel = 0
	pageShadow:SetAttribute("ZOffset", 0)
	pageShadow.Parent = body

	local page = Instance.new("Frame")
	page.Name = "SpiralNotebookPage"
	page.Size = UDim2.fromOffset(325, 438)
	page.Position = UDim2.fromOffset(0, 7)
	page.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	page.BorderSizePixel = 1
	page.BorderColor3 = Color3.fromRGB(0, 0, 0)
	page:SetAttribute("ZOffset", 3)
	page.Parent = body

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
	spiralImg:SetAttribute("ZOffset", 9)
	RealV7SpriteCache.applySprite(spiralImg, "ui_chrome", "cat_beam")
	spiralImg.Parent = spiralDrag

	local spiralSd = Instance.new("ImageLabel")
	spiralSd.Name = "SpiralShadow"
	spiralSd.Size = UDim2.fromOffset(309, 6)
	spiralSd.Position = UDim2.fromOffset(9, 23)
	spiralSd.BackgroundTransparency = 1
	spiralSd.ImageTransparency = 0.65
	spiralSd:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(spiralSd, "ui_chrome", "cat_beam_sd")
	spiralSd.Parent = page

	-- Real Sulake Category Headline Banner
	local headlineImg = Instance.new("ImageLabel")
	headlineImg.Name = "HeadlineArt"
	headlineImg.Size = UDim2.fromOffset(286, 54)
	headlineImg.Position = UDim2.fromOffset(18, 34)
	headlineImg.BackgroundTransparency = 1
	headlineImg:SetAttribute("ZOffset", 5)
	headlineImg.Parent = page

	-- =========================================================================
	-- EXACT HABBORATOR 2005-2007 CATALOGUE FRONTPAGE (`ctlg_frontpage1.window`)
	-- =========================================================================
	local frontpageArea = Instance.new("Frame")
	frontpageArea.Name = "FrontpageArea"
	frontpageArea.Size = UDim2.fromOffset(305, 404)
	frontpageArea.Position = UDim2.fromOffset(10, 30)
	frontpageArea.BackgroundTransparency = 1
	frontpageArea:SetAttribute("ZOffset", 5)
	frontpageArea.Parent = page

	local fpHero = Instance.new("ImageLabel")
	fpHero.Name = "FrontpageHero"
	fpHero.Size = UDim2.fromOffset(292, 147)
	fpHero.Position = UDim2.fromOffset(6, 4)
	fpHero.BackgroundTransparency = 1
	fpHero:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(fpHero, "ui_chrome", "cat_hdr_frontpage")
	fpHero.Parent = frontpageArea

	local starburst = Instance.new("ImageLabel")
	starburst.Name = "FunkyStarburst"
	starburst.Size = UDim2.fromOffset(140, 64)
	starburst.Position = UDim2.fromOffset(162, 108)
	starburst.BackgroundTransparency = 1
	starburst:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(starburst, "ui_chrome", "cat_starburst")
	starburst.Parent = frontpageArea

	local starTxt = ClassicTheme.createLabel(
		starburst,
		"StarText",
		"Need some Funky\nFurni for your\nHabbo room?",
		UDim2.fromOffset(116, 44),
		UDim2.fromOffset(12, 10),
		9,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	starTxt.TextWrapped = true
	starTxt:SetAttribute("ZOffset", 8)

	local fpPicPaint = Instance.new("ImageLabel")
	fpPicPaint.Name = "FrontpagePaint"
	fpPicPaint.Size = UDim2.fromOffset(80, 56)
	fpPicPaint.Position = UDim2.fromOffset(12, 198)
	fpPicPaint.BackgroundTransparency = 1
	fpPicPaint:SetAttribute("ZOffset", 6)
	local paintRect = RealV7SpriteCache.applySprite(fpPicPaint, "ui_chrome", "cat_fp_pic3")
	if paintRect ~= nil then
		fpPicPaint.Size = UDim2.fromOffset(paintRect.w, paintRect.h)
	end
	fpPicPaint.Parent = frontpageArea

	local fpBody1 = ClassicTheme.createLabel(
		frontpageArea,
		"FpBody1",
		"Need some Furni for your Habbo room? Well, you're in the right place! This Catalogue is packed FULL of funky Furni, just click the tabs on the right to browse.\n\nWe regularly add classic Furni lines, Rares and Spaces.",
		UDim2.fromOffset(196, 104),
		UDim2.fromOffset(102, 180),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	fpBody1.TextWrapped = true
	fpBody1:SetAttribute("ZOffset", 6)

	local fpBody2 = ClassicTheme.createLabel(
		frontpageArea,
		"FpBody2",
		"You need Habbo Credits to buy Furni for your room — click the Purse at the bottom of your screen to claim Daily Credits or redeem Vouchers!",
		UDim2.fromOffset(190, 76),
		UDim2.fromOffset(12, 304),
		10,
		false,
		Color3.fromRGB(0, 0, 0)
	)
	fpBody2.TextWrapped = true
	fpBody2:SetAttribute("ZOffset", 6)

	local fpPurse = Instance.new("ImageLabel")
	fpPurse.Name = "FrontpagePurse"
	fpPurse.Size = UDim2.fromOffset(54, 66)
	fpPurse.Position = UDim2.fromOffset(224, 306)
	fpPurse.BackgroundTransparency = 1
	fpPurse:SetAttribute("ZOffset", 6)
	RealV7SpriteCache.applySprite(fpPurse, "ui_chrome", "cat_fp_pic1")
	fpPurse.Parent = frontpageArea

	-- =========================================================================
	-- FURNITURE 2-COLUMN PAGE (EXACT `lodge.gif`: Intro + 3xN `cat_slot` Grid + Line Teaser/Preview)
	-- =========================================================================
	local furniArea = Instance.new("Frame")
	furniArea.Name = "FurniArea"
	furniArea.Size = UDim2.fromOffset(305, 342)
	furniArea.Position = UDim2.fromOffset(10, 90)
	furniArea.BackgroundTransparency = 1
	furniArea:SetAttribute("ZOffset", 4)
	furniArea.Parent = page

	local lineIntroLabel = ClassicTheme.createLabel(
		furniArea,
		"LineIntro",
		"",
		UDim2.fromOffset(300, 32),
		UDim2.fromOffset(2, 0),
		9,
		false,
		Color3.fromRGB(16, 16, 16)
	)
	lineIntroLabel.TextWrapped = true
	lineIntroLabel:SetAttribute("ZOffset", 5)

	local selHdr = ClassicTheme.createLabel(
		furniArea,
		"SelectHdr",
		"Select product:",
		UDim2.fromOffset(132, 16),
		UDim2.fromOffset(2, 34),
		10,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	selHdr:SetAttribute("ZOffset", 5)

	local gridWrap = Instance.new("ScrollingFrame")
	gridWrap.Name = "ProductGrid"
	gridWrap.Size = UDim2.fromOffset(136, 286)
	gridWrap.Position = UDim2.fromOffset(0, 52)
	gridWrap.BackgroundTransparency = 1
	gridWrap.BorderSizePixel = 0
	gridWrap.ScrollBarThickness = 6
	gridWrap.CanvasSize = UDim2.fromOffset(0, 0)
	gridWrap:SetAttribute("ZOffset", 5)
	gridWrap.Parent = furniArea

	-- Right Column: Teaser illustration when unselected, Product Preview + Price + Buy when selected!
	local prevCol = Instance.new("Frame")
	prevCol.Name = "PreviewCol"
	prevCol.Size = UDim2.fromOffset(160, 304)
	prevCol.Position = UDim2.fromOffset(144, 34)
	prevCol.BackgroundTransparency = 1
	prevCol:SetAttribute("ZOffset", 5)
	prevCol.Parent = furniArea

	local teaserImg = Instance.new("ImageLabel")
	teaserImg.Name = "LineTeaser"
	teaserImg.BackgroundTransparency = 1
	teaserImg.Size = UDim2.fromOffset(140, 140)
	teaserImg.Position = UDim2.fromOffset(10, 24)
	teaserImg:SetAttribute("ZOffset", 6)
	teaserImg.Parent = prevCol

	local teaserHint = ClassicTheme.createLabel(
		prevCol,
		"TeaserHint",
		"Click on the item you want\nfor more information.",
		UDim2.fromOffset(156, 36),
		UDim2.fromOffset(2, 208),
		10,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	teaserHint.TextWrapped = true
	teaserHint:SetAttribute("ZOffset", 6)

	local previewBox = Instance.new("Frame")
	previewBox.Name = "ProductPreviewBox"
	previewBox.Size = UDim2.fromScale(1, 1)
	previewBox.BackgroundTransparency = 1
	previewBox.Visible = false
	previewBox:SetAttribute("ZOffset", 5)
	previewBox.Parent = prevCol

	local stageBox = Instance.new("Frame")
	stageBox.Name = "PreviewStage"
	stageBox.Size = UDim2.fromOffset(156, 126)
	stageBox.Position = UDim2.fromOffset(2, 8)
	stageBox.BackgroundColor3 = Color3.fromRGB(242, 242, 242)
	stageBox.BorderSizePixel = 1
	stageBox.BorderColor3 = Color3.fromRGB(178, 178, 178)
	stageBox:SetAttribute("ZOffset", 5)
	stageBox.Parent = previewBox

	local previewImg = Instance.new("ImageLabel")
	previewImg.Name = "PreviewFurni"
	previewImg.BackgroundTransparency = 1
	previewImg:SetAttribute("ZOffset", 6)
	previewImg.Parent = stageBox

	local previewName = ClassicTheme.createLabel(
		previewBox,
		"PreviewName",
		"Plasto Chair",
		UDim2.fromOffset(156, 18),
		UDim2.fromOffset(2, 138),
		12,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	previewName:SetAttribute("ZOffset", 6)

	local previewTags = ClassicTheme.createLabel(
		previewBox,
		"PreviewTags",
		"1x1 · Seat",
		UDim2.fromOffset(156, 14),
		UDim2.fromOffset(2, 156),
		9,
		true,
		ClassicTheme.Colors.BlueLink
	)
	previewTags:SetAttribute("ZOffset", 6)

	local previewDesc = ClassicTheme.createLabel(
		previewBox,
		"PreviewDesc",
		"Classic 2005 furniture.",
		UDim2.fromOffset(156, 44),
		UDim2.fromOffset(2, 172),
		10,
		false,
		Color3.fromRGB(64, 64, 64)
	)
	previewDesc.TextWrapped = true
	previewDesc:SetAttribute("ZOffset", 6)

	-- Real `cat_price_box` (156x34)
	local priceWrap = Instance.new("Frame")
	priceWrap.Name = "PriceWrap"
	priceWrap.Size = UDim2.fromOffset(156, 34)
	priceWrap.Position = UDim2.fromOffset(2, 222)
	priceWrap.BackgroundTransparency = 1
	priceWrap:SetAttribute("ZOffset", 5)
	priceWrap.Parent = previewBox

	local priceBg = Instance.new("ImageLabel")
	priceBg.Size = UDim2.fromOffset(156, 34)
	priceBg.BackgroundTransparency = 1
	priceBg:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(priceBg, "ui_chrome", "cat_price_box")
	priceBg.Parent = priceWrap

	local priceLabel = ClassicTheme.createLabel(
		priceWrap,
		"PriceLabel",
		"Cost: 3 Credits",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		11,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	priceLabel:SetAttribute("ZOffset", 6)

	local buyBtn = ClassicTheme.createRealButton(
		previewBox,
		"BuyBtn",
		"Buy",
		156,
		UDim2.fromOffset(2, 260),
		6
	)

	local balanceLabel = ClassicTheme.createLabel(
		previewBox,
		"BalanceLbl",
		"Your Purse: 200 Credits",
		UDim2.fromOffset(156, 14),
		UDim2.fromOffset(2, 286),
		9,
		true,
		ClassicTheme.Colors.GoldDark,
		Enum.TextXAlignment.Center
	)
	balanceLabel:SetAttribute("ZOffset", 6)

	-- =========================================================================
	-- SPACES TAB (8 Classic Wallpapers + 8 Classic Floors)
	-- =========================================================================
	local spacesScroll = Instance.new("ScrollingFrame")
	spacesScroll.Name = "SpacesScroll"
	spacesScroll.Size = UDim2.fromOffset(305, 336)
	spacesScroll.Position = UDim2.fromOffset(10, 94)
	spacesScroll.BackgroundColor3 = Color3.fromRGB(248, 248, 248)
	spacesScroll.BorderSizePixel = 1
	spacesScroll.BorderColor3 = Color3.fromRGB(186, 186, 186)
	spacesScroll.ScrollBarThickness = 8
	spacesScroll.CanvasSize = UDim2.fromOffset(0, (#RoomStyles.WallOrder + #RoomStyles.FloorOrder) * 36 + 68)
	spacesScroll.Visible = false
	spacesScroll:SetAttribute("ZOffset", 5)
	spacesScroll.Parent = page

	local spLayout = Instance.new("UIListLayout")
	spLayout.Padding = UDim.new(0, 4)
	spLayout.SortOrder = Enum.SortOrder.LayoutOrder
	spLayout.Parent = spacesScroll

	local wallHdr = ClassicTheme.createLabel(
		spacesScroll,
		"WallHdr",
		"  Classic Wallpapers (Guest Room)",
		UDim2.new(1, -12, 0, 20),
		UDim2.fromOffset(0, 0),
		10,
		true,
		ClassicTheme.Colors.TitleBarBg
	)
	wallHdr.LayoutOrder = 1
	wallHdr:SetAttribute("ZOffset", 6)

	for idx, wallId in RoomStyles.WallOrder do
		local wp = RoomStyles.WallStyles[wallId]
		local wpPal = RoomStyles.getWallPalette(wallId)
		local row = Instance.new("Frame")
		row.Name = "Wall_" .. wallId
		row.Size = UDim2.new(1, -12, 0, 32)
		row.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		row.BorderColor3 = Color3.fromRGB(0, 0, 0)
		row.BorderSizePixel = 1
		row.LayoutOrder = 10 + idx
		row:SetAttribute("ZOffset", 6)
		row.Parent = spacesScroll

		local swR = Instance.new("Frame")
		swR.Size = UDim2.fromOffset(20, 22)
		swR.Position = UDim2.fromOffset(5, 5)
		swR.BackgroundColor3 = rgb(wpPal.rightRGB)
		swR.BorderColor3 = Color3.fromRGB(0, 0, 0)
		swR.BorderSizePixel = 1
		swR:SetAttribute("ZOffset", 7)
		swR.Parent = row

		local swL = Instance.new("Frame")
		swL.Size = UDim2.fromOffset(10, 22)
		swL.Position = UDim2.fromOffset(25, 5)
		swL.BackgroundColor3 = rgb(wpPal.leftRGB)
		swL.BorderColor3 = Color3.fromRGB(0, 0, 0)
		swL.BorderSizePixel = 1
		swL:SetAttribute("ZOffset", 7)
		swL.Parent = row

		local lbl = ClassicTheme.createLabel(row, "Title", wp.name, UDim2.fromOffset(168, 22), UDim2.fromOffset(42, 5), 10, true)
		lbl:SetAttribute("ZOffset", 7)

		local applyBtn = ClassicTheme.createButton(
			row,
			"ApplyWall",
			"Apply",
			UDim2.fromOffset(64, 22),
			UDim2.new(1, -69, 0, 5),
			ClassicTheme.Colors.ButtonPrimary,
			ClassicTheme.Colors.TextLight
		)
		applyBtn.TextSize = 10
		applyBtn:SetAttribute("ZOffset", 7)
		applyBtn.MouseButton1Click:Connect(function()
			callbacks.onApplyWall(wallId)
		end)
	end

	local floorHdr = ClassicTheme.createLabel(
		spacesScroll,
		"FloorHdr",
		"  Classic Floors & Tiles (Guest Room)",
		UDim2.new(1, -12, 0, 20),
		UDim2.fromOffset(0, 0),
		10,
		true,
		ClassicTheme.Colors.TitleBarBg
	)
	floorHdr.LayoutOrder = 100
	floorHdr:SetAttribute("ZOffset", 6)

	for idx, floorId in RoomStyles.FloorOrder do
		local fs = RoomStyles.FloorStyles[floorId]
		local row = Instance.new("Frame")
		row.Name = "Floor_" .. floorId
		row.Size = UDim2.new(1, -12, 0, 32)
		row.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		row.BorderColor3 = Color3.fromRGB(0, 0, 0)
		row.BorderSizePixel = 1
		row.LayoutOrder = 110 + idx
		row:SetAttribute("ZOffset", 6)
		row.Parent = spacesScroll

		local swA = Instance.new("Frame")
		swA.Size = UDim2.fromOffset(15, 22)
		swA.Position = UDim2.fromOffset(5, 5)
		swA.BackgroundColor3 = rgb(fs.topRGB)
		swA.BorderColor3 = Color3.fromRGB(0, 0, 0)
		swA.BorderSizePixel = 1
		swA:SetAttribute("ZOffset", 7)
		swA.Parent = row

		local swB = Instance.new("Frame")
		swB.Size = UDim2.fromOffset(15, 22)
		swB.Position = UDim2.fromOffset(20, 5)
		swB.BackgroundColor3 = rgb(fs.altTopRGB)
		swB.BorderColor3 = Color3.fromRGB(0, 0, 0)
		swB.BorderSizePixel = 1
		swB:SetAttribute("ZOffset", 7)
		swB.Parent = row

		local lbl = ClassicTheme.createLabel(row, "Title", fs.name, UDim2.fromOffset(168, 22), UDim2.fromOffset(42, 5), 10, true)
		lbl:SetAttribute("ZOffset", 7)

		local applyBtn = ClassicTheme.createButton(
			row,
			"ApplyFloor",
			"Apply",
			UDim2.fromOffset(64, 22),
			UDim2.new(1, -69, 0, 5),
			ClassicTheme.Colors.ButtonPrimary,
			ClassicTheme.Colors.TextLight
		)
		applyBtn.TextSize = 10
		applyBtn:SetAttribute("ZOffset", 7)
		applyBtn.MouseButton1Click:Connect(function()
			callbacks.onApplyFloor(floorId)
		end)
	end

	-- Create all 18 official right-hand Habbo Hotel Catalogue index tabs (18 x 20px = 360px inside 376px drawer!)
	local tabButtons: { [string]: TextButton } = {}
	for idx, tabName in TABS do
		local tb = Instance.new("TextButton")
		tb.Name = "Tab_" .. tabName
		tb.Text = "  " .. (TAB_LABELS[tabName] or tabName)
		tb.Size = UDim2.fromOffset(109, 19)
		tb.Position = UDim2.fromOffset(2, 4 + (idx - 1) * 20)
		tb.BackgroundColor3 = Color3.fromRGB(168, 194, 206)
		tb.BorderColor3 = Color3.fromRGB(78, 110, 124)
		tb.BorderSizePixel = 1
		tb.Font = ClassicTheme.FontBold
		tb.TextSize = 10
		tb.TextColor3 = Color3.fromRGB(28, 48, 58)
		tb.TextXAlignment = Enum.TextXAlignment.Left
		tb.AutoButtonColor = true
		tb:SetAttribute("ZOffset", 6)
		tb.Parent = tabsWrap
		tabButtons[tabName] = tb
	end

	local self: CatalogState = {
		window = win,
		_callbacks = callbacks,
		_activeTab = "Frontpage",
		_selectedDefId = nil,
		_credits = 200,
		_tabButtons = tabButtons,
		_headlineImg = headlineImg,
		_frontpageArea = frontpageArea,
		_furniArea = furniArea,
		_lineIntroLabel = lineIntroLabel,
		_teaserImg = teaserImg,
		_teaserHint = teaserHint,
		_gridWrap = gridWrap,
		_spacesScroll = spacesScroll,
		_previewBox = previewBox,
		_previewImg = previewImg,
		_previewName = previewName,
		_previewTags = previewTags,
		_previewDesc = previewDesc,
		_priceLabel = priceLabel,
		_balanceLabel = balanceLabel,
		_buyBtn = buyBtn,
		_slotBgs = {},
	}
	setmetatable(self :: any, CatalogWindow)

	for tabName, btn in tabButtons do
		btn.MouseButton1Click:Connect(function()
			self._activeTab = tabName
			renderTab(self)
		end)
	end

	buyBtn.MouseButton1Click:Connect(function()
		if self._selectedDefId ~= nil then
			callbacks.onAcquireFurni(self._selectedDefId)
		end
	end)

	renderTab(self)
	return (self :: any) :: CatalogWindowInstance
end

function CatalogWindow.setCredits(self: CatalogState, credits: number)
	self._credits = credits
	self._balanceLabel.Text = string.format("Your Purse: %d Credits", credits)
	refreshSelectedProduct(self)
end

function CatalogWindow.toggle(self: CatalogState)
	self.window:toggle()
end

function CatalogWindow.show(self: CatalogState)
	self.window:show()
end

function CatalogWindow.hide(self: CatalogState)
	self.window:hide()
end

function CatalogWindow.destroy(self: CatalogState)
	self.window.root:Destroy()
end

return CatalogWindow
