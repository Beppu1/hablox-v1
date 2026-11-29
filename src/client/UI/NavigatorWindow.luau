--!strict
--[[
	NavigatorWindow.luau
	1:1 Authentic 2005-2006 Habbo Hotel Navigator (hh_navigator.cst).
	Matches classic V7-V9 Shockwave Hotel Navigator pixel-for-pixel:
	- Window: "Hotel Navigator" in classic steel-blue dotted titlebar chrome (`Win_navigator`)
	- Top Primary Tabs (2 rounded tabs over steel-blue frame):
	  1. "Public Spaces" (`nav_ico_act_pr` color / `nav_ico_pr` monochrome, 47x49)
	  2. "Rooms" (`nav_ico_act_gr` color / `nav_ico_gr` monochrome, 38x41)
	- Public Spaces View:
	  - Rounded #EFEFEF inner list card with "Public Rooms" left & underlined "Hide Full Rooms" toggle right
	  - Direct top-level Welcome Lounge pill row (with dark maroon `#6D2121` "Full >" badge when full, or "Go >")
	  - Color-coded collapsible Public Space categories (`Entertainment` gold #E6CE6E, `Outside Spaces` coral #E97E52,
	    `Games` green #7ABE85, `Cafes` gold #E6CE6E, `Habbo Club` silver #C0C0C0, `Restaurants` green #7ABE85,
	    `Dance Clubs & Pubs` green #7ABE85, `Habbo Hallways` green #7ABE85) with `+`/`-` toggles & `Open >>>` badges
	  - Authentic V7 framed scrollbar (`scroll_up`, `scroll_lift`, `scroll_down`)
	  - Bottom #D7DCE0 info panel with Habbo Traffic Light Bellhop (`nav_bellhop` 49x70) & description,
	    or selected Public Space thumbnail (`thumb_*` 57x67), occupancy, description & `[Go]` button + `[X]` close
	- Rooms View (3 Sub-Tabs):
	  1. "Search" (`nav_ico_act_sr` 14x14) — live guest room search, Popular Guest Rooms list & Hide Full toggle
	  2. "Own Room(s)" (`nav_ico_act_or` 15x15) — "Here you can create your own room!" + `[Create Own Room]` button +
	     real green teleporter (`nav_ico_roomomatic` 19x36) + "Your Rooms." list with lock icons & `[Go]` pills
	  3. "Favourites" (`nav_ico_act_fv` 13x14) — saved favourite rooms list with lock icons & `[Go]` pills
	  - Integrated Room-o-Matic creation panel (`Create Own Room`) with floorplan & visitor capacity selectors
	  - Bottom #D7DCE0 selected-room detail card with real Sulake door art (`door_open` 30x61 / `door_closed` 48x64 /
	    `door_password` 48x64), bold room title, `(occ/max) Owner: ...`, `[Modify]`, `[Fav]`, `[Go]`, and `[X]`
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local RoomModels = require(Shared.Config.RoomModels)
local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type NavigatorCallbacks = {
	onEnterRoom: (roomId: string) -> (),
	onRefresh: () -> (),
	onCreateRoom: (name: string, description: string, modelId: string, maxUsers: number) -> (),
	onModifyRoom: ((roomId: string) -> ())?,
	localUserId: number?,
	localUserName: string?,
}

export type NavigatorMainTab = "public" | "rooms"
export type NavigatorRoomsSubTab = "search" | "own" | "favourites"

export type NavigatorInstance = {
	window: WindowManager.WindowHandle,
	setRooms: (self: NavigatorInstance, rooms: { any }, currentRoomId: string?) -> (),
	setMainTab: (self: NavigatorInstance, tab: NavigatorMainTab) -> (),
	setRoomsSubTab: (self: NavigatorInstance, subTab: NavigatorRoomsSubTab) -> (),
	toggleCategory: (self: NavigatorInstance, categoryId: string) -> (),
	toggleFavourite: (self: NavigatorInstance, roomId: string) -> boolean,
	getActiveMainTab: (self: NavigatorInstance) -> NavigatorMainTab,
	getActiveRoomsSubTab: (self: NavigatorInstance) -> NavigatorRoomsSubTab,
	show: (self: NavigatorInstance) -> (),
	toggle: (self: NavigatorInstance) -> (),
}

type PublicCategoryDef = {
	id: string,
	label: string,
	color: Color3,
	roomIds: { string },
}

type ScrollbarWidget = {
	scroll: ScrollingFrame,
	track: Frame,
	thumb: Frame,
	viewHeight: number,
	sync: () -> (),
}

type NavigatorState = {
	window: WindowManager.WindowHandle,
	_callbacks: NavigatorCallbacks,
	_mainTab: NavigatorMainTab,
	_roomsSubTab: NavigatorRoomsSubTab,
	_creatingRoom: boolean,
	_hideFullRooms: boolean,
	_searchQuery: string,
	_rooms: { any },
	_currentRoomId: string?,
	_selectedPublicRoomId: string?,
	_selectedGuestRoomId: string?,
	_expandedCategories: { [string]: boolean },
	_favourites: { [string]: boolean },
	_showBottomInfo: boolean,
	-- Top primary tabs
	_pubTabBtn: TextButton,
	_pubTabIcon: ImageLabel,
	_pubTabSeam: Frame,
	_pubTabBottomBorder: Frame,
	_roomsTabBtn: TextButton,
	_roomsTabIcon: ImageLabel,
	_roomsTabSeam: Frame,
	_roomsTabBottomBorder: Frame,
	-- Main content views
	_publicView: Frame,
	_publicHideFullBtn: TextButton,
	_publicScroll: ScrollingFrame,
	_publicScrollbar: ScrollbarWidget,
	_roomsView: Frame,
	-- Rooms sub-tabs
	_subTabSearchBtn: TextButton,
	_subTabSearchSeam: Frame,
	_subTabOwnBtn: TextButton,
	_subTabOwnSeam: Frame,
	_subTabFavBtn: TextButton,
	_subTabFavSeam: Frame,
	-- Rooms sub-headers & lists
	_ownCreateBanner: Frame,
	_searchBarFrame: Frame,
	_searchBox: TextBox,
	_favHintFrame: Frame,
	_roomsListCard: Frame,
	_roomsListHeader: TextLabel,
	_roomsHideFullBtn: TextButton,
	_roomsScroll: ScrollingFrame,
	_roomsScrollbar: ScrollbarWidget,
	-- Room-o-Matic panel
	_createPanel: Frame,
	_selectedModelId: string,
	_selectedCap: number,
	_modelButtons: { [string]: TextButton },
	_capButtons: { [number]: TextButton },
	_nameInput: TextBox,
	_descInput: TextBox,
	_statusLabel: TextLabel,
	-- Bottom info / detail card
	_infoPanel: Frame,
	_infoArt: ImageLabel,
	_infoArtBorder: Frame,
	_infoTitle: TextLabel,
	_infoSubline: TextLabel,
	_infoBody: TextLabel,
	_infoModifyBtn: TextButton,
	_infoFavBtn: TextButton,
	_infoGoBtn: TextButton,
	_infoCloseBtn: TextButton,
}

-- Exact classic 2005-2006 Habbo Hotel Navigator RGB palette (sampled 1:1 from Shockwave reference)
local NAV_COL = table.freeze({
	TabActive = Color3.fromRGB(215, 220, 224), -- #D7DCE0
	TabInactive = Color3.fromRGB(143, 172, 186), -- #8FACBA
	SubTabActive = Color3.fromRGB(235, 235, 235), -- #EBEBEB
	SubTabInactive = Color3.fromRGB(155, 181, 194), -- #9BB5C2
	ListCardBg = Color3.fromRGB(239, 239, 239), -- #EFEFEF
	ListWhiteBg = Color3.fromRGB(245, 245, 245), -- #F5F5F5
	RowNeutral = Color3.fromRGB(218, 218, 218), -- #DADADA
	RowGuestEven = Color3.fromRGB(229, 229, 229), -- #E5E5E5
	RowGuestOdd = Color3.fromRGB(240, 240, 240), -- #F0F0F0
	RowSelected = Color3.fromRGB(194, 214, 228), -- #C2D6E4
	PillGreen = Color3.fromRGB(122, 190, 133), -- #7ABE85
	PillYellow = Color3.fromRGB(230, 206, 110), -- #E6CE6E
	PillCoral = Color3.fromRGB(233, 126, 82), -- #E97E52
	PillSilver = Color3.fromRGB(192, 192, 192), -- #C0C0C0
	BadgeFull = Color3.fromRGB(109, 33, 33), -- #6D2121
	BadgeGoNeutral = Color3.fromRGB(205, 205, 205), -- #CDCDCD
	ButtonBg = Color3.fromRGB(242, 242, 242), -- #F2F2F2
	ButtonHover = Color3.fromRGB(255, 255, 255),
	BorderDark = Color3.fromRGB(28, 28, 28),
	TextDark = Color3.fromRGB(17, 17, 17),
	TextMuted = Color3.fromRGB(70, 78, 86),
	TextWhite = Color3.fromRGB(255, 255, 255),
	ScrollTrack = Color3.fromRGB(232, 234, 236),
	ScrollThumb = Color3.fromRGB(252, 252, 252),
})

-- Exact Public Spaces category order & colors from classic Habbo Hotel Navigator
local PUBLIC_CATEGORIES: { PublicCategoryDef } = {
	{
		id = "entertainment",
		label = "Entertainment",
		color = NAV_COL.PillYellow,
		roomIds = { "pub_theatredrome" },
	},
	{
		id = "outside",
		label = "Outside Spaces",
		color = NAV_COL.PillCoral,
		roomIds = { "pub_sun_terrace" },
	},
	{
		id = "games",
		label = "Games",
		color = NAV_COL.PillGreen,
		roomIds = {},
	},
	{
		id = "cafes",
		label = "Cafes",
		color = NAV_COL.PillYellow,
		roomIds = { "pub_cafe_ole" },
	},
	{
		id = "habbo_club",
		label = "Habbo Club",
		color = NAV_COL.PillSilver,
		roomIds = {},
	},
	{
		id = "restaurants",
		label = "Restaurants",
		color = NAV_COL.PillGreen,
		roomIds = {},
	},
	{
		id = "dance_clubs",
		label = "Dance Clubs & Pubs",
		color = NAV_COL.PillGreen,
		roomIds = { "pub_club_massiva" },
	},
	{
		id = "hallways",
		label = "Habbo Hallways",
		color = NAV_COL.PillGreen,
		roomIds = {},
	},
}

local PUBLIC_THUMBS: { [string]: string } = {
	pub_welcome_lounge = "thumb_welcome_lounge",
	pub_cafe_ole = "thumb_cafe_ole",
	pub_sun_terrace = "thumb_habbo_lido",
	pub_club_massiva = "thumb_club_massiva",
	pub_theatredrome = "thumb_theatredrome",
}

local NavigatorWindow = {}
NavigatorWindow.__index = NavigatorWindow

local function addCorner(parent: GuiObject, radius: number)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, radius)
	corner.Parent = parent
end

local function addStroke(parent: GuiObject, color: Color3?, thickness: number?, cornerRadius: number?)
	if parent:IsA("TextButton") then
		local borderFrame = Instance.new("Frame")
		borderFrame.Name = "BorderOverlay"
		borderFrame.Size = UDim2.fromScale(1, 1)
		borderFrame.BackgroundTransparency = 1
		borderFrame.BorderSizePixel = 0
		borderFrame.Active = false
		borderFrame:SetAttribute("ZOffset", (parent:GetAttribute("ZOffset") or 4) + 1)
		if cornerRadius ~= nil and cornerRadius > 0 then
			addCorner(borderFrame, cornerRadius)
		end
		local stroke = Instance.new("UIStroke")
		stroke.Color = color or NAV_COL.BorderDark
		stroke.Thickness = thickness or 1
		stroke.Parent = borderFrame
		borderFrame.Parent = parent
		return
	end
	local stroke = Instance.new("UIStroke")
	stroke.Color = color or NAV_COL.BorderDark
	stroke.Thickness = thickness or 1
	stroke.Parent = parent
end

local function createClassicPillButton(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2,
	pos: UDim2,
	bgColor: Color3?,
	textColor: Color3?,
	zOff: number
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = size
	btn.Position = pos
	btn.BackgroundColor3 = bgColor or NAV_COL.ButtonBg
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.Font = Enum.Font.SourceSansBold
	btn.TextSize = 12
	btn.TextColor3 = textColor or NAV_COL.TextDark
	btn.Text = text
	btn:SetAttribute("ZOffset", zOff)
	addCorner(btn, 4)
	addStroke(btn, NAV_COL.BorderDark, 1, 4)
	btn.Parent = parent
	return btn
end

local function getOccupancyColor(occ: number, maxU: number, fallback: Color3): Color3
	if maxU <= 0 then
		return fallback
	end
	local ratio = occ / maxU
	if ratio >= 1 then
		return NAV_COL.BadgeFull
	elseif ratio >= 0.75 then
		return NAV_COL.PillCoral
	elseif ratio >= 0.4 then
		return NAV_COL.PillYellow
	elseif occ > 0 then
		return NAV_COL.PillGreen
	end
	return fallback
end

local function getRoomThumbKey(roomId: string): string
	return PUBLIC_THUMBS[roomId] or "thumb_welcome_lounge"
end

local function getDoorSpriteKey(accessMode: string?): (string, number, number)
	if accessMode == "password" then
		return "door_password", 48, 64
	elseif accessMode == "doorbell" then
		return "door_closed", 48, 64
	end
	return "door_open", 30, 61
end

local function isRoomOwnedByLocal(self: NavigatorState, room: any): boolean
	if room.roomType ~= "private" then
		return false
	end
	local localUid = self._callbacks.localUserId
	local localName = self._callbacks.localUserName
	if localUid ~= nil and room.ownerUserId == localUid then
		return true
	end
	if localName ~= nil and localName ~= "" and room.ownerName == localName then
		return true
	end
	return false
end

local function buildV7Scrollbar(
	parent: Instance,
	name: string,
	scroll: ScrollingFrame,
	posX: number,
	posY: number,
	height: number,
	zOff: number
): ScrollbarWidget
	local bar = Instance.new("Frame")
	bar.Name = name
	bar.Size = UDim2.fromOffset(17, height)
	bar.Position = UDim2.fromOffset(posX, posY)
	bar.BackgroundColor3 = NAV_COL.ScrollTrack
	bar.BorderSizePixel = 1
	bar.BorderColor3 = NAV_COL.BorderDark
	bar:SetAttribute("ZOffset", zOff)
	bar.Parent = parent

	local upBtn = Instance.new("TextButton")
	upBtn.Name = "ScrollUp"
	upBtn.Text = ""
	upBtn.Size = UDim2.fromOffset(15, 14)
	upBtn.Position = UDim2.fromOffset(1, 1)
	upBtn.BackgroundTransparency = 1
	upBtn.BorderSizePixel = 0
	upBtn:SetAttribute("ZOffset", zOff + 1)
	upBtn.Parent = bar

	local upImg = Instance.new("ImageLabel")
	upImg.Size = UDim2.fromScale(1, 1)
	upImg.BackgroundTransparency = 1
	upImg:SetAttribute("ZOffset", zOff + 2)
	RealV7SpriteCache.applySprite(upImg, "ui_chrome", "scroll_up")
	upImg.Parent = upBtn

	local downBtn = Instance.new("TextButton")
	downBtn.Name = "ScrollDown"
	downBtn.Text = ""
	downBtn.Size = UDim2.fromOffset(15, 14)
	downBtn.Position = UDim2.new(0, 1, 1, -15)
	downBtn.BackgroundTransparency = 1
	downBtn.BorderSizePixel = 0
	downBtn:SetAttribute("ZOffset", zOff + 1)
	downBtn.Parent = bar

	local downImg = Instance.new("ImageLabel")
	downImg.Size = UDim2.fromScale(1, 1)
	downImg.BackgroundTransparency = 1
	downImg:SetAttribute("ZOffset", zOff + 2)
	RealV7SpriteCache.applySprite(downImg, "ui_chrome", "scroll_down")
	downImg.Parent = downBtn

	local track = Instance.new("Frame")
	track.Name = "Track"
	track.Size = UDim2.new(0, 15, 1, -32)
	track.Position = UDim2.fromOffset(1, 16)
	track.BackgroundColor3 = NAV_COL.ScrollTrack
	track.BorderSizePixel = 0
	track:SetAttribute("ZOffset", zOff + 1)
	track.Parent = bar

	local thumb = Instance.new("Frame")
	thumb.Name = "Thumb"
	thumb.Size = UDim2.fromOffset(15, math.min(math.max(18, height - 32), 28))
	thumb.Position = UDim2.fromOffset(0, 0)
	thumb.BackgroundColor3 = NAV_COL.ScrollThumb
	thumb.BorderSizePixel = 1
	thumb.BorderColor3 = Color3.fromRGB(90, 96, 102)
	thumb:SetAttribute("ZOffset", zOff + 2)
	thumb.Parent = track

	local grip = Instance.new("ImageLabel")
	grip.Name = "Grip"
	grip.Size = UDim2.fromOffset(15, 15)
	grip.Position = UDim2.new(0, 0, 0.5, -7)
	grip.BackgroundTransparency = 1
	grip:SetAttribute("ZOffset", zOff + 3)
	RealV7SpriteCache.applySprite(grip, "ui_chrome", "scroll_lift")
	grip.Parent = thumb

	local widget: ScrollbarWidget = {
		scroll = scroll,
		track = track,
		thumb = thumb,
		viewHeight = height,
		sync = function() end,
	}

	local function syncThumb()
		local curTrackH = math.max(18, bar.Size.Y.Offset - 32)
		local canvasH = math.max(1, scroll.CanvasSize.Y.Offset)
		local viewH = math.max(1, scroll.Size.Y.Offset)
		local maxScroll = math.max(0, canvasH - viewH)
		if maxScroll <= 0 then
			thumb.Size = UDim2.fromOffset(15, curTrackH)
			thumb.Position = UDim2.fromOffset(0, 0)
			return
		end
		local curPosY = if scroll.CanvasPosition ~= nil then scroll.CanvasPosition.Y else 0
		local thumbH = math.clamp(math.floor((viewH / canvasH) * curTrackH), 19, curTrackH)
		local ratio = math.clamp(curPosY / maxScroll, 0, 1)
		local thumbY = math.floor(ratio * (curTrackH - thumbH))
		thumb.Size = UDim2.fromOffset(15, thumbH)
		thumb.Position = UDim2.fromOffset(0, thumbY)
	end
	widget.sync = syncThumb

	upBtn.MouseButton1Click:Connect(function()
		local curPosY = if scroll.CanvasPosition ~= nil then scroll.CanvasPosition.Y else 0
		local nextY = math.max(0, curPosY - 44)
		scroll.CanvasPosition = Vector2.new(0, nextY)
		syncThumb()
	end)
	downBtn.MouseButton1Click:Connect(function()
		local curPosY = if scroll.CanvasPosition ~= nil then scroll.CanvasPosition.Y else 0
		local maxScroll = math.max(0, scroll.CanvasSize.Y.Offset - scroll.Size.Y.Offset)
		local nextY = math.min(maxScroll, curPosY + 44)
		scroll.CanvasPosition = Vector2.new(0, nextY)
		syncThumb()
	end)
	scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(syncThumb)
	scroll:GetPropertyChangedSignal("CanvasSize"):Connect(syncThumb)

	return widget
end

local function findRoomById(self: NavigatorState, roomId: string?): any?
	if roomId == nil then
		return nil
	end
	for _, r in self._rooms do
		if r.roomId == roomId then
			return r
		end
	end
	return nil
end

local function refreshBottomInfo(self: NavigatorState)
	self._infoPanel.Visible = self._showBottomInfo
	if not self._showBottomInfo then
		return
	end

	if self._mainTab == "public" then
		local selRoom = findRoomById(self, self._selectedPublicRoomId)
		if selRoom ~= nil then
			-- Selected Public Room preview card (thumb_* 57x67 + occupancy + description + [Go])
			local thumbKey = getRoomThumbKey(selRoom.roomId)
			self._infoArt.Size = UDim2.fromOffset(57, 67)
			self._infoArt.Position = UDim2.fromOffset(12, 16)
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", thumbKey)
			self._infoArtBorder.Visible = true
			self._infoArtBorder.Size = UDim2.fromOffset(59, 69)
			self._infoArtBorder.Position = UDim2.fromOffset(11, 15)

			local occ = selRoom.occupantCount or 0
			local maxU = selRoom.maxUsers or 50
			local isFull = occ >= maxU
			self._infoTitle.Position = UDim2.fromOffset(78, 12)
			self._infoTitle.Size = UDim2.fromOffset(252, 16)
			self._infoTitle.Text = selRoom.name or "Public Space"

			self._infoSubline.Visible = true
			self._infoSubline.Position = UDim2.fromOffset(78, 28)
			self._infoSubline.Size = UDim2.fromOffset(252, 14)
			self._infoSubline.Text = string.format("(%d/%d)  Public Space", occ, maxU)

			self._infoBody.Position = UDim2.fromOffset(78, 43)
			self._infoBody.Size = UDim2.fromOffset(266, 28)
			self._infoBody.Text = if selRoom.description ~= nil and selRoom.description ~= ""
				then selRoom.description
				else "Meet and greet with your fellow Habbos!"

			self._infoModifyBtn.Visible = false
			self._infoFavBtn.Visible = true
			local isFav = self._favourites[selRoom.roomId] == true
			self._infoFavBtn.Text = if isFav then "★ Fav" else "+ Fav"
			self._infoFavBtn.Position = UDim2.fromOffset(224, 72)

			self._infoGoBtn.Visible = true
			self._infoGoBtn.Text = if isFull then "Full" else "Go"
			self._infoGoBtn.BackgroundColor3 = if isFull then NAV_COL.BadgeFull else NAV_COL.ButtonBg
			self._infoGoBtn.TextColor3 = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
		else
			-- Default Public Spaces info box (exact reference: Habbo Traffic Light Bellhop + "Public Spaces")
			self._infoArt.Size = UDim2.fromOffset(49, 70)
			self._infoArt.Position = UDim2.fromOffset(14, 15)
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", "nav_bellhop")
			self._infoArtBorder.Visible = false

			self._infoTitle.Position = UDim2.fromOffset(76, 15)
			self._infoTitle.Size = UDim2.fromOffset(254, 16)
			self._infoTitle.Text = "Public Spaces"

			self._infoSubline.Visible = false
			self._infoBody.Position = UDim2.fromOffset(76, 33)
			self._infoBody.Size = UDim2.fromOffset(266, 54)
			self._infoBody.Text =
				"All the cool places to meet and greet in Habbo Hotel! Find a room you like, click Go and start chatting with your fellow Habbos."

			self._infoModifyBtn.Visible = false
			self._infoFavBtn.Visible = false
			self._infoGoBtn.Visible = false
		end
	else
		-- Rooms tab bottom detail panel (exact reference: door_open / door_closed / door_password + Modify + Go!)
		local selRoom = findRoomById(self, self._selectedGuestRoomId)
		self._infoArtBorder.Visible = false
		if selRoom ~= nil then
			local doorKey, dw, dh = getDoorSpriteKey(selRoom.accessMode)
			self._infoArt.Size = UDim2.fromOffset(dw, dh)
			self._infoArt.Position = UDim2.fromOffset(if dw <= 34 then 18 else 10, math.floor((100 - dh) * 0.5))
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", doorKey)

			local occ = selRoom.occupantCount or 0
			local maxU = selRoom.maxUsers or 25
			local isFull = occ >= maxU
			local ownerStr = selRoom.ownerName or "Habbo"
			local ownedByMe = isRoomOwnedByLocal(self, selRoom)

			self._infoTitle.Position = UDim2.fromOffset(66, 12)
			self._infoTitle.Size = UDim2.fromOffset(264, 16)
			self._infoTitle.Text = selRoom.name or "Guest Room"

			self._infoSubline.Visible = true
			self._infoSubline.Position = UDim2.fromOffset(66, 28)
			self._infoSubline.Size = UDim2.fromOffset(274, 14)
			self._infoSubline.Text = string.format("(%d/%d)   Owner: %s", occ, maxU, ownerStr)

			self._infoBody.Position = UDim2.fromOffset(66, 44)
			self._infoBody.Size = UDim2.fromOffset(278, 26)
			self._infoBody.Text = if selRoom.description ~= nil and selRoom.description ~= ""
				then selRoom.description
				else "Guest Room in Habbo Hotel."

			self._infoModifyBtn.Visible = ownedByMe
			self._infoModifyBtn.Position = UDim2.fromOffset(170, 72)

			self._infoFavBtn.Visible = true
			local isFav = self._favourites[selRoom.roomId] == true
			self._infoFavBtn.Text = if isFav then "★ Fav" else "+ Fav"
			self._infoFavBtn.Position = UDim2.fromOffset(if ownedByMe then 236 else 224, 72)

			self._infoGoBtn.Visible = true
			self._infoGoBtn.Text = if isFull then "Full" else "Go"
			self._infoGoBtn.BackgroundColor3 = if isFull then NAV_COL.BadgeFull else NAV_COL.ButtonBg
			self._infoGoBtn.TextColor3 = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
		else
			self._infoArt.Size = UDim2.fromOffset(30, 61)
			self._infoArt.Position = UDim2.fromOffset(18, 19)
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", "door_open")

			self._infoTitle.Position = UDim2.fromOffset(66, 15)
			self._infoTitle.Size = UDim2.fromOffset(264, 16)
			self._infoTitle.Text = "Guest Rooms"

			self._infoSubline.Visible = false
			self._infoBody.Position = UDim2.fromOffset(66, 33)
			self._infoBody.Size = UDim2.fromOffset(276, 52)
			self._infoBody.Text =
				"Select a room from the list to inspect its details, modify your own rooms, or click Go to enter right away!"

			self._infoModifyBtn.Visible = false
			self._infoFavBtn.Visible = false
			self._infoGoBtn.Visible = false
		end
	end
end

local function clearChildren(container: Instance)
	for _, child in container:GetChildren() do
		child:Destroy()
	end
end

local function addPublicRoomPill(
	self: NavigatorState,
	room: any,
	yPos: number,
	indentX: number,
	defaultPillColor: Color3,
	onRebuild: () -> ()
): number
	local rowW = 314 - indentX
	local occ = room.occupantCount or 0
	local maxU = room.maxUsers or 50
	local isFull = occ >= maxU
	local isSelected = self._selectedPublicRoomId == room.roomId
	local pillBg = if isSelected then NAV_COL.RowSelected else defaultPillColor

	local row = Instance.new("TextButton")
	row.Name = "PubRoom_" .. room.roomId
	row.Text = ""
	row.AutoButtonColor = false
	row.Size = UDim2.fromOffset(rowW, 20)
	row.Position = UDim2.fromOffset(indentX, yPos)
	row.BackgroundColor3 = pillBg
	row.BorderSizePixel = 0
	row:SetAttribute("ZOffset", 7)
	addCorner(row, 4)
	if isSelected then
		addStroke(row, Color3.fromRGB(48, 86, 118), 1, 4)
	end
	row.Parent = self._publicScroll

	local nameLbl = ClassicTheme.createLabel(
		row,
		"Name",
		(if indentX > 0 then "  " else "") .. (room.name or room.roomId),
		UDim2.fromOffset(rowW - 92, 20),
		UDim2.fromOffset(8, 0),
		12,
		isSelected or (indentX == 0),
		NAV_COL.TextDark
	)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl:SetAttribute("ZOffset", 8)

	if occ > 0 and not isFull then
		local cntLbl = ClassicTheme.createLabel(
			row,
			"Count",
			string.format("(%d/%d)", occ, maxU),
			UDim2.fromOffset(42, 20),
			UDim2.fromOffset(rowW - 96, 0),
			10,
			false,
			NAV_COL.TextMuted,
			Enum.TextXAlignment.Right
		)
		cntLbl:SetAttribute("ZOffset", 8)
	end

	-- Right-hand action pill: maroon "Full >" when full, or classic "Go >" pill!
	local badgeBg = if isFull then NAV_COL.BadgeFull else getOccupancyColor(occ, maxU, NAV_COL.BadgeGoNeutral)
	local badgeTxtColor = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
	local goPill = Instance.new("TextButton")
	goPill.Name = "GoBtn"
	goPill.AutoButtonColor = false
	goPill.Size = UDim2.fromOffset(48, 16)
	goPill.Position = UDim2.fromOffset(rowW - 51, 2)
	goPill.BackgroundColor3 = badgeBg
	goPill.BorderSizePixel = 0
	goPill.Font = Enum.Font.SourceSansBold
	goPill.TextSize = 11
	goPill.TextColor3 = badgeTxtColor
	goPill.Text = if isFull then "Full  ▸" else "Go  ▸"
	goPill:SetAttribute("ZOffset", 9)
	addCorner(goPill, 4)
	goPill.Parent = row

	row.MouseButton1Click:Connect(function()
		self._selectedPublicRoomId = room.roomId
		self._showBottomInfo = true
		refreshBottomInfo(self)
		onRebuild()
	end)

	goPill.MouseButton1Click:Connect(function()
		self._selectedPublicRoomId = room.roomId
		self._showBottomInfo = true
		refreshBottomInfo(self)
		self._callbacks.onEnterRoom(room.roomId)
	end)

	return yPos + 23
end

local function rebuildPublicList(self: NavigatorState)
	clearChildren(self._publicScroll)

	-- Index all live public rooms by roomId
	local publicById: { [string]: any } = {}
	local publicOrder: { any } = {}
	for _, r in self._rooms do
		if r.roomType == "public" then
			publicById[r.roomId] = r
			table.insert(publicOrder, r)
		end
	end

	local consumed: { [string]: boolean } = {}
	local y = 2

	-- 1. Top-level direct Welcome Lounge row (exact reference!)
	local welcome = publicById["pub_welcome_lounge"]
	if welcome ~= nil then
		consumed["pub_welcome_lounge"] = true
		local isFull = (welcome.occupantCount or 0) >= (welcome.maxUsers or 50)
		if not (self._hideFullRooms and isFull) then
			y = addPublicRoomPill(self, welcome, y, 0, NAV_COL.RowNeutral, function()
				rebuildPublicList(self)
			end)
		end
	end

	-- 2. Collapsible color-coded Public Space Categories (exact order & RGB colors from reference!)
	for _, cat in PUBLIC_CATEGORIES do
		local catRooms: { any } = {}
		local totalOcc = 0
		local totalMax = 0
		for _, rid in cat.roomIds do
			local r = publicById[rid]
			if r ~= nil then
				consumed[rid] = true
				local isFull = (r.occupantCount or 0) >= (r.maxUsers or 50)
				if not (self._hideFullRooms and isFull) then
					table.insert(catRooms, r)
				end
				totalOcc += (r.occupantCount or 0)
				totalMax += (r.maxUsers or 50)
			end
		end

		local expanded = self._expandedCategories[cat.id] == true
		local pillColor = if totalMax > 0 and totalOcc > 0
			then getOccupancyColor(totalOcc, totalMax, cat.color)
			else cat.color

		local catRow = Instance.new("TextButton")
		catRow.Name = "Cat_" .. cat.id
		catRow.Text = ""
		catRow.AutoButtonColor = false
		catRow.Size = UDim2.fromOffset(314, 20)
		catRow.Position = UDim2.fromOffset(0, y)
		catRow.BackgroundColor3 = pillColor
		catRow.BorderSizePixel = 0
		catRow:SetAttribute("ZOffset", 7)
		addCorner(catRow, 4)
		catRow.Parent = self._publicScroll

		-- Crisp pixel + / - icon on left
		local pmLbl = ClassicTheme.createLabel(
			catRow,
			"ToggleSign",
			if expanded then "−" else "+",
			UDim2.fromOffset(12, 20),
			UDim2.fromOffset(5, 0),
			13,
			true,
			NAV_COL.TextDark,
			Enum.TextXAlignment.Center
		)
		pmLbl:SetAttribute("ZOffset", 8)

		local titleLbl = ClassicTheme.createLabel(
			catRow,
			"CatLabel",
			cat.label,
			UDim2.fromOffset(210, 20),
			UDim2.fromOffset(20, 0),
			12,
			false,
			NAV_COL.TextDark
		)
		titleLbl:SetAttribute("ZOffset", 8)

		-- Right "Open >>>" (underlined Open + crisp white chevrons, matching reference!)
		local openLbl = ClassicTheme.createLabel(
			catRow,
			"OpenTxt",
			if expanded then "Close" else "Open",
			UDim2.fromOffset(32, 20),
			UDim2.fromOffset(252, 0),
			11,
			false,
			NAV_COL.TextDark,
			Enum.TextXAlignment.Right
		)
		openLbl:SetAttribute("ZOffset", 8)

		local underline = Instance.new("Frame")
		underline.Name = "Underline"
		underline.Size = UDim2.fromOffset(26, 1)
		underline.Position = UDim2.fromOffset(258, 15)
		underline.BackgroundColor3 = NAV_COL.TextDark
		underline.BorderSizePixel = 0
		underline:SetAttribute("ZOffset", 8)
		underline.Parent = catRow

		local chevrons = ClassicTheme.createLabel(
			catRow,
			"Chevrons",
			if expanded then "▾▾▾" else "▸▸▸",
			UDim2.fromOffset(26, 20),
			UDim2.fromOffset(286, 0),
			10,
			true,
			NAV_COL.TextWhite,
			Enum.TextXAlignment.Center
		)
		chevrons:SetAttribute("ZOffset", 8)

		catRow.MouseButton1Click:Connect(function()
			self._expandedCategories[cat.id] = not expanded
			rebuildPublicList(self)
		end)

		y += 23

		-- Render expanded child rooms right beneath the category bar
		if expanded then
			if #catRooms == 0 then
				local emptyRow = ClassicTheme.createLabel(
					self._publicScroll,
					"Empty_" .. cat.id,
					"    No rooms currently open in " .. cat.label .. ".",
					UDim2.fromOffset(300, 18),
					UDim2.fromOffset(10, y),
					11,
					false,
					NAV_COL.TextMuted
				)
				emptyRow:SetAttribute("ZOffset", 7)
				y += 20
			else
				for _, cr in catRooms do
					y = addPublicRoomPill(self, cr, y, 12, NAV_COL.RowGuestOdd, function()
						rebuildPublicList(self)
					end)
				end
			end
		end
	end

	-- 3. Any extra server-provided public rooms not in the fixed categories
	for _, r in publicOrder do
		if not consumed[r.roomId] then
			local isFull = (r.occupantCount or 0) >= (r.maxUsers or 50)
			if not (self._hideFullRooms and isFull) then
				y = addPublicRoomPill(self, r, y, 0, NAV_COL.RowNeutral, function()
					rebuildPublicList(self)
				end)
			end
		end
	end

	self._publicScroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 4, 212))
	self._publicScrollbar.sync()
