--!strict
--[[
	RoomManager.luau
	Server-side coordinator managing public & private RoomState instances,
	player sessions (look, motto, badges), room creation, Navigator directory,
	rate-limited social actions, and room-channel membership hooks.
]]

local Validator = require("../Security/Validator")
local RateLimiter = require("../Security/RateLimiter")
local RoomState = require("./RoomState")

export type Transport = {
	sendToUser: (userId: number, eventName: string, payload: any) -> (),
	broadcastToUsers: (userIds: { number }, eventName: string, payload: any) -> (),
}

export type ManagerHooks = {
	onPlayerRoomChanged: ((userId: number, oldRoomId: string?, newRoomId: string?) -> ())?,
	filterPersistentText: ((rawText: string, fromUserId: number) -> string)?,
}

export type ManagerDeps = {
	Constants: any,
	RoomModels: any,
	IsoCoord: any,
	HeightmapParser: any,
	OccupancyGrid: any,
	Pathfinder: any,
	FigureCodec: any,
	AvatarAnimator: any,
	BadgeCatalog: any,
	PacketSchemas: any,
}

type PlayerSession = {
	userId: number,
	name: string,
	figure: string,
	gender: "M" | "F",
	motto: string,
	badgeCode: string,
	badgeVisible: boolean,
	ownedBadges: { string },
	roomId: string?,
}

type RoomManagerState = {
	_deps: ManagerDeps,
	_transport: Transport,
	_hooks: ManagerHooks,
	_rateLimiter: RateLimiter.RateLimiterInstance,
	_rooms: { [string]: RoomState.RoomStateInstance },
	_roomOrder: { string },
	_players: { [number]: PlayerSession },
	_defaultRoomId: string,
	_nextPrivateRoomSeq: number,
}

export type RoomManagerInstance = {
	createRoomFromModel: (
		self: RoomManagerInstance,
		roomId: string,
		name: string,
		description: string,
		ownerUserId: number,
		ownerName: string,
		modelId: string,
		maxUsers: number?
	) -> RoomState.RoomStateInstance?,
	getRoom: (self: RoomManagerInstance, roomId: string) -> RoomState.RoomStateInstance?,
	getPlayerRoomId: (self: RoomManagerInstance, userId: number) -> string?,
	getRoomSummaries: (self: RoomManagerInstance) -> { any },
	onPlayerAdded: (self: RoomManagerInstance, userId: number, name: string) -> (),
	onPlayerRemoving: (self: RoomManagerInstance, userId: number) -> (),
	joinRoom: (self: RoomManagerInstance, userId: number, roomId: string) -> boolean,
	leaveRoom: (self: RoomManagerInstance, userId: number) -> boolean,
	handleWalkRequest: (self: RoomManagerInstance, userId: number, x: any, y: any, nowSec: number) -> boolean,
	handleSwitchRoomRequest: (self: RoomManagerInstance, userId: number, roomId: any, nowSec: number) -> boolean,
	handleLeaveRoomRequest: (self: RoomManagerInstance, userId: number) -> boolean,
	handleNavigatorListRequest: (self: RoomManagerInstance, userId: number, nowSec: number) -> boolean,
	handleCreateRoomRequest: (
		self: RoomManagerInstance,
		userId: number,
		name: any,
		description: any,
		modelId: any,
		maxUsers: any,
		nowSec: number
	) -> (boolean, string?),
	handleUpdateLookRequest: (self: RoomManagerInstance, userId: number, figure: any, gender: any, nowSec: number) -> boolean,
	handleUpdateMottoRequest: (self: RoomManagerInstance, userId: number, rawMotto: any, nowSec: number) -> boolean,
	handleSetBadgeRequest: (self: RoomManagerInstance, userId: number, badgeCode: any, visible: any, nowSec: number) -> boolean,
	handleAvatarActionRequest: (self: RoomManagerInstance, userId: number, actionType: any, param: any, nowSec: number) -> boolean,
	handleLookAtRequest: (self: RoomManagerInstance, userId: number, x: any, y: any, nowSec: number) -> boolean,
	handleSnapshotRequest: (self: RoomManagerInstance, userId: number) -> boolean,
	triggerAvatarSpeak: (self: RoomManagerInstance, userId: number, gesture: string, triggerWave: boolean) -> (),
	tick: (self: RoomManagerInstance, nowSec: number) -> (),
}

local RoomManager = {}
RoomManager.__index = RoomManager

local function getRoomUserIds(self: RoomManagerState, roomId: string, excludeUserId: number?): { number }
	local list: { number } = {}
	for userId, session in self._players do
		if session.roomId == roomId and userId ~= excludeUserId then
			table.insert(list, userId)
		end
	end
	return list
