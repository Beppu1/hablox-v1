--!strict
--[[
	FurniPlacement.luau
	Pure-Luau authoritative furniture placement, multi-tile footprint, rotation, and stacking validator.
	Shared identically by the server (authority) and client (green/red placement ghost preview).
]]

local Constants = require("../Config/Constants")
local IsoCoord = require("../Isometric/IsoCoord")
local HeightmapParser = require("../Room/HeightmapParser")
local FurniCatalog = require("./FurniCatalog")

export type PlacedFurniLike = {
	itemId: string,
	defId: string,
	x: number,
	y: number,
	z: number,
	dir: number,
	state: number,
}

export type AvatarPosLike = {
	x: number,
	y: number,
}

export type FootprintTile = {
	x: number,
	y: number,
}

local FurniPlacement = {}

local HEIGHT_EPS = 1e-3

--[[
	Returns all grid tiles covered by an item at (x, y) with rotated footprint.
]]
function FurniPlacement.getFootprintTiles(
	x: number,
	y: number,
	width: number,
	length: number,
	dir: number
): { FootprintTile }
	local rotW, rotL = IsoCoord.rotateFootprint(width, length, dir)
	local tiles: { FootprintTile } = table.create(rotW * rotL) :: any
	local idx = 1
	for dx = 0, rotW - 1 do
		for dy = 0, rotL - 1 do
			tiles[idx] = { x = x + dx, y = y + dy }
			idx += 1
		end
	end
	return tiles
end

--[[
	Validates whether `def` can be placed at (x, y, dir) inside `heightmap` given existing
	`placedItems` and `avatars`.
	Returns (ok, resolvedZ, reason).
]]
function FurniPlacement.validatePlacement(
	heightmap: HeightmapParser.ParsedHeightmap,
	placedItems: { [string]: PlacedFurniLike },
	avatars: { [number]: AvatarPosLike }?,
	def: FurniCatalog.FurniDef,
	x: number,
	y: number,
	dir: number,
	doorX: number,
	doorY: number,
	ignoreItemId: string?
): (boolean, number, string?)
	if not FurniCatalog.isAllowedDirection(def, dir) then
		return false, 0, "INVALID_DIRECTION"
	end

	local footprint = FurniPlacement.getFootprintTiles(x, y, def.width, def.length, dir)
	if #footprint == 0 then
		return false, 0, "EMPTY_FOOTPRINT"
	end

	-- Index existing items per tile key ("x,y")
	local itemsAtTile: { [string]: { { item: PlacedFurniLike, def: FurniCatalog.FurniDef } } } = {}
	for itemId, item in placedItems do
		if itemId ~= ignoreItemId then
			local existingDef = FurniCatalog.get(item.defId)
			if existingDef ~= nil then
				local existingTiles = FurniPlacement.getFootprintTiles(
					item.x,
					item.y,
					existingDef.width,
					existingDef.length,
					item.dir
				)
				for _, ft in existingTiles do
					local key = tostring(ft.x) .. "," .. tostring(ft.y)
					local bucket = itemsAtTile[key]
					if bucket == nil then
						bucket = {}
						itemsAtTile[key] = bucket
					end
					table.insert(bucket, { item = item, def = existingDef })
				end
			end
		end
	end

	-- Index occupied avatar tiles
	local avatarTiles: { [string]: boolean } = {}
	if avatars ~= nil then
		for _, av in avatars do
			avatarTiles[tostring(av.x) .. "," .. tostring(av.y)] = true
		end
	end

	local resolvedBaseZ: number? = nil

	for _, ft in footprint do
		-- 1. Reject doorway & non-placeable / void tiles
		if ft.x == doorX and ft.y == doorY then
			return false, 0, "DOORWAY_BLOCKED"
		end
		if not heightmap:isPlaceable(ft.x, ft.y) then
			return false, 0, "TILE_NOT_PLACEABLE"
		end
		local floorH = heightmap:getHeight(ft.x, ft.y)
		if floorH == nil then
			return false, 0, "TILE_VOID"
		end

		-- 2. Check avatar collision (allow walkable rugs under avatars; block solid/seat/bed placement on standing players)
		local key = tostring(ft.x) .. "," .. tostring(ft.y)
		if not def.isRug and avatarTiles[key] == true then
			return false, 0, "AVATAR_BLOCKING"
		end

		-- 3. Inspect existing stacked furni on this tile
		local tileTopZ = floorH
		local bucket = itemsAtTile[key]
		if bucket ~= nil then
			-- Rugs cannot be stacked on top of non-rug furniture
			for _, entry in bucket do
				if def.isRug and not entry.def.isRug then
					return false, 0, "RUG_CANNOT_STACK_ON_FURNI"
				end
				if not entry.def.canStack then
					return false, 0, "CANNOT_STACK_HERE"
				end
				local topOfExisting = entry.item.z + entry.def.stackHeight
				if topOfExisting > tileTopZ then
					tileTopZ = topOfExisting
				end
			end
		end

		-- 4. Multi-tile items must sit on a level surface across all footprint tiles
		if resolvedBaseZ == nil then
			resolvedBaseZ = tileTopZ
		elseif math.abs(tileTopZ - resolvedBaseZ) > HEIGHT_EPS then
			return false, 0, "UNEVEN_SURFACE"
		end
	end

	local finalZ = resolvedBaseZ or 0
	if (finalZ + def.stackHeight) > Constants.MAX_STACK_HEIGHT then
		return false, 0, "STACK_LIMIT_EXCEEDED"
	end

	return true, finalZ, nil
end

return table.freeze(FurniPlacement)
