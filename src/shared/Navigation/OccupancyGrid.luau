--!strict
--[[
	OccupancyGrid.luau
	Per-room authoritative walkability, elevation, seat/bed, rug/gate, and avatar occupancy grid.
	Shared by server pathfinding and client interaction preview (Milestones 1–3).
]]

local Constants = require("../Config/Constants")
local HeightmapParser = require("../Room/HeightmapParser")
local FurniCatalog = require("../Furniture/FurniCatalog")
local FurniPlacement = require("../Furniture/FurniPlacement")

export type TileInteraction = {
	kind: "floor" | "seat" | "lay",
	z: number,
	dir: number?,
}

export type OccupancyGridInstance = {
	width: number,
	height: number,
	doorX: number,
	doorY: number,
	isInBounds: (self: OccupancyGridInstance, x: number, y: number) -> boolean,
	getFloorHeight: (self: OccupancyGridInstance, x: number, y: number) -> number?,
	getEffectiveZ: (self: OccupancyGridInstance, x: number, y: number) -> number?,
	getTileInteraction: (self: OccupancyGridInstance, x: number, y: number) -> TileInteraction?,
	setTileBlocked: (self: OccupancyGridInstance, x: number, y: number, blocked: boolean, zOverride: number?) -> (),
	setTileSeat: (self: OccupancyGridInstance, x: number, y: number, isSeat: boolean, seatZ: number?, seatDir: number?) -> (),
	rebuildFurniture: (self: OccupancyGridInstance, placedItems: { [string]: FurniPlacement.PlacedFurniLike }) -> (),
	addOccupant: (self: OccupancyGridInstance, x: number, y: number, userId: number) -> (),
	removeOccupant: (self: OccupancyGridInstance, x: number, y: number, userId: number) -> (),
	moveOccupant: (self: OccupancyGridInstance, fromX: number, fromY: number, toX: number, toY: number, userId: number) -> (),
	getOccupantCount: (self: OccupancyGridInstance, x: number, y: number) -> number,
	hasOtherOccupant: (self: OccupancyGridInstance, x: number, y: number, ignoreUserId: number?) -> boolean,
	isWalkable: (self: OccupancyGridInstance, x: number, y: number, isGoal: boolean, ignoreUserId: number?) -> boolean,
	canStepBetween: (
		self: OccupancyGridInstance,
		fromX: number,
		fromY: number,
		toX: number,
		toY: number,
		isGoal: boolean,
		ignoreUserId: number?
	) -> boolean,
}

type TileCell = {
	floorZ: number, -- Constants.TILE_VOID (-1) if void
	effectiveZ: number,
	blocked: boolean,
	isSeat: boolean,
	isLay: boolean,
	interactDir: number?,
	occupants: { [number]: boolean },
	occupantCount: number,
}

type OccupancyState = {
	width: number,
	height: number,
	doorX: number,
	doorY: number,
	_cells: { [number]: { [number]: TileCell } },
}

local OccupancyGrid = {}
OccupancyGrid.__index = OccupancyGrid

function OccupancyGrid.new(
	heightmap: HeightmapParser.ParsedHeightmap,
	doorX: number,
	doorY: number
): OccupancyGridInstance
	local cells: { [number]: { [number]: TileCell } } = {}
	for y = 0, heightmap.height - 1 do
		local row: { [number]: TileCell } = {}
		for x = 0, heightmap.width - 1 do
			local h = heightmap:getHeight(x, y)
			local floorZ = if h ~= nil then h else Constants.TILE_VOID
			row[x] = {
				floorZ = floorZ,
				effectiveZ = floorZ,
				blocked = false,
				isSeat = false,
				isLay = false,
				interactDir = nil,
				occupants = {},
				occupantCount = 0,
			}
		end
		cells[y] = row
	end

	local self: OccupancyState = {
		width = heightmap.width,
		height = heightmap.height,
		doorX = doorX,
		doorY = doorY,
		_cells = cells,
	}
	setmetatable(self :: any, OccupancyGrid)
	return (self :: any) :: OccupancyGridInstance
end

function OccupancyGrid.isInBounds(self: OccupancyState, x: number, y: number): boolean
	return x >= 0 and x < self.width and y >= 0 and y < self.height
end

local function getCell(self: OccupancyState, x: number, y: number): TileCell?
	if x < 0 or x >= self.width or y < 0 or y >= self.height then
		return nil
	end
	return self._cells[y][x]
end

function OccupancyGrid.getFloorHeight(self: OccupancyState, x: number, y: number): number?
	local cell = getCell(self, x, y)
	if cell == nil or cell.floorZ == Constants.TILE_VOID then
		return nil
	end
	return cell.floorZ
end