end

local function rebuildRoomsList(self: NavigatorState)
	clearChildren(self._roomsScroll)

	local filtered: { any } = {}
	local q = string.lower(self._searchQuery)

	for _, r in self._rooms do
		if self._roomsSubTab == "own" then
			if isRoomOwnedByLocal(self, r) then
				table.insert(filtered, r)
			end
		elseif self._roomsSubTab == "favourites" then
			if self._favourites[r.roomId] == true then
				table.insert(filtered, r)
			end
		else
			-- "search": all private guest rooms (matching query + hide full filter)
			if r.roomType == "private" then
				local isFull = (r.occupantCount or 0) >= (r.maxUsers or 25)
				if not (self._hideFullRooms and isFull) then
					if q == "" then
						table.insert(filtered, r)
					else
						local nMatch = string.find(string.lower(r.name or ""), q, 1, true) ~= nil
						local oMatch = string.find(string.lower(r.ownerName or ""), q, 1, true) ~= nil
						if nMatch or oMatch then
							table.insert(filtered, r)
						end
					end
				end
			end
		end
	end

	-- Sort Search results by live occupancy descending, then alphabetically
	if self._roomsSubTab == "search" then
		table.sort(filtered, function(a, b)
			local ao = a.occupantCount or 0
			local bo = b.occupantCount or 0
			if ao ~= bo then
				return ao > bo
			end
			return (a.name or "") < (b.name or "")
		end)
	end

	-- Auto-select first room in Own Room(s) if none is selected yet (matches reference!)
	if self._selectedGuestRoomId == nil and #filtered > 0 then
		self._selectedGuestRoomId = filtered[1].roomId
		refreshBottomInfo(self)
	end

	local y = 2
	if #filtered == 0 then
		local emptyMsg = if self._roomsSubTab == "own"
			then "You have not created any rooms yet.\nClick 'Create Own Room' above to build one!"
			elseif self._roomsSubTab == "favourites" then "No favourite rooms yet.\nSelect any room and click '+ Fav' to save it here."
			else "No guest rooms matched your search."
		local emptyLbl = ClassicTheme.createLabel(
			self._roomsScroll,
			"EmptyRooms",
			emptyMsg,
			UDim2.fromOffset(292, 42),
			UDim2.fromOffset(8, 14),
			11,
			false,
			NAV_COL.TextMuted,
			Enum.TextXAlignment.Center
		)
		emptyLbl.TextWrapped = true
		emptyLbl:SetAttribute("ZOffset", 8)
		self._roomsScroll.CanvasSize = UDim2.fromOffset(0, 124)
		self._roomsScrollbar.sync()
		return
	end

	for idx, room in filtered do
		local isSelected = self._selectedGuestRoomId == room.roomId
		local occ = room.occupantCount or 0
		local maxU = room.maxUsers or 25
		local isFull = occ >= maxU
		local rowBg = if isSelected
			then NAV_COL.RowSelected
			elseif idx % 2 == 1 then NAV_COL.RowGuestEven
			else NAV_COL.RowGuestOdd

		local row = Instance.new("TextButton")
		row.Name = "GuestRoom_" .. room.roomId
		row.Text = ""
		row.AutoButtonColor = false
		row.Size = UDim2.fromOffset(296, 20)
		row.Position = UDim2.fromOffset(0, y)
		row.BackgroundColor3 = rowBg
		row.BorderSizePixel = 0
		row:SetAttribute("ZOffset", 7)
		addCorner(row, 3)
		if isSelected then
			addStroke(row, Color3.fromRGB(48, 86, 118), 1, 3)
		end
		row.Parent = self._roomsScroll

		local roomLabel = room.name or room.roomId
		if self._roomsSubTab == "search" and room.ownerName ~= nil and room.ownerName ~= "" then
			roomLabel = roomLabel .. "  (" .. room.ownerName .. ")"
		end
		local nameLbl = ClassicTheme.createLabel(
			row,
			"Name",
			roomLabel,
			UDim2.fromOffset(212, 20),
			UDim2.fromOffset(6, 0),
			11,
			isSelected,
			NAV_COL.TextDark
		)
		nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
		nameLbl:SetAttribute("ZOffset", 8)

		-- Real Sulake tiny lock icon (lock_doorbell / lock_password 6x7) right of room title!
		if room.accessMode == "doorbell" or room.accessMode == "password" then
			local lockKey = if room.accessMode == "password" then "lock_password" else "lock_doorbell"
			local lockIcon = Instance.new("ImageLabel")
			lockIcon.Name = "LockIcon"
			lockIcon.Size = UDim2.fromOffset(6, 7)
			lockIcon.Position = UDim2.fromOffset(224, 6)
			lockIcon.BackgroundTransparency = 1
			lockIcon:SetAttribute("ZOffset", 8)
			RealV7SpriteCache.applySprite(lockIcon, "ui_chrome", lockKey)
			lockIcon.Parent = row
		elseif occ > 0 then
			local cntLbl = ClassicTheme.createLabel(
				row,
				"Count",
				string.format("%d/%d", occ, maxU),
				UDim2.fromOffset(30, 20),
				UDim2.fromOffset(215, 0),
				10,
				false,
				NAV_COL.TextMuted,
				Enum.TextXAlignment.Right
			)
			cntLbl:SetAttribute("ZOffset", 8)
		end

		-- Right rounded "Go" pill (exact reference!)
		local goBg = if isFull then NAV_COL.BadgeFull else getOccupancyColor(occ, maxU, NAV_COL.BadgeGoNeutral)
		local goTxtCol = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
		local goBtn = Instance.new("TextButton")
		goBtn.Name = "GoBtn"
		goBtn.AutoButtonColor = false
		goBtn.Size = UDim2.fromOffset(40, 16)
		goBtn.Position = UDim2.fromOffset(252, 2)
		goBtn.BackgroundColor3 = goBg
		goBtn.BorderSizePixel = 0
		goBtn.Font = Enum.Font.SourceSansBold
		goBtn.TextSize = 11
		goBtn.TextColor3 = goTxtCol
		goBtn.Text = if isFull then "Full" else "Go"
		goBtn:SetAttribute("ZOffset", 9)
		addCorner(goBtn, 4)
		goBtn.Parent = row

		row.MouseButton1Click:Connect(function()
			self._selectedGuestRoomId = room.roomId
			self._showBottomInfo = true
			refreshBottomInfo(self)
			rebuildRoomsList(self)
		end)

		goBtn.MouseButton1Click:Connect(function()
			self._selectedGuestRoomId = room.roomId
			self._showBottomInfo = true
			refreshBottomInfo(self)
			self._callbacks.onEnterRoom(room.roomId)
		end)

		y += 22
	end

	self._roomsScroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 4, self._roomsScroll.Size.Y.Offset))
	self._roomsScrollbar.sync()
