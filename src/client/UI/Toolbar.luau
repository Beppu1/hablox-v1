--!strict
--[[
	Toolbar.luau
	100% Authentic 2005-2006 Habbo Hotel V7-V9 Bottom Room Bar (hh_room.cst `room_bar.window` + hh_interface.cst).
	Matches reference image-2.png, image-3.png, image-4.png:
	  - 54px classic dark-grey metallic bottom bar (`alapalkki_bg`)
	  - Left: Rounded white Habbo `Say ▾` / `Shout ▾` dropdown pill (`field_l/m/r` + `dropdown_arrow`) + whisper chip
	  - Center: Full rounded white Habbo chat input pill (`field_l/m/r`) + rollover tooltip line below
	  - Right: Exact authentic isometric icons + drop shadows:
	           [Hotel View] [Console PDA] [Navigator] [Purse] [Catalogue] [Giant Hand] [HC] [Help ?]
	  - Bottom-left above bar (`RoomBarOverlay`): Clean classic Habbo white room title & owner text ONLY
	    (zero unauthentic grey mini-buttons!)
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
	_handBtn: TextButton,
	_consoleIcon: ImageLabel,
	_consoleBadge: TextLabel,
	_purseBadge: TextLabel,
	_credits: number,
	_unread: number,
	_inRoom: boolean,
}

local Toolbar = {}
Toolbar.__index = Toolbar

local BAR_H = 54
local RIGHT_DOCK_W = 296

local function refreshChatBarLayout(self: ToolbarState)
	local hasWhisper = (self._whisperUserId ~= nil)
	self._whisperChip.Visible = hasWhisper and self._inRoom
	self._chatWrap.Visible = self._inRoom
	self._modeBtn.Visible = self._inRoom
	if hasWhisper then
		self._whisperChip.Text = "To: " .. (self._whisperName or "Habbo") .. " [x]"
		self._chatPill.Position = UDim2.fromOffset(198, 13)
		self._chatPill.Size = UDim2.new(1, -(198 + RIGHT_DOCK_W + 8), 0, 19)
		self._chatInput.PlaceholderText = "Type a whisper..."
	else
		self._chatPill.Position = UDim2.fromOffset(96, 13)
		self._chatPill.Size = UDim2.new(1, -(96 + RIGHT_DOCK_W + 8), 0, 19)
		self._chatInput.PlaceholderText = if self._chatMode == "SHOUT"
			then "Click here to shout..."
			else "Click here to talk..."
	end
end

function Toolbar.new(parent: Instance, callbacks: ToolbarCallbacks): ToolbarInstance
	-- =========================================================================
	-- 1. FLOATING CLASSIC BOTTOM-LEFT `room_info` OVERLAY (image-2/3/4!)
	-- Clean white Habbo bitmap text directly over the black backdrop (NO grey clutter buttons!)
	-- =========================================================================
	local roomOverlay = Instance.new("Frame")
	roomOverlay.Name = "RoomBarOverlay"
	roomOverlay.Size = UDim2.fromOffset(260, 34)
	roomOverlay.Position = UDim2.new(0, 14, 1, -(BAR_H + 38))
	roomOverlay.BackgroundTransparency = 1
	roomOverlay.BorderSizePixel = 0
	roomOverlay.ZIndex = 90
	roomOverlay.Visible = false
	roomOverlay.Parent = parent

	-- Clicking "Room: <Name>" opens Room Info; clicking "Owner: <Name>" opens Room Settings!
	local infoBtn = Instance.new("TextButton")
	infoBtn.Name = "InfoBtn"
	infoBtn.Size = UDim2.fromOffset(250, 16)
	infoBtn.Position = UDim2.fromOffset(0, 0)
	infoBtn.BackgroundTransparency = 1
	infoBtn.Text = ""
	infoBtn.ZIndex = 91
	infoBtn.Parent = roomOverlay

	local roomNameLabel = ClassicTheme.createLabel(
		infoBtn,
		"RoomTitle",
		"Room: Welcome Lounge",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		11,
		true,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Left
	)
	roomNameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	roomNameLabel.ZIndex = 92
	infoBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleRoomInfo()
	end)

	local settingsBtn = Instance.new("TextButton")
	settingsBtn.Name = "SettingsBtn"
	settingsBtn.Size = UDim2.fromOffset(250, 15)
	settingsBtn.Position = UDim2.fromOffset(0, 16)
	settingsBtn.BackgroundTransparency = 1
	settingsBtn.Text = ""
	settingsBtn.ZIndex = 91
	settingsBtn.Parent = roomOverlay

	local roomOwnerLabel = ClassicTheme.createLabel(
		settingsBtn,
		"RoomOwner",
		"Owner: Habbo Staff",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		10,
		false,
		Color3.fromRGB(196, 202, 212),
		Enum.TextXAlignment.Left
	)
	roomOwnerLabel.TextTruncate = Enum.TextTruncate.AtEnd
	roomOwnerLabel.ZIndex = 92
	settingsBtn.MouseButton1Click:Connect(function()
		callbacks.onToggleRoomSettings()
	end)

	-- =========================================================================
	-- 2. EXACT 54PX BOTTOM BAR (`alapalkki_bg`)
	-- =========================================================================
	local bar = Instance.new("Frame")
	bar.Name = "ClassicToolbar"
	bar.Size = UDim2.new(1, 0, 0, BAR_H)
	bar.Position = UDim2.new(0, 0, 1, -BAR_H)
	bar.BackgroundColor3 = Color3.fromRGB(76, 79, 86)
	bar.BorderSizePixel = 0
	bar.ZIndex = 100
	bar.Parent = parent

	local bgImg = Instance.new("ImageLabel")
	bgImg.Name = "AlapalkkiBg"
	bgImg.Size = UDim2.fromScale(1, 1)
	bgImg.BackgroundTransparency = 1
	bgImg.ScaleType = Enum.ScaleType.Stretch
	bgImg.ZIndex = 100
	RealV7SpriteCache.applySprite(bgImg, "ui_chrome", "toolbar_bg")
	bgImg.Parent = bar

	-- Crisp top dark hairline matching Habbo V7 room bar
	local topLine = Instance.new("Frame")
	topLine.Size = UDim2.new(1, 0, 0, 1)
	topLine.Position = UDim2.fromOffset(0, 0)
	topLine.BackgroundColor3 = Color3.fromRGB(28, 30, 34)
	topLine.BorderSizePixel = 0
	topLine.ZIndex = 101
	topLine.Parent = bar

	-- Subtle status/toast line directly above the toolbar right-center
	local noticeLabel = ClassicTheme.createLabel(
		parent,
		"ToolbarNotice",
		"",
		UDim2.fromOffset(380, 18),
		UDim2.new(0.5, -190, 1, -(BAR_H + 22)),
		11,
		true,
		Color3.fromRGB(255, 240, 160),
		Enum.TextXAlignment.Center
	)
	noticeLabel.BackgroundColor3 = Color3.fromRGB(20, 26, 36)
	noticeLabel.BackgroundTransparency = 0.2
	noticeLabel.Visible = false
	noticeLabel.ZIndex = 120

	-- =========================================================================
	-- 3. LEFT: AUTHENTIC ROUNDED WHITE `Say ▾` DROPDOWN PILL (`int_speechmode_dropmenu`, 76x19)
	-- =========================================================================
	local modeBtn = Instance.new("TextButton")
	modeBtn.Name = "ModeBtn"
	modeBtn.Size = UDim2.fromOffset(76, 19)
	modeBtn.Position = UDim2.fromOffset(12, 13)
	modeBtn.BackgroundTransparency = 1
	modeBtn.BorderSizePixel = 0
	modeBtn.Text = ""
	modeBtn.AutoButtonColor = false
	modeBtn.ZIndex = 103
	modeBtn.Parent = bar

	local mL = Instance.new("ImageLabel")
	mL.Size = UDim2.fromOffset(6, 19)
	mL.Position = UDim2.fromOffset(0, 0)
	mL.BackgroundTransparency = 1
	mL.ScaleType = Enum.ScaleType.Stretch
	mL.ZIndex = 103
	RealV7SpriteCache.applySprite(mL, "ui_chrome", "field_l")
	mL.Parent = modeBtn

	local mM = Instance.new("ImageLabel")
	mM.Size = UDim2.new(1, -12, 0, 19)
	mM.Position = UDim2.fromOffset(6, 0)
	mM.BackgroundTransparency = 1
	mM.ScaleType = Enum.ScaleType.Stretch
	mM.ZIndex = 103
	RealV7SpriteCache.applySprite(mM, "ui_chrome", "field_m")
	mM.Parent = modeBtn

	local mR = Instance.new("ImageLabel")
	mR.Size = UDim2.fromOffset(6, 19)
	mR.Position = UDim2.new(1, -6, 0, 0)
	mR.BackgroundTransparency = 1
	mR.ScaleType = Enum.ScaleType.Stretch
	mR.ZIndex = 103
	RealV7SpriteCache.applySprite(mR, "ui_chrome", "field_r")
	mR.Parent = modeBtn

	local modeText = ClassicTheme.createLabel(
		modeBtn,
		"ModeText",
		"Say",
		UDim2.fromOffset(48, 17),
		UDim2.fromOffset(8, 1),
		10,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Left
	)
	modeText.ZIndex = 104

	local dropArrow = Instance.new("ImageLabel")
	dropArrow.Name = "DropArrow"
	dropArrow.Size = UDim2.fromOffset(13, 13)
	dropArrow.Position = UDim2.new(1, -17, 0, 3)
	dropArrow.BackgroundTransparency = 1
	dropArrow.ZIndex = 104
	RealV7SpriteCache.applySprite(dropArrow, "ui_chrome", "dropdown_arrow")
	dropArrow.Parent = modeBtn

	local whisperChip = Instance.new("TextButton")
	whisperChip.Name = "WhisperChip"
	whisperChip.Size = UDim2.fromOffset(100, 19)
	whisperChip.Position = UDim2.fromOffset(94, 13)
	whisperChip.BackgroundColor3 = Color3.fromRGB(244, 210, 88)
	whisperChip.BorderColor3 = Color3.fromRGB(0, 0, 0)
	whisperChip.BorderSizePixel = 1
	whisperChip.Font = ClassicTheme.FontBold
	whisperChip.Text = "To: Habbo [x]"
	whisperChip.TextSize = 10
	whisperChip.TextColor3 = Color3.fromRGB(20, 20, 20)
	whisperChip.TextTruncate = Enum.TextTruncate.AtEnd
	whisperChip.Visible = false
	whisperChip.ZIndex = 104
	whisperChip.Parent = bar

	-- =========================================================================
	-- 4. CENTER: REAL 3-SLICE WHITE HABBO CHAT PILL (`field_l/m/r`) + ROLLOVER TOOLTIP!
	-- =========================================================================
	local chatWrap = Instance.new("Frame")
	chatWrap.Name = "ChatWrap"
	chatWrap.Size = UDim2.fromScale(1, 1)
	chatWrap.BackgroundTransparency = 1
	chatWrap.ZIndex = 102
	chatWrap.Parent = bar

	local chatPill, chatInput = ClassicTheme.createRealInput(
		chatWrap,
		"ChatInput",
		"Click here to talk...",
		UDim2.new(1, -(96 + RIGHT_DOCK_W + 8), 0, 19),
		UDim2.fromOffset(96, 13)
	)
	chatPill.ZIndex = 103
	for _, ch in chatPill:GetChildren() do
		if ch:IsA("GuiObject") then
			ch.ZIndex = if ch == chatInput then 105 else 103
		end
	end
	chatInput.Name = "ChatInput"

	local tooltipLabel = ClassicTheme.createLabel(
		bar,
		"RoomRollover",
		"",
		UDim2.new(1, -(100 + RIGHT_DOCK_W + 8), 0, 14),
		UDim2.fromOffset(100, 36),
		10,
		false,
		Color3.fromRGB(224, 224, 224),
		Enum.TextXAlignment.Left
	)
	tooltipLabel.ZIndex = 103

	-- =========================================================================
	-- 5. RIGHT: AUTHENTIC 2005 HABBO ISOMETRIC ICON DOCK WITH DROP SHADOWS
	--    [Hotel] [Console] [Navigator] [Purse] [Catalogue] [Giant Hand] [HC] [Help]
	-- =========================================================================
	local rightDock = Instance.new("Frame")
	rightDock.Name = "RightIconDock"
	rightDock.Size = UDim2.fromOffset(RIGHT_DOCK_W, BAR_H)
	rightDock.Position = UDim2.new(1, -RIGHT_DOCK_W, 0, 0)
	rightDock.BackgroundTransparency = 1
	rightDock.ZIndex = 103
	rightDock.Parent = bar

	local function makeDockIcon(
		name: string,
		spriteKey: string,
		shadowKey: string?,
		xOff: number,
		tooltip: string,
		onClick: () -> ()
	): (TextButton, ImageLabel)
		local rect = RealV7SpriteCache.getRect("ui_chrome", spriteKey)
		local iw = if rect ~= nil then rect.w else 28
		local ih = if rect ~= nil then rect.h else 32
		local btnW = math.max(30, iw + 4)

		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Size = UDim2.fromOffset(btnW, 46)
		btn.Position = UDim2.fromOffset(xOff, 4)
		btn.BackgroundTransparency = 1
		btn.Text = ""
		btn.ZIndex = 104
		btn.Parent = rightDock

		if shadowKey ~= nil then
			local sdRect = RealV7SpriteCache.getRect("ui_chrome", shadowKey)
			if sdRect ~= nil then
				local sd = Instance.new("ImageLabel")
				sd.Name = "Shadow"
				sd.Size = UDim2.fromOffset(sdRect.w, sdRect.h)
				sd.Position = UDim2.fromOffset(math.floor((btnW - sdRect.w) * 0.5) + 3, math.floor((46 - sdRect.h) * 0.5) + 3)
				sd.BackgroundTransparency = 1
				sd.ImageTransparency = 0.72
				sd.ZIndex = 104
				RealV7SpriteCache.applySprite(sd, "ui_chrome", shadowKey)
				sd.Parent = btn
			end
		end

		local ico = Instance.new("ImageLabel")
		ico.Name = "Icon"
		ico.Size = UDim2.fromOffset(iw, ih)
		ico.Position = UDim2.fromOffset(math.floor((btnW - iw) * 0.5), math.floor((46 - ih) * 0.5))
		ico.BackgroundTransparency = 1
		ico.ZIndex = 105
		RealV7SpriteCache.applySprite(ico, "ui_chrome", spriteKey)
		ico.Parent = btn

		btn.MouseEnter:Connect(function()
			tooltipLabel.Text = tooltip
			ico.Position = UDim2.fromOffset(math.floor((btnW - iw) * 0.5), math.floor((46 - ih) * 0.5) - 2)
		end)
		btn.MouseLeave:Connect(function()
			if tooltipLabel.Text == tooltip then
				tooltipLabel.Text = ""
			end
			ico.Position = UDim2.fromOffset(math.floor((btnW - iw) * 0.5), math.floor((46 - ih) * 0.5))
		end)
		btn.MouseButton1Click:Connect(onClick)
		return btn, ico
	end

	-- Exact iconic Habbo V7 bottom bar dock
	local _hotelBtn = makeDockIcon("HotelBtn", "icon_nav", nil, 2, "Return to Hotel View", function()
		callbacks.onHotelView()
	end)
	local consoleBtn, consoleIcon = makeDockIcon("ConsoleBtn", "icon_console", "icon_console_sd", 34, "Habbo Console", function()
		callbacks.onToggleConsole()
	end)
	local _navBtn = makeDockIcon("NavBtn", "icon_hotel", "icon_hotel_sd", 66, "Hotel Navigator", function()
		callbacks.onToggleNavigator()
	end)
	local purseBtn = makeDockIcon("PurseBtn", "icon_purse", "icon_purse_sd", 104, "Habbo Purse (Credits)", function()
		callbacks.onTogglePurse()
	end)
	local _catalogBtn = makeDockIcon("CatalogBtn", "icon_catalog", "icon_catalog_sd", 142, "Habbo Catalogue", function()
		callbacks.onToggleCatalog()
	end)
	local handBtn = makeDockIcon("HandBtn", "icon_hand", "icon_hand_sd", 180, "Your Giant Hand", function()
		callbacks.onToggleHand()
	end)
	local _hcBtn = makeDockIcon("BadgeBtn", "icon_hc", nil, 224, "Habbo Club & Badges", function()
		callbacks.onToggleBadges()
	end)
	local _helpBtn = makeDockIcon("HelpBtn", "icon_help", "icon_help_sd", 262, "Help & Room Info", function()
		callbacks.onToggleRoomInfo()
	end)

	-- Unread message pip on Console PDA (hidden when 0)
	local consoleBadge = Instance.new("TextLabel")
	consoleBadge.Name = "UnreadPip"
	consoleBadge.Size = UDim2.fromOffset(15, 13)
	consoleBadge.Position = UDim2.new(1, -13, 0, 2)
	consoleBadge.BackgroundColor3 = Color3.fromRGB(226, 44, 44)
	consoleBadge.BorderColor3 = Color3.fromRGB(0, 0, 0)
	consoleBadge.BorderSizePixel = 1
	consoleBadge.Font = ClassicTheme.FontBold
	consoleBadge.Text = ""
	consoleBadge.TextSize = 9
	consoleBadge.TextColor3 = Color3.fromRGB(255, 255, 255)
	consoleBadge.Visible = false
	consoleBadge.ZIndex = 107
	consoleBadge.Parent = consoleBtn

	-- Clean tiny gold credits badge tucked neatly at the very bottom of Purse icon
	local purseBadge = Instance.new("TextLabel")
	purseBadge.Name = "CreditsPip"
	purseBadge.Size = UDim2.fromOffset(34, 11)
	purseBadge.Position = UDim2.new(0.5, -17, 1, -10)
	purseBadge.BackgroundColor3 = Color3.fromRGB(20, 20, 20)
	purseBadge.BackgroundTransparency = 0.25
	purseBadge.BorderSizePixel = 0
	purseBadge.Font = ClassicTheme.FontBold
	purseBadge.Text = "200"
	purseBadge.TextSize = 9
	purseBadge.TextColor3 = Color3.fromRGB(255, 224, 96)
	purseBadge.ZIndex = 107
	purseBadge.Parent = purseBtn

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
		_handBtn = handBtn,
		_consoleIcon = consoleIcon,
		_consoleBadge = consoleBadge,
		_purseBadge = purseBadge,
		_credits = 200,
		_unread = 0,
		_inRoom = false,
	}

	modeBtn.MouseButton1Click:Connect(function()
		if self._chatMode == "CHAT" then
			self._chatMode = "SHOUT"
			modeText.Text = "Shout"
		else
			self._chatMode = "CHAT"
			modeText.Text = "Say"
		end
		refreshChatBarLayout(self)
	end)

	whisperChip.MouseButton1Click:Connect(function()
		self._whisperUserId = nil
		self._whisperName = nil
		refreshChatBarLayout(self)
	end)

	local function submitChat()
		local raw = chatInput.Text
		local trimmed = string.gsub(raw, "^%s*(.-)%s*$", "%1")
		if trimmed == "" then
			return
		end
		chatInput.Text = ""
		if self._whisperUserId ~= nil then
			callbacks.onSendChat(trimmed, "WHISPER", self._whisperUserId)
		else
			callbacks.onSendChat(trimmed, self._chatMode, nil)
		end
	end

	chatInput.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitChat()
		end
	end)

	setmetatable(self :: any, Toolbar)
	refreshChatBarLayout(self)
	return (self :: any) :: ToolbarInstance
