--!strict
--[[
	ConsoleWindow.luau
	Authentic 2005 Habbo Hotel v7 Console (Handheld Messenger using real hh_messenger.cst bitmaps).
	Features:
	- Real hh_messenger.cst purple/lavender screen header (console_screen_l/m/r + console_buddy_head)
	- Friends tab: online/offline indicators, current room, Follow-to-Room, PM, Remove
	- Requests tab: incoming friend requests with Accept / Decline
	- Messages tab: private message thread inbox + filtered PM composer
]]

local WindowManager = require(script.Parent.WindowManager)
local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type ConsoleCallbacks = {
	onRespondRequest: (requesterUserId: number, accept: boolean) -> (),
	onRemoveFriend: (friendUserId: number) -> (),
	onFollowFriend: (friendUserId: number) -> (),
	onSendPM: (targetUserId: number, text: string) -> (),
}

export type ConsoleWindowInstance = {
	toggle: (self: ConsoleWindowInstance) -> (),
	open: (self: ConsoleWindowInstance) -> (),
	close: (self: ConsoleWindowInstance) -> (),
	isOpen: (self: ConsoleWindowInstance) -> boolean,
	updateSnapshot: (self: ConsoleWindowInstance, packet: any) -> (),
	receivePM: (self: ConsoleWindowInstance, packet: any) -> (),
	openPMTo: (self: ConsoleWindowInstance, targetUserId: number, targetName: string) -> (),
	getUnreadCount: (self: ConsoleWindowInstance) -> number,
	destroy: (self: ConsoleWindowInstance) -> (),
}

type InboxMessage = {
	fromUserId: number,
	fromName: string,
	toUserId: number,
	text: string,
}

type ConsoleWindowState = {
	_win: WindowManager.WindowHandle,
	_callbacks: ConsoleCallbacks,
	_activeTab: "friends" | "requests" | "messages",
	_tabFriendsBtn: TextButton,
	_tabReqBtn: TextButton,
	_tabMsgBtn: TextButton,
	_statusLabel: TextLabel,
	_scroll: ScrollingFrame,
	_pmBar: Frame,
	_pmTargetLabel: TextLabel,
	_pmInput: TextBox,
	_friends: { any },
	_requests: { any },
	_messages: { InboxMessage },
	_pmTargetUserId: number?,
	_pmTargetName: string,
	_unread: number,
}

local ConsoleWindow = {}
ConsoleWindow.__index = ConsoleWindow

