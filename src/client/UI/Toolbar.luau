--!strict
--[[
	Toolbar.luau
	Authentic 1:1 2005-2006 Habbo Hotel V7-V9 Bottom Bar & Room Bar
	(exact layout & pixel coordinates from hh_room.cst `room_bar.window` + hh_interface.cst).
	- 54px bottom bar (`alapalkki_bg`)
	- Left: Speech Mode dropdown (`Say` / `Shout` + `dropdown_arrow`) + active Whisper chip
	- Center: Real rounded white Habbo chat pill (`field_l` / `field_m` / `field_r`)
	          + live rollover tooltip line (`room_tooltip_text`) directly underneath!
	- Right: Exact 6 iconic V7 isometric sprites + drop shadows in Sulake order:
	         [Console] [Navigator] [Purse] [Catalogue] [Giant Hand] [Help/Info]
	- Above bar (bottom-left): Floating classic `room_info` title/owner + compact room/avatar utilities
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type ToolbarCallbacks = {
	onHotelView: () -> (),
	onToggleNavigator: () -> (),
	onToggleHand: () -> (),
	onToggleCatalog: () -> (),
	onTogglePurse: () -> (),
	onToggleConsole: () -> (),
	onToggleWardrobe: () -> (),
	onToggleBadges: () -> (),
	onToggleRoomInfo: () -> (),
	onToggleRoomSettings: () -> (),
	onToggleZoom: () -> (),
	onSendChat: (text: string, mode: "CHAT" | "SHOUT" | "WHISPER", whisperTargetUserId: number?) -> (),
	onQuickAction: (actionType: string, param: number?) -> (),
}

export type ToolbarInstance = {
	setInRoom: (self: ToolbarInstance, inRoom: boolean, roomName: string?, ownerName: string?) -> (),
	setZoomLabel: (self: ToolbarInstance, zoom: number) -> (),
	setCredits: (self: ToolbarInstance, credits: number) -> (),
	setConsoleUnread: (self: ToolbarInstance, unreadCount: number) -> (),
	setWhisperTarget: (self: ToolbarInstance, userId: number?, name: string?) -> (),
	showNotice: (self: ToolbarInstance, msg: string) -> (),
	destroy: (self: ToolbarInstance) -> (),
}

type ToolbarState = {
	_callbacks: ToolbarCallbacks,
	_bar: Frame,
	_roomOverlay: Frame,
	_roomNameLabel: TextLabel,
	_roomOwnerLabel: TextLabel,
	_tooltipLabel: TextLabel,
	_noticeLabel: TextLabel,
	_chatWrap: Frame,
	_chatMode: "CHAT" | "SHOUT",
	_whisperUserId: number?,
	_whisperName: string?,
	_modeBtn: TextButton,
	_modeText: TextLabel,
	_whisperChip: TextButton,
	_chatPill: Frame,
	_chatInput: TextBox,
	_zoomBtn: TextButton,
	_roomInfoBtn: TextButton,
	_roomSettingsBtn: TextButton,
	_hotelViewBtn: TextButton,
	_handBtn: TextButton,
	_handIcon: ImageLabel,
	_consoleIcon: ImageLabel,
	_consoleBadge: TextLabel,
	_purseBadge: TextLabel,
	_credits: number,
	_unread: number,
	_inRoom: boolean,
	_danceCycle: number,
}

local Toolbar = {}
Toolbar.__index = Toolbar

local BAR_H = 54

local function refreshChatBarLayout(self: ToolbarState)
	local hasWhisper = (self._whisperUserId ~= nil)
	self._whisperChip.Visible = hasWhisper and self._inRoom
	self._chatWrap.Visible = self._inRoom
	self._modeBtn.Visible = self._inRoom
	if hasWhisper then
		self._whisperChip.Text = "To: " .. (self._whisperName or "Habbo") .. " [x]"
		self._chatPill.Position = UDim2.fromOffset(204, 14)
		self._chatPill.Size = UDim2.new(1, -448, 0, 19)
		self._chatInput.PlaceholderText = "Type a whisper..."
	else
		self._chatPill.Position = UDim2.fromOffset(96, 14)
		self._chatPill.Size = UDim2.new(1, -340, 0, 19)
		self._chatInput.PlaceholderText = "Click here to chat (:sit, :wave, :dance 1-4)..."
	end
	self._modeText.Text = if self._chatMode == "SHOUT" then "Shout" else "Say"
	self._modeBtn.BackgroundColor3 = if self._chatMode == "SHOUT"
		then Color3.fromRGB(255, 224, 102)
		else Color3.fromRGB(238, 238, 238)
end

function Toolbar.new(parent: Instance, callbacks: ToolbarCallbacks): ToolbarInstance
	-- Exact 54px Habbo V7 bottom bar (hh_room.cst `room_bar.window`)
	local bar = Instance.new("Frame")
	bar.Name = "ClassicToolbar"
	bar.Size = UDim2.new(1, 0, 0, BAR_H)
	bar.Position = UDim2.new(0, 0, 1, -BAR_H)
	bar.BackgroundColor3 = Color3.fromRGB(48, 52, 58)
	bar.BorderSizePixel = 0
	bar.Active = true
	bar.ZIndex = 700000
	bar.Parent = parent

	-- Real hh_interface.cst `alapalkki_bg` (1x54) tiled horizontally across full bar
	local bgStrip = Instance.new("ImageLabel")
	bgStrip.Name = "RealToolbarBg"
	bgStrip.Size = UDim2.fromScale(1, 1)
	bgStrip.Position = UDim2.fromOffset(0, 0)
	bgStrip.BackgroundTransparency = 1
	bgStrip.ZIndex = 700000
	RealV7SpriteCache.applySprite(bgStrip, "ui_chrome", "toolbar_bg")
	bgStrip.ScaleType = Enum.ScaleType.Stretch
	bgStrip.Parent = bar

	-- =========================================================================
	-- FLOATING BOTTOM-LEFT ROOM BAR (exact room_bar.window `room_info` above bar)
	-- =========================================================================
	local roomOverlay = Instance.new("Frame")
	roomOverlay.Name = "RoomBarOverlay"
	roomOverlay.BackgroundTransparency = 1
	roomOverlay.Size = UDim2.fromOffset(420, 48)
	roomOverlay.Position = UDim2.new(0, 12, 1, -(BAR_H + 50))
	roomOverlay.ZIndex = 700001
	roomOverlay.Parent = parent

	local roomNameLabel = ClassicTheme.createLabel(
		roomOverlay,
		"RoomInfoName",
		"",
		UDim2.fromOffset(300, 16),
		UDim2.fromOffset(4, 0),
		12,
		true,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Left
	)
	roomNameLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	roomNameLabel.TextStrokeTransparency = 0
	roomNameLabel.ZIndex = 700002

	local roomOwnerLabel = ClassicTheme.createLabel(
		roomOverlay,
		"RoomInfoOwner",
		"",
		UDim2.fromOffset(300, 13),
		UDim2.fromOffset(4, 15),
		10,
		false,
		Color3.fromRGB(204, 214, 222),
		Enum.TextXAlignment.Left
	)
	roomOwnerLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	roomOwnerLabel.TextStrokeTransparency = 0.1
	roomOwnerLabel.ZIndex = 700002

	local function miniRoomBtn(name: string, label: string, x: number, w: number, bg: Color3?): TextButton
		local b = ClassicTheme.createButton(
			roomOverlay,
			name,
			label,
			UDim2.fromOffset(w, 17),
			UDim2.fromOffset(x, 30),
			bg or Color3.fromRGB(224, 228, 232),
			Color3.fromRGB(16, 16, 16)
		)
		b.TextSize = 9
		b.ZIndex = 700003
		return b
	end

	local hotelViewBtn = miniRoomBtn("HotelBtn", "Hotel", 4, 42, Color3.fromRGB(255, 203, 0))
	local lookBtn = miniRoomBtn("LookBtn", "Looks", 49, 42)
	local badgeBtn = miniRoomBtn("BadgeBtn", "Club", 94, 36)
	local roomInfoBtn = miniRoomBtn("InfoBtn", "Info", 133, 34)
	local roomSettingsBtn = miniRoomBtn("SettingsBtn", "Settings", 170, 50)
	local zoomBtn = miniRoomBtn("ZoomBtn", "1x", 223, 26)
	local waveBtn = miniRoomBtn("QuickWave", "Wave", 256, 38)
	local sitBtn = miniRoomBtn("QuickSit", "Sit", 297, 30)
	local danceBtn = miniRoomBtn("QuickDance", "Dance", 330, 42)

	-- =========================================================================
	-- LEFT: SPEECH MODE DROPDOWN (`int_speechmode_dropmenu`: 80x17 at locH: 12)
	-- =========================================================================
	local modeBtn = Instance.new("TextButton")
	modeBtn.Name = "ModeBtn"
	modeBtn.Text = ""
	modeBtn.Size = UDim2.fromOffset(78, 19)
	modeBtn.Position = UDim2.fromOffset(12, 14)
	modeBtn.BackgroundColor3 = Color3.fromRGB(238, 238, 238)
	modeBtn.BorderColor3 = Color3.fromRGB(0, 0, 0)
	modeBtn.BorderSizePixel = 1
	modeBtn.AutoButtonColor = true
	modeBtn.ZIndex = 700002
	modeBtn.Parent = bar

	local modeText = ClassicTheme.createLabel(
		modeBtn,
		"ModeText",
		"Say",
		UDim2.new(1, -18, 1, 0),
		UDim2.fromOffset(6, 0),
		10,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left
	)
	modeText.ZIndex = 700003

	local dropArrow = Instance.new("ImageLabel")
	dropArrow.Name = "DropArrow"
	dropArrow.Size = UDim2.fromOffset(13, 15)
	dropArrow.Position = UDim2.new(1, -15, 0, 2)
	dropArrow.BackgroundTransparency = 1
	dropArrow.ZIndex = 700003
	RealV7SpriteCache.applySprite(dropArrow, "ui_chrome", "dropdown_arrow")
	dropArrow.Parent = modeBtn

	-- =========================================================================
	-- CENTER: REAL ROUNDED WHITE HABBO CHAT PILL (`field_l` + `field_m` + `field_r`)
	-- =========================================================================
	local chatWrap = Instance.new("Frame")
	chatWrap.Name = "ChatWrap"
	chatWrap.BackgroundTransparency = 1
	chatWrap.Size = UDim2.fromScale(1, 1)
	chatWrap.Position = UDim2.fromOffset(0, 0)
	chatWrap.ZIndex = 700001
	chatWrap.Parent = bar

	local whisperChip = ClassicTheme.createButton(
		chatWrap,
		"WhisperChip",
		"To: Habbo [x]",
		UDim2.fromOffset(104, 19),
		UDim2.fromOffset(96, 14),
		Color3.fromRGB(224, 214, 244)
	)
	whisperChip.TextSize = 9
	whisperChip.Visible = false
	whisperChip.ZIndex = 700003

	local chatPill = Instance.new("Frame")
	chatPill.Name = "ChatPill"
	chatPill.BackgroundTransparency = 1
	chatPill.Size = UDim2.new(1, -340, 0, 19)
	chatPill.Position = UDim2.fromOffset(96, 14)
	chatPill.ZIndex = 700002
	chatPill.Parent = chatWrap

	local fieldL = Instance.new("ImageLabel")
	fieldL.Name = "FieldL"
	fieldL.Size = UDim2.fromOffset(6, 17)
	fieldL.Position = UDim2.fromOffset(0, 1)
	fieldL.BackgroundTransparency = 1
	fieldL.ZIndex = 700002
	RealV7SpriteCache.applySprite(fieldL, "ui_chrome", "field_l")
	fieldL.Parent = chatPill

	local fieldM = Instance.new("ImageLabel")
	fieldM.Name = "FieldM"
	fieldM.Size = UDim2.new(1, -12, 0, 17)
	fieldM.Position = UDim2.fromOffset(6, 1)
	fieldM.BackgroundTransparency = 1
	fieldM.ZIndex = 700002
	RealV7SpriteCache.applySprite(fieldM, "ui_chrome", "field_m")
	fieldM.ScaleType = Enum.ScaleType.Stretch
	fieldM.Parent = chatPill

	local fieldR = Instance.new("ImageLabel")
	fieldR.Name = "FieldR"
	fieldR.Size = UDim2.fromOffset(6, 17)
	fieldR.Position = UDim2.new(1, -6, 0, 1)
	fieldR.BackgroundTransparency = 1
	fieldR.ZIndex = 700002
	RealV7SpriteCache.applySprite(fieldR, "ui_chrome", "field_r")
	fieldR.Parent = chatPill

	local chatInput = Instance.new("TextBox")
	chatInput.Name = "ChatInput"
	chatInput.Size = UDim2.new(1, -16, 0, 15)
	chatInput.Position = UDim2.fromOffset(8, 2)
	chatInput.BackgroundTransparency = 1
	chatInput.BorderSizePixel = 0
	chatInput.Font = ClassicTheme.FontMain
	chatInput.Text = ""
	chatInput.PlaceholderText = "Click here to chat (:sit, :wave, :dance 1-4)..."
	chatInput.PlaceholderColor3 = Color3.fromRGB(128, 128, 128)
	chatInput.TextSize = 11
	chatInput.TextColor3 = Color3.fromRGB(0, 0, 0)
	chatInput.TextXAlignment = Enum.TextXAlignment.Left
	chatInput.ClearTextOnFocus = false
	chatInput.ZIndex = 700004
	chatInput.Parent = chatPill

	-- Exact `room_tooltip_text` directly below chat pill (locV: 36 inside 54px bar!)
	local tooltipLabel = ClassicTheme.createLabel(
		bar,
		"RoomTooltip",
		"Welcome to Hablox Hotel!",
		UDim2.new(1, -356, 0, 14),
		UDim2.fromOffset(100, 36),
		10,
		false,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Left
	)
	tooltipLabel.ZIndex = 700003

	-- =========================================================================
	-- RIGHT: EXACT 6 CLASSIC V7 ISOMETRIC TOOLBAR ICONS + DROP SHADOWS
	-- Exact order & spacing from `room_bar.window`:
	--   [Console 20x35] [Navigator 35x35] [Purse 27x31] [Catalogue 22x34] [Hand 42x23] [Help 20x30]
	-- =========================================================================
	local iconTray = Instance.new("Frame")
	iconTray.Name = "ClassicIconTray"
	iconTray.BackgroundTransparency = 1
	iconTray.Size = UDim2.fromOffset(234, BAR_H)
	iconTray.Position = UDim2.new(1, -236, 0, 0)
	iconTray.ZIndex = 700002
	iconTray.Parent = bar

	local function createToolbarIcon(
		name: string,
		x: number,
		y: number,
		w: number,
		h: number,
		spriteKey: string,
		shadowKey: string?,
		tooltipFn: () -> string,
		onClick: () -> ()
	): (TextButton, ImageLabel)
		local hit = Instance.new("TextButton")
		hit.Name = name
		hit.Text = ""
		hit.BackgroundTransparency = 1
		hit.BorderSizePixel = 0
		hit.Size = UDim2.fromOffset(w + 6, BAR_H - 6)
		hit.Position = UDim2.fromOffset(x - 3, 3)
		hit.AutoButtonColor = false
		hit.ZIndex = 700004
		hit.Parent = iconTray

		if shadowKey ~= nil then
			local sd = Instance.new("ImageLabel")
			sd.Name = "Shadow"
			sd.Size = UDim2.fromOffset(w, h)
			sd.Position = UDim2.fromOffset(3, y - 1)
			sd.BackgroundTransparency = 1
			sd.ImageTransparency = 0.25
			sd.ZIndex = 700003
			RealV7SpriteCache.applySprite(sd, "ui_chrome", shadowKey)
			sd.Parent = hit
		end

		local img = Instance.new("ImageLabel")
		img.Name = "Icon"
		img.Size = UDim2.fromOffset(w, h)
		img.Position = UDim2.fromOffset(3, y - 3)
		img.BackgroundTransparency = 1
		img.ZIndex = 700005
		RealV7SpriteCache.applySprite(img, "ui_chrome", spriteKey)
		img.Parent = hit

		hit.MouseEnter:Connect(function()
			img.Position = UDim2.fromOffset(3, y - 5)
			tooltipLabel.Text = tooltipFn()
		end)
		hit.MouseLeave:Connect(function()
			img.Position = UDim2.fromOffset(3, y - 3)
		end)
		hit.MouseButton1Click:Connect(onClick)
		return hit, img
	end

	local selfCredits = 200
	local selfUnread = 0

	local consoleBtn, consoleIcon = createToolbarIcon(
		"ConsoleBtn",
		6,
		11,
		20,
		35,
		"icon_console_dark",
		"icon_console_sd",
		function()
			return if selfUnread > 0
				then string.format("Habbo Console (%d unread)", selfUnread)
				else "Habbo Console (Friends & Messages)"
		end,
		function()
			callbacks.onToggleConsole()
		end
	)
	local consoleBadge = ClassicTheme.createLabel(
		consoleBtn,
		"UnreadPip",
		"",
		UDim2.fromOffset(18, 12),
		UDim2.fromOffset(12, 2),
		9,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	consoleBadge.BackgroundColor3 = Color3.fromRGB(204, 42, 36)
	consoleBadge.BackgroundTransparency = 0
	consoleBadge.BorderColor3 = Color3.fromRGB(0, 0, 0)
	consoleBadge.BorderSizePixel = 1
	consoleBadge.Visible = false
	consoleBadge.ZIndex = 700006

	createToolbarIcon(
		"NavBtn",
		37,
		11,
		35,
		35,
		"icon_hotel",
		"icon_hotel_sd",
		function()
			return "Hotel Navigator (Rooms & Spaces)"
		end,
		function()
			callbacks.onToggleNavigator()
		end
	)

	local purseBtn, _purseIcon = createToolbarIcon(
		"PurseBtn",
		80,
		14,
		27,
		31,
		"icon_purse",
		"icon_purse_sd",
		function()
			return string.format("Habbo Purse (%d Habbo Credits)", selfCredits)
		end,
		function()
			callbacks.onTogglePurse()
		end
	)
	local purseBadge = ClassicTheme.createLabel(
		purseBtn,
		"CreditsPip",
		"200",
		UDim2.fromOffset(34, 11),
		UDim2.fromOffset(0, 36),
		9,
		true,
		Color3.fromRGB(255, 211, 101),
		Enum.TextXAlignment.Center
	)
	purseBadge.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	purseBadge.TextStrokeTransparency = 0
	purseBadge.ZIndex = 700006

	createToolbarIcon(
		"CatalogBtn",
		118,
		11,
		22,
		34,
		"icon_catalog",
		"icon_catalog_sd",
		function()
			return "Habbo Catalogue (Furniture & Spaces)"
		end,
		function()
			callbacks.onToggleCatalog()
		end
	)

	local handBtn, handIcon = createToolbarIcon(
		"HandBtn",
		148,
		18,
		42,
		23,
		"icon_hand",
		"icon_hand_sd",
		function()
			return "My Hand (Furniture Inventory)"
		end,
		function()
			callbacks.onToggleHand()
		end
	)

	createToolbarIcon(
		"HelpBtn",
		200,
		14,
		20,
		30,
		"icon_help",
		"icon_help_sd",
		function()
			return "Room Info & Hotel Help"
		end,
		function()
			callbacks.onToggleRoomInfo()
		end
	)

	-- Transient center notice above bottom bar
	local noticeLabel = ClassicTheme.createLabel(
		bar,
		"Notice",
		"",
		UDim2.fromOffset(480, 18),
		UDim2.new(0.5, -240, 0, -24),
		11,
		true,
		ClassicTheme.Colors.GoldAccent,
		Enum.TextXAlignment.Center
	)
	noticeLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	noticeLabel.TextStrokeTransparency = 0
	noticeLabel.ZIndex = 700006

	local self: ToolbarState = {
		_callbacks = callbacks,
		_bar = bar,
		_roomOverlay = roomOverlay,
		_roomNameLabel = roomNameLabel,
		_roomOwnerLabel = roomOwnerLabel,
		_tooltipLabel = tooltipLabel,
		_noticeLabel = noticeLabel,
		_chatWrap = chatWrap,
		_chatMode = "CHAT",
		_whisperUserId = nil,
		_whisperName = nil,
		_modeBtn = modeBtn,
		_modeText = modeText,
		_whisperChip = whisperChip,
		_chatPill = chatPill,
		_chatInput = chatInput,
		_zoomBtn = zoomBtn,
		_roomInfoBtn = roomInfoBtn,
		_roomSettingsBtn = roomSettingsBtn,
		_hotelViewBtn = hotelViewBtn,
		_handBtn = handBtn,
		_handIcon = handIcon,
		_consoleIcon = consoleIcon,
		_consoleBadge = consoleBadge,
		_purseBadge = purseBadge,
		_credits = 200,
		_unread = 0,
		_inRoom = false,
		_danceCycle = 0,
	}

	hotelViewBtn.MouseButton1Click:Connect(function()
		callbacks.onHotelView()
	end)
	lookBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleWardrobe()
	end)
	badgeBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleBadges()
	end)
	roomInfoBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleRoomInfo()
	end)
	roomSettingsBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleRoomSettings()
	end)
	zoomBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleZoom()
	end)

	modeBtn.MouseButton1Click:Connect(function()
		self._chatMode = if self._chatMode == "CHAT" then "SHOUT" else "CHAT"
		refreshChatBarLayout(self)
	end)

	whisperChip.MouseButton1Click:Connect(function()
		self._whisperUserId = nil
		self._whisperName = nil
		refreshChatBarLayout(self)
	end)

	local function dispatchChat()
		if not self._inRoom then
			return
		end
		local text = string.match(chatInput.Text, "^%s*(.-)%s*$") or ""
		if text == "" then
			return
		end
		chatInput.Text = ""
		local mode: "CHAT" | "SHOUT" | "WHISPER" = if self._whisperUserId ~= nil then "WHISPER" else self._chatMode
		callbacks.onSendChat(text, mode, self._whisperUserId)
	end

	chatInput.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			dispatchChat()
		end
	end)

	waveBtn.MouseButton1Click:Connect(function()
		callbacks.onQuickAction("wave", nil)
	end)
	sitBtn.MouseButton1Click:Connect(function()
		callbacks.onQuickAction("sit", nil)
	end)
	danceBtn.MouseButton1Click:Connect(function()
		self._danceCycle = (self._danceCycle % 4) + 1
		callbacks.onQuickAction("dance", self._danceCycle)
	end)

	-- Keep closure vars synced on updates
	local inst: any = self
	setmetatable(inst, Toolbar)
	local origSetCredits = Toolbar.setCredits
	local origSetUnread = Toolbar.setConsoleUnread
	inst.setCredits = function(s: ToolbarState, credits: number)
		selfCredits = credits
		origSetCredits(s, credits)
	end
	inst.setConsoleUnread = function(s: ToolbarState, unreadCount: number)
		selfUnread = unreadCount
		origSetUnread(s, unreadCount)
	end

	refreshChatBarLayout(self)
	return inst :: ToolbarInstance
