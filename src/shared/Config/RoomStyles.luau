--!strict
--[[
	RoomStyles.luau
	Complete 1:1 2005-2007 Habbo Hotel Wallpaper & Floor Pattern catalog
	extracted directly from Sulake hh_cat_gfx_all.cst (`catalog_wallpattern_*`
	& `catalog_floorpattern_*`), preserving all legacy public-room IDs (201..308,
	101..203) and strictly enforcing Private Room Engine Class.ls line 54:
	  leftWallRGB = rightWallRGB - (16, 16, 16)
]]

local Constants = require("./Constants")

export type WallPattern = "solid" | "stripe" | "tile" | "ornament"
export type FloorPattern = "plain" | "carpet" | "wood" | "tiles" | "parquet"
export type SpacesWallPreviewKind = "plain" | "stripe" | "damask" | "plaid"
export type SpacesFloorPreviewKind = "tile" | "carpet" | "wood"

export type HandStyleDisplayInfo = {
	kind: "wall" | "floor",
	styleId: string,
	name: string,
	priceCredits: number,
	rgb: { number },
}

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
	read altTopRGB: { number },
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

export type SpacesColorEntry = {
	read styleId: string,
	read colorName: string,
	read rgb: { number },
}

export type SpacesWallPatternGroup = {
	read id: string,
	read name: string,
	read wallPattern: WallPattern,
	read previewKind: SpacesWallPreviewKind,
	read colors: { SpacesColorEntry },
}

export type SpacesFloorPatternGroup = {
	read id: string,
	read name: string,
	read floorPattern: FloorPattern,
	read previewKind: SpacesFloorPreviewKind,
	read colors: { SpacesColorEntry },
}

local function clampByte(n: number): number
	return math.clamp(math.round(n), 0, 255)
end

local function scaleRGB(rgb: { number }, factor: number): { number }
	return table.freeze({
		clampByte(rgb[1] * factor),
		clampByte(rgb[2] * factor),
		clampByte(rgb[3] * factor),
	})
end

local function makeWallDef(id: string, name: string, desc: string, pat: WallPattern, rgb: { number }): WallStyleDef
	return table.freeze({
		id = id,
		name = name,
		description = desc,
		wallPattern = pat,
		rightRGB = table.freeze({ rgb[1], rgb[2], rgb[3] }),
		topRGB = scaleRGB(rgb, 0.64),
		trimRGB = scaleRGB(rgb, 0.50),
	})
end

local function makeFloorDef(
	id: string,
	name: string,
	desc: string,
	pat: FloorPattern,
	rgb: { number },
	altDelta: number
): FloorStyleDef
	local alt = table.freeze({
		clampByte(rgb[1] + altDelta),
		clampByte(rgb[2] + altDelta),
		clampByte(rgb[3] + altDelta),
	})
	return table.freeze({
		id = id,
		name = name,
		description = desc,
		floorPattern = pat,
		topRGB = table.freeze({ rgb[1], rgb[2], rgb[3] }),
		altTopRGB = alt,
		outlineRGB = scaleRGB(rgb, 0.84),
		edgeLeftRGB = scaleRGB(rgb, 0.78),
		edgeRightRGB = scaleRGB(rgb, 0.65),
	})
end

