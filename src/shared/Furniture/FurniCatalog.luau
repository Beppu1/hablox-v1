--!strict
--[[
	FurniCatalog.luau
	Structured 2005-2006 classic Habbo Hotel furniture definitions (Plasto, Mode, Area, Iced, Deco & Rugs).
	Defines exact grid footprints (width x length), stack heights, sit/lay/walk/stack flags,
	interactive states, allowed isometric rotations, and pixel-exact visual descriptors.
]]

export type FurniShape = "chair" | "sofa" | "table" | "rug" | "lamp" | "divider" | "bed" | "plant" | "gate" | "tv" | "dice"
export type InteractionType = "none" | "toggle" | "gate" | "dice"

export type FurniDef = {
	read defId: string,
	read name: string,
	read description: string,
	read category: "Plasto" | "Mode" | "Area" | "Iced" | "Deco",
	read priceCredits: number,
	read width: number, -- X footprint at dir=0/4
	read length: number, -- Y footprint at dir=0/4
	read stackHeight: number, -- Z units (1.0 = 32px)
	read canSit: boolean,
	read canLay: boolean,
	read canWalk: boolean,
	read canStack: boolean,
	read isRug: boolean,
	read allowedDirs: { number },
	read stateCount: number,
	read interactionType: InteractionType,
	read shape: FurniShape,
	read primaryRGB: { number },
	read secondaryRGB: { number },
	read accentRGB: { number },
}

local DIRS_ALL = table.freeze({ 0, 2, 4, 6 })
local DIRS_TWO = table.freeze({ 0, 2 })
local DIRS_ONE = table.freeze({ 0 })

local function makeDef(d: FurniDef): FurniDef
	return table.freeze(d)
end

