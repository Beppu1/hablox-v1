--!strict
--[[
	SessionLock.luau
	Atomic compare-and-swap session locking for player profiles & room hosts (Milestone 4).
	Prevents concurrent two-server profile writes and item duplication during teleports/reconnects.
	- Acquire: atomic UpdateAsync sets { ownerJobId, acquiredAt, heartbeatAt } if unlocked or stale (> ttlSec)
	- Renew: heartbeat updates heartbeatAt while still owned by this jobId
	- Release: clears lock ONLY if currently owned by this jobId
]]

export type LockRecord = {
	ownerJobId: string,
	acquiredAt: number,
	heartbeatAt: number,
}

export type AtomicKVBackend = {
	updateAsync: (key: string, transform: (current: any) -> any) -> (boolean, any),
}

export type SessionLockInstance = {
	acquire: (self: SessionLockInstance, key: string, jobId: string, nowSec: number) -> (boolean, string?),
	renew: (self: SessionLockInstance, key: string, jobId: string, nowSec: number) -> boolean,
	release: (self: SessionLockInstance, key: string, jobId: string) -> boolean,
	getLockOwner: (self: SessionLockInstance, key: string, nowSec: number) -> string?,
}

type LockState = {
	_ttlSec: number,
	_backend: AtomicKVBackend,
	_memStore: { [string]: any },
}

local SessionLock = {}
SessionLock.__index = SessionLock

function SessionLock.new(ttlSec: number?, backend: AtomicKVBackend?): SessionLockInstance
	local memStore: { [string]: any } = {}
	local resolvedBackend: AtomicKVBackend = backend or {
		updateAsync = function(key: string, transform: (current: any) -> any): (boolean, any)
			local nextVal = transform(memStore[key])
			memStore[key] = nextVal
			return true, nextVal
		end,
	}

	local self: LockState = {
		_ttlSec = ttlSec or 180,
		_backend = resolvedBackend,
		_memStore = memStore,
	}
	setmetatable(self :: any, SessionLock)
	return (self :: any) :: SessionLockInstance
end

function SessionLock.acquire(
	self: LockState,
	key: string,
	jobId: string,
	nowSec: number
): (boolean, string?)
	local acquired = false
	local conflictOwner: string? = nil

	local ok = self._backend.updateAsync(key, function(current: any): any
		if type(current) == "table" and type(current.ownerJobId) == "string" then
			local curOwner = current.ownerJobId :: string
			local hb = if type(current.heartbeatAt) == "number" then (current.heartbeatAt :: number) else 0
			local isStale = (nowSec - hb) >= self._ttlSec
			if curOwner ~= jobId and not isStale then
				conflictOwner = curOwner
				return current
			end
		end
		acquired = true
		return {
			ownerJobId = jobId,
			acquiredAt = nowSec,
			heartbeatAt = nowSec,
		}
	end)

	if not ok or not acquired then
		return false, conflictOwner or "LOCK_BACKEND_ERROR"
	end
	return true, nil
end

function SessionLock.renew(self: LockState, key: string, jobId: string, nowSec: number): boolean
	local renewed = false
	local ok = self._backend.updateAsync(key, function(current: any): any
		if type(current) == "table" and current.ownerJobId == jobId then
			renewed = true
			return {
				ownerJobId = jobId,
				acquiredAt = current.acquiredAt or nowSec,
				heartbeatAt = nowSec,
			}
		end
		return current
	end)
	return ok and renewed
end

function SessionLock.release(self: LockState, key: string, jobId: string): boolean
	local released = false
	local ok = self._backend.updateAsync(key, function(current: any): any
		if type(current) == "table" and current.ownerJobId == jobId then
			released = true
			return nil
		end
		return current
	end)
	return ok and released
end

function SessionLock.getLockOwner(self: LockState, key: string, nowSec: number): string?
	local owner: string? = nil
	self._backend.updateAsync(key, function(current: any): any
		if type(current) == "table" and type(current.ownerJobId) == "string" then
			local hb = if type(current.heartbeatAt) == "number" then (current.heartbeatAt :: number) else 0
			if (nowSec - hb) < self._ttlSec then
				owner = current.ownerJobId
			end
		end
		return current
	end)
	return owner
end

return SessionLock
