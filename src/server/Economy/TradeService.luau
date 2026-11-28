--!strict
--[[
	TradeService.luau
	Server-authoritative two-phase atomic Safe Trading (mirrors V7 Safe Trader Class.ls + anti-scam lock).
	Invariants:
	- Both players must be online and inside the SAME room; neither may be in another trade.
	- Up to 6 items per side; every offered itemId MUST exist in the offering player's Hand and cannot be offered twice.
	- Any modification (add/remove item) immediately resets BOTH accept & confirm flags back to phase="open".
	- Once BOTH players accept, trade transitions to phase="confirming" with a 3-second anti-scam countdown.
	- Confirming is rejected until `nowSec >= confirmUnlockAt`.
	- When BOTH confirm, items are re-verified for ownership & Hand capacity, then atomically swapped in one pass
	  (strict UUID conservation: zero items duplicated or lost).
	- Cancel, disconnect, or room exit cancels cleanly and leaves both inventories untouched.
]]

export type TradeItem = {
	itemId: string,
	defId: string,
}

export type TradeHooks = {
	getPlayerName: (userId: number) -> string?,
	getPlayerRoomId: (userId: number) -> string?,
	getPlayerInventory: (userId: number) -> { TradeItem }?,
	getMaxInventorySize: () -> number,
	commitAtomicSwap: (
		userA: number,
		itemsFromA: { TradeItem },
		userB: number,
		itemsFromB: { TradeItem }
	) -> boolean,
	onTradeStateChanged: (userId: number, packet: any) -> (),
}

type SideState = {
	userId: number,
	name: string,
	items: { TradeItem },
	itemSet: { [string]: boolean },
	accepted: boolean,
	confirmed: boolean,
}

type ActiveTrade = {
	tradeId: string,
	roomId: string,
	phase: "open" | "confirming",
	confirmUnlockAt: number,
	sideA: SideState,
	sideB: SideState,
}

export type TradeServiceInstance = {
	isInTrade: (self: TradeServiceInstance, userId: number) -> boolean,
	isItemLockedInTrade: (self: TradeServiceInstance, userId: number, itemId: string) -> boolean,
	startTrade: (self: TradeServiceInstance, userA: number, userB: number, nowSec: number) -> (boolean, string?),
	addItem: (self: TradeServiceInstance, userId: number, itemId: string, nowSec: number) -> (boolean, string?),
	removeItem: (self: TradeServiceInstance, userId: number, itemId: string, nowSec: number) -> (boolean, string?),
	toggleAccept: (self: TradeServiceInstance, userId: number, nowSec: number) -> (boolean, string?),
	confirmTrade: (self: TradeServiceInstance, userId: number, nowSec: number) -> (boolean, string?),
	cancelTradeForUser: (self: TradeServiceInstance, userId: number, reason: string?) -> boolean,
}

type ServiceState = {
	_hooks: TradeHooks,
	_tradesByUser: { [number]: ActiveTrade },
	_nextSeq: number,
}

local TradeService = {}
TradeService.__index = TradeService

TradeService.MAX_ITEMS_PER_SIDE = 6
TradeService.CONFIRM_LOCK_SEC = 3.0

