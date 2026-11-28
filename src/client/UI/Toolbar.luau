--!strict
--[[
	Toolbar.luau
	Classic 2005-2006 Habbo bottom toolbar & chat bar (Milestones 1, 2 & 3).
	- Left: Hotel, Navigator, Hand, Catalog, Look, Badges, Room, Zoom 1x/2x
	- Center: Say/Shout toggle + active Whisper target pill + Chat TextBox (TextChatService compliant)
	- Right: Quick self-actions (Wave, Sit, Dance)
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
	setInRoom: (self: ToolbarInstance, inRoom: boolean, roomName: string?) -> (),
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
	_chatMode: "CHAT" | "SHOUT",
	_whisperUserId: number?,
	_whisperName: string?,
	_modeBtn: TextButton,
	_whisperChip: TextButton,
	_chatInput: TextBox,
	_zoomBtn: TextButton,
	_roomInfoBtn: TextButton,
	_roomSettingsBtn: TextButton,
	_hotelViewBtn: TextButton,
	_purseBtn: TextButton,
	_consoleBtn: TextButton,
	_noticeLabel: TextLabel,
	_inRoom: boolean,
	_danceCycle: number,
}

local Toolbar = {}
Toolbar.__index = Toolbar

local function refreshChatBarLayout(self: ToolbarState)
	local hasWhisper = (self._whisperUserId ~= nil)
	self._whisperChip.Visible = hasWhisper
	if hasWhisper then
		self._whisperChip.Text = "To: " .. (self._whisperName or "Habbo") .. " [x]"
		self._chatInput.Position = UDim2.fromOffset(172, 9)
		self._chatInput.Size = UDim2.new(1, -214, 0, 26)
		self._chatInput.PlaceholderText = "Type a whisper..."
	else
		self._chatInput.Position = UDim2.fromOffset(58, 9)
		self._chatInput.Size = UDim2.new(1, -100, 0, 26)
		self._chatInput.PlaceholderText = if self._inRoom
			then "Click here to chat (:sit, :wave, :dance 1-4)..."
			else "Enter a room via Navigator to chat..."
	end
	self._modeBtn.Text = if self._chatMode == "SHOUT" then "Shout" else "Say"
	self._modeBtn.BackgroundColor3 = if self._chatMode == "SHOUT"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonBg
end

function Toolbar.new(parent: Instance, callbacks: ToolbarCallbacks): ToolbarInstance
	local bar = Instance.new("Frame")
	bar.Name = "ClassicToolbar"
	bar.Size = UDim2.new(1, 0, 0, 46)
	bar.Position = UDim2.new(0, 0, 1, -46)
	bar.BackgroundColor3 = ClassicTheme.Colors.ToolbarBg
	bar.BorderSizePixel = 0
	bar.Active = true
	bar.ZIndex = 700000
	bar.Parent = parent

	-- Real hh_interface.cst alapalkki_bg classic Habbo toolbar texture strip
	local bgStrip = Instance.new("ImageLabel")
	bgStrip.Name = "RealToolbarBg"
	bgStrip.Size = UDim2.fromScale(1, 1)
	bgStrip.Position = UDim2.fromOffset(0, 0)
	bgStrip.ZIndex = 700000
	RealV7SpriteCache.applySprite(bgStrip, "ui_chrome", "toolbar_bg")
	bgStrip.Parent = bar

	local topLine = Instance.new("Frame")
	topLine.Name = "TopBorder"
	topLine.Size = UDim2.new(1, 0, 0, 2)
	topLine.BackgroundColor3 = ClassicTheme.Colors.ToolbarTopLine
	topLine.BorderSizePixel = 0
	topLine.ZIndex = 700001
	topLine.Parent = bar

	local function leftBtn(name: string, label: string, x: number, w: number, bg: Color3?, iconKey: string?): TextButton
		local b = ClassicTheme.createButton(
			bar,
			name,
			label,
			UDim2.fromOffset(w, 32),
			UDim2.fromOffset(x, 7),
			bg or ClassicTheme.Colors.ButtonBg
		)
		b.TextSize = 9
		b.ZIndex = 700002
		if iconKey ~= nil then
			local ic = Instance.new("ImageLabel")
			ic.Name = "Icon"
			ic.ZIndex = 700003
			local rect = RealV7SpriteCache.applySprite(ic, "ui_chrome", iconKey)
			if rect ~= nil then
				local scale = math.min(20 / math.max(1, rect.w), 20 / math.max(1, rect.h), 1)
				local iw = math.max(12, math.round(rect.w * scale))
				local ih = math.max(12, math.round(rect.h * scale))
				ic.Size = UDim2.fromOffset(iw, ih)
				ic.Position = UDim2.fromOffset(math.floor((w - iw) * 0.5), 1)
				ic.Parent = b
				b.TextYAlignment = Enum.TextYAlignment.Bottom
			end
		end
		return b
	end

	local hotelViewBtn = leftBtn("HotelBtn", "Hotel", 4, 40, ClassicTheme.Colors.GoldAccent, "icon_hotel")
	local navBtn = leftBtn("NavBtn", "Nav", 47, 42, ClassicTheme.Colors.ButtonPrimary, "icon_nav")
	navBtn.TextColor3 = ClassicTheme.Colors.TextLight
	local handBtn = leftBtn("HandBtn", "Hand", 92, 42, Color3.fromRGB(238, 224, 174), "icon_hand")
	local catalogBtn = leftBtn("CatalogBtn", "Shop", 137, 42, Color3.fromRGB(246, 206, 114), "icon_catalog")
	local purseBtn = leftBtn("PurseBtn", "200c", 182, 46, Color3.fromRGB(246, 232, 162), "icon_purse")
	local consoleBtn = leftBtn("ConsoleBtn", "Console", 231, 48, Color3.fromRGB(206, 198, 230), "icon_console_dark")
	local lookBtn = leftBtn("LookBtn", "Look", 282, 40, ClassicTheme.Colors.ButtonBg, "icon_people")
	local badgeBtn = leftBtn("BadgeBtn", "Club", 325, 40, ClassicTheme.Colors.ButtonBg, "icon_hc")
	local roomInfoBtn = leftBtn("InfoBtn", "Info", 368, 38, ClassicTheme.Colors.ButtonBg, "icon_help")
	local roomSettingsBtn = leftBtn("SettingsBtn", "Lock", 409, 40, ClassicTheme.Colors.ButtonBg, "mod_tool_icon")
	local zoomBtn = leftBtn("ZoomBtn", "1x", 452, 28, ClassicTheme.Colors.ButtonBg, nil)
	zoomBtn.TextSize = 10

	-- Center chat container
	local chatWrap = Instance.new("Frame")
	chatWrap.Name = "ChatWrap"
	chatWrap.BackgroundTransparency = 1
	chatWrap.Size = UDim2.new(1, -648, 1, 0)
	chatWrap.Position = UDim2.fromOffset(486, 0)
	chatWrap.ZIndex = 700001
	chatWrap.Parent = bar

	local modeBtn = ClassicTheme.createButton(
		chatWrap,
		"ModeBtn",
		"Say",
		UDim2.fromOffset(52, 26),
		UDim2.fromOffset(2, 9),
		ClassicTheme.Colors.ButtonBg
	)
	modeBtn.ZIndex = 700002

	local whisperChip = ClassicTheme.createButton(
		chatWrap,
		"WhisperChip",
		"To: Habbo [x]",
		UDim2.fromOffset(110, 26),
		UDim2.fromOffset(58, 9),
		Color3.fromRGB(224, 214, 244)
	)
	whisperChip.TextSize = 10
	whisperChip.Visible = false
	whisperChip.ZIndex = 700002

	local chatInput = ClassicTheme.createTextBox(
		chatWrap,
		"ChatInput",
		"Click here to chat...",
		UDim2.new(1, -100, 0, 26),
		UDim2.fromOffset(58, 9)
	)
	chatInput.ZIndex = 700002

	local sendBtn = ClassicTheme.createButton(
		chatWrap,
		"SendBtn",
		">",
		UDim2.fromOffset(34, 26),
		UDim2.new(1, -38, 0, 9),
		ClassicTheme.Colors.GoldAccent
	)
	sendBtn.ZIndex = 700002

	-- Right quick-actions
	local waveBtn = ClassicTheme.createButton(bar, "QuickWave", "Wave", UDim2.fromOffset(46, 28), UDim2.new(1, -156, 0, 9))
	waveBtn.ZIndex = 700002
	local sitBtn = ClassicTheme.createButton(bar, "QuickSit", "Sit", UDim2.fromOffset(42, 28), UDim2.new(1, -106, 0, 9))
	sitBtn.ZIndex = 700002
	local danceBtn = ClassicTheme.createButton(bar, "QuickDance", "Dance", UDim2.fromOffset(52, 28), UDim2.new(1, -60, 0, 9))
	danceBtn.ZIndex = 700002

	-- Transient notice pill above toolbar
	local noticeLabel = ClassicTheme.createLabel(
		bar,
		"Notice",
		"",
		UDim2.fromOffset(460, 18),
		UDim2.new(0.5, -230, 0, -22),
		11,
		true,
		ClassicTheme.Colors.GoldAccent,
		Enum.TextXAlignment.Center
	)
	noticeLabel.TextStrokeColor3 = ClassicTheme.Colors.BorderDark
	noticeLabel.TextStrokeTransparency = 0
	noticeLabel.ZIndex = 700003

	local self: ToolbarState = {
		_callbacks = callbacks,
		_bar = bar,
		_chatMode = "CHAT",
		_whisperUserId = nil,
		_whisperName = nil,
		_modeBtn = modeBtn,
		_whisperChip = whisperChip,
		_chatInput = chatInput,
		_zoomBtn = zoomBtn,
		_roomInfoBtn = roomInfoBtn,
		_roomSettingsBtn = roomSettingsBtn,
		_hotelViewBtn = hotelViewBtn,
		_purseBtn = purseBtn,
		_consoleBtn = consoleBtn,
		_noticeLabel = noticeLabel,
		_inRoom = false,
		_danceCycle = 0,
	}

	hotelViewBtn.MouseButton1Click:Connect(function()
		callbacks.onHotelView()
	end)
	navBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleNavigator()
	end)
	handBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleHand()
	end)
	catalogBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleCatalog()
	end)
	purseBtn.MouseButton1Click:Connect(function()
		callbacks.onTogglePurse()
	end)
	consoleBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleConsole()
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

	sendBtn.MouseButton1Click:Connect(dispatchChat)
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

	refreshChatBarLayout(self)
	setmetatable(self :: any, Toolbar)
	return (self :: any) :: ToolbarInstance
