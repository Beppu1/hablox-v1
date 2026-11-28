--!strict
--[[
	IsoCoord.luau
	Single source of truth for Habbo 2:1 dimetric isometric coordinates.
	All rendering, picking, navigation, furniture placement, and depth sorting
	MUST use this module so no two systems ever diverge on coordinate math.

	Coordinate convention (verified against Habbo Release 7 Room Geometry Class.ls):
	  (0, 0, 0) = Top (North) corner of room heightmap
	  +X        = East  (down-right on screen: +TILE_W/2, +TILE_H/2)
	  +Y        = South (down-left on screen:  -TILE_W/2, +TILE_H/2)
	  +Z        = Up    (upward on screen:     0,         -Z_STEP)

	Returned (stageX, stageY) represents the exact CENTER of the tile's top diamond face.
]]

local Constants = require("../Config/Constants")

export type HeightQuery = (x: number, y: number) -> number?

local IsoCoord = {}

-- 8 classic Habbo directions (clockwise from North = 0)
export type DirectionVector = { dx: number, dy: number }

IsoCoord.DIRECTION_VECTORS = table.freeze({
	[0] = table.freeze({ dx = 0, dy = -1 }), -- N  (up-right)
	[1] = table.freeze({ dx = 1, dy = -1 }), -- NE (right)
	[2] = table.freeze({ dx = 1, dy = 0 }), -- E  (down-right)
	[3] = table.freeze({ dx = 1, dy = 1 }), -- SE (down / facing camera)
	[4] = table.freeze({ dx = 0, dy = 1 }), -- S  (down-left; mirrors 2)
	[5] = table.freeze({ dx = -1, dy = 1 }), -- SW (left; mirrors 1)
	[6] = table.freeze({ dx = -1, dy = 0 }), -- W  (up-left; mirrors 0)
	[7] = table.freeze({ dx = -1, dy = -1 }), -- NW (up / facing away)
}) :: { [number]: DirectionVector }

function IsoCoord.getMetrics(scale: number?): (number, number, number)
	local tileW = scale or Constants.TILE_WIDTH
	local tileH = tileW * 0.5
	local zStep = tileW * 0.5
	return tileW, tileH, zStep
end

--[[
	Projects grid coordinates (x, y, z) to stage-local pixel coordinates (stageX, stageY)
	representing the center of the tile's top diamond face.
]]
function IsoCoord.gridToStage(x: number, y: number, z: number, scale: number?): (number, number)
	local tileW, tileH, zStep = IsoCoord.getMetrics(scale)
	local halfW = tileW * 0.5
	local halfH = tileH * 0.5
	local stageX = (x - y) * halfW
	local stageY = (x + y) * halfH - z * zStep
	return stageX, stageY
end

--[[
	Computes the integer-snapped stage pixel position for crisp pixel-art placement.
]]
function IsoCoord.gridToStageRounded(x: number, y: number, z: number, scale: number?): (number, number)
	local sx, sy = IsoCoord.gridToStage(x, y, z, scale)
	return math.round(sx), math.round(sy)
end

--[[
	V7 base scalar depth matching Room Geometry Class.ls:
	tlocz = 1000 * (x + y + 1) + h * 1000
]]
function IsoCoord.baseDepth(x: number, y: number, z: number): number
	return 1000 * (x + y + 1 + z)
end

--[[
	Inverse projection: converts stage-local pixels (stageX, stageY) on elevation plane z
	back into fractional grid coordinates (fx, fy).
]]
function IsoCoord.stageToGridPlane(
	stageX: number,
	stageY: number,
	z: number,
	scale: number?
): (number, number)
	local tileW, tileH, zStep = IsoCoord.getMetrics(scale)
	local halfW = tileW * 0.5
	local halfH = tileH * 0.5
	local adjY = stageY + z * zStep
	local fx = (stageX / halfW + adjY / halfH) * 0.5
	local fy = (adjY / halfH - stageX / halfW) * 0.5
	return fx, fy
end

