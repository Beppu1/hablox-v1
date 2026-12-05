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
	_forcedSleep: boolean?,
}

export type AvatarAnimatorInstance = {
	setPosture: (self: AvatarAnimatorInstance, posture: Posture, danceStyle: number?) -> (),
	setDirections: (self: AvatarAnimatorInstance, bodyDir: number, headDir: number?) -> (),
	setHeadLookTarget: (self: AvatarAnimatorInstance, targetDir: number) -> number,
	setSleeping: (self: AvatarAnimatorInstance, sleeping: boolean) -> (),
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

	-- V7 arrangeParts (Human Class EX.ls:665-715):
	-- First strip ri, rh, rs and place them by exact V7 direction/action rules, then place li, lh, ls.
	-- 1. Strip ri, rh, rs from base order (indices 13..15)
	local base: { string } = {}
	for i = 1, #order do
		local p = order[i]
		if p ~= "ri" and p ~= "rh" and p ~= "rs" then
			table.insert(base, p)
		end
	end

	-- 2. Re-insert ri, rh, rs per Human Class EX.ls:671-688
	if upperAction == "drk" and (dir == 0 or dir == 6) then
		-- Only `ri` moves behind body (right after `sd`), while `rh` & `rs` stay at the end (in front)!
		table.insert(base, 2, "ri")
		table.insert(base, "rh")
		table.insert(base, "rs")
	elseif dir == 7 then
		-- Facing away: ri, rh, rs move behind body right after `sd` (ri < rh < rs)
		table.insert(base, 2, "ri")
		table.insert(base, 3, "rh")
		table.insert(base, 4, "rs")
	elseif dir == 3 and posture == "dance" then
		-- Facing camera while dancing: ri, rh, rs tuck behind head/face/hair (before `hd`)
		local hdIdx = #base + 1
		for i = 1, #base do
			if base[i] == "hd" then
				hdIdx = i
				break
			end
		end
		table.insert(base, hdIdx, "ri")
		table.insert(base, hdIdx + 1, "rh")
		table.insert(base, hdIdx + 2, "rs")
	else
		table.insert(base, "ri")
		table.insert(base, "rh")
		table.insert(base, "rs")
	end

	-- 3. Left arm (li, lh, ls) moves in front of torso (after `ch`) when facing straight toward camera (dir == 3)
	if dir == 3 then
		local out: { string } = {}
		for i = 1, #base do
			local p = base[i]
			if p ~= "li" and p ~= "lh" and p ~= "ls" then
				table.insert(out, p)
				if p == "ch" then
					table.insert(out, "li")
					table.insert(out, "lh")
					table.insert(out, "ls")
				end
			end
		end
		return out
	end

	return base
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
		_forcedSleep = nil,
	}
	setmetatable(self :: any, AvatarAnimator)
	return (self :: any) :: AvatarAnimatorInstance
end

function AvatarAnimator.resetIdle(self: AnimatorState)
	self._idleSeconds = 0
	self._forcedSleep = false
end

function AvatarAnimator.setSleeping(self: AnimatorState, sleeping: boolean)
	self._forcedSleep = sleeping
	if sleeping then
		self._idleSeconds = self._idleSleepThreshold
	else
		self._idleSeconds = 0
	end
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
		self._forcedSleep = false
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
	self._forcedSleep = false
end

function AvatarAnimator.triggerSpeak(self: AnimatorState, durationSec: number?)
	self._speakRemaining = math.max(0.4, durationSec or 1.4)
	self._idleSeconds = 0
	self._forcedSleep = false
end

function AvatarAnimator.triggerGesture(self: AnimatorState, gesture: Gesture, durationSec: number?)
	self.gesture = gesture
	self._gestureRemaining = if gesture == "none" then 0 else math.max(0.5, durationSec or 5.0) -- Kepler RoomEntity.java: 5 seconds
	self._idleSeconds = 0
	self._forcedSleep = false
end

function AvatarAnimator.getSnapshot(self: AnimatorState): AnimatorFrameOutput
	local isSpeaking = self._speakRemaining > 0
	local speakFrame = if isSpeaking then (self._animCounter % 2) else 0
	local eyeYFix = if isSpeaking and self.posture ~= "lay" and speakFrame == 0 then -1 else 0
	local isWaving = self._waveRemaining > 0 and self.upperAction == "wav"
	local canSleepPosture = (self.posture == "std" or self.posture == "sit")
	local isIdleSleep = canSleepPosture
		and ((self._forcedSleep == true) or (self._idleSeconds >= self._idleSleepThreshold))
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
		isIdleSleep = isIdleSleep,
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

	-- Idle sleep tracker (accrues while standing or sitting quietly — classic 2005 Habbo / Kepler)
	if (self.posture == "std" or self.posture == "sit") and self._speakRemaining == 0 and self._waveRemaining == 0 then
		self._idleSeconds += safeDt
	else
		self._idleSeconds = 0
		self._forcedSleep = false
	end

	return AvatarAnimator.getSnapshot(self)
end

return AvatarAnimator
