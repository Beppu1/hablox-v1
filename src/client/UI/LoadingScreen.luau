--!strict
--[[
	LoadingScreen.luau
	Authentic 2005 Habbo Hotel Shockwave Preloader & Roblox Auto-Auth Splash
	(Sources: habborator.org/history/sub/trivia.html pre-April 2007 `loading_2.gif` era,
	Quackster/Kepler external_texts.txt `loading_project=Loading Habbo Hotel...`):
	- Full-viewport matte black Shockwave canvas (#000000)
	- Centered classic 2005 Sulake / Habbo pixel loading card with segmented white/silver
	  pixel progress blocks inside a crisp 1px white-bordered dark track
	- Verbatim "Loading Habbo Hotel..." title and Roblox automatic authentication status
	  (auto-authenticates seamlessly via Roblox session; zero manual login/registration form)
	- Transitions cleanly into Hotel View once server welcome/profile is received
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type LoadingScreenInstance = {
	setPlayerName: (self: LoadingScreenInstance, name: string) -> (),
	markServerReady: (self: LoadingScreenInstance) -> (),
	isVisible: (self: LoadingScreenInstance) -> boolean,
	update: (self: LoadingScreenInstance, dt: number) -> (),
	destroy: (self: LoadingScreenInstance) -> (),
}

type LoadingScreenState = {
	_root: Frame,
	_titleLbl: TextLabel,
	_statusLbl: TextLabel,
	_pctLbl: TextLabel,
	_segments: { Frame },
	_playerName: string,
	_progress: number,
	_elapsed: number,
	_serverReady: boolean,
	_finished: boolean,
	_onFinished: (() -> ())?,
}

local LoadingScreen = {}
LoadingScreen.__index = LoadingScreen

local LOAD_Z = 950000
local NUM_SEGMENTS = 20
local MIN_DISPLAY_SEC = 1.15
local HOLD_CAP_BEFORE_READY = 0.85

local function refreshSegments(self: LoadingScreenState)
	local filledCount = math.clamp(math.floor(self._progress * NUM_SEGMENTS + 0.001), 0, NUM_SEGMENTS)
	for i = 1, NUM_SEGMENTS do
		local seg = self._segments[i]
		if i <= filledCount then
			seg.Visible = true
			-- Classic 2005 bright white leading block + light silver completed blocks
			seg.BackgroundColor3 = if i == filledCount
				then Color3.fromRGB(255, 255, 255)
				else Color3.fromRGB(214, 218, 222)
		else
			seg.Visible = false
		end
	end
	self._pctLbl.Text = string.format("%d%%", math.clamp(math.floor(self._progress * 100 + 0.5), 0, 100))

	if self._progress < 0.30 then
		self._statusLbl.Text = "Connecting to Habbo Hotel..."
	elseif self._progress < 0.62 then
		self._statusLbl.Text = "Authenticating Roblox ID (" .. self._playerName .. ")..."
	elseif self._progress < 0.90 then
		self._statusLbl.Text = "Loading hotel view & furni..."
	else
		self._statusLbl.Text = "Entering Hotel View..."
	end
end

function LoadingScreen.new(parent: Instance, playerName: string, onFinished: (() -> ())?): LoadingScreenInstance
	local root = Instance.new("Frame")
	root.Name = "ShockwaveLoadingScreen"
	root.Size = UDim2.fromScale(1, 1)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	root.BorderSizePixel = 0
	root.Active = true
	root.ZIndex = LOAD_Z
	root.Parent = parent

	-- Centered classic 2005 Shockwave loading panel (matte charcoal border + black interior)
	local card = Instance.new("Frame")
	card.Name = "LoadingCard"
	card.Size = UDim2.fromOffset(312, 174)
	card.Position = UDim2.new(0.5, -156, 0.5, -87)
	card.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
	card.BorderColor3 = Color3.fromRGB(96, 96, 96)
	card.BorderSizePixel = 1
	card.ZIndex = LOAD_Z + 1
	card.Parent = root

	local innerLine = Instance.new("Frame")
	innerLine.Name = "InnerBorder"
	innerLine.Size = UDim2.new(1, -4, 1, -4)
	innerLine.Position = UDim2.fromOffset(2, 2)
	innerLine.BackgroundColor3 = Color3.fromRGB(14, 14, 14)
	innerLine.BorderColor3 = Color3.fromRGB(54, 54, 54)
	innerLine.BorderSizePixel = 1
	innerLine.ZIndex = LOAD_Z + 2
	innerLine.Parent = card

	-- Iconic mini Habbo hotel emblem above the classic 2005 bar
	local emblem = Instance.new("ImageLabel")
	emblem.Name = "HotelEmblem"
	emblem.Size = UDim2.fromOffset(35, 35)
	emblem.Position = UDim2.new(0.5, -17, 0, 14)
	emblem.BackgroundTransparency = 1
	emblem.ResampleMode = Enum.ResamplerMode.Pixelated
	emblem.ZIndex = LOAD_Z + 3
	RealV7SpriteCache.applySprite(emblem, "ui_chrome", "icon_hotel")
	emblem.Parent = innerLine

	-- Classic Habbo Hotel yellow-gold pixel wordmark
	local brandShadow = ClassicTheme.createLabel(
		innerLine,
		"BrandShadow",
		"HABBO HOTEL",
		UDim2.new(1, -16, 0, 22),
		UDim2.fromOffset(9, 55),
		16,
		true,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	brandShadow.ZIndex = LOAD_Z + 3

	local brandLbl = ClassicTheme.createLabel(
		innerLine,
		"BrandWordmark",
		"HABBO HOTEL",
		UDim2.new(1, -16, 0, 22),
		UDim2.fromOffset(8, 54),
		16,
		true,
		Color3.fromRGB(255, 204, 51),
		Enum.TextXAlignment.Center
	)
	brandLbl.ZIndex = LOAD_Z + 4

	-- Verbatim 2005 external_texts.txt `loading_project=Loading Habbo Hotel...`
	local titleLbl = ClassicTheme.createLabel(
		innerLine,
		"LoadingTitle",
		"Loading Habbo Hotel...",
		UDim2.new(1, -24, 0, 16),
		UDim2.fromOffset(12, 82),
		11,
		true,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Center
	)
	titleLbl.ZIndex = LOAD_Z + 4

	-- Authentic pre-April 2007 `loading_2.gif` segmented pixel progress bar
	local barOuter = Instance.new("Frame")
	barOuter.Name = "ShockwaveBarTrack"
	barOuter.Size = UDim2.fromOffset(244, 16)
	barOuter.Position = UDim2.new(0.5, -122, 0, 104)
	barOuter.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	barOuter.BorderColor3 = Color3.fromRGB(220, 220, 220)
	barOuter.BorderSizePixel = 1
	barOuter.ZIndex = LOAD_Z + 4
	barOuter.Parent = innerLine

	local segments: { Frame } = {}
	for i = 1, NUM_SEGMENTS do
		local seg = Instance.new("Frame")
		seg.Name = "Seg_" .. tostring(i)
		seg.Size = UDim2.fromOffset(10, 12)
		seg.Position = UDim2.fromOffset(2 + (i - 1) * 12, 2)
		seg.BackgroundColor3 = Color3.fromRGB(214, 218, 222)
		seg.BorderSizePixel = 0
		seg.Visible = false
		seg.ZIndex = LOAD_Z + 5
		seg.Parent = barOuter
		segments[i] = seg
	end

	local statusLbl = ClassicTheme.createLabel(
		innerLine,
		"LoadingStatus",
		"Connecting to Habbo Hotel...",
		UDim2.new(1, -64, 0, 14),
		UDim2.fromOffset(14, 126),
		10,
		false,
		Color3.fromRGB(178, 184, 190),
		Enum.TextXAlignment.Left
	)
	statusLbl.ZIndex = LOAD_Z + 4

	local pctLbl = ClassicTheme.createLabel(
		innerLine,
		"LoadingPercent",
		"0%",
		UDim2.fromOffset(42, 14),
		UDim2.new(1, -56, 0, 126),
		10,
		true,
		Color3.fromRGB(238, 238, 238),
		Enum.TextXAlignment.Right
	)
	pctLbl.ZIndex = LOAD_Z + 4

	-- Subtle classic Sulake 2005 footer mark
	local sulakeLbl = ClassicTheme.createLabel(
		innerLine,
		"SulakeFooter",
		"Shockwave Client · Roblox Auto-Sign-In",
		UDim2.new(1, -16, 0, 12),
		UDim2.fromOffset(8, 148),
		9,
		false,
		Color3.fromRGB(116, 120, 126),
		Enum.TextXAlignment.Center
	)
	sulakeLbl.ZIndex = LOAD_Z + 4

	local self: LoadingScreenState = {
		_root = root,
		_titleLbl = titleLbl,
		_statusLbl = statusLbl,
		_pctLbl = pctLbl,
		_segments = segments,
		_playerName = playerName,
		_progress = 0.08,
		_elapsed = 0,
		_serverReady = false,
		_finished = false,
		_onFinished = onFinished,
	}

	setmetatable(self :: any, LoadingScreen)
	refreshSegments(self)
	return (self :: any) :: LoadingScreenInstance
end

function LoadingScreen.setPlayerName(self: LoadingScreenState, name: string)
	self._playerName = name
	if not self._finished then
		refreshSegments(self)
	end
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

	if self._serverReady and self._elapsed >= MIN_DISPLAY_SEC then
		self._progress = math.min(1, self._progress + safeDt * 1.45)
	elseif self._serverReady then
		local target = math.min(0.92, (self._elapsed / MIN_DISPLAY_SEC) * 0.92)
		self._progress = math.max(self._progress, target)
	else
		local target = math.min(HOLD_CAP_BEFORE_READY, self._elapsed * 0.65)
		self._progress = math.max(self._progress, target)
	end

	refreshSegments(self)

	if self._serverReady and self._progress >= 1 then
		self._finished = true
		self._root.Visible = false
		if self._onFinished ~= nil then
			self._onFinished()
		end
	end
end

function LoadingScreen.destroy(self: LoadingScreenState)
	self._root:Destroy()
end

return LoadingScreen