end

local function refreshCreateSelectors(self: NavigatorState)
	for mId, btn in self._modelButtons do
		local active = (mId == self._selectedModelId)
		btn.BackgroundColor3 = if active then ClassicTheme.Colors.TitleBarBg else NAV_COL.ButtonBg
		btn.TextColor3 = if active then NAV_COL.TextWhite else NAV_COL.TextDark
	end
	for cap, btn in self._capButtons do
		local active = (cap == self._selectedCap)
		btn.BackgroundColor3 = if active then ClassicTheme.Colors.TitleBarBg else NAV_COL.ButtonBg
		btn.TextColor3 = if active then NAV_COL.TextWhite else NAV_COL.TextDark
	end
end

local function refreshRoomsSubView(self: NavigatorState)
	local isSearch = self._roomsSubTab == "search"
	local isOwn = self._roomsSubTab == "own"
	local isFav = self._roomsSubTab == "favourites"

	self._subTabSearchBtn.BackgroundColor3 = if isSearch then NAV_COL.SubTabActive else NAV_COL.SubTabInactive
	self._subTabSearchSeam.Visible = isSearch
	self._subTabOwnBtn.BackgroundColor3 = if isOwn then NAV_COL.SubTabActive else NAV_COL.SubTabInactive
	self._subTabOwnSeam.Visible = isOwn
	self._subTabFavBtn.BackgroundColor3 = if isFav then NAV_COL.SubTabActive else NAV_COL.SubTabInactive
	self._subTabFavSeam.Visible = isFav

	if self._creatingRoom then
		self._ownCreateBanner.Visible = false
		self._searchBarFrame.Visible = false
		self._favHintFrame.Visible = false
		self._roomsListCard.Visible = false
		self._createPanel.Visible = true
		return
	end

	self._createPanel.Visible = false
	self._roomsListCard.Visible = true
	self._ownCreateBanner.Visible = isOwn
	self._searchBarFrame.Visible = isSearch
	self._favHintFrame.Visible = isFav

	if isOwn then
		self._roomsListCard.Position = UDim2.fromOffset(8, 56)
		self._roomsListCard.Size = UDim2.fromOffset(330, 156)
		self._roomsScroll.Size = UDim2.fromOffset(300, 130)
		self._roomsScrollbar.track.Parent.Size = UDim2.fromOffset(17, 130)
		self._roomsListHeader.Text = "Your Rooms."
		self._roomsHideFullBtn.Visible = false
	elseif isSearch then
		self._roomsListCard.Position = UDim2.fromOffset(8, 38)
		self._roomsListCard.Size = UDim2.fromOffset(330, 174)
		self._roomsScroll.Size = UDim2.fromOffset(300, 148)
		self._roomsScrollbar.track.Parent.Size = UDim2.fromOffset(17, 148)
		self._roomsListHeader.Text = if self._searchQuery ~= "" then "Search Results" else "Popular Guest Rooms"
		self._roomsHideFullBtn.Visible = true
	else
		self._roomsListCard.Position = UDim2.fromOffset(8, 32)
		self._roomsListCard.Size = UDim2.fromOffset(330, 180)
		self._roomsScroll.Size = UDim2.fromOffset(300, 154)
		self._roomsScrollbar.track.Parent.Size = UDim2.fromOffset(17, 154)
		self._roomsListHeader.Text = "Favourite Rooms."
		self._roomsHideFullBtn.Visible = false
	end

	rebuildRoomsList(self)