end

function Toolbar.setInRoom(self: ToolbarState, inRoom: boolean, _roomName: string?)
	self._inRoom = inRoom
	self._roomInfoBtn.Visible = inRoom
	self._roomSettingsBtn.Visible = inRoom
	self._hotelViewBtn.Text = if inRoom then "Hotel" else "Lounge"
	if not inRoom then
		self._whisperUserId = nil
		self._whisperName = nil
	end
	refreshChatBarLayout(self)
end

function Toolbar.setZoomLabel(self: ToolbarState, zoom: number)
	self._zoomBtn.Text = tostring(zoom) .. "x"
end

function Toolbar.setCredits(self: ToolbarState, credits: number)
	self._purseBtn.Text = string.format("%dc", credits)
end

function Toolbar.setConsoleUnread(self: ToolbarState, unreadCount: number)
	if unreadCount > 0 then
		self._consoleBtn.Text = string.format("Msg(%d)", unreadCount)
		self._consoleBtn.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
	else
		self._consoleBtn.Text = "Console"
		self._consoleBtn.BackgroundColor3 = Color3.fromRGB(206, 198, 230)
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
	task.delay(3.5, function()
		if self._noticeLabel.Text == msg then
			self._noticeLabel.Text = ""
		end
	end)
end

function Toolbar.destroy(self: ToolbarState)
	self._bar:Destroy()
end

return Toolbar
