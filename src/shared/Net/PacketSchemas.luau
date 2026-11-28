--!strict
--[[
	PacketSchemas.luau
	Shared network remote names & payload type definitions (Milestones 1 & 2).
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
	gesture: string?,
	speak: boolean?,
}

local PacketSchemas = {}

PacketSchemas.RemoteNames = table.freeze({
	-- Client -> Server (M1)
	RequestWalk = "RequestWalk",
	RequestSwitchRoom = "RequestSwitchRoom",
	RequestRoomSnapshot = "RequestRoomSnapshot",

	-- Client -> Server (M2)
	RequestLeaveRoom = "RequestLeaveRoom",
	RequestNavigatorList = "RequestNavigatorList",
	RequestCreateRoom = "RequestCreateRoom",
	RequestUpdateLook = "RequestUpdateLook",
	RequestUpdateMotto = "RequestUpdateMotto",
	RequestSetBadge = "RequestSetBadge",
	RequestAvatarAction = "RequestAvatarAction",
	RequestLookAt = "RequestLookAt",

	-- Server -> Client (M1)
	RoomSnapshot = "RoomSnapshot",
	AvatarJoined = "AvatarJoined",
	AvatarLeft = "AvatarLeft",
	AvatarStep = "AvatarStep",
	AvatarStop = "AvatarStop",
	SystemError = "SystemError",

	-- Server -> Client (M2)
	LeftRoom = "LeftRoom",
	NavigatorList = "NavigatorList",
	AvatarUpdated = "AvatarUpdated",
})

return table.freeze(PacketSchemas)