end

local function refreshAll(self: NavigatorState)
	local isPublic = self._mainTab == "public"

	-- Primary tab visual states (exact 2005-2006 color vs monochrome icons!)
	self._pubTabBtn.BackgroundColor3 = if isPublic then NAV_COL.TabActive else NAV_COL.TabInactive
	self._pubTabSeam.Visible = isPublic
	self._pubTabBottomBorder.Visible = not isPublic
	local pubIconKey = if isPublic then "nav_ico_act_pr" else "nav_ico_pr"
	RealV7SpriteCache.applySprite(self._pubTabIcon, "ui_chrome", pubIconKey)

	self._roomsTabBtn.BackgroundColor3 = if not isPublic then NAV_COL.TabActive else NAV_COL.TabInactive
	self._roomsTabSeam.Visible = not isPublic
	self._roomsTabBottomBorder.Visible = isPublic
	local roomsIconKey = if not isPublic then "nav_ico_act_gr" else "nav_ico_gr"
	RealV7SpriteCache.applySprite(self._roomsTabIcon, "ui_chrome", roomsIconKey)

	-- Hide Full Rooms label sync
	local hideLabel = if self._hideFullRooms then "Show Full Rooms" else "Hide Full Rooms"
	self._publicHideFullBtn.Text = hideLabel
	self._roomsHideFullBtn.Text = hideLabel

	self._publicView.Visible = isPublic
	self._roomsView.Visible = not isPublic

	if isPublic then
		rebuildPublicList(self)
	else
		refreshRoomsSubView(self)
	end
	refreshBottomInfo(self)