local Definitions: { [string]: FurniDef } = {
	-- =========================================================================
	-- PLASTO LINE (Iconic 2005 colorful molded plastic starter furni)
	-- =========================================================================
	plasto_chair_red = makeDef({
		defId = "plasto_chair_red",
		name = "Red Plasto Chair",
		description = "Classic bright red molded plastic chair.",
		category = "Plasto",
		priceCredits = 3,
		width = 1,
		length = 1,
		stackHeight = 1.0,
		canSit = true,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "chair",
		primaryRGB = table.freeze({ 214, 62, 58 }),
		secondaryRGB = table.freeze({ 166, 42, 38 }),
		accentRGB = table.freeze({ 242, 118, 112 }),
	}),
	plasto_chair_blue = makeDef({
		defId = "plasto_chair_blue",
		name = "Blue Plasto Chair",
		description = "Retro sky-blue Plasto dining chair.",
		category = "Plasto",
		priceCredits = 3,
		width = 1,
		length = 1,
		stackHeight = 1.0,
		canSit = true,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "chair",
		primaryRGB = table.freeze({ 74, 146, 214 }),
		secondaryRGB = table.freeze({ 52, 108, 166 }),
		accentRGB = table.freeze({ 134, 192, 242 }),
	}),
	plasto_pod_green = makeDef({
		defId = "plasto_pod_green",
		name = "Green Pod Chair",
		description = "Curved retro lime Plasto pod seat.",
		category = "Plasto",
		priceCredits = 3,
		width = 1,
		length = 1,
		stackHeight = 1.0,
		canSit = true,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "chair",
		primaryRGB = table.freeze({ 98, 184, 72 }),
		secondaryRGB = table.freeze({ 68, 138, 48 }),
		accentRGB = table.freeze({ 162, 224, 134 }),
	}),
	plasto_round_table = makeDef({
		defId = "plasto_round_table",
		name = "Plasto Round Table",
		description = "Lightweight stackable cafe table.",
		category = "Plasto",
		priceCredits = 4,
		width = 1,
		length = 1,
		stackHeight = 1.0,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = true,
		isRug = false,
		allowedDirs = DIRS_ONE,
		stateCount = 1,
		interactionType = "none",
		shape = "table",
		primaryRGB = table.freeze({ 238, 194, 52 }),
		secondaryRGB = table.freeze({ 184, 142, 32 }),
		accentRGB = table.freeze({ 248, 222, 118 }),
	}),

	-- =========================================================================
	-- MODE LINE (Classic 2005 steel-and-slate urban lounge line)
	-- =========================================================================
	mode_sofa = makeDef({
		defId = "mode_sofa",
		name = "Mode Sofa",
		description = "Iconic 2-tile steel-framed grey Mode sofa.",
		category = "Mode",
		priceCredits = 6,
		width = 2,
		length = 1,
		stackHeight = 1.0,
		canSit = true,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "sofa",
		primaryRGB = table.freeze({ 124, 134, 148 }),
		secondaryRGB = table.freeze({ 86, 94, 106 }),
		accentRGB = table.freeze({ 186, 194, 204 }),
	}),
	mode_armchair = makeDef({
		defId = "mode_armchair",
		name = "Mode Armchair",
		description = "Sleek dark slate Mode single armchair.",
		category = "Mode",
		priceCredits = 4,
		width = 1,
		length = 1,
		stackHeight = 1.0,
		canSit = true,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "chair",
		primaryRGB = table.freeze({ 116, 126, 140 }),
		secondaryRGB = table.freeze({ 78, 86, 98 }),
		accentRGB = table.freeze({ 182, 190, 200 }),
	}),
	mode_coffee_table = makeDef({
		defId = "mode_coffee_table",
		name = "Mode Coffee Table",
		description = "2-tile brushed steel stackable coffee table.",
		category = "Mode",
		priceCredits = 5,
		width = 2,
		length = 1,
		stackHeight = 0.8,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = true,
		isRug = false,
		allowedDirs = DIRS_TWO,
		stateCount = 1,
		interactionType = "none",
		shape = "table",
		primaryRGB = table.freeze({ 162, 170, 182 }),
		secondaryRGB = table.freeze({ 112, 118, 128 }),
		accentRGB = table.freeze({ 214, 222, 232 }),
	}),
	mode_bar_desk = makeDef({
		defId = "mode_bar_desk",
		name = "Mode Bar Desk",
		description = "Stackable urban counter divider for cafes & trade rooms.",
		category = "Mode",
		priceCredits = 4,
		width = 1,
		length = 1,
		stackHeight = 1.1,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = true,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "divider",
		primaryRGB = table.freeze({ 134, 144, 158 }),
		secondaryRGB = table.freeze({ 88, 96, 108 }),
		accentRGB = table.freeze({ 196, 204, 214 }),
	}),
	mode_hatch = makeDef({
		defId = "mode_hatch",
		name = "Mode Hatch",
		description = "Interactive bar gate — double-click or Use to open/close!",
		category = "Mode",
		priceCredits = 5,
		width = 1,
		length = 1,
		stackHeight = 1.0,
		canSit = false,
		canLay = false,
		canWalk = false, -- Walkable dynamically when state == 1 (open)
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 2,
		interactionType = "gate",
		shape = "gate",
		primaryRGB = table.freeze({ 138, 148, 164 }),
		secondaryRGB = table.freeze({ 82, 90, 102 }),
		accentRGB = table.freeze({ 238, 186, 56 }),
	}),
	mode_bed = makeDef({
		defId = "mode_bed",
		name = "Mode Double Bed",
		description = "2x3 multi-tile classic bed — walk onto it to lay down!",
		category = "Mode",
		priceCredits = 8,
		width = 2,
		length = 3,
		stackHeight = 0.9,
		canSit = false,
		canLay = true,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_TWO,
		stateCount = 1,
		interactionType = "none",
		shape = "bed",
		primaryRGB = table.freeze({ 96, 124, 168 }),
		secondaryRGB = table.freeze({ 66, 86, 118 }),
		accentRGB = table.freeze({ 234, 234, 238 }),
	}),

	-- =========================================================================
	-- AREA LINE (Warm rustic oak & cream cushions)
	-- =========================================================================
	area_sofa = makeDef({
		defId = "area_sofa",
		name = "Area Sofa",
		description = "Chunky 2-tile oak wood sofa with cream cushions.",
		category = "Area",
		priceCredits = 6,
		width = 2,
		length = 1,
		stackHeight = 1.0,
		canSit = true,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "sofa",
		primaryRGB = table.freeze({ 176, 126, 74 }),
		secondaryRGB = table.freeze({ 132, 88, 46 }),
		accentRGB = table.freeze({ 232, 224, 198 }),
	}),
	area_table = makeDef({
		defId = "area_table",
		name = "Area Occasional Table",
		description = "Solid oak 1x1 table — great for lamps, dice, and stacking!",
		category = "Area",
		priceCredits = 4,
		width = 1,
		length = 1,
		stackHeight = 1.0,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = true,
		isRug = false,
		allowedDirs = DIRS_ONE,
		stateCount = 1,
		interactionType = "none",
		shape = "table",
		primaryRGB = table.freeze({ 186, 134, 78 }),
		secondaryRGB = table.freeze({ 136, 92, 48 }),
		accentRGB = table.freeze({ 214, 166, 108 }),
	}),
	area_bookcase = makeDef({
		defId = "area_bookcase",
		name = "Area Bookcase",
		description = "Tall 2-tile rustic oak bookshelf room divider.",
		category = "Area",
		priceCredits = 6,
		width = 2,
		length = 1,
		stackHeight = 2.1,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_TWO,
		stateCount = 1,
		interactionType = "none",
		shape = "divider",
		primaryRGB = table.freeze({ 162, 112, 64 }),
		secondaryRGB = table.freeze({ 116, 76, 40 }),
		accentRGB = table.freeze({ 196, 86, 74 }),
	}),

	-- =========================================================================
	-- ICED LINE (Crisp pastel white & frost-blue lounge)
	-- =========================================================================
	iced_sofa = makeDef({
		defId = "iced_sofa",
		name = "Iced Sofa",
		description = "Clean 2-tile white-and-frost lounge sofa.",
		category = "Iced",
		priceCredits = 6,
		width = 2,
		length = 1,
		stackHeight = 1.0,
		canSit = true,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 1,
		interactionType = "none",
		shape = "sofa",
		primaryRGB = table.freeze({ 224, 232, 238 }),
		secondaryRGB = table.freeze({ 168, 186, 202 }),
		accentRGB = table.freeze({ 136, 194, 234 }),
	}),
	iced_coffee_table = makeDef({
		defId = "iced_coffee_table",
		name = "Iced Coffee Table",
		description = "2-tile frosted glass-top stackable table.",
		category = "Iced",
		priceCredits = 5,
		width = 2,
		length = 1,
		stackHeight = 0.8,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = true,
		isRug = false,
		allowedDirs = DIRS_TWO,
		stateCount = 1,
		interactionType = "none",
		shape = "table",
		primaryRGB = table.freeze({ 198, 224, 238 }),
		secondaryRGB = table.freeze({ 146, 174, 194 }),
		accentRGB = table.freeze({ 238, 238, 238 }),
	}),

	-- =========================================================================
	-- DECO, RUGS & INTERACTIVE ITEMS
	-- =========================================================================
	classic_lamp = makeDef({
		defId = "classic_lamp",
		name = "Pura Lamp",
		description = "Interactive bedside lamp — click Use to toggle warm glow!",
		category = "Deco",
		priceCredits = 4,
		width = 1,
		length = 1,
		stackHeight = 0.9,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ONE,
		stateCount = 2,
		interactionType = "toggle",
		shape = "lamp",
		primaryRGB = table.freeze({ 226, 212, 168 }),
		secondaryRGB = table.freeze({ 142, 128, 92 }),
		accentRGB = table.freeze({ 255, 236, 124 }),
	}),
	holodice = makeDef({
		defId = "holodice",
		name = "Holodice",
		description = "Iconic classic Habbo dice — click Use to roll 1 to 6!",
		category = "Deco",
		priceCredits = 5,
		width = 1,
		length = 1,
		stackHeight = 0.9,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = true,
		isRug = false,
		allowedDirs = DIRS_ONE,
		stateCount = 7, -- 0 = closed, 1..6 = rolled pips
		interactionType = "dice",
		shape = "dice",
		primaryRGB = table.freeze({ 72, 184, 214 }),
		secondaryRGB = table.freeze({ 42, 118, 146 }),
		accentRGB = table.freeze({ 238, 238, 238 }),
	}),
	red_tv = makeDef({
		defId = "red_tv",
		name = "Classic Red TV",
		description = "Retro boxy CRT television — toggle power ON/OFF!",
		category = "Deco",
		priceCredits = 6,
		width = 1,
		length = 1,
		stackHeight = 1.1,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ALL,
		stateCount = 2,
		interactionType = "toggle",
		shape = "tv",
		primaryRGB = table.freeze({ 196, 56, 52 }),
		secondaryRGB = table.freeze({ 128, 36, 34 }),
		accentRGB = table.freeze({ 102, 214, 238 }),
	}),
	yucca_plant = makeDef({
		defId = "yucca_plant",
		name = "Yucca Plant",
		description = "Classic potted pixel houseplant for any corner.",
		category = "Deco",
		priceCredits = 3,
		width = 1,
		length = 1,
		stackHeight = 1.3,
		canSit = false,
		canLay = false,
		canWalk = false,
		canStack = false,
		isRug = false,
		allowedDirs = DIRS_ONE,
		stateCount = 1,
		interactionType = "none",
		shape = "plant",
		primaryRGB = table.freeze({ 74, 154, 62 }),
		secondaryRGB = table.freeze({ 166, 98, 58 }),
		accentRGB = table.freeze({ 118, 198, 94 }),
	}),
	classic_rug_red = makeDef({
		defId = "classic_rug_red",
		name = "Royal Red Rug",
		description = "2x2 walkable plush floor rug — place furni right on top!",
		category = "Deco",
		priceCredits = 4,
		width = 2,
		length = 2,
		stackHeight = 0.05,
		canSit = false,
		canLay = false,
		canWalk = true,
		canStack = true,
		isRug = true,
		allowedDirs = DIRS_ONE,
		stateCount = 1,
		interactionType = "none",
		shape = "rug",
		primaryRGB = table.freeze({ 184, 54, 62 }),
		secondaryRGB = table.freeze({ 132, 34, 40 }),
		accentRGB = table.freeze({ 232, 188, 72 }),
	}),
}

