--!strict
--[[
	HandWindow.luau
	100% Authentic 2005-2006 Habbo Hotel Giant Hand Inventory
	(exact layout & palm slot coordinates from hh_room.cst `habbo_hand.visual` + `habbo_hand_buttons.window`).
	Matches reference image-4.png:
	  - Emerges cleanly from the TOP-RIGHT corner of the screen with ZERO blue titlebar & ZERO beige grid boxes!
	  - Renders the real 337x176 Giant Habbo Hand (`room_hand`) with up to 9 furniture sprites resting directly
	    on the open palm & fingers at Sulake's exact coordinates!
	  - Authentic rounded pill controls: [<<<] [>>>] [Place] [Close] + crisp selected item caption!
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
	highlight: Frame,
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
	_namePillLabel: TextLabel,
	_placeBtn: TextButton,
	_lastClickTime: number,
	_lastClickId: string?,
}

local HandWindow = {}
HandWindow.__index = HandWindow

local SLOTS_PER_PAGE = 9

-- Exact Sulake `habbo_hand.visual` 9 palm & finger coordinates on the Giant Hand!
local PALM_SLOTS: { { number } } = {
	{ 118, 66 },
	{ 152, 80 },
	{ 186, 94 },
	{ 92, 84 },
	{ 124, 100 },
	{ 156, 116 },
	{ 66, 102 },
	{ 96, 118 },
	{ 126, 134 },
}

local function applyFurniOnPalm(img: ImageLabel, defId: string)
	local key = defId .. "_2_0"
	if RealV7SpriteCache.getRect("furni", key) == nil then
		key = defId .. "_0_0"
	end
	local rect = RealV7SpriteCache.applySprite(img, "furni", key)
	if rect ~= nil then
		local scale = math.min(44 / math.max(1, rect.w), 44 / math.max(1, rect.h), 0.78)
		local sw = math.max(16, math.round(rect.w * scale))
		local sh = math.max(16, math.round(rect.h * scale))
		img.Size = UDim2.fromOffset(sw, sh)
		img.Position = UDim2.fromOffset(math.floor((48 - sw) * 0.5), math.max(0, 44 - sh))
		img.Visible = true
	else
		img.Visible = false
	end
end

local function refreshSelectionBanner(self: HandState)
	local selItem: any = nil
	for _, item in self._items do
		if item.itemId == self._selectedItemId then
			selItem = item
			break
		end
	end
	if selItem == nil then
		if #self._items == 0 then
			self._namePillLabel.Text = "Your Hand is empty (open Catalogue!)"
		else
			self._namePillLabel.Text = string.format("Click an item on your Hand (%d)", #self._items)
		end
		self._placeBtn.Visible = false
		return
	end
	local def = FurniCatalog.get(selItem.defId)
	if def == nil then
		self._placeBtn.Visible = false
		return
	end
	self._namePillLabel.Text = def.name
	self._placeBtn.Visible = true
end

local function refreshGrid(self: HandState)
	local totalPages = math.max(1, math.ceil(#self._items / SLOTS_PER_PAGE))
	if self._page > totalPages then
		self._page = totalPages
	end
	if self._page < 1 then
		self._page = 1
	end

	self._pageLabel.Text = string.format("%d/%d", self._page, totalPages)

	local stillExists = false
	for _, item in self._items do
		if item.itemId == self._selectedItemId then
			stillExists = true
			break
		end
	end
	if not stillExists then
		self._selectedItemId = if #self._items > 0 then self._items[1].itemId else nil
	end

	local startIdx = (self._page - 1) * SLOTS_PER_PAGE + 1
	for i = 1, SLOTS_PER_PAGE do
		local slot = self._slots[i]
		local item = self._items[startIdx + i - 1]
		if item ~= nil then
			local def = FurniCatalog.get(item.defId)
			slot.itemId = item.itemId
			slot.defId = item.defId
			if def ~= nil then
				applyFurniOnPalm(slot.sprite, def.defId)
			else
				slot.sprite.Visible = false
			end
			slot.btn.Visible = true
			slot.highlight.Visible = (item.itemId == self._selectedItemId)
		else
			slot.itemId = nil
			slot.defId = nil
			slot.sprite.Visible = false
			slot.btn.Visible = false
			slot.highlight.Visible = false
		end
	end

	refreshSelectionBanner(self)
end

function HandWindow.new(windowManager: WindowManager.WindowManagerInstance, callbacks: HandCallbacks): HandWindowInstance
	-- Borderless floating Giant Hand anchored flush to TOP-RIGHT (1:1 image-4.png!)
	local win = windowManager:createCustomWindow("hand", 344, 224, 640, 4)
	-- Pin neatly to top-right corner of any viewport
	win.root.Position = UDim2.new(1, -348, 0, 4)

	local body = win.body

	-- =========================================================================
	-- REAL 337x176 GIANT PIXEL-ART HABBO HAND (`hh_room.cst` :: `room_hand_2`)!
	-- =========================================================================
	local handArt = Instance.new("ImageLabel")
	handArt.Name = "GiantHandSprite"
	handArt.Size = UDim2.fromOffset(337, 176)
	handArt.Position = UDim2.fromOffset(7, 20)
	handArt.BackgroundTransparency = 1
	handArt.Active = true
	handArt:SetAttribute("ZOffset", 2)
	RealV7SpriteCache.applySprite(handArt, "ui_chrome", "room_hand")
	handArt.Parent = body
	win:attachDragHandle(handArt)

	-- =========================================================================
	-- 9 TRANSPARENT PALM SLOTS AT EXACT `habbo_hand.visual` COORDINATES!
	-- Items sit DIRECTLY on the Giant Hand's palm & fingers (ZERO beige boxes!)
	-- =========================================================================
	local slots: { SlotWidget } = {}
	for idx = 1, SLOTS_PER_PAGE do
		local pos = PALM_SLOTS[idx]
		local bx = pos[1] - 24
		local by = pos[2] - 22

		local btn = Instance.new("TextButton")
		btn.Name = "Slot_" .. tostring(idx)
		btn.Text = ""
		btn.Size = UDim2.fromOffset(48, 48)
		btn.Position = UDim2.fromOffset(bx, by)
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn.AutoButtonColor = false
		btn.Visible = false
		btn:SetAttribute("ZOffset", 4 + idx)
		btn.Parent = body

		local highlight = Instance.new("Frame")
		highlight.Name = "SelGlow"
		highlight.Size = UDim2.fromOffset(44, 44)
		highlight.Position = UDim2.fromOffset(2, 2)
		highlight.BackgroundColor3 = Color3.fromRGB(255, 224, 96)
		highlight.BackgroundTransparency = 0.68
		highlight.BorderColor3 = Color3.fromRGB(255, 200, 40)
		highlight.BorderSizePixel = 1
		highlight.Visible = false
		highlight:SetAttribute("ZOffset", 4 + idx)
		highlight.Parent = btn

		local sprite = Instance.new("ImageLabel")
		sprite.Name = "FurniSprite"
		sprite.BackgroundTransparency = 1
		sprite.Visible = false
		sprite:SetAttribute("ZOffset", 5 + idx)
		sprite.Parent = btn

		table.insert(slots, {
			btn = btn,
			sprite = sprite,
			highlight = highlight,
			itemId = nil,
			defId = nil,
		})
	end

	-- =========================================================================
	-- TOP-RIGHT AUTHENTIC `habbo_hand_buttons.window` ROUNDED PILLS (image-4.png!)
	-- [<<<] [1/1] [>>>] [Place] [Close]
	-- =========================================================================
	local prevBtn = ClassicTheme.createPillButton(body, "PrevPage", "<<<", 42, UDim2.fromOffset(102, 2), nil, 24)
	local pageLabel = ClassicTheme.createLabel(
		body,
		"PageLabel",
		"1/1",
		UDim2.fromOffset(30, 17),
		UDim2.fromOffset(146, 2),
		10,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	pageLabel:SetAttribute("ZOffset", 24)
	local nextBtn = ClassicTheme.createPillButton(body, "NextPage", ">>>", 42, UDim2.fromOffset(178, 2), nil, 24)
	local placeBtn = ClassicTheme.createPillButton(body, "PlaceBtn", "Place", 52, UDim2.fromOffset(224, 2), nil, 24)
	local closeBtn = ClassicTheme.createPillButton(body, "CloseHandBtn", "Close", 54, UDim2.fromOffset(280, 2), nil, 24)

	-- Subtle dark translucent selected item name pill below the hand
	local nameBg = Instance.new("ImageLabel")
	nameBg.Name = "HandSelectedNameBg"
	nameBg.Size = UDim2.fromOffset(186, 19)
	nameBg.Position = UDim2.fromOffset(148, 198)
	nameBg.BackgroundTransparency = 1
	nameBg.ImageTransparency = 0.22
	nameBg:SetAttribute("ZOffset", 22)
	RealV7SpriteCache.applySprite(nameBg, "ui_chrome", "info_name_bg")
	nameBg.Parent = body

	local namePillLabel = ClassicTheme.createLabel(
		nameBg,
		"SelectedFurniName",
		"Your Hand",
		UDim2.new(1, -12, 1, 0),
		UDim2.fromOffset(6, 0),
		10,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	namePillLabel.TextTruncate = Enum.TextTruncate.AtEnd
	namePillLabel:SetAttribute("ZOffset", 23)

	local self: HandState = {
		window = win,
		_callbacks = callbacks,
		_items = {},
		_page = 1,
		_selectedItemId = nil,
		_slots = slots,
		_pageLabel = pageLabel,
		_namePillLabel = namePillLabel,
		_placeBtn = placeBtn,
		_lastClickTime = 0,
		_lastClickId = nil,
	}

	for _, slot in slots do
		slot.btn.MouseButton1Click:Connect(function()
			if slot.itemId == nil or slot.defId == nil then
				return
			end
			local now = os.clock()
			if self._selectedItemId == slot.itemId and self._lastClickId == slot.itemId and (now - self._lastClickTime) < 0.45 then
				-- Double-click item on palm immediately starts room placement!
				callbacks.onStartPlace(slot.itemId, slot.defId)
				return
			end
			self._selectedItemId = slot.itemId
			self._lastClickId = slot.itemId
			self._lastClickTime = now
			refreshGrid(self)
		end)
	end

	prevBtn.MouseButton1Click:Connect(function()
		if self._page > 1 then
			self._page -= 1
			refreshGrid(self)
		end
	end)

	nextBtn.MouseButton1Click:Connect(function()
		local totalPages = math.max(1, math.ceil(#self._items / SLOTS_PER_PAGE))
		if self._page < totalPages then
			self._page += 1
			refreshGrid(self)
		end
	end)

	placeBtn.MouseButton1Click:Connect(function()
		if self._selectedItemId == nil then
			return
		end
		for _, item in self._items do
			if item.itemId == self._selectedItemId then
				callbacks.onStartPlace(item.itemId, item.defId)
				return
			end
		end
	end)

	closeBtn.MouseButton1Click:Connect(function()
		win:hide()
	end)

	setmetatable(self :: any, HandWindow)
	refreshGrid(self)
	return (self :: any) :: HandWindowInstance
end

function HandWindow.setItems(self: HandState, items: { any })
	self._items = items
	refreshGrid(self)
end

function HandWindow.toggle(self: HandState)
	if self.window:isVisible() then
		self.window:hide()
	else
		self.window.root.Position = UDim2.new(1, -348, 0, 4)
		self.window:show()
	end
end

function HandWindow.show(self: HandState)
	self.window.root.Position = UDim2.new(1, -348, 0, 4)
	self.window:show()
end

function HandWindow.hide(self: HandState)
	self.window:hide()
end

function HandWindow.destroy(self: HandState)
	self.window:destroy()
end

return HandWindow