local function copyItems(list: { TradeItem }): { TradeItem }
	local out: { TradeItem } = table.create(#list) :: any
	for i, it in list do
		out[i] = { itemId = it.itemId, defId = it.defId }
	end
	return out
end

local function serializeSide(s: SideState): any
	return {
		userId = s.userId,
		name = s.name,
		items = copyItems(s.items),
		accepted = s.accepted,
		confirmed = s.confirmed,
	}
end

local function notifyTrade(
	self: ServiceState,
	trade: ActiveTrade,
	phaseOverride: ("open" | "confirming" | "completed" | "cancelled")?,
	nowSec: number,
	reason: string?
)
	local phase = phaseOverride or trade.phase
	local active = (phase == "open" or phase == "confirming")
	local secRem = if phase == "confirming" then math.max(0, trade.confirmUnlockAt - nowSec) else 0

	self._hooks.onTradeStateChanged(trade.sideA.userId, {
		active = active,
		tradeId = trade.tradeId,
		phase = phase,
		confirmUnlockAt = trade.confirmUnlockAt,
		secondsRemaining = secRem,
		reason = reason,
		selfSide = serializeSide(trade.sideA),
		partnerSide = serializeSide(trade.sideB),
	})
	self._hooks.onTradeStateChanged(trade.sideB.userId, {
		active = active,
		tradeId = trade.tradeId,
		phase = phase,
		confirmUnlockAt = trade.confirmUnlockAt,
		secondsRemaining = secRem,
		reason = reason,
		selfSide = serializeSide(trade.sideB),
		partnerSide = serializeSide(trade.sideA),
	})
end

local function getSideForUser(trade: ActiveTrade, userId: number): (SideState?, SideState?)
	if trade.sideA.userId == userId then
		return trade.sideA, trade.sideB
	elseif trade.sideB.userId == userId then
		return trade.sideB, trade.sideA
	end
	return nil, nil
end

local function resetAgreements(trade: ActiveTrade)
	trade.phase = "open"
	trade.confirmUnlockAt = 0
	trade.sideA.accepted = false
	trade.sideA.confirmed = false
	trade.sideB.accepted = false
	trade.sideB.confirmed = false
end

local function verifySideOwnsOffer(inv: { TradeItem }?, side: SideState): boolean
	if inv == nil then
		return false
	end
	local owned: { [string]: string } = {}
	for _, it in inv do
		owned[it.itemId] = it.defId
	end
	local seen: { [string]: boolean } = {}
	for _, offered in side.items do
		if seen[offered.itemId] then
			return false
		end
		seen[offered.itemId] = true
		if owned[offered.itemId] ~= offered.defId then
			return false
		end
	end
	return true
end

function TradeService.new(hooks: TradeHooks): TradeServiceInstance
	local self: ServiceState = {
		_hooks = hooks,
		_tradesByUser = {},
		_nextSeq = 1,
	}
	setmetatable(self :: any, TradeService)
	return (self :: any) :: TradeServiceInstance
end

function TradeService.isInTrade(self: ServiceState, userId: number): boolean
	return self._tradesByUser[userId] ~= nil
end

function TradeService.isItemLockedInTrade(self: ServiceState, userId: number, itemId: string): boolean
	local trade = self._tradesByUser[userId]
	if trade == nil then
		return false
	end
	local mySide = getSideForUser(trade, userId)
	return mySide ~= nil and mySide.itemSet[itemId] == true
end

function TradeService.startTrade(
	self: ServiceState,
	userA: number,
	userB: number,
	nowSec: number
): (boolean, string?)
	if userA == userB then
		return false, "CANNOT_TRADE_SELF"
	end
	if self._tradesByUser[userA] ~= nil or self._tradesByUser[userB] ~= nil then
		return false, "ALREADY_IN_TRADE"
	end

	local roomA = self._hooks.getPlayerRoomId(userA)
	local roomB = self._hooks.getPlayerRoomId(userB)
	if roomA == nil or roomB == nil or roomA ~= roomB then
		return false, "MUST_BE_IN_SAME_ROOM"
	end

	local nameA = self._hooks.getPlayerName(userA)
	local nameB = self._hooks.getPlayerName(userB)
	if nameA == nil or nameB == nil then
		return false, "PLAYER_OFFLINE"
	end

	local tradeId = "trade_" .. tostring(self._nextSeq)
	self._nextSeq += 1

	local trade: ActiveTrade = {
		tradeId = tradeId,
		roomId = roomA,
		phase = "open",
		confirmUnlockAt = 0,
		sideA = {
			userId = userA,
			name = nameA,
			items = {},
			itemSet = {},
			accepted = false,
			confirmed = false,
		},
		sideB = {
			userId = userB,
			name = nameB,
			items = {},
			itemSet = {},
			accepted = false,
			confirmed = false,
		},
	}

	self._tradesByUser[userA] = trade
	self._tradesByUser[userB] = trade
	notifyTrade(self, trade, nil, nowSec, nil)
	return true, nil
end

function TradeService.addItem(
	self: ServiceState,
	userId: number,
	itemId: string,
	nowSec: number
): (boolean, string?)
	local trade = self._tradesByUser[userId]
	if trade == nil then
		return false, "NOT_IN_TRADE"
	end
	local mySide = getSideForUser(trade, userId)
	if mySide == nil then
		return false, "NOT_IN_TRADE"
	end
	if mySide.itemSet[itemId] then
		return false, "ITEM_ALREADY_OFFERED"
	end
	if #mySide.items >= TradeService.MAX_ITEMS_PER_SIDE then
		return false, "TRADE_SLOTS_FULL"
	end

	local inv = self._hooks.getPlayerInventory(userId)
	if inv == nil then
		return false, "INVENTORY_UNAVAILABLE"
	end

	local foundDefId: string? = nil
	for _, it in inv do
		if it.itemId == itemId then
			foundDefId = it.defId
			break
		end
	end
	if foundDefId == nil then
		return false, "ITEM_NOT_OWNED"
	end

	mySide.itemSet[itemId] = true
	table.insert(mySide.items, { itemId = itemId, defId = foundDefId })
	-- Anti-scam rule: ANY modification resets BOTH accept & confirm states!
	resetAgreements(trade)
	notifyTrade(self, trade, nil, nowSec, "Offer modified — agreements reset")
	return true, nil
end

function TradeService.removeItem(
	self: ServiceState,
	userId: number,
	itemId: string,
	nowSec: number
): (boolean, string?)
	local trade = self._tradesByUser[userId]
	if trade == nil then
		return false, "NOT_IN_TRADE"
	end
	local mySide = getSideForUser(trade, userId)
	if mySide == nil or not mySide.itemSet[itemId] then
		return false, "ITEM_NOT_OFFERED"
	end

	mySide.itemSet[itemId] = nil
	for idx, it in mySide.items do
		if it.itemId == itemId then
			table.remove(mySide.items, idx)
			break
		end
	end
	-- Anti-scam rule: ANY removal resets BOTH accept & confirm states!
	resetAgreements(trade)
	notifyTrade(self, trade, nil, nowSec, "Offer modified — agreements reset")
	return true, nil
end

function TradeService.toggleAccept(
	self: ServiceState,
	userId: number,
	nowSec: number
): (boolean, string?)
	local trade = self._tradesByUser[userId]
	if trade == nil then
		return false, "NOT_IN_TRADE"
	end
	local mySide, otherSide = getSideForUser(trade, userId)
	if mySide == nil or otherSide == nil then
		return false, "NOT_IN_TRADE"
	end

	if trade.phase == "confirming" then
		-- Un-accepting during confirmation returns cleanly to open
		resetAgreements(trade)
		notifyTrade(self, trade, nil, nowSec, "Agreement retracted")
		return true, nil
	end

	mySide.accepted = not mySide.accepted
	if mySide.accepted and otherSide.accepted then
		trade.phase = "confirming"
		trade.confirmUnlockAt = nowSec + TradeService.CONFIRM_LOCK_SEC
		mySide.confirmed = false
		otherSide.confirmed = false
	end
	notifyTrade(self, trade, nil, nowSec, nil)
	return true, nil
end

function TradeService.confirmTrade(
	self: ServiceState,
	userId: number,
	nowSec: number
): (boolean, string?)
	local trade = self._tradesByUser[userId]
	if trade == nil then
		return false, "NOT_IN_TRADE"
	end
	if trade.phase ~= "confirming" then
		return false, "BOTH_MUST_ACCEPT_FIRST"
	end
	if nowSec < trade.confirmUnlockAt then
		return false, "CONFIRM_COOLDOWN_ACTIVE"
	end

	local mySide, otherSide = getSideForUser(trade, userId)
	if mySide == nil or otherSide == nil then
		return false, "NOT_IN_TRADE"
	end

	mySide.confirmed = true
	if not (mySide.confirmed and otherSide.confirmed) then
		notifyTrade(self, trade, nil, nowSec, nil)
		return true, nil
	end

	-- Final atomic pre-commit verification: both still in same room, both still own exact UUIDs, bag capacity fits!
	local roomA = self._hooks.getPlayerRoomId(trade.sideA.userId)
	local roomB = self._hooks.getPlayerRoomId(trade.sideB.userId)
	if roomA == nil or roomA ~= roomB or roomA ~= trade.roomId then
		TradeService.cancelTradeForUser(self, userId, "Trade cancelled: player left room")
		return false, "PLAYER_LEFT_ROOM"
	end

	local invA = self._hooks.getPlayerInventory(trade.sideA.userId)
	local invB = self._hooks.getPlayerInventory(trade.sideB.userId)
	if not verifySideOwnsOffer(invA, trade.sideA) or not verifySideOwnsOffer(invB, trade.sideB) then
		TradeService.cancelTradeForUser(self, userId, "Trade cancelled: inventory changed")
		return false, "OWNERSHIP_MISMATCH"
	end

	local maxInv = self._hooks.getMaxInventorySize()
	assert(invA ~= nil and invB ~= nil)
	local finalSizeA = #invA - #trade.sideA.items + #trade.sideB.items
	local finalSizeB = #invB - #trade.sideB.items + #trade.sideA.items
	if finalSizeA > maxInv or finalSizeB > maxInv then
		TradeService.cancelTradeForUser(self, userId, "Trade cancelled: Hand inventory full")
		return false, "HAND_FULL"
	end

	-- Execute atomic swap
	local committed = self._hooks.commitAtomicSwap(
		trade.sideA.userId,
		copyItems(trade.sideA.items),
		trade.sideB.userId,
		copyItems(trade.sideB.items)
	)

	self._tradesByUser[trade.sideA.userId] = nil
	self._tradesByUser[trade.sideB.userId] = nil

	if not committed then
		notifyTrade(self, trade, "cancelled", nowSec, "Trade rollback: commit failed")
		return false, "COMMIT_FAILED"
	end

	notifyTrade(self, trade, "completed", nowSec, "Trade completed!")
	return true, nil
end

function TradeService.cancelTradeForUser(
	self: ServiceState,
	userId: number,
	reason: string?
): boolean
	local trade = self._tradesByUser[userId]
	if trade == nil then
		return false
	end
	self._tradesByUser[trade.sideA.userId] = nil
	self._tradesByUser[trade.sideB.userId] = nil
	notifyTrade(self, trade, "cancelled", 0, reason or "Trade cancelled")
	return true
end

return TradeService
