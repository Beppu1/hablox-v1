--!strict
--[[
	Signal.luau
	Lightweight synchronous event dispatcher (pure Luau, works identically in Roblox & standalone Luau).
]]

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
	Destroy: (self: Signal<T...>) -> (),
}

type ListenerEntry = {
	fn: (...any) -> (),
	connected: boolean,
}

local Signal = {}
Signal.__index = Signal

function Signal.new<T...>(): Signal<T...>
	local self = setmetatable({
		_listeners = {} :: { ListenerEntry },
	}, Signal)
	return (self :: any) :: Signal<T...>
end

function Signal:Connect(fn: (...any) -> ()): Connection
	local entry: ListenerEntry = {
		fn = fn,
		connected = true,
	}
	table.insert(self._listeners, entry)

	local conn: Connection = {
		Connected = true,
		Disconnect = function(c: Connection)
			if not c.Connected then
				return
			end
			c.Connected = false
			entry.connected = false
		end,
	}
	return conn
end

function Signal:Fire(...: any)
	local listeners = self._listeners
	local count = #listeners
	if count == 0 then
		return
	end
	-- Snapshot current listeners so connects/disconnects during Fire are safe
	local snapshot: { ListenerEntry } = table.create(count) :: any
	for i = 1, count do
		snapshot[i] = listeners[i]
	end
	for i = 1, count do
		local entry = snapshot[i]
		if entry.connected then
			entry.fn(...)
		end
	end
	-- Compact disconnected entries lazily
	local writeIdx = 1
	for readIdx = 1, #listeners do
		if listeners[readIdx].connected then
			if writeIdx ~= readIdx then
				listeners[writeIdx] = listeners[readIdx]
			end
			writeIdx += 1
		end
	end
	for i = writeIdx, #listeners do
		listeners[i] = nil :: any
	end
end

function Signal:Destroy()
	for _, entry in self._listeners do
		entry.connected = false
	end
	table.clear(self._listeners)
end

return Signal