end

function NavigatorWindow.new(
	windowManager: WindowManager.WindowManagerInstance,
	callbacks: NavigatorCallbacks
): NavigatorInstance
	-- Exact classic Hotel Navigator proportions: 374x446 window (body is 362x414)
	local win = windowManager:createWindow("navigator", "Hotel Navigator", 374, 446, 344, 48)
	local body = win.body

	-- =========================================================================
	-- 1. TOP PRIMARY TABS ("Public Spaces" & "Rooms")
	-- =========================================================================
	local pubTabBtn = Instance.new("TextButton")
	pubTabBtn.Name = "TabPublicSpaces"
	pubTabBtn.Text = ""
	pubTabBtn.AutoButtonColor = false
	pubTabBtn.Size = UDim2.fromOffset(179, 49)
	pubTabBtn.Position = UDim2.fromOffset(0, 0)
	pubTabBtn.BackgroundColor3 = NAV_COL.TabActive
	pubTabBtn.BorderSizePixel = 0
	pubTabBtn:SetAttribute("ZOffset", 4)
	addCorner(pubTabBtn, 7)
	addStroke(pubTabBtn, NAV_COL.BorderDark, 1, 7)
	pubTabBtn.Parent = body

	local pubTabIcon = Instance.new("ImageLabel")
	pubTabIcon.Name = "PubIcon"
	pubTabIcon.Size = UDim2.fromOffset(47, 49)
	pubTabIcon.Position = UDim2.fromOffset(10, 0)
	pubTabIcon.BackgroundTransparency = 1
	pubTabIcon:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(pubTabIcon, "ui_chrome", "nav_ico_act_pr")
	pubTabIcon.Parent = pubTabBtn

	local pubTabLbl = ClassicTheme.createLabel(
		pubTabBtn,
		"PubLabel",
		"Public Spaces",
		UDim2.fromOffset(112, 22),
		UDim2.fromOffset(62, 14),
		13,
		true,
		NAV_COL.TextDark
	)
	pubTabLbl:SetAttribute("ZOffset", 7)

	-- Seamless tab bottom cover (eliminates corner notch where active tab joins main card)
	local pubTabSeam = Instance.new("Frame")
	pubTabSeam.Name = "PubTabSeam"
	pubTabSeam.Size = UDim2.fromOffset(177, 13)
	pubTabSeam.Position = UDim2.fromOffset(1, 40)
	pubTabSeam.BackgroundColor3 = NAV_COL.TabActive
	pubTabSeam.BorderSizePixel = 0
	pubTabSeam:SetAttribute("ZOffset", 6)
	pubTabSeam.Parent = body

	local pubOuterEdge = Instance.new("Frame")
	pubOuterEdge.Size = UDim2.fromOffset(1, 13)
	pubOuterEdge.Position = UDim2.fromOffset(-1, 0)
	pubOuterEdge.BackgroundColor3 = NAV_COL.BorderDark
	pubOuterEdge.BorderSizePixel = 0
	pubOuterEdge:SetAttribute("ZOffset", 6)
	pubOuterEdge.Parent = pubTabSeam

	local pubTabBottomBorder = Instance.new("Frame")
	pubTabBottomBorder.Name = "PubTabBottomBorder"
	pubTabBottomBorder.Size = UDim2.fromOffset(179, 1)
	pubTabBottomBorder.Position = UDim2.fromOffset(0, 45)
	pubTabBottomBorder.BackgroundColor3 = NAV_COL.BorderDark
	pubTabBottomBorder.BorderSizePixel = 0
	pubTabBottomBorder.Visible = false
	pubTabBottomBorder:SetAttribute("ZOffset", 6)
	pubTabBottomBorder.Parent = body

	local roomsTabBtn = Instance.new("TextButton")
	roomsTabBtn.Name = "TabRooms"
	roomsTabBtn.Text = ""
	roomsTabBtn.AutoButtonColor = false
	roomsTabBtn.Size = UDim2.fromOffset(179, 49)
	roomsTabBtn.Position = UDim2.fromOffset(183, 0)
	roomsTabBtn.BackgroundColor3 = NAV_COL.TabInactive
	roomsTabBtn.BorderSizePixel = 0
	roomsTabBtn:SetAttribute("ZOffset", 4)
	addCorner(roomsTabBtn, 7)
	addStroke(roomsTabBtn, NAV_COL.BorderDark, 1, 7)
	roomsTabBtn.Parent = body

	local roomsTabIcon = Instance.new("ImageLabel")
	roomsTabIcon.Name = "RoomsIcon"
	roomsTabIcon.Size = UDim2.fromOffset(38, 41)
	roomsTabIcon.Position = UDim2.fromOffset(22, 4)
	roomsTabIcon.BackgroundTransparency = 1
	roomsTabIcon:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(roomsTabIcon, "ui_chrome", "nav_ico_gr")
	roomsTabIcon.Parent = roomsTabBtn

	local roomsTabLbl = ClassicTheme.createLabel(
		roomsTabBtn,
		"RoomsLabel",
		"Rooms",
		UDim2.fromOffset(100, 22),
		UDim2.fromOffset(70, 14),
		13,
		true,
		NAV_COL.TextDark
	)
	roomsTabLbl:SetAttribute("ZOffset", 7)

	local roomsTabSeam = Instance.new("Frame")
	roomsTabSeam.Name = "RoomsTabSeam"
	roomsTabSeam.Size = UDim2.fromOffset(177, 13)
	roomsTabSeam.Position = UDim2.fromOffset(184, 40)
	roomsTabSeam.BackgroundColor3 = NAV_COL.TabActive
	roomsTabSeam.BorderSizePixel = 0
	roomsTabSeam.Visible = false
	roomsTabSeam:SetAttribute("ZOffset", 6)
	roomsTabSeam.Parent = body

	local roomsOuterEdge = Instance.new("Frame")
	roomsOuterEdge.Size = UDim2.fromOffset(1, 13)
	roomsOuterEdge.Position = UDim2.fromOffset(177, 0)
	roomsOuterEdge.BackgroundColor3 = NAV_COL.BorderDark
	roomsOuterEdge.BorderSizePixel = 0
	roomsOuterEdge:SetAttribute("ZOffset", 6)
	roomsOuterEdge.Parent = roomsTabSeam

	local roomsTabBottomBorder = Instance.new("Frame")
	roomsTabBottomBorder.Name = "RoomsTabBottomBorder"
	roomsTabBottomBorder.Size = UDim2.fromOffset(179, 1)
	roomsTabBottomBorder.Position = UDim2.fromOffset(183, 45)
	roomsTabBottomBorder.BackgroundColor3 = NAV_COL.BorderDark
	roomsTabBottomBorder.BorderSizePixel = 0
	roomsTabBottomBorder:SetAttribute("ZOffset", 6)
	roomsTabBottomBorder.Parent = body

	-- =========================================================================
	-- 2. MAIN #D7DCE0 CONTENT CONTAINER (y = 45..306, height = 261)
	-- =========================================================================
	local mainCard = Instance.new("Frame")
	mainCard.Name = "MainCard"
	mainCard.Size = UDim2.fromOffset(362, 261)
	mainCard.Position = UDim2.fromOffset(0, 45)
	mainCard.BackgroundColor3 = NAV_COL.TabActive
	mainCard.BorderSizePixel = 0
	mainCard:SetAttribute("ZOffset", 5)
	addCorner(mainCard, 6)
	addStroke(mainCard, NAV_COL.BorderDark, 1)
	mainCard.Parent = body

	-- -------------------------------------------------------------------------
	-- 2A. PUBLIC SPACES VIEW
	-- -------------------------------------------------------------------------
	local publicView = Instance.new("Frame")
	publicView.Name = "PublicSpacesView"
	publicView.Size = UDim2.fromScale(1, 1)
	publicView.BackgroundTransparency = 1
	publicView:SetAttribute("ZOffset", 6)
	publicView.Parent = mainCard

	local pubInnerCard = Instance.new("Frame")
	pubInnerCard.Name = "PublicListCard"
	pubInnerCard.Size = UDim2.fromOffset(346, 246)
	pubInnerCard.Position = UDim2.fromOffset(8, 8)
	pubInnerCard.BackgroundColor3 = NAV_COL.ListCardBg
	pubInnerCard.BorderSizePixel = 0
	pubInnerCard:SetAttribute("ZOffset", 6)
	addCorner(pubInnerCard, 6)
	addStroke(pubInnerCard, NAV_COL.BorderDark, 1)
	pubInnerCard.Parent = publicView

	local pubHdr = ClassicTheme.createLabel(
		pubInnerCard,
		"PublicRoomsHeader",
		"Public Rooms",
		UDim2.fromOffset(140, 18),
		UDim2.fromOffset(10, 4),
		12,
		true,
		NAV_COL.TextDark
	)
	pubHdr:SetAttribute("ZOffset", 7)

	local publicHideFullBtn = Instance.new("TextButton")
	publicHideFullBtn.Name = "HideFullRoomsBtn"
	publicHideFullBtn.AutoButtonColor = false
	publicHideFullBtn.Size = UDim2.fromOffset(104, 18)
	publicHideFullBtn.Position = UDim2.fromOffset(234, 4)
	publicHideFullBtn.BackgroundTransparency = 1
	publicHideFullBtn.BorderSizePixel = 0
	publicHideFullBtn.Font = Enum.Font.SourceSans
	publicHideFullBtn.TextSize = 11
	publicHideFullBtn.TextColor3 = NAV_COL.TextDark
	publicHideFullBtn.TextXAlignment = Enum.TextXAlignment.Right
	publicHideFullBtn.Text = "Hide Full Rooms"
	publicHideFullBtn:SetAttribute("ZOffset", 7)
	publicHideFullBtn.Parent = pubInnerCard

	local hideFullUnderline = Instance.new("Frame")
	hideFullUnderline.Size = UDim2.fromOffset(74, 1)
	hideFullUnderline.Position = UDim2.fromOffset(264, 18)
	hideFullUnderline.BackgroundColor3 = NAV_COL.TextDark
	hideFullUnderline.BorderSizePixel = 0
	hideFullUnderline:SetAttribute("ZOffset", 7)
	hideFullUnderline.Parent = pubInnerCard

	local publicScroll = Instance.new("ScrollingFrame")
	publicScroll.Name = "PublicScroll"
	publicScroll.Size = UDim2.fromOffset(316, 216)
	publicScroll.Position = UDim2.fromOffset(6, 24)
	publicScroll.BackgroundTransparency = 1
	publicScroll.BorderSizePixel = 0
	publicScroll.ScrollBarThickness = 0
	publicScroll.CanvasSize = UDim2.fromOffset(0, 220)
	publicScroll:SetAttribute("ZOffset", 7)
	publicScroll.Parent = pubInnerCard

	local publicScrollbar = buildV7Scrollbar(pubInnerCard, "PublicScrollbar", publicScroll, 324, 24, 216, 7)

	-- -------------------------------------------------------------------------
	-- 2B. ROOMS VIEW (Search / Own Room(s) / Favourites + Room-o-Matic)
	-- -------------------------------------------------------------------------
	local roomsView = Instance.new("Frame")
	roomsView.Name = "RoomsView"
	roomsView.Size = UDim2.fromScale(1, 1)
	roomsView.BackgroundTransparency = 1
	roomsView.Visible = false
	roomsView:SetAttribute("ZOffset", 6)
	roomsView.Parent = mainCard

	local function createRoomsSubTab(
		name: string,
		iconKey: string,
		iconW: number,
		iconH: number,
		label: string,
		posX: number,
		width: number
	): (TextButton, Frame)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Size = UDim2.fromOffset(width, 26)
		btn.Position = UDim2.fromOffset(posX, 8)
		btn.BackgroundColor3 = NAV_COL.SubTabInactive
		btn.BorderSizePixel = 0
		btn:SetAttribute("ZOffset", 6)
		addCorner(btn, 5)
		addStroke(btn, NAV_COL.BorderDark, 1, 5)
		btn.Parent = roomsView

		local ico = Instance.new("ImageLabel")
		ico.Name = "Icon"
		ico.Size = UDim2.fromOffset(iconW, iconH)
		ico.Position = UDim2.fromOffset(8, math.floor((24 - iconH) * 0.5))
		ico.BackgroundTransparency = 1
		ico:SetAttribute("ZOffset", 8)
		RealV7SpriteCache.applySprite(ico, "ui_chrome", iconKey)
		ico.Parent = btn

		local lbl = ClassicTheme.createLabel(
			btn,
			"Label",
			label,
			UDim2.fromOffset(width - (iconW + 14), 22),
			UDim2.fromOffset(iconW + 12, 1),
			11,
			true,
			NAV_COL.TextDark
		)
		lbl:SetAttribute("ZOffset", 8)

		local seam = Instance.new("Frame")
		seam.Name = name .. "Seam"
		seam.Size = UDim2.fromOffset(width - 2, 7)
		seam.Position = UDim2.fromOffset(posX + 1, 29)
		seam.BackgroundColor3 = NAV_COL.SubTabActive
		seam.BorderSizePixel = 0
		seam.Visible = false
		seam:SetAttribute("ZOffset", 8)
		seam.Parent = roomsView

		return btn, seam
	end

	local subTabSearchBtn, subTabSearchSeam =
		createRoomsSubTab("SubTabSearch", "nav_ico_act_sr", 14, 14, "Search", 8, 96)
	local subTabOwnBtn, subTabOwnSeam =
		createRoomsSubTab("SubTabOwn", "nav_ico_act_or", 15, 15, "Own Room(s)", 108, 134)
	local subTabFavBtn, subTabFavSeam =
		createRoomsSubTab("SubTabFav", "nav_ico_act_fv", 13, 14, "Favourites", 246, 108)

	local roomsSubCard = Instance.new("Frame")
	roomsSubCard.Name = "RoomsSubCard"
	roomsSubCard.Size = UDim2.fromOffset(346, 222)
	roomsSubCard.Position = UDim2.fromOffset(8, 32)
	roomsSubCard.BackgroundColor3 = NAV_COL.SubTabActive
	roomsSubCard.BorderSizePixel = 0
	roomsSubCard:SetAttribute("ZOffset", 7)
	addCorner(roomsSubCard, 5)
	addStroke(roomsSubCard, NAV_COL.BorderDark, 1)
	roomsSubCard.Parent = roomsView

	-- Own Room(s) Top Create Banner (exact reference: prompt + [Create Own Room] + nav_ico_roomomatic!)
	local ownCreateBanner = Instance.new("Frame")
	ownCreateBanner.Name = "OwnCreateBanner"
	ownCreateBanner.Size = UDim2.fromOffset(330, 50)
	ownCreateBanner.Position = UDim2.fromOffset(8, 4)
	ownCreateBanner.BackgroundTransparency = 1
	ownCreateBanner:SetAttribute("ZOffset", 8)
	ownCreateBanner.Parent = roomsSubCard

	local ownPrompt = ClassicTheme.createLabel(
		ownCreateBanner,
		"CreatePrompt",
		"Here you can create your own room!",
		UDim2.fromOffset(250, 16),
		UDim2.fromOffset(6, 3),
		12,
		false,
		NAV_COL.TextDark
	)
	ownPrompt:SetAttribute("ZOffset", 8)

	local createOwnRoomBtn = createClassicPillButton(
		ownCreateBanner,
		"CreateOwnRoomBtn",
		"Create Own Room",
		UDim2.fromOffset(144, 21),
		UDim2.fromOffset(56, 23),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		9
	)

	local romIcon = Instance.new("ImageLabel")
	romIcon.Name = "RoomOMaticIcon"
	romIcon.Size = UDim2.fromOffset(19, 36)
	romIcon.Position = UDim2.fromOffset(274, 8)
	romIcon.BackgroundTransparency = 1
	romIcon:SetAttribute("ZOffset", 9)
	RealV7SpriteCache.applySprite(romIcon, "ui_chrome", "nav_ico_roomomatic")
	romIcon.Parent = ownCreateBanner

	-- Search sub-tab top bar
	local searchBarFrame = Instance.new("Frame")
	searchBarFrame.Name = "SearchBarFrame"
	searchBarFrame.Size = UDim2.fromOffset(330, 30)
	searchBarFrame.Position = UDim2.fromOffset(8, 6)
	searchBarFrame.BackgroundTransparency = 1
	searchBarFrame.Visible = false
	searchBarFrame:SetAttribute("ZOffset", 8)
	searchBarFrame.Parent = roomsSubCard

	local searchBox = ClassicTheme.createTextBox(
		searchBarFrame,
		"SearchBox",
		"Search room name or owner...",
		UDim2.fromOffset(252, 22),
		UDim2.fromOffset(0, 3)
	)
	searchBox:SetAttribute("ZOffset", 9)

	local searchGoBtn = createClassicPillButton(
		searchBarFrame,
		"SearchGoBtn",
		"Search",
		UDim2.fromOffset(70, 22),
		UDim2.fromOffset(258, 3),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		9
	)

	-- Favourites sub-tab top hint
	local favHintFrame = Instance.new("Frame")
	favHintFrame.Name = "FavHintFrame"
	favHintFrame.Size = UDim2.fromOffset(330, 22)
	favHintFrame.Position = UDim2.fromOffset(8, 6)
	favHintFrame.BackgroundTransparency = 1
	favHintFrame.Visible = false
	favHintFrame:SetAttribute("ZOffset", 8)
	favHintFrame.Parent = roomsSubCard

	local favHintLbl = ClassicTheme.createLabel(
		favHintFrame,
		"FavHint",
		"Click '+ Fav' in the room details card below to add rooms here.",
		UDim2.fromOffset(324, 18),
		UDim2.fromOffset(4, 2),
		11,
		false,
		NAV_COL.TextMuted
	)
	favHintLbl:SetAttribute("ZOffset", 8)

	-- Inner white rounded room list box ("Your Rooms." / "Popular Guest Rooms" / "Favourite Rooms.")
	local roomsListCard = Instance.new("Frame")
	roomsListCard.Name = "RoomsListCard"
	roomsListCard.Size = UDim2.fromOffset(330, 156)
	roomsListCard.Position = UDim2.fromOffset(8, 56)
	roomsListCard.BackgroundColor3 = NAV_COL.ListWhiteBg
	roomsListCard.BorderSizePixel = 0
	roomsListCard:SetAttribute("ZOffset", 8)
	addCorner(roomsListCard, 5)
	addStroke(roomsListCard, NAV_COL.BorderDark, 1)
	roomsListCard.Parent = roomsSubCard

	local roomsListHeader = ClassicTheme.createLabel(
		roomsListCard,
		"RoomsListHeader",
		"Your Rooms.",
		UDim2.fromOffset(180, 18),
		UDim2.fromOffset(8, 3),
		12,
		false,
		NAV_COL.TextDark
	)
	roomsListHeader:SetAttribute("ZOffset", 9)

	local roomsHideFullBtn = Instance.new("TextButton")
	roomsHideFullBtn.Name = "RoomsHideFullBtn"
	roomsHideFullBtn.AutoButtonColor = false
	roomsHideFullBtn.Size = UDim2.fromOffset(102, 16)
	roomsHideFullBtn.Position = UDim2.fromOffset(220, 4)
	roomsHideFullBtn.BackgroundTransparency = 1
	roomsHideFullBtn.BorderSizePixel = 0
	roomsHideFullBtn.Font = Enum.Font.SourceSans
	roomsHideFullBtn.TextSize = 11
	roomsHideFullBtn.TextColor3 = NAV_COL.TextDark
	roomsHideFullBtn.TextXAlignment = Enum.TextXAlignment.Right
	roomsHideFullBtn.Text = "Hide Full Rooms"
	roomsHideFullBtn.Visible = false
	roomsHideFullBtn:SetAttribute("ZOffset", 9)
	roomsHideFullBtn.Parent = roomsListCard

	local roomsScroll = Instance.new("ScrollingFrame")
	roomsScroll.Name = "RoomsScroll"
	roomsScroll.Size = UDim2.fromOffset(300, 130)
	roomsScroll.Position = UDim2.fromOffset(6, 22)
	roomsScroll.BackgroundTransparency = 1
	roomsScroll.BorderSizePixel = 0
	roomsScroll.ScrollBarThickness = 0
	roomsScroll.CanvasSize = UDim2.fromOffset(0, 132)
	roomsScroll:SetAttribute("ZOffset", 9)
	roomsScroll.Parent = roomsListCard

	local roomsScrollbar = buildV7Scrollbar(roomsListCard, "RoomsScrollbar", roomsScroll, 308, 22, 130, 9)

	-- -------------------------------------------------------------------------
	-- 2C. ROOM-O-MATIC CREATE GUEST ROOM VIEW (inside RoomsSubCard)
	-- -------------------------------------------------------------------------
	local createPanel = Instance.new("Frame")
	createPanel.Name = "CreatePanel"
	createPanel.Size = UDim2.fromOffset(330, 210)
	createPanel.Position = UDim2.fromOffset(8, 6)
	createPanel.BackgroundColor3 = NAV_COL.ListWhiteBg
	createPanel.BorderSizePixel = 0
	createPanel.Visible = false
	createPanel:SetAttribute("ZOffset", 9)
	addCorner(createPanel, 5)
	addStroke(createPanel, NAV_COL.BorderDark, 1)
	createPanel.Parent = roomsSubCard

	local crHdr = ClassicTheme.createLabel(
		createPanel,
		"CrHdr",
		"Room-o-Matic: Create Your Own Room",
		UDim2.fromOffset(230, 16),
		UDim2.fromOffset(8, 6),
		12,
		true,
		ClassicTheme.Colors.TitleBarBg
	)
	crHdr:SetAttribute("ZOffset", 10)

	local backCreateBtn = createClassicPillButton(
		createPanel,
		"BackCreateBtn",
		"< Back",
		UDim2.fromOffset(54, 18),
		UDim2.fromOffset(268, 5),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		10
	)
	backCreateBtn.TextSize = 11

	local nmLbl = ClassicTheme.createLabel(createPanel, "NmLbl", "Room Name:", UDim2.fromOffset(100, 14), UDim2.fromOffset(8, 26), 10, true)
	nmLbl:SetAttribute("ZOffset", 10)
	local nameInput = ClassicTheme.createTextBox(createPanel, "NameInput", "My Classic Lounge", UDim2.fromOffset(314, 20), UDim2.fromOffset(8, 40))
	nameInput:SetAttribute("ZOffset", 10)

	local dsLbl = ClassicTheme.createLabel(createPanel, "DsLbl", "Description:", UDim2.fromOffset(100, 14), UDim2.fromOffset(8, 63), 10, true)
	dsLbl:SetAttribute("ZOffset", 10)
	local descInput = ClassicTheme.createTextBox(createPanel, "DescInput", "Come hang out & trade!", UDim2.fromOffset(314, 20), UDim2.fromOffset(8, 77))
	descInput:SetAttribute("ZOffset", 10)

	local flLbl = ClassicTheme.createLabel(createPanel, "FlLbl", "Floorplan:", UDim2.fromOffset(120, 14), UDim2.fromOffset(8, 100), 10, true)
	flLbl:SetAttribute("ZOffset", 10)

	local modelButtons: { [string]: TextButton } = {}
	local modelOrder = { "model_a", "model_b", "model_c" }
	for idx, mId in modelOrder do
		local def = RoomModels[mId]
		local mb = createClassicPillButton(
			createPanel,
			"Model_" .. mId,
			if def ~= nil then def.displayName else mId,
			UDim2.fromOffset(100, 20),
			UDim2.fromOffset(8 + (idx - 1) * 107, 114),
			NAV_COL.ButtonBg,
			NAV_COL.TextDark,
			10
		)
		mb.TextSize = 10
		modelButtons[mId] = mb
	end

	local cpLbl = ClassicTheme.createLabel(createPanel, "CpLbl", "Max Visitors:", UDim2.fromOffset(120, 14), UDim2.fromOffset(8, 138), 10, true)
	cpLbl:SetAttribute("ZOffset", 10)

	local capButtons: { [number]: TextButton } = {}
	for idx, cap in { 10, 25, 50 } do
		local cb = createClassicPillButton(
			createPanel,
			"Cap_" .. tostring(cap),
			tostring(cap) .. " Habbos",
			UDim2.fromOffset(100, 20),
			UDim2.fromOffset(8 + (idx - 1) * 107, 152),
			NAV_COL.ButtonBg,
			NAV_COL.TextDark,
			10
		)
		cb.TextSize = 10
		capButtons[cap] = cb
	end

	local statusLabel = ClassicTheme.createLabel(
		createPanel,
		"Status",
		"",
		UDim2.fromOffset(174, 18),
		UDim2.fromOffset(8, 180),
		10,
		false,
		ClassicTheme.Colors.RedFull
	)
	statusLabel:SetAttribute("ZOffset", 10)

	local submitBtn = createClassicPillButton(
		createPanel,
		"CreateBtn",
		"Create & Enter Room",
		UDim2.fromOffset(138, 22),
		UDim2.fromOffset(184, 178),
		ClassicTheme.Colors.ButtonPrimary,
		NAV_COL.TextWhite,
		10
	)
	submitBtn.TextSize = 11

	-- =========================================================================
	-- 3. BOTTOM INFO / SELECTED ROOM DETAIL PANEL (y = 312..412, height = 100)
	-- =========================================================================
	local infoPanel = Instance.new("Frame")
	infoPanel.Name = "InfoPanel"
	infoPanel.Size = UDim2.fromOffset(362, 100)
	infoPanel.Position = UDim2.fromOffset(0, 312)
	infoPanel.BackgroundColor3 = NAV_COL.TabActive
	infoPanel.BorderSizePixel = 0
	infoPanel:SetAttribute("ZOffset", 5)
	addCorner(infoPanel, 6)
	addStroke(infoPanel, NAV_COL.BorderDark, 1)
	infoPanel.Parent = body

	local infoArtBorder = Instance.new("Frame")
	infoArtBorder.Name = "ArtBorder"
	infoArtBorder.Size = UDim2.fromOffset(59, 69)
	infoArtBorder.Position = UDim2.fromOffset(11, 15)
	infoArtBorder.BackgroundColor3 = Color3.fromRGB(20, 24, 28)
	infoArtBorder.BorderSizePixel = 0
	infoArtBorder.Visible = false
	infoArtBorder:SetAttribute("ZOffset", 6)
	infoArtBorder.Parent = infoPanel

	local infoArt = Instance.new("ImageLabel")
	infoArt.Name = "InfoArt"
	infoArt.Size = UDim2.fromOffset(49, 70)
	infoArt.Position = UDim2.fromOffset(14, 15)
	infoArt.BackgroundTransparency = 1
	infoArt:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(infoArt, "ui_chrome", "nav_bellhop")
	infoArt.Parent = infoPanel

	local infoTitle = ClassicTheme.createLabel(
		infoPanel,
		"InfoTitle",
		"Public Spaces",
		UDim2.fromOffset(254, 16),
		UDim2.fromOffset(76, 15),
		12,
		true,
		NAV_COL.TextDark
	)
	infoTitle.TextTruncate = Enum.TextTruncate.AtEnd
	infoTitle:SetAttribute("ZOffset", 7)

	local infoSubline = ClassicTheme.createLabel(
		infoPanel,
		"InfoSubline",
		"",
		UDim2.fromOffset(264, 14),
		UDim2.fromOffset(76, 30),
		11,
		false,
		NAV_COL.TextDark
	)
	infoSubline.Visible = false
	infoSubline:SetAttribute("ZOffset", 7)

	local infoBody = ClassicTheme.createLabel(
		infoPanel,
		"InfoBody",
		"All the cool places to meet and greet in Habbo Hotel! Find a room you like, click Go and start chatting with your fellow Habbos.",
		UDim2.fromOffset(266, 54),
		UDim2.fromOffset(76, 33),
		11,
		false,
		NAV_COL.TextDark
	)
	infoBody.TextWrapped = true
	infoBody.TextYAlignment = Enum.TextYAlignment.Top
	infoBody:SetAttribute("ZOffset", 7)

	local infoModifyBtn = createClassicPillButton(
		infoPanel,
		"InfoModifyBtn",
		"Modify",
		UDim2.fromOffset(60, 20),
		UDim2.fromOffset(170, 72),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		8
	)
	infoModifyBtn.TextSize = 11
	infoModifyBtn.Visible = false

	local infoFavBtn = createClassicPillButton(
		infoPanel,
		"InfoFavBtn",
		"+ Fav",
		UDim2.fromOffset(52, 20),
		UDim2.fromOffset(236, 72),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		8
	)
	infoFavBtn.TextSize = 11
	infoFavBtn.Visible = false

	local infoGoBtn = createClassicPillButton(
		infoPanel,
		"InfoGoBtn",
		"Go",
		UDim2.fromOffset(54, 20),
		UDim2.fromOffset(296, 72),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		8
	)
	infoGoBtn.TextSize = 11
	infoGoBtn.Visible = false

	-- Authentic 13x13 [X] close button in top-right of bottom info card
	local infoCloseBtn = Instance.new("TextButton")
	infoCloseBtn.Name = "InfoCloseBtn"
	infoCloseBtn.Text = ""
	infoCloseBtn.AutoButtonColor = false
	infoCloseBtn.Size = UDim2.fromOffset(13, 13)
	infoCloseBtn.Position = UDim2.fromOffset(341, 7)
	infoCloseBtn.BackgroundTransparency = 1
	infoCloseBtn.BorderSizePixel = 0
	infoCloseBtn:SetAttribute("ZOffset", 8)
	infoCloseBtn.Parent = infoPanel

	local infoCloseImg = Instance.new("ImageLabel")
	infoCloseImg.Size = UDim2.fromScale(1, 1)
	infoCloseImg.BackgroundTransparency = 1
	infoCloseImg:SetAttribute("ZOffset", 9)
	RealV7SpriteCache.applySprite(infoCloseImg, "ui_chrome", "btn_close_up")
	infoCloseImg.Parent = infoCloseBtn

	-- =========================================================================
	-- STATE & EVENT WIRING
	-- =========================================================================
	local self: NavigatorState = {
		window = win,
		_callbacks = callbacks,
		_mainTab = "public",
		_roomsSubTab = "own",
		_creatingRoom = false,
		_hideFullRooms = false,
		_searchQuery = "",
		_rooms = {},
		_currentRoomId = nil,
		_selectedPublicRoomId = nil,
		_selectedGuestRoomId = nil,
		_expandedCategories = {},
		_favourites = {},
		_showBottomInfo = true,
		_pubTabBtn = pubTabBtn,
		_pubTabIcon = pubTabIcon,
		_pubTabSeam = pubTabSeam,
		_pubTabBottomBorder = pubTabBottomBorder,
		_roomsTabBtn = roomsTabBtn,
		_roomsTabIcon = roomsTabIcon,
		_roomsTabSeam = roomsTabSeam,
		_roomsTabBottomBorder = roomsTabBottomBorder,
		_publicView = publicView,
		_publicHideFullBtn = publicHideFullBtn,
		_publicScroll = publicScroll,
		_publicScrollbar = publicScrollbar,
		_roomsView = roomsView,
		_subTabSearchBtn = subTabSearchBtn,
		_subTabSearchSeam = subTabSearchSeam,
		_subTabOwnBtn = subTabOwnBtn,
		_subTabOwnSeam = subTabOwnSeam,
		_subTabFavBtn = subTabFavBtn,
		_subTabFavSeam = subTabFavSeam,
		_ownCreateBanner = ownCreateBanner,
		_searchBarFrame = searchBarFrame,
		_searchBox = searchBox,
		_favHintFrame = favHintFrame,
		_roomsListCard = roomsListCard,
		_roomsListHeader = roomsListHeader,
		_roomsHideFullBtn = roomsHideFullBtn,
		_roomsScroll = roomsScroll,
		_roomsScrollbar = roomsScrollbar,
		_createPanel = createPanel,
		_selectedModelId = "model_a",
		_selectedCap = 25,
		_modelButtons = modelButtons,
		_capButtons = capButtons,
		_nameInput = nameInput,
		_descInput = descInput,
		_statusLabel = statusLabel,
		_infoPanel = infoPanel,
		_infoArt = infoArt,
		_infoArtBorder = infoArtBorder,
		_infoTitle = infoTitle,
		_infoSubline = infoSubline,
		_infoBody = infoBody,
		_infoModifyBtn = infoModifyBtn,
		_infoFavBtn = infoFavBtn,
		_infoGoBtn = infoGoBtn,
		_infoCloseBtn = infoCloseBtn,
	}

	pubTabBtn.MouseButton1Click:Connect(function()
		self._mainTab = "public"
		self._creatingRoom = false
		self._showBottomInfo = true
		refreshAll(self)
	end)

	roomsTabBtn.MouseButton1Click:Connect(function()
		self._mainTab = "rooms"
		self._creatingRoom = false
		self._showBottomInfo = true
		refreshAll(self)
	end)

	local function toggleHideFull()
		self._hideFullRooms = not self._hideFullRooms
		refreshAll(self)
	end
	publicHideFullBtn.MouseButton1Click:Connect(toggleHideFull)
	roomsHideFullBtn.MouseButton1Click:Connect(toggleHideFull)

	subTabSearchBtn.MouseButton1Click:Connect(function()
		self._roomsSubTab = "search"
		self._creatingRoom = false
		self._showBottomInfo = true
		refreshAll(self)
	end)
	subTabOwnBtn.MouseButton1Click:Connect(function()
		self._roomsSubTab = "own"
		self._creatingRoom = false
		self._showBottomInfo = true
		refreshAll(self)
	end)
	subTabFavBtn.MouseButton1Click:Connect(function()
		self._roomsSubTab = "favourites"
		self._creatingRoom = false
		self._showBottomInfo = true
		refreshAll(self)
	end)

	createOwnRoomBtn.MouseButton1Click:Connect(function()
		self._creatingRoom = true
		refreshRoomsSubView(self)
	end)
	backCreateBtn.MouseButton1Click:Connect(function()
		self._creatingRoom = false
		refreshRoomsSubView(self)
	end)

	searchBox:GetPropertyChangedSignal("Text"):Connect(function()
		self._searchQuery = searchBox.Text
		if self._mainTab == "rooms" and self._roomsSubTab == "search" then
			refreshRoomsSubView(self)
		end
	end)
	searchGoBtn.MouseButton1Click:Connect(function()
		self._searchQuery = searchBox.Text
		callbacks.onRefresh()
		refreshRoomsSubView(self)
	end)

	for mId, btn in modelButtons do
		btn.MouseButton1Click:Connect(function()
			self._selectedModelId = mId
			refreshCreateSelectors(self)
		end)
	end
	for cap, btn in capButtons do
		btn.MouseButton1Click:Connect(function()
			self._selectedCap = cap
			refreshCreateSelectors(self)
		end)
	end

	submitBtn.MouseButton1Click:Connect(function()
		local rName = string.match(nameInput.Text, "^%s*(.-)%s*$") or ""
		if #rName < 2 then
			statusLabel.Text = "Enter a name (2+ chars)."
			return
		end
		statusLabel.Text = ""
		callbacks.onCreateRoom(rName, descInput.Text, self._selectedModelId, self._selectedCap)
		nameInput.Text = ""
		descInput.Text = ""
		self._creatingRoom = false
		self._roomsSubTab = "own"
		refreshAll(self)
	end)

	infoGoBtn.MouseButton1Click:Connect(function()
		local rid = if self._mainTab == "public" then self._selectedPublicRoomId else self._selectedGuestRoomId
		if rid ~= nil then
			callbacks.onEnterRoom(rid)
		end
	end)

	infoModifyBtn.MouseButton1Click:Connect(function()
		if self._selectedGuestRoomId ~= nil and callbacks.onModifyRoom ~= nil then
			callbacks.onModifyRoom(self._selectedGuestRoomId)
		end
	end)

	infoFavBtn.MouseButton1Click:Connect(function()
		local rid = if self._mainTab == "public" then self._selectedPublicRoomId else self._selectedGuestRoomId
		if rid ~= nil then
			self._favourites[rid] = if self._favourites[rid] then nil else true
			refreshBottomInfo(self)
			if self._mainTab == "rooms" and self._roomsSubTab == "favourites" then
				rebuildRoomsList(self)
			end
		end
	end)

	infoCloseBtn.MouseButton1Down:Connect(function()
		RealV7SpriteCache.applySprite(infoCloseImg, "ui_chrome", "btn_close_down")
	end)
	infoCloseBtn.MouseButton1Up:Connect(function()
		RealV7SpriteCache.applySprite(infoCloseImg, "ui_chrome", "btn_close_up")
	end)
	infoCloseBtn.MouseButton1Click:Connect(function()
		if self._mainTab == "public" and self._selectedPublicRoomId ~= nil then
			self._selectedPublicRoomId = nil
			refreshAll(self)
		elseif self._mainTab == "rooms" and self._selectedGuestRoomId ~= nil then
			self._selectedGuestRoomId = nil
			refreshAll(self)
		else
			self._showBottomInfo = false
			refreshBottomInfo(self)
		end
	end)

	refreshCreateSelectors(self)
	refreshAll(self)

	setmetatable(self :: any, NavigatorWindow)
	return (self :: any) :: NavigatorInstance