end

function RoomManager.new(
	deps: ManagerDeps,
	transport: Transport,
	hooks: ManagerHooks?
): RoomManagerInstance
	local limiter = RateLimiter.new({
		walk = { capacity = 6, refillPerSec = 4 },
		switch_room = { capacity = 3, refillPerSec = 1 },
		navigator = { capacity = 4, refillPerSec = 1 },
		create_room = { capacity = 2, refillPerSec = 0.25 },
		update_look = { capacity = 4, refillPerSec = 1 },
		update_motto = { capacity = 3, refillPerSec = 0.5 },
		set_badge = { capacity = 4, refillPerSec = 1 },
		action = { capacity = 6, refillPerSec = 3 },
		look_at = { capacity = 8, refillPerSec = 5 },
	})

	local self: RoomManagerState = {
		_deps = deps,
		_transport = transport,
		_hooks = hooks or {},
		_rateLimiter = limiter,
		_rooms = {},
		_roomOrder = {},
		_players = {},
		_defaultRoomId = "pub_welcome_lounge",
		_nextPrivateRoomSeq = 1,
	}
	setmetatable(self :: any, RoomManager)

	-- Classic Public Spaces (2005-2006)
	RoomManager.createRoomFromModel(
		self,
		"pub_welcome_lounge",
		"Welcome Lounge",
		"Check in, meet fellow Habbos, and explore the classic 2005 hotel!",
		0,
		"Hotel Staff",
		"public_welcome_lounge",
		50
	)
	RoomManager.createRoomFromModel(
		self,
		"pub_cafe_ole",
		"Cafe Ole",
		"Relax with a pixelated espresso on the stepped cafe terrace.",
		0,
		"Hotel Staff",
		"public_cafe",
		35
	)
	RoomManager.createRoomFromModel(
		self,
		"pub_sun_terrace",
		"Sun Terrace",
		"Multi-tier rooftop hangout overlooking the hotel skyline.",
		0,
		"Hotel Staff",
		"public_terrace",
		35
	)

	-- Classic Starter Guest Rooms (preserving M1 room IDs for backward compatibility)
	RoomManager.createRoomFromModel(
		self,
		"test_model_a",
		"Classic Starter (Model A)",
		"Iconic 2005 starter guest room layout.",
		0,
		"Frank",
		"model_a",
		25
	)
	RoomManager.createRoomFromModel(
		self,
		"test_model_b",
		"Compact Lounge (Model B)",
		"Cozy 6x6 private hangout.",
		0,
		"Frank",
		"model_b",
		25
	)
	RoomManager.createRoomFromModel(
		self,
		"test_model_c",
		"Corner Room (Model C)",
		"Classic L-shaped private suite.",
		0,
		"Frank",
		"model_c",
		25
	)
	RoomManager.createRoomFromModel(
		self,
		"test_model_d",
		"Split-Level Stairs (Model D)",
		"Elevated entry landing with classic stairs.",
		0,
		"Frank",
		"model_d",
		25
	)

	return (self :: any) :: RoomManagerInstance
end

function RoomManager.createRoomFromModel(
	self: RoomManagerState,
	roomId: string,
	name: string,
	description: string,
	ownerUserId: number,
	ownerName: string,
	modelId: string,
	maxUsers: number?
): RoomState.RoomStateInstance?
	local model = self._deps.RoomModels.get(modelId)
	if model == nil then
		return nil
	end

	local remotes = self._deps.PacketSchemas.RemoteNames
	local room = RoomState.new(
		{
			Constants = self._deps.Constants,
			IsoCoord = self._deps.IsoCoord,
			HeightmapParser = self._deps.HeightmapParser,
			OccupancyGrid = self._deps.OccupancyGrid,
			Pathfinder = self._deps.Pathfinder,
			AvatarAnimator = self._deps.AvatarAnimator,
		},
		{
			roomId = roomId,
			name = name,
			description = description,
			ownerUserId = ownerUserId,
			ownerName = ownerName,
			roomType = model.roomType,
			modelId = model.id,
			doorX = model.doorX,
			doorY = model.doorY,
			doorZ = model.doorZ,
			doorDir = model.doorDir,
			floorId = model.defaultFloorId,
			wallId = model.defaultWallId,
			heightmapRaw = model.heightmap,
			maxUsers = maxUsers or self._deps.Constants.DEFAULT_ROOM_MAX_USERS,
		},
		{
			onAvatarStep = function(rId: string, packet: any)
				local recipients = getRoomUserIds(self, rId, nil)
				if #recipients > 0 then
					self._transport.broadcastToUsers(recipients, remotes.AvatarStep, packet)
				end
			end,
			onAvatarStop = function(rId: string, packet: any)
				local recipients = getRoomUserIds(self, rId, nil)
				if #recipients > 0 then
					self._transport.broadcastToUsers(recipients, remotes.AvatarStop, packet)
				end
			end,
			onAvatarUpdated = function(rId: string, packet: any)
				local recipients = getRoomUserIds(self, rId, nil)
				if #recipients > 0 then
					self._transport.broadcastToUsers(recipients, remotes.AvatarUpdated, packet)
				end
			end,
		}
	)

	if self._rooms[roomId] == nil then
		table.insert(self._roomOrder, roomId)
	end
	self._rooms[roomId] = room
	return room
