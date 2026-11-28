--!strict
--[[
	OccupancyGrid.luau
	Authoritative room tile state grid tracking:
	- Base floor height (from ParsedHeightmap)
	- Effective walkable elevation (floor + stacked walkable/seat furniture)
	- Tile walkability state: "void" | "open" | "seat" | "lay" | "blocked"
	- Avatar occupants per tile (supports collision blocking & multi-avatar door entry)
]]

local HeightmapParser = require("../Room/HeightmapParser")

export type TileWalkState = "void" | "open" | "seat" | "lay" | "blocked"

export type TileCell = {
	x: number,
	y: number,
	baseZ: number,
	effectiveZ: number,
	walkState: TileWalkState,
	placeable: boolean,
	occupants: { [number]: boolean }, -- userId -> true
	occupantCount: number,
}

export type OccupancyGridInstance = {
	width: number,
	height: number,
	allowAvatarOverlap: boolean,
	getCell: (self: OccupancyGridInstance, x: number, y: number) -> TileCell?,
	isWalkable: (self: OccupancyGridInstance, x: number, y: number, isGoal: boolean, ignoreUserId: number?) -> boolean,
	getEffectiveZ: (self: OccupancyGridInstance, x: number, y: number) -> number?,
	setTileWalkState: (self: OccupancyGridInstance, x: number, y: number, state: TileWalkState, effectiveZ: number?) -> (),
	addOccupant: (self: OccupancyGridInstance, x: number, y: number, userId: number) -> (),
	removeOccupant: (self: OccupancyGridInstance, x: number, y: number, userId: number) -> (),
	moveOccupant: (self: OccupancyGridInstance, oldX: number, oldY: number, newX: number, newY: number, userId: number) -> (),
	resetFromHeightmap: (self: OccupancyGridInstance, heightmap: HeightmapParser.ParsedHeightmap) -> (),
}

type OccupancyGridState = {
	width: number,
	height: number,
	allowAvatarOverlap: boolean,
	_doorX: number?,
	_doorY: number?,
	_cells: { [number]: { [number]: TileCell } },
}

local OccupancyGrid = {}
OccupancyGrid.__index = OccupancyGrid

function OccupancyGrid.new(heightmap: HeightmapParser.ParsedHeightmap, doorX: number?, doorY: number?): OccupancyGridInstance
	local self: OccupancyGridState = {
		width = heightmap.width,
		height = heightmap.height,
		allowAvatarOverlap = false,
		_doorX = doorX,
		_doorY = doorY,
		_cells = {},
	}
	setmetatable(self :: any, OccupancyGrid)
	OccupancyGrid.resetFromHeightmap(self, heightmap)
	return (self :: any) :: OccupancyGridInstance
end

function OccupancyGrid.resetFromHeightmap(self: OccupancyGridState, heightmap: HeightmapParser.ParsedHeightmap)
	self.width = heightmap.width
	self.height = heightmap.height
	table.clear(self._cells)

	for y = 0, heightmap.height - 1 do
		local row: { [number]: TileCell } = {}
		for x = 0, heightmap.width - 1 do
			local h = heightmap:getHeight(x, y)
			if h ~= nil then
				row[x] = {
					x = x,
					y = y,
					baseZ = h,
					effectiveZ = h,
					walkState = "open",
					placeable = heightmap:isPlaceable(x, y),
					occupants = {},
					occupantCount = 0,
				}
			else
				row[x] = {
					x = x,
					y = y,
					baseZ = -1,
					effectiveZ = -1,
					walkState = "void",
					placeable = false,
					occupants = {},
					occupantCount = 0,
				}
			end
		end
		self._cells[y] = row
	end
end

function OccupancyGrid.getCell(self: OccupancyGridState, x: number, y: number): TileCell?
	if x < 0 or y < 0 or x >= self.width or y >= self.height then
		return nil
	end
	local row = self._cells[y]
	if row == nil then
		return nil
	end
	return row[x]
end

function OccupancyGrid.getEffectiveZ(self: OccupancyGridState, x: number, y: number): number?
	local cell = OccupancyGrid.getCell(self, x, y)
	if cell == nil or cell.walkState == "void" then
		return nil
	end
	return cell.effectiveZ
end

function OccupancyGrid.setTileWalkState(self: OccupancyGridState, x: number, y: number, state: TileWalkState, effectiveZ: number?)
	local cell = OccupancyGrid.getCell(self, x, y)
	if cell == nil then
		return
	end
	cell.walkState = state
	if effectiveZ ~= nil then
		cell.effectiveZ = effectiveZ
	end
end

function OccupancyGrid.addOccupant(self: OccupancyGridState, x: number, y: number, userId: number)
	local cell = OccupancyGrid.getCell(self, x, y)
	if cell == nil then
		return
	end
	if not cell.occupants[userId] then
		cell.occupants[userId] = true
		cell.occupantCount += 1
	end
end

function OccupancyGrid.removeOccupant(self: OccupancyGridState, x: number, y: number, userId: number)
	local cell = OccupancyGrid.getCell(self, x, y)
	if cell == nil then
		return
	end
	if cell.occupants[userId] then
		cell.occupants[userId] = nil
		cell.occupantCount = math.max(0, cell.occupantCount - 1)
	end
end

function OccupancyGrid.moveOccupant(self: OccupancyGridState, oldX: number, oldY: number, newX: number, newY: number, userId: number)
	if oldX == newX and oldY == newY then
		return
	end
	OccupancyGrid.removeOccupant(self, oldX, oldY, userId)
	OccupancyGrid.addOccupant(self, newX, newY, userId)
end

--[[
	Classic Habbo walkability check:
	- Void / blocked tiles are never walkable.
	- Seat / lay tiles are walkable ONLY when they are the final destination (isGoal == true).
	- Occupied tiles block walking unless allowAvatarOverlap is true, or it is the door tile,
	  or the sole occupant is ignoreUserId (the moving avatar itself).
]]
function OccupancyGrid.isWalkable(
	self: OccupancyGridState,
	x: number,
	y: number,
	isGoal: boolean,
	ignoreUserId: number?
): boolean
	local cell = OccupancyGrid.getCell(self, x, y)
	if cell == nil then
		return false
	end

	local state = cell.walkState
	if state == "void" or state == "blocked" then
		return false
	end
	if (state == "seat" or state == "lay") and not isGoal then
		return false
	end

	-- Door tile permits multiple avatars spawning/exiting without deadlocking the entrance
	local isDoorTile = (self._doorX ~= nil and self._doorY ~= nil and x == self._doorX and y == self._doorY)
	if not self.allowAvatarOverlap and not isDoorTile and cell.occupantCount > 0 then
		if ignoreUserId ~= nil and cell.occupantCount == 1 and cell.occupants[ignoreUserId] then
			return true
		end
		return false
	end

	return true
end

return OccupancyGrid
