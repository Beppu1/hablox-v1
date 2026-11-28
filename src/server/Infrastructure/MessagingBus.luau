--!strict
--[[
	MessagingBus.luau
	Sharded cross-server pub/sub topic router for Presence, Console PM alerts & Doorbells (Milestone 4).
	- Shards user-targeted events across N fixed MessagingService topics (`HabloxBus_Shard_0..N-1`)
	  to stay comfortably below Roblox MessagingService per-topic throughput limits
	- Supports local loopback backend for Studio single-server playtesting and deterministic tests
]]

export type BusMessage = {
	kind: "PRESENCE" | "CONSOLE_PM" | "FRIEND_REQUEST" | "DOORBELL",
	targetUserId: number,
	fromJobId: string,
	payload: any,
}

export type PubSubBackend = {
	publishAsync: (topic: string, message: BusMessage) -> boolean,
	subscribeAsync: (topic: string, callback: (message: BusMessage) -> ()) -> (() -> ()),
}

export type MessagingBusInstance = {
	getShardTopic: (self: MessagingBusInstance, userId: number) -> string,
	publishToUser: (
		self: MessagingBusInstance,
		targetUserId: number,
		kind: "PRESENCE" | "CONSOLE_PM" | "FRIEND_REQUEST" | "DOORBELL",
		payload: any
	) -> boolean,
	subscribeAllShards: (self: MessagingBusInstance, handler: (msg: BusMessage) -> ()) -> (),
	destroy: (self: MessagingBusInstance) -> (),
}

type BusState = {
	_jobId: string,
	_shardCount: number,
	_backend: PubSubBackend,
	_unsubs: { () -> () },
}

local MessagingBus = {}
MessagingBus.__index = MessagingBus

function MessagingBus.new(
	jobId: string,
	shardCount: number?,
	backend: PubSubBackend?
): MessagingBusInstance
	local localTopics: { [string]: { (BusMessage) -> () } } = {}
	local resolvedBackend: PubSubBackend = backend or {
		publishAsync = function(topic: string, message: BusMessage): boolean
			local subs = localTopics[topic]
			if subs ~= nil then
				for _, fn in subs do
					fn(message)
				end
			end
			return true
		end,
		subscribeAsync = function(topic: string, callback: (message: BusMessage) -> ()): () -> ()
			local subs = localTopics[topic]
			if subs == nil then
				subs = {}
				localTopics[topic] = subs
			end
			table.insert(subs, callback)
			return function()
				for i, fn in subs do
					if fn == callback then
						table.remove(subs, i)
						break
					end
				end
			end
		end,
	}

	local self: BusState = {
		_jobId = jobId,
		_shardCount = math.max(1, math.min(16, shardCount or 8)),
		_backend = resolvedBackend,
		_unsubs = {},
	}
	setmetatable(self :: any, MessagingBus)
	return (self :: any) :: MessagingBusInstance
end

function MessagingBus.getShardTopic(self: BusState, userId: number): string
	local shard = math.abs(math.floor(userId)) % self._shardCount
	return "HabloxBus_Shard_" .. tostring(shard)
end

function MessagingBus.publishToUser(
	self: BusState,
	targetUserId: number,
	kind: "PRESENCE" | "CONSOLE_PM" | "FRIEND_REQUEST" | "DOORBELL",
	payload: any
): boolean
	local topic = MessagingBus.getShardTopic(self, targetUserId)
	return self._backend.publishAsync(topic, {
		kind = kind,
		targetUserId = targetUserId,
		fromJobId = self._jobId,
		payload = payload,
	})
end

function MessagingBus.subscribeAllShards(self: BusState, handler: (msg: BusMessage) -> ())
	for i = 0, self._shardCount - 1 do
		local topic = "HabloxBus_Shard_" .. tostring(i)
		local unsub = self._backend.subscribeAsync(topic, handler)
		table.insert(self._unsubs, unsub)
	end
end

function MessagingBus.destroy(self: BusState)
	for _, unsub in self._unsubs do
		unsub()
	end
	table.clear(self._unsubs)
end

return MessagingBus
