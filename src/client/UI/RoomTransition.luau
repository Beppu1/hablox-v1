--!strict
--[[
	RoomTransition.luau
	Authentic 2005-2006 Habbo Hotel room-entry loading card transition.
	Briefly displays the iconic steel-blue `#6794A7` dotted-titlebar "Loading room..." card
	with the Habbo hotel icon while switching between Public Spaces & Guest Rooms.
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type RoomTransitionInstance = {
	showLoading: (self: RoomTransitionInstance, roomName: string) -> (),
	complete: (self: RoomTransitionInstance) -> (),
	update: (self: RoomTransitionInstance, dt: number) -> (),
	destroy: (self: RoomTransitionInstance) -> (),
}

type TransitionState = {
	_overlay: Frame,
	_card: Frame,
	_roomLabel: TextLabel,
	_barFill: Frame,
	_active: boolean,
	_timer: number,
	_duration: number,
}

local RoomTransition = {}
RoomTransition.__index = RoomTransition

function RoomTransition.new(parent: Instance): RoomTransitionInstance
	local overlay = Instance.new("Frame")
	overlay.Name = "RoomTransitionOverlay"
	overlay.Size = UDim2.new(1, 0, 1, -54)
	overlay.Position = UDim2.fromOffset(0, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0.25
	overlay.BorderSizePixel = 0
	overlay.ZIndex = 650000
	overlay.Visible = false
	overlay.Parent = parent

	local card = ClassicTheme.createPanel(
		overlay,
		"LoadingCard",
		UDim2.fromOffset(252, 92),
		UDim2.new(0.5, -126, 0.5, -46),
		ClassicTheme.Colors.TitleBarBg
	)
	card.ZIndex = 650002

	local gL = Instance.new("ImageLabel")
	gL.Size = UDim2.fromOffset(16, 17)
	gL.Position = UDim2.fromOffset(4, 3)
	gL.BackgroundTransparency = 1
	gL.ZIndex = 650003
	RealV7SpriteCache.applySprite(gL, "ui_chrome", "grid_tl")
	gL.Parent = card

	local gM = Instance.new("ImageLabel")
	gM.Size = UDim2.fromOffset(210, 17)
	gM.Position = UDim2.fromOffset(20, 3)
	gM.BackgroundTransparency = 1
	gM.ZIndex = 650003
	local rtTile = RealV7SpriteCache.getRect("ui_chrome", "grid_tm_tile")
	if rtTile ~= nil then
		RealV7SpriteCache.applyAtlasRect(gM, "ui_chrome", rtTile.x, rtTile.y, 210, 17)
	else
		RealV7SpriteCache.applySprite(gM, "ui_chrome", "grid_tm")
	end
	gM.Parent = card

	local gR = Instance.new("ImageLabel")
	gR.Size = UDim2.fromOffset(17, 17)
	gR.Position = UDim2.fromOffset(230, 3)
	gR.BackgroundTransparency = 1
	gR.ZIndex = 650003
	RealV7SpriteCache.applySprite(gR, "ui_chrome", "grid_tr")
	gR.Parent = card

	local titlePill = Instance.new("Frame")
	titlePill.Size = UDim2.fromOffset(108, 15)
	titlePill.Position = UDim2.new(0.5, -54, 0, 4)
	titlePill.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	titlePill.BorderSizePixel = 0
	titlePill.ZIndex = 650004
	titlePill.Parent = card

	local titleLbl = ClassicTheme.createLabel(
		titlePill,
		"Title",
		"Loading room...",
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		10,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Center
	)
	titleLbl.ZIndex = 650005

	local well = ClassicTheme.createPanel(
		card,
		"Well",
		UDim2.new(1, -10, 1, -29),
		UDim2.fromOffset(5, 24),
		ClassicTheme.Colors.WindowBg
	)
	well.ZIndex = 650003

	local hotelIcon = Instance.new("ImageLabel")
	hotelIcon.Name = "HotelIcon"
	hotelIcon.Size = UDim2.fromOffset(35, 35)
	hotelIcon.Position = UDim2.fromOffset(10, 14)
	hotelIcon.BackgroundTransparency = 1
	hotelIcon.ZIndex = 650004
	RealV7SpriteCache.applySprite(hotelIcon, "ui_chrome", "icon_hotel")
	hotelIcon.Parent = well

	local roomLabel = ClassicTheme.createLabel(
		well,
		"RoomName",
		"Loading Welcome Lounge...",
		UDim2.new(1, -60, 0, 18),
		UDim2.fromOffset(52, 12),
		11,
		true,
		ClassicTheme.Colors.TextDark
	)
	roomLabel.ZIndex = 650004

	local barTrack = ClassicTheme.createPanel(
		well,
		"BarTrack",
		UDim2.new(1, -64, 0, 12),
		UDim2.fromOffset(52, 36),
		Color3.fromRGB(255, 255, 255)
	)
	barTrack.ZIndex = 650004

	local barFill = Instance.new("Frame")
	barFill.Name = "BarFill"
	barFill.Size = UDim2.fromScale(0.35, 1)
	barFill.BackgroundColor3 = ClassicTheme.Colors.ButtonPrimary
	barFill.BorderSizePixel = 0
	barFill.ZIndex = 650005
	barFill.Parent = barTrack

	local self: TransitionState = {
		_overlay = overlay,
		_card = card,
		_roomLabel = roomLabel,
		_barFill = barFill,
		_active = false,
		_timer = 0,
		_duration = 0.42,
	}
	setmetatable(self :: any, RoomTransition)
	return (self :: any) :: RoomTransitionInstance
end

function RoomTransition.showLoading(self: TransitionState, roomName: string)
	self._roomLabel.Text = "Loading room... (" .. roomName .. ")"
	self._active = true
	self._timer = 0
	self._barFill.Size = UDim2.fromScale(0.25, 1)
	self._overlay.BackgroundTransparency = 0.25
	self._overlay.Visible = true
end

function RoomTransition.complete(self: TransitionState)
	if self._active then
		self._timer = math.max(self._timer, self._duration * 0.65)
	end
end

function RoomTransition.update(self: TransitionState, dt: number)
	if not self._active then
		return
	end
	self._timer += dt
	local progress = math.clamp(self._timer / self._duration, 0, 1)
	self._barFill.Size = UDim2.fromScale(0.25 + progress * 0.75, 1)
	if progress >= 0.72 then
		local fade = (progress - 0.72) / 0.28
		self._overlay.BackgroundTransparency = 0.25 + fade * 0.75
	end
	if progress >= 1 then
		self._active = false
		self._overlay.Visible = false
	end
end

function RoomTransition.destroy(self: TransitionState)
	self._overlay:Destroy()
end

return RoomTransition