local FurniCatalog = {}
FurniCatalog.Definitions = table.freeze(Definitions)
FurniCatalog.Categories = table.freeze({ "Plasto", "Mode", "Area", "Iced", "Deco" })
FurniCatalog.OrderedIds = table.freeze({
	"plasto_chair_red",
	"plasto_chair_blue",
	"plasto_pod_green",
	"plasto_round_table",
	"mode_sofa",
	"mode_armchair",
	"mode_coffee_table",
	"mode_bar_desk",
	"mode_hatch",
	"mode_bed",
	"area_sofa",
	"area_table",
	"area_bookcase",
	"iced_sofa",
	"iced_coffee_table",
	"classic_lamp",
	"holodice",
	"red_tv",
	"yucca_plant",
	"classic_rug_red",
})

-- Starter furni pack placed in every player's Hand so M3 building works out of the box
FurniCatalog.StarterHandItems = table.freeze({
	"mode_sofa",
	"mode_coffee_table",
	"plasto_chair_red",
	"plasto_chair_blue",
	"area_table",
	"classic_lamp",
	"holodice",
	"yucca_plant",
	"classic_rug_red",
	"mode_hatch",
})

function FurniCatalog.get(defId: string): FurniDef?
	return Definitions[defId]
end

function FurniCatalog.getByCategory(category: string): { FurniDef }
	local list: { FurniDef } = {}
	for _, id in FurniCatalog.OrderedIds do
		local def = Definitions[id]
		if def ~= nil and def.category == category then
			table.insert(list, def)
		end
	end
	return list
end

function FurniCatalog.isAllowedDirection(def: FurniDef, dir: number): boolean
	for _, d in def.allowedDirs do
		if d == dir then
			return true
		end
	end
	return false
end

function FurniCatalog.nextAllowedDirection(def: FurniDef, currentDir: number): number
	local dirs = def.allowedDirs
	if #dirs == 0 then
		return 0
	end
	for i, d in dirs do
		if d == currentDir then
			return dirs[(i % #dirs) + 1]
		end
	end
	return dirs[1]
end

return table.freeze(FurniCatalog)