function OccupancyGrid.getEffectiveZ(self: OccupancyState, x: number, y: number): number?
	local cell = getCell(self, x, y)
	if cell == nil or cell.floorZ == Constants.TILE_VOID then
		return nil
	end
	return cell.effectiveZ
end

function OccupancyGrid.getTileInteraction(self: OccupancyState, x: number, y: number): TileInteraction?
	local cell = getCell(self, x, y)
	if cell == nil or cell.floorZ == Constants.TILE_VOID then
		return nil
	end
	if cell.isLay then
		return { kind = "lay", z = cell.effectiveZ, dir = cell.interactDir }
	elseif cell.isSeat then
		return { kind = "seat", z = cell.effectiveZ, dir = cell.interactDir }
	end
	return { kind = "floor", z = cell.effectiveZ, dir = nil }
end

function OccupancyGrid.setTileBlocked(
	self: OccupancyState,
	x: number,
	y: number,
	blocked: boolean,
	zOverride: number?
)
	local cell = getCell(self, x, y)
	if cell == nil or cell.floorZ == Constants.TILE_VOID then
		return
	end
	cell.blocked = blocked
	if zOverride ~= nil then
		cell.effectiveZ = zOverride
	elseif not blocked and not cell.isSeat and not cell.isLay then
		cell.effectiveZ = cell.floorZ
	end
end

function OccupancyGrid.setTileSeat(
	self: OccupancyState,
	x: number,
	y: number,
	isSeat: boolean,
	seatZ: number?,
	seatDir: number?
)
	local cell = getCell(self, x, y)
	if cell == nil or cell.floorZ == Constants.TILE_VOID then
		return
	end
	cell.isSeat = isSeat
	cell.isLay = false
	cell.interactDir = if isSeat then seatDir else nil
	if isSeat and seatZ ~= nil then
		cell.effectiveZ = seatZ
	elseif not isSeat and not cell.blocked then
		cell.effectiveZ = cell.floorZ
	end
end

--[[
	Recomputes all furniture walkability, stack heights, seats, beds, rugs, and open/closed gates
	across the grid cleanly whenever furniture is placed, moved, toggled, or picked up.
]]
function OccupancyGrid.rebuildFurniture(
	self: OccupancyState,
	placedItems: { [string]: FurniPlacement.PlacedFurniLike }
)
	-- 1. Reset furniture overlays while preserving floor heights & current avatar occupants
	for y = 0, self.height - 1 do
		local row = self._cells[y]
		for x = 0, self.width - 1 do
			local cell = row[x]
			cell.effectiveZ = cell.floorZ
			cell.blocked = false
			cell.isSeat = false
			cell.isLay = false
			cell.interactDir = nil
		end
	end

	-- 2. Track highest furni item on each tile (topmost item determines walk/sit/lay/block)
	local topItemZ: { [string]: number } = {}

	for _, item in placedItems do
		local def = FurniCatalog.get(item.defId)
		if def ~= nil then
			local footprint = FurniPlacement.getFootprintTiles(item.x, item.y, def.width, def.length, item.dir)
			local topZ = item.z + def.stackHeight
			local isOpenGate = (def.interactionType == "gate" and item.state == 1)

			for _, ft in footprint do
				local cell = getCell(self, ft.x, ft.y)
				if cell ~= nil and cell.floorZ ~= Constants.TILE_VOID then
					local key = tostring(ft.x) .. "," .. tostring(ft.y)
					local prevTop = topItemZ[key]
					if prevTop == nil or topZ >= prevTop then
						topItemZ[key] = topZ
						if isOpenGate then
							cell.blocked = false
							cell.isSeat = false
							cell.isLay = false
							cell.interactDir = nil
							cell.effectiveZ = item.z
						elseif def.canWalk then
							cell.blocked = false
							cell.isSeat = false
							cell.isLay = false
							cell.interactDir = nil
							cell.effectiveZ = topZ
						elseif def.canLay then
							cell.blocked = false
							cell.isSeat = false
							cell.isLay = true
							cell.interactDir = item.dir
							cell.effectiveZ = item.z + 0.45
						elseif def.canSit then
							cell.blocked = false
							cell.isSeat = true
							cell.isLay = false
							cell.interactDir = item.dir
							cell.effectiveZ = item.z + 0.35
						else
							cell.blocked = true
							cell.isSeat = false
							cell.isLay = false
							cell.interactDir = nil
							cell.effectiveZ = topZ
						end
					end
				end
			end
		end
	end
end

function OccupancyGrid.addOccupant(self: OccupancyState, x: number, y: number, userId: number)
	local cell = getCell(self, x, y)
	if cell == nil then
		return
	end
	if not cell.occupants[userId] then
		cell.occupants[userId] = true
		cell.occupantCount += 1
	end
