--!strict
--[[
	ConsoleWindow.luau
	Authentic 1:1 2005-2006 Habbo Hotel V7-V9 Yellow Handheld Console
	(exact pixel layout & bitmaps from hh_messenger.cst `habbo_messenger.window` +
	`console_friends.window` + hh_patch_uk.cst `mes_1_up/down`..`mes_4_up/down`
	with authentic `interface palette_messenger` & `messenger buttons palette`).
	- Bright Yellow PDA chassis (#FFCB00) with yellow dotted titlebar & yellow [X]
	- Dark Charcoal Scanline LCD Screen (`console_screen_l` / `console_screen_m` / `console_screen_r`)
	- Crisp white pixel text + dashed white horizontal dividers
	- 4 Iconic Bottom Icon Tabs: [MY INFO] [FRIENDS] [FIND / MESSAGES] [HELP]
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

type ConsoleTab = "myinfo" | "friends" | "messages" | "help"

type ConsoleWindowState = {
	_win: WindowManager.WindowHandle,
	_callbacks: ConsoleCallbacks,
	_activeTab: ConsoleTab,
	_tabImgs: { [ConsoleTab]: ImageLabel },
	_reqBadge: TextLabel,
	_msgBadge: TextLabel,
	_scroll: ScrollingFrame,
	_lcdFooter: Frame,
	_composeBtn: TextButton,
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

local TAB_SPRITES: { [ConsoleTab]: { up: string, down: string } } = {
	myinfo = { up = "mes_1_up", down = "mes_1_down" },
	friends = { up = "mes_2_up", down = "mes_2_down" },
	messages = { up = "mes_3_up", down = "mes_3_down" },
	help = { up = "mes_4_up", down = "mes_4_down" },
}

local function addLcdDivider(parent: Instance, y: number)
	local img = Instance.new("ImageLabel")
	img.Name = "DashDiv_" .. tostring(y)
	img.Size = UDim2.fromOffset(207, 1)
	img.Position = UDim2.fromOffset(4, y + 3)
	img.BackgroundTransparency = 1
	img:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(img, "ui_chrome", "con_dotted_line")
	img.Parent = parent
end

local function makeLcdButton(parent: Instance, name: string, text: string, size: UDim2, pos: UDim2): TextButton
	local b = Instance.new("TextButton")
	b.Name = name
	b.Size = size
	b.Position = pos
	b.BackgroundColor3 = Color3.fromRGB(72, 72, 72)
	b.BorderColor3 = Color3.fromRGB(220, 220, 220)
	b.BorderSizePixel = 1
	b.Font = ClassicTheme.FontMain
	b.Text = text
	b.TextSize = 9
	b.TextColor3 = Color3.fromRGB(255, 255, 255)
	b.AutoButtonColor = true
	b:SetAttribute("ZOffset", 8)
	b.Parent = parent
	return b
end

local function renderActiveTab(self: ConsoleWindowState)
	for _, child in self._scroll:GetChildren() do
		child:Destroy()
	end

	-- Update the 4 real yellow PDA bottom icon buttons (up vs pressed-down state!)
	for tabId, sprites in TAB_SPRITES do
		local img = self._tabImgs[tabId]
		if img ~= nil then
			RealV7SpriteCache.applySprite(img, "ui_chrome", if self._activeTab == tabId then sprites.down else sprites.up)
		end
	end

	self._reqBadge.Visible = (#self._requests > 0)
	self._reqBadge.Text = tostring(#self._requests)
	self._msgBadge.Visible = (self._unread > 0)
	self._msgBadge.Text = tostring(math.min(99, self._unread))

	local isMsg = (self._activeTab == "messages")
	self._pmBar.Visible = isMsg
	self._lcdFooter.Visible = (self._activeTab == "friends")
	self._scroll.Size = if isMsg
		then UDim2.fromOffset(215, 134)
		elseif self._activeTab == "friends" then UDim2.fromOffset(215, 162)
		else UDim2.fromOffset(215, 188)

	local y = 4

	if self._activeTab == "friends" then
		if #self._friends == 0 then
			local emp = ClassicTheme.createLabel(
				self._scroll,
				"Empty",
				"Your Friend List is empty.\n\nClick any Habbo in a room and press 'Ask to be a friend' on their Info Stand!",
				UDim2.new(1, -12, 0, 72),
				UDim2.fromOffset(6, 10),
				10,
				false,
				ClassicTheme.Colors.ConsoleLcdText
			)
			emp.TextWrapped = true
			emp:SetAttribute("ZOffset", 7)
		else
			for idx, f in self._friends do
				local online = (f.online == true)
				local fid = tonumber(f.userId) or 0
				local fname = tostring(f.name or "Habbo")

				-- Real hh_messenger.cst `mes_smallbuddy_head` (15x17)
				local head = Instance.new("ImageLabel")
				head.Name = "Head_" .. tostring(fid)
				head.Size = UDim2.fromOffset(15, 17)
				head.Position = UDim2.fromOffset(4, y + 2)
				head.BackgroundTransparency = 1
				head.ImageTransparency = if online then 0 else 0.55
				head:SetAttribute("ZOffset", 7)
				RealV7SpriteCache.applySprite(head, "ui_chrome", "console_buddy_head")
				head.Parent = self._scroll

				local statusTag = if online then "ONLINE" else "offline"
				local nameLbl = ClassicTheme.createLabel(
					self._scroll,
					"Name_" .. tostring(fid),
					fname .. "  (" .. statusTag .. ")",
					UDim2.fromOffset(180, 14),
					UDim2.fromOffset(23, y),
					10,
					true,
					if online then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(172, 172, 172)
				)
				nameLbl:SetAttribute("ZOffset", 7)

				local locText = if online
					then (if f.roomName ~= nil then ("In: " .. tostring(f.roomName)) else "In Hotel View")
					else "Last visit: offline"
				local locLbl = ClassicTheme.createLabel(
					self._scroll,
					"Loc_" .. tostring(fid),
					locText,
					UDim2.fromOffset(182, 13),
					UDim2.fromOffset(23, y + 14),
					9,
					false,
					Color3.fromRGB(204, 212, 186)
				)
				locLbl:SetAttribute("ZOffset", 7)

				local btnX = 23
				if online and f.roomId ~= nil then
					local goBtn = makeLcdButton(self._scroll, "Go_" .. tostring(fid), "Follow", UDim2.fromOffset(46, 15), UDim2.fromOffset(btnX, y + 28))
					goBtn.MouseButton1Click:Connect(function()
						self._callbacks.onFollowFriend(fid)
					end)
					btnX += 50
				end

				local msgBtn = makeLcdButton(self._scroll, "Msg_" .. tostring(fid), "Message", UDim2.fromOffset(52, 15), UDim2.fromOffset(btnX, y + 28))
				msgBtn.MouseButton1Click:Connect(function()
					self._pmTargetUserId = fid
					self._pmTargetName = fname
					self._activeTab = "messages"
					self._unread = 0
					self._pmTargetLabel.Text = "To: " .. fname
					renderActiveTab(self)
				end)
				btnX += 56

				local rmBtn = makeLcdButton(self._scroll, "Rm_" .. tostring(fid), "Remove", UDim2.fromOffset(46, 15), UDim2.fromOffset(btnX, y + 28))
				rmBtn.MouseButton1Click:Connect(function()
					self._callbacks.onRemoveFriend(fid)
				end)

				y += 46
				if idx < #self._friends then
					addLcdDivider(self._scroll, y)
					y += 9
				end
			end
		end
	elseif self._activeTab == "myinfo" then
		-- MY INFO & Incoming Friend Requests (exact classic Console screen!)
		local onlineCount = 0
		for _, f in self._friends do
			if f.online == true then
				onlineCount += 1
			end
		end

		local hdr = ClassicTheme.createLabel(
			self._scroll,
			"MyInfoHdr",
			"MY HABBO CONSOLE",
			UDim2.new(1, -10, 0, 14),
			UDim2.fromOffset(6, y),
			10,
			true,
			Color3.fromRGB(255, 224, 102)
		)
		hdr:SetAttribute("ZOffset", 7)
		y += 16

		local summary = ClassicTheme.createLabel(
			self._scroll,
			"Summary",
			string.format("Friends: %d (%d online)\nRequests: %d   |   Unread PMs: %d", #self._friends, onlineCount, #self._requests, self._unread),
			UDim2.new(1, -10, 0, 28),
			UDim2.fromOffset(6, y),
			9,
			false,
			ClassicTheme.Colors.ConsoleLcdText
		)
		summary.TextWrapped = true
		summary:SetAttribute("ZOffset", 7)
		y += 30
		addLcdDivider(self._scroll, y)
		y += 10

		local reqHdr = ClassicTheme.createLabel(
			self._scroll,
			"ReqHdr",
			string.format("Friend Requests (%d):", #self._requests),
			UDim2.new(1, -10, 0, 14),
			UDim2.fromOffset(6, y),
			10,
			true,
			Color3.fromRGB(255, 255, 255)
		)
		reqHdr:SetAttribute("ZOffset", 7)
		y += 16

		if #self._requests == 0 then
			local noneLbl = ClassicTheme.createLabel(
				self._scroll,
				"NoReq",
				"No pending friend requests.",
				UDim2.new(1, -10, 0, 18),
				UDim2.fromOffset(6, y),
				9,
				false,
				Color3.fromRGB(182, 182, 182)
			)
			noneLbl:SetAttribute("ZOffset", 7)
			y += 20
		else
			for _, req in self._requests do
				local rid = tonumber(req.userId) or 0
				local rName = ClassicTheme.createLabel(
					self._scroll,
					"ReqName_" .. tostring(rid),
					tostring(req.name or "Habbo") .. " wants to be friends!",
					UDim2.new(1, -10, 0, 14),
					UDim2.fromOffset(6, y),
					9,
					true,
					Color3.fromRGB(255, 255, 255)
				)
				rName:SetAttribute("ZOffset", 7)

				local accBtn = makeLcdButton(self._scroll, "Acc_" .. tostring(rid), "Accept", UDim2.fromOffset(54, 16), UDim2.fromOffset(6, y + 15))
				accBtn.BackgroundColor3 = Color3.fromRGB(64, 128, 56)
				accBtn.MouseButton1Click:Connect(function()
					self._callbacks.onRespondRequest(rid, true)
				end)

				local decBtn = makeLcdButton(self._scroll, "Dec_" .. tostring(rid), "Decline", UDim2.fromOffset(54, 16), UDim2.fromOffset(66, y + 15))
				decBtn.MouseButton1Click:Connect(function()
					self._callbacks.onRespondRequest(rid, false)
				end)

				y += 36
				addLcdDivider(self._scroll, y)
				y += 9
			end
		end
	elseif self._activeTab == "messages" then
		if #self._messages == 0 then
			local emp = ClassicTheme.createLabel(
				self._scroll,
				"EmptyMsg",
				"No messages yet.\nPick a friend in FRIENDS and press 'Message' to start a Console chat!",
				UDim2.new(1, -12, 0, 56),
				UDim2.fromOffset(6, 10),
				9,
				false,
				Color3.fromRGB(210, 210, 210)
			)
			emp.TextWrapped = true
			emp:SetAttribute("ZOffset", 7)
		else
			for idx, m in self._messages do
				local line = ClassicTheme.createLabel(
					self._scroll,
					"Msg_" .. tostring(idx),
					string.format("%s: %s", m.fromName, m.text),
					UDim2.new(1, -10, 0, 28),
					UDim2.fromOffset(6, y),
					9,
					false,
					Color3.fromRGB(255, 255, 255)
				)
				line.TextWrapped = true
				line:SetAttribute("ZOffset", 7)
				y += 30
				addLcdDivider(self._scroll, y)
				y += 8
			end
		end
	else
		-- HELP TAB (exact classic Habbo Console help!)
		local helpTxt = ClassicTheme.createLabel(
			self._scroll,
			"HelpTxt",
			"HABBO CONSOLE HELP\n\n"
				.. "- MY INFO: View online count & accept incoming Friend Requests.\n\n"
				.. "- FRIENDS: See online friends, Follow them into rooms, or send a Console PM.\n\n"
				.. "- FIND / MSG: Read & send Private Messages.\n\n"
				.. "Tip: The Console icon on the bottom bar flashes yellow when you have new messages!",
			UDim2.new(1, -12, 0, 174),
			UDim2.fromOffset(6, 6),
			9,
			false,
			ClassicTheme.Colors.ConsoleLcdText
		)
		helpTxt.TextWrapped = true
		helpTxt:SetAttribute("ZOffset", 7)
		y = 180
	end

	self._scroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 8, 130))
end

function ConsoleWindow.new(
	wm: WindowManager.WindowManagerInstance,
	callbacks: ConsoleCallbacks
): ConsoleWindowInstance
	-- Exact hh_messenger.cst `habbo_messenger.window` + `console_friends.window` size: 256 x 304
	local win = wm:createCustomWindow("console", 256, 304, 36, 68)
	local body = win.body

	-- Authentic +4px 30% rounded drop shadow (`habbo_messenger.window`)
	local shR = Instance.new("Frame")
	shR.Size = UDim2.new(0, 6, 1, -14)
	shR.Position = UDim2.new(1, -2, 0, 12)
	shR.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	shR.BackgroundTransparency = 0.70
	shR.BorderSizePixel = 0
	shR:SetAttribute("ZOffset", 0)
	shR.Parent = body

	local shB = Instance.new("Frame")
	shB.Size = UDim2.new(1, -14, 0, 6)
	shB.Position = UDim2.new(0, 12, 1, -2)
	shB.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	shB.BackgroundTransparency = 0.70
	shB.BorderSizePixel = 0
	shB:SetAttribute("ZOffset", 0)
	shB.Parent = body

	for _, sc in {
		{ k = "shadow_tr", p = UDim2.new(1, -7, 0, 4) },
		{ k = "shadow_bl", p = UDim2.new(0, 4, 1, -7) },
		{ k = "shadow_br", p = UDim2.new(1, -7, 1, -7) },
	} do
		local cImg = Instance.new("ImageLabel")
		cImg.Size = UDim2.fromOffset(11, 11)
		cImg.Position = sc.p
		cImg.BackgroundTransparency = 1
		cImg.ImageTransparency = 0.70
		cImg:SetAttribute("ZOffset", 0)
		RealV7SpriteCache.applySprite(cImg, "ui_chrome", sc.k)
		cImg.Parent = body
	end

	-- TRUE 9-slice stepped-pixel rounded golden-yellow PDA Chassis (`con_win_*`!)
	local shell = Instance.new("Frame")
	shell.Name = "YellowChassis"
	shell.Size = UDim2.fromScale(1, 1)
	shell.BackgroundTransparency = 1
	shell.BorderSizePixel = 0
	shell:SetAttribute("ZOffset", 1)
	shell.Parent = body

	local yellowFill = Instance.new("Frame")
	yellowFill.Size = UDim2.new(1, -20, 1, -20)
	yellowFill.Position = UDim2.fromOffset(10, 10)
	yellowFill.BackgroundColor3 = ClassicTheme.Colors.ConsoleYellow
	yellowFill.BorderSizePixel = 0
	yellowFill:SetAttribute("ZOffset", 1)
	yellowFill.Parent = shell

	local function addConSlice(sName: string, key: string, sz: UDim2, pos: UDim2, stretch: boolean)
		local img = Instance.new("ImageLabel")
		img.Name = sName
		img.Size = sz
		img.Position = pos
		img.BackgroundTransparency = 1
		img:SetAttribute("ZOffset", 2)
		RealV7SpriteCache.applySprite(img, "ui_chrome", key)
		if stretch then
			img.ScaleType = Enum.ScaleType.Stretch
		end
		img.Parent = shell
	end
	addConSlice("ConTL", "con_win_tl", UDim2.fromOffset(11, 11), UDim2.fromOffset(0, 0), false)
	addConSlice("ConTM", "con_win_tm", UDim2.new(1, -22, 0, 12), UDim2.fromOffset(11, 0), true)
	addConSlice("ConTR", "con_win_tr", UDim2.fromOffset(11, 11), UDim2.new(1, -11, 0, 0), false)
	addConSlice("ConML", "con_win_ml", UDim2.new(0, 12, 1, -22), UDim2.fromOffset(0, 11), true)
	addConSlice("ConMR", "con_win_mr", UDim2.new(0, 12, 1, -22), UDim2.new(1, -12, 0, 11), true)
	addConSlice("ConBL", "con_win_bl", UDim2.fromOffset(11, 11), UDim2.new(0, 0, 1, -11), false)
	addConSlice("ConBM", "con_win_bm", UDim2.new(1, -22, 0, 12), UDim2.new(0, 11, 1, -12), true)
	addConSlice("ConBR", "con_win_br", UDim2.fromOffset(11, 11), UDim2.new(1, -11, 1, -11), false)

	-- Yellow Dotted Title Bar (`con_grid_tl/tm/tr` + `"Habbo Console"` in #996600 + `con_close_up`!)
	local titleBar = Instance.new("Frame")
	titleBar.Name = "ConsoleTitleBar"
	titleBar.Size = UDim2.new(1, -2, 0, 22)
	titleBar.Position = UDim2.fromOffset(1, 2)
	titleBar.BackgroundTransparency = 1
	titleBar.Active = true
	titleBar:SetAttribute("ZOffset", 3)
	titleBar.Parent = shell
	win:attachDragHandle(titleBar)

	local gL = Instance.new("ImageLabel")
	gL.Size = UDim2.fromOffset(16, 17)
	gL.Position = UDim2.fromOffset(3, 2)
	gL.BackgroundTransparency = 1
	gL:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gL, "ui_chrome", "con_grid_tl")
	gL.Parent = titleBar

	local gM = Instance.new("ImageLabel")
	gM.Size = UDim2.new(1, -38, 0, 17)
	gM.Position = UDim2.fromOffset(19, 2)
	gM.BackgroundTransparency = 1
	gM.ScaleType = Enum.ScaleType.Tile
	gM.TileSize = UDim2.fromOffset(2, 17)
	gM:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gM, "ui_chrome", "con_grid_tm")
	gM.Parent = titleBar

	local gR = Instance.new("ImageLabel")
	gR.Size = UDim2.fromOffset(17, 17)
	gR.Position = UDim2.new(1, -20, 0, 2)
	gR.BackgroundTransparency = 1
	gR:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gR, "ui_chrome", "con_grid_tr")
	gR.Parent = titleBar

	local titlePill = Instance.new("Frame")
	titlePill.Size = UDim2.fromOffset(102, 15)
	titlePill.Position = UDim2.new(0.5, -51, 0, 3)
	titlePill.BackgroundColor3 = ClassicTheme.Colors.ConsoleYellow
	titlePill.BorderSizePixel = 0
	titlePill:SetAttribute("ZOffset", 4)
	titlePill.Parent = titleBar

	local titleLbl = ClassicTheme.createLabel(
		titlePill,
		"Title",
		"Habbo Console",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		11,
		true,
		ClassicTheme.Colors.ConsoleTitleText,
		Enum.TextXAlignment.Center
	)
	titleLbl:SetAttribute("ZOffset", 5)

	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.Text = ""
	closeBtn.Size = UDim2.fromOffset(15, 15)
	closeBtn.Position = UDim2.new(1, -21, 0, 3)
	closeBtn.BackgroundTransparency = 1
	closeBtn.BorderSizePixel = 0
	closeBtn:SetAttribute("ZOffset", 6)
	closeBtn.Parent = titleBar

	local closeImg = Instance.new("ImageLabel")
	closeImg.Size = UDim2.fromOffset(13, 13)
	closeImg.Position = UDim2.fromOffset(1, 1)
	closeImg.BackgroundTransparency = 1
	closeImg:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "con_close_up")
	closeImg.Parent = closeBtn
	closeBtn.MouseButton1Click:Connect(function()
		win:hide()
	end)

	-- =========================================================================
	-- REAL DARK CHARCOAL SCANLINE LCD SCREEN (`console_screen_l/m/r`, 235x208)
	-- =========================================================================
	local lcdWrap = Instance.new("Frame")
	lcdWrap.Name = "LcdScreen"
	lcdWrap.Size = UDim2.fromOffset(235, 208)
	lcdWrap.Position = UDim2.fromOffset(10, 26)
	lcdWrap.BackgroundTransparency = 1
	lcdWrap:SetAttribute("ZOffset", 3)
	lcdWrap.Parent = shell

	local scrL = Instance.new("ImageLabel")
	scrL.Size = UDim2.fromOffset(10, 208)
	scrL.Position = UDim2.fromOffset(0, 0)
	scrL.BackgroundTransparency = 1
	scrL:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(scrL, "ui_chrome", "console_screen_l")
	scrL.Parent = lcdWrap

	local scrM = Instance.new("ImageLabel")
	scrM.Size = UDim2.fromOffset(215, 208)
	scrM.Position = UDim2.fromOffset(10, 0)
	scrM.BackgroundTransparency = 1
	scrM.ScaleType = Enum.ScaleType.Stretch
	scrM:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(scrM, "ui_chrome", "console_screen_m")
	scrM.Parent = lcdWrap

	local scrR = Instance.new("ImageLabel")
	scrR.Size = UDim2.fromOffset(10, 208)
	scrR.Position = UDim2.fromOffset(225, 0)
	scrR.BackgroundTransparency = 1
	scrR:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(scrR, "ui_chrome", "console_screen_r")
	scrR.Parent = lcdWrap

	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "LcdScroll"
	scroll.Size = UDim2.fromOffset(215, 162)
	scroll.Position = UDim2.fromOffset(10, 9)
	scroll.BackgroundTransparency = 1
	scroll.BorderSizePixel = 0
	scroll.ScrollBarThickness = 8
	scroll.ScrollBarImageColor3 = Color3.fromRGB(220, 220, 220)
	scroll.CanvasSize = UDim2.fromOffset(0, 0)
	scroll:SetAttribute("ZOffset", 6)
	scroll.Parent = lcdWrap

	-- Friends LCD footer (`[?]`, `[Compose a message]`, matching `console_friends.window`!)
	local lcdFooter = Instance.new("Frame")
	lcdFooter.Name = "LcdFooter"
	lcdFooter.Size = UDim2.fromOffset(215, 24)
	lcdFooter.Position = UDim2.fromOffset(10, 176)
	lcdFooter.BackgroundTransparency = 1
	lcdFooter:SetAttribute("ZOffset", 6)
	lcdFooter.Parent = lcdWrap

	local helpIconBtn = Instance.new("ImageButton")
	helpIconBtn.Name = "MiniHelp"
	helpIconBtn.Size = UDim2.fromOffset(13, 13)
	helpIconBtn.Position = UDim2.fromOffset(4, 3)
	helpIconBtn.BackgroundTransparency = 1
	helpIconBtn:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(helpIconBtn, "ui_chrome", "console_help")
	helpIconBtn.Parent = lcdFooter

	local composeBtn = makeLcdButton(lcdFooter, "ComposeBtn", "Compose a message", UDim2.fromOffset(146, 18), UDim2.fromOffset(24, 1))

	-- PM Composer Bar (inside LCD bottom when Messages tab is open)
	local pmBar = Instance.new("Frame")
	pmBar.Name = "PmBar"
	pmBar.Size = UDim2.fromOffset(215, 52)
	pmBar.Position = UDim2.fromOffset(10, 148)
	pmBar.BackgroundColor3 = Color3.fromRGB(44, 44, 44)
	pmBar.BorderColor3 = Color3.fromRGB(168, 168, 168)
	pmBar.BorderSizePixel = 1
	pmBar.Visible = false
	pmBar:SetAttribute("ZOffset", 7)
	pmBar.Parent = lcdWrap

	local pmTargetLabel = ClassicTheme.createLabel(
		pmBar,
		"PmTarget",
		"To: (select friend in FRIENDS)",
		UDim2.new(1, -8, 0, 14),
		UDim2.fromOffset(4, 2),
		9,
		true,
		Color3.fromRGB(255, 224, 102)
	)
	pmTargetLabel:SetAttribute("ZOffset", 8)

	local pmInput = ClassicTheme.createTextBox(
		pmBar,
		"PmInput",
		"Type message...",
		UDim2.new(1, -56, 0, 22),
		UDim2.fromOffset(4, 22)
	)
	pmInput:SetAttribute("ZOffset", 8)

	local sendPmBtn = makeLcdButton(pmBar, "SendPm", "Send", UDim2.fromOffset(44, 22), UDim2.new(1, -48, 0, 22))
	sendPmBtn.BackgroundColor3 = Color3.fromRGB(64, 128, 56)

	-- =========================================================================
	-- 4 REAL ICONIC YELLOW PDA BOTTOM TABS (`mes_1_up/down` .. `mes_4_up/down`!)
	-- Exact `console_friends.window` coordinates: 47..48 x 49 each at bottom!
	-- =========================================================================
	local tabImgs: { [ConsoleTab]: ImageLabel } = {}
	local tabDefs: { { id: ConsoleTab, x: number, w: number } } = {
		{ id = "myinfo", x = 31, w = 47 },
		{ id = "friends", x = 78, w = 48 },
		{ id = "messages", x = 126, w = 48 },
		{ id = "help", x = 174, w = 48 },
	}

	local tabButtons: { [ConsoleTab]: TextButton } = {}
	for _, td in tabDefs do
		local tb = Instance.new("TextButton")
		tb.Name = "Tab_" .. td.id
		tb.Text = ""
		tb.Size = UDim2.fromOffset(td.w, 49)
		tb.Position = UDim2.fromOffset(td.x, 244)
		tb.BackgroundTransparency = 1
		tb.BorderSizePixel = 0
		tb:SetAttribute("ZOffset", 5)
		tb.Parent = shell

		local img = Instance.new("ImageLabel")
		img.Name = "TabImg"
		img.Size = UDim2.fromOffset(td.w, 49)
		img.BackgroundTransparency = 1
		img:SetAttribute("ZOffset", 6)
		RealV7SpriteCache.applySprite(img, "ui_chrome", TAB_SPRITES[td.id].up)
		img.Parent = tb

		tabImgs[td.id] = img
		tabButtons[td.id] = tb
	end

	local function makeTabPip(parent: Instance, name: string): TextLabel
		local pip = ClassicTheme.createLabel(
			parent,
			name,
			"0",
			UDim2.fromOffset(16, 12),
			UDim2.new(1, -17, 0, 2),
			9,
			true,
			Color3.fromRGB(255, 255, 255),
			Enum.TextXAlignment.Center
		)
		pip.BackgroundColor3 = Color3.fromRGB(204, 42, 36)
		pip.BackgroundTransparency = 0
		pip.BorderColor3 = Color3.fromRGB(0, 0, 0)
		pip.BorderSizePixel = 1
		pip.Visible = false
		pip:SetAttribute("ZOffset", 8)
		return pip
	end

	local reqBadge = makeTabPip(tabButtons.myinfo, "ReqBadge")
	local msgBadge = makeTabPip(tabButtons.messages, "MsgBadge")

	local self: ConsoleWindowState = {
		_win = win,
		_callbacks = callbacks,
		_activeTab = "friends",
		_tabImgs = tabImgs,
		_reqBadge = reqBadge,
		_msgBadge = msgBadge,
		_scroll = scroll,
		_lcdFooter = lcdFooter,
		_composeBtn = composeBtn,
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

	tabButtons.myinfo.MouseButton1Click:Connect(function()
		self._activeTab = "myinfo"
		renderActiveTab(self)
	end)
	tabButtons.friends.MouseButton1Click:Connect(function()
		self._activeTab = "friends"
		renderActiveTab(self)
	end)
	tabButtons.messages.MouseButton1Click:Connect(function()
		self._activeTab = "messages"
		self._unread = 0
		renderActiveTab(self)
	end)
	tabButtons.help.MouseButton1Click:Connect(function()
		self._activeTab = "help"
		renderActiveTab(self)
	end)
	helpIconBtn.MouseButton1Click:Connect(function()
		self._activeTab = "help"
		renderActiveTab(self)
	end)
	composeBtn.MouseButton1Click:Connect(function()
		if self._pmTargetUserId == nil and #self._friends > 0 then
			self._pmTargetUserId = tonumber(self._friends[1].userId) or 0
			self._pmTargetName = tostring(self._friends[1].name or "Habbo")
			self._pmTargetLabel.Text = "To: " .. self._pmTargetName
		end
		self._activeTab = "messages"
		self._unread = 0
		renderActiveTab(self)
	end)

	local function dispatchPM()
		local tid = self._pmTargetUserId
		local txt = string.match(self._pmInput.Text, "^%s*(.-)%s*$") or ""
		if tid ~= nil and tid ~= 0 and txt ~= "" then
			self._callbacks.onSendPM(tid, txt)
			self._pmInput.Text = ""
		end
	end
	sendPmBtn.MouseButton1Click:Connect(dispatchPM)
	pmInput.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			dispatchPM()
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
	self._requests = if type(packet.requests) == "table" then packet.requests else {}
	renderActiveTab(self)
end

function ConsoleWindow.receivePM(self: ConsoleWindowState, packet: any)
	if type(packet) ~= "table" then
		return
	end
	local msg: InboxMessage = {
		fromUserId = tonumber(packet.fromUserId) or 0,
		fromName = tostring(packet.fromName or "Habbo"),
		toUserId = tonumber(packet.toUserId) or 0,
		text = tostring(packet.text or ""),
	}
	table.insert(self._messages, msg)
	if #self._messages > 40 then
		table.remove(self._messages, 1)
	end
	if self._pmTargetUserId == nil and msg.fromUserId ~= 0 then
		self._pmTargetUserId = msg.fromUserId
		self._pmTargetName = msg.fromName
		self._pmTargetLabel.Text = "To: " .. msg.fromName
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
	if self._win:isVisible() and self._activeTab == "messages" then
		self._unread = 0
		renderActiveTab(self)
	end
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
