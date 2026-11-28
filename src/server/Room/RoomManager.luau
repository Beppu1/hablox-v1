--!strict
--[[
	RoomManager.luau
	Server-side coordinator managing public & private RoomState instances,
	player sessions (look, motto, badges, Hand inventory), room creation,
	Catalogue acquisition, ownership-enforced furniture placement/move/pickup/toggle,
	floor/wall styling, persistent room configuration saving/reloading, and rate limits.
]]

local Validator = require("../Security/Validator")
local RateLimiter = require("../Security/RateLimiter")
local RoomState = require("./RoomState")
local RoomConfigStore = require("../Persistence/RoomConfigStore")

export type Transport = {
	sendToUser: (userId: number, eventName: string, payload: any) -> (),
	broadcastToUsers: (userIds: { number }, eventName: string, payload: any) -> (),
}

export type ManagerHooks = {
	onPlayerRoomChanged: ((userId: number, oldRoomId: string?, newRoomId: string?) -> ())?,
	filterPersistentText: ((rawText: string, fromUserId: number) -> string)?,
	roomConfigBackend: RoomConfigStore.StorageBackend?,
}

export type ManagerDeps = {
	Constants: any,
	RoomModels: any,
	RoomStyles: any,
	IsoCoord: any,
	HeightmapParser: any,
	OccupancyGrid: any,
	Pathfinder: any,
	FigureCodec: any,
	AvatarAnimator: any,
	BadgeCatalog: any,
	FurniCatalog: any,
	FurniPlacement: any,
	PacketSchemas: any,
}

export type HandItem = {
	itemId: string,
	defId: string,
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
	inventory: { HandItem },
	roomId: string?,
}

type RoomManagerState = {
	_deps: ManagerDeps,
	_transport: Transport,
	_hooks: ManagerHooks,
	_configStore: RoomConfigStore.RoomConfigStoreInstance,
	_rateLimiter: RateLimiter.RateLimiterInstance,
	_rooms: { [string]: RoomState.RoomStateInstance },
	_roomOrder: { string },
	_players: { [number]: PlayerSession },
	_defaultRoomId: string,
	_nextPrivateRoomSeq: number,
	_nextItemSeq: number,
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
	getPlayerInventory: (self: RoomManagerInstance, userId: number) -> { HandItem },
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
	handleInventoryRequest: (self: RoomManagerInstance, userId: number) -> boolean,
	handleCatalogAcquireRequest: (self: RoomManagerInstance, userId: number, defId: any, nowSec: number) -> (boolean, string?),
	handlePlaceFurniRequest: (
		self: RoomManagerInstance,
		userId: number,
		itemId: any,
		x: any,
		y: any,
		dir: any,
		nowSec: number
	) -> boolean,
	handleMoveFurniRequest: (
		self: RoomManagerInstance,
		userId: number,
		itemId: any,
		x: any,
		y: any,
		dir: any,
		nowSec: number
	) -> boolean,
	handlePickupFurniRequest: (self: RoomManagerInstance, userId: number, itemId: any, nowSec: number) -> boolean,
	handleToggleFurniRequest: (self: RoomManagerInstance, userId: number, itemId: any, nowSec: number) -> boolean,
	handleSetRoomStyleRequest: (
		self: RoomManagerInstance,
		userId: number,
		wallId: any,
		floorId: any,
		nowSec: number
	) -> boolean,
	triggerAvatarSpeak: (self: RoomManagerInstance, userId: number, gesture: string, triggerWave: boolean) -> (),
	tick: (self: RoomManagerInstance, nowSec: number) -> (),
}

local RoomManager = {}
RoomManager.__index = RoomManager

local MAX_INVENTORY_ITEMS = 120

local function getRoomUserIds(self: RoomManagerState, roomId: string, excludeUserId: number?): { number }
	local list: { number } = {}
	for userId, session in self._players do
		if session.roomId == roomId and userId ~= excludeUserId then
			table.insert(list, userId)
		end
	end
	return list
end

local function nextItemId(self: RoomManagerState, prefix: string): string
	local id = string.format("%s_%d", prefix, self._nextItemSeq)
	self._nextItemSeq += 1
	return id
end

