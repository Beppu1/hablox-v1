--!strict
--[[
	CatalogWindow.luau
	Classic 2005-2006 Habbo Catalogue window (mirrors Catalogue plasto Class.ls & Catalogue spaces Class.ls).
	- Classic Furniture Lines: Plasto, Mode, Area, Iced, Deco (instant free acquire into Hand for M3 sandbox!)
	- Classic "Spaces" Tab: 8 classic Wallpapers & 8 classic Floor patterns with live RGB preview & instant Apply!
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
	_tabButtons: { [string]: TextButton },
	_scroll: ScrollingFrame,
}

local CatalogWindow = {}
CatalogWindow.__index = CatalogWindow

local TABS = { "Plasto", "Mode", "Area", "Iced", "Deco", "Spaces" }

local function rgb(t: { number }): Color3
	return Color3.fromRGB(t[1], t[2], t[3])
end

local function clearScroll(scroll: ScrollingFrame)
	for _, child in scroll:GetChildren() do
		if not child:IsA("UIListLayout") then
			child:Destroy()
		end
	end
end

local function renderTab(self: CatalogState)
	for tabName, btn in self._tabButtons do
		local active = (tabName == self._activeTab)
		btn.BackgroundColor3 = if active then ClassicTheme.Colors.GoldAccent else ClassicTheme.Colors.ButtonBg
	end

	clearScroll(self._scroll)

	if self._activeTab == "Spaces" then
		-- Wallpapers section
		local wallHeader = ClassicTheme.createLabel(
			self._scroll,
			"WallHeader",
			"  Classic Wallpapers (Applies to your Guest Room)",
			UDim2.new(1, -8, 0, 22),
			UDim2.fromOffset(0, 0),
			11,
			true,
			ClassicTheme.Colors.TitleBarBg
		)
		wallHeader.LayoutOrder = 1

		for idx, wallId in RoomStyles.WallOrder do
			local wp = RoomStyles.WallStyles[wallId]
			local row = Instance.new("Frame")
			row.Name = "Wall_" .. wallId
			row.Size = UDim2.new(1, -8, 0, 34)
			row.BackgroundColor3 = ClassicTheme.Colors.PanelInset
			row.BorderColor3 = ClassicTheme.Colors.BorderDark
			row.BorderSizePixel = 1
			row.LayoutOrder = 10 + idx
			row.Parent = self._scroll

			local swR = Instance.new("Frame")
			swR.Size = UDim2.fromOffset(22, 24)
			swR.Position = UDim2.fromOffset(6, 5)
			swR.BackgroundColor3 = rgb(wp.rightRGB)
			swR.BorderColor3 = ClassicTheme.Colors.BorderDark
			swR.BorderSizePixel = 1
			swR.Parent = row

			local swL = Instance.new("Frame")
			swL.Size = UDim2.fromOffset(10, 24)
			swL.Position = UDim2.fromOffset(28, 5)
			swL.BackgroundColor3 = rgb(wp.leftRGB)
			swL.BorderColor3 = ClassicTheme.Colors.BorderDark
			swL.BorderSizePixel = 1
			swL.Parent = row

			ClassicTheme.createLabel(
				row,
				"Title",
				wp.name .. " (#" .. wallId .. ")",
				UDim2.fromOffset(240, 24),
				UDim2.fromOffset(46, 5),
				11,
				true
			)

			local applyBtn = ClassicTheme.createButton(
				row,
				"ApplyWall",
				"Apply Wall",
				UDim2.fromOffset(82, 22),
				UDim2.new(1, -88, 0, 6),
				ClassicTheme.Colors.ButtonPrimary
			)
			applyBtn.TextColor3 = ClassicTheme.Colors.TextLight
			applyBtn.TextSize = 10
			applyBtn.MouseButton1Click:Connect(function()
				self._callbacks.onApplyWall(wallId)
			end)
		end

		-- Floors section
		local floorHeader = ClassicTheme.createLabel(
			self._scroll,
			"FloorHeader",
			"  Classic Floors & Tiles (Applies to your Guest Room)",
			UDim2.new(1, -8, 0, 22),
			UDim2.fromOffset(0, 0),
			11,
			true,
			ClassicTheme.Colors.TitleBarBg
		)
		floorHeader.LayoutOrder = 100

		for idx, floorId in RoomStyles.FloorOrder do
			local fs = RoomStyles.FloorStyles[floorId]
			local row = Instance.new("Frame")
			row.Name = "Floor_" .. floorId
			row.Size = UDim2.new(1, -8, 0, 34)
			row.BackgroundColor3 = ClassicTheme.Colors.PanelInset
			row.BorderColor3 = ClassicTheme.Colors.BorderDark
			row.BorderSizePixel = 1
			row.LayoutOrder = 110 + idx
			row.Parent = self._scroll

			local swA = Instance.new("Frame")
			swA.Size = UDim2.fromOffset(16, 24)
			swA.Position = UDim2.fromOffset(6, 5)
			swA.BackgroundColor3 = rgb(fs.topRGB)
			swA.BorderColor3 = ClassicTheme.Colors.BorderDark
			swA.BorderSizePixel = 1
			swA.Parent = row

			local swB = Instance.new("Frame")
			swB.Size = UDim2.fromOffset(16, 24)
			swB.Position = UDim2.fromOffset(22, 5)
			swB.BackgroundColor3 = rgb(fs.altTopRGB)
			swB.BorderColor3 = ClassicTheme.Colors.BorderDark
			swB.BorderSizePixel = 1
			swB.Parent = row

			ClassicTheme.createLabel(
				row,
				"Title",
				fs.name .. " (#" .. floorId .. ")",
				UDim2.fromOffset(240, 24),
				UDim2.fromOffset(46, 5),
				11,
				true
			)

			local applyBtn = ClassicTheme.createButton(
				row,
				"ApplyFloor",
				"Apply Floor",
				UDim2.fromOffset(82, 22),
				UDim2.new(1, -88, 0, 6),
				ClassicTheme.Colors.ButtonPrimary
			)
			applyBtn.TextColor3 = ClassicTheme.Colors.TextLight
			applyBtn.TextSize = 10
			applyBtn.MouseButton1Click:Connect(function()
				self._callbacks.onApplyFloor(floorId)
			end)
		end

		self._scroll.CanvasSize = UDim2.fromOffset(0, (#RoomStyles.WallOrder + #RoomStyles.FloorOrder) * 38 + 64)
		return
	end

	-- Furniture Category Tab
	local defs = FurniCatalog.getByCategory(self._activeTab :: any)
	for idx, def in defs do
		local row = Instance.new("Frame")
		row.Name = "Item_" .. def.defId
		row.Size = UDim2.new(1, -8, 0, 52)
		row.BackgroundColor3 = ClassicTheme.Colors.PanelInset
		row.BorderColor3 = ClassicTheme.Colors.BorderDark
		row.BorderSizePixel = 1
		row.LayoutOrder = idx
		row.Parent = self._scroll

		local sw = Instance.new("Frame")
		sw.Size = UDim2.fromOffset(42, 42)
		sw.Position = UDim2.fromOffset(6, 5)
		sw.BackgroundColor3 = Color3.fromRGB(224, 222, 212)
		sw.BorderColor3 = ClassicTheme.Colors.BorderDark
		sw.BorderSizePixel = 1
		sw.Parent = row

		local spriteImg = Instance.new("ImageLabel")
		spriteImg.Name = "FurniSprite"
		local previewKey = def.defId .. "_2_0"
		if RealV7SpriteCache.getRect("furni", previewKey) == nil then
			previewKey = def.defId .. "_0_0"
		end
		local rect = RealV7SpriteCache.applySprite(spriteImg, "furni", previewKey)
		if rect ~= nil then
			local scale = math.min(38 / math.max(1, rect.w), 38 / math.max(1, rect.h), 1)
			local iw = math.max(14, math.round(rect.w * scale))
			local ih = math.max(14, math.round(rect.h * scale))
			spriteImg.Size = UDim2.fromOffset(iw, ih)
			spriteImg.Position = UDim2.fromOffset(math.floor((42 - iw) * 0.5), math.floor((42 - ih) * 0.5))
		end
		spriteImg.Parent = sw

		ClassicTheme.createLabel(
			row,
			"Name",
			def.name,
			UDim2.fromOffset(240, 18),
			UDim2.fromOffset(52, 5),
			12,
			true
		)

		local tag = string.format("%dx%d", def.width, def.length)
		if def.canSit then
			tag ..= " · Seat"
		elseif def.canLay then
			tag ..= " · Bed"
		elseif def.isRug then
			tag ..= " · Walkable Rug"
		elseif def.canStack then
			tag ..= " · Stackable"
		end
		if def.interactionType ~= "none" then
			tag ..= " · Interactive"
		end

		ClassicTheme.createLabel(
			row,
			"Desc",
			tag .. " — " .. def.description,
			UDim2.fromOffset(252, 24),
			UDim2.fromOffset(52, 23),
			9,
			false,
			ClassicTheme.Colors.TextMuted
		).TextWrapped = true

		local buyBtn = ClassicTheme.createButton(
			row,
			"BuyBtn",
			string.format("Buy (%dc)", def.priceCredits or 0),
			UDim2.fromOffset(78, 28),
			UDim2.new(1, -86, 0, 12),
			ClassicTheme.Colors.GoldAccent
		)
		buyBtn.TextSize = 10
		buyBtn.MouseButton1Click:Connect(function()
			self._callbacks.onAcquireFurni(def.defId)
		end)
	end

	self._scroll.CanvasSize = UDim2.fromOffset(0, #defs * 56 + 12)
end

function CatalogWindow.new(
	windowManager: WindowManager.WindowManagerInstance,
	callbacks: CatalogCallbacks
): CatalogWindowInstance
	local win = windowManager:createWindow("catalog", "Habbo Catalogue", 432, 356, 120, 66, nil)

	local body = win.body
	local tabButtons: { [string]: TextButton } = {}
	local tabW = 66
	for idx, tabName in TABS do
		local btn = ClassicTheme.createButton(
			body,
			"Tab_" .. tabName,
			tabName,
			UDim2.fromOffset(tabW, 24),
			UDim2.fromOffset(6 + (idx - 1) * (tabW + 3), 6)
		)
		btn.TextSize = 10
		tabButtons[tabName] = btn
	end

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "CatalogList"
	scroll.Size = UDim2.new(1, -12, 1, -40)
	scroll.Position = UDim2.fromOffset(6, 34)
	scroll.BackgroundColor3 = ClassicTheme.Colors.PanelBg
	scroll.BorderColor3 = ClassicTheme.Colors.BorderDark
	scroll.BorderSizePixel = 1
	scroll.ScrollBarThickness = 8
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = body

	local listLayout = Instance.new("UIListLayout")
	listLayout.Padding = UDim.new(0, 4)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = scroll

	local self: CatalogState = {
		window = win,
		_callbacks = callbacks,
		_activeTab = "Plasto",
		_tabButtons = tabButtons,
		_scroll = scroll,
	}

	for tabName, btn in tabButtons do
		btn.MouseButton1Click:Connect(function()
			self._activeTab = tabName
			renderTab(self)
		end)
	end

	setmetatable(self :: any, CatalogWindow)
	renderTab(self)
	return (self :: any) :: CatalogWindowInstance
end

function CatalogWindow.setCredits(self: CatalogState, credits: number)
	self.window:setTitle(string.format("Habbo Catalogue — %d Credits", credits))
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
