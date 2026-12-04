--!strict
--[[
	AvatarAnimator.luau
	Pure-Luau 12 FPS multi-channel classic Habbo V7-V8 avatar animation state machine.
	Verified against hh_room/Cast External ParentScript 12 - Human Class EX.ls &
	Cast External ParentScript 13 - Bodypart Class EX.ls:
	- Orthogonal channels:
	    1. Posture: "std" | "wlk" | "sit" | "lay" | "dance" (styles 1..4: HabHop, Duck Funk, Rollie, Pogo Mogo)
	    2. Upper-body: "none" | "wav" | "crr" | "drk"
	    3. Head/Face: "spk" mouth-flap + -1px eye bob, gestures ("sml"|"sad"|"agr"|"srp"), blinking, idle Zzz
	- Independent headDir clamped within +-1 of bodyDir (V7 look-at behavior)
	- Exact V7 arrangeParts layer ordering helper for 15-layer Shockwave sprite compositing
]]

local Constants = require("../Config/Constants")
local IsoCoord = require("../Isometric/IsoCoord")

export type Posture = "std" | "wlk" | "sit" | "lay" | "dance"
export type UpperAction = "none" | "wav" | "crr" | "drk"
export type Gesture = "none" | "sml" | "sad" | "agr" | "srp"

export type AnimatorFrameOutput = {
	posture: Posture,
	danceStyle: number, -- 1..4 when posture == "dance"
	walkFrame: number, -- 0..3
	danceFrame: number, -- 0..3
	waveFrame: number, -- 0..1 when waving
	isWaving: boolean,
	isSpeaking: boolean,
	speakFrame: number, -- 0..1 (V7: pAnimCounter mod 2)
	eyeYFix: number, -- V7 Bodypart Class EX.ls: -1 when speaking on even frame
	isBlinking: boolean,
	gesture: Gesture,
	isIdleSleep: boolean,
	bodyDir: number,
	headDir: number,
}

type AnimatorState = {
	posture: Posture,
	danceStyle: number,
	upperAction: UpperAction,
	gesture: Gesture,
	bodyDir: number,
	headDir: number,
	_animAccum: number,
	_animCounter: number,
	_waveRemaining: number,
	_speakRemaining: number,
	_gestureRemaining: number,
	_blinkTimer: number,
	_blinkDuration: number,
	_idleSeconds: number,
	_idleSleepThreshold: number,
}

export type AvatarAnimatorInstance = {
	setPosture: (self: AvatarAnimatorInstance, posture: Posture, danceStyle: number?) -> (),
	setDirections: (self: AvatarAnimatorInstance, bodyDir: number, headDir: number?) -> (),
	setHeadLookTarget: (self: AvatarAnimatorInstance, targetDir: number) -> number,
	triggerWave: (self: AvatarAnimatorInstance, durationSec: number?) -> (),
	triggerSpeak: (self: AvatarAnimatorInstance, durationSec: number?) -> (),
	triggerGesture: (self: AvatarAnimatorInstance, gesture: Gesture, durationSec: number?) -> (),
	resetIdle: (self: AvatarAnimatorInstance) -> (),
	step: (self: AvatarAnimatorInstance, dt: number) -> AnimatorFrameOutput,
	getSnapshot: (self: AvatarAnimatorInstance) -> AnimatorFrameOutput,
}

local AvatarAnimator = {}
AvatarAnimator.__index = AvatarAnimator

AvatarAnimator.DANCE_NAMES = table.freeze({
	[1] = "HabHop",
	[2] = "Duck Funk",
	[3] = "The Rollie",
	[4] = "Pogo Mogo",
})

--[[
	Clamps targetDir to within +-1 of bodyDir on the 8-direction ring (classic Habbo head turn).
]]
function AvatarAnimator.clampHeadDirection(bodyDir: number, targetDir: number): number
	local b = IsoCoord.normalizeDirection(bodyDir)
	local t = IsoCoord.normalizeDirection(targetDir)
	local diff = (t - b) % 8
	if diff > 4 then
		diff -= 8
	end
	if diff > 1 then
		diff = 1
	elseif diff < -1 then
		diff = -1
	end
	return IsoCoord.normalizeDirection(b + diff)
