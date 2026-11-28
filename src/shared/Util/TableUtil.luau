--!strict
--[[
	TableUtil.luau
	Small, deterministic table utilities with zero Roblox runtime dependencies.
]]

local TableUtil = {}

function TableUtil.shallowCopy<K, V>(tbl: { [K]: V }): { [K]: V }
	local out: { [K]: V } = {}
	for k, v in tbl do
		out[k] = v
	end
	return out
end

function TableUtil.deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return (value :: any) :: T
	end
	local out: { [any]: any } = {}
	for k, v in (value :: any) do
		out[TableUtil.deepCopy(k)] = TableUtil.deepCopy(v)
	end
	return (out :: any) :: T
end

function TableUtil.arrayCopy<T>(arr: { T }): { T }
	local out = table.create(#arr)
	for i = 1, #arr do
		out[i] = arr[i]
	end
	return out
end

return table.freeze(TableUtil)
