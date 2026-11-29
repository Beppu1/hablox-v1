--!strict
--[[
	TopHeaderBar.luau
	Authentic 2005 Habbo Shockwave floating sound toggle button (top-right corner, matching classic client).
	Zero intrusive full-width top gray chrome bar — keeps Hotel View and Rooms 100% full-viewport!
]]

local ClassicTheme = require("./ClassicTheme")

export type TopHeaderCallbacks = {
	onHotelView: () -> (),
	onToggleZoom: () -> number,
	onToggleSound: () -> boolean,
}

export type TopHeaderBarInstance = {
	setInRoom: (self: TopHeaderBarInstance, inRoom: boolean, roomName: string?) -> (),
	setHandOpen: (self: TopHeaderBarInstance, isOpen: boolean) -> (),
	setPlayerInfo: (self: TopHeaderBarInstance, name: string, credits: number) -> (),
	setOnlineCount: (self: TopHeaderBarInstance, onlineCount: number) -> (),
	setZoom: (self: TopHeaderBarInstance, zoom: number) -> (),
	setSoundEnabled: (self: TopHeaderBarInstance, enabled: boolean) -> (),
	destroy: (self: TopHeaderBarInstance) -> (),
}

type TopHeaderState = {
	_bar: Frame,
	_soundBtn: TextButton,
	_zoomBtn: TextButton,
}

local TopHeaderBar = {}
TopHeaderBar.__index = TopHeaderBar

function TopHeaderBar.new(parent: Instance, callbacks: TopHeaderCallbacks): TopHeaderBarInstance
	-- Minimal floating corner utility cluster (strictly non-intrusive, zero full-width bar!)
	local bar = Instance.new("Frame")
	bar.Name = "TopHeaderBar"
	bar.Size = UDim2.fromOffset(102, 22)
	bar.Position = UDim2.new(1, -108, 0, 6)
	bar.BackgroundTransparency = 1
	bar.BorderSizePixel = 0
	bar.ZIndex = 900000
	bar.Parent = parent

	local zoomBtn = Instance.new("TextButton")
	zoomBtn.Name = "HeaderZoomBtn"
	zoomBtn.Size = UDim2.fromOffset(38, 18)
	zoomBtn.Position = UDim2.fromOffset(0, 2)
	zoomBtn.BackgroundColor3 = Color3.fromRGB(36, 40, 48)
	zoomBtn.BackgroundTransparency = 0.35
	zoomBtn.BorderColor3 = Color3.fromRGB(160, 172, 188)
	zoomBtn.BorderSizePixel = 1
	zoomBtn.Font = ClassicTheme.FontBold
	zoomBtn.Text = "1x"
	zoomBtn.TextSize = 10
	zoomBtn.TextColor3 = Color3.fromRGB(238, 242, 248)
	zoomBtn.ZIndex = 900002
	zoomBtn.Parent = bar

	local soundBtn = Instance.new("TextButton")
	soundBtn.Name = "HeaderSoundBtn"
	soundBtn.Size = UDim2.fromOffset(58, 18)
	soundBtn.Position = UDim2.fromOffset(42, 2)
	soundBtn.BackgroundColor3 = Color3.fromRGB(36, 40, 48)
	soundBtn.BackgroundTransparency = 0.35
	soundBtn.BorderColor3 = Color3.fromRGB(160, 172, 188)
	soundBtn.BorderSizePixel = 1
	soundBtn.Font = ClassicTheme.FontBold
	soundBtn.Text = "SFX: ON"
	soundBtn.TextSize = 10
	soundBtn.TextColor3 = Color3.fromRGB(238, 242, 248)
	soundBtn.ZIndex = 900002
	soundBtn.Parent = bar

	local self: TopHeaderState = {
		_bar = bar,
		_soundBtn = soundBtn,
		_zoomBtn = zoomBtn,
	}

	zoomBtn.MouseButton1Click:Connect(function()
		local z = callbacks.onToggleZoom()
		zoomBtn.Text = tostring(z) .. "x"
	end)

	soundBtn.MouseButton1Click:Connect(function()
		local muted = callbacks.onToggleSound()
		soundBtn.Text = if muted then "SFX: OFF" else "SFX: ON"
		soundBtn.TextColor3 = if muted
			then Color3.fromRGB(255, 168, 140)
			else Color3.fromRGB(238, 242, 248)
	end)

	setmetatable(self :: any, TopHeaderBar)
	return (self :: any) :: TopHeaderBarInstance
end

function TopHeaderBar.setInRoom(self: TopHeaderState, inRoom: boolean, _roomName: string?)
	self._bar.Visible = inRoom
	self._zoomBtn.Visible = inRoom
end

function TopHeaderBar.setHandOpen(self: TopHeaderState, isOpen: boolean)
	-- Yield cleanly to the left of the 297px Giant Hand when it pops out of the top-right corner
	self._bar.Position = if isOpen then UDim2.new(1, -408, 0, 6) else UDim2.new(1, -108, 0, 6)
end

function TopHeaderBar.setPlayerInfo(_self: TopHeaderState, _name: string, _credits: number)
	-- Player name & credits are displayed authentically in HotelBlackBar / Purse / InfoStand
end

function TopHeaderBar.setOnlineCount(_self: TopHeaderState, _onlineCount: number)
	-- Online count is displayed in HotelView / Navigator
end

function TopHeaderBar.setZoom(self: TopHeaderState, zoom: number)
	self._zoomBtn.Text = tostring(zoom) .. "x"
end

function TopHeaderBar.setSoundEnabled(self: TopHeaderState, enabled: boolean)
	self._soundBtn.Text = if enabled then "SFX: ON" else "SFX: OFF"
	self._soundBtn.TextColor3 = if enabled
		then Color3.fromRGB(238, 242, 248)
		else Color3.fromRGB(255, 168, 140)
end

function TopHeaderBar.destroy(self: TopHeaderState)
	self._bar:Destroy()
end

return TopHeaderBar
