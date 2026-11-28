--!strict
--[[
	FriendService.luau
	Classic 2005-2006 Habbo Console / Messenger social graph (mirrors V7 Messenger Handler Class.ls).
	- Mutual friendships with 100-friend cap
	- Friend requests (send, accept, decline, remove)
	- Online presence & current room resolution (for Follow-to-room!)
	- Direct Private Messages (filtered via TextService hook on Roblox)
]]

export type FriendRecord = {
	userId: number,
	name: string,
}

export type FriendHooks = {
	isPlayerOnline: (userId: number) -> boolean,
	getPlayerName: (userId: number) -> string?,
	getPlayerMotto: (userId: number) -> string?,
	getPlayerRoomInfo: (userId: number) -> (string?, string?),
	filterPrivateMessage: ((rawText: string, fromUserId: number, toUserId: number) -> string)?,
	onConsoleUpdated: (userId: number, snapshot: any) -> (),
	onPrivateMessage: (toUserId: number, packet: any) -> (),
}

type UserSocialState = {
	userId: number,
	name: string,
	friends: { [number]: string }, -- friendUserId -> cached name
	friendCount: number,
	incoming: { [number]: string }, -- requesterUserId -> cached name
}

export type FriendServiceInstance = {
	registerUser: (
		self: FriendServiceInstance,
		userId: number,
		name: string,
		savedFriends: { FriendRecord },
		savedIncoming: { FriendRecord }
	) -> (),
	unregisterUser: (self: FriendServiceInstance, userId: number) -> (),
	exportUserSocial: (self: FriendServiceInstance, userId: number) -> ({ FriendRecord }, { FriendRecord }),
	areFriends: (self: FriendServiceInstance, userA: number, userB: number) -> boolean,
	sendRequest: (self: FriendServiceInstance, fromUserId: number, targetUserId: number) -> (boolean, string?),
	respondToRequest: (
		self: FriendServiceInstance,
		userId: number,
		requesterUserId: number,
		accept: boolean
	) -> (boolean, string?),
	removeFriend: (self: FriendServiceInstance, userId: number, friendUserId: number) -> (boolean, string?),
	sendPrivateMessage: (
		self: FriendServiceInstance,
		fromUserId: number,
		toUserId: number,
		rawText: string,
		nowSec: number
	) -> (boolean, string?),
	notifyPresenceChanged: (self: FriendServiceInstance, userId: number) -> (),
	pushSnapshot: (self: FriendServiceInstance, userId: number) -> (),
	buildSnapshot: (self: FriendServiceInstance, userId: number) -> any?,
}

type ServiceState = {
	_hooks: FriendHooks,
	_users: { [number]: UserSocialState },
}

local FriendService = {}
FriendService.__index = FriendService

FriendService.MAX_FRIENDS = 100
FriendService.MAX_INCOMING_REQUESTS = 50

function FriendService.new(hooks: FriendHooks): FriendServiceInstance
	local self: ServiceState = {
		_hooks = hooks,
		_users = {},
	}
	setmetatable(self :: any, FriendService)
	return (self :: any) :: FriendServiceInstance
end

function FriendService.buildSnapshot(self: ServiceState, userId: number): any?
	local st = self._users[userId]
	if st == nil then
		return nil
	end

	local friendsOut: { any } = {}
	for fId, cachedName in st.friends do
		local online = self._hooks.isPlayerOnline(fId)
		local liveName = if online then (self._hooks.getPlayerName(fId) or cachedName) else cachedName
		local motto = if online then (self._hooks.getPlayerMotto(fId) or "") else ""
		local roomId, roomName = if online then self._hooks.getPlayerRoomInfo(fId) else nil, nil
		table.insert(friendsOut, {
			userId = fId,
			name = liveName,
			motto = motto,
			online = online,
			roomId = roomId,
			roomName = roomName,
		})
	end

	-- V7 Messenger sorting: online friends alphabetically first, then offline friends alphabetically
	table.sort(friendsOut, function(a: any, b: any): boolean
		if a.online ~= b.online then
			return a.online == true
		end
		return string.lower(a.name) < string.lower(b.name)
	end)

	local reqsOut: { any } = {}
	for reqId, reqName in st.incoming do
		table.insert(reqsOut, {
			fromUserId = reqId,
			fromName = self._hooks.getPlayerName(reqId) or reqName,
		})
	end
	table.sort(reqsOut, function(a: any, b: any): boolean
		return string.lower(a.fromName) < string.lower(b.fromName)
	end)

	return {
		friends = friendsOut,
		incomingRequests = reqsOut,
	}
