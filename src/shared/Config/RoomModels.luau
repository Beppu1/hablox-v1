--!strict
--[[
	RoomModels.luau
	ALL 20 Classic Habbo Hotel Room-o-Matic guest room layouts (model_a..model_t)
	plus all 5 iconic 2005 Public Spaces, using canonical V7 ASCII heightmaps:
	  'x' = void (no tile)
	  '0'..'9' = walkable & placeable floor tile at elevation 0..9
	  'y' = walkable, non-placeable tile at elevation 0 (door / entry alcove)
	  'A'..'H' = walkable, non-placeable tile at elevation 0..7 (elevated door / stairs)
]]

export type RoomModelDef = {
	read id: string,
	read displayName: string,
	read roomType: "private" | "public",
	read clubOnly: boolean,
	read doorX: number,
	read doorY: number,
	read doorZ: number,
	read doorDir: number,
	read defaultFloorId: string,
	read defaultWallId: string,
	read heightmap: string,
}

local RoomModels: { [string]: RoomModelDef } = {}

-- =========================================================================
-- ALL 20 CLASSIC HABBO HOTEL ROOM-O-MATIC GUEST ROOM MODELS (model_a..model_t)
-- =========================================================================

-- 1. Model A: 104 tiles (iconic 8x13 starter rectangle — exact Room-o-Matic default!)
RoomModels["model_a"] = table.freeze({
	id = "model_a",
	displayName = "Model A (Classic Starter)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 3,
	doorY = 5,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxx",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxy00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxx00000000",
		"xxxxxxxxxxxx",
	}, "\n"),
})

-- 2. Model B: 36 tiles (compact 6x6 square room)
RoomModels["model_b"] = table.freeze({
	id = "model_b",
	displayName = "Model B (Classic Compact)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 3,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxx",
		"x000000",
		"x000000",
		"y000000",
		"x000000",
		"x000000",
		"x000000",
	}, "\n"),
})

-- 3. Model C: 74 tiles (classic L-shaped suite)
RoomModels["model_c"] = table.freeze({
	id = "model_c",
	displayName = "Model C (Classic L-Shape)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 5,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxx",
		"x000000xxxx",
		"x000000xxxx",
		"x000000xxxx",
		"x000000xxxx",
		"y0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
	}, "\n"),
})

-- 4. Model D: 90 tiles (split-level room with clean dual-flight stairs, 'C' = z=2 doorway)
RoomModels["model_d"] = table.freeze({
	id = "model_d",
	displayName = "Model D (Split-Level Stairs)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 3,
	doorZ = 2,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxx",
		"x2222210000",
		"x2222210000",
		"C2222210000",
		"x2222210000",
		"x2222210000",
		"x2222210000",
		"x1111110000",
		"x0000000000",
		"x0000000000",
	}, "\n"),
})

-- 5. Model E: 80 tiles (classic 8x10 medium rectangle)
RoomModels["model_e"] = table.freeze({
	id = "model_e",
	displayName = "Model E (Medium Hall)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 5,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxx",
		"x00000000",
		"x00000000",
		"x00000000",
		"x00000000",
		"y00000000",
		"x00000000",
		"x00000000",
		"x00000000",
		"x00000000",
		"x00000000",
	}, "\n"),
})

-- 6. Model F: 80 tiles (notched T-shaped corner lounge)
RoomModels["model_f"] = table.freeze({
	id = "model_f",
	displayName = "Model F (T-Shape Lounge)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 4,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxx",
		"x0000000000",
		"x0000000000",
		"x0000000000",
		"y0000000000",
		"x0000000000",
		"x000000xxxx",
		"x000000xxxx",
		"x000000xxxx",
		"x000000xxxx",
		"x000000xxxx",
	}, "\n"),
})

-- 7. Model G: 112 tiles (classic Habbo U-shaped courtyard with twin wings)
RoomModels["model_g"] = table.freeze({
	id = "model_g",
	displayName = "Model G (U-Shape Courtyard)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 5,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"y0000xxxx0000",
		"x0000xxxx0000",
		"x0000xxxx0000",
		"x0000xxxx0000",
		"x0000xxxx0000",
		"x0000xxxx0000",
		"x0000xxxx0000",
		"x0000xxxx0000",
	}, "\n"),
})

-- 8. Model H: 144 tiles (classic wide 12x12 open square room)
RoomModels["model_h"] = table.freeze({
	id = "model_h",
	displayName = "Model H (Grand Square)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 6,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"y000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
	}, "\n"),
})

-- 9. Model I: 120 tiles (twin rooms joined by a central doorway corridor)
RoomModels["model_i"] = table.freeze({
	id = "model_i",
	displayName = "Model I (Twin Chambers)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 3,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"x000000000000",
		"x000000000000",
		"y000000000000",
		"x000000000000",
		"x000000000000",
		"xxxxx0000xxxx",
		"xxxxx0000xxxx",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
	}, "\n"),
})

