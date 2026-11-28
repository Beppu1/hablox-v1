--!strict
--[[
	RoomPermissions.luau
	Classic 2005-2006 Habbo Guest Room access control, Rights list, Doorbell queue, Kick & Ban (Milestone 4).
	- Access modes: "open", "doorbell" (visitor rings -> owner accepts/denies), "password"
	- Rights list: owner grants/revokes building/move/toggle rights to trusted friends
	- Moderation: owner (or rights holder for kicks) can kick or room-ban disruptive visitors
]]

export type AccessMode = "open" | "doorbell" | "password"

export type SavedPermissions = {
	accessMode: AccessMode,
	password: string?,
	rightsUserIds: { number },
	bannedUserIds: { number },
}

export type RoomPermissionsInstance = {
	getAccessMode: (self: RoomPermissionsInstance) -> AccessMode,
	setAccessMode: (self: RoomPermissionsInstance, mode: AccessMode, password: string?) -> (),
	hasRights: (self: RoomPermissionsInstance, userId: number) -> boolean,
	grantRights: (self: RoomPermissionsInstance, targetUserId: number) -> boolean,
	revokeRights: (self: RoomPermissionsInstance, targetUserId: number) -> boolean,
	getRightsList: (self: RoomPermissionsInstance) -> { number },
	isBanned: (self: RoomPermissionsInstance, userId: number) -> boolean,
	banUser: (self: RoomPermissionsInstance, targetUserId: number) -> boolean,
	unbanUser: (self: RoomPermissionsInstance, targetUserId: number) -> boolean,
	checkEntry: (
		self: RoomPermissionsInstance,
		userId: number,
		passwordAttempt: string?
	) -> ("ALLOW" | "NEED_DOORBELL" | "BAD_PASSWORD" | "BANNED"),
	ringDoorbell: (self: RoomPermissionsInstance, userId: number, name: string) -> boolean,
	approveDoorbell: (self: RoomPermissionsInstance, userId: number) -> boolean,
	denyDoorbell: (self: RoomPermissionsInstance, userId: number) -> boolean,
	consumeDoorbellPass: (self: RoomPermissionsInstance, userId: number) -> boolean,
	exportState: (self: RoomPermissionsInstance) -> SavedPermissions,
	loadState: (self: RoomPermissionsInstance, saved: SavedPermissions) -> (),
}

type PermState = {
	_ownerUserId: number,
	_roomType: "public" | "private",
	_accessMode: AccessMode,
	_password: string?,
	_rights: { [number]: boolean },
	_banned: { [number]: boolean },
	_pendingDoorbell: { [number]: string },
	_approvedDoorbell: { [number]: boolean },
}

local RoomPermissions = {}
RoomPermissions.__index = RoomPermissions

local MAX_RIGHTS_HOLDERS = 50

function RoomPermissions.new(ownerUserId: number, roomType: "public" | "private"): RoomPermissionsInstance
	local self: PermState = {
		_ownerUserId = ownerUserId,
		_roomType = roomType,
		_accessMode = "open",
		_password = nil,
		_rights = {},
		_banned = {},
		_pendingDoorbell = {},
		_approvedDoorbell = {},
	}
	setmetatable(self :: any, RoomPermissions)
	return (self :: any) :: RoomPermissionsInstance
end

function RoomPermissions.getAccessMode(self: PermState): AccessMode
	return self._accessMode
end

function RoomPermissions.setAccessMode(self: PermState, mode: AccessMode, password: string?)
	if self._roomType == "public" then
		return
	end
	self._accessMode = mode
	self._password = if mode == "password" then password else nil
	if mode ~= "doorbell" then
		table.clear(self._pendingDoorbell)
		table.clear(self._approvedDoorbell)
	end
end

function RoomPermissions.hasRights(self: PermState, userId: number): boolean
	if self._roomType == "public" then
		return false
	end
	if self._ownerUserId == 0 or self._ownerUserId == userId then
		return true
	end
	return self._rights[userId] == true
end

function RoomPermissions.grantRights(self: PermState, targetUserId: number): boolean
	if self._roomType == "public" or targetUserId == self._ownerUserId then
		return false
	end
	if self._rights[targetUserId] then
		return true
	end
	local count = 0
	for _ in self._rights do
		count += 1
	end
	if count >= MAX_RIGHTS_HOLDERS then
		return false
	end
	self._rights[targetUserId] = true
	return true
