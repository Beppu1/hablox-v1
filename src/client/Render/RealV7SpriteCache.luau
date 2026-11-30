--!strict
--[[
	RealV7SpriteCache.luau
	Runtime Roblox EditableImage Atlas Manager for 1:1 Authentic 2005-2006 Habbo Shockwave Art.
	Hydrates all 5 real Habbo atlases (hotel_view, room_arch, ui_chrome, furni, avatars) once
	via AssetService:CreateEditableImage + WritePixelsBuffer + Content.fromObject (or directly
	from rbxassetid:// if configured in AssetManifest.Atlases).
	Forces ResampleMode.Pixelated on every sprite for razor-sharp 1x / 2x classic pixel art.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetManifest = require(Shared.Config.AssetManifest)
local SpriteCodec = require(Shared.Assets.SpriteCodec)
local RealV7AtlasMeta = require(Shared.Assets.RealV7AtlasMeta)
local PackHotelView = require(Shared.Assets.RealV7Pack_HotelView)
local PackRoomArch = require(Shared.Assets.RealV7Pack_RoomArch)
local PackUIChrome = require(Shared.Assets.RealV7Pack_UIChrome)
local PackFurni = require(Shared.Assets.RealV7Pack_Furni)
local PackFurni2 = require(Shared.Assets.RealV7Pack_Furni2)
local PackFurni3 = require(Shared.Assets.RealV7Pack_Furni3)
local PackFurniSmall = require(Shared.Assets.RealV7Pack_FurniSmall)
local PackCatPages = require(Shared.Assets.RealV7Pack_CatPages)
local PackAvatars = require(Shared.Assets.RealV7Pack_Avatars)
local PackVolterFont = require(Shared.Assets.RealV7Pack_VolterFont)

type AtlasPack = {
	read name: string,
	read width: number,
	read height: number,
	read dataB64: string,
}

local PACK_DATA: { [string]: AtlasPack } = {
	hotel_view = PackHotelView,
	room_arch = PackRoomArch,
	ui_chrome = PackUIChrome,
	furni = PackFurni,
	furni_2 = PackFurni2,
	furni_3 = PackFurni3,
	furni_small = PackFurniSmall,
	cat_pages = PackCatPages,
	avatars = PackAvatars,
	volter_font = PackVolterFont,
}

-- Transparent multi-atlas fallthrough chains so every caller using "furni" or "ui_chrome"
-- automatically resolves official V9 expansion packs without knowing which page holds a sprite.
local FALLTHROUGH_ATLASES: { [string]: { string } } = {
	furni = { "furni", "furni_2", "furni_3" },
	ui_chrome = { "ui_chrome", "cat_pages" },
}

type CachedAtlas = {
	content: Content?,
	assetId: string?,
	editableImage: EditableImage?,
	width: number,
	height: number,
}

local RealV7SpriteCache = {}
local _cache: { [string]: CachedAtlas } = {}
local _failed: { [string]: boolean } = {}

local function loadAtlas(atlasName: string): CachedAtlas?
	local existing = _cache[atlasName]
	if existing ~= nil then
		return existing
	end
	if _failed[atlasName] then
		return nil
	end

	-- 1. Optional CDN rbxassetid:// override from AssetManifest.Atlases
	local overrideId = AssetManifest.Atlases[atlasName]
	if AssetManifest.hasAsset(overrideId) then
		local entry: CachedAtlas = {
			content = nil,
			assetId = overrideId,
			editableImage = nil,
			width = 0,
			height = 0,
		}
		_cache[atlasName] = entry
		return entry
	end

	-- 2. Decode embedded 1:1 Shockwave RLE atlas into a Roblox EditableImage
	local pack = PACK_DATA[atlasName]
	if pack == nil then
		_failed[atlasName] = true
		return nil
	end

	local ok, result = pcall(function()
		local decoded = SpriteCodec.decodeAtlas(pack.dataB64)
		local sizeVec = Vector2.new(decoded.width, decoded.height)
		local editableImg = AssetService:CreateEditableImage({ Size = sizeVec })
		if editableImg == nil then
			error("AssetService:CreateEditableImage returned nil (check EditableImage memory budget or Game Settings -> Security -> Allow Mesh/Image APIs)")
		end
		editableImg:WritePixelsBuffer(Vector2.zero, sizeVec, decoded.pixels)
		local content = Content.fromObject(editableImg)
		return {
			content = content,
			assetId = nil,
			editableImage = editableImg,
			width = decoded.width,
			height = decoded.height,
		} :: CachedAtlas
	end)

	if ok and result ~= nil then
		_cache[atlasName] = result :: CachedAtlas
		return result :: CachedAtlas
	else
		warn("[RealV7SpriteCache] Failed to hydrate atlas '" .. atlasName .. "': " .. tostring(result))
		_failed[atlasName] = true
		return nil
	end
end

function RealV7SpriteCache.preloadAll(): number
	local loaded = 0
	for name in PACK_DATA do
		if loadAtlas(name) ~= nil then
			loaded += 1
		end
	end
	return loaded
end

local function resolveSprite(atlasName: string, spriteKey: string): (string, RealV7AtlasMeta.SpriteRect?)
	local chain = FALLTHROUGH_ATLASES[atlasName]
	if chain ~= nil then
		for _, candidate in ipairs(chain) do
			local rect = RealV7AtlasMeta.getRect(candidate, spriteKey)
			if rect ~= nil then
				return candidate, rect
			end
		end
		return atlasName, nil
	end
	return atlasName, RealV7AtlasMeta.getRect(atlasName, spriteKey)
end

function RealV7SpriteCache.getRect(atlasName: string, spriteKey: string): RealV7AtlasMeta.SpriteRect?
	local _, rect = resolveSprite(atlasName, spriteKey)
	return rect
end

function RealV7SpriteCache.applySprite(
	imgLabel: ImageLabel,
	atlasName: string,
	spriteKey: string,
	tint: Color3?
): RealV7AtlasMeta.SpriteRect?
	local resolvedAtlas, rect = resolveSprite(atlasName, spriteKey)
	if rect == nil then
		return nil
	end
	local atlas = loadAtlas(resolvedAtlas)
	if atlas == nil then
		return nil
	end

	imgLabel.BackgroundTransparency = 1
	imgLabel.BorderSizePixel = 0
	imgLabel.ResampleMode = Enum.ResamplerMode.Pixelated
	imgLabel.ScaleType = Enum.ScaleType.Stretch
	if atlas.content ~= nil then
		imgLabel.ImageContent = atlas.content
	elseif atlas.assetId ~= nil then
		imgLabel.Image = atlas.assetId
	end
	imgLabel.ImageRectOffset = Vector2.new(rect.x, rect.y)
	imgLabel.ImageRectSize = Vector2.new(rect.w, rect.h)
	imgLabel.ImageColor3 = tint or Color3.fromRGB(255, 255, 255)
	return rect
end

function RealV7SpriteCache.applyAtlasRect(
	imgLabel: ImageLabel,
	atlasName: string,
	rx: number,
	ry: number,
	rw: number,
	rh: number,
	tint: Color3?
): boolean
	local atlas = loadAtlas(atlasName)
	if atlas == nil then
		return false
	end
	imgLabel.BackgroundTransparency = 1
	imgLabel.BorderSizePixel = 0
	imgLabel.ResampleMode = Enum.ResamplerMode.Pixelated
	imgLabel.ScaleType = Enum.ScaleType.Stretch
	if atlas.content ~= nil then
		imgLabel.ImageContent = atlas.content
	elseif atlas.assetId ~= nil then
		imgLabel.Image = atlas.assetId
	end
	imgLabel.ImageRectOffset = Vector2.new(rx, ry)
	imgLabel.ImageRectSize = Vector2.new(rw, rh)
	imgLabel.ImageColor3 = tint or Color3.fromRGB(255, 255, 255)
	return true
end

function RealV7SpriteCache.createSpriteLabel(
	parent: Instance,
	name: string,
	atlasName: string,
	spriteKey: string,
	tint: Color3?
): (ImageLabel, RealV7AtlasMeta.SpriteRect?)
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	local rect = RealV7SpriteCache.applySprite(img, atlasName, spriteKey, tint)
	if rect ~= nil then
		img.Size = UDim2.fromOffset(rect.w, rect.h)
	end
	img.Parent = parent
	return img, rect
end

return RealV7SpriteCache
