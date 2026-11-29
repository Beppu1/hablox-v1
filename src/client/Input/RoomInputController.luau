--!strict
--[[
	RoomInputController.luau
	Client-side input handler for the 2D isometric room viewport (Milestones 1, 2 & 3):
	- Active Ghost Placement/Move mode:
	    * Left-click -> confirms placement/move on hovered tile
	    * Keyboard R -> rotates ghost to next valid direction
	    * Keyboard Escape or Right-click -> cancels ghost mode
	- Normal room mode:
	    * Left-click avatar -> selects avatar (Info Stand + turn head)
	    * Left-click placed furniture -> selects furni (Furni Stand); double-click toggles interactive furni!
	      (Clicking a seat/rug tile still allows walking/sitting cleanly when clicking its floor edge or if already selected)
	    * Left-click tile -> walks to tile (auto-sits on chairs/sofas, auto-lays on beds!)
	    * Left-click doorway -> exits to Hotel View when already on doorway
	    * Right-click or Middle-click drag -> pans the room camera
	    * Keyboard Z -> toggles integer 1x / 2x zoom
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local FurniPlacement = require(Shared.Furniture.FurniPlacement)
local IsoCoord = require(Shared.Isometric.IsoCoord)

-- Converts UserInputService input.Position (GuiInset-relative) into ScreenGui IgnoreGuiInset=true coordinates.
-- For Mouse events, prefers Roblox's canonical UserInputService:GetMouseLocation() (already IgnoreGuiInset=true!)
-- and falls back cleanly to input.Position + GuiService:GetGuiInset() for Touch or headless smoke tests.
local function toViewportScreenPos(pos: Vector3, isMouse: boolean?): (number, number)
	if isMouse then
		local ok, loc = pcall(function()
			return UserInputService:GetMouseLocation()
		end)
		if ok and typeof(loc) == "Vector2" and (loc.X ~= 0 or loc.Y ~= 0 or (pos.X == 0 and pos.Y == 0)) then
			return loc.X, loc.Y
		end
	end
	local topLeftInset = GuiService:GetGuiInset()
	return pos.X + topLeftInset.X, pos.Y + topLeftInset.Y
end

export type InputCallbacks = {
	onAvatarClicked: (userId: number) -> (),
	onFurniClicked: (itemId: string, isDoubleClick: boolean) -> (),
	onTileClicked: (x: number, y: number) -> (),
	onDoorClicked: (x: number, y: number) -> (),
	onEmptyClicked: () -> (),
	onZoomToggled: (newZoom: number) -> (),
	onGhostConfirm: (mode: "place" | "move", itemId: string, x: number, y: number, dir: number, valid: boolean) -> (),
	onGhostCancel: () -> (),
	onGhostRotate: () -> (),
}

export type InputControllerInstance = {
	setEnabled: (self: InputControllerInstance, enabled: boolean) -> (),
	destroy: (self: InputControllerInstance) -> (),
}

type ControllerState = {
	_renderer: any,
	_camera: any,
	_callbacks: InputCallbacks,
	_enabled: boolean,
	_isDragging: boolean,
	_lastDragPos: Vector2?,
	_touchStartPos: Vector2?,
	_touchLastPos: Vector2?,
	_touchPanned: boolean,
	_lastFurniClickId: string?,
	_lastFurniClickAt: number,
	_connections: { RBXScriptConnection },
}

local RoomInputController = {}
RoomInputController.__index = RoomInputController

local TOUCH_PAN_THRESHOLD_PX = 10

local function handlePrimaryTap(self: ControllerState, sx: number, sy: number)
	local ghost = self._renderer:getPlacementGhost()

	-- Placement / Move Ghost Mode takes top priority on tap/left-click
	if ghost ~= nil then
		local tx, ty = self._renderer:pickTileAtScreen(sx, sy)
		if tx ~= nil and ty ~= nil then
			self._callbacks.onGhostConfirm(ghost.mode, ghost.itemId, tx, ty, ghost.dir, ghost.valid)
		else
			self._callbacks.onGhostCancel()
		end
		return
	end

	-- Priority 1: Avatar click selection
	local hitUserId = self._renderer:pickAvatarAtScreen(sx, sy)
	if hitUserId ~= nil then
		self._callbacks.onAvatarClicked(hitUserId)
		return
	end

	-- Priority 2: Furni click selection (with double-click/double-tap quick toggle!)
	local pickedTx, pickedTy = self._renderer:pickTileAtScreen(sx, sy)
	local hitFurniId = self._renderer:pickFurniAtScreen(sx, sy)
	if hitFurniId ~= nil then
		local now = os.clock()
		local isDouble = (self._lastFurniClickId == hitFurniId) and ((now - self._lastFurniClickAt) <= 0.42)
		self._lastFurniClickId = hitFurniId
		self._lastFurniClickAt = now
		self._callbacks.onFurniClicked(hitFurniId, isDouble)
		-- Rugs: always walk to the EXACT tile clicked!
		-- Seats/beds: walk to the exact clicked tile if inside footprint, otherwise closest footprint tile (e.g. backrest click).
		local inspect = self._renderer:getFurniInspectData(hitFurniId)
		if inspect ~= nil and inspect.def ~= nil and (inspect.def.canSit or inspect.def.canLay or inspect.def.isRug) then
			local footprint = FurniPlacement.getFootprintTiles(
				inspect.x,
				inspect.y,
				inspect.def.width,
				inspect.def.length,
				inspect.dir
			)
			if inspect.def.isRug and pickedTx ~= nil and pickedTy ~= nil then
				self._callbacks.onTileClicked(pickedTx, pickedTy)
				return
			end
			if pickedTx ~= nil and pickedTy ~= nil then
				for _, cell in ipairs(footprint) do
					if cell.x == pickedTx and cell.y == pickedTy then
						self._callbacks.onTileClicked(pickedTx, pickedTy)
						return
					end
				end
			end
			local stageX, stageY = self._renderer:screenToStage(sx, sy)
			local bestTx = inspect.x
			local bestTy = inspect.y
			local bestDistSq = math.huge
			for _, cell in ipairs(footprint) do
				local cx, cy = IsoCoord.gridToStage(cell.x, cell.y, inspect.z or 0)
				local dx = stageX - cx
				local dy = stageY - cy
				local dSq = dx * dx + dy * dy
				if dSq < bestDistSq then
					bestDistSq = dSq
					bestTx = cell.x
					bestTy = cell.y
				end
			end
			self._callbacks.onTileClicked(bestTx, bestTy)
		end
		return
	end

	-- Priority 3: Tile / doorway click (walks to the exact tile highlighted under the cursor!)
	if pickedTx ~= nil and pickedTy ~= nil then
		local doorX, doorY = self._renderer:getDoorTile()
		if doorX == pickedTx and doorY == pickedTy then
			self._callbacks.onDoorClicked(pickedTx, pickedTy)
		else
			self._callbacks.onTileClicked(pickedTx, pickedTy)
		end
	else
		self._callbacks.onEmptyClicked()
	end
end

function RoomInputController.new(
	renderer: any,
	camera: any,
	callbacks: InputCallbacks
): InputControllerInstance
	local self: ControllerState = {
		_renderer = renderer,
		_camera = camera,
		_callbacks = callbacks,
		_enabled = true,
		_isDragging = false,
		_lastDragPos = nil,
		_touchStartPos = nil,
		_touchLastPos = nil,
		_touchPanned = false,
		_lastFurniClickId = nil,
		_lastFurniClickAt = 0,
		_connections = {},
	}

	table.insert(
		self._connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, gameProcessed: boolean)
			if gameProcessed or not self._enabled then
				return
			end

			local ghost = self._renderer:getPlacementGhost()

			if input.UserInputType == Enum.UserInputType.Keyboard then
				if input.KeyCode == Enum.KeyCode.Z then
					local nextZoom = self._renderer:toggleZoom()
					self._callbacks.onZoomToggled(nextZoom)
				elseif ghost ~= nil and input.KeyCode == Enum.KeyCode.R then
					self._callbacks.onGhostRotate()
				elseif ghost ~= nil and input.KeyCode == Enum.KeyCode.Escape then
					self._callbacks.onGhostCancel()
				end
				return
			end

			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				local sx, sy = toViewportScreenPos(input.Position, true)
				handlePrimaryTap(self, sx, sy)
			elseif input.UserInputType == Enum.UserInputType.Touch then
				local p = Vector2.new(input.Position.X, input.Position.Y)
				self._touchStartPos = p
				self._touchLastPos = p
				self._touchPanned = false
			elseif
				input.UserInputType == Enum.UserInputType.MouseButton2
				or input.UserInputType == Enum.UserInputType.MouseButton3
			then
				if ghost ~= nil and input.UserInputType == Enum.UserInputType.MouseButton2 then
					self._callbacks.onGhostCancel()
					return
				end
				self._isDragging = true
				self._lastDragPos = Vector2.new(input.Position.X, input.Position.Y)
			end
		end)
	)

	table.insert(
		self._connections,
		UserInputService.InputChanged:Connect(function(input: InputObject, gameProcessed: boolean)
			if not self._enabled then
				return
			end
			if input.UserInputType == Enum.UserInputType.MouseMovement then
				local pos = input.Position
				if self._isDragging and self._lastDragPos ~= nil then
					local dx = pos.X - self._lastDragPos.X
					local dy = pos.Y - self._lastDragPos.Y
					self._camera:panBy(dx, dy)
					self._lastDragPos = Vector2.new(pos.X, pos.Y)
				elseif not gameProcessed then
					local sx, sy = toViewportScreenPos(pos, true)
					local tx, ty = self._renderer:pickTileAtScreen(sx, sy)
					self._renderer:setHoverTile(tx, ty)
				else
					self._renderer:setHoverTile(nil, nil)
				end
			elseif input.UserInputType == Enum.UserInputType.Touch and self._touchStartPos ~= nil and self._touchLastPos ~= nil then
				local pos = Vector2.new(input.Position.X, input.Position.Y)
				local totalDx = pos.X - self._touchStartPos.X
				local totalDy = pos.Y - self._touchStartPos.Y
				if not self._touchPanned and (totalDx * totalDx + totalDy * totalDy) >= (TOUCH_PAN_THRESHOLD_PX * TOUCH_PAN_THRESHOLD_PX) then
					self._touchPanned = true
				end
				if self._touchPanned then
					local dx = pos.X - self._touchLastPos.X
					local dy = pos.Y - self._touchLastPos.Y
					self._camera:panBy(dx, dy)
				end
				self._touchLastPos = pos
			end
		end)
	)

	table.insert(
		self._connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.MouseButton2
				or input.UserInputType == Enum.UserInputType.MouseButton3
			then
				self._isDragging = false
				self._lastDragPos = nil
			elseif input.UserInputType == Enum.UserInputType.Touch then
				local wasTap = (self._touchStartPos ~= nil) and (not self._touchPanned) and self._enabled
				self._touchStartPos = nil
				self._touchLastPos = nil
				self._touchPanned = false
				if wasTap then
					local sx, sy = toViewportScreenPos(input.Position)
					handlePrimaryTap(self, sx, sy)
				end
			end
		end)
	)

	setmetatable(self :: any, RoomInputController)
	return (self :: any) :: InputControllerInstance
end

function RoomInputController.setEnabled(self: ControllerState, enabled: boolean)
	self._enabled = enabled
	if not enabled then
		self._isDragging = false
		self._lastDragPos = nil
		self._renderer:setHoverTile(nil, nil)
	end
end

function RoomInputController.destroy(self: ControllerState)
	for _, conn in self._connections do
		conn:Disconnect()
	end
	table.clear(self._connections)
end

return RoomInputController