local function renderActiveTab(self: ConsoleWindowState)
	for _, child in self._scroll:GetChildren() do
		child:Destroy()
	end

	self._tabFriendsBtn.BackgroundColor3 = if self._activeTab == "friends"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonTabIdle
	self._tabReqBtn.BackgroundColor3 = if self._activeTab == "requests"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonTabIdle
	self._tabMsgBtn.BackgroundColor3 = if self._activeTab == "messages"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonTabIdle

	self._tabReqBtn.Text = if #self._requests > 0
		then string.format("Req (%d)", #self._requests)
		else "Requests"
	self._tabMsgBtn.Text = if self._unread > 0
		then string.format("Msg (%d)", self._unread)
		else "Messages"

	self._pmBar.Visible = (self._activeTab == "messages")
	self._scroll.Size = if self._activeTab == "messages"
		then UDim2.new(1, -12, 1, -158)
		else UDim2.new(1, -12, 1, -104)

	local y = 4
	if self._activeTab == "friends" then
		if #self._friends == 0 then
			ClassicTheme.createLabel(
				self._scroll,
				"Empty",
				"No friends yet! Click any Habbo in a room and press '+ Friend' on their Info Stand.",
				UDim2.new(1, -12, 0, 40),
				UDim2.fromOffset(6, 12),
				10,
				false,
				ClassicTheme.Colors.TextMuted
			).TextWrapped = true
		else
			for _, f in self._friends do
				local online = (f.online == true)
				local row = ClassicTheme.createPanel(
					self._scroll,
					"Friend_" .. tostring(f.userId),
					UDim2.new(1, -10, 0, 42),
					UDim2.fromOffset(4, y),
					if online then Color3.fromRGB(238, 248, 232) else ClassicTheme.Colors.PanelBg
				)
				local dot = Instance.new("Frame")
				dot.Size = UDim2.fromOffset(8, 8)
				dot.Position = UDim2.fromOffset(6, 9)
				dot.BackgroundColor3 = if online then ClassicTheme.Colors.GreenOk else ClassicTheme.Colors.TextMuted
				dot.BorderSizePixel = 1
				dot.BorderColor3 = ClassicTheme.Colors.BorderDark
				dot.Parent = row

				ClassicTheme.createLabel(
					row,
					"Name",
					tostring(f.name or "Habbo"),
					UDim2.fromOffset(120, 16),
					UDim2.fromOffset(18, 4),
					11,
					true,
					ClassicTheme.Colors.TextDark
				)

				local locText = if online
					then (if f.roomName ~= nil then ("In: " .. tostring(f.roomName)) else "Online (Hotel View)")
					else "Offline"
				ClassicTheme.createLabel(
					row,
					"Loc",
					locText,
					UDim2.fromOffset(156, 14),
					UDim2.fromOffset(18, 22),
					9,
					false,
					ClassicTheme.Colors.TextMuted
				)

				local fid = tonumber(f.userId) or 0
				local fname = tostring(f.name or "Habbo")

				if online and f.roomId ~= nil then
					local followBtn = ClassicTheme.createButton(
						row,
						"Follow",
						"Go",
						UDim2.fromOffset(30, 20),
						UDim2.new(1, -102, 0, 10),
						ClassicTheme.Colors.GreenOk,
						ClassicTheme.Colors.TextLight
					)
					followBtn.TextSize = 9
					followBtn.MouseButton1Click:Connect(function()
						self._callbacks.onFollowFriend(fid)
					end)
				end

				local pmBtn = ClassicTheme.createButton(
					row,
					"PM",
					"PM",
					UDim2.fromOffset(32, 20),
					UDim2.new(1, -68, 0, 10),
					ClassicTheme.Colors.ButtonPrimary,
					ClassicTheme.Colors.TextLight
				)
				pmBtn.TextSize = 9
				pmBtn.MouseButton1Click:Connect(function()
					self._pmTargetUserId = fid
					self._pmTargetName = fname
					self._activeTab = "messages"
					self._unread = 0
					self._pmTargetLabel.Text = "To: " .. fname
					renderActiveTab(self)
				end)

				local delBtn = ClassicTheme.createButton(
					row,
					"Del",
					"X",
					UDim2.fromOffset(22, 20),
					UDim2.new(1, -30, 0, 10),
					ClassicTheme.Colors.ButtonBg
				)
				delBtn.TextSize = 9
				delBtn.MouseButton1Click:Connect(function()
					self._callbacks.onRemoveFriend(fid)
				end)

				y += 46
			end
		end
	elseif self._activeTab == "requests" then
		if #self._requests == 0 then
			ClassicTheme.createLabel(
				self._scroll,
				"EmptyReq",
				"No pending friend requests.",
				UDim2.new(1, -12, 0, 24),
				UDim2.fromOffset(6, 12),
				10,
				false,
				ClassicTheme.Colors.TextMuted
			)
		else
			for _, req in self._requests do
				local row = ClassicTheme.createPanel(
					self._scroll,
					"Req_" .. tostring(req.userId),
					UDim2.new(1, -10, 0, 34),
					UDim2.fromOffset(4, y),
					Color3.fromRGB(248, 242, 214)
				)
				ClassicTheme.createLabel(
					row,
					"Name",
					tostring(req.name or "Habbo"),
					UDim2.fromOffset(140, 24),
					UDim2.fromOffset(8, 5),
					11,
					true,
					ClassicTheme.Colors.TextDark
				)
				local rid = tonumber(req.userId) or 0
				local accBtn = ClassicTheme.createButton(
					row,
					"Accept",
					"Accept",
					UDim2.fromOffset(52, 22),
					UDim2.new(1, -110, 0, 6),
					ClassicTheme.Colors.GreenOk,
					ClassicTheme.Colors.TextLight
				)
				accBtn.TextSize = 9
				accBtn.MouseButton1Click:Connect(function()
					self._callbacks.onRespondRequest(rid, true)
				end)
				local decBtn = ClassicTheme.createButton(
					row,
					"Decline",
					"No",
					UDim2.fromOffset(42, 22),
					UDim2.new(1, -50, 0, 6),
					ClassicTheme.Colors.RedFull,
					ClassicTheme.Colors.TextLight
				)
				decBtn.TextSize = 9
				decBtn.MouseButton1Click:Connect(function()
					self._callbacks.onRespondRequest(rid, false)
				end)
				y += 38
			end
		end
	else
		self._unread = 0
		if #self._messages == 0 then
			ClassicTheme.createLabel(
				self._scroll,
				"EmptyMsg",
				"No console messages yet. Pick a friend and click 'PM' to start chatting!",
				UDim2.new(1, -12, 0, 36),
				UDim2.fromOffset(6, 10),
				10,
				false,
				ClassicTheme.Colors.TextMuted
			).TextWrapped = true
		else
			for idx, msg in self._messages do
				local bubble = ClassicTheme.createPanel(
					self._scroll,
					"Msg_" .. tostring(idx),
					UDim2.new(1, -10, 0, 34),
					UDim2.fromOffset(4, y),
					ClassicTheme.Colors.PanelBg
				)
				ClassicTheme.createLabel(
					bubble,
					"From",
					msg.fromName .. ":",
					UDim2.new(1, -12, 0, 13),
					UDim2.fromOffset(6, 2),
					10,
					true,
					ClassicTheme.Colors.BlueLink
				)
				local bodyLbl = ClassicTheme.createLabel(
					bubble,
					"Text",
					msg.text,
					UDim2.new(1, -12, 0, 16),
					UDim2.fromOffset(6, 15),
					10,
					false,
					ClassicTheme.Colors.TextDark
				)
				bodyLbl.TextTruncate = Enum.TextTruncate.AtEnd
				y += 38
			end
		end
	end

	self._scroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 6, 60))
