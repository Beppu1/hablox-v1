--!strict
--[[
	NavigatorWindow.luau
	Classic 2005-2006 Habbo Hotel Navigator floating window.
	Tabs: [Public Spaces] | [Guest Rooms] | [Create Room]
	Displays authentic room occupancy meters, owner info, Enter buttons, and Guest Room creation.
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

type NavigatorState = {
	window: WindowManager.WindowHandle,
	_callbacks: NavigatorCallbacks,
	_activeTab: "public" | "private" | "create",
	_rooms: { any },
	_currentRoomId: string?,
	_tabButtons: { [string]: TextButton },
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

local function rebuildRoomList(self: NavigatorState)
	for _, child in self._listScroll:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local wantType = if self._activeTab == "public" then "public" else "private"
	local rowY = 4
	local shown = 0

	for _, room in self._rooms do
		if room.roomType == wantType then
			shown += 1
			local isCurrent = (room.roomId == self._currentRoomId)
			local row = ClassicTheme.createPanel(
				self._listScroll,
				"Row_" .. room.roomId,
				UDim2.new(1, -12, 0, 44),
				UDim2.fromOffset(4, rowY),
				if isCurrent then Color3.fromRGB(252, 242, 206) else ClassicTheme.Colors.PanelInset
			)
			row:SetAttribute("ZOffset", 6)

			-- Occupancy color pip
			local occBadge = ClassicTheme.createPanel(
				row,
				"Occ",
				UDim2.fromOffset(42, 20),
				UDim2.fromOffset(6, 12),
				ClassicTheme.getOccupancyColor(room.occupantCount, room.maxUsers)
			)
			occBadge:SetAttribute("ZOffset", 7)

			local occTxt = ClassicTheme.createLabel(
				occBadge,
				"OccTxt",
				string.format("%d/%d", room.occupantCount, room.maxUsers),
				UDim2.fromScale(1, 1),
				UDim2.fromOffset(0, 0),
				10,
				true,
				ClassicTheme.Colors.TextLight,
				Enum.TextXAlignment.Center
			)
			occTxt:SetAttribute("ZOffset", 8)

			-- Milestone 4: Real hh_navigator.cst door access indicator on Guest Rooms
			local nameOffsetX = 56
			if wantType ~= "public" then
				local mode = tostring(room.accessMode or "open")
				local doorKey = if mode == "password"
					then "door_password"
					elseif mode == "doorbell" then "door_closed"
					else "door_open"
				local doorImg = Instance.new("ImageLabel")
				doorImg.Name = "DoorIcon"
				doorImg.Size = UDim2.fromOffset(18, 22)
				doorImg.Position = UDim2.fromOffset(52, 11)
				doorImg.BackgroundTransparency = 1
				doorImg:SetAttribute("ZOffset", 7)
				RealV7SpriteCache.applySprite(doorImg, "ui_chrome", doorKey)
				doorImg.Parent = row
				nameOffsetX = 74
			end

			local nameLbl = ClassicTheme.createLabel(
				row,
				"Name",
				room.name,
				UDim2.new(1, -(nameOffsetX + 76), 0, 18),
				UDim2.fromOffset(nameOffsetX, 4),
				12,
				true,
				ClassicTheme.Colors.TextDark,
				Enum.TextXAlignment.Left
			)
			nameLbl:SetAttribute("ZOffset", 7)

			local subText = if wantType == "public"
				then (room.description or "Public Space")
				else string.format("Owner: %s  (%s)", room.ownerName or "Habbo", room.modelId or "model_a")
			local subLbl = ClassicTheme.createLabel(
				row,
				"Sub",
				subText,
				UDim2.new(1, -(nameOffsetX + 76), 0, 16),
				UDim2.fromOffset(nameOffsetX, 22),
				10,
				false,
				ClassicTheme.Colors.TextMuted,
				Enum.TextXAlignment.Left
			)
			subLbl:SetAttribute("ZOffset", 7)

			local enterBtn = ClassicTheme.createButton(
				row,
				"Go",
				if isCurrent then "Here" else "Go",
				UDim2.fromOffset(58, 24),
				UDim2.new(1, -66, 0, 10),
				if isCurrent then ClassicTheme.Colors.ButtonTabIdle else ClassicTheme.Colors.ButtonPrimary,
				if isCurrent then ClassicTheme.Colors.TextDark else ClassicTheme.Colors.TextLight
			)
			enterBtn:SetAttribute("ZOffset", 7)
			enterBtn.MouseButton1Click:Connect(function()
				self._callbacks.onEnterRoom(room.roomId)
			end)

			rowY += 48
		end
	end

	if shown == 0 then
		local emptyLbl = ClassicTheme.createLabel(
			self._listScroll,
			"Empty",
			"No rooms in this category yet.",
			UDim2.new(1, -16, 0, 24),
			UDim2.fromOffset(8, 12),
			11,
			false,
			ClassicTheme.Colors.TextMuted,
			Enum.TextXAlignment.Center
		)
		emptyLbl:SetAttribute("ZOffset", 6)
	end

	self._listScroll.CanvasSize = UDim2.fromOffset(0, math.max(rowY + 8, 220))
end

local function refreshTabs(self: NavigatorState)
	for tabId, btn in self._tabButtons do
		btn.BackgroundColor3 = if tabId == self._activeTab
			then ClassicTheme.Colors.ButtonTabActive
			else ClassicTheme.Colors.ButtonTabIdle
	end
	local isCreate = (self._activeTab == "create")
	self._listScroll.Visible = not isCreate
	self._createPanel.Visible = isCreate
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

function NavigatorWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: NavigatorCallbacks): NavigatorInstance
	local win = wm:createWindow("navigator", "Hotel Navigator", 370, 356, 36, 48, nil)
	local body = win.body

	local tabButtons: { [string]: TextButton } = {}
	local tabDefs = {
		{ id = "public", label = "Public Spaces", x = 0, w = 108 },
		{ id = "private", label = "Guest Rooms", x = 110, w = 104 },
		{ id = "create", label = "Create Room", x = 216, w = 96 },
	}
	for _, t in tabDefs do
		local b = ClassicTheme.createButton(
			body,
			"Tab_" .. t.id,
			t.label,
			UDim2.fromOffset(t.w, 24),
			UDim2.fromOffset(t.x, 0),
			ClassicTheme.Colors.ButtonTabIdle,
			ClassicTheme.Colors.TextDark
		)
		b:SetAttribute("ZOffset", 4)
		tabButtons[t.id] = b
	end

	local refreshBtn = ClassicTheme.createButton(
		body,
		"RefreshBtn",
		"Reload",
		UDim2.fromOffset(48, 24),
		UDim2.new(1, -48, 0, 0),
		ClassicTheme.Colors.ButtonBg,
		ClassicTheme.Colors.TextDark
	)
	refreshBtn:SetAttribute("ZOffset", 4)

	-- Room list scrolling container
	local listScroll = Instance.new("ScrollingFrame")
	listScroll.Name = "RoomList"
	listScroll.Size = UDim2.new(1, 0, 1, -30)
	listScroll.Position = UDim2.fromOffset(0, 28)
	listScroll.BackgroundColor3 = ClassicTheme.Colors.PanelBg
	listScroll.BorderSizePixel = 1
	listScroll.BorderColor3 = ClassicTheme.Colors.BorderDark
	listScroll.ScrollBarThickness = 8
	listScroll.CanvasSize = UDim2.fromOffset(0, 220)
	listScroll:SetAttribute("ZOffset", 4)
	listScroll.Parent = body

	-- Create Room panel
	local createPanel = ClassicTheme.createPanel(
		body,
		"CreatePanel",
		UDim2.new(1, 0, 1, -30),
		UDim2.fromOffset(0, 28),
		ClassicTheme.Colors.PanelBg
	)
	createPanel:SetAttribute("ZOffset", 4)
	createPanel.Visible = false

	local l1 = ClassicTheme.createLabel(createPanel, "L1", "Room Name:", UDim2.fromOffset(120, 16), UDim2.fromOffset(10, 8), 11, true)
	l1:SetAttribute("ZOffset", 5)
	local nameInput = ClassicTheme.createTextBox(createPanel, "NameBox", "My Classic Lounge", UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 26))
	nameInput:SetAttribute("ZOffset", 5)

	local l2 = ClassicTheme.createLabel(createPanel, "L2", "Description:", UDim2.fromOffset(120, 16), UDim2.fromOffset(10, 56), 11, true)
	l2:SetAttribute("ZOffset", 5)
	local descInput = ClassicTheme.createTextBox(createPanel, "DescBox", "Come hang out!", UDim2.new(1, -20, 0, 24), UDim2.fromOffset(10, 74))
	descInput:SetAttribute("ZOffset", 5)

	local l3 = ClassicTheme.createLabel(createPanel, "L3", "Floor Layout:", UDim2.fromOffset(140, 16), UDim2.fromOffset(10, 106), 11, true)
	l3:SetAttribute("ZOffset", 5)

	local modelButtons: { [string]: TextButton } = {}
	for idx, mId in RoomModels.GuestModelIds do
		local mb = ClassicTheme.createButton(
			createPanel,
			"M_" .. mId,
			string.upper(string.gsub(mId, "model_", "Model ")),
			UDim2.fromOffset(80, 24),
			UDim2.fromOffset(10 + (idx - 1) * 85, 126),
			ClassicTheme.Colors.ButtonBg
		)
		mb:SetAttribute("ZOffset", 5)
		modelButtons[mId] = mb
	end

	local l4 = ClassicTheme.createLabel(createPanel, "L4", "Max Visitors:", UDim2.fromOffset(140, 16), UDim2.fromOffset(10, 158), 11, true)
	l4:SetAttribute("ZOffset", 5)

	local capButtons: { [number]: TextButton } = {}
	local caps = { 10, 25, 35, 50 }
	for idx, cap in caps do
		local cb = ClassicTheme.createButton(
			createPanel,
			"Cap_" .. tostring(cap),
			tostring(cap),
			UDim2.fromOffset(58, 22),
			UDim2.fromOffset(10 + (idx - 1) * 64, 178),
			ClassicTheme.Colors.ButtonBg
		)
		cb:SetAttribute("ZOffset", 5)
		capButtons[cap] = cb
	end

	local statusLabel = ClassicTheme.createLabel(
		createPanel,
		"Status",
		"",
		UDim2.new(1, -20, 0, 18),
		UDim2.fromOffset(10, 208),
		10,
		false,
		ClassicTheme.Colors.RedFull
	)
	statusLabel:SetAttribute("ZOffset", 5)

	local submitBtn = ClassicTheme.createButton(
		createPanel,
		"CreateBtn",
		"Create & Enter Room",
		UDim2.new(1, -20, 0, 28),
		UDim2.fromOffset(10, 232),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	submitBtn:SetAttribute("ZOffset", 5)

	local self: NavigatorState = {
		window = win,
		_callbacks = callbacks,
		_activeTab = "public",
		_rooms = {},
		_currentRoomId = nil,
		_tabButtons = tabButtons,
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

	for tabId, btn in tabButtons do
		btn.MouseButton1Click:Connect(function()
			self._activeTab = tabId :: any
			refreshTabs(self)
		end)
	end

	refreshBtn.MouseButton1Click:Connect(function()
		callbacks.onRefresh()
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
		self.window:focus()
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