end

function RoomManager.getRoom(self: RoomManagerState, roomId: string): RoomState.RoomStateInstance?
	return self._rooms[roomId]
end

function RoomManager.getPlayerRoomId(self: RoomManagerState, userId: number): string?
	local session = self._players[userId]
	return if session ~= nil then session.roomId else nil
end

function RoomManager.getRoomSummaries(self: RoomManagerState): { any }
	local summaries: { any } = table.create(#self._roomOrder) :: any
	for i, roomId in self._roomOrder do
		local r = self._rooms[roomId]
		summaries[i] = {
			roomId = r.roomId,
			name = r.name,
			description = r.description,
			ownerUserId = r.ownerUserId,
			ownerName = r.ownerName,
			roomType = r.roomType,
			modelId = r.modelId,
			occupantCount = r.occupantCount,
			maxUsers = r.maxUsers,
		}
	end
	return summaries
end

local function detachFromCurrentRoom(self: RoomManagerState, session: PlayerSession): string?
	local currentId = session.roomId
	if currentId == nil then
		return nil
	end
	local room = self._rooms[currentId]
	session.roomId = nil
	if room ~= nil then
		room:removeAvatar(session.userId)
		local others = getRoomUserIds(self, currentId, session.userId)
		if #others > 0 then
			self._transport.broadcastToUsers(others, self._deps.PacketSchemas.RemoteNames.AvatarLeft, {
				userId = session.userId,
			})
		end
	end
	return currentId
end

function RoomManager.joinRoom(self: RoomManagerState, userId: number, roomId: string): boolean
	local session = self._players[userId]
	local targetRoom = self._rooms[roomId]
	if session == nil or targetRoom == nil then
		return false
	end

	if session.roomId == roomId then
		self._transport.sendToUser(
			userId,
			self._deps.PacketSchemas.RemoteNames.RoomSnapshot,
			targetRoom:buildRoomSnapshot(RoomManager.getRoomSummaries(self))
		)
		return true
	end

	local oldRoomId = detachFromCurrentRoom(self, session)

	local ok, avatarSnap = targetRoom:addAvatar({
		userId = session.userId,
		name = session.name,
		figure = session.figure,
		gender = session.gender,
		motto = session.motto,
		badgeCode = session.badgeCode,
		badgeVisible = session.badgeVisible,
		ownedBadges = session.ownedBadges,
	})
	if not ok then
		if self._hooks.onPlayerRoomChanged ~= nil then
			self._hooks.onPlayerRoomChanged(userId, oldRoomId, nil)
		end
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.SystemError, {
			code = "ROOM_FULL",
			message = "Room is full.",
		})
		return false
	end

	session.roomId = roomId
	if self._hooks.onPlayerRoomChanged ~= nil then
		self._hooks.onPlayerRoomChanged(userId, oldRoomId, roomId)
	end

	self._transport.sendToUser(
		userId,
		self._deps.PacketSchemas.RemoteNames.RoomSnapshot,
		targetRoom:buildRoomSnapshot(RoomManager.getRoomSummaries(self))
	)

	local others = getRoomUserIds(self, roomId, userId)
	if #others > 0 then
		self._transport.broadcastToUsers(others, self._deps.PacketSchemas.RemoteNames.AvatarJoined, avatarSnap)
	end

	return true
end

function RoomManager.leaveRoom(self: RoomManagerState, userId: number): boolean
	local session = self._players[userId]
	if session == nil then
		return false
	end
	local oldRoomId = detachFromCurrentRoom(self, session)
	if self._hooks.onPlayerRoomChanged ~= nil then
		self._hooks.onPlayerRoomChanged(userId, oldRoomId, nil)
	end
	self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.LeftRoom, {
		availableRooms = RoomManager.getRoomSummaries(self),
	})
	return true