end

function ConsoleWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: ConsoleCallbacks): ConsoleWindowInstance
	local win = wm:createWindow("console", "Habbo Console", 296, 354, 412, 74)
	local body = win.body

	-- Authentic hh_messenger.cst lavender Console LCD header bar
	local lcd = ClassicTheme.createPanel(
		body,
		"ConsoleLCD",
		UDim2.new(1, -12, 0, 44),
		UDim2.fromOffset(6, 6),
		Color3.fromRGB(190, 180, 214)
	)
	local lcdLeft = Instance.new("ImageLabel")
	lcdLeft.Size = UDim2.fromOffset(20, 44)
	lcdLeft.Position = UDim2.fromOffset(0, 0)
	lcdLeft.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(lcdLeft, "ui_chrome", "console_screen_l")
	lcdLeft.Parent = lcd

	local lcdMid = Instance.new("ImageLabel")
	lcdMid.Size = UDim2.new(1, -40, 1, 0)
	lcdMid.Position = UDim2.fromOffset(20, 0)
	lcdMid.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(lcdMid, "ui_chrome", "console_screen_m")
	lcdMid.Parent = lcd

	local lcdRight = Instance.new("ImageLabel")
	lcdRight.Size = UDim2.fromOffset(20, 44)
	lcdRight.Position = UDim2.new(1, -20, 0, 0)
	lcdRight.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(lcdRight, "ui_chrome", "console_screen_r")
	lcdRight.Parent = lcd

	local buddyIcon = Instance.new("ImageLabel")
	buddyIcon.Size = UDim2.fromOffset(22, 22)
	buddyIcon.Position = UDim2.fromOffset(10, 11)
	buddyIcon.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(buddyIcon, "ui_chrome", "console_buddy_head")
	buddyIcon.Parent = lcd

	local statusLabel = ClassicTheme.createLabel(
		lcd,
		"Status",
		"Habbo Console • 0 Friends Online",
		UDim2.new(1, -44, 0, 26),
		UDim2.fromOffset(38, 9),
		11,
		true,
		ClassicTheme.Colors.BorderDark
	)

	-- Classic Console Tabs
	local tabFriendsBtn = ClassicTheme.createButton(body, "TabFriends", "Friends", UDim2.fromOffset(88, 22), UDim2.fromOffset(6, 56))
	local tabReqBtn = ClassicTheme.createButton(body, "TabReq", "Requests", UDim2.fromOffset(92, 22), UDim2.fromOffset(98, 56))
	local tabMsgBtn = ClassicTheme.createButton(body, "TabMsg", "Messages", UDim2.fromOffset(90, 22), UDim2.fromOffset(194, 56))

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "ConsoleList"
	scroll.Size = UDim2.new(1, -12, 1, -104)
	scroll.Position = UDim2.fromOffset(6, 84)
	scroll.BackgroundColor3 = ClassicTheme.Colors.PanelInset
	scroll.BorderSizePixel = 1
	scroll.BorderColor3 = ClassicTheme.Colors.BorderDark
	scroll.ScrollBarThickness = 8
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll.Parent = body

	-- PM Composer bar (visible on Messages tab)
	local pmBar = ClassicTheme.createPanel(
		body,
		"PMBar",
		UDim2.new(1, -12, 0, 48),
		UDim2.new(0, 6, 1, -54),
		ClassicTheme.Colors.PanelBg
	)
	pmBar.Visible = false

	local pmTargetLabel = ClassicTheme.createLabel(
		pmBar,
		"Target",
		"Select a friend to message",
		UDim2.new(1, -12, 0, 14),
		UDim2.fromOffset(6, 2),
		10,
		true,
		ClassicTheme.Colors.TextMuted
	)
	local pmInput = ClassicTheme.createTextBox(
		pmBar,
		"PMInput",
		"Type console message...",
		UDim2.new(1, -66, 0, 24),
		UDim2.fromOffset(6, 19)
	)
	local pmSendBtn = ClassicTheme.createButton(
		pmBar,
		"PMSend",
		"Send",
		UDim2.fromOffset(50, 24),
		UDim2.new(1, -56, 0, 19),
		ClassicTheme.Colors.GoldAccent
	)

	local self: ConsoleWindowState = {
		_win = win,
		_callbacks = callbacks,
		_activeTab = "friends",
		_tabFriendsBtn = tabFriendsBtn,
		_tabReqBtn = tabReqBtn,
		_tabMsgBtn = tabMsgBtn,
		_statusLabel = statusLabel,
		_scroll = scroll,
		_pmBar = pmBar,
		_pmTargetLabel = pmTargetLabel,
		_pmInput = pmInput,
		_friends = {},
		_requests = {},
		_messages = {},
		_pmTargetUserId = nil,
		_pmTargetName = "",
		_unread = 0,
	}
	setmetatable(self :: any, ConsoleWindow)

	tabFriendsBtn.MouseButton1Click:Connect(function()
		self._activeTab = "friends"
		renderActiveTab(self)
	end)
	tabReqBtn.MouseButton1Click:Connect(function()
		self._activeTab = "requests"
		renderActiveTab(self)
	end)
	tabMsgBtn.MouseButton1Click:Connect(function()
		self._activeTab = "messages"
		self._unread = 0
		renderActiveTab(self)
	end)

	local function submitPM()
		local targetId = self._pmTargetUserId
		local txt = self._pmInput.Text
		if targetId ~= nil and txt ~= "" then
			self._callbacks.onSendPM(targetId, txt)
			self._pmInput.Text = ""
		end
	end
	pmSendBtn.MouseButton1Click:Connect(submitPM)
	pmInput.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitPM()
		end
	end)

	renderActiveTab(self)
	return (self :: any) :: ConsoleWindowInstance