local function persistRoomConfig(self: RoomManagerState, room: RoomState.RoomStateInstance)
	if room.roomType == "public" then
		return
	end
	self._configStore:saveRoom({
		schemaVersion = 1,
		roomId = room.roomId,
		wallId = room.wallId,
		floorId = room.floorId,
		furni = self._configStore:serializeFurniMap(room:getAllFurniMap()),
	})
end

local function sendInventory(self: RoomManagerState, session: PlayerSession)
	local copy: { HandItem } = table.create(#session.inventory) :: any
	for i, item in session.inventory do
		copy[i] = { itemId = item.itemId, defId = item.defId }
	end
	self._transport.sendToUser(session.userId, self._deps.PacketSchemas.RemoteNames.InventorySnapshot, {
		items = copy,
	})
end

local function seedPublicSpaceDecor(self: RoomManagerState)
	local lounge = self._rooms["pub_welcome_lounge"]
	if lounge ~= nil then
		lounge:setRoomStyle(0, "202", "101")
		-- Classic Welcome Lounge reception seating, rugs, lamps & plants
		lounge:placeFurni(nextItemId(self, "pub"), "classic_rug_red", 0, "Hotel Staff", 4, 3, 0, true)
		lounge:placeFurni(nextItemId(self, "pub"), "mode_sofa", 0, "Hotel Staff", 4, 2, 4, true)
		lounge:placeFurni(nextItemId(self, "pub"), "mode_coffee_table", 0, "Hotel Staff", 4, 4, 0, true)
		lounge:placeFurni(nextItemId(self, "pub"), "area_table", 0, "Hotel Staff", 2, 2, 0, true)
		lounge:placeFurni(nextItemId(self, "pub"), "classic_lamp", 0, "Hotel Staff", 2, 2, 0, true)
		lounge:placeFurni(nextItemId(self, "pub"), "yucca_plant", 0, "Hotel Staff", 7, 1, 0, true)
		lounge:placeFurni(nextItemId(self, "pub"), "plasto_chair_red", 0, "Hotel Staff", 6, 3, 6, true)
		lounge:placeFurni(nextItemId(self, "pub"), "plasto_chair_blue", 0, "Hotel Staff", 6, 4, 6, true)
	end

	local cafe = self._rooms["pub_cafe_ole"]
	if cafe ~= nil then
		cafe:setRoomStyle(0, "206", "104")
		cafe:placeFurni(nextItemId(self, "pub"), "plasto_round_table", 0, "Hotel Staff", 3, 2, 0, true)
		cafe:placeFurni(nextItemId(self, "pub"), "plasto_chair_red", 0, "Hotel Staff", 2, 2, 2, true)
		cafe:placeFurni(nextItemId(self, "pub"), "plasto_chair_blue", 0, "Hotel Staff", 4, 2, 6, true)
		cafe:placeFurni(nextItemId(self, "pub"), "area_sofa", 0, "Hotel Staff", 5, 4, 4, true)
		cafe:placeFurni(nextItemId(self, "pub"), "yucca_plant", 0, "Hotel Staff", 1, 1, 0, true)
	end
end

function RoomManager.new(
	deps: ManagerDeps,
	transport: Transport,
	hooks: ManagerHooks?
): RoomManagerInstance
	local resolvedHooks: ManagerHooks = hooks or ({} :: ManagerHooks)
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
		furni = { capacity = 10, refillPerSec = 5 },
		catalog = { capacity = 8, refillPerSec = 3 },
	})

	local self: RoomManagerState = {
		_deps = deps,
		_transport = transport,
		_hooks = resolvedHooks,
		_configStore = RoomConfigStore.new(resolvedHooks.roomConfigBackend),
		_rateLimiter = limiter,
		_rooms = {},
		_roomOrder = {},
		_players = {},
		_defaultRoomId = "pub_welcome_lounge",
		_nextPrivateRoomSeq = 1,
		_nextItemSeq = 1000,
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

	-- Classic Starter Guest Rooms (open sandbox rooms for building + M1 compatibility)
	RoomManager.createRoomFromModel(
		self,
		"test_model_a",
		"Classic Starter (Model A)",
		"Iconic 2005 starter guest room — open for building & stacking!",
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

	seedPublicSpaceDecor(self)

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
			FurniCatalog = self._deps.FurniCatalog,
			FurniPlacement = self._deps.FurniPlacement,
			RoomStyles = self._deps.RoomStyles,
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
			onFurniPlaced = function(rId: string, packet: any)
				local recipients = getRoomUserIds(self, rId, nil)
				if #recipients > 0 then
					self._transport.broadcastToUsers(recipients, remotes.FurniPlaced, packet)
				end
			end,
			onFurniUpdated = function(rId: string, packet: any)
				local recipients = getRoomUserIds(self, rId, nil)
				if #recipients > 0 then
					self._transport.broadcastToUsers(recipients, remotes.FurniUpdated, packet)
				end
			end,
			onFurniRemoved = function(rId: string, packet: any)
				local recipients = getRoomUserIds(self, rId, nil)
				if #recipients > 0 then
					self._transport.broadcastToUsers(recipients, remotes.FurniRemoved, packet)
				end
			end,
			onRoomStyleUpdated = function(rId: string, packet: any)
				local recipients = getRoomUserIds(self, rId, nil)
				if #recipients > 0 then
					self._transport.broadcastToUsers(recipients, remotes.RoomStyleUpdated, packet)
				end
			end,
		}
	)

	-- Restore persisted room layout/styles if available for guest rooms
	if model.roomType == "private" then
		local saved = self._configStore:loadRoom(roomId)
		if saved ~= nil then
			room:loadSavedLayout(saved.wallId, saved.floorId, saved.furni)
		end
	end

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

