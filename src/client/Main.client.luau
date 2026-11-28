--!strict
--[[
	Main.client.luau
	Roblox Client bootstrap for Hablox v1 (Milestones 1 & 2).
	Creates the full-screen classic 2005-2006 2D Habbo Hotel interface:
	- Suppresses default Roblox 3D HUD & default TextChatService window/input bar
	- Manages Hotel View <-> Room transitions
	- Orchestrates RoomRenderer, CameraController, RoomInputController, WindowManager,
	  NavigatorWindow, WardrobeWindow, BadgeWindow, InfoStand, RoomInfoWindow,
	  V7 ChatBubbles, Toolbar, and V7 IgnoreList.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChatLogic = require(Shared.Social.ChatLogic)

local CameraController = require(script.Parent.Render.CameraController)
local RoomRenderer = require(script.Parent.Render.RoomRenderer)
local RoomInputController = require(script.Parent.Input.RoomInputController)
local ClientNet = require(script.Parent.Net.ClientNet)

local WindowManager = require(script.Parent.UI.WindowManager)
local HotelView = require(script.Parent.UI.HotelView)
local NavigatorWindow = require(script.Parent.UI.NavigatorWindow)
local WardrobeWindow = require(script.Parent.UI.WardrobeWindow)
local BadgeWindow = require(script.Parent.UI.BadgeWindow)
local InfoStand = require(script.Parent.UI.InfoStand)
local RoomInfoWindow = require(script.Parent.UI.RoomInfoWindow)
local ChatBubbles = require(script.Parent.UI.ChatBubbles)
local Toolbar = require(script.Parent.UI.Toolbar)

local localPlayer = Players.LocalPlayer
local playerGui = localPlayer:WaitForChild("PlayerGui")

-- Suppress default Roblox CoreGui + built-in TextChat UI so only classic Habbo UI renders
pcall(function()
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, false)
end)
pcall(function()
	local chatWin = TextChatService:FindFirstChildOfClass("ChatWindowConfiguration")
	if chatWin ~= nil then
		chatWin.Enabled = false
	end
	local chatBar = TextChatService:FindFirstChildOfClass("ChatInputBarConfiguration")
	if chatBar ~= nil then
		chatBar.Enabled = false
	end
end)

-- Root 2D ScreenGui (ZIndexBehavior.Global for exact isometric + window layering)
local screenGui = Instance.new("ScreenGui")
screenGui.Name = "HabloxClassic2D"
screenGui.IgnoreGuiInset = true
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Global
screenGui.Parent = playerGui

local viewport = Instance.new("Frame")
viewport.Name = "Viewport"
viewport.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
viewport.BorderSizePixel = 0
viewport.Size = UDim2.fromScale(1, 1)
viewport.Parent = screenGui

-- Client session state
local currentRoomId: string? = nil
local currentRoomMeta: any = nil
local cachedRooms: { any } = {}
local ignoreList = ChatLogic.newIgnoreList()

local camera = CameraController.new()
local renderer = RoomRenderer.new(viewport, camera)
local windowManager = WindowManager.new(viewport, 600000)
local chatBubbles = ChatBubbles.new(viewport)

-- Forward declarations for mutual UI callbacks
local net: ClientNet.ClientNetInstance
local hotelView: HotelView.HotelViewInstance
local navigator: NavigatorWindow.NavigatorInstance
local wardrobe: WardrobeWindow.WardrobeInstance
local badgeWindow: BadgeWindow.BadgeWindowInstance
local infoStand: InfoStand.InfoStandInstance
local roomInfo: RoomInfoWindow.RoomInfoInstance
local toolbar: Toolbar.ToolbarInstance
local inputController: RoomInputController.InputControllerInstance

local function getLocalAvatarData(): any?
	return renderer:getAvatarInspectData(localPlayer.UserId)
end

local function updateHotelStatsFromRooms(rooms: { any })
	local total = 0
	for _, r in rooms do
		total += (r.occupantCount or 0)
	end
	hotelView:setHotelStats(total, #rooms)
end

local function enterHotelView(rooms: { any }?)
	currentRoomId = nil
	currentRoomMeta = nil
	renderer:clearRoom()
	renderer:setVisible(false)
	inputController:setEnabled(false)
	infoStand:hide()
	roomInfo.window:hide()
	chatBubbles:clear()
	hotelView:setVisible(true)
	toolbar:setInRoom(false, nil)
	if rooms ~= nil then
		cachedRooms = rooms
		navigator:setRooms(rooms, nil)
		updateHotelStatsFromRooms(rooms)
	end
end

local function refreshCurrentRoomInfo()
	if currentRoomMeta == nil then
		return
	end
	roomInfo:setRoom(
		currentRoomMeta.name or "Room",
		currentRoomMeta.ownerName or "Habbo",
		currentRoomMeta.description or "",
		currentRoomMeta.roomType or "private",
		renderer:getAvatarCount()
	)
end

-- Build Classic Windows & Views
hotelView = HotelView.new(viewport, {
	onEnterWelcomeLounge = function()
		net:sendSwitchRoom("pub_welcome_lounge")
	end,
	onOpenNavigator = function()
		navigator:show()
	end,
	onOpenWardrobe = function()
		local me = getLocalAvatarData()
		if me ~= nil then
			wardrobe:openWithLook(me.figure, me.gender)
		else
			wardrobe:openWithLook("1004518001270642906121065", "M")
		end
	end,
})

navigator = NavigatorWindow.new(windowManager, {
	onEnterRoom = function(roomId: string)
		net:sendSwitchRoom(roomId)
	end,
	onRefresh = function()
		net:requestNavigatorList()
	end,
	onCreateRoom = function(name: string, description: string, modelId: string, maxUsers: number)
		net:sendCreateRoom(name, description, modelId, maxUsers)
	end,
})

wardrobe = WardrobeWindow.new(windowManager, {
	onSaveLook = function(figure: string, gender: "M" | "F")
		net:sendUpdateLook(figure, gender)
		toolbar:showNotice("Look updated!")
	end,
})

badgeWindow = BadgeWindow.new(windowManager, {
	onApplyBadge = function(badgeCode: string, visible: boolean)
		net:sendSetBadge(badgeCode, visible)
		toolbar:showNotice(if visible then ("Equipped badge: " .. badgeCode) else "Badge hidden")
	end,
})

roomInfo = RoomInfoWindow.new(windowManager, {
	onLeaveRoom = function()
		net:sendLeaveRoom()
	end,
})

infoStand = InfoStand.new(viewport, {
	onClose = function()
		renderer:setSelectedUser(nil)
	end,
	onUpdateMotto = function(motto: string)
		net:sendUpdateMotto(motto)
		toolbar:showNotice("Motto updated!")
	end,
	onAction = function(actionType: string, param: number?)
		net:sendAvatarAction(actionType, param)
	end,
	onOpenWardrobe = function()
		local me = getLocalAvatarData()
		if me ~= nil then
			wardrobe:openWithLook(me.figure, me.gender)
		end
	end,
	onOpenBadges = function()
		local me = getLocalAvatarData()
		if me ~= nil then
			badgeWindow:openWithBadges(me.ownedBadges, me.badgeCode, me.badgeVisible)
		end
	end,
	onStartWhisper = function(userId: number, name: string)
		toolbar:setWhisperTarget(userId, name)
	end,
	onToggleIgnore = function(userId: number, name: string): boolean
		local ignored = ignoreList:toggleIgnored(userId)
		toolbar:showNotice(if ignored then ("Ignoring " .. name) else ("Unignored " .. name))
		return ignored
	end,
	isIgnored = function(userId: number): boolean
		return ignoreList:isIgnored(userId)
	end,
})

toolbar = Toolbar.new(viewport, {
	onHotelView = function()
		if currentRoomId ~= nil then
			net:sendLeaveRoom()
		else
			net:sendSwitchRoom("pub_welcome_lounge")
		end
	end,
	onToggleNavigator = function()
		navigator:toggle()
	end,
	onToggleWardrobe = function()
		local me = getLocalAvatarData()
		if me ~= nil then
			wardrobe:toggleWithLook(me.figure, me.gender)
		else
			wardrobe:toggleWithLook("1004518001270642906121065", "M")
		end
	end,
	onToggleBadges = function()
		local me = getLocalAvatarData()
		if me ~= nil then
			badgeWindow:toggleWithBadges(me.ownedBadges, me.badgeCode, me.badgeVisible)
		else
			badgeWindow:toggleWithBadges({ "NEW", "HC1", "HC2", "GLD" }, "NEW", true)
		end
	end,
	onToggleRoomInfo = function()
		if currentRoomId ~= nil then
			refreshCurrentRoomInfo()
			roomInfo:toggle()
		end
	end,
	onToggleZoom = function()
		local nextZoom = renderer:toggleZoom()
		toolbar:setZoomLabel(nextZoom)
	end,
	onSendChat = function(text: string, mode: "CHAT" | "SHOUT" | "WHISPER", whisperTargetUserId: number?)
		if currentRoomId ~= nil then
			net:sendRoomChat(currentRoomId, text, mode, whisperTargetUserId)
		end
	end,
	onQuickAction = function(actionType: string, param: number?)
		if currentRoomId ~= nil then
			net:sendAvatarAction(actionType, param)
		end
	end,
})

inputController = RoomInputController.new(renderer, camera, {
	onAvatarClicked = function(userId: number)
		renderer:setSelectedUser(userId)
		local data = renderer:getAvatarInspectData(userId)
		if data ~= nil then
			infoStand:showAvatar(data, userId == localPlayer.UserId)
			if userId ~= localPlayer.UserId then
				net:sendLookAt(data.x, data.y)
			end
		end
	end,
	onTileClicked = function(x: number, y: number)
		net:sendWalk(x, y)
	end,
	onDoorClicked = function(x: number, y: number)
		local me = getLocalAvatarData()
		if me ~= nil and me.x == x and me.y == y then
			-- Classic V9 UX: clicking doorway while on doorway exits to Hotel View
			net:sendLeaveRoom()
		else
			net:sendWalk(x, y)
			toolbar:showNotice("Click the doorway again while standing on it to exit to Hotel View.")
		end
	end,
	onEmptyClicked = function()
		renderer:setSelectedUser(nil)
		infoStand:hide()
	end,
	onZoomToggled = function(nextZoom: number)
		toolbar:setZoomLabel(nextZoom)
	end,
})

net = ClientNet.new({
	onRoomSnapshot = function(snapshot: any)
		currentRoomId = snapshot.roomId
		currentRoomMeta = snapshot
		hotelView:setVisible(false)
		renderer:setVisible(true)
		inputController:setEnabled(true)
		chatBubbles:clear()
		infoStand:hide()

		renderer:loadRoom(snapshot)
		toolbar:setInRoom(true, snapshot.name)
		refreshCurrentRoomInfo()

		if type(snapshot.availableRooms) == "table" then
			cachedRooms = snapshot.availableRooms
			navigator:setRooms(snapshot.availableRooms, currentRoomId)
			updateHotelStatsFromRooms(snapshot.availableRooms)
		end
	end,
	onLeftRoom = function(packet: any)
		enterHotelView(if type(packet) == "table" then packet.availableRooms else cachedRooms)
	end,
	onNavigatorList = function(packet: any)
		if type(packet) == "table" and type(packet.rooms) == "table" then
			cachedRooms = packet.rooms
			navigator:setRooms(packet.rooms, currentRoomId)
			updateHotelStatsFromRooms(packet.rooms)
		end
	end,
	onAvatarJoined = function(avatarData: any)
		renderer:addAvatar(avatarData)
		refreshCurrentRoomInfo()
	end,
	onAvatarLeft = function(packet: any)
		renderer:removeAvatar(packet.userId)
		if infoStand:getSelectedUserId() == packet.userId then
			infoStand:hide()
		end
		refreshCurrentRoomInfo()
	end,
	onAvatarStep = function(packet: any)
		renderer:handleAvatarStep(packet, os.clock())
	end,
	onAvatarStop = function(packet: any)
		renderer:handleAvatarStop(packet)
	end,
	onAvatarUpdated = function(packet: any)
		renderer:handleAvatarUpdated(packet)
		local data = renderer:getAvatarInspectData(packet.userId)
		if data ~= nil then
			infoStand:refreshIfShowing(data, packet.userId == localPlayer.UserId)
		end
	end,
	onSystemError = function(packet: any)
		if type(packet) == "table" and type(packet.message) == "string" then
			toolbar:showNotice(packet.message)
		end
	end,
	onChatMessage = function(senderUserId: number, senderName: string, text: string, mode: "CHAT" | "SHOUT" | "WHISPER")
		if currentRoomId == nil then
			return
		end
		-- V7 Ignore List: suppress messages from ignored senders
		if senderUserId ~= localPlayer.UserId and ignoreList:isIgnored(senderUserId) then
			return
		end
		local shirtRgb = renderer:getAvatarShirtRgb(senderUserId)
		local headX = renderer:getAvatarScreenHead(senderUserId)
		local anchorX = headX or (viewport.AbsoluteSize.X * 0.5)
		chatBubbles:pushMessage(senderName, text, mode, shirtRgb, anchorX, os.clock())
	end,
})

viewport:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
	renderer:onViewportResized()
end)

RunService.RenderStepped:Connect(function(dt: number)
	local now = os.clock()
	if currentRoomId ~= nil then
		renderer:updateAndRender(now, dt)
	end
	chatBubbles:update(now, dt)
end)

net:requestRoomSnapshot()
