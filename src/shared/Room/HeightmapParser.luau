--!strict
--[[
	HeightmapParser.luau
	Parses classic Habbo Release 7 ASCII room heightmaps matching
	hh_room/Cast External ParentScript 7 - Room Geometry Class.ls (`loadHeightMap`):
	  'x'      -> void tile (not walkable, not placeable)
	  'y'      -> walkable tile at height 0, non-placeable (door / entry alcove)
	  'A'..'H' -> walkable tile at height 0..7, non-placeable (stairs / special)
	  '0'..'9' -> walkable & placeable floor tile at height 0..9
	  'a'..'z' (excluding 'x','y') -> extended heights 10..35 (forward-compatible)
]]

local Constants = require("../Config/Constants")

export type ParsedHeightmap = {
	width: number, -- Columns (X axis: 0 .. width-1)
	height: number, -- Rows    (Y axis: 0 .. height-1)
	tiles: { [number]: { [number]: number } }, -- [y][x] -> elevation >= 0, or TILE_VOID (-1)
	placeable: { [number]: { [number]: boolean } }, -- [y][x] -> whether furniture can be placed
	walkableCount: number,
	minElevation: number,
	maxElevation: number,
	distinctHeightsDesc: { number }, -- Sorted descending for front-to-back IsoCoord.pickTile
	getHeight: (self: ParsedHeightmap, x: number, y: number) -> number?,
	isVoid: (self: ParsedHeightmap, x: number, y: number) -> boolean,
	isPlaceable: (self: ParsedHeightmap, x: number, y: number) -> boolean,
}

local HeightmapParser = {}

local function decodeChar(ch: string): (number, boolean)
	if ch == "x" or ch == "X" or ch == " " then
		return Constants.TILE_VOID, false
	elseif ch == "y" then
		-- V7: 'y' = height 0, placeMap = 100000 (non-placeable door/entry tile)
		return 0, false
	end

	local byte = string.byte(ch)
	if byte >= 48 and byte <= 57 then
		-- '0'..'9' -> height 0..9, placeable
		return byte - 48, true
	elseif byte >= 65 and byte <= 72 then
		-- V7: 'A'..'H' -> height 0..7, non-placeable
		return byte - 65, false
	elseif byte >= 97 and byte <= 122 then
		-- Extended lowercase 'a'..'z' (excluding x, y handled above) -> height 10..35
		return 10 + (byte - 97), true
	end

	return Constants.TILE_VOID, false
end

function HeightmapParser.parse(raw: string): ParsedHeightmap
	local lines: { string } = {}
	for line in string.gmatch(raw, "[^\r\n]+") do
		if #line > 0 then
			table.insert(lines, line)
		end
	end

	local rowCount = #lines
	local maxCols = 0
	for i = 1, rowCount do
		if #lines[i] > maxCols then
			maxCols = #lines[i]
		end
	end

	local tiles: { [number]: { [number]: number } } = {}
	local placeable: { [number]: { [number]: boolean } } = {}
	local heightSet: { [number]: boolean } = {}
	local walkableCount = 0
	local minElev = math.huge
	local maxElev = -math.huge

	for y = 0, rowCount - 1 do
		local line = lines[y + 1]
		local rowTiles: { [number]: number } = {}
		local rowPlace: { [number]: boolean } = {}
		for x = 0, maxCols - 1 do
			local ch = if x + 1 <= #line then string.sub(line, x + 1, x + 1) else "x"
			local elev, canPlace = decodeChar(ch)
			rowTiles[x] = elev
			rowPlace[x] = canPlace
			if elev ~= Constants.TILE_VOID then
				walkableCount += 1
				heightSet[elev] = true
				if elev < minElev then
					minElev = elev
				end
				if elev > maxElev then
					maxElev = elev
				end
			end
		end
		tiles[y] = rowTiles
		placeable[y] = rowPlace
	end

	if walkableCount == 0 then
		minElev = 0
		maxElev = 0
	end

	local distinctHeightsDesc: { number } = {}
	for h in heightSet do
		table.insert(distinctHeightsDesc, h)
	end
	table.sort(distinctHeightsDesc, function(a: number, b: number): boolean
		return a > b
	end)

	local parsed: ParsedHeightmap = {
		width = maxCols,
		height = rowCount,
		tiles = tiles,
		placeable = placeable,
		walkableCount = walkableCount,
		minElevation = minElev,
		maxElevation = maxElev,
		distinctHeightsDesc = distinctHeightsDesc,
		getHeight = function(self: ParsedHeightmap, x: number, y: number): number?
			if x < 0 or y < 0 or x >= self.width or y >= self.height then
				return nil
			end
			local row = self.tiles[y]
			if row == nil then
				return nil
			end
			local h = row[x]
			if h == nil or h == Constants.TILE_VOID then
				return nil
			end
			return h
		end,
		isVoid = function(self: ParsedHeightmap, x: number, y: number): boolean
			return self:getHeight(x, y) == nil
		end,
		isPlaceable = function(self: ParsedHeightmap, x: number, y: number): boolean
			if x < 0 or y < 0 or x >= self.width or y >= self.height then
				return false
			end
			local row = self.placeable[y]
			return row ~= nil and row[x] == true
		end,
	}

	return parsed
end

return table.freeze(HeightmapParser)