end

function FriendService.pushSnapshot(self: ServiceState, userId: number)
	if not self._hooks.isPlayerOnline(userId) then
		return
	end
	local snap = FriendService.buildSnapshot(self, userId)
	if snap ~= nil then
		self._hooks.onConsoleUpdated(userId, snap)
	end
end

function FriendService.notifyPresenceChanged(self: ServiceState, userId: number)
	local st = self._users[userId]
	if st == nil then
		return
	end
	for friendId in st.friends do
		if self._hooks.isPlayerOnline(friendId) then
			FriendService.pushSnapshot(self, friendId)
		end
	end
end

function FriendService.registerUser(
	self: ServiceState,
	userId: number,
	name: string,
	savedFriends: { FriendRecord },
	savedIncoming: { FriendRecord }
)
	local friendsMap: { [number]: string } = {}
	local count = 0
	for _, f in savedFriends do
		if f.userId ~= userId and friendsMap[f.userId] == nil and count < FriendService.MAX_FRIENDS then
			friendsMap[f.userId] = f.name
			count += 1
		end
	end
	local incomingMap: { [number]: string } = {}
	for _, r in savedIncoming do
		if r.userId ~= userId and friendsMap[r.userId] == nil then
			incomingMap[r.userId] = r.name
		end
	end

	self._users[userId] = {
		userId = userId,
		name = name,
		friends = friendsMap,
		friendCount = count,
		incoming = incomingMap,
	}
	FriendService.pushSnapshot(self, userId)
	FriendService.notifyPresenceChanged(self, userId)
end

function FriendService.unregisterUser(self: ServiceState, userId: number)
	local st = self._users[userId]
	if st == nil then
		return
	end
	local friendIds: { number } = {}
	for fId in st.friends do
		table.insert(friendIds, fId)
	end
	self._users[userId] = nil
	for _, fId in friendIds do
		if self._hooks.isPlayerOnline(fId) then
			FriendService.pushSnapshot(self, fId)
		end
	end
end

function FriendService.exportUserSocial(self: ServiceState, userId: number): ({ FriendRecord }, { FriendRecord })
	local st = self._users[userId]
	if st == nil then
		return {}, {}
	end
	local fOut: { FriendRecord } = {}
	for fId, fName in st.friends do
		table.insert(fOut, { userId = fId, name = fName })
	end
	local rOut: { FriendRecord } = {}
	for rId, rName in st.incoming do
		table.insert(rOut, { userId = rId, name = rName })
	end
	return fOut, rOut
end

function FriendService.areFriends(self: ServiceState, userA: number, userB: number): boolean
	local stA = self._users[userA]
	return stA ~= nil and stA.friends[userB] ~= nil
end

function FriendService.sendRequest(
	self: ServiceState,
	fromUserId: number,
	targetUserId: number
): (boolean, string?)
	if fromUserId == targetUserId then
		return false, "CANNOT_ADD_SELF"
	end
	local fromSt = self._users[fromUserId]
	local targetSt = self._users[targetUserId]
	if fromSt == nil or targetSt == nil then
		return false, "TARGET_NOT_ONLINE"
	end
	if fromSt.friends[targetUserId] ~= nil then
		return false, "ALREADY_FRIENDS"
	end
	if fromSt.friendCount >= FriendService.MAX_FRIENDS then
		return false, "FRIEND_LIMIT_REACHED"
	end
	if targetSt.friendCount >= FriendService.MAX_FRIENDS then
		return false, "TARGET_FRIEND_LIMIT_REACHED"
	end
	-- If target already requested us, auto-accept!
	if fromSt.incoming[targetUserId] ~= nil then
		return FriendService.respondToRequest(self, fromUserId, targetUserId, true)
	end
	if targetSt.incoming[fromUserId] ~= nil then
		return false, "REQUEST_ALREADY_SENT"
	end

	local reqCount = 0
	for _ in targetSt.incoming do
		reqCount += 1
	end
	if reqCount >= FriendService.MAX_INCOMING_REQUESTS then
		return false, "TARGET_INBOX_FULL"
	end

	targetSt.incoming[fromUserId] = fromSt.name
	FriendService.pushSnapshot(self, targetUserId)
	return true, nil