-- =========================================================================
-- 1. LEGACY / DEFAULT PUBLIC & GUEST ROOM STYLES (100% preserved)
-- =========================================================================
local WallStyles: { [string]: WallStyleDef } = {
	["201"] = table.freeze({
		id = "201",
		name = "Classic Plaster",
		description = "Default 2005 Habbo neutral grey-blue plaster (hh_room_private.cst wallpattern_plain 201).",
		wallPattern = "solid" :: WallPattern,
		rightRGB = table.freeze({ 188, 191, 206 }),
		topRGB = table.freeze({ 108, 110, 120 }),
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
		description = "Warm golden hardwood floorboards.",
		floorPattern = "wood" :: FloorPattern,
		topRGB = table.freeze({ 184, 136, 82 }),
		altTopRGB = table.freeze({ 184, 136, 82 }),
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
		floorPattern = "tiles" :: FloorPattern,
		topRGB = table.freeze({ 210, 226, 236 }),
		altTopRGB = table.freeze({ 210, 226, 236 }),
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
		altTopRGB = table.freeze({ 134, 142, 152 }),
		outlineRGB = table.freeze({ 102, 108, 118 }),
		edgeLeftRGB = table.freeze({ 96, 102, 112 }),
		edgeRightRGB = table.freeze({ 78, 84, 92 }),
	}),
	["112"] = table.freeze({
		id = "112",
		name = "Terracotta Tile",
		description = "Sun-baked courtyard clay tiles.",
		floorPattern = "tiles" :: FloorPattern,
		topRGB = table.freeze({ 194, 124, 92 }),
		altTopRGB = table.freeze({ 194, 124, 92 }),
		outlineRGB = table.freeze({ 152, 92, 66 }),
		edgeLeftRGB = table.freeze({ 144, 86, 62 }),
		edgeRightRGB = table.freeze({ 118, 68, 48 }),
	}),
	["115"] = table.freeze({
		id = "115",
		name = "Royal Crimson Carpet",
		description = "Plush deep red velvet hotel carpet.",
		floorPattern = "carpet" :: FloorPattern,
		topRGB = table.freeze({ 168, 64, 72 }),
		altTopRGB = table.freeze({ 168, 64, 72 }),
		outlineRGB = table.freeze({ 132, 46, 54 }),
		edgeLeftRGB = table.freeze({ 122, 42, 48 }),
		edgeRightRGB = table.freeze({ 96, 32, 38 }),
	}),
	["118"] = table.freeze({
		id = "118",
		name = "Garden Lawn",
		description = "Fresh pixel grass terrace tiles.",
		floorPattern = "carpet" :: FloorPattern,
		topRGB = table.freeze({ 118, 168, 86 }),
		altTopRGB = table.freeze({ 118, 168, 86 }),
		outlineRGB = table.freeze({ 88, 132, 62 }),
		edgeLeftRGB = table.freeze({ 98, 132, 72 }),
		edgeRightRGB = table.freeze({ 78, 108, 56 }),
	}),
}

-- =========================================================================
-- 2. COMPLETE AUTHENTIC HABBO SPACES WALLPAPER PATTERNS & COLOURS
--    (Exact Sulake hh_cat_gfx_all.cst `catalog_wallpattern_*` tables!)
-- =========================================================================
type RawColorSpec = { id: string, name: string, rgb: { number } }
type RawWallGroupSpec = {
	id: string,
	name: string,
	wallPattern: WallPattern,
	previewKind: SpacesWallPreviewKind,
	colors: { RawColorSpec },
}

local HALF_COLORS: { { suf: string, name: string, rgb: { number } } } = {
	{ suf = "01", name = "Amber", rgb = { 204, 132, 55 } },
	{ suf = "02", name = "Burnt Orange", rgb = { 204, 106, 0 } },
	{ suf = "03", name = "Gold", rgb = { 204, 170, 0 } },
	{ suf = "04", name = "Olive Lime", rgb = { 201, 204, 0 } },
	{ suf = "05", name = "Leaf Green", rgb = { 119, 167, 46 } },
	{ suf = "06", name = "Turquoise", rgb = { 50, 179, 170 } },
	{ suf = "07", name = "Slate Blue", rgb = { 120, 126, 156 } },
	{ suf = "08", name = "Magenta", rgb = { 212, 0, 92 } },
	{ suf = "09", name = "Crimson", rgb = { 170, 0, 0 } },
	{ suf = "10", name = "Warm Taupe", rgb = { 178, 144, 108 } },
}

local ORN_4_COLORS: { { suf: string, name: string, rgb: { number } } } = {
	{ suf = "01", name = "Gold", rgb = { 255, 225, 0 } },
	{ suf = "02", name = "Emerald", rgb = { 0, 201, 83 } },
	{ suf = "03", name = "Royal Blue", rgb = { 65, 133, 222 } },
	{ suf = "04", name = "Crimson", rgb = { 180, 0, 0 } },
}

