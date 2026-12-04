--!strict
--[[
	RoomSettingsWindow.luau
	Authentic 2005 Habbo Hotel v7 Room Access, Rights & Doorbell Controller (Milestone 4).
	Uses real V7 Shockwave bitmaps from hh_navigator.cst & hh_room.cst:
	- door_open, door_closed, door_password, lock_doorbell, lock_password, alert_note
	Provides:
	- Room Settings window (Open / Doorbell / Password access mode + password box + Room Rights / Kick / Ban)
	- Doorbell Ringing alert popup (Let In / Ignore) for room owners & rights holders
	- Password Entry prompt modal when joining a password-protected Guest Room
]]

local WindowManager = require(script.Parent.WindowManager)
local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type RoomSettingsCallbacks = {
	onUpdateAccess: (accessMode: string, password: string?) -> (),
	onUpdateRights: (targetUserId: number, grant: boolean) -> (),
	onKickUser: (targetUserId: number, ban: boolean) -> (),
	onDoorbellRespond: (visitorUserId: number, approve: boolean) -> (),
	onSubmitRoomPassword: (roomId: string, password: string) -> (),
}

export type RoomSettingsWindowInstance = {
	toggle: (self: RoomSettingsWindowInstance) -> (),
	open: (self: RoomSettingsWindowInstance) -> (),
	close: (self: RoomSettingsWindowInstance) -> (),
	setRoomContext: (
		self: RoomSettingsWindowInstance,
		roomName: string,
		roomType: string,
		isOwner: boolean,
		accessMode: string,
		rightsUserIds: { number },
		avatars: { any },
		localUserId: number
	) -> (),
	showDoorbell: (self: RoomSettingsWindowInstance, roomId: string, visitorUserId: number, visitorName: string) -> (),
	showPasswordPrompt: (self: RoomSettingsWindowInstance, roomId: string) -> (),
	destroy: (self: RoomSettingsWindowInstance) -> (),
}

type RoomSettingsState = {
	_win: WindowManager.WindowHandle,
	_doorbellWin: WindowManager.WindowHandle,
	_passwordWin: WindowManager.WindowHandle,
	_callbacks: RoomSettingsCallbacks,
	_selectedMode: string,
	_openBtn: TextButton,
	_bellBtn: TextButton,
	_passBtn: TextButton,
	_passInput: TextBox,
	_applyAccessBtn: TextButton,
	_ownerNote: TextLabel,
	_peopleScroll: ScrollingFrame,
	_doorbellText: TextLabel,
	_pendingDoorbellUserId: number?,
	_pendingPassRoomId: string?,
	_passPromptInput: TextBox,
	_isOwner: boolean,
	_roomType: string,
}

local RoomSettingsWindow = {}
RoomSettingsWindow.__index = RoomSettingsWindow

local function refreshModeButtons(self: RoomSettingsState)
	local canEditAccess = self._isOwner and (self._roomType ~= "public")
	self._openBtn.Active = canEditAccess
	self._bellBtn.Active = canEditAccess
	self._passBtn.Active = canEditAccess
	self._applyAccessBtn.Active = canEditAccess
	self._applyAccessBtn.Visible = canEditAccess
	self._openBtn.BackgroundColor3 = if self._selectedMode == "open" then ClassicTheme.Colors.GoldAccent else ClassicTheme.Colors.ButtonBg
	self._bellBtn.BackgroundColor3 = if self._selectedMode == "doorbell" then ClassicTheme.Colors.GoldAccent else ClassicTheme.Colors.ButtonBg
	self._passBtn.BackgroundColor3 = if self._selectedMode == "password" then ClassicTheme.Colors.GoldAccent else ClassicTheme.Colors.ButtonBg
	self._passInput.Visible = canEditAccess and (self._selectedMode == "password")
end

