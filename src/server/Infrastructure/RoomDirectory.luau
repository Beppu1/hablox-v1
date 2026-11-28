--!strict
--[[
	RoomDirectory.luau
	Cross-server Room Directory + Atomic RoomHostLocks (Milestone 4).
	- Publishes active room summaries into a TTL-expiring distributed HashMap (MemoryStoreHashMap adapter)
	- Caches directory reads server-side (configurable TTL) to stay well within MemoryStore quotas
	- Enforces atomic RoomHostLocks via SessionLock so two Roblox servers can NEVER split-brain host the same guest room
]]

local SessionLock = require("../Persistence/SessionLock")

export type DirectoryRoomRecord = {
	roomId: string,
	name: string,
	ownerUserId: number,
	ownerName: string,
	roomType: "public" | "private",
	modelId: string,
	accessMode: "open" | "doorbell" | "password",
	occupantCount: number,
	maxUsers: number,
	hostJobId: string,
	accessCode: string?,
	updatedAt: number,
}

export type HashMapBackend = {
	setAsync: (key: string, value: any, ttlSec: number) -> boolean,
	removeAsync: (key: string) -> boolean,
	listAsync: () -> (boolean, { DirectoryRoomRecord }),
}

export type RoomDirectoryInstance = {
	claimRoomHost: (self: RoomDirectoryInstance, roomId: string, nowSec: number) -> (boolean, string?),
	renewRoomHost: (self: RoomDirectoryInstance, roomId: string, nowSec: number) -> boolean,
	releaseRoomHost: (self: RoomDirectoryInstance, roomId: string) -> boolean,
	getRoomHostOwner: (self: RoomDirectoryInstance, roomId: string, nowSec: number) -> string?,
	publishRoom: (self: RoomDirectoryInstance, record: DirectoryRoomRecord, nowSec: number) -> boolean,
	unpublishRoom: (self: RoomDirectoryInstance, roomId: string) -> boolean,
	listRooms: (self: RoomDirectoryInstance, nowSec: number, forceRefresh: boolean?) -> { DirectoryRoomRecord },
	findRoom: (self: RoomDirectoryInstance, roomId: string, nowSec: number) -> DirectoryRoomRecord?,
}

type DirectoryState = {
	_jobId: string,
	_entryTtlSec: number,
	_cacheTtlSec: number,
	_mapBackend: HashMapBackend,
	_hostLocker: SessionLock.SessionLockInstance,
	_cachedList: { DirectoryRoomRecord },
	_lastFetchAt: number,
}

local RoomDirectory = {}
RoomDirectory.__index = RoomDirectory

local function hostLockKey(roomId: string): string
	return "RoomHost_" .. roomId
end

function RoomDirectory.new(
	jobId: string,
	mapBackend: HashMapBackend?,
	lockBackend: SessionLock.AtomicKVBackend?,
	entryTtlSec: number?,
	cacheTtlSec: number?
): RoomDirectoryInstance
	local memEntries: { [string]: { record: DirectoryRoomRecord, expiresAt: number } } = {}
	local resolvedMap: HashMapBackend = mapBackend or {
		setAsync = function(key: string, value: any, ttlSec: number): boolean
			memEntries[key] = {
				record = value :: DirectoryRoomRecord,
				expiresAt = (value.updatedAt or 0) + ttlSec,
			}
			return true
		end,
		removeAsync = function(key: string): boolean
			memEntries[key] = nil
			return true
		end,
		listAsync = function(): (boolean, { DirectoryRoomRecord })
			local out: { DirectoryRoomRecord } = {}
			for _, item in memEntries do
				table.insert(out, item.record)
			end
			return true, out
		end,
	}

	local self: DirectoryState = {
		_jobId = jobId,
		_entryTtlSec = entryTtlSec or 90,
		_cacheTtlSec = cacheTtlSec or 5,
		_mapBackend = resolvedMap,
		_hostLocker = SessionLock.new(entryTtlSec or 90, lockBackend),
		_cachedList = {},
		_lastFetchAt = -math.huge,
	}
	setmetatable(self :: any, RoomDirectory)
	return (self :: any) :: RoomDirectoryInstance
end

function RoomDirectory.claimRoomHost(self: DirectoryState, roomId: string, nowSec: number): (boolean, string?)
	return self._hostLocker:acquire(hostLockKey(roomId), self._jobId, nowSec)
end

function RoomDirectory.renewRoomHost(self: DirectoryState, roomId: string, nowSec: number): boolean
	return self._hostLocker:renew(hostLockKey(roomId), self._jobId, nowSec)
end

function RoomDirectory.releaseRoomHost(self: DirectoryState, roomId: string): boolean
	self._mapBackend.removeAsync(roomId)
	return self._hostLocker:release(hostLockKey(roomId), self._jobId)
end

function RoomDirectory.getRoomHostOwner(self: DirectoryState, roomId: string, nowSec: number): string?
	return self._hostLocker:getLockOwner(hostLockKey(roomId), nowSec)
end

function RoomDirectory.publishRoom(self: DirectoryState, record: DirectoryRoomRecord, nowSec: number): boolean
	local copy: DirectoryRoomRecord = {
		roomId = record.roomId,
		name = record.name,
		ownerUserId = record.ownerUserId,
		ownerName = record.ownerName,
		roomType = record.roomType,
		modelId = record.modelId,
		accessMode = record.accessMode,
		occupantCount = record.occupantCount,
		maxUsers = record.maxUsers,
		hostJobId = self._jobId,
		accessCode = record.accessCode,
		updatedAt = nowSec,
	}
	local ok = self._mapBackend.setAsync(record.roomId, copy, self._entryTtlSec)
	if ok then
		-- Keep local cache fresh
		self._lastFetchAt = -math.huge
	end
	return ok
end

function RoomDirectory.unpublishRoom(self: DirectoryState, roomId: string): boolean
	self._lastFetchAt = -math.huge
	return self._mapBackend.removeAsync(roomId)
end

function RoomDirectory.listRooms(
	self: DirectoryState,
	nowSec: number,
	forceRefresh: boolean?
): { DirectoryRoomRecord }
	if forceRefresh == true or (nowSec - self._lastFetchAt) >= self._cacheTtlSec then
		local ok, raw = self._mapBackend.listAsync()
		if ok and type(raw) == "table" then
			local fresh: { DirectoryRoomRecord } = {}
			for _, rec in raw do
				if (nowSec - (rec.updatedAt or 0)) < self._entryTtlSec then
					table.insert(fresh, rec)
				end
			end
			table.sort(fresh, function(a: DirectoryRoomRecord, b: DirectoryRoomRecord): boolean
				if a.occupantCount ~= b.occupantCount then
					return a.occupantCount > b.occupantCount
				end
				return a.roomId < b.roomId
			end)
			self._cachedList = fresh
			self._lastFetchAt = nowSec
		end
	end
	return self._cachedList
end

function RoomDirectory.findRoom(self: DirectoryState, roomId: string, nowSec: number): DirectoryRoomRecord?
	local list = RoomDirectory.listRooms(self, nowSec, false)
	for _, rec in list do
		if rec.roomId == roomId then
			return rec
		end
	end
	return nil
end

return RoomDirectory
