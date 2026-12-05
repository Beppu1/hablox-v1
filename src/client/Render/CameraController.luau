--!strict
--[[
	CameraController.luau
	Manages integer-pixel 2D room stage panning and crisp integer zoom (1x or 2x).
	Guarantees pixel-exact alignment (no fractional pixel drift or blur).
]]

export type StageBounds = {
	minX: number,
	maxX: number,
	minY: number,
	maxY: number,
	centerX: number,
	centerY: number,
	width: number,
	height: number,
}

export type CameraControllerInstance = {
	originX: number,
	originY: number,
	zoom: number,
	setZoom: (self: CameraControllerInstance, zoom: number, viewportSize: Vector2) -> (),
	panBy: (self: CameraControllerInstance, dx: number, dy: number) -> (),
	centerOnBounds: (self: CameraControllerInstance, bounds: StageBounds, viewportSize: Vector2) -> (),
	screenToStage: (self: CameraControllerInstance, screenX: number, screenY: number) -> (number, number),
	stageToScreen: (self: CameraControllerInstance, stageX: number, stageY: number) -> (number, number),
	applyToStage: (self: CameraControllerInstance, stageFrame: Frame) -> (),
}

type CameraState = {
	originX: number,
	originY: number,
	zoom: number,
	_lastBounds: StageBounds?,
	_lastViewport: Vector2?,
}

local CameraController = {}
CameraController.__index = CameraController

function CameraController.new(): CameraControllerInstance
	local self: CameraState = {
		originX = 0,
		originY = 0,
		zoom = 1,
		_lastBounds = nil,
		_lastViewport = nil,
	}
	setmetatable(self :: any, CameraController)
	return (self :: any) :: CameraControllerInstance
end

local function clampOrigin(self: CameraState)
	local b = self._lastBounds
	local vp = self._lastViewport
	if b == nil or vp == nil or vp.X <= 0 or vp.Y <= 0 then
		return
	end
	local margin = 160
	local minOX = math.round(margin - b.maxX * self.zoom)
	local maxOX = math.round(vp.X - margin - b.minX * self.zoom)
	local minOY = math.round(margin - b.maxY * self.zoom)
	local maxOY = math.round((vp.Y - 54) - margin - b.minY * self.zoom)
	if minOX <= maxOX then
		self.originX = math.clamp(self.originX, minOX, maxOX)
	end
	if minOY <= maxOY then
		self.originY = math.clamp(self.originY, minOY, maxOY)
	end
end

function CameraController.centerOnBounds(
	self: CameraState,
	bounds: StageBounds,
	viewportSize: Vector2
)
	self._lastBounds = bounds
	self._lastViewport = viewportSize
	-- Reserve exact 54px at bottom for classic `room_bar.window` (`alapalkki_bg`)
	local usableHeight = math.max(200, viewportSize.Y - 54)
	local targetCenterX = viewportSize.X * 0.5
	local targetCenterY = usableHeight * 0.52
	self.originX = math.round(targetCenterX - bounds.centerX * self.zoom)
	self.originY = math.round(targetCenterY - bounds.centerY * self.zoom)
end

function CameraController.setZoom(self: CameraState, zoom: number, viewportSize: Vector2)
	self._lastViewport = viewportSize
	local clamped = if zoom >= 2 then 2 else 1
	if clamped == self.zoom then
		return
	end
	-- Keep usable room viewport center (above 54px room_bar.window) anchored when zooming 1x <-> 2x
	local anchorX = viewportSize.X * 0.5
	local anchorY = math.max(200, viewportSize.Y - 54) * 0.52
	local centerStageX = (anchorX - self.originX) / self.zoom
	local centerStageY = (anchorY - self.originY) / self.zoom
	self.zoom = clamped
	self.originX = math.round(anchorX - centerStageX * self.zoom)
	self.originY = math.round(anchorY - centerStageY * self.zoom)
	clampOrigin(self)
end

function CameraController.panBy(self: CameraState, dx: number, dy: number)
	self.originX = math.round(self.originX + dx)
	self.originY = math.round(self.originY + dy)
	clampOrigin(self)
end

function CameraController.screenToStage(self: CameraState, screenX: number, screenY: number): (number, number)
	local stageX = (screenX - self.originX) / self.zoom
	local stageY = (screenY - self.originY) / self.zoom
	return stageX, stageY
end

function CameraController.stageToScreen(self: CameraState, stageX: number, stageY: number): (number, number)
	return math.round(self.originX + stageX * self.zoom), math.round(self.originY + stageY * self.zoom)
end

function CameraController.applyToStage(self: CameraState, stageFrame: Frame)
	stageFrame.Position = UDim2.fromOffset(math.round(self.originX), math.round(self.originY))
end

return CameraController