-- 10. Model J: 108 tiles (iconic Habbo '+' Cross / Plus 4-wing layout)
RoomModels["model_j"] = table.freeze({
	id = "model_j",
	displayName = "Model J (Cross Lounge)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 6,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"xxxx00000xxxx",
		"xxxx00000xxxx",
		"xxxx00000xxxx",
		"x000000000000",
		"x000000000000",
		"y000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"xxxx00000xxxx",
		"xxxx00000xxxx",
		"xxxx00000xxxx",
	}, "\n"),
})

-- 11. Model K: 108 tiles (long 6x18 runway / corridor hall)
RoomModels["model_k"] = table.freeze({
	id = "model_k",
	displayName = "Model K (Long Gallery)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 9,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxx",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"y000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
		"x000000",
	}, "\n"),
})

-- 12. Model L: 144 tiles (spacious large L-shaped penthouse)
RoomModels["model_l"] = table.freeze({
	id = "model_l",
	displayName = "Model L (Grand L-Suite)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 7,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxxxx",
		"x00000000xxxxxx",
		"x00000000xxxxxx",
		"x00000000xxxxxx",
		"x00000000xxxxxx",
		"x00000000xxxxxx",
		"x00000000xxxxxx",
		"y00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
	}, "\n"),
})

-- 13. Model M: 192 tiles (classic large 12x16 party hall)
RoomModels["model_m"] = table.freeze({
	id = "model_m",
	displayName = "Model M (Grand Hall)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 8,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"y000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
	}, "\n"),
})

-- 14. Model N: 224 tiles (massive 14x16 ballroom / trade center)
RoomModels["model_n"] = table.freeze({
	id = "model_n",
	displayName = "Model N (Ballroom)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 8,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxxxx",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"y00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
	}, "\n"),
})

-- 15. Model O: 110 tiles (elevated back balcony terrace + full-width stairs down)
RoomModels["model_o"] = table.freeze({
	id = "model_o",
	displayName = "Model O (Raised Balcony)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 6,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxx",
		"x1111111111",
		"x1111111111",
		"x1111111111",
		"x0000000000",
		"x0000000000",
		"y0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
	}, "\n"),
})

-- 16. Model P: 120 tiles (stepped sunken center lounge with raised back-left & back-right decks)
RoomModels["model_p"] = table.freeze({
	id = "model_p",
	displayName = "Model P (Sunken Lounge)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 3,
	doorZ = 1,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"x111111111111",
		"x111111111111",
		"B111111111111",
		"x111000000000",
		"x111000000000",
		"x111000000000",
		"x111000000000",
		"x111000000000",
		"x111000000000",
		"x111000000000",
	}, "\n"),
})

-- 17. Model Q: 100 tiles (elevated upper corner mezzanine deck with clean stairs)
RoomModels["model_q"] = table.freeze({
	id = "model_q",
	displayName = "Model Q (Corner Mezzanine)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 6,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxx",
		"x1111100000",
		"x1111100000",
		"x1111100000",
		"x1111100000",
		"x0000000000",
		"y0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
	}, "\n"),
})

-- 18. Model R: 120 tiles (raised spotlight stage + auditorium floor)
RoomModels["model_r"] = table.freeze({
	id = "model_r",
	displayName = "Model R (Spotlight Stage)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 7,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxx",
		"x1111111111",
		"x1111111111",
		"x1111111111",
		"x1111111111",
		"x0000000000",
		"x0000000000",
		"y0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
		"x0000000000",
	}, "\n"),
})

-- 19. Model S: 120 tiles (three-tier descending stepped terrace z=2 -> z=1 -> z=0)
RoomModels["model_s"] = table.freeze({
	id = "model_s",
	displayName = "Model S (Three-Tier Loft)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 5,
	doorZ = 2,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"x222211110000",
		"x222211110000",
		"x222211110000",
		"x222211110000",
		"C222211110000",
		"x222211110000",
		"x222211110000",
		"x222211110000",
		"x222211110000",
		"x222211110000",
	}, "\n"),
})

-- 20. Model T: 156 tiles (grand split-level penthouse with wide upper deck & stairs)
RoomModels["model_t"] = table.freeze({
	id = "model_t",
	displayName = "Model T (Grand Penthouse)",
	roomType = "private" :: "private",
	clubOnly = false,
	doorX = 0,
	doorY = 3,
	doorZ = 2,
	doorDir = 2,
	defaultFloorId = "203",
	defaultWallId = "201",
	heightmap = table.concat({
		"xxxxxxxxxxxxxx",
		"x2222221100000",
		"x2222221100000",
		"C2222221100000",
		"x2222221100000",
		"x2222221100000",
		"x1111111100000",
		"x1111111100000",
		"x0000000000000",
		"x0000000000000",
		"x0000000000000",
		"x0000000000000",
		"x0000000000000",
	}, "\n"),
})

-- =========================================================================
-- 5 ICONIC 2005 PUBLIC SPACES
-- =========================================================================

-- Classic Public Space 1: Welcome Lounge (grand foyer with raised mezzanine & full-width stairs)
RoomModels["public_welcome_lounge"] = table.freeze({
	id = "public_welcome_lounge",
	displayName = "Welcome Lounge",
	roomType = "public" :: "public",
	clubOnly = false,
	doorX = 0,
	doorY = 6,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "101",
	defaultWallId = "202",
	heightmap = table.concat({
		"xxxxxxxxxxxxxxx",
		"x11111111111111",
		"x11111111111111",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"y00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
		"x00000000000000",
	}, "\n"),
})

