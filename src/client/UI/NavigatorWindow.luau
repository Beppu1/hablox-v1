--!strict
--[[
	NavigatorWindow.luau
	Authentic 1:1 2005-2006 Habbo Hotel V7-V9 Hotel Navigator
	(exact layout & bitmaps from hh_navigator.cst `nav_pr.window` + `nav_gr0.window` +
	hh_interface.cst Public Space thumbnails).
	- Two big iconic V7 top tabs (172x56):
	  [Public Spaces] (`nav_ico_act_pr` / `nav_ico_pr`) & [Guest Rooms] (`nav_ico_act_gr` / `nav_ico_gr`)
	- Guest Rooms sub-tabs (`Popular` / `Search` with real `nav_ico_act_sr` / `Create` with `nav_ico_roomomatic`)
	- Real Public Space thumbnails (`thumb_welcome_lounge`, `thumb_cafe_ole`, `thumb_club_massiva`,
	  `thumb_habbo_lido`, `thumb_theatredrome`)
	- Real Guest Room door access icons (`door_open`, `door_closed`, `door_password`) + occupancy meters
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local RoomModels = require(Shared.Config.RoomModels)
local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type NavigatorCallbacks = {
	onEnterRoom: (roomId: string) -> (),
	onRefresh: () -> (),
	onCreateRoom: (name: string, description: string, modelId: string, maxUsers: number) -> (),
}

export type NavigatorInstance = {
	window: WindowManager.WindowHandle,
	setRooms: (self: NavigatorInstance, rooms: { any }, currentRoomId: string?) -> (),
	show: (self: NavigatorInstance) -> (),
	toggle: (self: NavigatorInstance) -> (),
}

type MainTab = "public" | "private" | "create"

type NavigatorState = {
	window: WindowManager.WindowHandle,
	_callbacks: NavigatorCallbacks,
	_activeTab: MainTab,
	_searchQuery: string,
	_rooms: { any },
	_currentRoomId: string?,
	_pubTabBtn: TextButton,
	_pubTabIcon: ImageLabel,
	_guestTabBtn: TextButton,
	_guestTabIcon: ImageLabel,
	_subBar: Frame,
	_searchBox: TextBox,
	_listScroll: ScrollingFrame,
	_createPanel: Frame,
	_selectedModelId: string,
	_selectedCap: number,
	_modelButtons: { [string]: TextButton },
	_capButtons: { [number]: TextButton },
	_nameInput: TextBox,
	_descInput: TextBox,
	_statusLabel: TextLabel,
}

local NavigatorWindow = {}
NavigatorWindow.__index = NavigatorWindow

local function pickPublicThumb(room: any): string
	local n = string.lower(tostring(room.name or "") .. " " .. tostring(room.roomId or ""))
	if string.find(n, "cafe") or string.find(n, "coffee") then
		return "thumb_cafe_ole"
	elseif string.find(n, "club") or string.find(n, "disco") or string.find(n, "massiva") then
		return "thumb_club_massiva"
	elseif string.find(n, "lido") or string.find(n, "pool") then
		return "thumb_habbo_lido"
	elseif string.find(n, "theat") or string.find(n, "cinema") then
		return "thumb_theatredrome"
	end
	return "thumb_welcome_lounge"
end

local function rebuildRoomList(self: NavigatorState)
	for _, child in self._listScroll:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local wantType = if self._activeTab == "public" then "public" else "private"
	local q = string.lower(string.match(self._searchQuery, "^%s*(.-)%s*$") or "")
	local rowY = 4
	local shown = 0

	for _, room in self._rooms do
		if room.roomType == wantType then
			if q ~= "" then
				local hay = string.lower(tostring(room.name or "") .. " " .. tostring(room.ownerName or "") .. " " .. tostring(room.description or ""))
				if string.find(hay, q, 1, true) == nil then
					continue
				end
			end

			shown += 1
			local isCurrent = (room.roomId == self._currentRoomId)
			local rowH = if wantType == "public" then 52 else 40
			local stripeBg = if isCurrent
				then Color3.fromRGB(255, 245, 204)
				elseif shown % 2 == 1 then Color3.fromRGB(255, 255, 255)
				else Color3.fromRGB(240, 245, 248)

			local row = ClassicTheme.createPanel(
				self._listScroll,
				"Row_" .. room.roomId,
				UDim2.new(1, -12, 0, rowH),
				UDim2.fromOffset(4, rowY),
				stripeBg
			)
			row.BorderColor3 = Color3.fromRGB(190, 204, 212)
			row:SetAttribute("ZOffset", 6)

			local textX = 8
			if wantType == "public" then
				-- Real 57x67 Public Space thumbnail scaled crisp to 38x44!
				local thumbFrame = Instance.new("Frame")
				thumbFrame.Size = UDim2.fromOffset(38, 44)
				thumbFrame.Position = UDim2.fromOffset(5, 4)
				thumbFrame.BackgroundColor3 = Color3.fromRGB(32, 32, 32)
				thumbFrame.BorderColor3 = Color3.fromRGB(0, 0, 0)
				thumbFrame.BorderSizePixel = 1
				thumbFrame:SetAttribute("ZOffset", 7)
				thumbFrame.Parent = row

				local thumbImg = Instance.new("ImageLabel")
				thumbImg.Size = UDim2.fromScale(1, 1)
				thumbImg.BackgroundTransparency = 1
				thumbImg:SetAttribute("ZOffset", 8)
				RealV7SpriteCache.applySprite(thumbImg, "ui_chrome", pickPublicThumb(room))
				thumbImg.Parent = thumbFrame
				textX = 50
			else
				-- Real hh_navigator.cst door access icon on Guest Rooms
				local mode = tostring(room.accessMode or "open")
				local doorKey = if mode == "password"
					then "door_password"
					elseif mode == "doorbell" then "door_closed"
					else "door_open"
				local doorImg = Instance.new("ImageLabel")
				doorImg.Name = "DoorIcon"
				doorImg.Size = UDim2.fromOffset(18, 24)
				doorImg.Position = UDim2.fromOffset(6, 8)
				doorImg.BackgroundTransparency = 1
				doorImg:SetAttribute("ZOffset", 7)
				RealV7SpriteCache.applySprite(doorImg, "ui_chrome", doorKey)
				doorImg.Parent = row
				textX = 30
			end

			local nameLbl = ClassicTheme.createLabel(
				row,
				"Name",
				room.name,
				UDim2.new(1, -(textX + 108), 0, 16),
				UDim2.fromOffset(textX, 5),
				11,
				true,
				Color3.fromRGB(0, 0, 0),
				Enum.TextXAlignment.Left
			)
			nameLbl:SetAttribute("ZOffset", 7)

			local subText = if wantType == "public"
				then (room.description or "Classic Public Space")
				else string.format("Owner: %s", room.ownerName or "Habbo")
			local subLbl = ClassicTheme.createLabel(
				row,
				"Sub",
				subText,
				UDim2.new(1, -(textX + 108), 0, 14),
				UDim2.fromOffset(textX, if wantType == "public" then 24 else 21),
				9,
				false,
				ClassicTheme.Colors.TextMuted,
				Enum.TextXAlignment.Left
			)
			subLbl:SetAttribute("ZOffset", 7)

			-- Classic V7 color-coded Occupancy Bar (`nav_rw_lf1..5` colors: grey / green / yellow / orange / red)
			local occBadge = ClassicTheme.createPanel(
				row,
				"Occ",
				UDim2.fromOffset(44, 18),
				UDim2.new(1, -104, 0, math.floor((rowH - 18) * 0.5)),
				ClassicTheme.getOccupancyColor(room.occupantCount, room.maxUsers)
			)
			occBadge:SetAttribute("ZOffset", 7)

			local occTxt = ClassicTheme.createLabel(
				occBadge,
				"OccTxt",
				string.format("%d/%d", room.occupantCount, room.maxUsers),
				UDim2.fromScale(1, 1),
				UDim2.fromOffset(0, 0),
				9,
				true,
				ClassicTheme.Colors.TextLight,
				Enum.TextXAlignment.Center
			)
			occTxt:SetAttribute("ZOffset", 8)

			local enterBtn = ClassicTheme.createButton(
				row,
				"Go",
				if isCurrent then "Here" else "Go",
				UDim2.fromOffset(48, 22),
				UDim2.new(1, -54, 0, math.floor((rowH - 22) * 0.5)),
				if isCurrent then ClassicTheme.Colors.ButtonTabIdle else ClassicTheme.Colors.ButtonPrimary,
				if isCurrent then ClassicTheme.Colors.TextDark else ClassicTheme.Colors.TextLight
			)
			enterBtn.TextSize = 10
			enterBtn:SetAttribute("ZOffset", 7)
			enterBtn.MouseButton1Click:Connect(function()
				self._callbacks.onEnterRoom(room.roomId)
			end)

			rowY += rowH + 4
		end
	end

	if shown == 0 then
		local emptyLbl = ClassicTheme.createLabel(
			self._listScroll,
			"Empty",
			if wantType == "public"
				then "No public spaces available."
				elseif q ~= "" then "No Guest Rooms match your search."
				else "No guest rooms yet! Click 'Create Your Own Room' below.",
			UDim2.new(1, -16, 0, 36),
			UDim2.fromOffset(8, 16),
			10,
			false,
			ClassicTheme.Colors.TextMuted,
			Enum.TextXAlignment.Center
		)
		emptyLbl.TextWrapped = true
		emptyLbl:SetAttribute("ZOffset", 6)
	end

	self._listScroll.CanvasSize = UDim2.fromOffset(0, math.max(rowY + 8, 200))
end

local function refreshTabs(self: NavigatorState)
	local isPub = (self._activeTab == "public")
	local isCreate = (self._activeTab == "create")

	-- Big top tabs (`nav_pr.window` / `nav_gr0.window`: active is pure white + orange icon, inactive is steel-blue + blue icon!)
	self._pubTabBtn.BackgroundColor3 = if isPub then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(178, 200, 212)
	self._guestTabBtn.BackgroundColor3 = if not isPub then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(178, 200, 212)
	RealV7SpriteCache.applySprite(self._pubTabIcon, "ui_chrome", if isPub then "nav_ico_act_pr" else "nav_ico_pr")
	RealV7SpriteCache.applySprite(self._guestTabIcon, "ui_chrome", if not isPub then "nav_ico_act_gr" else "nav_ico_gr")

	self._subBar.Visible = (self._activeTab == "private")
	self._listScroll.Visible = not isCreate
	self._createPanel.Visible = isCreate

	if self._activeTab == "private" then
		self._listScroll.Position = UDim2.fromOffset(0, 88)
		self._listScroll.Size = UDim2.new(1, 0, 1, -126)
	else
		self._listScroll.Position = UDim2.fromOffset(0, 58)
		self._listScroll.Size = UDim2.new(1, 0, 1, -96)
	end

	if not isCreate then
		rebuildRoomList(self)
	end
end

local function refreshCreateSelectors(self: NavigatorState)
	for mId, btn in self._modelButtons do
		btn.BackgroundColor3 = if mId == self._selectedModelId
			then ClassicTheme.Colors.GoldAccent
			else ClassicTheme.Colors.ButtonBg
	end
	for cap, btn in self._capButtons do
		btn.BackgroundColor3 = if cap == self._selectedCap
			then ClassicTheme.Colors.GoldAccent
			else ClassicTheme.Colors.ButtonBg
	end
end

function NavigatorWindow.new(
	wm: WindowManager.WindowManagerInstance,
	callbacks: NavigatorCallbacks
): NavigatorInstance
	-- Exact classic V7 Navigator proportions (`nav_pr.window`: 374 x 432)
	local win = wm:createWindow("navigator", "Hotel Navigator", 374, 432, 34, 46, nil)
	local body = win.body

	-- =========================================================================
	-- TWO BIG ICONIC V7 TOP TABS (exact `nav_pr.window` / `nav_gr0.window`!)
	-- =========================================================================
	local pubTabBtn = Instance.new("TextButton")
	pubTabBtn.Name = "TabPublic"
	pubTabBtn.Text = ""
	pubTabBtn.Size = UDim2.new(0.5, -2, 0, 56)
	pubTabBtn.Position = UDim2.fromOffset(0, 0)
	pubTabBtn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	pubTabBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	pubTabBtn.BorderSizePixel = 1
	pubTabBtn.AutoButtonColor = true
	pubTabBtn:SetAttribute("ZOffset", 4)
	pubTabBtn.Parent = body

	local pubTabIcon = Instance.new("ImageLabel")
	pubTabIcon.Size = UDim2.fromOffset(47, 49)
	pubTabIcon.Position = UDim2.fromOffset(10, 3)
	pubTabIcon.BackgroundTransparency = 1
	pubTabIcon:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(pubTabIcon, "ui_chrome", "nav_ico_act_pr")
	pubTabIcon.Parent = pubTabBtn

	local pubTabLbl = ClassicTheme.createLabel(
		pubTabBtn,
		"Lbl",
		"Public\nSpaces",
		UDim2.fromOffset(100, 36),
		UDim2.fromOffset(64, 10),
		12,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	pubTabLbl.TextWrapped = true
	pubTabLbl:SetAttribute("ZOffset", 5)

	local guestTabBtn = Instance.new("TextButton")
	guestTabBtn.Name = "TabGuest"
	guestTabBtn.Text = ""
	guestTabBtn.Size = UDim2.new(0.5, -2, 0, 56)
	guestTabBtn.Position = UDim2.new(0.5, 2, 0, 0)
	guestTabBtn.BackgroundColor3 = Color3.fromRGB(178, 200, 212)
	guestTabBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	guestTabBtn.BorderSizePixel = 1
	guestTabBtn.AutoButtonColor = true
	guestTabBtn:SetAttribute("ZOffset", 4)
	guestTabBtn.Parent = body

	local guestTabIcon = Instance.new("ImageLabel")
	guestTabIcon.Size = UDim2.fromOffset(38, 41)
	guestTabIcon.Position = UDim2.fromOffset(12, 7)
	guestTabIcon.BackgroundTransparency = 1
	guestTabIcon:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(guestTabIcon, "ui_chrome", "nav_ico_gr")
	guestTabIcon.Parent = guestTabBtn

	local guestTabLbl = ClassicTheme.createLabel(
		guestTabBtn,
		"Lbl",
		"Guest\nRooms",
		UDim2.fromOffset(100, 36),
		UDim2.fromOffset(58, 10),
		12,
		true,
		Color3.fromRGB(0, 0, 0)
	)
	guestTabLbl.TextWrapped = true
	guestTabLbl:SetAttribute("ZOffset", 5)

	-- =========================================================================
	-- GUEST ROOMS SEARCH / FILTER SUB-BAR (with real `nav_ico_act_sr` icon!)
	-- =========================================================================
	local subBar = ClassicTheme.createPanel(
		body,
		"GuestSubBar",
		UDim2.new(1, 0, 0, 26),
		UDim2.fromOffset(0, 58),
		Color3.fromRGB(224, 234, 240)
	)
	subBar.Visible = false
	subBar:SetAttribute("ZOffset", 4)

	local srIcon = Instance.new("ImageLabel")
	srIcon.Size = UDim2.fromOffset(14, 14)
	srIcon.Position = UDim2.fromOffset(6, 6)
	srIcon.BackgroundTransparency = 1
	srIcon:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(srIcon, "ui_chrome", "nav_ico_act_sr")
	srIcon.Parent = subBar

	local searchBox = ClassicTheme.createTextBox(
		subBar,
		"SearchInput",
		"Search rooms or owner...",
		UDim2.new(1, -30, 0, 20),
		UDim2.fromOffset(24, 3)
	)
	searchBox:SetAttribute("ZOffset", 5)

	-- =========================================================================
	-- SCROLLING ROOM LIST
	-- =========================================================================
	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Name = "RoomList"
	listScroll.Size = UDim2.new(1, 0, 1, -96)
	listScroll.Position = UDim2.fromOffset(0, 58)
	listScroll.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	listScroll.BorderSizePixel = 1
	listScroll.BorderColor3 = Color3.fromRGB(0, 0, 0)
	listScroll.ScrollBarThickness = 10
	listScroll.CanvasSize = UDim2.fromOffset(0, 220)
	listScroll:SetAttribute("ZOffset", 4)
	listScroll.Parent = body

	-- =========================================================================
	-- ROOM-O-MATIC CREATE GUEST ROOM PANEL
	-- =========================================================================
	local createPanel = ClassicTheme.createPanel(
		body,
		"CreatePanel",
		UDim2.new(1, 0, 1, -96),
		UDim2.fromOffset(0, 58),
		Color3.fromRGB(246, 248, 250)
	)
	createPanel.Visible = false
	createPanel:SetAttribute("ZOffset", 4)

	local crHdr = ClassicTheme.createLabel(
		createPanel,
		"CrHdr",
		"Room-o-matic: Create Your Own Guest Room",
		UDim2.new(1, -16, 0, 16),
		UDim2.fromOffset(8, 6),
		11,
		true,
		ClassicTheme.Colors.TitleBarBg
	)
	crHdr:SetAttribute("ZOffset", 5)

	local nmLbl = ClassicTheme.createLabel(createPanel, "NmLbl", "Room Name:", UDim2.fromOffset(120, 14), UDim2.fromOffset(8, 26), 10, true)
	nmLbl:SetAttribute("ZOffset", 5)
	local nameInput = ClassicTheme.createTextBox(createPanel, "NameInput", "My Classic Lounge", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 41))
	nameInput:SetAttribute("ZOffset", 5)

	local dsLbl = ClassicTheme.createLabel(createPanel, "DsLbl", "Description:", UDim2.fromOffset(120, 14), UDim2.fromOffset(8, 68), 10, true)
	dsLbl:SetAttribute("ZOffset", 5)
	local descInput = ClassicTheme.createTextBox(createPanel, "DescInput", "Come hang out & trade!", UDim2.new(1, -16, 0, 22), UDim2.fromOffset(8, 83))
	descInput:SetAttribute("ZOffset", 5)

	local flLbl = ClassicTheme.createLabel(createPanel, "FlLbl", "Floorplan Layout:", UDim2.fromOffset(160, 14), UDim2.fromOffset(8, 111), 10, true)
	flLbl:SetAttribute("ZOffset", 5)

	local modelButtons: { [string]: TextButton } = {}
	local modelOrder = { "model_a", "model_b", "model_c" }
	for idx, mId in modelOrder do
		local def = RoomModels[mId]
		local mb = ClassicTheme.createButton(
			createPanel,
			"Model_" .. mId,
			if def ~= nil then def.displayName else mId,
			UDim2.fromOffset(106, 24),
			UDim2.fromOffset(8 + (idx - 1) * 112, 128)
		)
		mb.TextSize = 10
		mb:SetAttribute("ZOffset", 5)
		modelButtons[mId] = mb
	end

	local cpLbl = ClassicTheme.createLabel(createPanel, "CpLbl", "Max Visitors:", UDim2.fromOffset(140, 14), UDim2.fromOffset(8, 158), 10, true)
	cpLbl:SetAttribute("ZOffset", 5)

	local capButtons: { [number]: TextButton } = {}
	for idx, cap in { 10, 25, 50 } do
		local cb = ClassicTheme.createButton(
			createPanel,
			"Cap_" .. tostring(cap),
			tostring(cap) .. " Habbos",
			UDim2.fromOffset(106, 22),
			UDim2.fromOffset(8 + (idx - 1) * 112, 174)
		)
		cb.TextSize = 10
		cb:SetAttribute("ZOffset", 5)
		capButtons[cap] = cb
	end

	local statusLabel = ClassicTheme.createLabel(
		createPanel,
		"Status",
		"",
		UDim2.new(1, -16, 0, 16),
		UDim2.fromOffset(8, 202),
		10,
		false,
		ClassicTheme.Colors.RedFull
	)
	statusLabel:SetAttribute("ZOffset", 5)

	local submitBtn = ClassicTheme.createButton(
		createPanel,
		"CreateBtn",
		"Create & Enter Room",
		UDim2.new(1, -16, 0, 26),
		UDim2.fromOffset(8, 224),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	submitBtn:SetAttribute("ZOffset", 5)

	-- =========================================================================
	-- BOTTOM ROOM-O-MATIC FOOTER BAR (with real `nav_ico_roomomatic` 19x36!)
	-- =========================================================================
	local footer = ClassicTheme.createPanel(
		body,
		"NavFooter",
		UDim2.new(1, 0, 0, 34),
		UDim2.new(0, 0, 1, -34),
		Color3.fromRGB(224, 232, 238)
	)
	footer:SetAttribute("ZOffset", 4)

	local romIcon = Instance.new("ImageLabel")
	romIcon.Size = UDim2.fromOffset(16, 30)
	romIcon.Position = UDim2.fromOffset(6, 2)
	romIcon.BackgroundTransparency = 1
	romIcon:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(romIcon, "ui_chrome", "nav_ico_roomomatic")
	romIcon.Parent = footer

	local createRoomBtn = ClassicTheme.createButton(
		footer,
		"RoomOMaticBtn",
		"Create Your Own Room",
		UDim2.fromOffset(166, 22),
		UDim2.fromOffset(28, 6),
		ClassicTheme.Colors.GoldAccent
	)
	createRoomBtn.TextSize = 10
	createRoomBtn:SetAttribute("ZOffset", 5)

	local refreshBtn = ClassicTheme.createButton(
		footer,
		"RefreshBtn",
		"Refresh",
		UDim2.fromOffset(74, 22),
		UDim2.new(1, -80, 0, 6),
		ClassicTheme.Colors.ButtonBg
	)
	refreshBtn.TextSize = 10
	refreshBtn:SetAttribute("ZOffset", 5)

	local self: NavigatorState = {
		window = win,
		_callbacks = callbacks,
		_activeTab = "public",
		_searchQuery = "",
		_rooms = {},
		_currentRoomId = nil,
		_pubTabBtn = pubTabBtn,
		_pubTabIcon = pubTabIcon,
		_guestTabBtn = guestTabBtn,
		_guestTabIcon = guestTabIcon,
		_subBar = subBar,
		_searchBox = searchBox,
		_listScroll = listScroll,
		_createPanel = createPanel,
		_selectedModelId = "model_a",
		_selectedCap = 25,
		_modelButtons = modelButtons,
		_capButtons = capButtons,
		_nameInput = nameInput,
		_descInput = descInput,
		_statusLabel = statusLabel,
	}

	pubTabBtn.MouseButton1Click:Connect(function()
		self._activeTab = "public"
		refreshTabs(self)
	end)
	guestTabBtn.MouseButton1Click:Connect(function()
		self._activeTab = "private"
		refreshTabs(self)
	end)
	createRoomBtn.MouseButton1Click:Connect(function()
		self._activeTab = if self._activeTab == "create" then "private" else "create"
		refreshTabs(self)
	end)
	refreshBtn.MouseButton1Click:Connect(function()
		callbacks.onRefresh()
	end)

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		self._searchQuery = searchBox.Text
		if self._activeTab == "private" then
			rebuildRoomList(self)
		end
	end)

	for mId, btn in modelButtons do
		btn.MouseButton1Click:Connect(function()
			self._selectedModelId = mId
			refreshCreateSelectors(self)
		end)
	end

	for cap, btn in capButtons do
		btn.MouseButton1Click:Connect(function()
			self._selectedCap = cap
			refreshCreateSelectors(self)
		end)
	end

	submitBtn.MouseButton1Click:Connect(function()
		local rName = string.match(nameInput.Text, "^%s*(.-)%s*$") or ""
		if #rName < 2 then
			statusLabel.Text = "Please enter a room name (at least 2 characters)."
			return
		end
		statusLabel.Text = ""
		callbacks.onCreateRoom(rName, descInput.Text, self._selectedModelId, self._selectedCap)
		nameInput.Text = ""
		descInput.Text = ""
		self._activeTab = "private"
		refreshTabs(self)
	end)

	refreshCreateSelectors(self)
	refreshTabs(self)

	setmetatable(self :: any, NavigatorWindow)
	return (self :: any) :: NavigatorInstance
end

function NavigatorWindow.setRooms(self: NavigatorState, rooms: { any }, currentRoomId: string?)
	self._rooms = rooms
	self._currentRoomId = currentRoomId
	if self._activeTab ~= "create" then
		rebuildRoomList(self)
	end
end

function NavigatorWindow.show(self: NavigatorState)
	self.window:show()
	self._callbacks.onRefresh()
end

function NavigatorWindow.toggle(self: NavigatorState)
	if self.window:isVisible() then
		self.window:hide()
	else
		NavigatorWindow.show(self)
	end
end

return NavigatorWindow
