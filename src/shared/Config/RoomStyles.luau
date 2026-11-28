--!strict
--[[
	RoomStyles.luau
	Authentic 2005-2006 Habbo V7-V9 Wallpaper & Floor Pattern catalog.
	Wall shading strictly enforces Private Room Engine Class.ls line 54:
	  leftWallRGB = rightWallRGB - (16, 16, 16)
]]

local Constants = require("./Constants")

export type WallPattern = "solid" | "stripe" | "tile" | "ornament"
export type FloorPattern = "plain" | "wood" | "parquet"

export type WallStyleDef = {
	read id: string,
	read name: string,
	read description: string,
	read wallPattern: WallPattern,
	read rightRGB: { number },
	read topRGB: { number },
	read trimRGB: { number },
}

export type FloorStyleDef = {
	read id: string,
	read name: string,
	read description: string,
	read floorPattern: FloorPattern,
	read topRGB: { number },
	read altTopRGB: { number }, -- Subtle checkerboard/plank variation on (x+y)%2 == 1
	read outlineRGB: { number },
	read edgeLeftRGB: { number },
	read edgeRightRGB: { number },
}

export type ResolvedWallPalette = {
	wallPattern: WallPattern,
	rightRGB: { number },
	leftRGB: { number },
	topRGB: { number },
	trimRGB: { number },
}

local WallStyles: { [string]: WallStyleDef } = {
	["201"] = table.freeze({
		id = "201",
		name = "Classic Plaster",
		description = "Default 2005 Habbo neutral grey-blue plaster.",
		wallPattern = "solid" :: WallPattern,
		rightRGB = table.freeze({ 182, 184, 199 }),
		topRGB = table.freeze({ 112, 114, 128 }),
		trimRGB = table.freeze({ 90, 92, 104 }),
	}),
	["202"] = table.freeze({
		id = "202",
		name = "Warm Cream Damask",
		description = "Cozy sunlit vanilla damask wallpaper.",
		wallPattern = "ornament" :: WallPattern,
		rightRGB = table.freeze({ 232, 222, 194 }),
		topRGB = table.freeze({ 166, 156, 128 }),
		trimRGB = table.freeze({ 134, 124, 98 }),
	}),
	["204"] = table.freeze({
		id = "204",
		name = "Plasto Sky Tile",
		description = "Crisp retro sky blue checkered wall tiles.",
		wallPattern = "tile" :: WallPattern,
		rightRGB = table.freeze({ 150, 196, 226 }),
		topRGB = table.freeze({ 94, 134, 162 }),
		trimRGB = table.freeze({ 72, 108, 136 }),
	}),
	["206"] = table.freeze({
		id = "206",
		name = "Terracotta Stripe",
		description = "Classic warm Mediterranean striped walls.",
		wallPattern = "stripe" :: WallPattern,
		rightRGB = table.freeze({ 224, 168, 138 }),
		topRGB = table.freeze({ 158, 108, 84 }),
		trimRGB = table.freeze({ 128, 84, 62 }),
	}),
	["208"] = table.freeze({
		id = "208",
		name = "Mint Retro Tile",
		description = "Soft pastel mint checkered Habbo lounge walls.",
		wallPattern = "tile" :: WallPattern,
		rightRGB = table.freeze({ 166, 212, 186 }),
		topRGB = table.freeze({ 104, 148, 124 }),
		trimRGB = table.freeze({ 78, 118, 96 }),
	}),
	["301"] = table.freeze({
		id = "301",
		name = "Mode Charcoal",
		description = "Sleek dark slate striped Mode studio wall.",
		wallPattern = "stripe" :: WallPattern,
		rightRGB = table.freeze({ 114, 122, 136 }),
		topRGB = table.freeze({ 66, 72, 84 }),
		trimRGB = table.freeze({ 48, 52, 62 }),
	}),
	["304"] = table.freeze({
		id = "304",
		name = "Royal Burgundy",
		description = "Rich classic VIP damask lounge wall finish.",
		wallPattern = "ornament" :: WallPattern,
		rightRGB = table.freeze({ 172, 104, 116 }),
		topRGB = table.freeze({ 112, 60, 70 }),
		trimRGB = table.freeze({ 84, 42, 50 }),
	}),
	["308"] = table.freeze({
		id = "308",
		name = "Club Gold",
		description = "Classic Habbo Club golden damask wallpaper.",
		wallPattern = "ornament" :: WallPattern,
		rightRGB = table.freeze({ 218, 192, 118 }),
		topRGB = table.freeze({ 156, 132, 68 }),
		trimRGB = table.freeze({ 124, 102, 48 }),
	}),
}