end

function RoomPermissions.revokeRights(self: PermState, targetUserId: number): boolean
	if not self._rights[targetUserId] then
		return false
	end
	self._rights[targetUserId] = nil
	return true
end

function RoomPermissions.getRightsList(self: PermState): { number }
	local out: { number } = {}
	for uid in self._rights do
		table.insert(out, uid)
	end
	table.sort(out)
	return out
end

function RoomPermissions.isBanned(self: PermState, userId: number): boolean
	return self._banned[userId] == true
end

function RoomPermissions.banUser(self: PermState, targetUserId: number): boolean
	if self._roomType == "public" or targetUserId == self._ownerUserId then
		return false
	end
	self._banned[targetUserId] = true
	self._rights[targetUserId] = nil
	self._pendingDoorbell[targetUserId] = nil
	self._approvedDoorbell[targetUserId] = nil
	return true
end

function RoomPermissions.unbanUser(self: PermState, targetUserId: number): boolean
	if not self._banned[targetUserId] then
		return false
	end
	self._banned[targetUserId] = nil
	return true
end

function RoomPermissions.checkEntry(
	self: PermState,
	userId: number,
	passwordAttempt: string?
): ("ALLOW" | "NEED_DOORBELL" | "BAD_PASSWORD" | "BANNED")
	if self._roomType == "public" then
		return "ALLOW"
	end
	if self._ownerUserId == 0 or self._ownerUserId == userId or self._rights[userId] then
		return "ALLOW"
	end
	if self._banned[userId] then
		return "BANNED"
	end
	if self._accessMode == "open" then
		return "ALLOW"
	elseif self._accessMode == "password" then
		if self._password ~= nil and passwordAttempt == self._password then
			return "ALLOW"
		end
		return "BAD_PASSWORD"
	elseif self._accessMode == "doorbell" then
		if self._approvedDoorbell[userId] then
			return "ALLOW"
		end
		return "NEED_DOORBELL"
	end
	return "ALLOW"
end

function RoomPermissions.ringDoorbell(self: PermState, userId: number, name: string): boolean
	if self._accessMode ~= "doorbell" or self._banned[userId] then
		return false
	end
	self._pendingDoorbell[userId] = name
	return true
end

function RoomPermissions.approveDoorbell(self: PermState, userId: number): boolean
	if self._pendingDoorbell[userId] == nil then
		return false
	end
	self._pendingDoorbell[userId] = nil
	self._approvedDoorbell[userId] = true
	return true
end

function RoomPermissions.denyDoorbell(self: PermState, userId: number): boolean
	if self._pendingDoorbell[userId] == nil then
		return false
	end
	self._pendingDoorbell[userId] = nil
	self._approvedDoorbell[userId] = nil
	return true
end

function RoomPermissions.consumeDoorbellPass(self: PermState, userId: number): boolean
	if self._approvedDoorbell[userId] then
		self._approvedDoorbell[userId] = nil
		return true
	end
	return false
end

function RoomPermissions.exportState(self: PermState): SavedPermissions
	local bans: { number } = {}
	for uid in self._banned do
		table.insert(bans, uid)
	end
	table.sort(bans)
	return {
		accessMode = self._accessMode,
		password = self._password,
		rightsUserIds = RoomPermissions.getRightsList(self),
		bannedUserIds = bans,
	}
end

function RoomPermissions.loadState(self: PermState, saved: SavedPermissions)
	if self._roomType == "public" then
		return
	end
	self._accessMode = saved.accessMode or "open"
	self._password = if self._accessMode == "password" then saved.password else nil
	table.clear(self._rights)
	if type(saved.rightsUserIds) == "table" then
		for _, uid in saved.rightsUserIds do
			if type(uid) == "number" and uid ~= self._ownerUserId then
				self._rights[uid] = true
			end
		end
	end
	table.clear(self._banned)
	if type(saved.bannedUserIds) == "table" then
		for _, uid in saved.bannedUserIds do
			if type(uid) == "number" and uid ~= self._ownerUserId then
				self._banned[uid] = true
			end
		end
	end
end

return RoomPermissions
