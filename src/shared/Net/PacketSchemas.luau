--!strict
--[[
	PacketSchemas.luau
	Typed client-server packet definitions and RemoteEvent registry for Hablox v1 (Milestones 1, 2 & 3).
]]

export type AvatarSnapshot = {
	userId: number,
	name: string,
	figure: string,
	gender: "M" | "F",
	motto: string,
	badgeCode: string,
	badgeVisible: boolean,
	ownedBadges: { string },
	x: number,
	y: number,
	z: number,
	bodyDir: number,
	headDir: number,
	action: string, -- "std" | "wlk" | "sit" | "lay" | "dance"
	danceStyle: number,
	isMoving: boolean,
	targetX: number?,
	targetY: number?,
	targetZ: number?,
}

export type PlacedFurniPacket = {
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

export type HandItemPacket = {
	itemId: string,
	defId: string,
}

export type RoomSummary = {
	roomId: string,
	name: string,
	description: string,
	ownerUserId: number,
	ownerName: string,
	roomType: "public" | "private",
	modelId: string,
	occupantCount: number,
	maxUsers: number,
}

export type RoomSnapshotPacket = {
	roomId: string,
	name: string,
	description: string,
	ownerUserId: number,
	ownerName: string,
	roomType: "public" | "private",
	modelId: string,
	doorX: number,
	doorY: number,
	doorZ: number,
	doorDir: number,
	floorId: string,
	wallId: string,
	heightmap: string,
	avatars: { AvatarSnapshot },
	furni: { PlacedFurniPacket },
	availableRooms: { RoomSummary },
}

export type AvatarStepPacket = {
	userId: number,
	fromX: number,
	fromY: number,
	fromZ: number,
	toX: number,
	toY: number,
	toZ: number,
	bodyDir: number,
	headDir: number,
	durationMs: number,
}

export type AvatarStopPacket = {
	userId: number,
	x: number,
	y: number,
	z: number,
	bodyDir: number,
	headDir: number,
	action: string,
}

export type AvatarUpdatedPacket = {
	userId: number,
	figure: string?,
	gender: ("M" | "F")?,
	motto: string?,
	badgeCode: string?,
	badgeVisible: boolean?,
	bodyDir: number?,
	headDir: number?,
	action: string?,
	danceStyle: number?,
	wave: boolean?,
	speak: boolean?,
	gesture: string?,
}

export type AvatarLeftPacket = {
	userId: number,
}

export type LeftRoomPacket = {
	availableRooms: { RoomSummary },
}

export type NavigatorListPacket = {
	rooms: { RoomSummary },
}

export type InventorySnapshotPacket = {
	items: { HandItemPacket },
}

export type FurniRemovedPacket = {
	itemId: string,
}

export type RoomStyleUpdatedPacket = {
	roomId: string,
	wallId: string,
	floorId: string,
}

export type SystemErrorPacket = {
	code: string,
	message: string,
}

local PacketSchemas = {}

PacketSchemas.RemoteNames = table.freeze({
	-- Client -> Server (Milestone 1)
	RequestWalk = "RequestWalk",
	RequestSwitchRoom = "RequestSwitchRoom",
	RequestRoomSnapshot = "RequestRoomSnapshot",

	-- Client -> Server (Milestone 2)
	RequestLeaveRoom = "RequestLeaveRoom",
	RequestNavigatorList = "RequestNavigatorList",
	RequestCreateRoom = "RequestCreateRoom",
	RequestUpdateLook = "RequestUpdateLook",
	RequestUpdateMotto = "RequestUpdateMotto",
	RequestSetBadge = "RequestSetBadge",
	RequestAvatarAction = "RequestAvatarAction",
	RequestLookAt = "RequestLookAt",

	-- Client -> Server (Milestone 3: Furniture & Room Building)
	RequestInventory = "RequestInventory",
	RequestCatalogAcquire = "RequestCatalogAcquire",
	RequestPlaceFurni = "RequestPlaceFurni",
	RequestMoveFurni = "RequestMoveFurni",
	RequestPickupFurni = "RequestPickupFurni",
	RequestToggleFurni = "RequestToggleFurni",
	RequestSetRoomStyle = "RequestSetRoomStyle",

	-- Server -> Client (Milestone 1)
	RoomSnapshot = "RoomSnapshot",
	AvatarJoined = "AvatarJoined",
	AvatarLeft = "AvatarLeft",
	AvatarStep = "AvatarStep",
	AvatarStop = "AvatarStop",
	SystemError = "SystemError",

	-- Server -> Client (Milestone 2)
	LeftRoom = "LeftRoom",
	NavigatorList = "NavigatorList",
	AvatarUpdated = "AvatarUpdated",

	-- Server -> Client (Milestone 3: Furniture & Room Building)
	InventorySnapshot = "InventorySnapshot",
	FurniPlaced = "FurniPlaced",
	FurniUpdated = "FurniUpdated",
	FurniRemoved = "FurniRemoved",
	RoomStyleUpdated = "RoomStyleUpdated",
})

return table.freeze(PacketSchemas)