end

function ConsoleWindow.updateSnapshot(self: ConsoleWindowState, packet: any)
	if type(packet) ~= "table" then
		return
	end
	self._friends = if type(packet.friends) == "table" then packet.friends else {}
	self._requests = if type(packet.incomingRequests) == "table" then packet.incomingRequests else {}

	local onlineCount = 0
	for _, f in self._friends do
		if f.online == true then
			onlineCount += 1
		end
	end
	self._statusLabel.Text = string.format("Console • %d/%d Online", onlineCount, #self._friends)
	renderActiveTab(self)
end

function ConsoleWindow.receivePM(self: ConsoleWindowState, packet: any)
	if type(packet) ~= "table" then
		return
	end
	table.insert(self._messages, {
		fromUserId = tonumber(packet.fromUserId) or 0,
		fromName = tostring(packet.fromName or "Habbo"),
		toUserId = tonumber(packet.toUserId) or 0,
		text = tostring(packet.text or ""),
	})
	if #self._messages > 40 then
		table.remove(self._messages, 1)
	end
	if not self._win:isVisible() or self._activeTab ~= "messages" then
		self._unread += 1
	end
	renderActiveTab(self)
end

function ConsoleWindow.openPMTo(self: ConsoleWindowState, targetUserId: number, targetName: string)
	self._pmTargetUserId = targetUserId
	self._pmTargetName = targetName
	self._pmTargetLabel.Text = "To: " .. targetName
	self._activeTab = "messages"
	self._unread = 0
	self._win:show()
	renderActiveTab(self)
end

function ConsoleWindow.getUnreadCount(self: ConsoleWindowState): number
	return self._unread + #self._requests
end

function ConsoleWindow.toggle(self: ConsoleWindowState)
	self._win:toggle()
end

function ConsoleWindow.open(self: ConsoleWindowState)
	self._win:show()
end

function ConsoleWindow.close(self: ConsoleWindowState)
	self._win:hide()
end

function ConsoleWindow.isOpen(self: ConsoleWindowState): boolean
	return self._win:isVisible()
end

function ConsoleWindow.destroy(self: ConsoleWindowState)
	self._win.root:Destroy()
end

return ConsoleWindow