end

function OccupancyGrid.removeOccupant(self: OccupancyState, x: number, y: number, userId: number)
	local cell = getCell(self, x, y)
	if cell == nil then
		return
	end
	if cell.occupants[userId] then
		cell.occupants[userId] = nil
		cell.occupantCount = math.max(0, cell.occupantCount - 1)
	end
end

function OccupancyGrid.moveOccupant(
	self: OccupancyState,
	fromX: number,
	fromY: number,
	toX: number,
	toY: number,
	userId: number
)
	OccupancyGrid.removeOccupant(self, fromX, fromY, userId)
	OccupancyGrid.addOccupant(self, toX, toY, userId)
end

function OccupancyGrid.getOccupantCount(self: OccupancyState, x: number, y: number): number
	local cell = getCell(self, x, y)
	if cell == nil then
		return 0
	end
	return cell.occupantCount
end

function OccupancyGrid.hasOtherOccupant(
	self: OccupancyState,
	x: number,
	y: number,
	ignoreUserId: number?
): boolean
	local cell = getCell(self, x, y)
	if cell == nil then
		return false
	end
	if cell.occupantCount == 0 then
		return false
	end
	if ignoreUserId ~= nil and cell.occupantCount == 1 and cell.occupants[ignoreUserId] then
		return false
	end
	return true
end

function OccupancyGrid.isWalkable(
	self: OccupancyState,
	x: number,
	y: number,
	isGoal: boolean,
	ignoreUserId: number?
): boolean
	local cell = getCell(self, x, y)
	if cell == nil or cell.floorZ == Constants.TILE_VOID then
		return false
	end
	if cell.blocked then
		return false
	end
	-- Classic Habbo rule: seats and beds are walkable ONLY as the final goal tile
	if (cell.isSeat or cell.isLay) and not isGoal then
		return false
	end
	-- Classic Habbo rule: doorway tile permits overlapping arrivals
	if x == self.doorX and y == self.doorY then
		return true
	end
	if OccupancyGrid.hasOtherOccupant(self, x, y, ignoreUserId) then
		return false
	end
	return true
end

function OccupancyGrid.canStepBetween(
	self: OccupancyState,
	fromX: number,
	fromY: number,
	toX: number,
	toY: number,
	isGoal: boolean,
	ignoreUserId: number?
): boolean
	local fromCell = getCell(self, fromX, fromY)
	local toCell = getCell(self, toX, toY)
	if fromCell == nil or toCell == nil then
		return false
	end
	if fromCell.floorZ == Constants.TILE_VOID or toCell.floorZ == Constants.TILE_VOID then
		return false
	end
	if not OccupancyGrid.isWalkable(self, toX, toY, isGoal, ignoreUserId) then
		return false
	end

	local dz = toCell.effectiveZ - fromCell.effectiveZ
	if dz > Constants.MAX_STEP_UP + 1e-4 then
		return false
	end
	if -dz > Constants.MAX_STEP_DOWN + 1e-4 then
		return false
	end

	-- Strict Habbo diagonal corner-blocking + elevation safety on both orthogonal corners
	local dx = toX - fromX
	local dy = toY - fromY
	if dx ~= 0 and dy ~= 0 then
		local adj1 = OccupancyGrid.isWalkable(self, fromX + dx, fromY, false, ignoreUserId)
		local adj2 = OccupancyGrid.isWalkable(self, fromX, fromY + dy, false, ignoreUserId)
		if not adj1 or not adj2 then
			return false
		end
		local s1z = OccupancyGrid.getEffectiveZ(self, fromX + dx, fromY)
		local s2z = OccupancyGrid.getEffectiveZ(self, fromX, fromY + dy)
		local cz = fromCell.effectiveZ
		local nz = toCell.effectiveZ
		local s1Reachable = s1z ~= nil
			and (s1z - cz) <= Constants.MAX_STEP_UP + 1e-4
			and (s1z - cz) >= -(Constants.MAX_STEP_DOWN + 1e-4)
			and (nz - s1z) <= Constants.MAX_STEP_UP + 1e-4
			and (nz - s1z) >= -(Constants.MAX_STEP_DOWN + 1e-4)
		local s2Reachable = s2z ~= nil
			and (s2z - cz) <= Constants.MAX_STEP_UP + 1e-4
			and (s2z - cz) >= -(Constants.MAX_STEP_DOWN + 1e-4)
			and (nz - s2z) <= Constants.MAX_STEP_UP + 1e-4
			and (nz - s2z) >= -(Constants.MAX_STEP_DOWN + 1e-4)
		if not s1Reachable or not s2Reachable then
			return false
		end
	end

	return true
end

return OccupancyGrid