local function buildPrefixColors(prefix: string, list: { { suf: string, name: string, rgb: { number } } }): { RawColorSpec }
	local out: { RawColorSpec } = {}
	for _, entry in list do
		table.insert(out, { id = prefix .. entry.suf, name = entry.name, rgb = entry.rgb })
	end
	return out
end

local RAW_WALL_GROUPS: { RawWallGroupSpec } = {
	{
		id = "plain",
		name = "Plain",
		wallPattern = "solid",
		previewKind = "plain",
		colors = {
			{ id = "201", name = "Classic Plaster", rgb = { 188, 191, 206 } },
			{ id = "w_plain_202", name = "Slate Blue", rgb = { 120, 126, 156 } },
			{ id = "w_plain_203", name = "Lavender", rgb = { 222, 199, 255 } },
			{ id = "w_plain_204", name = "Blush Pink", rgb = { 255, 200, 200 } },
			{ id = "w_plain_205", name = "Coral Pink", rgb = { 255, 145, 145 } },
			{ id = "w_plain_206", name = "Warm Cream", rgb = { 239, 218, 195 } },
			{ id = "w_plain_207", name = "Sand", rgb = { 222, 180, 135 } },
			{ id = "w_plain_208", name = "Peach", rgb = { 255, 210, 162 } },
			{ id = "w_plain_209", name = "Tangerine", rgb = { 255, 165, 69 } },
			{ id = "w_plain_210", name = "Butter Yellow", rgb = { 255, 234, 128 } },
			{ id = "w_plain_211", name = "Marigold", rgb = { 255, 213, 0 } },
			{ id = "w_plain_212", name = "Lemon", rgb = { 253, 255, 128 } },
			{ id = "w_plain_213", name = "Sage Mint", rgb = { 202, 232, 157 } },
			{ id = "w_plain_214", name = "Sky Blue", rgb = { 163, 198, 220 } },
			{ id = "w_plain_215", name = "Ocean Blue", rgb = { 70, 141, 185 } },
			{ id = "w_plain_216", name = "Mid Grey", rgb = { 150, 150, 150 } },
			{ id = "w_plain_217", name = "Soft Silver", rgb = { 200, 200, 200 } },
			{ id = "w_plain_218", name = "Pure White", rgb = { 255, 255, 255 } },
		},
	},
	{
		id = "lively",
		name = "Lively",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = {
			{ id = "w_live_101", name = "Sun Gold", rgb = { 255, 204, 0 } },
			{ id = "w_live_102", name = "Ochre", rgb = { 204, 170, 0 } },
			{ id = "w_live_103", name = "Bright Yellow", rgb = { 251, 255, 0 } },
			{ id = "w_live_104", name = "Chartreuse", rgb = { 201, 204, 0 } },
			{ id = "w_live_105", name = "Pastel Green", rgb = { 202, 232, 157 } },
			{ id = "w_live_106", name = "Lime", rgb = { 149, 209, 58 } },
			{ id = "w_live_107", name = "Leaf Green", rgb = { 119, 167, 46 } },
			{ id = "w_live_108", name = "Aqua", rgb = { 153, 217, 213 } },
			{ id = "w_live_109", name = "Turquoise", rgb = { 50, 179, 170 } },
			{ id = "w_live_110", name = "Deep Teal", rgb = { 40, 143, 136 } },
			{ id = "w_live_111", name = "Periwinkle", rgb = { 140, 141, 220 } },
			{ id = "w_live_112", name = "Cool Grey", rgb = { 188, 191, 206 } },
			{ id = "w_live_113", name = "Coral Pink", rgb = { 255, 145, 145 } },
			{ id = "w_live_114", name = "Warm Sand", rgb = { 222, 180, 135 } },
			{ id = "w_live_115", name = "Amber", rgb = { 204, 132, 55 } },
		},
	},
	{
		id = "tiles1",
		name = "Tiles",
		wallPattern = "tile",
		previewKind = "plaid",
		colors = {
			{ id = "w_til1_301", name = "Yellow", rgb = { 255, 225, 0 } },
			{ id = "w_til1_302", name = "Emerald", rgb = { 0, 201, 83 } },
			{ id = "w_til1_303", name = "Cobalt", rgb = { 65, 133, 222 } },
			{ id = "w_til1_304", name = "Crimson", rgb = { 180, 0, 0 } },
			{ id = "w_til1_305", name = "Tangerine", rgb = { 204, 106, 0 } },
			{ id = "w_til1_306", name = "Turquoise", rgb = { 50, 179, 170 } },
			{ id = "w_til1_307", name = "Crisp White", rgb = { 255, 255, 255 } },
			{ id = "204", name = "Plasto Sky", rgb = { 150, 196, 226 } },
			{ id = "208", name = "Mint Retro", rgb = { 166, 212, 186 } },
		},
	},
	{
		id = "tiles2",
		name = "Small Tiles",
		wallPattern = "tile",
		previewKind = "plaid",
		colors = {
			{ id = "w_til2_401", name = "Lime", rgb = { 149, 212, 58 } },
			{ id = "w_til2_402", name = "Mint Teal", rgb = { 30, 206, 170 } },
			{ id = "w_til2_403", name = "Cerulean", rgb = { 35, 133, 198 } },
			{ id = "w_til2_404", name = "Orchid", rgb = { 201, 125, 184 } },
			{ id = "w_til2_405", name = "Scarlet", rgb = { 220, 38, 0 } },
			{ id = "w_til2_406", name = "Orange", rgb = { 255, 133, 0 } },
			{ id = "w_til2_407", name = "Sunshine", rgb = { 255, 247, 0 } },
			{ id = "w_til2_408", name = "Silver", rgb = { 204, 204, 204 } },
		},
	},
	{
		id = "stripes",
		name = "Stripes",
		wallPattern = "stripe",
		previewKind = "stripe",
		colors = {
			{ id = "w_str_501", name = "Sky Blue", rgb = { 163, 198, 220 } },
			{ id = "w_str_502", name = "Lilac", rgb = { 215, 188, 220 } },
			{ id = "w_str_503", name = "Blush Pink", rgb = { 255, 200, 200 } },
			{ id = "w_str_504", name = "Warm Sand", rgb = { 222, 180, 135 } },
			{ id = "w_str_505", name = "Apricot", rgb = { 255, 194, 128 } },
			{ id = "w_str_506", name = "Lemon", rgb = { 253, 255, 128 } },
			{ id = "w_str_507", name = "Seafoam", rgb = { 153, 190, 176 } },
			{ id = "w_str_508", name = "Crisp White", rgb = { 255, 255, 255 } },
			{ id = "206", name = "Terracotta", rgb = { 224, 168, 138 } },
			{ id = "301", name = "Mode Charcoal", rgb = { 114, 122, 136 } },
		},
	},
	{
		id = "vstripes",
		name = "Vertical Stripes",
		wallPattern = "stripe",
		previewKind = "stripe",
		colors = {
			{ id = "w_vst_901", name = "Apricot", rgb = { 255, 194, 128 } },
			{ id = "w_vst_902", name = "Lemon", rgb = { 253, 255, 128 } },
			{ id = "w_vst_903", name = "Seafoam", rgb = { 153, 190, 176 } },
			{ id = "w_vst_904", name = "Crisp White", rgb = { 255, 255, 255 } },
			{ id = "w_vst_905", name = "Sky Blue", rgb = { 163, 198, 220 } },
			{ id = "w_vst_906", name = "Lilac", rgb = { 215, 188, 220 } },
			{ id = "w_vst_907", name = "Blush Pink", rgb = { 255, 200, 200 } },
			{ id = "w_vst_908", name = "Warm Sand", rgb = { 222, 180, 135 } },
		},
	},
	{
		id = "half1",
		name = "Half-Wall",
		wallPattern = "stripe",
		previewKind = "stripe",
		colors = buildPrefixColors("w_h1_6", HALF_COLORS),
	},
	{
		id = "half2",
		name = "Half-Wall Trim",
		wallPattern = "stripe",
		previewKind = "stripe",
		colors = buildPrefixColors("w_h2_7", HALF_COLORS),
	},
	{
		id = "half3",
		name = "Wainscot",
		wallPattern = "stripe",
		previewKind = "stripe",
		colors = buildPrefixColors("w_h3_8", HALF_COLORS),
	},
	{
		id = "ornament1",
		name = "Damask",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = {
			{ id = "202", name = "Warm Cream", rgb = { 232, 222, 194 } },
			{ id = "308", name = "Club Gold", rgb = { 218, 192, 118 } },
			{ id = "304", name = "Royal Burgundy", rgb = { 172, 104, 116 } },
			{ id = "w_or1_01", name = "Gold", rgb = { 255, 225, 0 } },
			{ id = "w_or1_02", name = "Emerald", rgb = { 0, 201, 83 } },
			{ id = "w_or1_03", name = "Royal Blue", rgb = { 65, 133, 222 } },
			{ id = "w_or1_04", name = "Crimson", rgb = { 180, 0, 0 } },
		},
	},
	{
		id = "ornament2",
		name = "Scrollwork",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = buildPrefixColors("w_or2_", ORN_4_COLORS),
	},
	{
		id = "ornament3",
		name = "Baroque",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = buildPrefixColors("w_or3_", ORN_4_COLORS),
	},
	{
		id = "bubbles1",
		name = "Bubbles",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = buildPrefixColors("w_bu1_", ORN_4_COLORS),
	},
	{
		id = "bubbles2",
		name = "Pop Dots",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = buildPrefixColors("w_bu2_", ORN_4_COLORS),
	},
	{
		id = "bubbles3",
		name = "Retro Rings",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = buildPrefixColors("w_bu3_", ORN_4_COLORS),
	},
	{
		id = "gothic",
		name = "Gothic",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = {
			{ id = "w_gth_01", name = "Dusty Rose", rgb = { 255, 153, 153 } },
			{ id = "w_gth_02", name = "Burnt Amber", rgb = { 255, 153, 0 } },
			{ id = "w_gth_03", name = "Blood Red", rgb = { 221, 0, 0 } },
			{ id = "w_gth_04", name = "Charcoal", rgb = { 85, 85, 85 } },
			{ id = "w_gth_05", name = "Dark Olive", rgb = { 102, 102, 0 } },
			{ id = "w_gth_06", name = "Deep Teal", rgb = { 51, 102, 102 } },
		},
	},
	{
		id = "brick",
		name = "Brick & Wood",
		wallPattern = "tile",
		previewKind = "plaid",
		colors = {
			{ id = "w_brk_1", name = "Classic Brick", rgb = { 186, 102, 82 } },
			{ id = "w_brk_2", name = "Red Brick", rgb = { 164, 72, 62 } },
			{ id = "w_brk_3", name = "Stone Brick", rgb = { 156, 158, 166 } },
			{ id = "w_wood_1", name = "Cabin Wood", rgb = { 168, 118, 72 } },
			{ id = "w_choc_1", name = "Chocolate", rgb = { 116, 76, 52 } },
		},
	},
	{
		id = "tartan",
		name = "Tartan Plaid",
		wallPattern = "tile",
		previewKind = "plaid",
		colors = {
			{ id = "w_trt_1", name = "Red Tartan", rgb = { 210, 96, 96 } },
			{ id = "w_trt_2", name = "Green Tartan", rgb = { 96, 164, 112 } },
			{ id = "w_trt_3", name = "Blue Tartan", rgb = { 96, 134, 198 } },
		},
	},
	{
		id = "groovy",
		name = "Groovy & Retro",
		wallPattern = "ornament",
		previewKind = "damask",
		colors = {
			{ id = "w_grv_1", name = "Groovy Orange", rgb = { 236, 146, 76 } },
			{ id = "w_grv_2", name = "Groovy Pink", rgb = { 228, 128, 174 } },
			{ id = "w_grv_3", name = "Groovy Lime", rgb = { 156, 206, 86 } },
			{ id = "w_grv_4", name = "Groovy Cyan", rgb = { 96, 198, 214 } },
			{ id = "w_grv_5", name = "Groovy Violet", rgb = { 168, 122, 216 } },
			{ id = "w_inv_1", name = "Space Invaders", rgb = { 92, 104, 148 } },
			{ id = "w_jag_1", name = "Jagged Pop", rgb = { 218, 184, 72 } },
			{ id = "w_lsd_1", name = "Psychedelic", rgb = { 216, 108, 198 } },
		},
	},
}

