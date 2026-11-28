--!strict
--[[
	BadgeCatalog.luau
	Classic 2005-2006 Habbo V7 badge definitions for the Badge Dialog (Badge Manager Class.ls)
	and bottom-right Info Stand.
]]

export type BadgeDef = {
	read code: string,
	read title: string,
	read description: string,
	read bgRGB: { number },
	read fgRGB: { number },
	read borderRGB: { number },
	read glyph: string,
}

local Badges: { [string]: BadgeDef } = {
	NEW = table.freeze({
		code = "NEW",
		title = "Hotel Guest",
		description = "Classic 2005 Habbo Hotel check-in badge.",
		bgRGB = table.freeze({ 238, 198, 66 }),
		fgRGB = table.freeze({ 48, 34, 12 }),
		borderRGB = table.freeze({ 112, 82, 20 }),
		glyph = "H",
	}),
	HC1 = table.freeze({
		code = "HC1",
		title = "Habbo Club",
		description = "Classic Habbo Club silver membership badge.",
		bgRGB = table.freeze({ 214, 180, 62 }),
		fgRGB = table.freeze({ 255, 255, 255 }),
		borderRGB = table.freeze({ 96, 72, 18 }),
		glyph = "HC",
	}),
	HC2 = table.freeze({
		code = "HC2",
		title = "HC Gold",
		description = "Senior Habbo Club gold badge.",
		bgRGB = table.freeze({ 242, 164, 34 }),
		fgRGB = table.freeze({ 58, 30, 6 }),
		borderRGB = table.freeze({ 116, 62, 12 }),
		glyph = "HC+",
	}),
	GLD = table.freeze({
		code = "GLD",
		title = "Guide Star",
		description = "Helpful hotel regular and room host.",
		bgRGB = table.freeze({ 66, 148, 204 }),
		fgRGB = table.freeze({ 255, 255, 255 }),
		borderRGB = table.freeze({ 28, 72, 112 }),
		glyph = "*",
	}),
}

local BadgeCatalog = {}
BadgeCatalog.Badges = table.freeze(Badges)
BadgeCatalog.DefaultStarterBadges = table.freeze({ "NEW", "HC1", "GLD" })

function BadgeCatalog.get(code: string): BadgeDef?
	return Badges[code]
end

return table.freeze(BadgeCatalog)
