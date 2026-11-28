--!strict
--[[
	RoomRenderer.luau
	Client-side 2D Habbo room render orchestrator (Milestones 1 & 2).
	Owns the integer-aligned Stage Frame, SpritePool, FloorWallView (with diamond hiliter),
	AvatarViews, DepthSortEngine instance, avatar hit-testing & selection, and zoom/pan layout.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Constants = require(Shared.Config.Constants)
local HeightmapParser = require(Shared.Room.HeightmapParser)
local RoomGeometry = require(Shared.Room.RoomGeometry)
local IsoCoord = require(Shared.Isometric.IsoCoord)
local DepthSortEngine = require(Shared.Isometric.DepthSortEngine)

local SpritePool = require(script.Parent.SpritePool)
local FloorWallView = require(script.Parent.FloorWallView)
local AvatarView = require(script.Parent.Parent.Avatar.AvatarView)

export type RoomRendererInstance = {
	loadRoom: (self: RoomRendererInstance, snapshot: any) -> (),
	clearRoom: (self: RoomRendererInstance) -> (),
	setVisible: (self: RoomRendererInstance, visible: boolean) -> (),
	toggleZoom: (self: RoomRendererInstance) -> number,
	onViewportResized: (self: RoomRendererInstance) -> (),
	addAvatar: (self: RoomRendererInstance, avatarData: any) -> (),
	removeAvatar: (self: RoomRendererInstance, userId: number) -> (),
	handleAvatarStep: (self: RoomRendererInstance, packet: any, nowSec: number) -> (),
	handleAvatarStop: (self: RoomRendererInstance, packet: any) -> (),
	handleAvatarUpdated: (self: RoomRendererInstance, packet: any) -> (),
	setHoverTile: (self: RoomRendererInstance, x: number?, y: number?) -> (),
	setSelectedUser: (self: RoomRendererInstance, userId: number?) -> (),
	pickAvatarAtScreen: (self: RoomRendererInstance, screenX: number, screenY: number) -> number?,
	pickTileAtScreen: (self: RoomRendererInstance, screenX: number, screenY: number) -> (number?, number?),
	getDoorTile: (self: RoomRendererInstance) -> (number?, number?),
	getAvatarInspectData: (self: RoomRendererInstance, userId: number) -> any?,
	getAvatarScreenHead: (self: RoomRendererInstance, userId: number) -> (number?, number?),
	getAvatarShirtRgb: (self: RoomRendererInstance, userId: number) -> { number },
	getAvatarCount: (self: RoomRendererInstance) -> number,
	updateAndRender: (self: RoomRendererInstance, nowSec: number, dt: number) -> (),
	destroy: (self: RoomRendererInstance) -> (),
}

type RendererState = {
	_viewport: Frame,
	_stage: Frame,
	_camera: any,
	_pool: SpritePool.SpritePoolInstance,
	_floorWallView: FloorWallView.FloorWallViewInstance,
	_depthSorter: DepthSortEngine.DepthSortEngineInstance,
	_avatars: { [number]: AvatarView.AvatarViewInstance },
	_avatarCount: number,
	_heightmap: HeightmapParser.ParsedHeightmap?,
	_geometry: RoomGeometry.BuiltRoomGeometry?,
	_doorX: number?,
	_doorY: number?,
	_hoverX: number?,
	_hoverY: number?,
	_selectedUserId: number?,
}

local RoomRenderer = {}
RoomRenderer.__index = RoomRenderer

function RoomRenderer.new(viewport: Frame, camera: any): RoomRendererInstance
	local stage = Instance.new("Frame")
	stage.Name = "RoomStage"
	stage.BackgroundTransparency = 1
	stage.BorderSizePixel = 0
	stage.Size = UDim2.fromOffset(0, 0)
	stage.Parent = viewport

	local pool = SpritePool.new()
	local floorWallView = FloorWallView.new(pool, stage)
	local depthSorter = DepthSortEngine.new()

	local self: RendererState = {
		_viewport = viewport,
		_stage = stage,
		_camera = camera,
		_pool = pool,
		_floorWallView = floorWallView,
		_depthSorter = depthSorter,
		_avatars = {},
		_avatarCount = 0,
		_heightmap = nil,
		_geometry = nil,
		_doorX = nil,
		_doorY = nil,
		_hoverX = nil,
		_hoverY = nil,
		_selectedUserId = nil,
	}

	setmetatable(self :: any, RoomRenderer)
	return (self :: any) :: RoomRendererInstance
end

function RoomRenderer.clearRoom(self: RendererState)
	for _, av in self._avatars do
		av:destroy()
	end
	table.clear(self._avatars)
	self._avatarCount = 0
	self._depthSorter:clear()
	self._floorWallView:clear()
	self._floorWallView:updateHiliter(nil, nil, self._camera.zoom)
	self._heightmap = nil
	self._geometry = nil
	self._doorX = nil
	self._doorY = nil
	self._hoverX = nil
	self._hoverY = nil
	self._selectedUserId = nil
end

function RoomRenderer.setVisible(self: RendererState, visible: boolean)
	self._stage.Visible = visible
end

function RoomRenderer.loadRoom(self: RendererState, snapshot: any)
	RoomRenderer.clearRoom(self)

	local parsed = HeightmapParser.parse(snapshot.heightmap)
	local geom = RoomGeometry.build(parsed, snapshot.doorX, snapshot.doorY)
	self._heightmap = parsed
	self._geometry = geom
	self._doorX = snapshot.doorX
	self._doorY = snapshot.doorY

	local vpSize = self._viewport.AbsoluteSize
	if vpSize.X <= 0 or vpSize.Y <= 0 then
		vpSize = Vector2.new(1280, 720)
	end
	self._camera:centerOnBounds(geom.bounds, vpSize)
	self._camera:applyToStage(self._stage)
	self._floorWallView:build(geom, self._camera.zoom)

	if type(snapshot.avatars) == "table" then
		for _, avData in snapshot.avatars do
			RoomRenderer.addAvatar(self, avData)
		end
	end
end

function RoomRenderer.toggleZoom(self: RendererState): number
	local nextZoom = if self._camera.zoom == 1 then 2 else 1
	local vpSize = self._viewport.AbsoluteSize
	if vpSize.X <= 0 or vpSize.Y <= 0 then
		vpSize = Vector2.new(1280, 720)
	end
	self._camera:setZoom(nextZoom, vpSize)
	self._camera:applyToStage(self._stage)
	if self._geometry ~= nil then
		self._floorWallView:build(self._geometry, self._camera.zoom)
	end
	return self._camera.zoom
end

function RoomRenderer.onViewportResized(self: RendererState)
	if self._geometry == nil then
		return
	end
	local vpSize = self._viewport.AbsoluteSize
	if vpSize.X > 0 and vpSize.Y > 0 then
		self._camera:centerOnBounds(self._geometry.bounds, vpSize)
		self._camera:applyToStage(self._stage)
	end
end

function RoomRenderer.addAvatar(self: RendererState, avatarData: any)
	local existing = self._avatars[avatarData.userId]
	if existing ~= nil then
		existing:destroy()
		self._depthSorter:remove(tostring(avatarData.userId))
		self._avatarCount = math.max(0, self._avatarCount - 1)
	end
	local view = AvatarView.new(self._stage, avatarData)
	self._avatars[avatarData.userId] = view
	self._avatarCount += 1
end

function RoomRenderer.removeAvatar(self: RendererState, userId: number)
	local existing = self._avatars[userId]
	if existing ~= nil then
		existing:destroy()
		self._avatars[userId] = nil
		self._depthSorter:remove(tostring(userId))
		self._avatarCount = math.max(0, self._avatarCount - 1)
	end
	if self._selectedUserId == userId then
		self._selectedUserId = nil
	end
end

function RoomRenderer.handleAvatarStep(self: RendererState, packet: any, nowSec: number)
	local av = self._avatars[packet.userId]
	if av == nil then
		return
	end
	av:startStep(
		packet.fromX,
		packet.fromY,
		packet.fromZ,
		packet.toX,
		packet.toY,
		packet.toZ,
		packet.bodyDir,
		packet.headDir,
		packet.durationMs or Constants.WALK_TICK_MS,
		nowSec
	)
end

function RoomRenderer.handleAvatarStop(self: RendererState, packet: any)
	local av = self._avatars[packet.userId]
	if av == nil then
		return
	end
	av:stopAt(packet.x, packet.y, packet.z, packet.bodyDir, packet.headDir, packet.action or "std")
end

function RoomRenderer.handleAvatarUpdated(self: RendererState, packet: any)
	local av = self._avatars[packet.userId]
	if av == nil then
		return
	end
	av:applyUpdate(packet)
end

function RoomRenderer.setHoverTile(self: RendererState, x: number?, y: number?)
	self._hoverX = x
	self._hoverY = y
end

function RoomRenderer.setSelectedUser(self: RendererState, userId: number?)
	self._selectedUserId = userId
	for uid, av in self._avatars do
		av:setSelected(uid == userId)
	end
end

function RoomRenderer.pickAvatarAtScreen(self: RendererState, screenX: number, screenY: number): number?
	local stageX, stageY = self._camera:screenToStage(screenX, screenY)
	local bestId: number? = nil
	local bestDepth = -math.huge
	for uid, av in self._avatars do
		if av:hitTestStage(stageX, stageY) then
			local depth = av.renderX + av.renderY + av.renderZ * 0.05
			if depth > bestDepth then
				bestDepth = depth
				bestId = uid
			end
		end
	end
	return bestId
end

function RoomRenderer.pickTileAtScreen(self: RendererState, screenX: number, screenY: number): (number?, number?)
	local hm = self._heightmap
	if hm == nil then
		return nil, nil
	end
	local stageX, stageY = self._camera:screenToStage(screenX, screenY)
	return IsoCoord.pickTile(stageX, stageY, hm.distinctHeightsDesc, function(x: number, y: number): number?
		return hm:getHeight(x, y)
	end)
end

function RoomRenderer.getDoorTile(self: RendererState): (number?, number?)
	return self._doorX, self._doorY
end

function RoomRenderer.getAvatarInspectData(self: RendererState, userId: number): any?
	local av = self._avatars[userId]
	if av == nil then
		return nil
	end
	return {
		userId = av.userId,
		name = av.name,
		figure = av.figure,
		gender = av.gender,
		motto = av.motto,
		badgeCode = av.badgeCode,
		badgeVisible = av.badgeVisible,
		ownedBadges = av.ownedBadges,
		x = av.gridX,
		y = av.gridY,
		action = av.action,
		danceStyle = av.danceStyle,
	}
end

function RoomRenderer.getAvatarScreenHead(self: RendererState, userId: number): (number?, number?)
	local av = self._avatars[userId]
	if av == nil then
		return nil, nil
	end
	local hx, hy = av:getStageHeadPosition()
	return self._camera:stageToScreen(hx, hy)
end

function RoomRenderer.getAvatarShirtRgb(self: RendererState, userId: number): { number }
	local av = self._avatars[userId]
	if av == nil then
		return { 220, 224, 232 }
	end
	return av:getShirtRgb()
end

function RoomRenderer.getAvatarCount(self: RendererState): number
	return self._avatarCount
end

function RoomRenderer.updateAndRender(self: RendererState, nowSec: number, dt: number)
	local hm = self._heightmap
	if hm == nil then
		return
	end

	self._camera:applyToStage(self._stage)

	-- Classic 2:1 diamond hover hiliter
	if self._hoverX ~= nil and self._hoverY ~= nil then
		local h = hm:getHeight(self._hoverX, self._hoverY)
		if h ~= nil then
			local hx, hy = IsoCoord.gridToStage(self._hoverX, self._hoverY, h)
			self._floorWallView:updateHiliter(hx, hy, self._camera.zoom)
		else
			self._floorWallView:updateHiliter(nil, nil, self._camera.zoom)
		end
	else
		self._floorWallView:updateHiliter(nil, nil, self._camera.zoom)
	end

	-- Update & depth-sort all active avatars
	for userId, av in self._avatars do
		av:update(nowSec, dt)
		self._depthSorter:upsert({
			id = tostring(userId),
			minX = av.renderX,
			maxX = av.renderX + 1,
			minY = av.renderY,
			maxY = av.renderY + 1,
			minZ = av.renderZ,
			maxZ = av.renderZ + 1.8,
			zShift = 1,
		})
	end

	local sortResult = self._depthSorter:solve()
	for userId, av in self._avatars do
		local zIndex = sortResult.zIndexById[tostring(userId)] or Constants.Z_BANDS.ENTITY_MIN
		av:render(self._camera.zoom, zIndex)
	end
end

function RoomRenderer.destroy(self: RendererState)
	RoomRenderer.clearRoom(self)
	self._floorWallView:destroy()
	self._pool:destroy()
	self._stage:Destroy()
end

return RoomRenderer