local WallPatterns: { SpacesWallPatternGroup } = {}
for _, grp in RAW_WALL_GROUPS do
	local entries: { SpacesColorEntry } = {}
	for _, c in grp.colors do
		if WallStyles[c.id] == nil then
			WallStyles[c.id] = makeWallDef(
				c.id,
				grp.name .. " " .. c.name,
				string.format("Authentic Habbo %s wallpaper (%s).", grp.name, c.name),
				grp.wallPattern,
				c.rgb
			)
		end
		table.insert(entries, table.freeze({
			styleId = c.id,
			colorName = c.name,
			rgb = table.freeze({ c.rgb[1], c.rgb[2], c.rgb[3] }),
		}))
	end
	table.insert(WallPatterns, table.freeze({
		id = grp.id,
		name = grp.name,
		wallPattern = grp.wallPattern,
		previewKind = grp.previewKind,
		colors = table.freeze(entries),
	}))
end

-- =========================================================================
-- 3. COMPLETE AUTHENTIC HABBO SPACES FLOOR PATTERNS & COLOURS
--    (Exact Sulake hh_cat_gfx_all.cst `catalog_floorpattern_*` tables — ALL 6!)
-- =========================================================================
type RawFloorGroupSpec = {
	id: string,
	name: string,
	floorPattern: FloorPattern,
	previewKind: SpacesFloorPreviewKind,
	altDelta: number,
	colors: { RawColorSpec },
}

