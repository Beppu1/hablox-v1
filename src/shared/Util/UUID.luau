--!strict
--[[
	UUID.luau
	Deterministic/random UUIDv4-style identifier generator (works in Roblox & standalone Luau).
]]

local UUID = {}
local _counter = 0

function UUID.generate(prefix: string?): string
	_counter += 1
	local a = math.random(0, 0xFFFF)
	local b = math.random(0, 0xFFFF)
	local c = bit32.bor(bit32.band(math.random(0, 0xFFFF), 0x0FFF), 0x4000)
	local d = bit32.bor(bit32.band(math.random(0, 0xFFFF), 0x3FFF), 0x8000)
	local e = math.random(0, 0xFFFF)
	local id = string.format("%04x%04x-%04x-%04x-%04x-%06x", a, b, c, d, e, _counter % 0x1000000)
	if prefix ~= nil and prefix ~= "" then
		return prefix .. "_" .. id
	end
	return id
end

return table.freeze(UUID)
