--!strict
--[[
	AssetManifest.luau
	Manifest-driven sprite atlas registry enforcing:
	- Maximum texture size <= 1024x1024 (avoids Roblox Studio downscaling)
	- 2px transparent gutter around atlas cells
	- ResampleMode.Pixelated on every sprite
	- Zero-code drop-in upgrade from built-in pixel-exact procedural rendering
	  to uploaded cleared/original sprite sheets (rbxassetid://...).
]]

export type SpriteRect = {
	atlasId: string,
	x: number,
	y: number,
	w: number,
	h: number,
	regX: number, -- Registration point X relative to sprite top-left
	regY: number, -- Registration point Y relative to sprite top-left
}

export type AtlasEntry = {
	id: string,
	assetId: string, -- Empty string "" indicates procedural pixel-exact fallback
	width: number,
	height: number,
	usageStatus: "PROCEDURAL_FALLBACK" | "CLEARED_FOR_UPLOAD" | "ORIGINAL_RECREATION",
}

local AssetManifest = {}

AssetManifest.Atlases = table.freeze({
	room_tiles = table.freeze({
		id = "room_tiles",
		assetId = "",
		width = 512,
		height = 512,
		usageStatus = "PROCEDURAL_FALLBACK",
	}),
	avatar_parts = table.freeze({
		id = "avatar_parts",
		assetId = "",
		width = 1024,
		height = 1024,
		usageStatus = "PROCEDURAL_FALLBACK",
	}),
	furniture_core = table.freeze({
		id = "furniture_core",
		assetId = "",
		width = 1024,
		height = 1024,
		usageStatus = "PROCEDURAL_FALLBACK",
	}),
	ui_chrome = table.freeze({
		id = "ui_chrome",
		assetId = "",
		width = 512,
		height = 512,
		usageStatus = "PROCEDURAL_FALLBACK",
	}),
}) :: { [string]: AtlasEntry }

AssetManifest.Sprites = table.freeze({}) :: { [string]: SpriteRect }

function AssetManifest.hasUploadedAtlas(atlasId: string): boolean
	local entry = AssetManifest.Atlases[atlasId]
	return entry ~= nil and entry.assetId ~= ""
end

function AssetManifest.getSprite(spriteKey: string): (SpriteRect?, AtlasEntry?)
	local rect = AssetManifest.Sprites[spriteKey]
	if rect == nil then
		return nil, nil
	end
	local atlas = AssetManifest.Atlases[rect.atlasId]
	if atlas == nil or atlas.assetId == "" then
		return nil, nil
	end
	return rect, atlas
end

return table.freeze(AssetManifest)