--[[
	Converts stage-local pixels on elevation plane z to integer tile coordinates (tx, ty).
]]
function IsoCoord.stageToTilePlane(
	stageX: number,
	stageY: number,
	z: number,
	scale: number?
): (number, number)
	local fx, fy = IsoCoord.stageToGridPlane(stageX, stageY, z, scale)
	return math.floor(fx + 0.5), math.floor(fy + 0.5)
end

--[[
	Exact point-in-diamond test for a tile centered at (cx, cy).
]]
function IsoCoord.isPointInTileDiamond(
	px: number,
	py: number,
	cx: number,
	cy: number,
	scale: number?
): boolean
	local tileW, tileH = IsoCoord.getMetrics(scale)
	local halfW = tileW * 0.5
	local halfH = tileH * 0.5
	return (math.abs(px - cx) / halfW + math.abs(py - cy) / halfH) <= 1.0001
end

--[[
	Multi-elevation front-to-back tile picking.
	Because any higher-Z tile projecting onto the same screen pixel is strictly closer
	to the camera along (+X, +Y, +Z), testing distinct heights in descending order
	is mathematically guaranteed to pick the front-most visible tile.

	`heightsDesc`: sorted array of distinct elevations in the room (highest first).
	`getHeightAt`: callback returning the tile's actual elevation (or nil if void).
]]
function IsoCoord.pickTile(
	stageX: number,
	stageY: number,
	heightsDesc: { number },
	getHeightAt: HeightQuery,
	scale: number?
): (number?, number?, number?)
	for _, h in heightsDesc do
		local tx, ty = IsoCoord.stageToTilePlane(stageX, stageY, h, scale)
		local actualH = getHeightAt(tx, ty)
		if actualH ~= nil and math.abs(actualH - h) < 0.001 then
			local cx, cy = IsoCoord.gridToStage(tx, ty, actualH, scale)
			if IsoCoord.isPointInTileDiamond(stageX, stageY, cx, cy, scale) then
				return tx, ty, actualH
			end
		end
	end
	return nil, nil, nil
end

--[[
	Returns the Habbo 0..7 direction from (x1, y1) toward (x2, y2).
	Returns nil if source and target are identical.
]]
function IsoCoord.directionBetween(x1: number, y1: number, x2: number, y2: number): number?
	local dx = x2 - x1
	local dy = y2 - y1
	if dx == 0 and dy == 0 then
		return nil
	end
	local sx = if dx > 0 then 1 elseif dx < 0 then -1 else 0
	local sy = if dy > 0 then 1 elseif dy < 0 then -1 else 0

	if sx == 0 and sy == -1 then
		return 0
	elseif sx == 1 and sy == -1 then
		return 1
	elseif sx == 1 and sy == 0 then
		return 2
	elseif sx == 1 and sy == 1 then
		return 3
	elseif sx == 0 and sy == 1 then
		return 4
	elseif sx == -1 and sy == 1 then
		return 5
	elseif sx == -1 and sy == 0 then
		return 6
	else
		return 7
	end
end

--[[
	Normalizes any integer direction into 0..7.
]]
function IsoCoord.normalizeDirection(dir: number): number
	local m = math.floor(dir) % 8
	if m < 0 then
		m += 8
	end
	return m
end

--[[
	Returns (spriteDirection, isMirrored) matching V7 Human Class EX.ls pFlipList.
]]
function IsoCoord.getMirroredDirection(dir: number): (number, boolean)
	local d = IsoCoord.normalizeDirection(dir)
	return Constants.FLIP_DIRECTION_MAP[d], Constants.IS_MIRRORED_DIRECTION[d]
end

--[[
	Rotates a furniture footprint (width, length) according to Habbo direction (0, 2, 4, 6).
]]
function IsoCoord.rotateFootprint(width: number, length: number, dir: number): (number, number)
	local d = IsoCoord.normalizeDirection(dir)
	if d == 2 or d == 6 then
		return length, width
	end
	return width, length
end

return table.freeze(IsoCoord)
