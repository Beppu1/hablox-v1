--!strict
--[[
	EconomyService.luau
	Authoritative classic Habbo Credits Purse & Transaction Ledger (Milestone 4).
	- Enforces strictly non-negative integer balances (rejects NaN, negative, non-integer deltas)
	- Supports Catalogue purchases, atomic refunds, classic Daily Login Bonus, and one-time Voucher Codes
	- Maintains bounded per-player transaction audit log for Purse UI & anti-exploit monitoring
]]

export type LedgerEntry = {
	timestamp: number,
	delta: number,
	balanceAfter: number,
	reason: string,
}

export type AccountState = {
	credits: number,
	lastDailyClaimAt: number,
	redeemedVouchers: { [string]: boolean },
	ledger: { LedgerEntry },
}

export type EconomyServiceInstance = {
	registerAccount: (
		self: EconomyServiceInstance,
		userId: number,
		credits: number,
		lastDailyClaimAt: number,
		redeemedVouchers: { [string]: boolean }
	) -> (),
	unregisterAccount: (self: EconomyServiceInstance, userId: number) -> (),
	getBalance: (self: EconomyServiceInstance, userId: number) -> number,
	getAccountSnapshot: (self: EconomyServiceInstance, userId: number, nowSec: number) -> any?,
	exportAccountData: (self: EconomyServiceInstance, userId: number) -> (number, number, { [string]: boolean }),
	canAfford: (self: EconomyServiceInstance, userId: number, price: number) -> boolean,
	charge: (self: EconomyServiceInstance, userId: number, amount: number, reason: string, nowSec: number) -> (boolean, string?),
	credit: (self: EconomyServiceInstance, userId: number, amount: number, reason: string, nowSec: number) -> (boolean, string?),
	claimDailyBonus: (self: EconomyServiceInstance, userId: number, nowSec: number) -> (boolean, number, string?),
	redeemVoucher: (self: EconomyServiceInstance, userId: number, code: string, nowSec: number) -> (boolean, number, string?),
}

type ServiceState = {
	_accounts: { [number]: AccountState },
}

local EconomyService = {}
EconomyService.__index = EconomyService

EconomyService.STARTING_CREDITS = 200
EconomyService.DAILY_BONUS_CREDITS = 50
EconomyService.DAILY_COOLDOWN_SEC = 86400 -- 24h
EconomyService.WALL_STYLE_PRICE = 5
EconomyService.FLOOR_STYLE_PRICE = 5

local MAX_LEDGER_ENTRIES = 16

local VOUCHER_CATALOG: { [string]: number } = table.freeze({
	HABLOX2005 = 100,
	FRANKGIFT = 50,
	PLASTOFAN = 25,
	CLASSICHC = 75,
}) :: any

local function appendLedger(acc: AccountState, delta: number, reason: string, nowSec: number)
	table.insert(acc.ledger, 1, {
		timestamp = nowSec,
		delta = delta,
		balanceAfter = acc.credits,
		reason = reason,
	})
	while #acc.ledger > MAX_LEDGER_ENTRIES do
		table.remove(acc.ledger)
	end
end

local function isValidPositiveInt(n: number): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n > 0 and math.floor(n) == n
end

function EconomyService.new(): EconomyServiceInstance
	local self: ServiceState = {
		_accounts = {},
	}
	setmetatable(self :: any, EconomyService)
	return (self :: any) :: EconomyServiceInstance
end

function EconomyService.registerAccount(
	self: ServiceState,
	userId: number,
	credits: number,
	lastDailyClaimAt: number,
	redeemedVouchers: { [string]: boolean }
)
	local cleanCredits = if type(credits) == "number" and credits == credits and credits >= 0
		then math.floor(credits)
		else EconomyService.STARTING_CREDITS
	local voucherCopy: { [string]: boolean } = {}
	for k, v in redeemedVouchers do
		if v == true then
			voucherCopy[k] = true
		end
	end
	self._accounts[userId] = {
		credits = cleanCredits,
		lastDailyClaimAt = lastDailyClaimAt or 0,
		redeemedVouchers = voucherCopy,
		ledger = {},
	}
end

function EconomyService.unregisterAccount(self: ServiceState, userId: number)
	self._accounts[userId] = nil
end

function EconomyService.getBalance(self: ServiceState, userId: number): number
	local acc = self._accounts[userId]
	return if acc ~= nil then acc.credits else 0