end

function Toolbar.setInRoom(self: ToolbarState, inRoom: boolean, roomName: string?, ownerName: string?)
	self._inRoom = inRoom
	self._bar.Visible = inRoom
	self._roomOverlay.Visible = inRoom
	self._roomInfoBtn.Visible = inRoom
	self._roomSettingsBtn.Visible = inRoom
	self._hotelViewBtn.Text = if inRoom then "Hotel" else "Lounge"
	self._handIcon.ImageTransparency = if inRoom then 0 else 0.45
	if inRoom then
		self._roomNameLabel.Text = "Room: " .. (roomName or "Room")
		self._roomOwnerLabel.Text = if ownerName ~= nil and ownerName ~= ""
			then ("Owner: " .. ownerName)
			else "Owner: Habbo Staff"
		self._tooltipLabel.Text = ""
	else
		self._roomNameLabel.Text = ""
		self._roomOwnerLabel.Text = ""
		self._whisperUserId = nil
		self._whisperName = nil
		self._tooltipLabel.Text = ""
	end
	refreshChatBarLayout(self)
end

function Toolbar.setZoomLabel(self: ToolbarState, zoom: number)
	self._zoomBtn.Text = tostring(zoom) .. "x"
end

function Toolbar.setCredits(self: ToolbarState, credits: number)
	self._credits = credits
	self._purseBadge.Text = tostring(credits)
end

function Toolbar.setConsoleUnread(self: ToolbarState, unreadCount: number)
	self._unread = unreadCount
	if unreadCount > 0 then
		RealV7SpriteCache.applySprite(self._consoleIcon, "ui_chrome", "icon_console")
		self._consoleBadge.Text = tostring(math.min(99, unreadCount))
		self._consoleBadge.Visible = true
	else
		RealV7SpriteCache.applySprite(self._consoleIcon, "ui_chrome", "icon_console_dark")
		self._consoleBadge.Visible = false
	end
end

function Toolbar.setWhisperTarget(self: ToolbarState, userId: number?, name: string?)
	self._whisperUserId = userId
	self._whisperName = name
	refreshChatBarLayout(self)
	if userId ~= nil then
		self._chatInput:CaptureFocus()
	end
end

function Toolbar.showNotice(self: ToolbarState, msg: string)
	self._noticeLabel.Text = msg
	self._tooltipLabel.Text = msg
	task.delay(3.5, function()
		if self._noticeLabel.Text == msg then
			self._noticeLabel.Text = ""
		end
	end)
end

function Toolbar.destroy(self: ToolbarState)
	self._roomOverlay:Destroy()
	self._bar:Destroy()
end

return Toolbar