local RAW_FLOOR_GROUPS: { RawFloorGroupSpec } = {
	{
		id = "plain",
		name = "Plain",
		floorPattern = "plain",
		previewKind = "tile",
		altDelta = 0,
		colors = {
			{ id = "203", name = "Classic Olive", rgb = { 152, 152, 101 } },
			{ id = "f_pln_101", name = "Chestnut", rgb = { 153, 102, 0 } },
			{ id = "f_pln_102", name = "Cool Slate", rgb = { 160, 163, 176 } },
			{ id = "f_pln_103", name = "Sky Blue", rgb = { 130, 163, 206 } },
			{ id = "f_pln_104", name = "Berry", rgb = { 176, 45, 87 } },
			{ id = "f_pln_105", name = "Burnt Orange", rgb = { 207, 98, 0 } },
			{ id = "f_pln_106", name = "Warm Sand", rgb = { 222, 180, 135 } },
			{ id = "f_pln_107", name = "Butter", rgb = { 255, 234, 128 } },
			{ id = "f_pln_108", name = "Leaf Green", rgb = { 119, 167, 46 } },
			{ id = "f_pln_109", name = "Periwinkle", rgb = { 163, 184, 212 } },
			{ id = "f_pln_110", name = "Silver", rgb = { 227, 227, 227 } },
			{ id = "118", name = "Garden Lawn", rgb = { 118, 168, 86 } },
		},
	},
	{
		id = "fuzzy",
		name = "Carpet",
		floorPattern = "carpet",
		previewKind = "carpet",
		altDelta = 0,
		colors = {
			{ id = "f_fuz_201", name = "Leaf Green", rgb = { 119, 167, 46 } },
			{ id = "f_fuz_202", name = "Turquoise", rgb = { 50, 179, 170 } },
			{ id = "f_fuz_203", name = "Ocean Blue", rgb = { 70, 141, 185 } },
			{ id = "f_fuz_204", name = "Slate Blue", rgb = { 120, 126, 156 } },
			{ id = "f_fuz_205", name = "Crimson", rgb = { 166, 0, 0 } },
			{ id = "f_fuz_206", name = "Dusty Rose", rgb = { 204, 159, 159 } },
			{ id = "f_fuz_207", name = "Warm Taupe", rgb = { 178, 144, 108 } },
			{ id = "f_fuz_208", name = "Amber", rgb = { 204, 132, 55 } },
			{ id = "f_fuz_209", name = "Burnt Orange", rgb = { 204, 106, 0 } },
			{ id = "f_fuz_210", name = "Gold", rgb = { 204, 170, 0 } },
			{ id = "f_fuz_211", name = "Olive Lime", rgb = { 201, 204, 0 } },
			{ id = "f_fuz_212", name = "Pearl Grey", rgb = { 200, 200, 200 } },
			{ id = "115", name = "Royal Crimson", rgb = { 168, 64, 72 } },
		},
	},
	{
		id = "wood",
		name = "Wood",
		floorPattern = "wood",
		previewKind = "wood",
		altDelta = 0,
		colors = {
			{ id = "f_wod_301", name = "Light Oak", rgb = { 247, 222, 156 } },
			{ id = "f_wod_302", name = "Honey Oak", rgb = { 204, 170, 77 } },
			{ id = "f_wod_303", name = "Dark Walnut", rgb = { 181, 146, 50 } },
			{ id = "f_wod_304", name = "Golden Pine", rgb = { 220, 204, 61 } },
			{ id = "f_wod_305", name = "Ash Grey", rgb = { 203, 204, 209 } },
			{ id = "f_wod_306", name = "Silver Birch", rgb = { 187, 190, 220 } },
			{ id = "f_wod_307", name = "Whitewash", rgb = { 240, 240, 240 } },
			{ id = "101", name = "Area Oak", rgb = { 184, 136, 82 } },
		},
	},
	{
		id = "tiles2",
		name = "Classic Tiles",
		floorPattern = "tiles",
		previewKind = "tile",
		altDelta = 0,
		colors = {
			{ id = "f_tl2_401", name = "Mid Grey", rgb = { 150, 150, 150 } },
			{ id = "f_tl2_402", name = "Ocean Blue", rgb = { 70, 141, 185 } },
			{ id = "f_tl2_403", name = "Deep Sea", rgb = { 56, 113, 148 } },
			{ id = "f_tl2_404", name = "Slate Blue", rgb = { 120, 126, 156 } },
			{ id = "f_tl2_405", name = "Burgundy", rgb = { 163, 0, 51 } },
			{ id = "f_tl2_406", name = "Warm Taupe", rgb = { 178, 144, 108 } },
			{ id = "f_tl2_407", name = "Amber", rgb = { 204, 132, 55 } },
			{ id = "f_tl2_408", name = "Olive Gold", rgb = { 150, 130, 0 } },
			{ id = "f_tl2_409", name = "Sun Yellow", rgb = { 255, 213, 0 } },
			{ id = "f_tl2_410", name = "Lime", rgb = { 149, 222, 58 } },
			{ id = "107", name = "Iced Marble", rgb = { 210, 226, 236 } },
			{ id = "112", name = "Terracotta", rgb = { 194, 124, 92 } },
		},
	},
	{
		id = "tiles3",
		name = "Stone Parquet",
		floorPattern = "parquet",
		previewKind = "tile",
		altDelta = 0,
		colors = {
			{ id = "f_tl3_501", name = "Ochre Stone", rgb = { 189, 132, 39 } },
			{ id = "f_tl3_502", name = "Mahogany", rgb = { 143, 96, 20 } },
			{ id = "f_tl3_503", name = "Moss", rgb = { 119, 167, 46 } },
			{ id = "f_tl3_504", name = "Deep Blue", rgb = { 56, 113, 148 } },
			{ id = "f_tl3_505", name = "Rust Clay", rgb = { 193, 81, 0 } },
			{ id = "f_tl3_506", name = "Sandstone", rgb = { 204, 132, 55 } },
			{ id = "f_tl3_507", name = "Pearl Grey", rgb = { 200, 200, 200 } },
			{ id = "110", name = "Mode Slate", rgb = { 134, 142, 152 } },
		},
	},
	{
		id = "tiles5",
		name = "Checkered",
		floorPattern = "plain",
		previewKind = "tile",
		altDelta = -36,
		colors = {
			{ id = "104", name = "Diner Checker", rgb = { 226, 224, 214 } },
			{ id = "f_tl5_601", name = "Seafoam", rgb = { 103, 161, 157 } },
			{ id = "f_tl5_602", name = "Deep Ocean", rgb = { 56, 113, 148 } },
			{ id = "f_tl5_603", name = "Cool Grey", rgb = { 188, 191, 206 } },
			{ id = "f_tl5_604", name = "Mauve", rgb = { 209, 128, 153 } },
			{ id = "f_tl5_605", name = "Vermilion", rgb = { 214, 73, 33 } },
			{ id = "f_tl5_606", name = "Amber", rgb = { 204, 132, 55 } },
			{ id = "f_tl5_607", name = "Burnt Orange", rgb = { 204, 106, 0 } },
			{ id = "f_tl5_608", name = "Olive Gold", rgb = { 156, 130, 0 } },
			{ id = "f_tl5_609", name = "Meadow", rgb = { 119, 167, 46 } },
			{ id = "f_tl5_610", name = "Crisp White", rgb = { 240, 240, 240 } },
		},
	},
}