local FloorStyles: { [string]: FloorStyleDef } = {
	["203"] = table.freeze({
		id = "203",
		name = "Classic Olive",
		description = "Default 2005 Habbo olive-tan floor tiles.",
		floorPattern = "plain" :: FloorPattern,
		topRGB = table.freeze({ 152, 152, 101 }),
		altTopRGB = table.freeze({ 152, 152, 101 }),
		outlineRGB = table.freeze({ 142, 142, 94 }),
		edgeLeftRGB = table.freeze({ 131, 131, 87 }),
		edgeRightRGB = table.freeze({ 111, 111, 73 }),
	}),
	["101"] = table.freeze({
		id = "101",
		name = "Area Oak Wood",
		description = "Warm golden hardwood parquet planks.",
		floorPattern = "parquet" :: FloorPattern,
		topRGB = table.freeze({ 184, 136, 82 }),
		altTopRGB = table.freeze({ 176, 128, 76 }),
		outlineRGB = table.freeze({ 146, 104, 58 }),
		edgeLeftRGB = table.freeze({ 138, 96, 54 }),
		edgeRightRGB = table.freeze({ 112, 76, 40 }),
	}),
	["104"] = table.freeze({
		id = "104",
		name = "Diner Checker",
		description = "Classic retro black-and-cream checkerboard tiles.",
		floorPattern = "plain" :: FloorPattern,
		topRGB = table.freeze({ 226, 224, 214 }),
		altTopRGB = table.freeze({ 78, 82, 92 }),
		outlineRGB = table.freeze({ 58, 60, 68 }),
		edgeLeftRGB = table.freeze({ 118, 120, 126 }),
		edgeRightRGB = table.freeze({ 92, 94, 100 }),
	}),
	["107"] = table.freeze({
		id = "107",
		name = "Iced Marble",
		description = "Crisp arctic white-blue ceramic tiles.",
		floorPattern = "wood" :: FloorPattern,
		topRGB = table.freeze({ 210, 226, 236 }),
		altTopRGB = table.freeze({ 198, 216, 228 }),
		outlineRGB = table.freeze({ 166, 186, 200 }),
		edgeLeftRGB = table.freeze({ 152, 172, 188 }),
		edgeRightRGB = table.freeze({ 126, 146, 162 }),
	}),
	["110"] = table.freeze({
		id = "110",
		name = "Mode Slate",
		description = "Cool industrial steel-grey Mode flooring.",
		floorPattern = "parquet" :: FloorPattern,
		topRGB = table.freeze({ 134, 142, 152 }),
		altTopRGB = table.freeze({ 126, 134, 144 }),
		outlineRGB = table.freeze({ 102, 108, 118 }),
		edgeLeftRGB = table.freeze({ 96, 102, 112 }),
		edgeRightRGB = table.freeze({ 78, 84, 92 }),
	}),
	["112"] = table.freeze({
		id = "112",
		name = "Terracotta Tile",
		description = "Sun-baked courtyard clay tiles.",
		floorPattern = "wood" :: FloorPattern,
		topRGB = table.freeze({ 194, 124, 92 }),
		altTopRGB = table.freeze({ 184, 116, 86 }),
		outlineRGB = table.freeze({ 152, 92, 66 }),
		edgeLeftRGB = table.freeze({ 144, 86, 62 }),
		edgeRightRGB = table.freeze({ 118, 68, 48 }),
	}),
	["115"] = table.freeze({
		id = "115",
		name = "Royal Crimson Carpet",
		description = "Plush deep red velvet hotel carpet.",
		floorPattern = "plain" :: FloorPattern,
		topRGB = table.freeze({ 168, 64, 72 }),
		altTopRGB = table.freeze({ 162, 60, 68 }),
		outlineRGB = table.freeze({ 132, 46, 54 }),
		edgeLeftRGB = table.freeze({ 122, 42, 48 }),
		edgeRightRGB = table.freeze({ 96, 32, 38 }),
	}),
	["118"] = table.freeze({
		id = "118",
		name = "Garden Lawn",
		description = "Fresh pixel grass terrace tiles.",
		floorPattern = "plain" :: FloorPattern,
		topRGB = table.freeze({ 118, 168, 86 }),
		altTopRGB = table.freeze({ 110, 160, 80 }),
		outlineRGB = table.freeze({ 88, 132, 62 }),
		edgeLeftRGB = table.freeze({ 98, 132, 72 }),
		edgeRightRGB = table.freeze({ 78, 108, 56 }),
	}),
}

local RoomStyles = {}
RoomStyles.WallStyles = table.freeze(WallStyles)
RoomStyles.FloorStyles = table.freeze(FloorStyles)
RoomStyles.WallOrder = table.freeze({ "201", "202", "204", "206", "208", "301", "304", "308" })
RoomStyles.FloorOrder = table.freeze({ "203", "101", "104", "107", "110", "112", "115", "118" })

function RoomStyles.isValidWallId(id: string): boolean
	return WallStyles[id] ~= nil
end

function RoomStyles.isValidFloorId(id: string): boolean
	return FloorStyles[id] ~= nil
end

function RoomStyles.getWallPalette(wallId: string?): ResolvedWallPalette
	local def = WallStyles[wallId or Constants.DEFAULT_WALL_ID] or WallStyles[Constants.DEFAULT_WALL_ID]
	local delta = Constants.WALL_LEFT_SHADE_DELTA
	local r = def.rightRGB
	return {
		wallPattern = def.wallPattern,
		rightRGB = { r[1], r[2], r[3] },
		leftRGB = {
			math.max(0, r[1] - delta),
			math.max(0, r[2] - delta),
			math.max(0, r[3] - delta),
		},
		topRGB = { def.topRGB[1], def.topRGB[2], def.topRGB[3] },
		trimRGB = { def.trimRGB[1], def.trimRGB[2], def.trimRGB[3] },
	}
end

function RoomStyles.getFloorStyle(floorId: string?): FloorStyleDef
	return FloorStyles[floorId or Constants.DEFAULT_FLOOR_ID] or FloorStyles[Constants.DEFAULT_FLOOR_ID]
end

return table.freeze(RoomStyles)