end

function FriendService.respondToRequest(
	self: ServiceState,
	userId: number,
	requesterUserId: number,
	accept: boolean
): (boolean, string?)
	local userSt = self._users[userId]
	if userSt == nil then
		return false, "USER_OFFLINE"
	end
	local reqName = userSt.incoming[requesterUserId]
	if reqName == nil then
		return false, "REQUEST_NOT_FOUND"
	end
	userSt.incoming[requesterUserId] = nil

	if not accept then
		FriendService.pushSnapshot(self, userId)
		return true, nil
	end

	if userSt.friendCount >= FriendService.MAX_FRIENDS then
		FriendService.pushSnapshot(self, userId)
		return false, "FRIEND_LIMIT_REACHED"
	end

	local reqSt = self._users[requesterUserId]
	if reqSt ~= nil and reqSt.friendCount >= FriendService.MAX_FRIENDS then
		FriendService.pushSnapshot(self, userId)
		return false, "TARGET_FRIEND_LIMIT_REACHED"
	end

	userSt.friends[requesterUserId] = if reqSt ~= nil then reqSt.name else reqName
	userSt.friendCount += 1
	if reqSt ~= nil then
		reqSt.incoming[userId] = nil
		if reqSt.friends[userId] == nil then
			reqSt.friends[userId] = userSt.name
			reqSt.friendCount += 1
		end
		FriendService.pushSnapshot(self, requesterUserId)
	end
	FriendService.pushSnapshot(self, userId)
	return true, nil
end

function FriendService.removeFriend(
	self: ServiceState,
	userId: number,
	friendUserId: number
): (boolean, string?)
	local userSt = self._users[userId]
	if userSt == nil or userSt.friends[friendUserId] == nil then
		return false, "NOT_FRIENDS"
	end
	userSt.friends[friendUserId] = nil
	userSt.friendCount = math.max(0, userSt.friendCount - 1)

	local friendSt = self._users[friendUserId]
	if friendSt ~= nil and friendSt.friends[userId] ~= nil then
		friendSt.friends[userId] = nil
		friendSt.friendCount = math.max(0, friendSt.friendCount - 1)
		FriendService.pushSnapshot(self, friendUserId)
	end
	FriendService.pushSnapshot(self, userId)
	return true, nil
end

function FriendService.sendPrivateMessage(
	self: ServiceState,
	fromUserId: number,
	toUserId: number,
	rawText: string,
	nowSec: number
): (boolean, string?)
	local fromSt = self._users[fromUserId]
	if fromSt == nil then
		return false, "USER_OFFLINE"
	end
	if fromSt.friends[toUserId] == nil then
		return false, "NOT_FRIENDS"
	end
	if not self._hooks.isPlayerOnline(toUserId) then
		return false, "FRIEND_OFFLINE"
	end

	local filtered = rawText
	if self._hooks.filterPrivateMessage ~= nil then
		filtered = self._hooks.filterPrivateMessage(rawText, fromUserId, toUserId)
	end

	local packet = {
		fromUserId = fromUserId,
		fromName = fromSt.name,
		toUserId = toUserId,
		text = filtered,
		sentAt = nowSec,
	}
	self._hooks.onPrivateMessage(toUserId, packet)
	self._hooks.onPrivateMessage(fromUserId, packet)
	return true, nil
end

return FriendService
