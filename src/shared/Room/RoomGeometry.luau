--!strict
--[[
	RoomGeometry.luau
	Builds deterministic floor tile, stair riser, wall segment, door alcove,
	and pixel-bounding-box descriptors from a ParsedHeightmap and door metadata.
	Pure Luau — zero Roblox GUI dependencies, 100% unit-testable.
]]

local Constants = require("../Config/Constants")
local IsoCoord = require("../Isometric/IsoCoord")
local HeightmapParser = require("./HeightmapParser")

export type FloorTileDesc = {
	x: number,
	y: number,
	z: number,
	isDoor: boolean,
	placeable: boolean,
	stageX: number,
	stageY: number,
	-- Whether this tile is a 4-step staircase descending from an upper back neighbor (z + 1)
	-- "x": climbs up toward (x-1, y), descends down-right (+X) -> uses `stair_left`
	-- "y": climbs up toward (x, y-1), descends down-left (+Y)  -> uses `stair_right`
	stairDir: "none" | "x" | "y",
	-- Whether exposed vertical floor slab edges should be drawn on SE (+Y) / SW (+X) sides
	drawLeftEdge: boolean, -- Exposed +Y (bottom-left) edge
	drawRightEdge: boolean, -- Exposed +X (bottom-right) edge
	leftDropHeight: number, -- Elevation drop to (x, y+1) or 0 if void
	rightDropHeight: number, -- Elevation drop to (x+1, y) or 0 if void
}

export type WallSegmentDesc = {
	side: "left" | "right" | "corner",
	x: number,
	y: number,
	z: number,
	isDoorCutout: boolean,
	stageX: number,
	stageY: number,
}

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

export type BuiltRoomGeometry = {
	scale: number,
	maxZ: number,
	tiles: { FloorTileDesc },
	walls: { WallSegmentDesc },
	bounds: StageBounds,
}

local RoomGeometry = {}

