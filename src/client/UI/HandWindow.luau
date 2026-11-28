--!strict
--[[
	HandWindow.luau
	Classic Habbo V7 "My Hand" furniture inventory window (mirrors Container Hand Class.ls).
	- 9-slot (3x3) paginated inventory grid with Prev / Next arrows
	- Color-coded pixel swatch thumbnails + item title + footprint tags
	- Right-side preview panel with "Place in Room" button (starts live Ghost Placement mode)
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
	swatch: Frame,
	accent: Frame,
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
	_previewSwatch: Frame,
	_previewAccent: Frame,
	_previewName: TextLabel,
	_previewMeta: TextLabel,
	_previewDesc: TextLabel,
	_placeBtn: TextButton,
}

local HandWindow = {}
HandWindow.__index = HandWindow

local SLOTS_PER_PAGE = 9

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function applyFurniPreview(img: ImageLabel, defId: string, maxW: number, maxH: number)
	local key = defId .. "_2_0"
	if RealV7SpriteCache.getRect("furni", key) == nil then
		key = defId .. "_0_0"
	end
	local rect = RealV7SpriteCache.applySprite(img, "furni", key)
	if rect ~= nil then
		local scale = math.min(maxW / math.max(1, rect.w), maxH / math.max(1, rect.h), 1)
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
		self._previewName.Text = "Select an item"
		self._previewMeta.Text = "Click any slot in your Hand"
		self._previewDesc.Text = "Press 'Place in Room', then hover a tile in a Guest Room. Press [R] to rotate and [Esc] to cancel."
		self._previewSwatch.BackgroundColor3 = ClassicTheme.Colors.PanelInset
		self._previewAccent.Visible = false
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
	if def.interactionType ~= "none" then
		table.insert(tags, "Interactive")
	end
	self._previewMeta.Text = table.concat(tags, " · ")
	self._previewDesc.Text = def.description
	self._previewSwatch.BackgroundColor3 = Color3.fromRGB(234, 232, 224)
	self._previewAccent.Visible = false
	local prevImg = self._previewSwatch:FindFirstChild("FurniSprite")
	if prevImg == nil then
		local img = Instance.new("ImageLabel")
		img.Name = "FurniSprite"
		img.Parent = self._previewSwatch
		prevImg = img
	end
	if prevImg ~= nil and prevImg:IsA("ImageLabel") then
		applyFurniPreview(prevImg, def.defId, 60, 44)
	end
	self._placeBtn.Visible = true
end

local function renderPage(self: HandState)
	local totalItems = #self._items
	local totalPages = math.max(1, math.ceil(totalItems / SLOTS_PER_PAGE))
	self._page = math.clamp(self._page, 1, totalPages)
	self._pageLabel.Text = string.format("%d / %d", self._page, totalPages)
	self._countLabel.Text = string.format("%d item%s in Hand", totalItems, if totalItems == 1 then "" else "s")

	local startIdx = (self._page - 1) * SLOTS_PER_PAGE + 1
	local selectedStillExists = false
	for _, it in self._items do
		if it.itemId == self._selectedItemId then
			selectedStillExists = true
			break
		end
	end
	if not selectedStillExists then
		self._selectedItemId = if totalItems > 0 then self._items[startIdx].itemId else nil
	end

	for slotIdx = 1, SLOTS_PER_PAGE do
		local w = self._slots[slotIdx]
		local item = self._items[startIdx + slotIdx - 1]
		if item ~= nil then
			local def = FurniCatalog.get(item.defId)
			w.itemId = item.itemId
			w.defId = item.defId
			local isSel = (item.itemId == self._selectedItemId)
			w.btn.BackgroundColor3 = if isSel then Color3.fromRGB(255, 240, 176) else ClassicTheme.Colors.PanelInset
			w.btn.BorderColor3 = if isSel then ClassicTheme.Colors.GoldAccent else ClassicTheme.Colors.BorderDark
			w.swatch.Visible = true
			w.accent.Visible = false
			if def ~= nil then
				w.swatch.BackgroundColor3 = Color3.fromRGB(234, 232, 224)
				w.swatch.BorderSizePixel = 0
				local sImg = w.swatch:FindFirstChild("FurniSprite")
				if sImg == nil then
					local img = Instance.new("ImageLabel")
					img.Name = "FurniSprite"
					img.Parent = w.swatch
					sImg = img
				end
				if sImg ~= nil and sImg:IsA("ImageLabel") then
					applyFurniPreview(sImg, def.defId, 34, 26)
				end
				w.nameLabel.Text = def.name
			else
				w.nameLabel.Text = item.defId
			end
		else
			w.itemId = nil
			w.defId = nil
			w.btn.BackgroundColor3 = Color3.fromRGB(200, 194, 178)
			w.btn.BorderColor3 = ClassicTheme.Colors.ToolbarTopLine
			w.swatch.Visible = false
			w.accent.Visible = false
			w.nameLabel.Text = ""
		end
	end

	refreshPreview(self)
end

function HandWindow.new(windowManager: WindowManager.WindowManagerInstance, callbacks: HandCallbacks): HandWindowInstance
	local win = windowManager:createWindow({
		id = "hand",
		title = "My Hand (Inventory)",
		width = 430,
		height = 304,
		x = 24,
		y = 92,
		initiallyVisible = false,
	})

	local body = win.content

	local countLabel = ClassicTheme.createLabel(
		body,
		"CountLabel",
		"0 items in Hand",
		UDim2.fromOffset(220, 18),
		UDim2.fromOffset(8, 4),
		11,
		true
	)

	local openCatBtn = ClassicTheme.createButton(
		body,
		"OpenCatalogBtn",
		"+ Get More (Catalogue)",
		UDim2.fromOffset(146, 20),
		UDim2.new(1, -154, 0, 3),
		ClassicTheme.Colors.GoldAccent
	)
	openCatBtn.TextSize = 10

	-- Left 3x3 V7 Hand slot grid
	local slots: { SlotWidget } = {}
	for i = 0, SLOTS_PER_PAGE - 1 do
		local col = i % 3
		local row = math.floor(i / 3)
		local btn = Instance.new("TextButton")
		btn.Name = "Slot_" .. tostring(i + 1)
		btn.Size = UDim2.fromOffset(72, 66)
		btn.Position = UDim2.fromOffset(8 + col * 76, 28 + row * 70)
		btn.BackgroundColor3 = ClassicTheme.Colors.PanelInset
		btn.BorderColor3 = ClassicTheme.Colors.BorderDark
		btn.BorderSizePixel = 1
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Parent = body

		local swatch = Instance.new("Frame")
		swatch.Size = UDim2.fromOffset(34, 24)
		swatch.Position = UDim2.fromOffset(19, 8)
		swatch.BorderSizePixel = 1
		swatch.BorderColor3 = ClassicTheme.Colors.BorderDark
		swatch.Parent = btn

		local accent = Instance.new("Frame")
		accent.Size = UDim2.fromOffset(34, 6)
		accent.Position = UDim2.fromOffset(0, 18)
		accent.BorderSizePixel = 0
		accent.Parent = swatch

		local nameLabel = ClassicTheme.createLabel(
			btn,
			"Name",
			"",
			UDim2.new(1, -4, 0, 26),
			UDim2.fromOffset(2, 36),
			9,
			true,
			ClassicTheme.Colors.TextDark,
			Enum.TextXAlignment.Center
		)
		nameLabel.TextWrapped = true

		table.insert(slots, {
			btn = btn,
			swatch = swatch,
			accent = accent,
			nameLabel = nameLabel,
			itemId = nil,
			defId = nil,
		})
	end

	-- Pagination bar under 3x3 grid
	local prevBtn = ClassicTheme.createButton(body, "PrevBtn", "< Prev", UDim2.fromOffset(60, 24), UDim2.fromOffset(8, 242))
	local pageLabel = ClassicTheme.createLabel(
		body,
		"PageLabel",
		"1 / 1",
		UDim2.fromOffset(92, 24),
		UDim2.fromOffset(74, 242),
		11,
		true,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Center
	)
	local nextBtn = ClassicTheme.createButton(body, "NextBtn", "Next >", UDim2.fromOffset(60, 24), UDim2.fromOffset(172, 242))

	-- Right preview & Place card
	local previewCard = Instance.new("Frame")
	previewCard.Name = "PreviewCard"
	previewCard.Size = UDim2.fromOffset(172, 238)
	previewCard.Position = UDim2.fromOffset(244, 28)
	previewCard.BackgroundColor3 = ClassicTheme.Colors.PanelInset
	previewCard.BorderColor3 = ClassicTheme.Colors.BorderDark
	previewCard.BorderSizePixel = 1
	previewCard.Parent = body

	local previewSwatch = Instance.new("Frame")
	previewSwatch.Size = UDim2.fromOffset(74, 52)
	previewSwatch.Position = UDim2.fromOffset(49, 14)
	previewSwatch.BackgroundColor3 = ClassicTheme.Colors.PanelBg
	previewSwatch.BorderColor3 = ClassicTheme.Colors.BorderDark
	previewSwatch.BorderSizePixel = 1
	previewSwatch.Parent = previewCard

	local previewAccent = Instance.new("Frame")
	previewAccent.Size = UDim2.fromOffset(74, 14)
	previewAccent.Position = UDim2.fromOffset(0, 38)
	previewAccent.BorderSizePixel = 0
	previewAccent.Visible = false
	previewAccent.Parent = previewSwatch

	local previewName = ClassicTheme.createLabel(
		previewCard,
		"PreviewName",
		"Select an item",
		UDim2.new(1, -12, 0, 20),
		UDim2.fromOffset(6, 74),
		12,
		true,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Center
	)

	local previewMeta = ClassicTheme.createLabel(
		previewCard,
		"PreviewMeta",
		"",
		UDim2.new(1, -12, 0, 16),
		UDim2.fromOffset(6, 94),
		10,
		false,
		ClassicTheme.Colors.TextMuted,
		Enum.TextXAlignment.Center
	)

	local previewDesc = ClassicTheme.createLabel(
		previewCard,
		"PreviewDesc",
		"",
		UDim2.new(1, -14, 0, 74),
		UDim2.fromOffset(7, 114),
		10,
		false,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Left
	)
	previewDesc.TextWrapped = true
	previewDesc.TextYAlignment = Enum.TextYAlignment.Top

	local placeBtn = ClassicTheme.createButton(
		previewCard,
		"PlaceBtn",
		"Place in Room",
		UDim2.new(1, -16, 0, 28),
		UDim2.new(0, 8, 1, -36),
		ClassicTheme.Colors.ButtonPrimary
	)
	placeBtn.TextColor3 = ClassicTheme.Colors.TextLight
	placeBtn.Visible = false

	local self: HandState = {
		window = win,
		_callbacks = callbacks,
		_items = {},
		_page = 1,
		_selectedItemId = nil,
		_slots = slots,
		_pageLabel = pageLabel,
		_countLabel = countLabel,
		_previewSwatch = previewSwatch,
		_previewAccent = previewAccent,
		_previewName = previewName,
		_previewMeta = previewMeta,
		_previewDesc = previewDesc,
		_placeBtn = placeBtn,
	}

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
		self._page += 1
		renderPage(self)
	end)

	placeBtn.MouseButton1Click:Connect(function()
		for _, it in self._items do
			if it.itemId == self._selectedItemId then
				callbacks.onStartPlace(it.itemId, it.defId)
				win:hide()
				break
			end
		end
	end)

	openCatBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenCatalog()
	end)

	setmetatable(self :: any, HandWindow)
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
	self.window:destroy()
end

return HandWindow
