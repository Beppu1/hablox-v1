--!strict
--[[
	PurseWindow.luau
	Authentic 1:1 2005-2006 Habbo Hotel V7-V9 Leather Purse
	(exact pixel coordinates & bitmaps from hh_purse.cst `purse.window` + `habborator.org/tips/gfx/purse.gif`).
	- Exact 337x255 shaped brown leather coin pouch (`purse_a` + `purse_b` + `purse_c`)
	- Real gold clasp (`purse_top2`), dotted gold bar (`purse_top`), gold [X] (`purse_close`)
	- Recessed dark LCD credit counter ("You have [N] Habbo Credits")
	- Diamond-quilted interior coin tray (`purse_grid1/2/3`) displaying gleaming `purse_coins`
	  when credits > 0 OR 3 buzzing flies (`purse_fly1/2`) when empty (0 credits)!
	- Inline Vouchers & Transaction Ledger tabs right inside the purse tray + Daily +50c bonus
]]

local WindowManager = require(script.Parent.WindowManager)
local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type PurseCallbacks = {
	onClaimDaily: () -> (),
	onRedeemVoucher: (code: string) -> (),
}

export type PurseWindowInstance = {
	toggle: (self: PurseWindowInstance) -> (),
	open: (self: PurseWindowInstance) -> (),
	close: (self: PurseWindowInstance) -> (),
	isOpen: (self: PurseWindowInstance) -> boolean,
	updatePurse: (self: PurseWindowInstance, packet: any) -> (),
	destroy: (self: PurseWindowInstance) -> (),
}

type PurseMode = "coins" | "vouchers" | "history"

type PurseWindowState = {
	_win: WindowManager.WindowHandle,
	_callbacks: PurseCallbacks,
	_mode: PurseMode,
	_credits: number,
	_creditsLabel: TextLabel,
	_coinsArt: ImageLabel,
	_fliesGroup: Frame,
	_voucherPane: Frame,
	_historyPane: ScrollingFrame,
	_ticketInfoLabel: TextLabel,
	_voucherBtn: TextButton,
	_historyBtn: TextButton,
	_dailyBtn: TextButton,
	_voucherBox: TextBox,
	_canClaimDaily: boolean,
}

local PurseWindow = {}
PurseWindow.__index = PurseWindow

local function refreshMode(self: PurseWindowState)
	local showCoins = (self._mode == "coins")
	self._coinsArt.Visible = showCoins and (self._credits > 0)
	self._fliesGroup.Visible = showCoins and (self._credits <= 0)
	self._voucherPane.Visible = (self._mode == "vouchers")
	self._historyPane.Visible = (self._mode == "history")

	self._voucherBtn.BackgroundColor3 = if self._mode == "vouchers"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonBg
	self._historyBtn.BackgroundColor3 = if self._mode == "history"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonBg
end

function PurseWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: PurseCallbacks): PurseWindowInstance
	-- Exact hh_purse.cst `purse.window` size: 337 x 255
	local win = wm:createCustomWindow("purse", 337, 255, 96, 78)
	local body = win.body

	-- =========================================================================
	-- SHAPED LEATHER PURSE BODY (`purse_a` + `purse_b` + `purse_c`, 337x210 at y=38)
	-- =========================================================================
	local pouchL = Instance.new("ImageLabel")
	pouchL.Name = "PurseLeft"
	pouchL.Size = UDim2.fromOffset(57, 210)
	pouchL.Position = UDim2.fromOffset(0, 38)
	pouchL.BackgroundTransparency = 1
	pouchL:SetAttribute("ZOffset", 2)
	RealV7SpriteCache.applySprite(pouchL, "ui_chrome", "purse_a")
	pouchL.Parent = body

	local pouchM = Instance.new("ImageLabel")
	pouchM.Name = "PurseMid"
	pouchM.Size = UDim2.fromOffset(235, 210)
	pouchM.Position = UDim2.fromOffset(57, 38)
	pouchM.BackgroundTransparency = 1
	pouchM.ScaleType = Enum.ScaleType.Stretch
	pouchM:SetAttribute("ZOffset", 2)
	RealV7SpriteCache.applySprite(pouchM, "ui_chrome", "purse_b")
	pouchM.Parent = body

	local pouchR = Instance.new("ImageLabel")
	pouchR.Name = "PurseRight"
	pouchR.Size = UDim2.fromOffset(45, 210)
	pouchR.Position = UDim2.fromOffset(292, 38)
	pouchR.BackgroundTransparency = 1
	pouchR:SetAttribute("ZOffset", 2)
	RealV7SpriteCache.applySprite(pouchR, "ui_chrome", "purse_c")
	pouchR.Parent = body

	-- =========================================================================
	-- GOLD METALLIC CLASP & DOTTED GOLD TITLE BAR (`purse_top2` + `purse_top`)
	-- =========================================================================
	local clasp = Instance.new("ImageLabel")
	clasp.Name = "PurseClasp"
	clasp.Size = UDim2.fromOffset(26, 19)
	clasp.Position = UDim2.fromOffset(155, 0)
	clasp.BackgroundTransparency = 1
	clasp:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(clasp, "ui_chrome", "purse_top2")
	clasp.Parent = body

	local dragBar = Instance.new("Frame")
	dragBar.Name = "PurseDragBar"
	dragBar.Size = UDim2.fromOffset(260, 24)
	dragBar.Position = UDim2.fromOffset(38, 17)
	dragBar.BackgroundTransparency = 1
	dragBar.Active = true
	dragBar:SetAttribute("ZOffset", 5)
	dragBar.Parent = body
	win:attachDragHandle(dragBar)

	local topBarImg = Instance.new("ImageLabel")
	topBarImg.Name = "PurseTopArt"
	topBarImg.Size = UDim2.fromOffset(260, 22)
	topBarImg.Position = UDim2.fromOffset(0, 1)
	topBarImg.BackgroundTransparency = 1
	topBarImg:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(topBarImg, "ui_chrome", "purse_top")
	topBarImg.Parent = dragBar

	local titlePill = Instance.new("Frame")
	titlePill.Name = "TitlePill"
	titlePill.Size = UDim2.fromOffset(92, 14)
	titlePill.Position = UDim2.fromOffset(84, 5)
	titlePill.BackgroundColor3 = Color3.fromRGB(244, 192, 62)
	titlePill.BorderSizePixel = 0
	titlePill:SetAttribute("ZOffset", 6)
	titlePill.Parent = dragBar

	local titleLbl = ClassicTheme.createLabel(
		titlePill,
		"PurseTitle",
		"Habbo Purse",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		10,
		true,
		Color3.fromRGB(108, 72, 12),
		Enum.TextXAlignment.Center
	)
	titleLbl:SetAttribute("ZOffset", 7)

	-- Real 11x11 gold [X] close button (`purse_close` at exact locH: 275, locV: 26)
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.Text = ""
	closeBtn.Size = UDim2.fromOffset(15, 15)
	closeBtn.Position = UDim2.fromOffset(273, 22)
	closeBtn.BackgroundTransparency = 1
	closeBtn.BorderSizePixel = 0
	closeBtn:SetAttribute("ZOffset", 8)
	closeBtn.Parent = body

	local closeImg = Instance.new("ImageLabel")
	closeImg.Name = "CloseSprite"
	closeImg.Size = UDim2.fromOffset(11, 11)
	closeImg.Position = UDim2.fromOffset(2, 2)
	closeImg.BackgroundTransparency = 1
	closeImg:SetAttribute("ZOffset", 9)
	RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "purse_close")
	closeImg.Parent = closeBtn

	closeBtn.MouseButton1Click:Connect(function()
		win:hide()
	end)

	-- =========================================================================
	-- "You have [ 200 ] Habbo Credits" HEADER ROW (exact purse.window y=55..76)
	-- =========================================================================
	local youHaveLbl = ClassicTheme.createLabel(
		body,
		"YouHave",
		"You have",
		UDim2.fromOffset(105, 16),
		UDim2.fromOffset(22, 60),
		11,
		true,
		Color3.fromRGB(24, 16, 6),
		Enum.TextXAlignment.Right
	)
	youHaveLbl:SetAttribute("ZOffset", 5)

	local lcdBox = Instance.new("Frame")
	lcdBox.Name = "CreditsLcd"
	lcdBox.Size = UDim2.fromOffset(60, 21)
	lcdBox.Position = UDim2.fromOffset(133, 55)
	lcdBox.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
	lcdBox.BorderSizePixel = 1
	lcdBox.BorderColor3 = Color3.fromRGB(92, 64, 26)
	lcdBox:SetAttribute("ZOffset", 5)
	lcdBox.Parent = body

	local creditsLabel = ClassicTheme.createLabel(
		lcdBox,
		"CreditsVal",
		"200",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		13,
		true,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	creditsLabel:SetAttribute("ZOffset", 6)

	local coinsLbl = ClassicTheme.createLabel(
		body,
		"HabboCredits",
		"Habbo Credits",
		UDim2.fromOffset(112, 16),
		UDim2.fromOffset(198, 60),
		11,
		true,
		Color3.fromRGB(24, 16, 6),
		Enum.TextXAlignment.Left
	)
	coinsLbl:SetAttribute("ZOffset", 5)

	-- =========================================================================
	-- DIAMOND-QUILTED INTERIOR COIN TRAY (x=36, y=94, 263x97 — exact purse_bg_grid1/2/3!)
	-- =========================================================================
	local tray = Instance.new("Frame")
	tray.Name = "CoinTray"
	tray.Size = UDim2.fromOffset(263, 97)
	tray.Position = UDim2.fromOffset(36, 94)
	tray.BackgroundColor3 = Color3.fromRGB(108, 102, 86)
	tray.BorderSizePixel = 1
	tray.BorderColor3 = Color3.fromRGB(58, 42, 18)
	tray.ClipsDescendants = true
	tray:SetAttribute("ZOffset", 4)
	tray.Parent = body

	local gridL = Instance.new("ImageLabel")
	gridL.Size = UDim2.fromOffset(14, 97)
	gridL.Position = UDim2.fromOffset(0, 0)
	gridL.BackgroundTransparency = 1
	gridL:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(gridL, "ui_chrome", "purse_grid1")
	gridL.Parent = tray

	for i = 0, 7 do
		local gridM = Instance.new("ImageLabel")
		gridM.Size = UDim2.fromOffset(28, 97)
		gridM.Position = UDim2.fromOffset(14 + i * 28, 0)
		gridM.BackgroundTransparency = 1
		gridM:SetAttribute("ZOffset", 4)
		RealV7SpriteCache.applySprite(gridM, "ui_chrome", "purse_grid2")
		gridM.Parent = tray
	end

	local gridR = Instance.new("ImageLabel")
	gridR.Size = UDim2.fromOffset(25, 97)
	gridR.Position = UDim2.fromOffset(238, 0)
	gridR.BackgroundTransparency = 1
	gridR:SetAttribute("ZOffset", 4)
	RealV7SpriteCache.applySprite(gridR, "ui_chrome", "purse_grid3")
	gridR.Parent = tray

	-- Gleaming Gold Coins pile when credits > 0 (`purse_coins`, 166x96)
	local coinsArt = Instance.new("ImageLabel")
	coinsArt.Name = "CoinsPile"
	coinsArt.Size = UDim2.fromOffset(166, 96)
	coinsArt.Position = UDim2.fromOffset(48, 1)
	coinsArt.BackgroundTransparency = 1
	coinsArt:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(coinsArt, "ui_chrome", "purse_coins")
	coinsArt.Parent = tray

	-- 3 Buzzing Flies when credits == 0 (exact Habborator `purse.gif` / `purse.window`!)
	local fliesGroup = Instance.new("Frame")
	fliesGroup.Name = "EmptyFlies"
	fliesGroup.Size = UDim2.fromScale(1, 1)
	fliesGroup.BackgroundTransparency = 1
	fliesGroup.Visible = false
	fliesGroup:SetAttribute("ZOffset", 5)
	fliesGroup.Parent = tray

	for idx, pos in { { 44, 28, "purse_fly1" }, { 126, 56, "purse_fly2" }, { 210, 36, "purse_fly1" } } do
		local fly = Instance.new("ImageLabel")
		fly.Name = "Fly" .. tostring(idx)
		fly.Size = UDim2.fromOffset(if pos[3] == "purse_fly2" then 20 else 15, 11)
		fly.Position = UDim2.fromOffset(pos[1] :: number, pos[2] :: number)
		fly.BackgroundTransparency = 1
		fly:SetAttribute("ZOffset", 6)
		RealV7SpriteCache.applySprite(fly, "ui_chrome", pos[3] :: string)
		fly.Parent = fliesGroup
	end

	-- Inline Voucher Pane (`PurseVouchers.window`)
	local voucherPane = Instance.new("Frame")
	voucherPane.Name = "VoucherPane"
	voucherPane.Size = UDim2.fromScale(1, 1)
	voucherPane.BackgroundColor3 = Color3.fromRGB(238, 232, 214)
	voucherPane.BorderSizePixel = 0
	voucherPane.Visible = false
	voucherPane:SetAttribute("ZOffset", 6)
	voucherPane.Parent = tray

	local vHdr = ClassicTheme.createLabel(
		voucherPane,
		"VoucherHdr",
		"Redeem Habbo Voucher Code:",
		UDim2.new(1, -12, 0, 16),
		UDim2.fromOffset(8, 8),
		10,
		true,
		Color3.fromRGB(24, 16, 6)
	)
	vHdr:SetAttribute("ZOffset", 7)

	local vHint = ClassicTheme.createLabel(
		voucherPane,
		"VoucherHint",
		"Try: HABLOX2005, FRANKGIFT, PLASTOFAN, CLASSICHC",
		UDim2.new(1, -12, 0, 14),
		UDim2.fromOffset(8, 24),
		9,
		false,
		Color3.fromRGB(96, 76, 42)
	)
	vHint:SetAttribute("ZOffset", 7)

	local voucherBox = ClassicTheme.createTextBox(
		voucherPane,
		"VoucherInput",
		"Enter voucher code...",
		UDim2.new(1, -92, 0, 24),
		UDim2.fromOffset(8, 46)
	)
	voucherBox:SetAttribute("ZOffset", 7)

	local redeemBtn = ClassicTheme.createButton(
		voucherPane,
		"RedeemBtn",
		"Redeem",
		UDim2.fromOffset(72, 24),
		UDim2.new(1, -80, 0, 46),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	redeemBtn:SetAttribute("ZOffset", 7)

	-- Inline Transaction History Pane (`PurseTransactions.window`)
	local historyPane = Instance.new("ScrollingFrame")
	historyPane.Name = "HistoryPane"
	historyPane.Size = UDim2.fromScale(1, 1)
	historyPane.BackgroundColor3 = Color3.fromRGB(246, 243, 232)
	historyPane.BorderSizePixel = 0
	historyPane.ScrollBarThickness = 8
	historyPane.CanvasSize = UDim2.fromOffset(0, 0)
	historyPane.Visible = false
	historyPane:SetAttribute("ZOffset", 6)
	historyPane.Parent = tray

	-- =========================================================================
	-- AMBER INFO STRIP (`purse_inforow1/2`: x=36, y=195, 263x17, #FFD365 text!)
	-- =========================================================================
	local infoStrip = Instance.new("Frame")
	infoStrip.Name = "InfoStrip"
	infoStrip.Size = UDim2.fromOffset(263, 17)
	infoStrip.Position = UDim2.fromOffset(36, 195)
	infoStrip.BackgroundColor3 = Color3.fromRGB(118, 84, 38)
	infoStrip.BorderSizePixel = 1
	infoStrip.BorderColor3 = Color3.fromRGB(72, 48, 18)
	infoStrip:SetAttribute("ZOffset", 5)
	infoStrip.Parent = body

	local infoBg = Instance.new("ImageLabel")
	infoBg.Size = UDim2.fromScale(1, 1)
	infoBg.BackgroundTransparency = 1
	infoBg.ScaleType = Enum.ScaleType.Stretch
	infoBg:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(infoBg, "ui_chrome", "purse_inforow2")
	infoBg.Parent = infoStrip

	local ticketInfoLabel = ClassicTheme.createLabel(
		infoStrip,
		"TicketsInfo",
		"0 Game Tickets   |   Daily +50c Ready!",
		UDim2.new(1, -12, 1, 0),
		UDim2.fromOffset(6, 0),
		9,
		true,
		ClassicTheme.Colors.PurseGoldText,
		Enum.TextXAlignment.Center
	)
	ticketInfoLabel:SetAttribute("ZOffset", 6)

	-- =========================================================================
	-- CLASSIC PURSE BOTTOM BUTTONS (y=217: [Vouchers] [History] [Daily +50c])
	-- =========================================================================
	local voucherBtn = ClassicTheme.createButton(
		body,
		"VoucherTabBtn",
		"Vouchers",
		UDim2.fromOffset(82, 20),
		UDim2.fromOffset(36, 217),
		ClassicTheme.Colors.ButtonBg
	)
	voucherBtn.TextSize = 10
	voucherBtn:SetAttribute("ZOffset", 6)

	local historyBtn = ClassicTheme.createButton(
		body,
		"HistoryTabBtn",
		"Transactions",
		UDim2.fromOffset(86, 20),
		UDim2.fromOffset(122, 217),
		ClassicTheme.Colors.ButtonBg
	)
	historyBtn.TextSize = 10
	historyBtn:SetAttribute("ZOffset", 6)

	local dailyBtn = ClassicTheme.createButton(
		body,
		"ClaimDaily",
		"Daily +50c",
		UDim2.fromOffset(87, 20),
		UDim2.fromOffset(212, 217),
		ClassicTheme.Colors.GoldAccent
	)
	dailyBtn.TextSize = 10
	dailyBtn:SetAttribute("ZOffset", 6)

	local self: PurseWindowState = {
		_win = win,
		_callbacks = callbacks,
		_mode = "coins",
		_credits = 200,
		_creditsLabel = creditsLabel,
		_coinsArt = coinsArt,
		_fliesGroup = fliesGroup,
		_voucherPane = voucherPane,
		_historyPane = historyPane,
		_ticketInfoLabel = ticketInfoLabel,
		_voucherBtn = voucherBtn,
		_historyBtn = historyBtn,
		_dailyBtn = dailyBtn,
		_voucherBox = voucherBox,
		_canClaimDaily = true,
	}
	setmetatable(self :: any, PurseWindow)

	voucherBtn.MouseButton1Click:Connect(function()
		self._mode = if self._mode == "vouchers" then "coins" else "vouchers"
		refreshMode(self)
	end)

	historyBtn.MouseButton1Click:Connect(function()
		self._mode = if self._mode == "history" then "coins" else "history"
		refreshMode(self)
	end)

	dailyBtn.MouseButton1Click:Connect(function()
		if self._canClaimDaily then
			self._callbacks.onClaimDaily()
		end
	end)

	redeemBtn.MouseButton1Click:Connect(function()
		local code = self._voucherBox.Text
		if code ~= "" then
			self._callbacks.onRedeemVoucher(code)
			self._voucherBox.Text = ""
			self._mode = "coins"
			refreshMode(self)
		end
	end)

	refreshMode(self)
	return (self :: any) :: PurseWindowInstance
end

function PurseWindow.updatePurse(self: PurseWindowState, packet: any)
	if type(packet) ~= "table" then
		return
	end
	local credits = tonumber(packet.credits) or 0
	self._credits = credits
	self._creditsLabel.Text = tostring(credits)

	local canClaim = (packet.canClaimDaily == true)
	self._canClaimDaily = canClaim
	if canClaim then
		self._dailyBtn.Text = "Daily +50c"
		self._dailyBtn.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
		self._ticketInfoLabel.Text = "0 Game Tickets   |   Daily +50c Ready!"
	else
		local remSec = tonumber(packet.dailyCooldownRemainingSec) or 0
		local hrs = math.floor(remSec / 3600)
		local mins = math.floor((remSec % 3600) / 60)
		self._dailyBtn.Text = "Claimed"
		self._dailyBtn.BackgroundColor3 = ClassicTheme.Colors.ButtonTabIdle
		self._ticketInfoLabel.Text = string.format("0 Game Tickets   |   Next bonus %dh %dm", hrs, mins)
	end

	for _, child in self._historyPane:GetChildren() do
		child:Destroy()
	end

	local ledger = if type(packet.recentTransactions) == "table" then packet.recentTransactions else {}
	local y = 4
	if #ledger == 0 then
		local emp = ClassicTheme.createLabel(
			self._historyPane,
			"Empty",
			"No transactions yet.",
			UDim2.new(1, -12, 0, 18),
			UDim2.fromOffset(6, 8),
			10,
			false,
			ClassicTheme.Colors.TextMuted
		)
		emp:SetAttribute("ZOffset", 7)
	else
		for idx, entry in ledger do
			local delta = tonumber(entry.delta) or 0
			local sign = if delta >= 0 then "+" else ""
			local desc = tostring(entry.reason or entry.description or "Credits")
			local row = ClassicTheme.createLabel(
				self._historyPane,
				"Tx_" .. tostring(idx),
				string.format("%s%dc  %s", sign, delta, desc),
				UDim2.new(1, -12, 0, 15),
				UDim2.fromOffset(6, y),
				9,
				delta > 0,
				if delta >= 0 then ClassicTheme.Colors.GreenOk else ClassicTheme.Colors.RedFull
			)
			row:SetAttribute("ZOffset", 7)
			y += 16
		end
	end
	self._historyPane.CanvasSize = UDim2.fromOffset(0, math.max(y + 4, 96))

	refreshMode(self)
end

function PurseWindow.toggle(self: PurseWindowState)
	self._win:toggle()
end

function PurseWindow.open(self: PurseWindowState)
	self._win:show()
end

function PurseWindow.close(self: PurseWindowState)
	self._win:hide()
end

function PurseWindow.isOpen(self: PurseWindowState): boolean
	return self._win:isVisible()
end

function PurseWindow.destroy(self: PurseWindowState)
	self._win.root:Destroy()
end

return PurseWindow
