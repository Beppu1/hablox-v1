--!strict
--[[
	HandWindow.luau
	Authentic 1:1 2005-2006 Habbo Hotel Giant Hand Inventory
	(exact visual concept & bitmaps from hh_room.cst `room_hand_2` + `habbo_hand_buttons.window`).
	- Renders the real 337x176 pixel-art Giant Habbo Hand holding your furniture!
	- 9-slot (3x3) paginated furniture tray resting cleanly on the Giant Hand
	- Right-hand compact item preview & [Place in Room] / [Catalogue] controls
	- Exact bottom `habbo_hand_buttons.window` strip: [Prev] [1 / N] [Next] [Close]
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local FurniCatalog = require(Shared.Furniture.FurniCatalog)
local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type HandCallbacks = {
	onStartPlace: (itemId: string, defId: string) -> (),
	onOpenCatalog: () -> (),
}

export type HandWindowInstance = {
	window: WindowManager.ManagedWindow,
	setItems: (self: HandWindowInstance, items: { any }) -> (),
	toggle: (self: HandWindowInstance) -> (),
	show: (self: HandWindowInstance) -> (),
	hide: (self: HandWindowInstance) -> (),
	destroy: (self: HandWindowInstance) -> (),
}

type SlotWidget = {
	btn: TextButton,
	sprite: ImageLabel,
	nameLabel: TextLabel,
	itemId: string?,
	defId: string?,
}

type HandState = {
	window: WindowManager.ManagedWindow,
	_callbacks: HandCallbacks,
	_items: { any },
	_page: number,
	_selectedItemId: string?,
	_slots: { SlotWidget },
	_pageLabel: TextLabel,
	_countLabel: TextLabel,
	_previewImg: ImageLabel,
	_previewName: TextLabel,
	_previewMeta: TextLabel,
	_previewDesc: TextLabel,
	_placeBtn: TextButton,
}

local HandWindow = {}
HandWindow.__index = HandWindow

local SLOTS_PER_PAGE = 9

local function applyFurniPreview(img: ImageLabel, defId: string, maxW: number, maxH: number)
	local key = defId .. "_2_0"
	if RealV7SpriteCache.getRect("furni", key) == nil then
		key = defId .. "_0_0"
	end
	local rect = RealV7SpriteCache.applySprite(img, "furni", key)
	if rect ~= nil then
		local scale = math.min((maxW - 4) / math.max(1, rect.w), (maxH - 4) / math.max(1, rect.h), 1.2)
		local sw = math.max(14, math.round(rect.w * scale))
		local sh = math.max(14, math.round(rect.h * scale))
		img.Size = UDim2.fromOffset(sw, sh)
		img.Position = UDim2.fromOffset(math.floor((maxW - sw) * 0.5), math.floor((maxH - sh) * 0.5))
		img.Visible = true
	else
		img.Visible = false
	end
end

local function refreshPreview(self: HandState)
	local selItem: any = nil
	for _, item in self._items do
		if item.itemId == self._selectedItemId then
			selItem = item
			break
		end
	end
	if selItem == nil then
		self._previewName.Text = "Your Giant Hand"
		self._previewMeta.Text = "Empty or nothing selected"
		self._previewDesc.Text = "Buy furniture from the Habbo Catalogue, then select an item and click 'Place in Room'."
		self._previewImg.Visible = false
		self._placeBtn.Visible = false
		return
	end

	local def = FurniCatalog.get(selItem.defId)
	if def == nil then
		self._placeBtn.Visible = false
		return
	end

	self._previewName.Text = def.name
	local tags: { string } = { string.format("%dx%d", def.width, def.length), def.category }
	if def.canSit then
		table.insert(tags, "Seat")
	elseif def.canLay then
		table.insert(tags, "Bed")
	elseif def.isRug then
		table.insert(tags, "Rug")
	elseif def.canStack then
		table.insert(tags, "Stackable")
	end
	self._previewMeta.Text = table.concat(tags, " · ")
	self._previewDesc.Text = def.description
	applyFurniPreview(self._previewImg, def.defId, 134, 58)
	self._placeBtn.Visible = true
end

local function renderPage(self: HandState)
	local totalItems = #self._items
	local totalPages = math.max(1, math.ceil(totalItems / SLOTS_PER_PAGE))
	self._page = math.clamp(self._page, 1, totalPages)
	self._pageLabel.Text = string.format("%d / %d", self._page, totalPages)
	self._countLabel.Text = string.format("My Hand (%d item%s)", totalItems, if totalItems == 1 then "" else "s")

	local startIdx = (self._page - 1) * SLOTS_PER_PAGE + 1
	local selectedStillExists = false
	for _, it in self._items do
		if it.itemId == self._selectedItemId then
			selectedStillExists = true
			break
		end
	end
	if not selectedStillExists then
		self._selectedItemId = if totalItems > 0 and self._items[startIdx] ~= nil then self._items[startIdx].itemId else nil
	end

	for slotIdx = 1, SLOTS_PER_PAGE do
		local w = self._slots[slotIdx]
		local item = self._items[startIdx + slotIdx - 1]
		if item ~= nil then
			local def = FurniCatalog.get(item.defId)
			local isSelected = (item.itemId == self._selectedItemId)
			w.itemId = item.itemId
			w.defId = item.defId
			w.btn.BackgroundColor3 = if isSelected
				then Color3.fromRGB(255, 232, 132)
				else Color3.fromRGB(246, 240, 224)
			w.btn.BackgroundTransparency = if isSelected then 0.08 else 0.25
			w.btn.BorderColor3 = if isSelected then Color3.fromRGB(0, 0, 0) else Color3.fromRGB(132, 92, 56)
			w.nameLabel.Text = if def ~= nil then def.name else item.defId
			w.nameLabel.Visible = true
			applyFurniPreview(w.sprite, item.defId, 68, 36)
		else
			w.itemId = nil
			w.defId = nil
			w.btn.BackgroundColor3 = Color3.fromRGB(232, 206, 174)
			w.btn.BackgroundTransparency = 0.65
			w.btn.BorderColor3 = Color3.fromRGB(152, 114, 78)
			w.nameLabel.Visible = false
			w.sprite.Visible = false
		end
	end

	refreshPreview(self)
end

function HandWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: HandCallbacks): HandWindowInstance
	-- Exact classic Giant Hand silhouette in bottom-left above bottom bar
	local win = wm:createCustomWindow("hand", 456, 244, 18, 250)
	local body = win.body

	-- Subtle floating top header pill for dragging Giant Hand
	local dragHdr = ClassicTheme.createPanel(
		body,
		"HandDragHdr",
		UDim2.fromOffset(230, 20),
		UDim2.fromOffset(10, 0),
		ClassicTheme.Colors.TitleBarBg
	)
	dragHdr.Active = true
	dragHdr:SetAttribute("ZOffset", 6)
	win:attachDragHandle(dragHdr)

	local countLabel = ClassicTheme.createLabel(
		dragHdr,
		"CountLbl",
		"My Hand (0 items)",
		UDim2.new(1, -12, 1, 0),
		UDim2.fromOffset(6, 0),
		10,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Left
	)
	countLabel:SetAttribute("ZOffset", 7)

	-- =========================================================================
	-- REAL 337x176 GIANT PIXEL-ART HABBO HAND (`hh_room.cst` :: `room_hand_2`)!
	-- =========================================================================
	local handArt = Instance.new("ImageLabel")
	handArt.Name = "GiantHandSprite"
	handArt.Size = UDim2.fromOffset(337, 176)
	handArt.Position = UDim2.fromOffset(0, 42)
	handArt.BackgroundTransparency = 1
	handArt:SetAttribute("ZOffset", 2)
	RealV7SpriteCache.applySprite(handArt, "ui_chrome", "room_hand")
	handArt.Parent = body

	-- 3x3 Furniture Grid resting right over the Giant Hand's palm!
	local slots: { SlotWidget } = {}
	for idx = 1, SLOTS_PER_PAGE do
		local col = (idx - 1) % 3
		local row = math.floor((idx - 1) / 3)
		local bx = 14 + col * 76
		local by = 26 + row * 56

		local btn = Instance.new("TextButton")
		btn.Name = "Slot_" .. tostring(idx)
		btn.Text = ""
		btn.Size = UDim2.fromOffset(72, 52)
		btn.Position = UDim2.fromOffset(bx, by)
		btn.BackgroundColor3 = Color3.fromRGB(246, 240, 224)
		btn.BackgroundTransparency = 0.25
		btn.BorderColor3 = Color3.fromRGB(132, 92, 56)
		btn.BorderSizePixel = 1
		btn.AutoButtonColor = true
		btn:SetAttribute("ZOffset", 4)
		btn.Parent = body

		local sprite = Instance.new("ImageLabel")
		sprite.Name = "FurniSprite"
		sprite.BackgroundTransparency = 1
		sprite.Visible = false
		sprite:SetAttribute("ZOffset", 5)
		sprite.Parent = btn

		local nameLabel = ClassicTheme.createLabel(
			btn,
			"Name",
			"",
			UDim2.new(1, -4, 0, 12),
			UDim2.new(0, 2, 1, -13),
			8,
			true,
			Color3.fromRGB(24, 24, 24),
			Enum.TextXAlignment.Center
		)
		nameLabel:SetAttribute("ZOffset", 6)

		table.insert(slots, {
			btn = btn,
			sprite = sprite,
			nameLabel = nameLabel,
			itemId = nil,
			defId = nil,
		})
	end

	-- Right-hand classic V7 preview & action card
	local sideCard = ClassicTheme.createPanel(
		body,
		"PreviewCard",
		UDim2.fromOffset(192, 186),
		UDim2.fromOffset(254, 22),
		ClassicTheme.Colors.WindowBg
	)
	sideCard:SetAttribute("ZOffset", 5)

	local prevStage = ClassicTheme.createPanel(
		sideCard,
		"PreviewStage",
		UDim2.fromOffset(176, 60),
		UDim2.fromOffset(8, 8),
		Color3.fromRGB(255, 255, 255)
	)
	prevStage:SetAttribute("ZOffset", 6)

	local previewImg = Instance.new("ImageLabel")
	previewImg.Name = "PreviewImg"
	previewImg.BackgroundTransparency = 1
	previewImg:SetAttribute("ZOffset", 7)
	previewImg.Parent = prevStage

	local previewName = ClassicTheme.createLabel(
		sideCard,
		"PreviewName",
		"Your Giant Hand",
		UDim2.new(1, -16, 0, 16),
		UDim2.fromOffset(8, 72),
		11,
		true
	)
	previewName:SetAttribute("ZOffset", 6)

	local previewMeta = ClassicTheme.createLabel(
		sideCard,
		"PreviewMeta",
		"",
		UDim2.new(1, -16, 0, 13),
		UDim2.fromOffset(8, 88),
		9,
		true,
		ClassicTheme.Colors.BlueLink
	)
	previewMeta:SetAttribute("ZOffset", 6)

	local previewDesc = ClassicTheme.createLabel(
		sideCard,
		"PreviewDesc",
		"",
		UDim2.new(1, -16, 0, 28),
		UDim2.fromOffset(8, 102),
		9,
		false,
		ClassicTheme.Colors.TextMuted
	)
	previewDesc.TextWrapped = true
	previewDesc:SetAttribute("ZOffset", 6)

	local placeBtn = ClassicTheme.createButton(
		sideCard,
		"PlaceBtn",
		"Place in Room",
		UDim2.new(1, -16, 0, 24),
		UDim2.fromOffset(8, 134),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	placeBtn:SetAttribute("ZOffset", 6)

	local shopBtn = ClassicTheme.createButton(
		sideCard,
		"ShopBtn",
		"Open Catalogue",
		UDim2.new(1, -16, 0, 20),
		UDim2.fromOffset(8, 161),
		ClassicTheme.Colors.GoldAccent
	)
	shopBtn.TextSize = 10
	shopBtn:SetAttribute("ZOffset", 6)

	-- =========================================================================
	-- EXACT `habbo_hand_buttons.window` BOTTOM CONTROLS ([Prev] [1/1] [Next] [Close])
	-- =========================================================================
	local prevBtn = ClassicTheme.createButton(body, "PrevBtn", "< Prev", UDim2.fromOffset(56, 20), UDim2.fromOffset(186, 214))
	prevBtn.TextSize = 10
	prevBtn:SetAttribute("ZOffset", 7)

	local pageLabel = ClassicTheme.createLabel(
		body,
		"PageLbl",
		"1 / 1",
		UDim2.fromOffset(48, 20),
		UDim2.fromOffset(244, 214),
		10,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	pageLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	pageLabel.TextStrokeTransparency = 0
	pageLabel:SetAttribute("ZOffset", 7)

	local nextBtn = ClassicTheme.createButton(body, "NextBtn", "Next >", UDim2.fromOffset(56, 20), UDim2.fromOffset(294, 214))
	nextBtn.TextSize = 10
	nextBtn:SetAttribute("ZOffset", 7)

	local closeBtn = ClassicTheme.createButton(body, "CloseBtn", "Close", UDim2.fromOffset(78, 20), UDim2.fromOffset(368, 214))
	closeBtn.TextSize = 10
	closeBtn:SetAttribute("ZOffset", 7)

	local self: HandState = {
		window = win,
		_callbacks = callbacks,
		_items = {},
		_page = 1,
		_selectedItemId = nil,
		_slots = slots,
		_pageLabel = pageLabel,
		_countLabel = countLabel,
		_previewImg = previewImg,
		_previewName = previewName,
		_previewMeta = previewMeta,
		_previewDesc = previewDesc,
		_placeBtn = placeBtn,
	}
	setmetatable(self :: any, HandWindow)

	for _, slot in slots do
		slot.btn.MouseButton1Click:Connect(function()
			if slot.itemId ~= nil then
				self._selectedItemId = slot.itemId
				renderPage(self)
			end
		end)
	end

	prevBtn.MouseButton1Click:Connect(function()
		self._page = math.max(1, self._page - 1)
		renderPage(self)
	end)
	nextBtn.MouseButton1Click:Connect(function()
		local totalPages = math.max(1, math.ceil(#self._items / SLOTS_PER_PAGE))
		self._page = math.min(totalPages, self._page + 1)
		renderPage(self)
	end)
	closeBtn.MouseButton1Click:Connect(function()
		win:hide()
	end)

	placeBtn.MouseButton1Click:Connect(function()
		for _, item in self._items do
			if item.itemId == self._selectedItemId then
				callbacks.onStartPlace(item.itemId, item.defId)
				return
			end
		end
	end)

	shopBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenCatalog()
	end)

	renderPage(self)
	return (self :: any) :: HandWindowInstance
end

function HandWindow.setItems(self: HandState, items: { any })
	self._items = items
	renderPage(self)
end

function HandWindow.toggle(self: HandState)
	self.window:toggle()
end

function HandWindow.show(self: HandState)
	self.window:show()
end

function HandWindow.hide(self: HandState)
	self.window:hide()
end

function HandWindow.destroy(self: HandState)
	self.window.root:Destroy()
end

return HandWindow
