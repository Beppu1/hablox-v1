--!strict
--[[
	LoadingScreen.luau
	Stage 1 — Authentic Shockwave Client Boot Loading Bar.
	Primary Sources:
	- StargazerDevelopments/Habbo-Client-V9 `habbo.dir` (stageColorRGB = 0 / #000000, 720x540)
	- StargazerDevelopments/Habbo-Client-V9 `fuse_client.cst :: "System Props"`
	    `loading.bar.props = [#color:rgb(128,128,128), #bgColor:rgb(0,0,0), #width:128, #height:16]`
	- Quackster/habbo_src `release7/fuse_client/Cast External ParentScript 69 - Loading Bar Class.ls`:
	    * pBarRect = centered 128x16 px filled #000000 with 1px #808080 outline drawn inside rect
	    * pOffRect = inset by 2px on every side (124x12 px max fill) leaving 1px #000000 gap
	    * Advances pDrawPoint in whole integer pixels at Shockwave tempo (no tween/easing, no card,
	      no extra wordmark, no percentage counter, no fade-out)
]]

export type LoadingScreenInstance = {
	setPlayerName: (self: LoadingScreenInstance, name: string) -> (),
	markServerReady: (self: LoadingScreenInstance) -> (),
	isVisible: (self: LoadingScreenInstance) -> boolean,
	update: (self: LoadingScreenInstance, dt: number) -> (),
	destroy: (self: LoadingScreenInstance) -> (),
}

type LoadingScreenState = {
	_root: Frame,
	_barOuter: Frame,
	_barFill: Frame,
	_percent: number,
	_drawPoint: number,
	_frameAccum: number,
	_elapsed: number,
	_serverReady: boolean,
	_finished: boolean,
	_onFinished: (() -> ())?,
	_resizeConn: RBXScriptConnection?,
}

local LoadingScreen = {}
LoadingScreen.__index = LoadingScreen

local LOAD_Z = 950000
local BAR_W = 128
local BAR_H = 16
local INNER_INSET = 2
local MAX_FILL_W = BAR_W - INNER_INSET * 2 -- 124 px
local FILL_H = BAR_H - INNER_INSET * 2 -- 12 px
local BG_COLOR = Color3.fromRGB(0, 0, 0) -- #000000
local BAR_COLOR = Color3.fromRGB(128, 128, 128) -- #808080
local SHOCKWAVE_TEMPO_HZ = 24 -- fuse_client.cst System Props: system.tempo = 24
local HOLD_CAP_BEFORE_READY = 0.85

local function snapBarPosition(root: Frame, barOuter: Frame)
	local abs = root.AbsoluteSize
	local w = if abs ~= nil and abs.X > 0 then abs.X else 720
	local h = if abs ~= nil and abs.Y > 0 then abs.Y else 540
	-- Whole-pixel centered pBarRect matching Director (tRect.width / 2) - (pwidth / 2)
	local x = math.floor(w * 0.5 - BAR_W * 0.5)
	local y = math.floor(h * 0.5 - BAR_H * 0.5)
	barOuter.Position = UDim2.fromOffset(x, y)
end

function LoadingScreen.new(parent: Instance, _playerName: string, onFinished: (() -> ())?): LoadingScreenInstance
	local root = Instance.new("Frame")
	root.Name = "ShockwaveLoadingScreen"
	root.Size = UDim2.fromScale(1, 1)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = BG_COLOR
	root.BorderSizePixel = 0
	root.Active = true
	root.ZIndex = LOAD_Z
	root.Parent = parent

	-- Outer 128x16 border box in #808080 (drawn inward so total footprint is strictly 128x16, not 130x18)
	local barOuter = Instance.new("Frame")
	barOuter.Name = "ShockwaveBarTrack"
	barOuter.Size = UDim2.fromOffset(BAR_W, BAR_H)
	barOuter.BackgroundColor3 = BAR_COLOR
	barOuter.BorderSizePixel = 0
	barOuter.ZIndex = LOAD_Z + 1
	barOuter.Parent = root

	-- Inner 126x14 black well at (1, 1) leaving exact 1px #808080 outline and 1px #000000 gap around fill
	local barWell = Instance.new("Frame")
	barWell.Name = "ShockwaveBarWell"
	barWell.Size = UDim2.fromOffset(BAR_W - 2, BAR_H - 2)
	barWell.Position = UDim2.fromOffset(1, 1)
	barWell.BackgroundColor3 = BG_COLOR
	barWell.BorderSizePixel = 0
	barWell.ZIndex = LOAD_Z + 2
	barWell.Parent = barOuter

	-- Solid #808080 fill rect `pOffRect` at (2, 2), height 12, width 0..124 in whole pixels
	local barFill = Instance.new("Frame")
	barFill.Name = "ShockwaveBarFill"
	barFill.Size = UDim2.fromOffset(0, FILL_H)
	barFill.Position = UDim2.fromOffset(1, 1) -- relative to barWell (1,1) => (2,2) inside barOuter
	barFill.BackgroundColor3 = BAR_COLOR
	barFill.BorderSizePixel = 0
	barFill.ZIndex = LOAD_Z + 3
	barFill.Parent = barWell

	snapBarPosition(root, barOuter)
	local resizeConn = root:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		snapBarPosition(root, barOuter)
	end)

	local self: LoadingScreenState = {
		_root = root,
		_barOuter = barOuter,
		_barFill = barFill,
		_percent = 0,
		_drawPoint = 0,
		_frameAccum = 0,
		_elapsed = 0,
		_serverReady = false,
		_finished = false,
		_onFinished = onFinished,
		_resizeConn = resizeConn,
	}

	setmetatable(self :: any, LoadingScreen)
	return (self :: any) :: LoadingScreenInstance