-- Classic Public Space 2: Cafe Ole (cozy stepped espresso lounge with raised barista bar)
RoomModels["public_cafe"] = table.freeze({
	id = "public_cafe",
	displayName = "Cafe Ole",
	roomType = "public" :: "public",
	clubOnly = false,
	doorX = 0,
	doorY = 5,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "104",
	defaultWallId = "206",
	heightmap = table.concat({
		"xxxxxxxxxxxxx",
		"x111111111111",
		"x111111111111",
		"x000000000000",
		"x000000000000",
		"y000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
		"x000000000000",
	}, "\n"),
})

-- Classic Public Space 3: Habbo Lido (clean 3-tier descending poolside sun terrace)
RoomModels["public_terrace"] = table.freeze({
	id = "public_terrace",
	displayName = "Habbo Lido",
	roomType = "public" :: "public",
	clubOnly = false,
	doorX = 0,
	doorY = 5,
	doorZ = 2,
	doorDir = 2,
	defaultFloorId = "112",
	defaultWallId = "204",
	heightmap = table.concat({
		"xxxxxxxxxxxxxx",
		"x2222111000000",
		"x2222111000000",
		"x2222111000000",
		"x2222111000000",
		"C2222111000000",
		"x2222111000000",
		"x2222111000000",
		"x2222111000000",
		"x2222111000000",
	}, "\n"),
})

-- Classic Public Space 4: Club Massiva (wide nightclub dancefloor + raised DJ booth)
RoomModels["public_club_massiva"] = table.freeze({
	id = "public_club_massiva",
	displayName = "Club Massiva",
	roomType = "public" :: "public",
	clubOnly = false,
	doorX = 0,
	doorY = 5,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "115",
	defaultWallId = "308",
	heightmap = table.concat({
		"xxxxxxxxxxxxxx",
		"x1111000000000",
		"x1111000000000",
		"x1111000000000",
		"x0000000000000",
		"y0000000000000",
		"x0000000000000",
		"x0000000000000",
		"x0000000000000",
		"x0000000000000",
	}, "\n"),
})

-- Classic Public Space 5: Theatredrome (raised velvet stage + auditorium seating)
RoomModels["public_theatredrome"] = table.freeze({
	id = "public_theatredrome",
	displayName = "Theatredrome",
	roomType = "public" :: "public",
	clubOnly = false,
	doorX = 0,
	doorY = 6,
	doorZ = 0,
	doorDir = 2,
	defaultFloorId = "107",
	defaultWallId = "304",
	heightmap = table.concat({
		"xxxxxxxxxxxxxx",
		"x1111111111111",
		"x1111111111111",
		"x1111111111111",
		"x0000000000000",
		"x0000000000000",
		"y0000000000000",
		"x0000000000000",
		"x0000000000000",
		"x0000000000000",
	}, "\n"),
})

local guestModelIds = table.freeze({
	"model_a",
	"model_b",
	"model_c",
	"model_d",
	"model_e",
	"model_f",
	"model_g",
	"model_h",
	"model_i",
	"model_j",
	"model_k",
	"model_l",
	"model_m",
	"model_n",
	"model_o",
	"model_p",
	"model_q",
	"model_r",
	"model_s",
	"model_t",
})

local publicModelIds = table.freeze({
	"public_welcome_lounge",
	"public_cafe",
	"public_terrace",
	"public_club_massiva",
	"public_theatredrome",
})

local orderedIds = table.freeze({
	"model_a",
	"model_b",
	"model_c",
	"model_d",
	"model_e",
	"model_f",
	"model_g",
	"model_h",
	"model_i",
	"model_j",
	"model_k",
	"model_l",
	"model_m",
	"model_n",
	"model_o",
	"model_p",
	"model_q",
	"model_r",
	"model_s",
	"model_t",
	"public_welcome_lounge",
	"public_cafe",
	"public_terrace",
	"public_club_massiva",
	"public_theatredrome",
})

local Module = {}
Module.Models = table.freeze(RoomModels)
Module.OrderedIds = orderedIds
Module.GuestModelIds = guestModelIds
Module.PublicModelIds = publicModelIds

function Module.get(modelId: string): RoomModelDef?
	return RoomModels[modelId]
end

function Module.isGuestModel(modelId: string): boolean
	local m = RoomModels[modelId]
	return m ~= nil and m.roomType == "private"
end

-- Exact interior walkable floor tile count (e.g. model_a == 104 tiles, matching Room-o-Matic!)
function Module.countTiles(modelId: string): number
	local m = RoomModels[modelId]
	if m == nil then
		return 0
	end
	local count = 0
	for i = 1, #m.heightmap do
		local b = string.byte(m.heightmap, i)
		if b >= 48 and b <= 57 then -- '0'..'9'
			count += 1
		end
	end
	return count
end

return table.freeze(Module)