end

--[[
	Computes the exact V7 part draw order matching Human Class EX.ls `arrangeParts()`.
	Used by AvatarCompositor for 15-layer Shockwave sprite sheets & procedural compositing.
]]
function AvatarAnimator.getV7LayerOrder(
	bodyDir: number,
	posture: Posture,
	upperAction: UpperAction
): { string }
	local dir = IsoCoord.normalizeDirection(bodyDir)
	local flipDir = Constants.FLIP_DIRECTION_MAP[dir]

	-- Base draw order (back to front)
	local order: { string } = { "sd", "li", "lh", "ls", "bd", "sh", "lg", "ch", "hd", "fc", "ey", "hr", "ri", "rh", "rs" }

	-- V7 arrangeParts: swap sh/lg on sit/lay unless flipDir == 0
	if (posture == "sit" or posture == "lay") and flipDir ~= 0 then
		order[6], order[7] = "lg", "sh"
	end

	-- V7 arrangeParts: left arm moves forward when facing straight toward camera (dir == 3)
	if dir == 3 then
		-- Remove li, lh, ls from indices 2..4 and place after ch (index 8)
		order = { "sd", "bd", order[6], order[7], "ch", "li", "lh", "ls", "hd", "fc", "ey", "hr", "ri", "rh", "rs" }
	end

	-- V7 arrangeParts: right arm moves behind body when facing away (dir == 7) or drinking at dir 0/6
	if dir == 7 or (upperAction == "drk" and (dir == 0 or dir == 6)) then
		local filtered: { string } = { "sd", "ri", "rh", "rs" }
		for i = 2, #order do
			local p = order[i]
			if p ~= "ri" and p ~= "rh" and p ~= "rs" then
				table.insert(filtered, p)
			end
		end
		order = filtered
	end

	return order
end

function AvatarAnimator.new(initialDir: number?): AvatarAnimatorInstance
	local d = IsoCoord.normalizeDirection(initialDir or 2)
	local self: AnimatorState = {
		posture = "std",
		danceStyle = 0,
		upperAction = "none",
		gesture = "none",
		bodyDir = d,
		headDir = d,
		_animAccum = 0,
		_animCounter = 0,
		_waveRemaining = 0,
		_speakRemaining = 0,
		_gestureRemaining = 0,
		_blinkTimer = 3.2,
		_blinkDuration = 0,
		_idleSeconds = 0,
		_idleSleepThreshold = 300.0, -- Classic 2005 Habbo 5-minute sleep timer (Kepler sleep.timer.seconds = 300)
	}
	setmetatable(self :: any, AvatarAnimator)
	return (self :: any) :: AvatarAnimatorInstance
end

function AvatarAnimator.resetIdle(self: AnimatorState)
	self._idleSeconds = 0
end

function AvatarAnimator.setPosture(self: AnimatorState, posture: Posture, danceStyle: number?)
	local nextStyle = if posture == "dance" then math.clamp(math.floor(danceStyle or 1), 1, 4) else 0
	if (posture :: string) ~= (self.posture :: string) or nextStyle ~= self.danceStyle then
		self.posture = posture
		self.danceStyle = nextStyle
		if posture == "dance" then
			-- V7 Human Class EX.ls line 156: dancing locks headDir = bodyDir
			self.headDir = self.bodyDir
		end
		self._idleSeconds = 0
	end
end

function AvatarAnimator.setDirections(self: AnimatorState, bodyDir: number, headDir: number?)
	self.bodyDir = IsoCoord.normalizeDirection(bodyDir)
	if self.posture == "dance" then
		self.headDir = self.bodyDir
	elseif headDir ~= nil then
		self.headDir = AvatarAnimator.clampHeadDirection(self.bodyDir, headDir)
	else
		self.headDir = self.bodyDir
	end
end

