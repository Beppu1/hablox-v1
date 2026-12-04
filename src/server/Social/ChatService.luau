--!strict
--[[
	ChatService.luau
	Server-side policy, flood blocking, whisper routing, and emote/command orchestration
	backing Roblox's mandatory TextChatService per-room TextChannels.
	Pure Luau — 100% unit-testable headless.
]]

export type ChatServiceDeps = {
	ChatLogic: any,
}

export type ChatActionBridge = {
	getPlayerRoomId: (userId: number) -> string?,
	triggerAvatarSpeak: (
		userId: number,
		gesture: string,
		triggerWave: boolean,
		speakDurationMs: number?,
		chatMode: string?
	) -> (),
	triggerAvatarAction: (userId: number, actionType: string, param: number?) -> (),
	onRoomChatSpoken: ((userId: number, roomId: string, rawText: string) -> ())?,
	onFloodBlocked: ((userId: number, remainingSec: number) -> ())?,
}

type ChatServiceState = {
	_chatLogic: any,
	_bridge: ChatActionBridge,
	_floodBlocker: any,
	_processedMsgIds: { [string]: boolean },
	_processedOrder: { string },
	_processedHead: number,
}

export type ChatServiceInstance = {
	evaluateDelivery: (
		self: ChatServiceInstance,
		senderUserId: number,
		recipientUserId: number,
		roomId: string,
		messageId: string,
		rawText: string,
		metadata: string?,
		nowSec: number
	) -> boolean,
	clearUser: (self: ChatServiceInstance, userId: number) -> (),
}

local ChatService = {}
ChatService.__index = ChatService

local MAX_PROCESSED_MSG_IDS = 512

local function recordProcessedKey(self: ChatServiceState, key: string, value: boolean)
	if self._processedMsgIds[key] == nil then
		table.insert(self._processedOrder, key)
		local activeCount = #self._processedOrder - self._processedHead + 1
		if activeCount > MAX_PROCESSED_MSG_IDS then
			local oldest = self._processedOrder[self._processedHead]
			self._processedOrder[self._processedHead] = ""
			self._processedHead += 1
			if oldest ~= "" then
				self._processedMsgIds[oldest] = nil
			end
			if self._processedHead > MAX_PROCESSED_MSG_IDS then
				local compacted: { string } = {}
				for i = self._processedHead, #self._processedOrder do
					table.insert(compacted, self._processedOrder[i])
				end
				self._processedOrder = compacted
				self._processedHead = 1
			end
		end
	end
	self._processedMsgIds[key] = value
end

function ChatService.new(deps: ChatServiceDeps, bridge: ChatActionBridge): ChatServiceInstance
	local self: ChatServiceState = {
		_chatLogic = deps.ChatLogic,
		_bridge = bridge,
		_floodBlocker = deps.ChatLogic.newFloodBlocker(5, 4.0, 30.0), -- Classic 2005 30-second flood mute
		_processedMsgIds = {},
		_processedOrder = {},
		_processedHead = 1,
	}
	setmetatable(self :: any, ChatService)
	return (self :: any) :: ChatServiceInstance
end

--[[
	Invoked by TextChannel.ShouldDeliverCallback (once per recipient in the room channel).
	- Runs flood check & command/emote side-effects ONCE per unique messageId.
	- Enforces room membership parity.
	- Enforces WHISPER privacy (only sender and targetUserId receive whispers).
	- Suppresses delivery of pure slash/colon action commands (e.g. ":sit", ":dance 2").
]]
function ChatService.evaluateDelivery(
	self: ChatServiceState,
	senderUserId: number,
	recipientUserId: number,
	roomId: string,
	messageId: string,
	rawText: string,
	metadata: string?,
	nowSec: number
): boolean
	-- Both sender and recipient must currently occupy this room
	if self._bridge.getPlayerRoomId(senderUserId) ~= roomId then
		return false
	end
	if self._bridge.getPlayerRoomId(recipientUserId) ~= roomId then
		return false
	end

	-- Parse classic colon commands (:sit, :wave, :dance 1..4)
	local cmd = self._chatLogic.parseCommand(rawText)
	if cmd.isCommand then
		if not self._processedMsgIds[messageId] then
			recordProcessedKey(self, messageId, true)
			if cmd.action ~= nil then
				self._bridge.triggerAvatarAction(senderUserId, cmd.action, cmd.param)
			end
		end
		-- Action commands do not display as spoken chat bubbles
		return false
	end

	-- Enforce V7 Flood Blocker once per unique messageId
	local parsedMeta = self._chatLogic.decodeMetadata(metadata)
	local cacheKey = "allow_" .. messageId
	if self._processedMsgIds[cacheKey] == nil then
		local allowed, remainingSec = self._floodBlocker:checkAndRecord(senderUserId, nowSec)
		recordProcessedKey(self, cacheKey, allowed)
		if allowed then
			local gesture, triggerWave = self._chatLogic.detectEmotes(rawText)
			local speakDurationMs = if self._chatLogic.computeSpeakDurationMs ~= nil
				then self._chatLogic.computeSpeakDurationMs(rawText)
				else 1600
			self._bridge.triggerAvatarSpeak(senderUserId, gesture, triggerWave, speakDurationMs, parsedMeta.mode)
			if self._bridge.onRoomChatSpoken ~= nil then
				self._bridge.onRoomChatSpoken(senderUserId, roomId, rawText)
			end
		elseif self._bridge.onFloodBlocked ~= nil then
			self._bridge.onFloodBlocked(senderUserId, remainingSec)
		end
	end

	if self._processedMsgIds[cacheKey] ~= true then
		return false
	end

	-- Enforce WHISPER privacy routing
	if parsedMeta.mode == "WHISPER" then
		local targetId = parsedMeta.whisperTargetUserId
		if targetId == nil then
			return false
		end
		return recipientUserId == senderUserId or recipientUserId == targetId
	end

	return true
end

function ChatService.clearUser(self: ChatServiceState, userId: number)
	self._floodBlocker:clearUser(userId)
end

return ChatService