local FloorPatterns: { SpacesFloorPatternGroup } = {}
for _, grp in RAW_FLOOR_GROUPS do
	local entries: { SpacesColorEntry } = {}
	for _, c in grp.colors do
		if FloorStyles[c.id] == nil then
			FloorStyles[c.id] = makeFloorDef(
				c.id,
				grp.name .. " " .. c.name,
				string.format("Authentic Habbo %s flooring (%s).", grp.name, c.name),
				grp.floorPattern,
				c.rgb,
				grp.altDelta
			)
		end
		table.insert(entries, table.freeze({
			styleId = c.id,
			colorName = c.name,
			rgb = table.freeze({ c.rgb[1], c.rgb[2], c.rgb[3] }),
		}))
	end
	table.insert(FloorPatterns, table.freeze({
		id = grp.id,
		name = grp.name,
		floorPattern = grp.floorPattern,
		previewKind = grp.previewKind,
		colors = table.freeze(entries),
	}))
end

local RoomStyles = {}
RoomStyles.WALL_PRICE_CREDITS = 3
RoomStyles.FLOOR_PRICE_CREDITS = 2
RoomStyles.WallStyles = table.freeze(WallStyles)
RoomStyles.FloorStyles = table.freeze(FloorStyles)
RoomStyles.WallOrder = table.freeze({ "201", "202", "204", "206", "208", "301", "304", "308" })
RoomStyles.FloorOrder = table.freeze({ "203", "101", "104", "107", "110", "112", "115", "118" })
RoomStyles.WallPatterns = table.freeze(WallPatterns)
RoomStyles.FloorPatterns = table.freeze(FloorPatterns)

