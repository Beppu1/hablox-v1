--!strict
--[[
	TradeWindow.luau
	Authentic 2005 Habbo Hotel v7 Safe Trader Window (Milestone 4).
	- Side-by-side 3x2 (6-slot) offer boxes for Your Offer & Partner's Offer
	- Renders real V7 Shockwave furni bitmaps via RealV7SpriteCache
	- Quick "Offer from Hand" shelf so you can add Hand items directly into the trade
	- Real hh_room.cst checkbox_on / checkbox_off acceptance indicators
	- Two-phase Accept -> 3-second anti-scam Confirm lock -> Atomic Swap
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local FurniCatalog = require(Shared.Furniture.FurniCatalog)
local RoomStyles = require(Shared.Config.RoomStyles)
local WindowManager = require(script.Parent.WindowManager)
local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type TradeCallbacks = {
	onAddItem: (itemId: string) -> (),
	onRemoveItem: (itemId: string) -> (),
	onToggleAccept: () -> (),
	onConfirm: () -> (),
	onCancel: () -> (),
}

export type TradeWindowInstance = {
	setHandItems: (self: TradeWindowInstance, items: { any }) -> (),
	updateTradeState: (self: TradeWindowInstance, packet: any) -> (),
	step: (self: TradeWindowInstance, nowSec: number) -> (),
	isOpen: (self: TradeWindowInstance) -> boolean,
	destroy: (self: TradeWindowInstance) -> (),
}

type TradeWindowState = {
	_win: WindowManager.WindowHandle,
	_callbacks: TradeCallbacks,
	_myHeader: TextLabel,
	_partnerHeader: TextLabel,
	_myCheckImg: ImageLabel,
	_partnerCheckImg: ImageLabel,
	_mySlots: { TextButton },
	_partnerSlots: { Frame },
	_handScroll: ScrollingFrame,
	_statusLabel: TextLabel,
	_acceptBtn: TextButton,
	_confirmBtn: TextButton,
	_handItems: { any },
	_myOfferIds: { [string]: boolean },
	_lastPacket: any?,
	_confirmUnlockAtLocal: number,
}

local TradeWindow = {}
TradeWindow.__index = TradeWindow

local function applyFurniThumb(parent: Instance, defId: string)
	for _, c in parent:GetChildren() do
		if c.Name == "Thumb" or c.Name == "Label" then
			c:Destroy()
		end
	end
	local def = FurniCatalog.get(defId)
	local styleInfo = if def == nil then RoomStyles.getHandStyleDisplayInfo(defId) else nil
	local img = Instance.new("ImageLabel")
	img.Name = "Thumb"
	img.Size = UDim2.fromOffset(36, 36)
	img.Position = UDim2.fromOffset(7, 4)
	img.BackgroundTransparency = 1
	if styleInfo ~= nil then
		local spriteKey = if styleInfo.kind == "wall" then "hand_wallpaper_icon" else "hand_floor_icon"
		local tint = Color3.fromRGB(styleInfo.rgb[1], styleInfo.rgb[2], styleInfo.rgb[3])
		local rect = RealV7SpriteCache.applySprite(img, "room_arch", spriteKey, tint)
		if rect ~= nil then
			img.Size = UDim2.fromOffset(rect.w, rect.h)
			img.Position = UDim2.fromOffset(math.floor((50 - rect.w) * 0.5), math.floor((38 - rect.h) * 0.5))
		end
	else
		local applied = RealV7SpriteCache.applySprite(img, "furni", defId .. "_2_0")
		if applied == nil then
			RealV7SpriteCache.applySprite(img, "furni", defId .. "_0_0")
		end
	end
	img.Parent = parent

	local lbl = ClassicTheme.createLabel(
		parent,
		"Label",
		if def ~= nil then def.name elseif styleInfo ~= nil then styleInfo.name else defId,
		UDim2.new(1, -4, 0, 12),
		UDim2.new(0, 2, 1, -13),
		8,
		false,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Center
	)
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
end

local function clearSlot(parent: Instance)
	for _, c in parent:GetChildren() do
		if c.Name == "Thumb" or c.Name == "Label" then
			c:Destroy()
		end
	end
end

local function rebuildHandShelf(self: TradeWindowState)
	for _, c in self._handScroll:GetChildren() do
		c:Destroy()
	end
	local x = 4
	for _, it in self._handItems do
		local itemId = tostring(it.itemId)
		local defId = tostring(it.defId)
		local offered = (self._myOfferIds[itemId] == true)
		local btn = ClassicTheme.createButton(
			self._handScroll,
			"Hand_" .. itemId,
			"",
			UDim2.fromOffset(52, 52),
			UDim2.fromOffset(x, 4),
			if offered then Color3.fromRGB(204, 224, 194) else ClassicTheme.Colors.PanelBg
		)
		applyFurniThumb(btn, defId)
		btn.MouseButton1Click:Connect(function()
			if offered then
				self._callbacks.onRemoveItem(itemId)
			else
				self._callbacks.onAddItem(itemId)
			end
		end)
		x += 56
	end
	self._handScroll.CanvasSize = UDim2.fromOffset(math.max(x + 4, 340), 0)
end

function TradeWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: TradeCallbacks): TradeWindowInstance
	local win = wm:createWindow("trade", "Habbo Safe Trader", 388, 326, 240, 86, function()
		callbacks.onCancel()
	end)
	local body = win.body

	-- Left (Your Offer) + Right (Partner Offer) headers with real hh_room.cst checkboxes
	local myHeader = ClassicTheme.createLabel(body, "MyHdr", "Your Offer (0/6)", UDim2.fromOffset(146, 18), UDim2.fromOffset(10, 6), 11, true)
	local myCheckImg = Instance.new("ImageLabel")
	myCheckImg.Size = UDim2.fromOffset(16, 16)
	myCheckImg.Position = UDim2.fromOffset(162, 6)
	myCheckImg.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(myCheckImg, "ui_chrome", "checkbox_off")
	myCheckImg.Parent = body

	local partnerHeader = ClassicTheme.createLabel(body, "PartnerHdr", "Partner (0/6)", UDim2.fromOffset(146, 18), UDim2.fromOffset(202, 6), 11, true)
	local partnerCheckImg = Instance.new("ImageLabel")
	partnerCheckImg.Size = UDim2.fromOffset(16, 16)
	partnerCheckImg.Position = UDim2.fromOffset(358, 6)
	partnerCheckImg.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(partnerCheckImg, "ui_chrome", "checkbox_off")
	partnerCheckImg.Parent = body

	-- 3x2 grids (6 slots per side)
	local mySlots: { TextButton } = {}
	local partnerSlots: { Frame } = {}

	for idx = 1, 6 do
		local col = (idx - 1) % 3
		local row = math.floor((idx - 1) / 3)
		local sx = 10 + col * 56
		local sy = 28 + row * 58

		local myBtn = ClassicTheme.createButton(
			body,
			"MySlot_" .. tostring(idx),
			"",
			UDim2.fromOffset(52, 54),
			UDim2.fromOffset(sx, sy),
			ClassicTheme.Colors.PanelInset
		)
		mySlots[idx] = myBtn

		local pFrame = ClassicTheme.createPanel(
			body,
			"PartnerSlot_" .. tostring(idx),
			UDim2.fromOffset(52, 54),
			UDim2.fromOffset(202 + col * 56, sy),
			ClassicTheme.Colors.PanelInset
		)
		partnerSlots[idx] = pFrame
	end

	-- Status + Action buttons
	local statusLabel = ClassicTheme.createLabel(
		body,
		"Status",
		"Click items in your Hand below to add them to the trade.",
		UDim2.new(1, -20, 0, 16),
		UDim2.fromOffset(10, 150),
		10,
		true,
		ClassicTheme.Colors.BlueLink,
		Enum.TextXAlignment.Center
	)

	local acceptBtn = ClassicTheme.createButton(
		body,
		"AcceptBtn",
		"Accept Trade",
		UDim2.fromOffset(114, 26),
		UDim2.fromOffset(10, 172),
		ClassicTheme.Colors.GoldAccent
	)
	local confirmBtn = ClassicTheme.createButton(
		body,
		"ConfirmBtn",
		"Confirm (3s)",
		UDim2.fromOffset(118, 26),
		UDim2.fromOffset(132, 172),
		ClassicTheme.Colors.ButtonTabIdle
	)
	confirmBtn.Visible = false

	local cancelBtn = ClassicTheme.createButton(
		body,
		"CancelBtn",
		"Cancel",
		UDim2.fromOffset(114, 26),
		UDim2.new(1, -124, 0, 172),
		ClassicTheme.Colors.ButtonBg
	)

	-- Quick Hand Strip
	ClassicTheme.createLabel(
		body,
		"HandHdr",
		"Your Hand (click item to offer/remove):",
		UDim2.new(1, -20, 0, 14),
		UDim2.fromOffset(10, 206),
		10,
		true,
		ClassicTheme.Colors.TextMuted
	)

	local handScroll = Instance.new("ScrollingFrame")
	handScroll.Name = "HandStrip"
	handScroll.Size = UDim2.new(1, -20, 0, 68)
	handScroll.Position = UDim2.fromOffset(10, 222)
	handScroll.BackgroundColor3 = ClassicTheme.Colors.PanelInset
	handScroll.BorderSizePixel = 1
	handScroll.BorderColor3 = ClassicTheme.Colors.BorderDark
	handScroll.ScrollBarThickness = 6
	handScroll.ScrollingDirection = Enum.ScrollingDirection.X
	handScroll.CanvasSize = UDim2.fromOffset(340, 0)
	handScroll.Parent = body

	local self: TradeWindowState = {
		_win = win,
		_callbacks = callbacks,
		_myHeader = myHeader,
		_partnerHeader = partnerHeader,
		_myCheckImg = myCheckImg,
		_partnerCheckImg = partnerCheckImg,
		_mySlots = mySlots,
		_partnerSlots = partnerSlots,
		_handScroll = handScroll,
		_statusLabel = statusLabel,
		_acceptBtn = acceptBtn,
		_confirmBtn = confirmBtn,
		_handItems = {},
		_myOfferIds = {},
		_lastPacket = nil,
		_confirmUnlockAtLocal = 0,
	}
	setmetatable(self :: any, TradeWindow)

	for idx = 1, 6 do
		mySlots[idx].MouseButton1Click:Connect(function()
			local pkt = self._lastPacket
			if pkt ~= nil and type(pkt.myItems) == "table" and pkt.myItems[idx] ~= nil then
				self._callbacks.onRemoveItem(tostring(pkt.myItems[idx].itemId))
			end
		end)
	end

	acceptBtn.MouseButton1Click:Connect(function()
		self._callbacks.onToggleAccept()
	end)
	confirmBtn.MouseButton1Click:Connect(function()
		self._callbacks.onConfirm()
	end)
	cancelBtn.MouseButton1Click:Connect(function()
		self._callbacks.onCancel()
	end)

	return (self :: any) :: TradeWindowInstance
end

function TradeWindow.setHandItems(self: TradeWindowState, items: { any })
	self._handItems = items
	if self._win:isVisible() then
		rebuildHandShelf(self)
	end
end

function TradeWindow.updateTradeState(self: TradeWindowState, packet: any)
	if type(packet) ~= "table" then
		return
	end
	self._lastPacket = packet
	local state = tostring(packet.state or "cancelled")
	if state == "cancelled" or state == "completed" then
		self._myOfferIds = {}
		self._win:hide()
		return
	end

	self._win:show()
	local myItems = if type(packet.myItems) == "table" then packet.myItems else {}
	local partnerItems = if type(packet.partnerItems) == "table" then packet.partnerItems else {}
	local partnerName = tostring(packet.partnerName or "Partner")

	self._myHeader.Text = string.format("Your Offer (%d/6)", #myItems)
	self._partnerHeader.Text = string.format("%s (%d/6)", partnerName, #partnerItems)

	RealV7SpriteCache.applySprite(self._myCheckImg, "ui_chrome", if packet.myAccepted then "checkbox_on" else "checkbox_off")
	RealV7SpriteCache.applySprite(self._partnerCheckImg, "ui_chrome", if packet.partnerAccepted then "checkbox_on" else "checkbox_off")

	self._myOfferIds = {}
	for i = 1, 6 do
		local it = myItems[i]
		if it ~= nil then
			self._myOfferIds[tostring(it.itemId)] = true
			applyFurniThumb(self._mySlots[i], tostring(it.defId))
		else
			clearSlot(self._mySlots[i])
		end

		local pit = partnerItems[i]
		if pit ~= nil then
			applyFurniThumb(self._partnerSlots[i], tostring(pit.defId))
		else
			clearSlot(self._partnerSlots[i])
		end
	end

	if state == "confirming" then
		local rem = tonumber(packet.confirmUnlockInSec) or 0
		self._confirmUnlockAtLocal = os.clock() + rem
		self._acceptBtn.Text = "Modify Offer"
		self._acceptBtn.BackgroundColor3 = ClassicTheme.Colors.ButtonBg
		self._confirmBtn.Visible = true
		if packet.myConfirmed then
			self._confirmBtn.Text = "Waiting..."
			self._confirmBtn.BackgroundColor3 = ClassicTheme.Colors.GreenOk
			self._statusLabel.Text = "Confirmed! Waiting for " .. partnerName .. "..."
		else
			self._statusLabel.Text = "Both accepted! Verify items before confirming."
		end
	else
		self._confirmBtn.Visible = false
		self._acceptBtn.Text = if packet.myAccepted then "Unaccept" else "Accept Trade"
		self._acceptBtn.BackgroundColor3 = if packet.myAccepted
			then ClassicTheme.Colors.GreenOk
			else ClassicTheme.Colors.GoldAccent
		self._statusLabel.Text = if packet.myAccepted
			then "Waiting for " .. partnerName .. " to accept..."
			else "Add furni below, then click Accept Trade."
	end

	rebuildHandShelf(self)
end

function TradeWindow.step(self: TradeWindowState, nowSec: number)
	if not self._win:isVisible() or self._lastPacket == nil then
		return
	end
	if self._lastPacket.state == "confirming" and not self._lastPacket.myConfirmed then
		local rem = math.max(0, self._confirmUnlockAtLocal - nowSec)
		if rem > 0.05 then
			self._confirmBtn.Text = string.format("Wait (%.1fs)", rem)
			self._confirmBtn.BackgroundColor3 = ClassicTheme.Colors.ButtonTabIdle
		else
			self._confirmBtn.Text = "Confirm Trade!"
			self._confirmBtn.BackgroundColor3 = ClassicTheme.Colors.GreenOk
		end
	end
end

function TradeWindow.isOpen(self: TradeWindowState): boolean
	return self._win:isVisible()
end

function TradeWindow.destroy(self: TradeWindowState)
	self._win.root:Destroy()
end

return TradeWindow