end

function LoadingScreen.setPlayerName(_self: LoadingScreenState, _name: string)
	-- Authentic 2005 Shockwave loading bar displays no player name or login status text
end

function LoadingScreen.markServerReady(self: LoadingScreenState)
	self._serverReady = true
end

function LoadingScreen.isVisible(self: LoadingScreenState): boolean
	return self._root.Visible
end

function LoadingScreen.update(self: LoadingScreenState, dt: number)
	if self._finished then
		return
	end
	local safeDt = math.clamp(dt, 0, 0.25)
	self._elapsed += safeDt
	self._frameAccum += safeDt

	-- Target load fraction mirrors CastLoadManager progress; snaps to 1.0 once server & atlases are ready
	local targetPercent = if self._serverReady
		then 1.0
		else math.min(HOLD_CAP_BEFORE_READY, self._elapsed * 0.75)

	local stepInterval = 1 / SHOCKWAVE_TEMPO_HZ
	while self._frameAccum >= stepInterval do
		self._frameAccum -= stepInterval
		-- Mirror Loading Bar Class.ls `prepare`: advance pDrawPoint in whole pixels, snap on percent change
		if targetPercent >= 1.0 and self._drawPoint >= MAX_FILL_W then
			self._finished = true
			self._root.Visible = false
			if self._onFinished ~= nil then
				self._onFinished()
			end
			return
		end
		if targetPercent > self._percent then
			self._percent = targetPercent
			local targetPx = math.clamp(math.floor(self._percent * MAX_FILL_W), 0, MAX_FILL_W)
			-- Advance smoothly in whole integer pixels (at least 4px/frame when ready so boot stays brisk)
			local stepPx = if self._serverReady then 6 else 1
			self._drawPoint = math.min(MAX_FILL_W, math.min(targetPx, self._drawPoint + stepPx))
		elseif self._drawPoint < math.floor(self._percent * MAX_FILL_W) then
			local stepPx = if self._serverReady then 6 else 1
			self._drawPoint = math.min(MAX_FILL_W, self._drawPoint + stepPx)
		end
		self._barFill.Size = UDim2.fromOffset(self._drawPoint, FILL_H)
		if targetPercent >= 1.0 and self._drawPoint >= MAX_FILL_W then
			-- Hold 1 Shockwave frame at full 124px bar (`pReadyFlag = 1`), then hide on next frame
			break
		end
	end
end

function LoadingScreen.destroy(self: LoadingScreenState)
	if self._resizeConn ~= nil then
		self._resizeConn:Disconnect()
		self._resizeConn = nil
	end
	self._root:Destroy()
end

return LoadingScreen