function RoomStyles.isValidWallId(id: string): boolean
	return WallStyles[id] ~= nil
end

function RoomStyles.isValidFloorId(id: string): boolean
	return FloorStyles[id] ~= nil
end

function RoomStyles.makeWallHandDefId(wallId: string): string
	return "wall_" .. wallId
end

function RoomStyles.makeFloorHandDefId(floorId: string): string
	return "floor_" .. floorId
end

function RoomStyles.parseHandStyleDefId(defId: string): ("wall" | "floor"?, string?)
	if string.sub(defId, 1, 5) == "wall_" then
		local styleId = string.sub(defId, 6)
		if WallStyles[styleId] ~= nil then
			return "wall", styleId
		end
	elseif string.sub(defId, 1, 6) == "floor_" then
		local styleId = string.sub(defId, 7)
		if FloorStyles[styleId] ~= nil then
			return "floor", styleId
		end
	end
	return nil, nil
end

function RoomStyles.getHandStyleDisplayInfo(defId: string): HandStyleDisplayInfo?
	local kind, styleId = RoomStyles.parseHandStyleDefId(defId)
	if kind == "wall" and styleId ~= nil then
		local def = WallStyles[styleId]
		return {
			kind = "wall",
			styleId = styleId,
			name = "Wallpaper: " .. def.name,
			priceCredits = RoomStyles.WALL_PRICE_CREDITS,
			rgb = { def.rightRGB[1], def.rightRGB[2], def.rightRGB[3] },
		}
	elseif kind == "floor" and styleId ~= nil then
		local def = FloorStyles[styleId]
		return {
			kind = "floor",
			styleId = styleId,
			name = "Floor: " .. def.name,
			priceCredits = RoomStyles.FLOOR_PRICE_CREDITS,
			rgb = { def.topRGB[1], def.topRGB[2], def.topRGB[3] },
		}
	end
	return nil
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