end

function RoomManager.onPlayerAdded(self: RoomManagerState, userId: number, name: string)
	local figure, gender = self._deps.FigureCodec.defaultForUserId(userId)
	local starterBadges = self._deps.BadgeCatalog.DefaultStarterBadges
	local owned: { string } = {}
	for i = 1, #starterBadges do
		owned[i] = starterBadges[i]
	end
	self._players[userId] = {
		userId = userId,
		name = name,
		figure = figure,
		gender = gender,
		motto = "Checking into Hablox '05!",
		badgeCode = "NEW",
		badgeVisible = true,
		ownedBadges = owned,
		roomId = nil,
	}
	RoomManager.joinRoom(self, userId, self._defaultRoomId)
end

function RoomManager.onPlayerRemoving(self: RoomManagerState, userId: number)
	local session = self._players[userId]
	if session ~= nil then
		local oldRoomId = detachFromCurrentRoom(self, session)
		if self._hooks.onPlayerRoomChanged ~= nil then
			self._hooks.onPlayerRoomChanged(userId, oldRoomId, nil)
		end
		self._players[userId] = nil
	end
	self._rateLimiter:clearUser(userId)
end

function RoomManager.handleWalkRequest(
	self: RoomManagerState,
	userId: number,
	x: any,
	y: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "walk", nowSec, 1) then
		return false
	end
	local session = self._players[userId]
	if session == nil or session.roomId == nil then
		return false
	end
	local room = self._rooms[session.roomId]
	if room == nil then
		return false
	end

	local valid, gx, gy = Validator.validateWalkRequest(x, y, room.heightmap.width, room.heightmap.height)
	if not valid or gx == nil or gy == nil then
		return false
	end

	return room:requestWalk(userId, gx, gy, nowSec)
end

function RoomManager.handleSwitchRoomRequest(
	self: RoomManagerState,
	userId: number,
	roomId: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "switch_room", nowSec, 1) then
		return false
	end
	local valid, cleanId = Validator.validateRoomId(roomId)
	if not valid or cleanId == nil then
		return false
	end
	return RoomManager.joinRoom(self, userId, cleanId)
end

function RoomManager.handleLeaveRoomRequest(self: RoomManagerState, userId: number): boolean
	return RoomManager.leaveRoom(self, userId)
end

function RoomManager.handleNavigatorListRequest(self: RoomManagerState, userId: number, nowSec: number): boolean
	if not self._rateLimiter:consume(userId, "navigator", nowSec, 1) then
		return false
	end
	if self._players[userId] == nil then
		return false
	end
	self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.NavigatorList, {
		rooms = RoomManager.getRoomSummaries(self),
	})
	return true
end

function RoomManager.handleCreateRoomRequest(
	self: RoomManagerState,
	userId: number,
	name: any,
	description: any,
	modelId: any,
	maxUsers: any,
	nowSec: number
): (boolean, string?)
	if not self._rateLimiter:consume(userId, "create_room", nowSec, 1) then
		return false, nil
	end
	local session = self._players[userId]
	if session == nil then
		return false, nil
	end

	local ok, cleanName, cleanDesc, cleanModel, cap =
		Validator.validateCreateRoom(name, description, modelId, maxUsers)
	if not ok or cleanName == nil or cleanDesc == nil or cleanModel == nil or cap == nil then
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.SystemError, {
			code = "INVALID_ROOM_CONFIG",
			message = "Invalid room name, layout, or capacity.",
		})
		return false, nil
	end

	if not self._deps.RoomModels.isGuestModel(cleanModel) then
		return false, nil
	end

	-- Apply Roblox TextService filtering for persistent non-chat UGC
	local finalName = cleanName
	local finalDesc = cleanDesc
	if self._hooks.filterPersistentText ~= nil then
		finalName = self._hooks.filterPersistentText(cleanName, userId)
		if finalDesc ~= "" then
			finalDesc = self._hooks.filterPersistentText(cleanDesc, userId)
		end
	end

	local newRoomId = string.format("guest_%d_%d", math.abs(userId), self._nextPrivateRoomSeq)
	self._nextPrivateRoomSeq += 1

	local created = RoomManager.createRoomFromModel(
		self,
		newRoomId,
		finalName,
		finalDesc,
		userId,
		session.name,
		cleanModel,
		cap
	)
	if created == nil then
		return false, nil
	end

	RoomManager.joinRoom(self, userId, newRoomId)
	return true, newRoomId
end

