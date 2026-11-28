--!strict
--[[
	HotelView.luau
	Classic 2005-2006 Habbo Hotel exterior view shown when the player is outside any room.
	Pixel-art stylized hotel skyline backdrop, welcome card, and quick entry actions.
]]

local ClassicTheme = require(script.Parent.ClassicTheme)

export type HotelViewCallbacks = {
	onEnterWelcomeLounge: () -> (),
	onOpenNavigator: () -> (),
	onOpenWardrobe: () -> (),
}

export type HotelViewInstance = {
	setVisible: (self: HotelViewInstance, visible: boolean) -> (),
	setHotelStats: (self: HotelViewInstance, totalUsers: number, roomCount: number) -> (),
	destroy: (self: HotelViewInstance) -> (),
}

type HotelViewState = {
	_root: Frame,
	_statsLabel: TextLabel,
}

local HotelView = {}
HotelView.__index = HotelView

function HotelView.new(parent: Instance, callbacks: HotelViewCallbacks): HotelViewInstance
	local root = Instance.new("Frame")
	root.Name = "HotelView"
	root.Size = UDim2.new(1, 0, 1, -46)
	root.Position = UDim2.fromOffset(0, 0)
	root.BackgroundColor3 = Color3.fromRGB(118, 178, 224)
	root.BorderSizePixel = 0
	root.ZIndex = 100
	root.Visible = false
	root.Parent = parent

	-- Pixel sky horizon bands
	local skyUpper = Instance.new("Frame")
	skyUpper.Name = "SkyUpper"
	skyUpper.Size = UDim2.new(1, 0, 0.45, 0)
	skyUpper.BackgroundColor3 = Color3.fromRGB(94, 158, 212)
	skyUpper.BorderSizePixel = 0
	skyUpper.ZIndex = 101
	skyUpper.Parent = root

	local ground = Instance.new("Frame")
	ground.Name = "PlazaGround"
	ground.Size = UDim2.new(1, 0, 0.28, 0)
	ground.Position = UDim2.new(0, 0, 0.72, 0)
	ground.BackgroundColor3 = Color3.fromRGB(142, 168, 108)
	ground.BorderSizePixel = 1
	ground.BorderColor3 = Color3.fromRGB(48, 72, 36)
	ground.ZIndex = 102
	ground.Parent = root

	-- Classic Habbo Hotel pixel tower silhouette on right side
	local tower = Instance.new("Frame")
	tower.Name = "HotelTower"
	tower.Size = UDim2.fromOffset(240, 320)
	tower.Position = UDim2.new(0.66, -120, 0.72, -290)
	tower.BackgroundColor3 = Color3.fromRGB(232, 198, 134)
	tower.BorderSizePixel = 2
	tower.BorderColor3 = ClassicTheme.Colors.BorderDark
	tower.ZIndex = 105
	tower.Parent = root

	local roofSign = Instance.new("Frame")
	roofSign.Name = "RoofSign"
	roofSign.Size = UDim2.fromOffset(180, 36)
	roofSign.Position = UDim2.fromOffset(30, -40)
	roofSign.BackgroundColor3 = ClassicTheme.Colors.GoldAccent
	roofSign.BorderSizePixel = 2
	roofSign.BorderColor3 = ClassicTheme.Colors.BorderDark
	roofSign.ZIndex = 106
	roofSign.Parent = tower

	local signLabel = ClassicTheme.createLabel(
		roofSign,
		"Brand",
		"HABLOX HOTEL",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		16,
		true,
		ClassicTheme.Colors.BorderDark,
		Enum.TextXAlignment.Center
	)
	signLabel.ZIndex = 107

	-- Lit hotel room windows grid
	for row = 0, 5 do
		for col = 0, 4 do
			local win = Instance.new("Frame")
			win.Name = string.format("Win_%d_%d", row, col)
			win.Size = UDim2.fromOffset(28, 22)
			win.Position = UDim2.fromOffset(20 + col * 42, 20 + row * 38)
			local isLit = ((row + col) % 3 ~= 0)
			win.BackgroundColor3 = if isLit then Color3.fromRGB(255, 240, 168) else Color3.fromRGB(88, 124, 152)
			win.BorderSizePixel = 1
			win.BorderColor3 = ClassicTheme.Colors.BorderDark
			win.ZIndex = 106
			win.Parent = tower
		end
	end

	-- Striped classic hotel entrance awning
	local awning = Instance.new("Frame")
	awning.Name = "Awning"
	awning.Size = UDim2.fromOffset(110, 26)
	awning.Position = UDim2.fromOffset(65, 266)
	awning.BackgroundColor3 = Color3.fromRGB(204, 58, 52)
	awning.BorderSizePixel = 1
	awning.BorderColor3 = ClassicTheme.Colors.BorderDark
	awning.ZIndex = 107
	awning.Parent = tower

	local entranceDoor = Instance.new("Frame")
	entranceDoor.Name = "Door"
	entranceDoor.Size = UDim2.fromOffset(52, 34)
	entranceDoor.Position = UDim2.fromOffset(94, 286)
	entranceDoor.BackgroundColor3 = Color3.fromRGB(48, 34, 22)
	entranceDoor.BorderSizePixel = 1
	entranceDoor.BorderColor3 = ClassicTheme.Colors.BorderDark
	entranceDoor.ZIndex = 106
	entranceDoor.Parent = tower

	-- Classic Left Welcome Card (2005 Shockwave Check-in Panel)
	local card = ClassicTheme.createPanel(
		root,
		"WelcomeCard",
		UDim2.fromOffset(310, 210),
		UDim2.new(0.24, -155, 0.42, -105),
		ClassicTheme.Colors.WindowBg
	)
	card.ZIndex = 110

	local cardHeader = ClassicTheme.createPanel(
		card,
		"Header",
		UDim2.new(1, 0, 0, 26),
		UDim2.fromOffset(0, 0),
		ClassicTheme.Colors.TitleBarBg
	)
	cardHeader.ZIndex = 111
	local headerLbl = ClassicTheme.createLabel(
		cardHeader,
		"HeaderLbl",
		"Welcome to Hablox Hotel (2005 Edition)",
		UDim2.new(1, -12, 1, 0),
		UDim2.fromOffset(8, 0),
		12,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Left
	)
	headerLbl.ZIndex = 112

	local descLbl = ClassicTheme.createLabel(
		card,
		"Desc",
		"Step inside the classic isometric hotel! Meet friends in Public Spaces, build your own Guest Room, customize your pixel look, and chat with classic V7 balloons.",
		UDim2.new(1, -20, 0, 56),
		UDim2.fromOffset(10, 34),
		11,
		false,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Left
	)
	descLbl.TextWrapped = true
	descLbl.ZIndex = 111

	local statsLabel = ClassicTheme.createLabel(
		card,
		"Stats",
		"Hotel Open  |  Check the Navigator to explore rooms",
		UDim2.new(1, -20, 0, 18),
		UDim2.fromOffset(10, 94),
		11,
		true,
		ClassicTheme.Colors.BlueLink,
		Enum.TextXAlignment.Left
	)
	statsLabel.ZIndex = 111

	local enterBtn = ClassicTheme.createButton(
		card,
		"EnterWelcome",
		"Enter Welcome Lounge",
		UDim2.new(1, -20, 0, 28),
		UDim2.fromOffset(10, 118),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	enterBtn.ZIndex = 111
	enterBtn.MouseButton1Click:Connect(function()
		callbacks.onEnterWelcomeLounge()
	end)

	local navBtn = ClassicTheme.createButton(
		card,
		"OpenNav",
		"Hotel Navigator",
		UDim2.fromOffset(140, 26),
		UDim2.fromOffset(10, 154),
		ClassicTheme.Colors.GoldAccent,
		ClassicTheme.Colors.BorderDark
	)
	navBtn.ZIndex = 111
	navBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenNavigator()
	end)

	local lookBtn = ClassicTheme.createButton(
		card,
		"OpenLook",
		"Change Your Look",
		UDim2.fromOffset(140, 26),
		UDim2.fromOffset(160, 154),
		ClassicTheme.Colors.ButtonBg,
		ClassicTheme.Colors.TextDark
	)
	lookBtn.ZIndex = 111
	lookBtn.MouseButton1Click:Connect(function()
		callbacks.onOpenWardrobe()
	end)

	local self: HotelViewState = {
		_root = root,
		_statsLabel = statsLabel,
	}
	setmetatable(self :: any, HotelView)
	return (self :: any) :: HotelViewInstance
end

function HotelView.setVisible(self: HotelViewState, visible: boolean)
	self._root.Visible = visible
end

function HotelView.setHotelStats(self: HotelViewState, totalUsers: number, roomCount: number)
	self._statsLabel.Text = string.format("%d Habbos in %d active rooms", totalUsers, roomCount)
end

function HotelView.destroy(self: HotelViewState)
	self._root:Destroy()
end

return HotelView