end

function NavigatorWindow.setRooms(self: NavigatorState, rooms: { any }, currentRoomId: string?)
	self._rooms = rooms
	self._currentRoomId = currentRoomId
	if not self._creatingRoom then
		refreshAll(self)
	end
end

function NavigatorWindow.setMainTab(self: NavigatorState, tab: NavigatorMainTab)
	self._mainTab = tab
	self._creatingRoom = false
	self._showBottomInfo = true
	refreshAll(self)
end

function NavigatorWindow.setRoomsSubTab(self: NavigatorState, subTab: NavigatorRoomsSubTab)
	self._mainTab = "rooms"
	self._roomsSubTab = subTab
	self._creatingRoom = false
	self._showBottomInfo = true
	refreshAll(self)
end

function NavigatorWindow.toggleCategory(self: NavigatorState, categoryId: string)
	self._expandedCategories[categoryId] = not (self._expandedCategories[categoryId] == true)
	if self._mainTab == "public" then
		rebuildPublicList(self)
	end
end

function NavigatorWindow.toggleFavourite(self: NavigatorState, roomId: string): boolean
	local nextVal = not (self._favourites[roomId] == true)
	self._favourites[roomId] = if nextVal then true else nil
	refreshAll(self)
	return nextVal
end

function NavigatorWindow.getActiveMainTab(self: NavigatorState): NavigatorMainTab
	return self._mainTab
end

function NavigatorWindow.getActiveRoomsSubTab(self: NavigatorState): NavigatorRoomsSubTab
	return self._roomsSubTab
end

function NavigatorWindow.show(self: NavigatorState)
	self._showBottomInfo = true
	self.window:show()
	self._callbacks.onRefresh()
end

function NavigatorWindow.toggle(self: NavigatorState)
	if self.window:isVisible() then
		self.window:hide()
	else
		NavigatorWindow.show(self)
	end
end

return NavigatorWindow
