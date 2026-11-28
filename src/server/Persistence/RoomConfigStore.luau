--!strict
--[[
	RoomConfigStore.luau
	Persistent room configuration serialization & storage adapter (Milestone 3).
	Serializes a Guest Room's wallpaper, floor pattern, and placed furniture layout
	into a compact JSON-safe schema suitable for Roblox DataStoreService (with automatic
	in-memory fallback for headless tests and Studio environments without API access).
]]

export type SavedFurniRecord = {
	itemId: string,
	defId: string,
	ownerUserId: number,
	ownerName: string,
	x: number,
	y: number,
	z: number,
	dir: number,
	state: number,
}

export type SavedRoomConfig = {
	schemaVersion: number,
	roomId: string,
	wallId: string,
	floorId: string,
	furni: { SavedFurniRecord },
}

export type StorageBackend = {
	save: (key: string, payload: SavedRoomConfig) -> boolean,
	load: (key: string) -> SavedRoomConfig?,
}

export type RoomConfigStoreInstance = {
	saveRoom: (self: RoomConfigStoreInstance, config: SavedRoomConfig) -> boolean,
	loadRoom: (self: RoomConfigStoreInstance, roomId: string) -> SavedRoomConfig?,
	serializeFurniMap: (self: RoomConfigStoreInstance, furniMap: { [string]: any }) -> { SavedFurniRecord },
}

type StoreState = {
	_backend: StorageBackend?,
	_cache: { [string]: SavedRoomConfig },
}

local RoomConfigStore = {}
RoomConfigStore.__index = RoomConfigStore

local SCHEMA_VERSION = 1

local function cloneConfig(cfg: SavedRoomConfig): SavedRoomConfig
	local furniCopy: { SavedFurniRecord } = table.create(#cfg.furni) :: any
	for i, rec in cfg.furni do
		furniCopy[i] = {
			itemId = rec.itemId,
			defId = rec.defId,
			ownerUserId = rec.ownerUserId,
			ownerName = rec.ownerName,
			x = rec.x,
			y = rec.y,
			z = rec.z,
			dir = rec.dir,
			state = rec.state,
		}
	end
	return {
		schemaVersion = cfg.schemaVersion,
		roomId = cfg.roomId,
		wallId = cfg.wallId,
		floorId = cfg.floorId,
		furni = furniCopy,
	}
end

function RoomConfigStore.new(backend: StorageBackend?): RoomConfigStoreInstance
	local self: StoreState = {
		_backend = backend,
		_cache = {},
	}
	setmetatable(self :: any, RoomConfigStore)
	return (self :: any) :: RoomConfigStoreInstance
end

function RoomConfigStore.serializeFurniMap(_self: StoreState, furniMap: { [string]: any }): { SavedFurniRecord }
	local out: { SavedFurniRecord } = {}
	for _, f in furniMap do
		table.insert(out, {
			itemId = f.itemId,
			defId = f.defId,
			ownerUserId = f.ownerUserId,
			ownerName = f.ownerName,
			x = f.x,
			y = f.y,
			z = f.z,
			dir = f.dir,
			state = f.state,
		})
	end
	table.sort(out, function(a: SavedFurniRecord, b: SavedFurniRecord): boolean
		return a.itemId < b.itemId
	end)
	return out
end

function RoomConfigStore.saveRoom(self: StoreState, config: SavedRoomConfig): boolean
	local copy = cloneConfig(config)
	copy.schemaVersion = SCHEMA_VERSION
	self._cache[config.roomId] = copy
	if self._backend ~= nil then
		local ok, saved = pcall(self._backend.save, "room_cfg_" .. config.roomId, copy)
		if not ok then
			return false
		end
		return saved == true
	end
	return true
end

function RoomConfigStore.loadRoom(self: StoreState, roomId: string): SavedRoomConfig?
	local cached = self._cache[roomId]
	if cached ~= nil then
		return cloneConfig(cached)
	end
	if self._backend ~= nil then
		local ok, loaded = pcall(self._backend.load, "room_cfg_" .. roomId)
		if ok and loaded ~= nil and type(loaded) == "table" and type(loaded.furni) == "table" then
			self._cache[roomId] = cloneConfig(loaded)
			return cloneConfig(loaded)
		end
	end
	return nil
end

return RoomConfigStore