end

function Toolbar.setInRoom(self: ToolbarState, inRoom: boolean, roomName: string?, ownerName: string?)
	self._inRoom = inRoom
	self._bar.Visible = inRoom
	self._roomOverlay.Visible = inRoom
	self._handBtn.Visible = inRoom
	if inRoom then
		self._roomNameLabel.Text = "Room: " .. (roomName or "Habbo Room")
		self._roomOwnerLabel.Text = "Owner: " .. (ownerName or "Habbo")
	else
		self._whisperUserId = nil
		self._whisperName = nil
	end
	refreshChatBarLayout(self)
end

function Toolbar.setZoomLabel(_self: ToolbarState, _zoom: number)
	-- Zoom toggle is cleanly in the corner utility cluster
end

function Toolbar.setCredits(self: ToolbarState, credits: number)
	self._credits = math.max(0, math.floor(credits))
	self._purseBadge.Text = tostring(self._credits)
end

function Toolbar.setConsoleUnread(self: ToolbarState, unreadCount: number)
	self._unread = math.max(0, math.floor(unreadCount))
	if self._unread > 0 then
		self._consoleBadge.Visible = true
		self._consoleBadge.Text = tostring(math.min(99, self._unread))
		RealV7SpriteCache.applySprite(self._consoleIcon, "ui_chrome", "icon_console")
	else
		self._consoleBadge.Visible = false
		RealV7SpriteCache.applySprite(self._consoleIcon, "ui_chrome", "icon_console_dark")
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
	self._noticeLabel.Text = "  " .. msg .. "  "
	self._noticeLabel.Visible = true
	task.delay(3.5, function()
		if self._noticeLabel ~= nil and self._noticeLabel.Text == ("  " .. msg .. "  ") then
			self._noticeLabel.Visible = false
		end
	end)
end

function Toolbar.destroy(self: ToolbarState)
	self._bar:Destroy()
	self._roomOverlay:Destroy()
	self._noticeLabel:Destroy()
end

return Toolbar
