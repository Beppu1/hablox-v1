--!strict
--[[
	TopHeaderBar.luau
	Authentic 1:1 2005-2007 Habbo UK Top Client Header Bar (seen on every Habborator screenshot!):
	- Full-width 26px charcoal strip (#474747) with 1px top highlight (#686868) and 1px black bottom border
	- Left: Iconic 3D yellow-orange `HABBO` pixel wordmark block
	- Center: Recessed dark-grey pill (`#333333`) showing live `X members online`
	- Right: Underlined white `HOTEL VIEW` (in-room) / `SOUND` toggle / `LOGOUT` link
]]

local ClassicTheme = require(script.Parent.ClassicTheme)

export type TopHeaderCallbacks = {
	onHotelView: () -> (),
	onToggleSound: () -> boolean,
}

export type TopHeaderBarInstance = {
	setOnlineCount: (self: TopHeaderBarInstance, count: number) -> (),
	setInRoom: (self: TopHeaderBarInstance, inRoom: boolean) -> (),
	setMuted: (self: TopHeaderBarInstance, muted: boolean) -> (),
	destroy: (self: TopHeaderBarInstance) -> (),
}

type HeaderState = {
	_root: Frame,
	_onlineLbl: TextLabel,
	_hotelBtn: TextButton,
	_soundBtn: TextButton,
}

local TopHeaderBar = {}
TopHeaderBar.__index = TopHeaderBar

function TopHeaderBar.new(parent: Instance, callbacks: TopHeaderCallbacks): TopHeaderBarInstance
	local root = Instance.new("Frame")
	root.Name = "HabboTopHeader"
	root.Size = UDim2.new(1, 0, 0, 26)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = ClassicTheme.Colors.HeaderBg
	root.BorderSizePixel = 0
	root.Active = true
	root.ZIndex = 700010
	root.Parent = parent

	-- Crisp 1px top highlight & 1px black bottom edge
	local topHi = Instance.new("Frame")
	topHi.Name = "TopHi"
	topHi.Size = UDim2.new(1, 0, 0, 1)
	topHi.BackgroundColor3 = Color3.fromRGB(108, 108, 108)
	topHi.BorderSizePixel = 0
	topHi.ZIndex = 700011
	topHi.Parent = root

	local botLine = Instance.new("Frame")
	botLine.Name = "BotLine"
	botLine.Size = UDim2.new(1, 0, 0, 1)
	botLine.Position = UDim2.new(0, 0, 1, -1)
	botLine.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	botLine.BorderSizePixel = 0
	botLine.ZIndex = 700011
	botLine.Parent = root

	-- Left: Iconic 3D yellow-orange `HABBO` pixel wordmark block (matches Habborator top-left!)
	local logoShadow = Instance.new("Frame")
	logoShadow.Name = "Logo3D"
	logoShadow.Size = UDim2.fromOffset(64, 18)
	logoShadow.Position = UDim2.fromOffset(12, 4)
	logoShadow.BackgroundColor3 = Color3.fromRGB(228, 128, 16)
	logoShadow.BorderSizePixel = 1
	logoShadow.BorderColor3 = Color3.fromRGB(0, 0, 0)
	logoShadow.ZIndex = 700011
	logoShadow.Parent = root

	local logoFace = Instance.new("TextButton")
	logoFace.Name = "HabboLogoBtn"
	logoFace.Size = UDim2.fromOffset(62, 16)
	logoFace.Position = UDim2.fromOffset(10, 3)
	logoFace.BackgroundColor3 = Color3.fromRGB(255, 204, 0)
	logoFace.BorderSizePixel = 1
	logoFace.BorderColor3 = Color3.fromRGB(0, 0, 0)
	logoFace.Font = Enum.Font.GothamBold
	logoFace.Text = "HABBO"
	logoFace.TextSize = 12
	logoFace.TextColor3 = Color3.fromRGB(255, 255, 255)
	logoFace.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	logoFace.TextStrokeTransparency = 0
	logoFace.AutoButtonColor = false
	logoFace.ZIndex = 700012
	logoFace.Parent = root
	logoFace.MouseButton1Click:Connect(function()
		callbacks.onHotelView()
	end)

	-- Center: Recessed dark pill (`#333333`) displaying live `X members online`
	local onlinePill = Instance.new("Frame")
	onlinePill.Name = "OnlineCountPill"
	onlinePill.AnchorPoint = Vector2.new(0.5, 0.5)
	onlinePill.Size = UDim2.fromOffset(248, 18)
	onlinePill.Position = UDim2.new(0.5, 0, 0.5, 0)
	onlinePill.BackgroundColor3 = ClassicTheme.Colors.HeaderPillBg
	onlinePill.BorderSizePixel = 1
	onlinePill.BorderColor3 = Color3.fromRGB(24, 24, 24)
	onlinePill.ZIndex = 700011
	onlinePill.Parent = root

	local pillBotHi = Instance.new("Frame")
	pillBotHi.Size = UDim2.new(1, 0, 0, 1)
	pillBotHi.Position = UDim2.new(0, 0, 1, 0)
	pillBotHi.BackgroundColor3 = Color3.fromRGB(98, 98, 98)
	pillBotHi.BorderSizePixel = 0
	pillBotHi.ZIndex = 700011
	pillBotHi.Parent = onlinePill

	local onlineLbl = ClassicTheme.createLabel(
		onlinePill,
		"OnlineCountText",
		"1 member online",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		10,
		false,
		Color3.fromRGB(224, 224, 224),
		Enum.TextXAlignment.Center
	)
	onlineLbl.ZIndex = 700012

	-- Right: Sound toggle + underlined HOTEL VIEW / LOGOUT link
	local soundBtn = Instance.new("TextButton")
	soundBtn.Name = "HeaderSoundBtn"
	soundBtn.Size = UDim2.fromOffset(58, 18)
	soundBtn.Position = UDim2.new(1, -148, 0, 4)
	soundBtn.BackgroundTransparency = 1
	soundBtn.BorderSizePixel = 0
	soundBtn.Font = ClassicTheme.FontMain
	soundBtn.Text = "SFX: ON"
	soundBtn.TextSize = 10
	soundBtn.TextColor3 = Color3.fromRGB(214, 226, 232)
	soundBtn.ZIndex = 700012
	soundBtn.Parent = root

	local hotelBtn = Instance.new("TextButton")
	hotelBtn.Name = "HeaderHotelLink"
	hotelBtn.Size = UDim2.fromOffset(82, 18)
	hotelBtn.Position = UDim2.new(1, -88, 0, 4)
	hotelBtn.BackgroundTransparency = 1
	hotelBtn.BorderSizePixel = 0
	hotelBtn.Font = ClassicTheme.FontBold
	hotelBtn.Text = "HOTEL VIEW"
	hotelBtn.TextSize = 10
	hotelBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
	hotelBtn.ZIndex = 700012
	hotelBtn.Parent = root

	local underline = Instance.new("Frame")
	underline.Size = UDim2.new(0, 68, 0, 1)
	underline.Position = UDim2.fromOffset(7, 15)
	underline.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	underline.BorderSizePixel = 0
	underline.ZIndex = 700012
	underline.Parent = hotelBtn

	local self: HeaderState = {
		_root = root,
		_onlineLbl = onlineLbl,
		_hotelBtn = hotelBtn,
		_soundBtn = soundBtn,
	}

	hotelBtn.MouseButton1Click:Connect(function()
		callbacks.onHotelView()
	end)
	soundBtn.MouseButton1Click:Connect(function()
		local muted = callbacks.onToggleSound()
		soundBtn.Text = if muted then "SFX: OFF" else "SFX: ON"
		soundBtn.TextColor3 = if muted then Color3.fromRGB(168, 168, 168) else Color3.fromRGB(214, 226, 232)
	end)

	setmetatable(self :: any, TopHeaderBar)
	return (self :: any) :: TopHeaderBarInstance
end

function TopHeaderBar.setOnlineCount(self: HeaderState, count: number)
	local n = math.max(1, count)
	self._onlineLbl.Text = if n == 1 then "1 member online" else tostring(n) .. " members online"
end

function TopHeaderBar.setInRoom(self: HeaderState, inRoom: boolean)
	self._hotelBtn.Text = if inRoom then "HOTEL VIEW" else "WELCOME"
end

function TopHeaderBar.setMuted(self: HeaderState, muted: boolean)
	self._soundBtn.Text = if muted then "SFX: OFF" else "SFX: ON"
	self._soundBtn.TextColor3 = if muted then Color3.fromRGB(168, 168, 168) else Color3.fromRGB(214, 226, 232)
end

function TopHeaderBar.destroy(self: HeaderState)
	self._root:Destroy()
end

return TopHeaderBar