function RoomSettingsWindow.new(
	wm: WindowManager.WindowManagerInstance,
	callbacks: RoomSettingsCallbacks
): RoomSettingsWindowInstance
	local win = wm:createWindow("room_settings", "Room Settings & Rights", 316, 330, 148, 92)
	local body = win.body

	local ownerNote = ClassicTheme.createLabel(
		body,
		"OwnerNote",
		"Guest Room Access & Flat Rights",
		UDim2.new(1, -12, 0, 16),
		UDim2.fromOffset(6, 6),
		11,
		true,
		ClassicTheme.Colors.TextDark
	)
	ownerNote:SetAttribute("ZOffset", 5)

	-- 3 classic Habbo door access mode buttons with real hh_navigator.cst icons!
	local function modeButton(name: string, label: string, x: number, iconKey: string): TextButton
		local b = ClassicTheme.createButton(body, name, label, UDim2.fromOffset(96, 42), UDim2.fromOffset(x, 26))
		b.TextSize = 10
		b.TextYAlignment = Enum.TextYAlignment.Bottom
		b:SetAttribute("ZOffset", 5)
		local ic = Instance.new("ImageLabel")
		ic.Size = UDim2.fromOffset(22, 22)
		ic.Position = UDim2.fromOffset(37, 2)
		ic.BackgroundTransparency = 1
		ic.ResampleMode = Enum.ResamplerMode.Pixelated
		ic:SetAttribute("ZOffset", 6)
		RealV7SpriteCache.applySprite(ic, "ui_chrome", iconKey)
		ic.Parent = b
		return b
	end

	local openBtn = modeButton("ModeOpen", "Open", 6, "door_open")
	local bellBtn = modeButton("ModeBell", "Doorbell", 108, "door_closed")
	local passBtn = modeButton("ModePass", "Password", 210, "door_password")

	local passInput = ClassicTheme.createTextBox(
		body,
		"RoomPassInput",
		"Enter new room password...",
		UDim2.new(1, -92, 0, 24),
		UDim2.fromOffset(6, 74)
	)
	passInput:SetAttribute("ZOffset", 5)
	passInput.Visible = false

	local applyAccessBtn = ClassicTheme.createButton(
		body,
		"ApplyAccess",
		"Save Access",
		UDim2.fromOffset(80, 24),
		UDim2.new(1, -86, 0, 74),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	applyAccessBtn:SetAttribute("ZOffset", 5)

	local peopleHdr = ClassicTheme.createLabel(
		body,
		"PeopleHdr",
		"Habbos in Room (Grant Rights / Kick / Ban):",
		UDim2.new(1, -12, 0, 14),
		UDim2.fromOffset(6, 106),
		10,
		true,
		ClassicTheme.Colors.TextMuted
	)
	peopleHdr:SetAttribute("ZOffset", 5)

	local peopleScroll = Instance.new("ScrollingFrame")
	peopleScroll.Name = "PeopleList"
	peopleScroll.Size = UDim2.new(1, -12, 1, -130)
	peopleScroll.Position = UDim2.fromOffset(6, 124)
	peopleScroll.BackgroundColor3 = ClassicTheme.Colors.PanelInset
	peopleScroll.BorderSizePixel = 1
	peopleScroll.BorderColor3 = ClassicTheme.Colors.BorderDark
	peopleScroll.ScrollBarThickness = 8
	peopleScroll.CanvasSize = UDim2.fromOffset(0, 0)
	peopleScroll:SetAttribute("ZOffset", 5)
	peopleScroll.Parent = body

	-- Doorbell Ringing Popup Window (verbatim 2005 external_texts: win_doorbell=Doorbell)
	local selfRef: RoomSettingsState? = nil
	local doorbellWin = wm:createWindow("doorbell_alert", "Doorbell", 264, 126, 260, 150, function()
		if selfRef ~= nil and selfRef._pendingDoorbellUserId ~= nil then
			local uid = selfRef._pendingDoorbellUserId
			selfRef._pendingDoorbellUserId = nil
			callbacks.onDoorbellRespond(uid, false)
		end
	end)
	local dbBody = doorbellWin.body
	local bellIcon = Instance.new("ImageLabel")
	bellIcon.Size = UDim2.fromOffset(30, 30)
	bellIcon.Position = UDim2.fromOffset(10, 12)
	bellIcon.BackgroundTransparency = 1
	bellIcon.ResampleMode = Enum.ResamplerMode.Pixelated
	bellIcon:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(bellIcon, "ui_chrome", "lock_doorbell")
	bellIcon.Parent = dbBody

	local doorbellText = ClassicTheme.createLabel(
		dbBody,
		"Msg",
		"A Habbo is ringing the doorbell!",
		UDim2.new(1, -54, 0, 38),
		UDim2.fromOffset(48, 10),
		11,
		true,
		ClassicTheme.Colors.TextDark
	)
	doorbellText.TextWrapped = true
	doorbellText:SetAttribute("ZOffset", 5)

	local letInBtn = ClassicTheme.createButton(
		dbBody,
		"LetIn",
		"Let In",
		UDim2.fromOffset(104, 26),
		UDim2.fromOffset(16, 60),
		ClassicTheme.Colors.GreenOk,
		ClassicTheme.Colors.TextLight
	)
	letInBtn:SetAttribute("ZOffset", 5)
	local ignoreBellBtn = ClassicTheme.createButton(
		dbBody,
		"IgnoreBell",
		"No Answer",
		UDim2.fromOffset(104, 26),
		UDim2.new(1, -120, 0, 60),
		ClassicTheme.Colors.RedFull,
		ClassicTheme.Colors.TextLight
	)
	ignoreBellBtn:SetAttribute("ZOffset", 5)

	-- Password Prompt Modal Window (real lock_password icon!)
	local passwordWin = wm:createWindow("room_password", "Room Password Required", 268, 128, 280, 170)
	local pwBody = passwordWin.body
	local lockIcon = Instance.new("ImageLabel")
	lockIcon.Size = UDim2.fromOffset(26, 26)
	lockIcon.Position = UDim2.fromOffset(10, 10)
	lockIcon.BackgroundTransparency = 1
	lockIcon.ResampleMode = Enum.ResamplerMode.Pixelated
	lockIcon:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(lockIcon, "ui_chrome", "lock_password")
	lockIcon.Parent = pwBody

	local pwHint = ClassicTheme.createLabel(
		pwBody,
		"PwHint",
		"Enter the password to enter:",
		UDim2.new(1, -46, 0, 20),
		UDim2.fromOffset(42, 14),
		11,
		true,
		ClassicTheme.Colors.TextDark
	)
	pwHint:SetAttribute("ZOffset", 5)

	local passPromptInput = ClassicTheme.createTextBox(
		pwBody,
		"PwBox",
		"Room password...",
		UDim2.new(1, -20, 0, 26),
		UDim2.fromOffset(10, 40)
	)
	passPromptInput:SetAttribute("ZOffset", 5)
	local enterPassBtn = ClassicTheme.createButton(
		pwBody,
		"EnterPw",
		"Enter Room",
		UDim2.fromOffset(112, 24),
		UDim2.fromOffset(10, 72),
		ClassicTheme.Colors.GoldAccent
	)
	enterPassBtn:SetAttribute("ZOffset", 5)
	local cancelPassBtn = ClassicTheme.createButton(
		pwBody,
		"CancelPw",
		"Cancel",
		UDim2.fromOffset(90, 24),
		UDim2.new(1, -100, 0, 72),
		ClassicTheme.Colors.ButtonBg
	)
	cancelPassBtn:SetAttribute("ZOffset", 5)

	local self: RoomSettingsState = {
		_win = win,
		_doorbellWin = doorbellWin,
		_passwordWin = passwordWin,
		_callbacks = callbacks,
		_selectedMode = "open",
		_openBtn = openBtn,
		_bellBtn = bellBtn,
		_passBtn = passBtn,
		_passInput = passInput,
		_applyAccessBtn = applyAccessBtn,
		_ownerNote = ownerNote,
		_peopleScroll = peopleScroll,
		_doorbellText = doorbellText,
		_pendingDoorbellUserId = nil,
		_pendingPassRoomId = nil,
		_passPromptInput = passPromptInput,
		_isOwner = false,
		_roomType = "private",
	}
	selfRef = self
	setmetatable(self :: any, RoomSettingsWindow)

	openBtn.MouseButton1Click:Connect(function()
		if not self._isOwner or self._roomType == "public" then
			return
		end
		self._selectedMode = "open"
		refreshModeButtons(self)
	end)
	bellBtn.MouseButton1Click:Connect(function()
		if not self._isOwner or self._roomType == "public" then
			return
		end
		self._selectedMode = "doorbell"
		refreshModeButtons(self)
	end)
	passBtn.MouseButton1Click:Connect(function()
		if not self._isOwner or self._roomType == "public" then
			return
		end
		self._selectedMode = "password"
		refreshModeButtons(self)
	end)
	applyAccessBtn.MouseButton1Click:Connect(function()
		if not self._isOwner or self._roomType == "public" then
			return
		end
		local pw = if self._selectedMode == "password" then self._passInput.Text else nil
		self._callbacks.onUpdateAccess(self._selectedMode, pw)
	end)

	letInBtn.MouseButton1Click:Connect(function()
		if self._pendingDoorbellUserId ~= nil then
			self._callbacks.onDoorbellRespond(self._pendingDoorbellUserId, true)
			self._pendingDoorbellUserId = nil
		end
		self._doorbellWin:hide()
	end)
	ignoreBellBtn.MouseButton1Click:Connect(function()
		if self._pendingDoorbellUserId ~= nil then
			self._callbacks.onDoorbellRespond(self._pendingDoorbellUserId, false)
			self._pendingDoorbellUserId = nil
		end
		self._doorbellWin:hide()
	end)

	local function submitPass()
		if self._pendingPassRoomId ~= nil and self._passPromptInput.Text ~= "" then
			self._callbacks.onSubmitRoomPassword(self._pendingPassRoomId, self._passPromptInput.Text)
			self._passPromptInput.Text = ""
			self._passwordWin:hide()
		end
	end
	enterPassBtn.MouseButton1Click:Connect(submitPass)
	passPromptInput.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			submitPass()
		end
	end)
	cancelPassBtn.MouseButton1Click:Connect(function()
		self._passwordWin:hide()
	end)

	refreshModeButtons(self)
	return (self :: any) :: RoomSettingsWindowInstance