function RoomManager.getPlayerInventory(self: RoomManagerState, userId: number): { HandItem }
	local session = self._players[userId]
	if session == nil then
		return {}
	end
	return session.inventory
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

	-- Seed starter Hand inventory so players can immediately furnish & stack in guest rooms
	local starterHand: { HandItem } = {}
	for _, defId in self._deps.FurniCatalog.StarterHandItems do
		table.insert(starterHand, {
			itemId = nextItemId(self, "item"),
			defId = defId,
		})
	end

	local session: PlayerSession = {
		userId = userId,
		name = name,
		figure = figure,
		gender = gender,
		motto = "Checking into Hablox '05!",
		badgeCode = "NEW",
		badgeVisible = true,
		ownedBadges = owned,
		inventory = starterHand,
		roomId = nil,
	}
	self._players[userId] = session
	RoomManager.joinRoom(self, userId, self._defaultRoomId)
	sendInventory(self, session)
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

	persistRoomConfig(self, created)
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
	sendInventory(self, session)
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

-- =========================================================================
-- Milestone 3: Hand Inventory, Catalogue & Room Building Handlers
-- =========================================================================

function RoomManager.handleInventoryRequest(self: RoomManagerState, userId: number): boolean
	local session = self._players[userId]
	if session == nil then
		return false
	end
	sendInventory(self, session)
	return true
end

function RoomManager.handleCatalogAcquireRequest(
	self: RoomManagerState,
	userId: number,
	defId: any,
	nowSec: number
): (boolean, string?)
	if not self._rateLimiter:consume(userId, "catalog", nowSec, 1) then
		return false, nil
	end
	local session = self._players[userId]
	if session == nil then
		return false, nil
	end
	if #session.inventory >= MAX_INVENTORY_ITEMS then
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.SystemError, {
			code = "HAND_FULL",
			message = "Your Hand is full! Place some furniture first.",
		})
		return false, nil
	end
	local ok, cleanDefId = Validator.validateDefId(defId)
	if not ok or cleanDefId == nil then
		return false, nil
	end
	if self._deps.FurniCatalog.get(cleanDefId) == nil then
		return false, nil
	end

	local newId = nextItemId(self, "item")
	table.insert(session.inventory, {
		itemId = newId,
		defId = cleanDefId,
	})
	sendInventory(self, session)
	return true, newId
end

function RoomManager.handlePlaceFurniRequest(
	self: RoomManagerState,
	userId: number,
	itemId: any,
	x: any,
	y: any,
	dir: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "furni", nowSec, 1) then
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

	local okId, cleanId = Validator.validateFurniId(itemId)
	local okCoord, gx, gy, gdir = Validator.validateFurniCoords(x, y, dir, room.heightmap.width, room.heightmap.height)
	if not okId or cleanId == nil or not okCoord or gx == nil or gy == nil or gdir == nil then
		return false
	end

	-- Verify player owns this item in their Hand
	local invIdx: number? = nil
	local handItem: HandItem? = nil
	for idx, entry in session.inventory do
		if entry.itemId == cleanId then
			invIdx = idx
			handItem = entry
			break
		end
	end
	if invIdx == nil or handItem == nil then
		return false
	end

	local okPlace, _, reason = room:placeFurni(cleanId, handItem.defId, userId, session.name, gx, gy, gdir, false)
	if not okPlace then
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.SystemError, {
			code = reason or "PLACE_FAILED",
			message = if reason == "NO_ROOM_RIGHTS"
				then "You can only place furniture in your own Guest Room!"
				else "Cannot place furniture on that tile.",
		})
		return false
	end

	table.remove(session.inventory, invIdx)
	sendInventory(self, session)
	persistRoomConfig(self, room)
	return true
