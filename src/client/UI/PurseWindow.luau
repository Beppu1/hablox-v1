--!strict
--[[
	PurseWindow.luau
	Authentic 2005 Habbo Hotel v7 Purse (using real bitmaps from hh_purse.cst).
	Displays:
	- Real hh_purse.cst header & coin stack artwork (purse_top, purse_coins, purse_coin)
	- Live Habbo Credits balance
	- Daily +50 Credits bonus claim button with cooldown status
	- Habbo Voucher code redemption box (HABLOX2005, FRANKGIFT, PLASTOFAN, CLASSICHC)
	- Recent transaction ledger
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

type PurseWindowState = {
	_win: WindowManager.WindowHandle,
	_callbacks: PurseCallbacks,
	_creditsLabel: TextLabel,
	_dailyBtn: TextButton,
	_dailyHint: TextLabel,
	_voucherBox: TextBox,
	_ledgerScroll: ScrollingFrame,
	_canClaimDaily: boolean,
}

local PurseWindow = {}
PurseWindow.__index = PurseWindow

function PurseWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: PurseCallbacks): PurseWindowInstance
	local win = wm:createWindow("purse", "Habbo Purse", 300, 324, 96, 78)
	local body = win.body

	-- Real hh_purse.cst top chrome banner
	local banner = ClassicTheme.createPanel(
		body,
		"PurseBanner",
		UDim2.new(1, -12, 0, 74),
		UDim2.fromOffset(6, 6),
		Color3.fromRGB(246, 226, 152)
	)
	local topImg = Instance.new("ImageLabel")
	topImg.Name = "PurseTopArt"
	topImg.Size = UDim2.fromOffset(180, 22)
	topImg.Position = UDim2.fromOffset(4, 2)
	topImg.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(topImg, "ui_chrome", "purse_top")
	topImg.Parent = banner

	local coinsImg = Instance.new("ImageLabel")
	coinsImg.Name = "CoinsStack"
	coinsImg.Size = UDim2.fromOffset(52, 46)
	coinsImg.Position = UDim2.fromOffset(10, 22)
	coinsImg.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(coinsImg, "ui_chrome", "purse_coins")
	coinsImg.Parent = banner

	ClassicTheme.createLabel(
		banner,
		"BalanceHdr",
		"YOU HAVE:",
		UDim2.fromOffset(180, 14),
		UDim2.fromOffset(72, 24),
		10,
		true,
		ClassicTheme.Colors.TextMuted
	)

	local creditsLabel = ClassicTheme.createLabel(
		banner,
		"CreditsVal",
		"200 Credits",
		UDim2.fromOffset(196, 24),
		UDim2.fromOffset(72, 38),
		18,
		true,
		ClassicTheme.Colors.BorderDark
	)

	-- Daily Bonus section
	local dailyPanel = ClassicTheme.createPanel(
		body,
		"DailyPanel",
		UDim2.new(1, -12, 0, 50),
		UDim2.fromOffset(6, 86),
		ClassicTheme.Colors.PanelBg
	)

	local coinSmall = Instance.new("ImageLabel")
	coinSmall.Name = "CoinIcon"
	coinSmall.Size = UDim2.fromOffset(22, 22)
	coinSmall.Position = UDim2.fromOffset(8, 14)
	coinSmall.BackgroundTransparency = 1
	RealV7SpriteCache.applySprite(coinSmall, "ui_chrome", "purse_coin")
	coinSmall.Parent = dailyPanel

	local dailyHint = ClassicTheme.createLabel(
		dailyPanel,
		"DailyHint",
		"Daily Hotel Bonus (+50c)",
		UDim2.fromOffset(156, 28),
		UDim2.fromOffset(36, 10),
		10,
		true,
		ClassicTheme.Colors.TextDark
	)
	dailyHint.TextWrapped = true

	local dailyBtn = ClassicTheme.createButton(
		dailyPanel,
		"ClaimDaily",
		"Claim +50c",
		UDim2.fromOffset(82, 26),
		UDim2.new(1, -88, 0, 12),
		ClassicTheme.Colors.GoldAccent
	)

	-- Voucher section
	local voucherPanel = ClassicTheme.createPanel(
		body,
		"VoucherPanel",
		UDim2.new(1, -12, 0, 54),
		UDim2.fromOffset(6, 142),
		ClassicTheme.Colors.PanelBg
	)
	ClassicTheme.createLabel(
		voucherPanel,
		"VoucherHdr",
		"Redeem Voucher Code (e.g. HABLOX2005):",
		UDim2.new(1, -12, 0, 14),
		UDim2.fromOffset(6, 4),
		10,
		true,
		ClassicTheme.Colors.TextDark
	)
	local voucherBox = ClassicTheme.createTextBox(
		voucherPanel,
		"VoucherInput",
		"Enter voucher code...",
		UDim2.new(1, -92, 0, 24),
		UDim2.fromOffset(6, 22)
	)
	local redeemBtn = ClassicTheme.createButton(
		voucherPanel,
		"RedeemBtn",
		"Redeem",
		UDim2.fromOffset(74, 24),
		UDim2.new(1, -80, 0, 22),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)

	-- Transaction Ledger
	ClassicTheme.createLabel(
		body,
		"LedgerHdr",
		"Recent Transactions:",
		UDim2.new(1, -12, 0, 14),
		UDim2.fromOffset(6, 200),
		10,
		true,
		ClassicTheme.Colors.TextMuted
	)

	local ledgerScroll = Instance.new("ScrollingFrame")
	ledgerScroll.Name = "Ledger"
	ledgerScroll.Size = UDim2.new(1, -12, 1, -222)
	ledgerScroll.Position = UDim2.fromOffset(6, 216)
	ledgerScroll.BackgroundColor3 = ClassicTheme.Colors.PanelInset
	ledgerScroll.BorderSizePixel = 1
	ledgerScroll.BorderColor3 = ClassicTheme.Colors.BorderDark
	ledgerScroll.ScrollBarThickness = 8
	ledgerScroll.CanvasSize = UDim2.fromOffset(0, 0)
	ledgerScroll.Parent = body

	local self: PurseWindowState = {
		_win = win,
		_callbacks = callbacks,
		_creditsLabel = creditsLabel,
		_dailyBtn = dailyBtn,
		_dailyHint = dailyHint,
		_voucherBox = voucherBox,
		_ledgerScroll = ledgerScroll,
		_canClaimDaily = true,
	}
	setmetatable(self :: any, PurseWindow)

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
		end
	end)

	return (self :: any) :: PurseWindowInstance
