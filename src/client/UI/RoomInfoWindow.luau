--!strict
--[[
	RoomInfoWindow.luau
	Classic bottom-left Habbo Room Info panel showing current room title, owner, description,
	type badge (Public / Guest), and a clean Exit to Hotel View button.
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)

export type RoomInfoCallbacks = {
	onLeaveRoom: () -> (),
}

export type RoomInfoInstance = {
	window: WindowManager.WindowHandle,
	setRoom: (
		self: RoomInfoInstance,
		name: string,
		ownerName: string,
		description: string,
		roomType: string,
		occupantCount: number
	) -> (),
	toggle: (self: RoomInfoInstance) -> (),
}

type RoomInfoState = {
	window: WindowManager.WindowHandle,
	_nameLabel: TextLabel,
	_ownerLabel: TextLabel,
	_descLabel: TextLabel,
	_metaLabel: TextLabel,
}

local RoomInfoWindow = {}
RoomInfoWindow.__index = RoomInfoWindow

function RoomInfoWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: RoomInfoCallbacks): RoomInfoInstance
	local win = wm:createWindow("room_info", "Room Information", 268, 174, 16, 120, nil)
	local body = win.body

	local nameLabel = ClassicTheme.createLabel(body, "RoomName", "Welcome Lounge", UDim2.new(1, -8, 0, 20), UDim2.fromOffset(4, 2), 13, true)
	nameLabel:SetAttribute("ZOffset", 4)

	local ownerLabel = ClassicTheme.createLabel(
		body,
		"Owner",
		"Owner: Hotel Staff",
		UDim2.new(1, -8, 0, 16),
		UDim2.fromOffset(4, 22),
		10,
		false,
		ClassicTheme.Colors.BlueLink
	)
	ownerLabel:SetAttribute("ZOffset", 4)

	local descBox = ClassicTheme.createPanel(
		body,
		"DescBox",
		UDim2.new(1, 0, 0, 52),
		UDim2.fromOffset(0, 42),
		ClassicTheme.Colors.PanelInset
	)
	descBox:SetAttribute("ZOffset", 4)

	local descLabel = ClassicTheme.createLabel(
		descBox,
		"Desc",
		"Classic 2005 room.",
		UDim2.new(1, -10, 1, -8),
		UDim2.fromOffset(5, 4),
		10,
		false,
		ClassicTheme.Colors.TextDark
	)
	descLabel.TextWrapped = true
	descLabel:SetAttribute("ZOffset", 5)

	local metaLabel = ClassicTheme.createLabel(
		body,
		"Meta",
		"Public Space  |  1 Habbo inside",
		UDim2.new(1, -8, 0, 16),
		UDim2.fromOffset(4, 98),
		10,
		true,
		ClassicTheme.Colors.TextMuted
	)
	metaLabel:SetAttribute("ZOffset", 4)

	local leaveBtn = ClassicTheme.createButton(
		body,
		"LeaveBtn",
		"Leave Room (Hotel View)",
		UDim2.new(1, 0, 0, 24),
		UDim2.fromOffset(0, 118),
		ClassicTheme.Colors.GoldAccent,
		ClassicTheme.Colors.BorderDark
	)
	leaveBtn:SetAttribute("ZOffset", 5)
	leaveBtn.MouseButton1Click:Connect(function()
		win:hide()
		callbacks.onLeaveRoom()
	end)

	local self: RoomInfoState = {
		window = win,
		_nameLabel = nameLabel,
		_ownerLabel = ownerLabel,
		_descLabel = descLabel,
		_metaLabel = metaLabel,
	}
	setmetatable(self :: any, RoomInfoWindow)
	return (self :: any) :: RoomInfoInstance
end

function RoomInfoWindow.setRoom(
	self: RoomInfoState,
	name: string,
	ownerName: string,
	description: string,
	roomType: string,
	occupantCount: number
)
	self._nameLabel.Text = name
	self._ownerLabel.Text = "Owner: " .. ownerName
	self._descLabel.Text = if description ~= "" then description else "(No description)"
	local kindLabel = if roomType == "public" then "Public Space" else "Guest Room"
	self._metaLabel.Text = string.format("%s  |  %d Habbo%s", kindLabel, occupantCount, if occupantCount == 1 then "" else "s")
end

function RoomInfoWindow.toggle(self: RoomInfoState)
	self.window:toggle()
end

return RoomInfoWindow
