--!strict
--[[
	Main.server.luau
	Roblox Server bootstrap for Hablox v1 (Milestones 1 & 2).
	- Disables default Roblox 3D character spawning (CharacterAutoLoads = false)
	- Provisions per-room Roblox TextChatService TextChannels for 100% ToS-compliant Say/Shout/Whisper
	- Filters persistent non-chat UGC (room titles, descriptions, player mottos) via TextService:FilterStringAsync
	- Wires Players, RunService.Heartbeat, ChatService, and RoomManager
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local TextService = game:GetService("TextService")

Players.CharacterAutoLoads = false

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constants = require(Shared.Config.Constants)
local RoomModels = require(Shared.Config.RoomModels)
local IsoCoord = require(Shared.Isometric.IsoCoord)
local HeightmapParser = require(Shared.Room.HeightmapParser)
local OccupancyGrid = require(Shared.Navigation.OccupancyGrid)
local Pathfinder = require(Shared.Navigation.Pathfinder)
local FigureCodec = require(Shared.Avatar.FigureCodec)
local AvatarAnimator = require(Shared.Avatar.AvatarAnimator)
local BadgeCatalog = require(Shared.Avatar.BadgeCatalog)
local ChatLogic = require(Shared.Social.ChatLogic)
local PacketSchemas = require(Shared.Net.PacketSchemas)

local RoomManager = require(script.Parent.Room.RoomManager)
local ChatService = require(script.Parent.Social.ChatService)

-- Create / retrieve ReplicatedStorage RemoteEvents folder
local remotesFolder = ReplicatedStorage:FindFirstChild(Constants.REMOTE_FOLDER_NAME)
if remotesFolder == nil then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = Constants.REMOTE_FOLDER_NAME
	remotesFolder.Parent = ReplicatedStorage
end

local remoteEvents: { [string]: RemoteEvent } = {}
for _, remoteName in PacketSchemas.RemoteNames do
	local existing = remotesFolder:FindFirstChild(remoteName)
	local ev: RemoteEvent
	if existing ~= nil and existing:IsA("RemoteEvent") then
		ev = existing
	else
		ev = Instance.new("RemoteEvent")
		ev.Name = remoteName
		ev.Parent = remotesFolder
	end
	remoteEvents[remoteName] = ev
end

-- Create folder for per-room TextChatService TextChannels
local channelsFolder = TextChatService:FindFirstChild("HabloxRoomChannels")
if channelsFolder == nil then
	channelsFolder = Instance.new("Folder")
	channelsFolder.Name = "HabloxRoomChannels"
	channelsFolder.Parent = TextChatService
end

local playersById: { [number]: Player } = {}
local roomChannels: { [string]: TextChannel } = {}
local manager: RoomManager.RoomManagerInstance
local chatService: ChatService.ChatServiceInstance

local function getOrCreateRoomChannel(roomId: string): TextChannel
	local existing = roomChannels[roomId]
	if existing ~= nil then
		return existing
	end

	local channelName = "Room_" .. roomId
	local found = channelsFolder:FindFirstChild(channelName)
	local channel: TextChannel
	if found ~= nil and found:IsA("TextChannel") then
		channel = found
	else
		channel = Instance.new("TextChannel")
		channel.Name = channelName
		channel.Parent = channelsFolder
	end

	channel.ShouldDeliverCallback = function(message: TextChatMessage, targetSource: TextSource): boolean
		local sender = message.TextSource
		if sender == nil then
			return false
		end
		return chatService:evaluateDelivery(
			sender.UserId,
			targetSource.UserId,
			roomId,
			message.MessageId,
			message.Text,
			message.Metadata,
			os.clock()
		)
	end

	roomChannels[roomId] = channel
	return channel
end

local function syncPlayerTextChannel(userId: number, oldRoomId: string?, newRoomId: string?)
	if oldRoomId ~= nil and roomChannels[oldRoomId] ~= nil then
		local oldChannel = roomChannels[oldRoomId]
		for _, child in oldChannel:GetChildren() do
			if child:IsA("TextSource") and child.UserId == userId then
				child:Destroy()
			end
		end
	end
	if newRoomId ~= nil then
		local channel = getOrCreateRoomChannel(newRoomId)
		pcall(function()
			channel:AddUserAsync(userId)
		end)
	end
end

-- Persistent non-chat UGC filtering via TextService:FilterStringAsync (room names, descriptions, mottos)
local function filterPersistentText(rawText: string, fromUserId: number): string
	if rawText == "" then
		return ""
	end
	local ok, filtered = pcall(function()
		local result = TextService:FilterStringAsync(rawText, fromUserId, Enum.TextFilterContext.PublicChat)
		return result:GetNonChatStringForBroadcastAsync()
	end)
	if ok and type(filtered) == "string" then
		return filtered
	end
	return "###"
end

local transport = {
	sendToUser = function(userId: number, eventName: string, payload: any)
		local player = playersById[userId]
		local ev = remoteEvents[eventName]
		if player ~= nil and ev ~= nil then
			ev:FireClient(player, payload)
		end
	end,
	broadcastToUsers = function(userIds: { number }, eventName: string, payload: any)
		local ev = remoteEvents[eventName]
		if ev == nil then
			return
		end
		for _, userId in userIds do
			local player = playersById[userId]
			if player ~= nil then
				ev:FireClient(player, payload)
			end
		end
	end,
}

manager = RoomManager.new({
	Constants = Constants,
	RoomModels = RoomModels,
	IsoCoord = IsoCoord,
	HeightmapParser = HeightmapParser,
	OccupancyGrid = OccupancyGrid,
	Pathfinder = Pathfinder,
	FigureCodec = FigureCodec,
	AvatarAnimator = AvatarAnimator,
	BadgeCatalog = BadgeCatalog,
	PacketSchemas = PacketSchemas,
}, transport, {
	onPlayerRoomChanged = syncPlayerTextChannel,
	filterPersistentText = filterPersistentText,
})

chatService = ChatService.new({ ChatLogic = ChatLogic }, {
	getPlayerRoomId = function(userId: number): string?
		return manager:getPlayerRoomId(userId)
	end,
	triggerAvatarSpeak = function(userId: number, gesture: string, triggerWave: boolean)
		manager:triggerAvatarSpeak(userId, gesture, triggerWave)
	end,
	triggerAvatarAction = function(userId: number, actionType: string, param: number?)
		manager:handleAvatarActionRequest(userId, actionType, param, os.clock())
	end,
})

-- Client -> Server remote listeners (all validated & rate-limited inside RoomManager)
local names = PacketSchemas.RemoteNames

remoteEvents[names.RequestWalk].OnServerEvent:Connect(function(player: Player, x: any, y: any)
	manager:handleWalkRequest(player.UserId, x, y, os.clock())
end)

remoteEvents[names.RequestSwitchRoom].OnServerEvent:Connect(function(player: Player, roomId: any)
	manager:handleSwitchRoomRequest(player.UserId, roomId, os.clock())
end)

remoteEvents[names.RequestRoomSnapshot].OnServerEvent:Connect(function(player: Player)
	manager:handleSnapshotRequest(player.UserId)
end)

remoteEvents[names.RequestLeaveRoom].OnServerEvent:Connect(function(player: Player)
	manager:handleLeaveRoomRequest(player.UserId)
end)

remoteEvents[names.RequestNavigatorList].OnServerEvent:Connect(function(player: Player)
	manager:handleNavigatorListRequest(player.UserId, os.clock())
end)

remoteEvents[names.RequestCreateRoom].OnServerEvent:Connect(
	function(player: Player, name: any, description: any, modelId: any, maxUsers: any)
		manager:handleCreateRoomRequest(player.UserId, name, description, modelId, maxUsers, os.clock())
	end
)

remoteEvents[names.RequestUpdateLook].OnServerEvent:Connect(function(player: Player, figure: any, gender: any)
	manager:handleUpdateLookRequest(player.UserId, figure, gender, os.clock())
end)

remoteEvents[names.RequestUpdateMotto].OnServerEvent:Connect(function(player: Player, rawMotto: any)
	manager:handleUpdateMottoRequest(player.UserId, rawMotto, os.clock())
end)

remoteEvents[names.RequestSetBadge].OnServerEvent:Connect(function(player: Player, badgeCode: any, visible: any)
	manager:handleSetBadgeRequest(player.UserId, badgeCode, visible, os.clock())
end)

remoteEvents[names.RequestAvatarAction].OnServerEvent:Connect(function(player: Player, actionType: any, param: any)
	manager:handleAvatarActionRequest(player.UserId, actionType, param, os.clock())
end)

remoteEvents[names.RequestLookAt].OnServerEvent:Connect(function(player: Player, x: any, y: any)
	manager:handleLookAtRequest(player.UserId, x, y, os.clock())
end)

local function registerPlayer(player: Player)
	playersById[player.UserId] = player
	manager:onPlayerAdded(player.UserId, player.Name)
end

Players.PlayerAdded:Connect(registerPlayer)

Players.PlayerRemoving:Connect(function(player: Player)
	manager:onPlayerRemoving(player.UserId)
	chatService:clearUser(player.UserId)
	playersById[player.UserId] = nil
end)

for _, player in Players:GetPlayers() do
	registerPlayer(player)
end

RunService.Heartbeat:Connect(function()
	manager:tick(os.clock())
end)