end

function PurseWindow.updatePurse(self: PurseWindowState, packet: any)
	if type(packet) ~= "table" then
		return
	end
	local credits = tonumber(packet.credits) or 0
	self._creditsLabel.Text = string.format("%d Credits", credits)

	local canClaim = (packet.canClaimDaily == true)
	self._canClaimDaily = canClaim
	if canClaim then
		self._dailyBtn.Text = "Claim +50c"
		self._dailyBtn.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
		self._dailyHint.Text = "Daily Hotel Bonus ready!"
	else
		local remSec = tonumber(packet.dailyCooldownRemainingSec) or 0
		local hrs = math.floor(remSec / 3600)
		local mins = math.floor((remSec % 3600) / 60)
		self._dailyBtn.Text = "Claimed"
		self._dailyBtn.BackgroundColor3 = ClassicTheme.Colors.ButtonTabIdle
		self._dailyHint.Text = string.format("Next bonus in %dh %dm", hrs, mins)
	end

	for _, child in self._ledgerScroll:GetChildren() do
		child:Destroy()
	end

	local ledger = if type(packet.recentTransactions) == "table" then packet.recentTransactions else {}
	local y = 2
	for _, entry in ledger do
		local delta = tonumber(entry.delta) or 0
		local sign = if delta >= 0 then "+" else ""
		local color = if delta >= 0 then ClassicTheme.Colors.GreenOk else ClassicTheme.Colors.RedFull
		local row = ClassicTheme.createLabel(
			self._ledgerScroll,
			"Tx_" .. tostring(y),
			string.format("%s%dc  %s", sign, delta, tostring(entry.reason or "")),
			UDim2.new(1, -10, 0, 16),
			UDim2.fromOffset(4, y),
			10,
			delta >= 0,
			color
		)
		row.TextTruncate = Enum.TextTruncate.AtEnd
		y += 17
	end
	self._ledgerScroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 4, 40))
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