end

function RoomManager.handleMoveFurniRequest(
	self: RoomManagerState,
	userId: number,
	itemId: any,
	x: any,
	y: any,
	dir: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "furni", nowSec, 1) then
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

	local okId, cleanId = Validator.validateFurniId(itemId)
	local okCoord, gx, gy, gdir = Validator.validateFurniCoords(x, y, dir, room.heightmap.width, room.heightmap.height)
	if not okId or cleanId == nil or not okCoord or gx == nil or gy == nil or gdir == nil then
		return false
	end

	local okMove, _, reason = room:moveFurni(userId, cleanId, gx, gy, gdir)
	if not okMove then
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.SystemError, {
			code = reason or "MOVE_FAILED",
			message = if reason == "NO_ROOM_RIGHTS"
				then "Only the room owner can move furniture here."
				else "Cannot move furniture to that tile.",
		})
		return false
	end

	persistRoomConfig(self, room)
	return true
end

function RoomManager.handlePickupFurniRequest(
	self: RoomManagerState,
	userId: number,
	itemId: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "furni", nowSec, 1) then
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

	local okId, cleanId = Validator.validateFurniId(itemId)
	if not okId or cleanId == nil then
		return false
	end

	local okPick, removed, reason = room:pickupFurni(userId, cleanId)
	if not okPick or removed == nil then
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.SystemError, {
			code = reason or "PICKUP_FAILED",
			message = "Only the room owner can pick up furniture here.",
		})
		return false
	end

	-- Return item to its original owner's Hand (or actor if sandbox item owned by 0)
	local targetOwnerId = if removed.ownerUserId ~= 0 then removed.ownerUserId else userId
	local targetSession = self._players[targetOwnerId]
	if targetSession ~= nil and #targetSession.inventory < MAX_INVENTORY_ITEMS then
		table.insert(targetSession.inventory, {
			itemId = removed.itemId,
			defId = removed.defId,
		})
		sendInventory(self, targetSession)
	end

	persistRoomConfig(self, room)
	return true
end

function RoomManager.handleToggleFurniRequest(
	self: RoomManagerState,
	userId: number,
	itemId: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "furni", nowSec, 1) then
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
	local okId, cleanId = Validator.validateFurniId(itemId)
	if not okId or cleanId == nil then
		return false
	end
	local okToggle = room:toggleFurniState(userId, cleanId)
	if okToggle then
		persistRoomConfig(self, room)
	end
	return okToggle
end

function RoomManager.handleSetRoomStyleRequest(
	self: RoomManagerState,
	userId: number,
	wallId: any,
	floorId: any,
	nowSec: number
): boolean
	if not self._rateLimiter:consume(userId, "furni", nowSec, 1) then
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

	local cleanWall: string? = nil
	local cleanFloor: string? = nil
	if wallId ~= nil then
		local okW, w = Validator.validateStyleId(wallId)
		if not okW then
			return false
		end
		cleanWall = w
	end
	if floorId ~= nil then
		local okF, f = Validator.validateStyleId(floorId)
		if not okF then
			return false
		end
		cleanFloor = f
	end
	if cleanWall == nil and cleanFloor == nil then
		return false
	end

	local okStyle, reason = room:setRoomStyle(userId, cleanWall, cleanFloor)
	if not okStyle then
		self._transport.sendToUser(userId, self._deps.PacketSchemas.RemoteNames.SystemError, {
			code = reason or "STYLE_FAILED",
			message = if reason == "NO_ROOM_RIGHTS"
				then "Only the room owner can redecorate walls & floors!"
				else "Invalid wall or floor pattern.",
		})
		return false
	end

	persistRoomConfig(self, room)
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
