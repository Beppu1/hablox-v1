--!strict
--[[
	FigureCodec.luau
	Exact Habbo Release 7 (2005) 25-digit avatar figure string codec.
	Verified directly from hh_shared/Cast External ParentScript 32 - Figure System Class.ls:
	  Part serialization order: ["hr", "hd", "lg", "sh", "ch"]
	  Each part = 3-digit zero-padded setId + 2-digit zero-padded colorId (5 digits x 5 = 25 digits).
	Also implements V7 bright-white Ink 41 clamp (R+G+B > 238*3 -> #EEEEEE).
]]

local Constants = require("../Config/Constants")

export type FigurePartEntry = {
	setId: number,
	colorId: number,
}

export type AvatarFigure = {
	hr: FigurePartEntry, -- Hair
	hd: FigurePartEntry, -- Head & Skin
	lg: FigurePartEntry, -- Legs / Trousers
	sh: FigurePartEntry, -- Shoes
	ch: FigurePartEntry, -- Chest / Shirt
}

export type Gender = "M" | "F"

export type RGBTuple = { number } -- { r, g, b } in 0..255

local FigureCodec = {}

-- Classic 2005 Habbo starter palettes (index 1..N -> RGB 0..255)
FigureCodec.SKIN_PALETTE = table.freeze({
	[1] = table.freeze({ 255, 203, 152 }), -- Classic light peach
	[2] = table.freeze({ 244, 187, 134 }), -- Warm tan
	[3] = table.freeze({ 223, 166, 111 }), -- Olive / golden
	[4] = table.freeze({ 196, 134, 83 }), -- Medium brown
	[5] = table.freeze({ 149, 91, 52 }), -- Deep brown
	[6] = table.freeze({ 102, 58, 34 }), -- Dark espresso
}) :: { [number]: RGBTuple }

FigureCodec.CLOTHING_PALETTE = table.freeze({
	[1] = table.freeze({ 238, 238, 238 }), -- V7 clamped white (#EEEEEE)
	[2] = table.freeze({ 45, 45, 45 }), -- Classic charcoal
	[3] = table.freeze({ 78, 128, 188 }), -- Classic Habbo denim blue
	[4] = table.freeze({ 204, 68, 68 }), -- Classic red
	[5] = table.freeze({ 76, 156, 86 }), -- Classic green
	[6] = table.freeze({ 232, 188, 62 }), -- Classic gold / yellow
	[7] = table.freeze({ 158, 92, 176 }), -- Classic purple
	[8] = table.freeze({ 232, 128, 168 }), -- Classic pink
	[9] = table.freeze({ 224, 126, 52 }), -- Classic orange
	[10] = table.freeze({ 116, 84, 58 }), -- Classic brown
	[11] = table.freeze({ 92, 178, 186 }), -- Classic teal
	[12] = table.freeze({ 138, 144, 152 }), -- Classic slate grey
}) :: { [number]: RGBTuple }

FigureCodec.HAIR_PALETTE = table.freeze({
	[1] = table.freeze({ 66, 46, 30 }), -- Classic chestnut brown
	[2] = table.freeze({ 34, 34, 34 }), -- Jet black
	[3] = table.freeze({ 226, 190, 88 }), -- Classic blonde
	[4] = table.freeze({ 184, 78, 38 }), -- Ginger / auburn
	[5] = table.freeze({ 158, 158, 158 }), -- Silver grey
	[6] = table.freeze({ 196, 52, 82 }), -- Punk red
	[7] = table.freeze({ 62, 122, 198 }), -- Electric blue
	[8] = table.freeze({ 124, 68, 164 }), -- Violet
}) :: { [number]: RGBTuple }

FigureCodec.DEFAULT_FIGURE_M = "1000118001270032900221004" -- hr=100-01, hd=180-01, lg=270-03, sh=290-02, ch=210-04
FigureCodec.DEFAULT_FIGURE_F = "5000360001700037300263008" -- hr=500-03, hd=600-01, lg=700-03, sh=730-02, ch=630-08

function FigureCodec.clampV7White(r: number, g: number, b: number): (number, number, number)
	if (r + g + b) > Constants.V7_BRIGHT_WHITE_SUM_MAX then
		return 238, 238, 238
	end
	return math.clamp(math.floor(r), 0, 255),
		math.clamp(math.floor(g), 0, 255),
		math.clamp(math.floor(b), 0, 255)
end

function FigureCodec.isValidString(figureStr: string): boolean
	if type(figureStr) ~= "string" or #figureStr ~= 25 then
		return false
	end
	return string.match(figureStr, "^%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d%d$") ~= nil
end

function FigureCodec.decode(figureStr: string): AvatarFigure?
	if not FigureCodec.isValidString(figureStr) then
		return nil
	end

	local parts: { [string]: FigurePartEntry } = {}
	for idx, partKey in Constants.V7_FIGURE_PART_ORDER do
		local startPos = (idx - 1) * 5 + 1
		local setNum = tonumber(string.sub(figureStr, startPos, startPos + 2))
		local colorNum = tonumber(string.sub(figureStr, startPos + 3, startPos + 4))
		if setNum == nil or colorNum == nil then
			return nil
		end
		parts[partKey] = {
			setId = setNum,
			colorId = colorNum,
		}
	end

	return {
		hr = parts["hr"],
		hd = parts["hd"],
		lg = parts["lg"],
		sh = parts["sh"],
		ch = parts["ch"],
	}
end

function FigureCodec.encode(figure: AvatarFigure): string
	local chunks = table.create(5)
	local map: { [string]: FigurePartEntry } = figure :: any
	for idx, partKey in Constants.V7_FIGURE_PART_ORDER do
		local entry = map[partKey]
		local setId = math.clamp(math.floor(entry.setId), 0, 999)
		local colorId = math.clamp(math.floor(entry.colorId), 0, 99)
		chunks[idx] = string.format("%03d%02d", setId, colorId)
	end
	return table.concat(chunks)
end

function FigureCodec.resolvePartRGB(partKey: string, colorId: number): RGBTuple
	local palette: { [number]: RGBTuple }
	if partKey == "hd" then
		palette = FigureCodec.SKIN_PALETTE
	elseif partKey == "hr" then
		palette = FigureCodec.HAIR_PALETTE
	else
		palette = FigureCodec.CLOTHING_PALETTE
	end

	local count = #palette
	local normalized = ((math.max(1, math.floor(colorId)) - 1) % count) + 1
	local rgb = palette[normalized]
	local r, g, b = FigureCodec.clampV7White(rgb[1], rgb[2], rgb[3])
	return { r, g, b }
end

function FigureCodec.normalizeGender(gender: string?): Gender
	if gender == "F" or gender == "f" then
		return "F"
	end
	return "M"
end

function FigureCodec.defaultForUserId(userId: number): (string, Gender)
	-- Deterministic varied classic 2005 starter look per userId
	local absId = math.abs(math.floor(userId))
	local gender: Gender = if (absId % 2 == 1) then "F" else "M"
	local hairColor = (absId % #FigureCodec.HAIR_PALETTE) + 1
	local skinColor = (math.floor(absId / 2) % #FigureCodec.SKIN_PALETTE) + 1
	local shirtColor = (math.floor(absId / 3) % #FigureCodec.CLOTHING_PALETTE) + 1
	local legColor = ((shirtColor + 2) % #FigureCodec.CLOTHING_PALETTE) + 1
	local shoeColor = 2

	local figure: AvatarFigure = {
		hr = { setId = if gender == "F" then 500 else 100, colorId = hairColor },
		hd = { setId = if gender == "F" then 600 else 180, colorId = skinColor },
		lg = { setId = if gender == "F" then 700 else 270, colorId = legColor },
		sh = { setId = if gender == "F" then 730 else 290, colorId = shoeColor },
		ch = { setId = if gender == "F" then 630 else 210, colorId = shirtColor },
	}
	return FigureCodec.encode(figure), gender
end

return table.freeze(FigureCodec)
