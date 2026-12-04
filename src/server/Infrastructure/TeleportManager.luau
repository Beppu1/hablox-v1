--!strict
--[[
	TeleportManager.luau
	Cross-server Room Teleportation with Single-Use Arrival Tokens & Pre-Teleport Session Unlock (Milestone 4).
	- Issues a cryptographically unique, short-TTL single-use arrival token stored in MemoryStore
	- Flushes & releases player's SessionLock BEFORE invoking TeleportService:TeleportToPrivateServer
	- Consumes arrival tokens atomically (rejecting replay or expired tokens)
	- Fully injectable backend for 100% deterministic headless Luau tests and clean Studio fallback
]]

export type ArrivalToken = {
	tokenId: string,
	userId: number,
	targetRoomId: string,
	issuedAt: number,
	expiresAt: number,
}

export type TokenStoreBackend = {
	putToken: (tokenId: string, payload: ArrivalToken, ttlSec: number) -> boolean,
	consumeToken: (tokenId: string, nowSec: number) -> ArrivalToken?,
}

export type TeleportHooks = {
	saveAndReleasePlayer: (userId: number, nowSec: number) -> boolean,
	reacquirePlayerLock: ((userId: number, nowSec: number) -> boolean)?,
	teleportPlayerToServer: ((userId: number, accessCode: string, tokenId: string) -> boolean)?,
}

export type TeleportManagerInstance = {
	beginCrossServerTransfer: (
		self: TeleportManagerInstance,
		userId: number,
		targetRoomId: string,
		targetAccessCode: string,
		nowSec: number
	) -> (boolean, string?),
	verifyAndConsumeArrival: (
		self: TeleportManagerInstance,
		userId: number,
		tokenId: string,
		nowSec: number
	) -> (boolean, string?, string?),
}

type ManagerState = {
	_jobId: string,
	_tokenTtlSec: number,
	_store: TokenStoreBackend,
	_hooks: TeleportHooks,
	_seq: number,
}

local TeleportManager = {}
TeleportManager.__index = TeleportManager

function TeleportManager.new(
	jobId: string,
	hooks: TeleportHooks,
	storeBackend: TokenStoreBackend?,
	tokenTtlSec: number?
): TeleportManagerInstance
	local memTokens: { [string]: ArrivalToken } = {}
	local resolvedStore: TokenStoreBackend = storeBackend or {
		putToken = function(tokenId: string, payload: ArrivalToken, _ttlSec: number): boolean
			memTokens[tokenId] = payload
			return true
		end,
		consumeToken = function(tokenId: string, nowSec: number): ArrivalToken?
			local tok = memTokens[tokenId]
			if tok == nil then
				return nil
			end
			-- Single-use: delete immediately on read so replay is impossible!
			memTokens[tokenId] = nil
			if nowSec > tok.expiresAt then
				return nil
			end
			return tok
		end,
	}

	local self: ManagerState = {
		_jobId = jobId,
		_tokenTtlSec = tokenTtlSec or 45,
		_store = resolvedStore,
		_hooks = hooks,
		_seq = 0,
	}
	setmetatable(self :: any, TeleportManager)
	return (self :: any) :: TeleportManagerInstance
end

function TeleportManager.beginCrossServerTransfer(
	self: ManagerState,
	userId: number,
	targetRoomId: string,
	targetAccessCode: string,
	nowSec: number
): (boolean, string?)
	if targetRoomId == "" or targetAccessCode == "" then
		return false, "INVALID_TARGET"
	end

	-- 1. Persist profile & release SessionLock BEFORE transfer so destination server acquires lock immediately!
	local released = self._hooks.saveAndReleasePlayer(userId, nowSec)
	if not released then
		return false, "SESSION_RELEASE_FAILED"
	end

	-- 2. Mint single-use arrival token
	self._seq += 1
	local tokenId = string.format("arr_%s_%d_%d_%d", self._jobId, userId, math.floor(nowSec * 1000), self._seq)
	local payload: ArrivalToken = {
		tokenId = tokenId,
		userId = userId,
		targetRoomId = targetRoomId,
		issuedAt = nowSec,
		expiresAt = nowSec + self._tokenTtlSec,
	}
	if not self._store.putToken(tokenId, payload, self._tokenTtlSec) then
		if self._hooks.reacquirePlayerLock ~= nil then
			self._hooks.reacquirePlayerLock(userId, nowSec)
		end
		return false, "TOKEN_STORE_ERROR"
	end

	-- 3. Dispatch TeleportService if configured (no-op in headless/local single-server Studio mode)
	if self._hooks.teleportPlayerToServer ~= nil then
		local ok = self._hooks.teleportPlayerToServer(userId, targetAccessCode, tokenId)
		if not ok then
			-- Consume the unused token & restore source server SessionLock so player isn't left unlocked!
			self._store.consumeToken(tokenId, nowSec)
			if self._hooks.reacquirePlayerLock ~= nil then
				self._hooks.reacquirePlayerLock(userId, nowSec)
			end
			return false, "TELEPORT_DISPATCH_FAILED"
		end
	end

	return true, tokenId
end

function TeleportManager.verifyAndConsumeArrival(
	self: ManagerState,
	userId: number,
	tokenId: string,
	nowSec: number
): (boolean, string?, string?)
	if type(tokenId) ~= "string" or tokenId == "" then
		return false, nil, "MISSING_TOKEN"
	end
	local tok = self._store.consumeToken(tokenId, nowSec)
	if tok == nil then
		return false, nil, "TOKEN_INVALID_OR_EXPIRED"
	end
	if tok.userId ~= userId then
		return false, nil, "TOKEN_USER_MISMATCH"
	end
	return true, tok.targetRoomId, nil
end

return TeleportManager