end

function RoomSettingsWindow.setRoomContext(
	self: RoomSettingsState,
	roomName: string,
	roomType: string,
	isOwner: boolean,
	accessMode: string,
	rightsUserIds: { number },
	avatars: { any },
	localUserId: number
)
	local rightsMap: { [number]: boolean } = {}
	for _, uid in rightsUserIds do
		rightsMap[uid] = true
	end
	local hasLocalRights = (roomType ~= "public") and (isOwner or (rightsMap[localUserId] == true))

	self._isOwner = isOwner
	self._roomType = roomType
	self._selectedMode = accessMode
	self._ownerNote.Text = if roomType == "public"
		then (roomName .. " (Public Space)")
		elseif isOwner then (roomName .. " — You are Room Owner")
		elseif hasLocalRights then (roomName .. " — You have Flat Rights")
		else (roomName .. " — Access: " .. accessMode)
	refreshModeButtons(self)

	for _, child in self._peopleScroll:GetChildren() do
		child:Destroy()
	end

	local y = 4
	for _, av in avatars do
		local uid = tonumber(av.userId) or 0
		if uid ~= localUserId then
			local hasRight = (rightsMap[uid] == true)
			local row = ClassicTheme.createPanel(
				self._peopleScroll,
				"Habbo_" .. tostring(uid),
				UDim2.new(1, -10, 0, 30),
				UDim2.fromOffset(4, y),
				ClassicTheme.Colors.PanelBg
			)
			row:SetAttribute("ZOffset", 6)
			local showOwnerBtns = isOwner and roomType ~= "public"
			local showKickOnly = (not showOwnerBtns) and hasLocalRights and roomType ~= "public"
			local nameWidth = if showOwnerBtns then 96 elseif showKickOnly then 210 else 256
			local nameLbl = ClassicTheme.createLabel(
				row,
				"Name",
				tostring(av.name or "Habbo") .. (if hasRight then " [R]" else ""),
				UDim2.fromOffset(nameWidth, 22),
				UDim2.fromOffset(6, 4),
				10,
				hasRight,
				ClassicTheme.Colors.TextDark
			)
			nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
			nameLbl:SetAttribute("ZOffset", 7)
			if showOwnerBtns then
				local rBtn = ClassicTheme.createButton(
					row,
					"Rights",
					if hasRight then "Revoke" else "Rights",
					UDim2.fromOffset(68, 20),
					UDim2.new(1, -166, 0, 5),
					if hasRight then ClassicTheme.Colors.ButtonBg else ClassicTheme.Colors.GoldAccent
				)
				rBtn.TextSize = 8
				rBtn:SetAttribute("ZOffset", 7)
				rBtn.MouseButton1Click:Connect(function()
					self._callbacks.onUpdateRights(uid, not hasRight)
				end)

				local kickBtn = ClassicTheme.createButton(
					row,
					"Kick",
					"Kick",
					UDim2.fromOffset(36, 20),
					UDim2.new(1, -94, 0, 5),
					ClassicTheme.Colors.OrangeWarn,
					ClassicTheme.Colors.TextLight
				)
				kickBtn.TextSize = 9
				kickBtn:SetAttribute("ZOffset", 7)
				kickBtn.MouseButton1Click:Connect(function()
					self._callbacks.onKickUser(uid, false)
				end)

				local banBtn = ClassicTheme.createButton(
					row,
					"Ban",
					"Ban",
					UDim2.fromOffset(50, 20),
					UDim2.new(1, -54, 0, 5),
					ClassicTheme.Colors.RedFull,
					ClassicTheme.Colors.TextLight
				)
				banBtn.TextSize = 9
				banBtn:SetAttribute("ZOffset", 7)
				banBtn.MouseButton1Click:Connect(function()
					self._callbacks.onKickUser(uid, true)
				end)
			elseif showKickOnly then
				local kickBtn = ClassicTheme.createButton(
					row,
					"Kick",
					"Kick",
					UDim2.fromOffset(44, 20),
					UDim2.new(1, -50, 0, 5),
					ClassicTheme.Colors.OrangeWarn,
					ClassicTheme.Colors.TextLight
				)
				kickBtn.TextSize = 9
				kickBtn:SetAttribute("ZOffset", 7)
				kickBtn.MouseButton1Click:Connect(function()
					self._callbacks.onKickUser(uid, false)
				end)
			end
			y += 34
		end
	end
	if y == 4 then
		local aloneLbl = ClassicTheme.createLabel(
			self._peopleScroll,
			"Alone",
			"No other Habbos are currently in this room.",
			UDim2.new(1, -12, 0, 22),
			UDim2.fromOffset(6, 8),
			10,
			false,
			ClassicTheme.Colors.TextMuted
		)
		aloneLbl:SetAttribute("ZOffset", 6)
	end
	self._peopleScroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 4, 40))
end

function RoomSettingsWindow.showDoorbell(
	self: RoomSettingsState,
	_roomId: string,
	visitorUserId: number,
	visitorName: string
)
	self._pendingDoorbellUserId = visitorUserId
	self._doorbellText.Text = string.format("%s Rings the doorbell - Open the door?", visitorName)
	self._doorbellWin:show()
end

function RoomSettingsWindow.showPasswordPrompt(self: RoomSettingsState, roomId: string)
	self._pendingPassRoomId = roomId
	self._passPromptInput.Text = ""
	self._passwordWin:show()
end

function RoomSettingsWindow.toggle(self: RoomSettingsState)
	self._win:toggle()
end

function RoomSettingsWindow.open(self: RoomSettingsState)
	self._win:show()
end

function RoomSettingsWindow.close(self: RoomSettingsState)
	self._win:hide()
end

function RoomSettingsWindow.destroy(self: RoomSettingsState)
	self._win.root:Destroy()
	self._doorbellWin.root:Destroy()
	self._passwordWin.root:Destroy()
end

return RoomSettingsWindow