end

function EconomyService.exportAccountData(self: ServiceState, userId: number): (number, number, { [string]: boolean })
	local acc = self._accounts[userId]
	if acc == nil then
		return EconomyService.STARTING_CREDITS, 0, {}
	end
	local vCopy: { [string]: boolean } = {}
	for k, v in acc.redeemedVouchers do
		vCopy[k] = v
	end
	return acc.credits, acc.lastDailyClaimAt, vCopy
end

function EconomyService.getAccountSnapshot(self: ServiceState, userId: number, nowSec: number): any?
	local acc = self._accounts[userId]
	if acc == nil then
		return nil
	end
	local canClaim = (acc.lastDailyClaimAt == 0) or ((nowSec - acc.lastDailyClaimAt) >= EconomyService.DAILY_COOLDOWN_SEC)
	local ledgerCopy: { LedgerEntry } = table.create(#acc.ledger) :: any
	for i, e in acc.ledger do
		ledgerCopy[i] = {
			timestamp = e.timestamp,
			delta = e.delta,
			balanceAfter = e.balanceAfter,
			reason = e.reason,
		}
	end
	return {
		credits = acc.credits,
		canClaimDaily = canClaim,
		ledger = ledgerCopy,
	}
end

function EconomyService.canAfford(self: ServiceState, userId: number, price: number): boolean
	local acc = self._accounts[userId]
	if acc == nil then
		return false
	end
	if type(price) ~= "number" or price ~= price or price < 0 or math.floor(price) ~= price then
		return false
	end
	return acc.credits >= price
end

function EconomyService.charge(
	self: ServiceState,
	userId: number,
	amount: number,
	reason: string,
	nowSec: number
): (boolean, string?)
	local acc = self._accounts[userId]
	if acc == nil then
		return false, "ACCOUNT_NOT_FOUND"
	end
	if amount == 0 then
		return true, nil
	end
	if not isValidPositiveInt(amount) then
		return false, "INVALID_AMOUNT"
	end
	if acc.credits < amount then
		return false, "INSUFFICIENT_CREDITS"
	end
	acc.credits -= amount
	appendLedger(acc, -amount, reason, nowSec)
	return true, nil
end

function EconomyService.credit(
	self: ServiceState,
	userId: number,
	amount: number,
	reason: string,
	nowSec: number
): (boolean, string?)
	local acc = self._accounts[userId]
	if acc == nil then
		return false, "ACCOUNT_NOT_FOUND"
	end
	if not isValidPositiveInt(amount) then
		return false, "INVALID_AMOUNT"
	end
	acc.credits += amount
	appendLedger(acc, amount, reason, nowSec)
	return true, nil
end

function EconomyService.claimDailyBonus(
	self: ServiceState,
	userId: number,
	nowSec: number
): (boolean, number, string?)
	local acc = self._accounts[userId]
	if acc == nil then
		return false, 0, "ACCOUNT_NOT_FOUND"
	end
	if acc.lastDailyClaimAt ~= 0 and (nowSec - acc.lastDailyClaimAt) < EconomyService.DAILY_COOLDOWN_SEC then
		return false, 0, "DAILY_ALREADY_CLAIMED"
	end
	acc.lastDailyClaimAt = nowSec
	acc.credits += EconomyService.DAILY_BONUS_CREDITS
	appendLedger(acc, EconomyService.DAILY_BONUS_CREDITS, "Daily Hotel Bonus", nowSec)
	return true, EconomyService.DAILY_BONUS_CREDITS, nil
end

function EconomyService.redeemVoucher(
	self: ServiceState,
	userId: number,
	code: string,
	nowSec: number
): (boolean, number, string?)
	local acc = self._accounts[userId]
	if acc == nil then
		return false, 0, "ACCOUNT_NOT_FOUND"
	end
	local reward = VOUCHER_CATALOG[code]
	if reward == nil then
		return false, 0, "INVALID_VOUCHER"
	end
	if acc.redeemedVouchers[code] then
		return false, 0, "VOUCHER_ALREADY_REDEEMED"
	end
	acc.redeemedVouchers[code] = true
	acc.credits += reward
	appendLedger(acc, reward, "Voucher: " .. code, nowSec)
	return true, reward, nil
end

return EconomyService
