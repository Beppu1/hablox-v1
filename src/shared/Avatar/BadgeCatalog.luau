--!strict
--[[
	BadgeCatalog.luau
	Authentic 2005-2006 Habbo V7 badge definitions mapped 1:1 to real Shockwave pixel-art
	badges from hh_club.cst & hh_interface.cst (`badge_HC1`, `badge_HC2`, `badge_NWB`,
	`badge_HBA`, `badge_SHA`, `badge_ADM`).
]]

export type BadgeDef = {
	read code: string,
	read title: string,
	read description: string,
	read spriteKey: string,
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
		spriteKey = "badge_NWB",
		bgRGB = table.freeze({ 238, 198, 66 }),
		fgRGB = table.freeze({ 48, 34, 12 }),
		borderRGB = table.freeze({ 112, 82, 20 }),
		glyph = "H",
	}),
	HC1 = table.freeze({
		code = "HC1",
		title = "Habbo Club",
		description = "Classic Habbo Club silver membership badge.",
		spriteKey = "badge_HC1",
		bgRGB = table.freeze({ 214, 180, 62 }),
		fgRGB = table.freeze({ 255, 255, 255 }),
		borderRGB = table.freeze({ 96, 72, 18 }),
		glyph = "HC",
	}),
	HC2 = table.freeze({
		code = "HC2",
		title = "HC Gold",
		description = "Senior Habbo Club gold 12-month badge.",
		spriteKey = "badge_HC2",
		bgRGB = table.freeze({ 242, 164, 34 }),
		fgRGB = table.freeze({ 58, 30, 6 }),
		borderRGB = table.freeze({ 116, 62, 12 }),
		glyph = "HC+",
	}),
	GLD = table.freeze({
		code = "GLD",
		title = "Gold Hobba Star",
		description = "Helpful hotel regular and room host.",
		spriteKey = "badge_HBA",
		bgRGB = table.freeze({ 232, 186, 48 }),
		fgRGB = table.freeze({ 255, 255, 255 }),
		borderRGB = table.freeze({ 116, 82, 18 }),
		glyph = "*",
	}),
	NWB = table.freeze({
		code = "NWB",
		title = "Silver Hobba",
		description = "Classic 2005 Silver Hobba volunteer helper.",
		spriteKey = "badge_NWB",
		bgRGB = table.freeze({ 168, 196, 212 }),
		fgRGB = table.freeze({ 28, 52, 68 }),
		borderRGB = table.freeze({ 72, 102, 120 }),
		glyph = "SH",
	}),
	HBA = table.freeze({
		code = "HBA",
		title = "Gold Hobba",
		description = "Classic 2005 Gold Hobba safety ambassador.",
		spriteKey = "badge_HBA",
		bgRGB = table.freeze({ 242, 198, 66 }),
		fgRGB = table.freeze({ 58, 36, 10 }),
		borderRGB = table.freeze({ 124, 86, 22 }),
		glyph = "GH",
	}),
	SHA = table.freeze({
		code = "SHA",
		title = "Habbo X Guide",
		description = "Classic 2005-2006 Habbo eXpert hotel guide.",
		spriteKey = "badge_SHA",
		bgRGB = table.freeze({ 66, 148, 204 }),
		fgRGB = table.freeze({ 255, 255, 255 }),
		borderRGB = table.freeze({ 28, 72, 112 }),
		glyph = "X",
	}),
	ADM = table.freeze({
		code = "ADM",
		title = "Habbo Staff",
		description = "Official Hotel Manager & Staff badge.",
		spriteKey = "badge_ADM",
		bgRGB = table.freeze({ 226, 162, 34 }),
		fgRGB = table.freeze({ 48, 24, 6 }),
		borderRGB = table.freeze({ 116, 62, 12 }),
		glyph = "ADM",
	}),
}

local BadgeCatalog = {}
BadgeCatalog.Badges = table.freeze(Badges)
BadgeCatalog.DefaultStarterBadges = table.freeze({ "NEW", "HC1", "HC2", "GLD", "SHA" })

function BadgeCatalog.get(code: string): BadgeDef?
	return Badges[code]
end

function BadgeCatalog.getSpriteKey(code: string): string?
	local def = Badges[code]
	return if def ~= nil then def.spriteKey else nil
end

return table.freeze(BadgeCatalog)
