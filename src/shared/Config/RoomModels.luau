--!strict
--[[
	RoomModels.luau
	Classic 2005-2006 Habbo guest room & public space layouts using canonical V7 ASCII heightmaps:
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

-- Classic Model A: 104 tiles (iconic starter room)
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

-- Classic Model B: Compact square room (6x6 interior)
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

-- Classic Model C: L-shaped room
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

-- Classic Model D: Split-level room with clean dual-flight stairs ('C' = z=2 non-placeable doorway)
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

local orderedIds = table.freeze({
	"model_a",
	"model_b",
	"model_c",
	"model_d",
	"public_welcome_lounge",
	"public_cafe",
	"public_terrace",
	"public_club_massiva",
	"public_theatredrome",
})

local guestModelIds = table.freeze({ "model_a", "model_b", "model_c", "model_d" })
local publicModelIds = table.freeze({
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

return table.freeze(Module)