function RoomManager.handleUpdateLookRequest(
	self: RoomManagerState,
	userId: number,
	figure: any,
	gender: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "update_look", nowSec, 1) then
		return false
	end
	local session = self._players[userId]
	if session == nil then
		return false
	end
	local ok, cleanFig, cleanGender = Validator.validateLookUpdate(figure, gender)
	if not ok or cleanFig == nil or cleanGender == nil then
		return false
	end
	session.figure = cleanFig
	session.gender = cleanGender

	if session.roomId ~= nil then
		local room = self._rooms[session.roomId]
		if room ~= nil then
			room:updateAvatarLook(userId, cleanFig, cleanGender)
		end
	end
	return true
end

function RoomManager.handleUpdateMottoRequest(
	self: RoomManagerState,
	userId: number,
	rawMotto: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "update_motto", nowSec, 1) then
		return false
	end
	local session = self._players[userId]
	if session == nil then
		return false
	end
	local ok, cleanMotto = Validator.validateMotto(rawMotto)
	if not ok or cleanMotto == nil then
		return false
	end

	local filtered = cleanMotto
	if filtered ~= "" and self._hooks.filterPersistentText ~= nil then
		filtered = self._hooks.filterPersistentText(filtered, userId)
	end
	session.motto = filtered

	if session.roomId ~= nil then
		local room = self._rooms[session.roomId]
		if room ~= nil then
			room:updateAvatarMotto(userId, filtered)
		end
	end
	return true
end

function RoomManager.handleSetBadgeRequest(
	self: RoomManagerState,
	userId: number,
	badgeCode: any,
	visible: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "set_badge", nowSec, 1) then
		return false
	end
	local session = self._players[userId]
	if session == nil then
		return false
	end
	local ok, cleanCode, cleanVis = Validator.validateBadgeSelection(badgeCode, visible)
	if not ok or cleanCode == nil or cleanVis == nil then
		return false
	end

	local owns = false
	for _, code in session.ownedBadges do
		if code == cleanCode then
			owns = true
			break
		end
	end
	if not owns then
		return false
	end

	session.badgeCode = cleanCode
	session.badgeVisible = cleanVis

	if session.roomId ~= nil then
		local room = self._rooms[session.roomId]
		if room ~= nil then
			room:setAvatarBadge(userId, cleanCode, cleanVis)
		end
	end
	return true
end

function RoomManager.handleAvatarActionRequest(
	self: RoomManagerState,
	userId: number,
	actionType: any,
	param: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "action", nowSec, 1) then
		return false
	end
	local session = self._players[userId]
	if session == nil or session.roomId == nil then
		return false
	end
	local room = self._rooms[session.roomId]
	if room == nil then
		return false
	end
	local ok, cleanAction, cleanParam = Validator.validateAvatarAction(actionType, param)
	if not ok or cleanAction == nil then
		return false
	end
	return room:triggerAvatarAction(userId, cleanAction, cleanParam)
end

function RoomManager.handleLookAtRequest(
	self: RoomManagerState,
	userId: number,
	x: any,
	y: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "look_at", nowSec, 1) then
		return false
	end
	local session = self._players[userId]
	if session == nil or session.roomId == nil then
		return false
	end
	local room = self._rooms[session.roomId]
	if room == nil then
		return false
	end
	local ok, gx, gy = Validator.validateWalkRequest(x, y, room.heightmap.width, room.heightmap.height)
	if not ok or gx == nil or gy == nil then
		return false
	end
	return room:lookAtTile(userId, gx, gy)
end

function RoomManager.handleSnapshotRequest(self: RoomManagerState, userId: number): boolean
	local session = self._players[userId]
	if session == nil then
		return false
	end
	if session.roomId == nil then
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.LeftRoom, {
			availableRooms = RoomManager.getRoomSummaries(self),
		})
		return true
	end
	local room = self._rooms[session.roomId]
	if room == nil then
		return false
	end
	self._transport.sendToUser(
		userId,
		self._deps.PacketSchemas.RemoteNames.RoomSnapshot,
		room:buildRoomSnapshot(RoomManager.getRoomSummaries(self))
	)
	return true
end

function RoomManager.triggerAvatarSpeak(
	self: RoomManagerState,
	userId: number,
	gesture: string,
	triggerWave: boolean
)
	local session = self._players[userId]
	if session == nil or session.roomId == nil then
		return
	end
	local room = self._rooms[session.roomId]
	if room ~= nil then
		room:emitAvatarSpeak(userId, gesture, triggerWave)
	end
end

function RoomManager.tick(self: RoomManagerState, nowSec: number)
	for _, roomId in self._roomOrder do
		self._rooms[roomId]:stepSimulation(nowSec)
	end
end

return RoomManager