function RoomGeometry.build(
	heightmap: HeightmapParser.ParsedHeightmap,
	doorX: number,
	doorY: number,
	scale: number?
): BuiltRoomGeometry
	local s = scale or Constants.SCALE_LARGE
	local tileW, tileH = IsoCoord.getMetrics(s)
	local halfW = tileW * 0.5
	local halfH = tileH * 0.5
	local wallH = if s == Constants.SCALE_SMALL
		then math.round(Constants.WALL_HEIGHT * 0.5)
		else Constants.WALL_HEIGHT
	local floorThick = if s == Constants.SCALE_SMALL
		then math.round(Constants.FLOOR_THICKNESS * 0.5)
		else Constants.FLOOR_THICKNESS

	local tiles: { FloorTileDesc } = {}
	local walls: { WallSegmentDesc } = {}

	local minX = math.huge
	local maxX = -math.huge
	local minY = math.huge
	local maxY = -math.huge
	local maxFloorZ = 0

	local function includePoint(px: number, py: number)
		if px < minX then
			minX = px
		end
		if px > maxX then
			maxX = px
		end
		if py < minY then
			minY = py
		end
		if py > maxY then
			maxY = py
		end
	end

	-- Pre-pass: determine room maxZ and exact outer-back silhouette (leftmost non-door tile per row,
	-- topmost non-door tile per column). Authentic Habbo rooms ONLY generate walls along the exterior
	-- back silhouette — NEVER sprouting view-blocking walls inside moats (model_n), split wings
	-- (model_l), terraced stair voids (model_p/q/r), or the 3-tier Colosseum arena (model_t)!
	local rowMinX: { [number]: number } = {}
	local colMinY: { [number]: number } = {}
	for y = 0, heightmap.height - 1 do
		for x = 0, heightmap.width - 1 do
			local z = heightmap:getHeight(x, y)
			if z ~= nil then
				if z > maxFloorZ then
					maxFloorZ = z
				end
				local isDoor = (x == doorX and y == doorY)
				if not isDoor then
					if rowMinX[y] == nil or x < rowMinX[y] then
						rowMinX[y] = x
					end
					if colMinY[x] == nil or y < colMinY[x] then
						colMinY[x] = y
					end
				end
			end
		end
	end

	local zStepPx = if s == Constants.SCALE_SMALL then 16 else 32

	-- Iterate in back-to-front order (y, then x)
	for y = 0, heightmap.height - 1 do
		for x = 0, heightmap.width - 1 do
			local z = heightmap:getHeight(x, y)
			if z ~= nil then
				local isDoor = (x == doorX and y == doorY)
				local sx, sy = IsoCoord.gridToStageRounded(x, y, z, s)

				local southZ = heightmap:getHeight(x, y + 1) -- +Y is down-left
				local eastZ = heightmap:getHeight(x + 1, y) -- +X is down-right
				local westZ = heightmap:getHeight(x - 1, y) -- -X (behind top-left edge)
				local northZ = heightmap:getHeight(x, y - 1) -- -Y (behind top-right edge)

				local stairDir: "none" | "x" | "y" = "none"
				if not isDoor then
					local climbsWest = (westZ ~= nil and westZ == z + 1)
					local climbsNorth = (northZ ~= nil and northZ == z + 1)
					if climbsWest and not climbsNorth then
						stairDir = "x"
					elseif climbsNorth and not climbsWest then
						stairDir = "y"
					elseif climbsWest and climbsNorth then
						stairDir = "x"
					end
				end

				local drawLeftEdge = (southZ == nil) or (southZ < z)
				local drawRightEdge = (eastZ == nil) or (eastZ < z)
				local leftDrop = if southZ ~= nil and southZ < z then (z - southZ) else 0
				local rightDrop = if eastZ ~= nil and eastZ < z then (z - eastZ) else 0

				table.insert(tiles, {
					x = x,
					y = y,
					z = z,
					isDoor = isDoor,
					placeable = heightmap:isPlaceable(x, y) and not isDoor,
					stageX = sx,
					stageY = sy,
					stairDir = stairDir,
					drawLeftEdge = drawLeftEdge,
					drawRightEdge = drawRightEdge,
					leftDropHeight = leftDrop,
					rightDropHeight = rightDrop,
				})

				includePoint(sx - halfW, sy - halfH)
				includePoint(sx + halfW, sy + halfH + floorThick)

				-- Wall detection along the two exterior back edges (-X = top-left wall, -Y = top-right wall)
				-- Never generate exterior walls on the recessed door tile itself.
				if not isDoor then
					local westIsDoor = ((x - 1) == doorX and y == doorY)
					local northIsDoor = (x == doorX and (y - 1) == doorY)

					local needsLeftWall = westIsDoor or (x == rowMinX[y])
					local needsRightWall = northIsDoor or (y == colMinY[x])
					local wallExtraH = math.max(0, maxFloorZ - z) * zStepPx

					if needsLeftWall then
						local wallLeft: WallSegmentDesc = {
							side = "left",
							x = x,
							y = y,
							z = z,
							isDoorCutout = westIsDoor,
							stageX = sx,
							stageY = sy,
						}
						table.insert(walls, wallLeft)
						includePoint(sx - halfW - Constants.WALL_THICKNESS, sy - halfH - wallH - wallExtraH)
					end

					if needsRightWall then
						local wallRight: WallSegmentDesc = {
							side = "right",
							x = x,
							y = y,
							z = z,
							isDoorCutout = northIsDoor,
							stageX = sx,
							stageY = sy,
						}
						table.insert(walls, wallRight)
						includePoint(sx + halfW + Constants.WALL_THICKNESS, sy - halfH - wallH - wallExtraH)
					end

					if needsLeftWall and needsRightWall then
						local wallCorner: WallSegmentDesc = {
							side = "corner",
							x = x,
							y = y,
							z = z,
							isDoorCutout = false,
							stageX = sx,
							stageY = sy,
						}
						table.insert(walls, wallCorner)
					end
				end
			end
		end
	end

	-- Sort tiles strictly back-to-front by (x + y, z)
	table.sort(tiles, function(a: FloorTileDesc, b: FloorTileDesc): boolean
		local da = a.x + a.y
		local db = b.x + b.y
		if da ~= db then
			return da < db
		end
		if a.z ~= b.z then
			return a.z < b.z
		end
		return a.x < b.x
	end)

	-- Sort walls back-to-front by (x + y, corner first)
	table.sort(walls, function(a: WallSegmentDesc, b: WallSegmentDesc): boolean
		local da = a.x + a.y
		local db = b.x + b.y
		if da ~= db then
			return da < db
		end
		if a.side ~= b.side then
			return a.side < b.side
		end
		return a.x < b.x
	end)

	if #tiles == 0 then
		minX, maxX, minY, maxY = 0, 0, 0, 0
	end

	local bounds: StageBounds = {
		minX = minX,
		maxX = maxX,
		minY = minY,
		maxY = maxY,
		centerX = math.round((minX + maxX) * 0.5),
		centerY = math.round((minY + maxY) * 0.5),
		width = maxX - minX,
		height = maxY - minY,
	}

	return {
		scale = s,
		maxZ = maxFloorZ,
		tiles = tiles,
		walls = walls,
		bounds = bounds,
	}
end

return table.freeze(RoomGeometry)
