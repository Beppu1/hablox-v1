--!strict
--[[
	SpriteCodec.luau
	Pure Luau Base64 + Palette-Indexed RLE decoder for 1:1 Habbo Shockwave atlas packs.
	Decodes directly into a Roblox `buffer` of tightly-packed RGBA8888 bytes ready for
	`AssetService:CreateEditableImage` + `EditableImage:WritePixelsBuffer`.
	Zero Roblox runtime dependencies — 100% unit-testable in headless Luau.
]]

export type DecodedAtlas = {
	width: number,
	height: number,
	paletteCount: number,
	pixels: buffer,
}

local SpriteCodec = {}

-- Precompute Base64 reverse lookup table (ASCII byte -> 0..63, 255 = invalid/pad)
local B64_ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64_LUT = buffer.create(256)
buffer.fill(B64_LUT, 0, 255, 256)
for i = 1, #B64_ALPHABET do
	local byteVal = string.byte(B64_ALPHABET, i)
	buffer.writeu8(B64_LUT, byteVal, i - 1)
end

function SpriteCodec.decodeBase64(b64: string): buffer
	local len = #b64
	if len == 0 then
		return buffer.create(0)
	end

	local pad = 0
	if string.byte(b64, len) == 61 then -- '='
		pad += 1
		if len >= 2 and string.byte(b64, len - 1) == 61 then
			pad += 1
		end
	end

	local outLen = math.floor(len / 4) * 3 - pad
	local out = buffer.create(outLen)
	local src = buffer.fromstring(b64)

	local inPos = 0
	local outPos = 0
	while inPos + 3 < len do
		local c0 = buffer.readu8(B64_LUT, buffer.readu8(src, inPos))
		local c1 = buffer.readu8(B64_LUT, buffer.readu8(src, inPos + 1))
		local c2 = buffer.readu8(B64_LUT, buffer.readu8(src, inPos + 2))
		local c3 = buffer.readu8(B64_LUT, buffer.readu8(src, inPos + 3))
		inPos += 4

		local n0 = bit32.bor(bit32.lshift(c0, 2), bit32.rshift(c1, 4))
		if outPos < outLen then
			buffer.writeu8(out, outPos, n0)
			outPos += 1
		end
		if c2 ~= 255 and outPos < outLen then
			local n1 = bit32.bor(bit32.lshift(bit32.band(c1, 15), 4), bit32.rshift(c2, 2))
			buffer.writeu8(out, outPos, n1)
			outPos += 1
		end
		if c3 ~= 255 and outPos < outLen then
			local n2 = bit32.bor(bit32.lshift(bit32.band(c2, 3), 6), c3)
			buffer.writeu8(out, outPos, n2)
			outPos += 1
		end
	end

	return out
end

--[[
	Decodes our palette-indexed RLE atlas binary format:
	  [u16 LE width][u16 LE height][u16 LE paletteCount][u8 indexWidth (1 or 2)]
	  [paletteCount * 4 bytes RGBA8888]
	  [repeated: u8 runLen, u8/u16 LE paletteIdx]
]]
function SpriteCodec.decodeAtlas(dataB64: string): DecodedAtlas
	local bin = SpriteCodec.decodeBase64(dataB64)
	local binLen = buffer.len(bin)
	assert(binLen >= 7, "SpriteCodec: corrupt atlas header")

	local width = buffer.readu16(bin, 0)
	local height = buffer.readu16(bin, 2)
	local paletteCount = buffer.readu16(bin, 4)
	local indexWidth = buffer.readu8(bin, 6)

	local palOffset = 7
	local palBytes = paletteCount * 4
	local pos = palOffset + palBytes

	-- Preload palette as u32 RGBA values for ultra-fast buffer.writeu32 per pixel!
	local palU32 = table.create(paletteCount) :: { number }
	for i = 0, paletteCount - 1 do
		palU32[i + 1] = buffer.readu32(bin, palOffset + i * 4)
	end

	local totalPixels = width * height
	local pixels = buffer.create(totalPixels * 4)
	local px = 0

	if indexWidth == 2 then
		while px < totalPixels and pos + 2 < binLen do
			local run = buffer.readu8(bin, pos)
			local idx = buffer.readu16(bin, pos + 1)
			pos += 3
			local rgba32 = palU32[idx + 1] or 0
			local endPx = px + run
			if endPx > totalPixels then
				endPx = totalPixels
			end
			if rgba32 ~= 0 then
				for p = px, endPx - 1 do
					buffer.writeu32(pixels, p * 4, rgba32)
				end
			end
			px = endPx
		end
	else
		while px < totalPixels and pos + 1 < binLen do
			local run = buffer.readu8(bin, pos)
			local idx = buffer.readu8(bin, pos + 1)
			pos += 2
			local rgba32 = palU32[idx + 1] or 0
			local endPx = px + run
			if endPx > totalPixels then
				endPx = totalPixels
			end
			if rgba32 ~= 0 then
				for p = px, endPx - 1 do
					buffer.writeu32(pixels, p * 4, rgba32)
				end
			end
			px = endPx
		end
	end

	return {
		width = width,
		height = height,
		paletteCount = paletteCount,
		pixels = pixels,
	}
end

return table.freeze(SpriteCodec)