function AvatarAnimator.setHeadLookTarget(self: AnimatorState, targetDir: number): number
	if self.posture == "dance" then
		self.headDir = self.bodyDir
	else
		self.headDir = AvatarAnimator.clampHeadDirection(self.bodyDir, targetDir)
	end
	return self.headDir
end

function AvatarAnimator.triggerWave(self: AnimatorState, durationSec: number?)
	self.upperAction = "wav"
	self._waveRemaining = math.max(0.5, durationSec or 2.0) -- Kepler WaveTask.java: 2 seconds
	self._idleSeconds = 0
end

function AvatarAnimator.triggerSpeak(self: AnimatorState, durationSec: number?)
	self._speakRemaining = math.max(0.4, durationSec or 1.4)
	self._idleSeconds = 0
end

function AvatarAnimator.triggerGesture(self: AnimatorState, gesture: Gesture, durationSec: number?)
	self.gesture = gesture
	self._gestureRemaining = if gesture == "none" then 0 else math.max(0.5, durationSec or 5.0) -- Kepler RoomEntity.java: 5 seconds
	self._idleSeconds = 0
end

function AvatarAnimator.getSnapshot(self: AnimatorState): AnimatorFrameOutput
	local isSpeaking = self._speakRemaining > 0
	local speakFrame = if isSpeaking then (self._animCounter % 2) else 0
	local eyeYFix = if isSpeaking and self.posture ~= "lay" and speakFrame == 0 then -1 else 0
	local isWaving = self._waveRemaining > 0 and self.upperAction == "wav"
	return {
		posture = self.posture,
		danceStyle = self.danceStyle,
		walkFrame = if self.posture == "wlk" then (self._animCounter % 4) else 0,
		danceFrame = if self.posture == "dance" then (self._animCounter % 4) else 0,
		waveFrame = if isWaving then (self._animCounter % 2) else 0,
		isWaving = isWaving,
		isSpeaking = isSpeaking,
		speakFrame = speakFrame,
		eyeYFix = eyeYFix,
		isBlinking = self._blinkDuration > 0,
		gesture = self.gesture,
		isIdleSleep = self._idleSeconds >= self._idleSleepThreshold and self.posture == "std",
		bodyDir = self.bodyDir,
		headDir = self.headDir,
	}
end

function AvatarAnimator.step(self: AnimatorState, dt: number): AnimatorFrameOutput
	local safeDt = math.max(0, math.min(dt, 0.25))

	-- 12 FPS deterministic animation clock (matching classic Shockwave client cadence)
	self._animAccum += safeDt
	while self._animAccum >= Constants.ANIM_FRAME_SEC do
		self._animAccum -= Constants.ANIM_FRAME_SEC
		self._animCounter = (self._animCounter + 1) % 240
	end

	-- Decay timed actions
	if self._waveRemaining > 0 then
		self._waveRemaining = math.max(0, self._waveRemaining - safeDt)
		if self._waveRemaining == 0 and self.upperAction == "wav" then
			self.upperAction = "none"
		end
	end

	if self._speakRemaining > 0 then
		self._speakRemaining = math.max(0, self._speakRemaining - safeDt)
	end

	if self._gestureRemaining > 0 then
		self._gestureRemaining = math.max(0, self._gestureRemaining - safeDt)
		if self._gestureRemaining == 0 then
			self.gesture = "none"
		end
	end

	-- Natural idle blink cycle
	if self._blinkDuration > 0 then
		self._blinkDuration = math.max(0, self._blinkDuration - safeDt)
	else
		self._blinkTimer -= safeDt
		if self._blinkTimer <= 0 then
			self._blinkDuration = 0.14
			self._blinkTimer = 3.0 + ((self._animCounter % 7) * 0.45)
		end
	end

	-- Idle Zzz tracker (only accrues while standing still)
	if self.posture == "std" and self._speakRemaining == 0 and self._waveRemaining == 0 then
		self._idleSeconds += safeDt
	else
		self._idleSeconds = 0
	end

	return AvatarAnimator.getSnapshot(self)
end

return AvatarAnimator
