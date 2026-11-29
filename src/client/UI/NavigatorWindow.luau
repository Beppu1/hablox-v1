--!strict
--[[
	NavigatorWindow.luau
	1:1 Authentic 2005-2006 Habbo Hotel Navigator (hh_navigator.cst).
	Pixel-matched to native 720x540 Habbo Shockwave references:
	- Window: "Hotel Navigator" (362x443, `Win_navigator`) in classic steel-blue dotted titlebar chrome
	- Top Primary Tabs (2 rounded tabs over #6794A7 frame):
	  1. "Public Spaces" (`nav_ico_act_pr` / `nav_ico_pr`, 47x49)
	  2. "Guest Rooms" (`nav_ico_act_gr` / `nav_ico_gr`, 38x41)
	- Guest Rooms Tab:
	  - 3 Sub-Tabs (`Search`, `Own Room(s)`, `Favourite Rooms`) with monochrome (`nav_ico_*`) &
	    active color (`nav_ico_act_*`) icons
	  - Action Strip: `◄◄ Hotel view` (returns to Hotel View) / `◄◄ Guest Rooms` + underlined `Hide Full Rooms`
	  - Default Categories View: #EFEFEF card with bold "Guest Rooms" + 9 collapsible rounded-pill categories
	    (`Staff HQ`, `Restaurant, Bar & Night Club Rooms`, `Trade floor`, `Chill, Chat & Discussion Rooms`,
	    `Hair Salons & Modelling Rooms`, `Maze & Theme Park Rooms`, `Gaming & Race Rooms`,
	    `Help Centre Rooms`, `Miscellaneous`) with white `+`, underlined `Open`, white `▸▸▸`,
	    #C0C0C0 silver when empty & #63C07F green when populated
	  - Search / Own Room(s) (with `nav_ico_roomomatic` teleporter & Create Own Room + Room-o-Matic) /
	    Favourite Rooms sub-views with lock icons (`lock_doorbell`/`lock_password`) & `[Go]` pills
	  - Bottom #D4DDE1 Info Panel: `nav_guest_couple` (55x57) + classic Guest Rooms copy by default, or
	    selected room detail card (`door_open`/`door_closed`/`door_password`, `[Modify]`, `[Fav]`, `[Go]`, `[X]`)
	- Public Spaces Tab:
	  - Action Strip (`◄◄ Hotel view` + `Hide Full Rooms`) + #EFEFEF card with Welcome Lounge & 8 color-coded
	    collapsible Public Space categories + bottom `nav_bellhop` (49x70) / `thumb_*` (57x67) info card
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
	onHotelView: (() -> ())?,
	localUserId: number?,
	localUserName: string?,
}

export type NavigatorMainTab = "public" | "rooms"
export type NavigatorRoomsSubTab = "categories" | "search" | "own" | "favourites"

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
	hide: (self: NavigatorInstance) -> (),
	isOpen: (self: NavigatorInstance) -> boolean,
	toggle: (self: NavigatorInstance) -> (),
}

type PublicCategoryDef = {
	id: string,
	label: string,
	color: Color3,
	roomIds: { string },
}

type GuestCategoryDef = {
	id: string,
	label: string,
	keywords: { string },
}

type ScrollbarWidget = {
	bar: Frame,
	scroll: ScrollingFrame,
	track: Frame,
	thumb: Frame,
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
	_expandedGuestCats: { [string]: boolean },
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
	-- Public Spaces view
	_publicView: Frame,
	_publicHideFullBtn: TextButton,
	_publicScroll: ScrollingFrame,
	_publicScrollbar: ScrollbarWidget,
	-- Guest Rooms view
	_roomsView: Frame,
	_subTabSearchBtn: TextButton,
	_subTabSearchIcon: ImageLabel,
	_subTabOwnBtn: TextButton,
	_subTabOwnIcon: ImageLabel,
	_subTabFavBtn: TextButton,
	_subTabFavIcon: ImageLabel,
	_roomsActionLeftBtn: TextButton,
	_roomsHideFullBtn: TextButton,
	_ownCreateBanner: Frame,
	_searchBarFrame: Frame,
	_searchBox: TextBox,
	_favHintFrame: Frame,
	_roomsListCard: Frame,
	_roomsListHeader: TextLabel,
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
	-- Bottom info / detail panel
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

-- Exact classic 2005-2006 Habbo Hotel Navigator RGB palette (sampled directly from 720x540 reference)
local NAV_COL = table.freeze({
	TabActive = Color3.fromRGB(212, 221, 225), -- #D4DDE1
	TabInactive = Color3.fromRGB(136, 173, 189), -- #88ADBD
	SubTabActive = Color3.fromRGB(239, 239, 239), -- #EFEFEF
	SubTabInactive = Color3.fromRGB(136, 173, 189), -- #88ADBD
	ListCardBg = Color3.fromRGB(239, 239, 239), -- #EFEFEF
	ListWhiteBg = Color3.fromRGB(245, 245, 245), -- #F5F5F5
	RowNeutral = Color3.fromRGB(218, 218, 218), -- #DADADA
	RowGuestEven = Color3.fromRGB(229, 229, 229), -- #E5E5E5
	RowGuestOdd = Color3.fromRGB(240, 240, 240), -- #F0F0F0
	RowSelected = Color3.fromRGB(194, 214, 228), -- #C2D6E4
	PillGreen = Color3.fromRGB(99, 192, 127), -- #63C07F (some players)
	PillYellow = Color3.fromRGB(230, 198, 64), -- #E6C640 (almost full >= 70%)
	PillCoral = Color3.fromRGB(233, 126, 82), -- #E97E52
	PillRed = Color3.fromRGB(204, 51, 51), -- #CC3333 (full 100%)
	PillSilver = Color3.fromRGB(192, 192, 192), -- #C0C0C0 (empty 0 players)
	BadgeFull = Color3.fromRGB(204, 51, 51), -- #CC3333 (full red)
	BadgeGoNeutral = Color3.fromRGB(192, 192, 192), -- #C0C0C0 (empty gray)
	ActionLink = Color3.fromRGB(59, 98, 115), -- #3B6273 ("◄◄ Hotel view")
	HideFullLink = Color3.fromRGB(107, 126, 138), -- #6B7E8A ("Hide Full Rooms")
	ButtonBg = Color3.fromRGB(242, 242, 242), -- #F2F2F2
	BorderDark = Color3.fromRGB(24, 24, 24),
	TextDark = Color3.fromRGB(17, 17, 17),
	TextMuted = Color3.fromRGB(70, 78, 86),
	TextWhite = Color3.fromRGB(255, 255, 255),
	ScrollTrack = Color3.fromRGB(232, 234, 236),
	ScrollThumb = Color3.fromRGB(252, 252, 252),
})

-- Exact Public Spaces category order & colors
local PUBLIC_CATEGORIES: { PublicCategoryDef } = {
	{ id = "entertainment", label = "Entertainment", color = NAV_COL.PillYellow, roomIds = { "pub_theatredrome" } },
	{ id = "outside", label = "Outside Spaces", color = NAV_COL.PillCoral, roomIds = { "pub_sun_terrace" } },
	{ id = "games", label = "Games", color = NAV_COL.PillGreen, roomIds = {} },
	{ id = "cafes", label = "Cafes", color = NAV_COL.PillYellow, roomIds = { "pub_cafe_ole" } },
	{ id = "habbo_club", label = "Habbo Club", color = NAV_COL.PillSilver, roomIds = {} },
	{ id = "restaurants", label = "Restaurants", color = NAV_COL.PillGreen, roomIds = {} },
	{ id = "dance_clubs", label = "Dance Clubs & Pubs", color = NAV_COL.PillGreen, roomIds = { "pub_club_massiva" } },
	{ id = "hallways", label = "Habbo Hallways", color = NAV_COL.PillGreen, roomIds = {} },
}

-- Exact 9 Classic Habbo Guest Room Categories (in exact reference order!)
local GUEST_CATEGORIES: { GuestCategoryDef } = {
	{ id = "staff_hq", label = "Staff HQ", keywords = { "staff", "hq", "mod", "office" } },
	{
		id = "restaurants",
		label = "Restaurant, Bar & Night Club Rooms",
		keywords = { "bar", "club", "pub", "cafe", "restaurant", "diner", "disco" },
	},
	{ id = "trade", label = "Trade floor", keywords = { "trade", "shop", "rare", "furni", "casino", "market" } },
	{
		id = "chill",
		label = "Chill, Chat & Discussion Rooms",
		keywords = { "chill", "chat", "lounge", "hang", "talk", "meet", "room" },
	},
	{
		id = "salons",
		label = "Hair Salons & Modelling Rooms",
		keywords = { "salon", "hair", "model", "fashion", "runway" },
	},
	{ id = "maze", label = "Maze & Theme Park Rooms", keywords = { "maze", "park", "tele", "quest", "coaster" } },
	{ id = "gaming", label = "Gaming & Race Rooms", keywords = { "game", "race", "falling", "kick", "wobble", "battle" } },
	{ id = "help", label = "Help Centre Rooms", keywords = { "help", "centre", "center", "guide", "welcome" } },
	{ id = "misc", label = "Miscellaneous", keywords = {} },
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
	btn.TextSize = 11
	btn.TextColor3 = textColor or NAV_COL.TextDark
	btn.Text = text
	btn:SetAttribute("ZOffset", zOff)
	addCorner(btn, 4)
	addStroke(btn, NAV_COL.BorderDark, 1, 4)
	btn.Parent = parent
	return btn
end

-- Strict Habbo occupancy color coding:
-- Empty (0) -> Gray | Some players (1..69%) -> Green | Almost full (70..99%) -> Yellow | Full (100%) -> Red
local function getOccupancyColor(occ: number, maxU: number, _fallback: Color3?): Color3
	if occ <= 0 then
		return NAV_COL.PillSilver
	end
	if maxU > 0 then
		local ratio = occ / maxU
		if ratio >= 1 then
			return NAV_COL.PillRed
		elseif ratio >= 0.70 then
			return NAV_COL.PillYellow
		end
	end
	return NAV_COL.PillGreen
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

local function classifyGuestCategory(room: any): string
	local haystack = string.lower((room.name or "") .. " " .. (room.description or ""))
	for _, cat in GUEST_CATEGORIES do
		for _, kw in cat.keywords do
			if string.find(haystack, kw, 1, true) ~= nil then
				return cat.id
			end
		end
	end
	return "chill"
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
	bar.Size = UDim2.fromOffset(16, height)
	bar.Position = UDim2.fromOffset(posX, posY)
	bar.BackgroundColor3 = NAV_COL.ScrollTrack
	bar.BorderSizePixel = 0
	bar:SetAttribute("ZOffset", zOff)
	addCorner(bar, 7)
	addStroke(bar, NAV_COL.BorderDark, 1)
	bar.Parent = parent

	local upBtn = Instance.new("TextButton")
	upBtn.Name = "ScrollUp"
	upBtn.Text = ""
	upBtn.Size = UDim2.fromOffset(14, 14)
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
	downBtn.Size = UDim2.fromOffset(14, 14)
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
	track.Size = UDim2.new(0, 14, 1, -32)
	track.Position = UDim2.fromOffset(1, 16)
	track.BackgroundColor3 = NAV_COL.ScrollTrack
	track.BorderSizePixel = 0
	track:SetAttribute("ZOffset", zOff + 1)
	track.Parent = bar

	local thumb = Instance.new("Frame")
	thumb.Name = "Thumb"
	thumb.Size = UDim2.fromOffset(14, 24)
	thumb.Position = UDim2.fromOffset(0, 0)
	thumb.BackgroundColor3 = NAV_COL.ScrollThumb
	thumb.BorderSizePixel = 1
	thumb.BorderColor3 = Color3.fromRGB(90, 96, 102)
	thumb:SetAttribute("ZOffset", zOff + 2)
	thumb.Parent = track

	local grip = Instance.new("ImageLabel")
	grip.Name = "Grip"
	grip.Size = UDim2.fromOffset(14, 14)
	grip.Position = UDim2.new(0, 0, 0.5, -7)
	grip.BackgroundTransparency = 1
	grip:SetAttribute("ZOffset", zOff + 3)
	RealV7SpriteCache.applySprite(grip, "ui_chrome", "scroll_lift")
	grip.Parent = thumb

	local widget: ScrollbarWidget = {
		bar = bar,
		scroll = scroll,
		track = track,
		thumb = thumb,
		sync = function() end,
	}

	local function syncThumb()
		local curTrackH = math.max(18, bar.Size.Y.Offset - 32)
		local canvasH = math.max(1, scroll.CanvasSize.Y.Offset)
		local viewH = math.max(1, scroll.Size.Y.Offset)
		local maxScroll = math.max(0, canvasH - viewH)
		if maxScroll <= 0 then
			thumb.Size = UDim2.fromOffset(14, math.min(curTrackH, 24))
			thumb.Position = UDim2.fromOffset(0, 0)
			return
		end
		local curPosY = if scroll.CanvasPosition ~= nil then scroll.CanvasPosition.Y else 0
		local thumbH = math.clamp(math.floor((viewH / canvasH) * curTrackH), 18, curTrackH)
		local ratio = math.clamp(curPosY / maxScroll, 0, 1)
		local thumbY = math.floor(ratio * (curTrackH - thumbH))
		thumb.Size = UDim2.fromOffset(14, thumbH)
		thumb.Position = UDim2.fromOffset(0, thumbY)
	end
	widget.sync = syncThumb

	upBtn.MouseButton1Click:Connect(function()
		local curPosY = if scroll.CanvasPosition ~= nil then scroll.CanvasPosition.Y else 0
		scroll.CanvasPosition = Vector2.new(0, math.max(0, curPosY - 40))
		syncThumb()
	end)
	downBtn.MouseButton1Click:Connect(function()
		local curPosY = if scroll.CanvasPosition ~= nil then scroll.CanvasPosition.Y else 0
		local maxScroll = math.max(0, scroll.CanvasSize.Y.Offset - scroll.Size.Y.Offset)
		scroll.CanvasPosition = Vector2.new(0, math.min(maxScroll, curPosY + 40))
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
			local thumbKey = getRoomThumbKey(selRoom.roomId)
			self._infoArt.Size = UDim2.fromOffset(57, 67)
			self._infoArt.Position = UDim2.fromOffset(12, 15)
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", thumbKey)
			self._infoArtBorder.Visible = true
			self._infoArtBorder.Size = UDim2.fromOffset(59, 69)
			self._infoArtBorder.Position = UDim2.fromOffset(11, 14)

			local occ = selRoom.occupantCount or 0
			local maxU = selRoom.maxUsers or 50
			local isFull = occ >= maxU
			self._infoTitle.Position = UDim2.fromOffset(78, 10)
			self._infoTitle.Size = UDim2.fromOffset(240, 14)
			self._infoTitle.Text = selRoom.name or "Public Space"

			self._infoSubline.Visible = true
			self._infoSubline.Position = UDim2.fromOffset(78, 25)
			self._infoSubline.Size = UDim2.fromOffset(244, 13)
			self._infoSubline.Text = string.format("(%d/%d)  Public Space", occ, maxU)

			self._infoBody.Position = UDim2.fromOffset(78, 40)
			self._infoBody.Size = UDim2.fromOffset(258, 28)
			self._infoBody.Text = if selRoom.description ~= nil and selRoom.description ~= ""
				then selRoom.description
				else "Meet and greet with your fellow Habbos!"

			self._infoModifyBtn.Visible = false
			self._infoFavBtn.Visible = true
			local isFav = self._favourites[selRoom.roomId] == true
			self._infoFavBtn.Text = if isFav then "★ Fav" else "+ Fav"
			self._infoFavBtn.Position = UDim2.fromOffset(218, 70)

			self._infoGoBtn.Visible = true
			self._infoGoBtn.Text = if isFull then "Full" else "Go"
			self._infoGoBtn.BackgroundColor3 = if isFull then NAV_COL.BadgeFull else NAV_COL.ButtonBg
			self._infoGoBtn.TextColor3 = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
		else
			-- Default Public Spaces info card: Habbo Traffic Light Bellhop (49x70)
			self._infoArt.Size = UDim2.fromOffset(49, 70)
			self._infoArt.Position = UDim2.fromOffset(14, 14)
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", "nav_bellhop")
			self._infoArtBorder.Visible = false

			self._infoTitle.Position = UDim2.fromOffset(74, 14)
			self._infoTitle.Size = UDim2.fromOffset(246, 14)
			self._infoTitle.Text = "Public Spaces"

			self._infoSubline.Visible = false
			self._infoBody.Position = UDim2.fromOffset(74, 30)
			self._infoBody.Size = UDim2.fromOffset(260, 56)
			self._infoBody.Text =
				"All the cool places to meet and greet in Habbo Hotel! Find a room you like, click Go and start chatting with your fellow Habbos."

			self._infoModifyBtn.Visible = false
			self._infoFavBtn.Visible = false
			self._infoGoBtn.Visible = false
		end
	else
		local selRoom = findRoomById(self, self._selectedGuestRoomId)
		self._infoArtBorder.Visible = false
		if selRoom ~= nil then
			local doorKey, dw, dh = getDoorSpriteKey(selRoom.accessMode)
			self._infoArt.Size = UDim2.fromOffset(dw, dh)
			self._infoArt.Position = UDim2.fromOffset(if dw <= 34 then 18 else 10, math.floor((98 - dh) * 0.5))
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", doorKey)

			local occ = selRoom.occupantCount or 0
			local maxU = selRoom.maxUsers or 25
			local isFull = occ >= maxU
			local ownerStr = selRoom.ownerName or "Habbo"
			local ownedByMe = isRoomOwnedByLocal(self, selRoom)

			self._infoTitle.Position = UDim2.fromOffset(66, 10)
			self._infoTitle.Size = UDim2.fromOffset(252, 14)
			self._infoTitle.Text = selRoom.name or "Guest Room"

			self._infoSubline.Visible = true
			self._infoSubline.Position = UDim2.fromOffset(66, 25)
			self._infoSubline.Size = UDim2.fromOffset(266, 13)
			self._infoSubline.Text = string.format("(%d/%d)   Owner: %s", occ, maxU, ownerStr)

			self._infoBody.Position = UDim2.fromOffset(66, 40)
			self._infoBody.Size = UDim2.fromOffset(268, 26)
			self._infoBody.Text = if selRoom.description ~= nil and selRoom.description ~= ""
				then selRoom.description
				else "Guest Room in Habbo Hotel."

			self._infoModifyBtn.Visible = ownedByMe
			self._infoModifyBtn.Position = UDim2.fromOffset(162, 70)

			self._infoFavBtn.Visible = true
			local isFav = self._favourites[selRoom.roomId] == true
			self._infoFavBtn.Text = if isFav then "★ Fav" else "+ Fav"
			self._infoFavBtn.Position = UDim2.fromOffset(if ownedByMe then 228 else 218, 70)

			self._infoGoBtn.Visible = true
			self._infoGoBtn.Text = if isFull then "Full" else "Go"
			self._infoGoBtn.BackgroundColor3 = if isFull then NAV_COL.BadgeFull else NAV_COL.ButtonBg
			self._infoGoBtn.TextColor3 = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
		else
			-- Exact 1:1 Guest Rooms default info panel (two Habbos at candlelit table + exact copy!)
			self._infoArt.Size = UDim2.fromOffset(55, 57)
			self._infoArt.Position = UDim2.fromOffset(14, 21)
			RealV7SpriteCache.applySprite(self._infoArt, "ui_chrome", "nav_guest_couple")

			self._infoTitle.Position = UDim2.fromOffset(78, 12)
			self._infoTitle.Size = UDim2.fromOffset(240, 14)
			self._infoTitle.Text = "Guest Rooms"

			self._infoSubline.Visible = false
			self._infoBody.Position = UDim2.fromOffset(78, 27)
			self._infoBody.Size = UDim2.fromOffset(256, 62)
			self._infoBody.Text =
				"These are Hotel's Guest rooms. Why don't you go and visit one of them right now? Btw, do you have your own room yet?"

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
	local rowW = 304 - indentX
	local occ = room.occupantCount or 0
	local maxU = room.maxUsers or 50
	local isFull = occ >= maxU and maxU > 0
	local isSelected = self._selectedPublicRoomId == room.roomId
	local occColor = getOccupancyColor(occ, maxU)
	local pillBg = if isSelected then NAV_COL.RowSelected else occColor
	local rowTxtColor = if (not isSelected and isFull) then NAV_COL.TextWhite else NAV_COL.TextDark

	local row = Instance.new("TextButton")
	row.Name = "PubRoom_" .. room.roomId
	row.Text = ""
	row.AutoButtonColor = false
	row.Size = UDim2.fromOffset(rowW, 18)
	row.Position = UDim2.fromOffset(indentX, yPos)
	row.BackgroundColor3 = pillBg
	row.BorderSizePixel = 0
	row:SetAttribute("ZOffset", 7)
	addCorner(row, 9)
	if isSelected then
		addStroke(row, Color3.fromRGB(48, 86, 118), 1, 9)
	end
	row.Parent = self._publicScroll

	local nameLbl = ClassicTheme.createLabel(
		row,
		"Name",
		(if indentX > 0 then "  " else "") .. (room.name or room.roomId),
		UDim2.fromOffset(rowW - 88, 18),
		UDim2.fromOffset(10, 0),
		11,
		isSelected or (indentX == 0),
		rowTxtColor
	)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl:SetAttribute("ZOffset", 8)

	if occ > 0 and not isFull then
		local cntLbl = ClassicTheme.createLabel(
			row,
			"Count",
			string.format("(%d/%d)", occ, maxU),
			UDim2.fromOffset(40, 18),
			UDim2.fromOffset(rowW - 92, 0),
			10,
			false,
			NAV_COL.TextMuted,
			Enum.TextXAlignment.Right
		)
		cntLbl:SetAttribute("ZOffset", 8)
	end

	local badgeBg = if isFull then Color3.fromRGB(145, 28, 28) else Color3.fromRGB(242, 242, 242)
	local badgeTxtColor = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
	local goPill = Instance.new("TextButton")
	goPill.Name = "GoBtn"
	goPill.AutoButtonColor = false
	goPill.Size = UDim2.fromOffset(46, 15)
	goPill.Position = UDim2.fromOffset(rowW - 49, 1)
	goPill.BackgroundColor3 = badgeBg
	goPill.BorderSizePixel = 0
	goPill.Font = Enum.Font.SourceSansBold
	goPill.TextSize = 10
	goPill.TextColor3 = badgeTxtColor
	goPill.Text = if isFull then "Full ▸" else "Go ▸"
	goPill:SetAttribute("ZOffset", 9)
	addCorner(goPill, 7)
	addStroke(goPill, Color3.fromRGB(80, 80, 80), 1, 9)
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

	return yPos + 21
end

local function rebuildPublicList(self: NavigatorState)
	clearChildren(self._publicScroll)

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

	-- Top-level Welcome Lounge row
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

	-- 8 Collapsible Public Space Categories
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
		local pillColor = getOccupancyColor(totalOcc, totalMax)

		local catRow = Instance.new("TextButton")
		catRow.Name = "Cat_" .. cat.id
		catRow.Text = ""
		catRow.AutoButtonColor = false
		catRow.Size = UDim2.fromOffset(304, 18)
		catRow.Position = UDim2.fromOffset(0, y)
		catRow.BackgroundColor3 = pillColor
		catRow.BorderSizePixel = 0
		catRow:SetAttribute("ZOffset", 7)
		addCorner(catRow, 9)
		catRow.Parent = self._publicScroll

		local pmLbl = ClassicTheme.createLabel(
			catRow,
			"ToggleSign",
			if expanded then "−" else "+",
			UDim2.fromOffset(12, 18),
			UDim2.fromOffset(5, 0),
			11,
			true,
			NAV_COL.TextWhite,
			Enum.TextXAlignment.Center
		)
		pmLbl:SetAttribute("ZOffset", 8)

		local titleLbl = ClassicTheme.createLabel(
			catRow,
			"CatLabel",
			cat.label,
			UDim2.fromOffset(212, 18),
			UDim2.fromOffset(19, 0),
			11,
			false,
			NAV_COL.TextDark
		)
		titleLbl:SetAttribute("ZOffset", 8)

		local openLbl = ClassicTheme.createLabel(
			catRow,
			"OpenTxt",
			if expanded then "Close" else "Open",
			UDim2.fromOffset(34, 18),
			UDim2.fromOffset(240, 0),
			11,
			false,
			NAV_COL.TextDark,
			Enum.TextXAlignment.Right
		)
		openLbl:SetAttribute("ZOffset", 8)

		local underline = Instance.new("Frame")
		underline.Name = "Underline"
		underline.Size = UDim2.fromOffset(24, 1)
		underline.Position = UDim2.fromOffset(250, 14)
		underline.BackgroundColor3 = NAV_COL.TextDark
		underline.BorderSizePixel = 0
		underline:SetAttribute("ZOffset", 8)
		underline.Parent = catRow

		local chevrons = ClassicTheme.createLabel(
			catRow,
			"Chevrons",
			if expanded then "▾▾▾" else "▸▸▸",
			UDim2.fromOffset(24, 18),
			UDim2.fromOffset(276, 0),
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

		y += 21

		if expanded then
			if #catRooms == 0 then
				local emptyRow = ClassicTheme.createLabel(
					self._publicScroll,
					"Empty_" .. cat.id,
					"    No rooms currently open in " .. cat.label .. ".",
					UDim2.fromOffset(290, 16),
					UDim2.fromOffset(10, y),
					10,
					false,
					NAV_COL.TextMuted
				)
				emptyRow:SetAttribute("ZOffset", 7)
				y += 18
			else
				for _, cr in catRooms do
					y = addPublicRoomPill(self, cr, y, 10, NAV_COL.RowGuestOdd, function()
						rebuildPublicList(self)
					end)
				end
			end
		end
	end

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

	self._publicScroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 4, self._publicScroll.Size.Y.Offset))
	self._publicScrollbar.sync()
end

local function addGuestRoomRow(
	self: NavigatorState,
	room: any,
	idx: number,
	y: number,
	indentX: number,
	showOwnerInLabel: boolean,
	onRebuild: () -> ()
): number
	local rowW = 304 - indentX
	local isSelected = self._selectedGuestRoomId == room.roomId
	local occ = room.occupantCount or 0
	local maxU = room.maxUsers or 25
	local isFull = occ >= maxU and maxU > 0
	local occColor = getOccupancyColor(occ, maxU)
	local rowBg = if isSelected then NAV_COL.RowSelected else occColor
	local rowTxtColor = if (not isSelected and isFull) then NAV_COL.TextWhite else NAV_COL.TextDark

	local row = Instance.new("TextButton")
	row.Name = "GuestRoom_" .. room.roomId
	row.Text = ""
	row.AutoButtonColor = false
	row.Size = UDim2.fromOffset(rowW, 18)
	row.Position = UDim2.fromOffset(indentX, y)
	row.BackgroundColor3 = rowBg
	row.BorderSizePixel = 0
	row:SetAttribute("ZOffset", 7)
	addCorner(row, 4)
	if isSelected then
		addStroke(row, Color3.fromRGB(48, 86, 118), 1, 4)
	end
	row.Parent = self._roomsScroll

	local roomLabel = room.name or room.roomId
	if showOwnerInLabel and room.ownerName ~= nil and room.ownerName ~= "" then
		roomLabel = roomLabel .. " (" .. room.ownerName .. ")"
	end
	local nameLbl = ClassicTheme.createLabel(
		row,
		"Name",
		roomLabel,
		UDim2.fromOffset(rowW - 84, 18),
		UDim2.fromOffset(8, 0),
		11,
		isSelected,
		rowTxtColor
	)
	nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
	nameLbl:SetAttribute("ZOffset", 8)

	if room.accessMode == "doorbell" or room.accessMode == "password" then
		local lockKey = if room.accessMode == "password" then "lock_password" else "lock_doorbell"
		local lockIcon = Instance.new("ImageLabel")
		lockIcon.Name = "LockIcon"
		lockIcon.Size = UDim2.fromOffset(6, 7)
		lockIcon.Position = UDim2.fromOffset(rowW - 64, 5)
		lockIcon.BackgroundTransparency = 1
		lockIcon:SetAttribute("ZOffset", 8)
		RealV7SpriteCache.applySprite(lockIcon, "ui_chrome", lockKey)
		lockIcon.Parent = row
	elseif occ > 0 then
		local cntLbl = ClassicTheme.createLabel(
			row,
			"Count",
			string.format("%d/%d", occ, maxU),
			UDim2.fromOffset(30, 18),
			UDim2.fromOffset(rowW - 76, 0),
			10,
			false,
			NAV_COL.TextMuted,
			Enum.TextXAlignment.Right
		)
		cntLbl:SetAttribute("ZOffset", 8)
	end

	local goBg = if isFull then Color3.fromRGB(145, 28, 28) else Color3.fromRGB(242, 242, 242)
	local goTxtCol = if isFull then NAV_COL.TextWhite else NAV_COL.TextDark
	local goBtn = Instance.new("TextButton")
	goBtn.Name = "GoBtn"
	goBtn.AutoButtonColor = false
	goBtn.Size = UDim2.fromOffset(40, 15)
	goBtn.Position = UDim2.fromOffset(rowW - 43, 1)
	goBtn.BackgroundColor3 = goBg
	goBtn.BorderSizePixel = 0
	goBtn.Font = Enum.Font.SourceSansBold
	goBtn.TextSize = 10
	goBtn.TextColor3 = goTxtCol
	goBtn.Text = if isFull then "Full" else "Go"
	goBtn:SetAttribute("ZOffset", 9)
	addCorner(goBtn, 6)
	addStroke(goBtn, Color3.fromRGB(80, 80, 80), 1, 9)
	goBtn.Parent = row

	row.MouseButton1Click:Connect(function()
		self._selectedGuestRoomId = room.roomId
		self._showBottomInfo = true
		refreshBottomInfo(self)
		onRebuild()
	end)

	goBtn.MouseButton1Click:Connect(function()
		self._selectedGuestRoomId = room.roomId
		self._showBottomInfo = true
		refreshBottomInfo(self)
		self._callbacks.onEnterRoom(room.roomId)
	end)

	return y + 21
end

local function rebuildRoomsList(self: NavigatorState)
	clearChildren(self._roomsScroll)

	-- 1. DEFAULT GUEST ROOMS CATEGORIES VIEW (Exact 1:1 image-13.png!)
	if self._roomsSubTab == "categories" then
		local buckets: { [string]: { any } } = {}
		for _, cat in GUEST_CATEGORIES do
			buckets[cat.id] = {}
		end
		for _, r in self._rooms do
			if r.roomType == "private" then
				local isFull = (r.occupantCount or 0) >= (r.maxUsers or 25)
				if not (self._hideFullRooms and isFull) then
					local cid = classifyGuestCategory(r)
					table.insert(buckets[cid], r)
				end
			end
		end

		local y = 2
		for _, cat in GUEST_CATEGORIES do
			local catRooms = buckets[cat.id]
			local expanded = self._expandedGuestCats[cat.id] == true
			local totalOcc = 0
			local totalMax = 0
			for _, cr in catRooms do
				totalOcc += (cr.occupantCount or 0)
				totalMax += (cr.maxUsers or 25)
			end
			-- Strict occupancy color coding: Empty -> Gray, Some -> Green, Almost full -> Yellow, Full -> Red
			local pillColor = getOccupancyColor(totalOcc, totalMax)

			local catRow = Instance.new("TextButton")
			catRow.Name = "GuestCat_" .. cat.id
			catRow.Text = ""
			catRow.AutoButtonColor = false
			catRow.Size = UDim2.fromOffset(304, 18)
			catRow.Position = UDim2.fromOffset(0, y)
			catRow.BackgroundColor3 = pillColor
			catRow.BorderSizePixel = 0
			catRow:SetAttribute("ZOffset", 7)
			addCorner(catRow, 9)
			catRow.Parent = self._roomsScroll

			local pmLbl = ClassicTheme.createLabel(
				catRow,
				"ToggleSign",
				if expanded then "−" else "+",
				UDim2.fromOffset(12, 18),
				UDim2.fromOffset(5, 0),
				11,
				true,
				NAV_COL.TextWhite,
				Enum.TextXAlignment.Center
			)
			pmLbl:SetAttribute("ZOffset", 8)

			local titleLbl = ClassicTheme.createLabel(
				catRow,
				"CatLabel",
				cat.label,
				UDim2.fromOffset(218, 18),
				UDim2.fromOffset(19, 0),
				11,
				false,
				NAV_COL.TextDark
			)
			titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
			titleLbl:SetAttribute("ZOffset", 8)

			local openLbl = ClassicTheme.createLabel(
				catRow,
				"OpenTxt",
				if expanded then "Close" else "Open",
				UDim2.fromOffset(34, 18),
				UDim2.fromOffset(240, 0),
				11,
				false,
				NAV_COL.TextDark,
				Enum.TextXAlignment.Right
			)
			openLbl:SetAttribute("ZOffset", 8)

			local underline = Instance.new("Frame")
			underline.Name = "Underline"
			underline.Size = UDim2.fromOffset(24, 1)
			underline.Position = UDim2.fromOffset(250, 14)
			underline.BackgroundColor3 = NAV_COL.TextDark
			underline.BorderSizePixel = 0
			underline:SetAttribute("ZOffset", 8)
			underline.Parent = catRow

			local chevrons = ClassicTheme.createLabel(
				catRow,
				"Chevrons",
				if expanded then "▾▾▾" else "▸▸▸",
				UDim2.fromOffset(24, 18),
				UDim2.fromOffset(276, 0),
				10,
				true,
				NAV_COL.TextWhite,
				Enum.TextXAlignment.Center
			)
			chevrons:SetAttribute("ZOffset", 8)

			catRow.MouseButton1Click:Connect(function()
				self._expandedGuestCats[cat.id] = not expanded
				rebuildRoomsList(self)
			end)

			y += 20

			if expanded then
				if #catRooms == 0 then
					local emptyRow = ClassicTheme.createLabel(
						self._roomsScroll,
						"Empty_" .. cat.id,
						"    No open rooms in " .. cat.label .. ".",
						UDim2.fromOffset(290, 16),
						UDim2.fromOffset(10, y),
						10,
						false,
						NAV_COL.TextMuted
					)
					emptyRow:SetAttribute("ZOffset", 7)
					y += 18
				else
					for rIdx, cr in catRooms do
						y = addGuestRoomRow(self, cr, rIdx, y, 10, true, function()
							rebuildRoomsList(self)
						end)
					end
				end
			end
		end

		self._roomsScroll.CanvasSize = UDim2.fromOffset(0, math.max(y + 4, self._roomsScroll.Size.Y.Offset))
		self._roomsScrollbar.sync()
		return
	end

	-- 2. SEARCH / OWN ROOM(S) / FAVOURITE ROOMS SUB-VIEWS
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
			UDim2.fromOffset(6, 14),
			11,
			false,
			NAV_COL.TextMuted,
			Enum.TextXAlignment.Center
		)
		emptyLbl.TextWrapped = true
		emptyLbl:SetAttribute("ZOffset", 8)
		self._roomsScroll.CanvasSize = UDim2.fromOffset(0, self._roomsScroll.Size.Y.Offset)
		self._roomsScrollbar.sync()
		return
	end

	for idx, room in filtered do
		y = addGuestRoomRow(self, room, idx, y, 0, self._roomsSubTab == "search", function()
			rebuildRoomsList(self)
		end)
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
	local isCat = self._roomsSubTab == "categories"
	local isSearch = self._roomsSubTab == "search"
	local isOwn = self._roomsSubTab == "own"
	local isFav = self._roomsSubTab == "favourites"

	self._subTabSearchBtn.BackgroundColor3 = if isSearch then NAV_COL.SubTabActive else NAV_COL.SubTabInactive
	self._subTabOwnBtn.BackgroundColor3 = if isOwn then NAV_COL.SubTabActive else NAV_COL.SubTabInactive
	self._subTabFavBtn.BackgroundColor3 = if isFav then NAV_COL.SubTabActive else NAV_COL.SubTabInactive

	local srKey = if isSearch then "nav_ico_act_sr" else "nav_ico_sr"
	local orKey = if isOwn then "nav_ico_act_or" else "nav_ico_or"
	local fvKey = if isFav then "nav_ico_act_fv" else "nav_ico_fv"
	RealV7SpriteCache.applySprite(self._subTabSearchIcon, "ui_chrome", srKey)
	RealV7SpriteCache.applySprite(self._subTabOwnIcon, "ui_chrome", orKey)
	RealV7SpriteCache.applySprite(self._subTabFavIcon, "ui_chrome", fvKey)

	self._roomsActionLeftBtn.Text = if isCat then "◄◄ Hotel view" else "◄◄ Guest Rooms"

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

	if isCat then
		self._roomsListCard.Position = UDim2.fromOffset(6, 44)
		self._roomsListCard.Size = UDim2.fromOffset(338, 212)
		self._roomsScroll.Size = UDim2.fromOffset(308, 186)
		self._roomsScrollbar.bar.Size = UDim2.fromOffset(16, 186)
		self._roomsListHeader.Text = "Guest Rooms"
	elseif isOwn then
		self._roomsListCard.Position = UDim2.fromOffset(6, 94)
		self._roomsListCard.Size = UDim2.fromOffset(338, 162)
		self._roomsScroll.Size = UDim2.fromOffset(308, 136)
		self._roomsScrollbar.bar.Size = UDim2.fromOffset(16, 136)
		self._roomsListHeader.Text = "Your Rooms."
	elseif isSearch then
		self._roomsListCard.Position = UDim2.fromOffset(6, 74)
		self._roomsListCard.Size = UDim2.fromOffset(338, 182)
		self._roomsScroll.Size = UDim2.fromOffset(308, 156)
		self._roomsScrollbar.bar.Size = UDim2.fromOffset(16, 156)
		self._roomsListHeader.Text = if self._searchQuery ~= "" then "Search Results" else "Popular Guest Rooms"
	else
		self._roomsListCard.Position = UDim2.fromOffset(6, 66)
		self._roomsListCard.Size = UDim2.fromOffset(338, 190)
		self._roomsScroll.Size = UDim2.fromOffset(308, 164)
		self._roomsScrollbar.bar.Size = UDim2.fromOffset(16, 164)
		self._roomsListHeader.Text = "Favourite Rooms."
	end

	rebuildRoomsList(self)
end

local function refreshAll(self: NavigatorState)
	local isPublic = self._mainTab == "public"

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
	-- Exact 1:1 native 720x540 Shockwave Hotel Navigator dimensions: 362x443
	-- Symmetrical 6px left/right steel-blue margins: inner 350x412 body sits flush at (6, 25)!
	local win = windowManager:createWindow("navigator", "Hotel Navigator", 362, 443, 345, 32)
	local body = win.body
	local contentWell = body.Parent
	if contentWell ~= nil and contentWell:IsA("Frame") then
		contentWell.BackgroundTransparency = 1
		contentWell.Position = UDim2.fromOffset(6, 25)
		contentWell.Size = UDim2.fromOffset(350, 412)
		for _, ch in contentWell:GetChildren() do
			if ch ~= body and ch:IsA("GuiObject") then
				ch.Visible = false
			end
		end
	end
	body.Position = UDim2.fromOffset(0, 0)
	body.Size = UDim2.fromOffset(350, 412)

	-- =========================================================================
	-- 1. TOP PRIMARY TABS ("Public Spaces" & "Guest Rooms")
	-- =========================================================================
	local pubTabBtn = Instance.new("TextButton")
	pubTabBtn.Name = "TabPublicSpaces"
	pubTabBtn.Text = ""
	pubTabBtn.AutoButtonColor = false
	pubTabBtn.Size = UDim2.fromOffset(174, 49)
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
		UDim2.fromOffset(110, 20),
		UDim2.fromOffset(62, 13),
		11,
		true,
		NAV_COL.TextDark
	)
	pubTabLbl:SetAttribute("ZOffset", 7)

	local pubTabSeam = Instance.new("Frame")
	pubTabSeam.Name = "PubTabSeam"
	pubTabSeam.Size = UDim2.fromOffset(172, 12)
	pubTabSeam.Position = UDim2.fromOffset(1, 40)
	pubTabSeam.BackgroundColor3 = NAV_COL.TabActive
	pubTabSeam.BorderSizePixel = 0
	pubTabSeam:SetAttribute("ZOffset", 6)
	pubTabSeam.Parent = body

	local pubOuterEdge = Instance.new("Frame")
	pubOuterEdge.Size = UDim2.fromOffset(1, 12)
	pubOuterEdge.Position = UDim2.fromOffset(-1, 0)
	pubOuterEdge.BackgroundColor3 = NAV_COL.BorderDark
	pubOuterEdge.BorderSizePixel = 0
	pubOuterEdge:SetAttribute("ZOffset", 6)
	pubOuterEdge.Parent = pubTabSeam

	local pubTabBottomBorder = Instance.new("Frame")
	pubTabBottomBorder.Name = "PubTabBottomBorder"
	pubTabBottomBorder.Size = UDim2.fromOffset(174, 1)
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
	roomsTabBtn.Size = UDim2.fromOffset(174, 49)
	roomsTabBtn.Position = UDim2.fromOffset(176, 0)
	roomsTabBtn.BackgroundColor3 = NAV_COL.TabInactive
	roomsTabBtn.BorderSizePixel = 0
	roomsTabBtn:SetAttribute("ZOffset", 4)
	addCorner(roomsTabBtn, 7)
	addStroke(roomsTabBtn, NAV_COL.BorderDark, 1, 7)
	roomsTabBtn.Parent = body

	local roomsTabIcon = Instance.new("ImageLabel")
	roomsTabIcon.Name = "RoomsIcon"
	roomsTabIcon.Size = UDim2.fromOffset(38, 41)
	roomsTabIcon.Position = UDim2.fromOffset(14, 4)
	roomsTabIcon.BackgroundTransparency = 1
	roomsTabIcon:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(roomsTabIcon, "ui_chrome", "nav_ico_gr")
	roomsTabIcon.Parent = roomsTabBtn

	local roomsTabLbl = ClassicTheme.createLabel(
		roomsTabBtn,
		"RoomsLabel",
		"Guest Rooms",
		UDim2.fromOffset(112, 20),
		UDim2.fromOffset(58, 13),
		11,
		true,
		NAV_COL.TextDark
	)
	roomsTabLbl:SetAttribute("ZOffset", 7)

	local roomsTabSeam = Instance.new("Frame")
	roomsTabSeam.Name = "RoomsTabSeam"
	roomsTabSeam.Size = UDim2.fromOffset(172, 12)
	roomsTabSeam.Position = UDim2.fromOffset(177, 40)
	roomsTabSeam.BackgroundColor3 = NAV_COL.TabActive
	roomsTabSeam.BorderSizePixel = 0
	roomsTabSeam.Visible = false
	roomsTabSeam:SetAttribute("ZOffset", 6)
	roomsTabSeam.Parent = body

	local roomsOuterEdge = Instance.new("Frame")
	roomsOuterEdge.Size = UDim2.fromOffset(1, 12)
	roomsOuterEdge.Position = UDim2.fromOffset(172, 0)
	roomsOuterEdge.BackgroundColor3 = NAV_COL.BorderDark
	roomsOuterEdge.BorderSizePixel = 0
	roomsOuterEdge:SetAttribute("ZOffset", 6)
	roomsOuterEdge.Parent = roomsTabSeam

	local roomsTabBottomBorder = Instance.new("Frame")
	roomsTabBottomBorder.Name = "RoomsTabBottomBorder"
	roomsTabBottomBorder.Size = UDim2.fromOffset(174, 1)
	roomsTabBottomBorder.Position = UDim2.fromOffset(176, 45)
	roomsTabBottomBorder.BackgroundColor3 = NAV_COL.BorderDark
	roomsTabBottomBorder.BorderSizePixel = 0
	roomsTabBottomBorder:SetAttribute("ZOffset", 6)
	roomsTabBottomBorder.Parent = body

	-- =========================================================================
	-- 2. MAIN #D4DDE1 CONTAINER (y = 45..307, height = 262)
	-- =========================================================================
	local mainCard = Instance.new("Frame")
	mainCard.Name = "MainCard"
	mainCard.Size = UDim2.fromOffset(350, 262)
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

	local pubActionLeftBtn = Instance.new("TextButton")
	pubActionLeftBtn.Name = "PubHotelViewBtn"
	pubActionLeftBtn.AutoButtonColor = false
	pubActionLeftBtn.Size = UDim2.fromOffset(120, 16)
	pubActionLeftBtn.Position = UDim2.fromOffset(12, 6)
	pubActionLeftBtn.BackgroundTransparency = 1
	pubActionLeftBtn.BorderSizePixel = 0
	pubActionLeftBtn.Font = Enum.Font.SourceSansBold
	pubActionLeftBtn.TextSize = 11
	pubActionLeftBtn.TextColor3 = NAV_COL.ActionLink
	pubActionLeftBtn.TextXAlignment = Enum.TextXAlignment.Left
	pubActionLeftBtn.Text = "◄◄ Hotel view"
	pubActionLeftBtn:SetAttribute("ZOffset", 7)
	pubActionLeftBtn.Parent = publicView

	local publicHideFullBtn = Instance.new("TextButton")
	publicHideFullBtn.Name = "HideFullRoomsBtn"
	publicHideFullBtn.AutoButtonColor = false
	publicHideFullBtn.Size = UDim2.fromOffset(112, 16)
	publicHideFullBtn.Position = UDim2.fromOffset(230, 6)
	publicHideFullBtn.BackgroundTransparency = 1
	publicHideFullBtn.BorderSizePixel = 0
	publicHideFullBtn.Font = Enum.Font.SourceSans
	publicHideFullBtn.TextSize = 11
	publicHideFullBtn.TextColor3 = NAV_COL.HideFullLink
	publicHideFullBtn.TextXAlignment = Enum.TextXAlignment.Right
	publicHideFullBtn.Text = "Hide Full Rooms"
	publicHideFullBtn:SetAttribute("ZOffset", 7)
	publicHideFullBtn.Parent = publicView

	local pubHideLine = Instance.new("Frame")
	pubHideLine.Size = UDim2.fromOffset(78, 1)
	pubHideLine.Position = UDim2.fromOffset(264, 20)
	pubHideLine.BackgroundColor3 = NAV_COL.HideFullLink
	pubHideLine.BorderSizePixel = 0
	pubHideLine:SetAttribute("ZOffset", 7)
	pubHideLine.Parent = publicView

	local pubInnerCard = Instance.new("Frame")
	pubInnerCard.Name = "PublicListCard"
	pubInnerCard.Size = UDim2.fromOffset(338, 232)
	pubInnerCard.Position = UDim2.fromOffset(6, 24)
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
		UDim2.fromOffset(160, 16),
		UDim2.fromOffset(12, 5),
		11,
		true,
		NAV_COL.TextDark
	)
	pubHdr:SetAttribute("ZOffset", 7)

	local publicScroll = Instance.new("ScrollingFrame")
	publicScroll.Name = "PublicScroll"
	publicScroll.Size = UDim2.fromOffset(308, 204)
	publicScroll.Position = UDim2.fromOffset(6, 22)
	publicScroll.BackgroundTransparency = 1
	publicScroll.BorderSizePixel = 0
	publicScroll.ScrollBarThickness = 0
	publicScroll.CanvasPosition = Vector2.new(0, 0)
	publicScroll.CanvasSize = UDim2.fromOffset(0, 210)
	publicScroll:SetAttribute("ZOffset", 7)
	publicScroll.Parent = pubInnerCard

	local publicScrollbar = buildV7Scrollbar(pubInnerCard, "PublicScrollbar", publicScroll, 317, 22, 204, 7)

	-- -------------------------------------------------------------------------
	-- 2B. GUEST ROOMS VIEW (3 Sub-Tabs + Action Strip + Categories / Sub-Views)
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
	): (TextButton, ImageLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Text = ""
		btn.AutoButtonColor = false
		btn.Size = UDim2.fromOffset(width, 22)
		btn.Position = UDim2.fromOffset(posX, 3)
		btn.BackgroundColor3 = NAV_COL.SubTabInactive
		btn.BorderSizePixel = 0
		btn:SetAttribute("ZOffset", 6)
		addCorner(btn, 6)
		addStroke(btn, NAV_COL.BorderDark, 1, 6)
		btn.Parent = roomsView

		local ico = Instance.new("ImageLabel")
		ico.Name = "Icon"
		ico.Size = UDim2.fromOffset(iconW, iconH)
		ico.Position = UDim2.fromOffset(6, math.floor((22 - iconH) * 0.5))
		ico.BackgroundTransparency = 1
		ico:SetAttribute("ZOffset", 8)
		RealV7SpriteCache.applySprite(ico, "ui_chrome", iconKey)
		ico.Parent = btn

		local lbl = ClassicTheme.createLabel(
			btn,
			"Label",
			label,
			UDim2.fromOffset(width - (iconW + 10), 20),
			UDim2.fromOffset(iconW + 9, 1),
			11,
			false,
			NAV_COL.TextDark
		)
		lbl.TextTruncate = Enum.TextTruncate.AtEnd
		lbl:SetAttribute("ZOffset", 8)

		return btn, ico
	end

	local subTabSearchBtn, subTabSearchIcon =
		createRoomsSubTab("SubTabSearch", "nav_ico_sr", 14, 14, "Search", 4, 112)
	local subTabOwnBtn, subTabOwnIcon =
		createRoomsSubTab("SubTabOwn", "nav_ico_or", 15, 15, "Own Room(s)", 118, 114)
	local subTabFavBtn, subTabFavIcon =
		createRoomsSubTab("SubTabFav", "nav_ico_fv", 13, 14, "Favourite Rooms", 234, 112)

	-- Exact Action Strip: left "◄◄ Hotel view" / right underlined "Hide Full Rooms"
	local roomsActionLeftBtn = Instance.new("TextButton")
	roomsActionLeftBtn.Name = "RoomsHotelViewBtn"
	roomsActionLeftBtn.AutoButtonColor = false
	roomsActionLeftBtn.Size = UDim2.fromOffset(130, 16)
	roomsActionLeftBtn.Position = UDim2.fromOffset(16, 27)
	roomsActionLeftBtn.BackgroundTransparency = 1
	roomsActionLeftBtn.BorderSizePixel = 0
	roomsActionLeftBtn.Font = Enum.Font.SourceSansBold
	roomsActionLeftBtn.TextSize = 11
	roomsActionLeftBtn.TextColor3 = NAV_COL.ActionLink
	roomsActionLeftBtn.TextXAlignment = Enum.TextXAlignment.Left
	roomsActionLeftBtn.Text = "◄◄ Hotel view"
	roomsActionLeftBtn:SetAttribute("ZOffset", 7)
	roomsActionLeftBtn.Parent = roomsView

	local roomsHideFullBtn = Instance.new("TextButton")
	roomsHideFullBtn.Name = "RoomsHideFullBtn"
	roomsHideFullBtn.AutoButtonColor = false
	roomsHideFullBtn.Size = UDim2.fromOffset(112, 16)
	roomsHideFullBtn.Position = UDim2.fromOffset(230, 27)
	roomsHideFullBtn.BackgroundTransparency = 1
	roomsHideFullBtn.BorderSizePixel = 0
	roomsHideFullBtn.Font = Enum.Font.SourceSans
	roomsHideFullBtn.TextSize = 11
	roomsHideFullBtn.TextColor3 = NAV_COL.HideFullLink
	roomsHideFullBtn.TextXAlignment = Enum.TextXAlignment.Right
	roomsHideFullBtn.Text = "Hide Full Rooms"
	roomsHideFullBtn:SetAttribute("ZOffset", 7)
	roomsHideFullBtn.Parent = roomsView

	local roomsHideLine = Instance.new("Frame")
	roomsHideLine.Size = UDim2.fromOffset(78, 1)
	roomsHideLine.Position = UDim2.fromOffset(264, 41)
	roomsHideLine.BackgroundColor3 = NAV_COL.HideFullLink
	roomsHideLine.BorderSizePixel = 0
	roomsHideLine:SetAttribute("ZOffset", 7)
	roomsHideLine.Parent = roomsView

	-- Own Room(s) Top Create Banner (`nav_ico_roomomatic` teleporter + Create Own Room button)
	local ownCreateBanner = Instance.new("Frame")
	ownCreateBanner.Name = "OwnCreateBanner"
	ownCreateBanner.Size = UDim2.fromOffset(338, 46)
	ownCreateBanner.Position = UDim2.fromOffset(6, 46)
	ownCreateBanner.BackgroundTransparency = 1
	ownCreateBanner.Visible = false
	ownCreateBanner:SetAttribute("ZOffset", 8)
	ownCreateBanner.Parent = roomsView

	local ownPrompt = ClassicTheme.createLabel(
		ownCreateBanner,
		"CreatePrompt",
		"Here you can create your own room!",
		UDim2.fromOffset(248, 14),
		UDim2.fromOffset(8, 2),
		11,
		false,
		NAV_COL.TextDark
	)
	ownPrompt:SetAttribute("ZOffset", 8)

	local createOwnRoomBtn = createClassicPillButton(
		ownCreateBanner,
		"CreateOwnRoomBtn",
		"Create Own Room",
		UDim2.fromOffset(140, 20),
		UDim2.fromOffset(52, 20),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		9
	)

	local romIcon = Instance.new("ImageLabel")
	romIcon.Name = "RoomOMaticIcon"
	romIcon.Size = UDim2.fromOffset(19, 36)
	romIcon.Position = UDim2.fromOffset(278, 5)
	romIcon.BackgroundTransparency = 1
	romIcon:SetAttribute("ZOffset", 9)
	RealV7SpriteCache.applySprite(romIcon, "ui_chrome", "nav_ico_roomomatic")
	romIcon.Parent = ownCreateBanner

	-- Search sub-tab bar
	local searchBarFrame = Instance.new("Frame")
	searchBarFrame.Name = "SearchBarFrame"
	searchBarFrame.Size = UDim2.fromOffset(338, 26)
	searchBarFrame.Position = UDim2.fromOffset(6, 46)
	searchBarFrame.BackgroundTransparency = 1
	searchBarFrame.Visible = false
	searchBarFrame:SetAttribute("ZOffset", 8)
	searchBarFrame.Parent = roomsView

	local searchBox = ClassicTheme.createTextBox(
		searchBarFrame,
		"SearchBox",
		"Search room name or owner...",
		UDim2.fromOffset(260, 20),
		UDim2.fromOffset(2, 2)
	)
	searchBox:SetAttribute("ZOffset", 9)

	local searchGoBtn = createClassicPillButton(
		searchBarFrame,
		"SearchGoBtn",
		"Search",
		UDim2.fromOffset(68, 20),
		UDim2.fromOffset(266, 2),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		9
	)

	-- Favourites sub-tab hint
	local favHintFrame = Instance.new("Frame")
	favHintFrame.Name = "FavHintFrame"
	favHintFrame.Size = UDim2.fromOffset(338, 18)
	favHintFrame.Position = UDim2.fromOffset(6, 46)
	favHintFrame.BackgroundTransparency = 1
	favHintFrame.Visible = false
	favHintFrame:SetAttribute("ZOffset", 8)
	favHintFrame.Parent = roomsView

	local favHintLbl = ClassicTheme.createLabel(
		favHintFrame,
		"FavHint",
		"Select any room & click '+ Fav' below to save it here.",
		UDim2.fromOffset(330, 16),
		UDim2.fromOffset(4, 1),
		10,
		false,
		NAV_COL.TextMuted
	)
	favHintLbl:SetAttribute("ZOffset", 8)

	-- Inner rounded #EFEFEF Guest Rooms / Sub-view List Card
	local roomsListCard = Instance.new("Frame")
	roomsListCard.Name = "RoomsListCard"
	roomsListCard.Size = UDim2.fromOffset(338, 212)
	roomsListCard.Position = UDim2.fromOffset(6, 44)
	roomsListCard.BackgroundColor3 = NAV_COL.ListCardBg
	roomsListCard.BorderSizePixel = 0
	roomsListCard:SetAttribute("ZOffset", 7)
	addCorner(roomsListCard, 6)
	addStroke(roomsListCard, NAV_COL.BorderDark, 1)
	roomsListCard.Parent = roomsView

	local roomsListHeader = ClassicTheme.createLabel(
		roomsListCard,
		"RoomsListHeader",
		"Guest Rooms",
		UDim2.fromOffset(200, 16),
		UDim2.fromOffset(12, 5),
		11,
		true,
		NAV_COL.TextDark
	)
	roomsListHeader:SetAttribute("ZOffset", 8)

	local roomsScroll = Instance.new("ScrollingFrame")
	roomsScroll.Name = "RoomsScroll"
	roomsScroll.Size = UDim2.fromOffset(308, 186)
	roomsScroll.Position = UDim2.fromOffset(6, 22)
	roomsScroll.BackgroundTransparency = 1
	roomsScroll.BorderSizePixel = 0
	roomsScroll.ScrollBarThickness = 0
	roomsScroll.CanvasPosition = Vector2.new(0, 0)
	roomsScroll.CanvasSize = UDim2.fromOffset(0, 194)
	roomsScroll:SetAttribute("ZOffset", 8)
	roomsScroll.Parent = roomsListCard

	local roomsScrollbar = buildV7Scrollbar(roomsListCard, "RoomsScrollbar", roomsScroll, 317, 22, 186, 8)

	-- -------------------------------------------------------------------------
	-- 2C. ROOM-O-MATIC CREATE GUEST ROOM VIEW
	-- -------------------------------------------------------------------------
	local createPanel = Instance.new("Frame")
	createPanel.Name = "CreatePanel"
	createPanel.Size = UDim2.fromOffset(338, 212)
	createPanel.Position = UDim2.fromOffset(6, 44)
	createPanel.BackgroundColor3 = NAV_COL.ListWhiteBg
	createPanel.BorderSizePixel = 0
	createPanel.Visible = false
	createPanel:SetAttribute("ZOffset", 9)
	addCorner(createPanel, 6)
	addStroke(createPanel, NAV_COL.BorderDark, 1)
	createPanel.Parent = roomsView

	local crHdr = ClassicTheme.createLabel(
		createPanel,
		"CrHdr",
		"Room-o-Matic: Create Your Own Room",
		UDim2.fromOffset(240, 16),
		UDim2.fromOffset(8, 6),
		11,
		true,
		ClassicTheme.Colors.TitleBarBg
	)
	crHdr:SetAttribute("ZOffset", 10)

	local backCreateBtn = createClassicPillButton(
		createPanel,
		"BackCreateBtn",
		"< Back",
		UDim2.fromOffset(54, 18),
		UDim2.fromOffset(276, 5),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		10
	)

	local nmLbl = ClassicTheme.createLabel(createPanel, "NmLbl", "Room Name:", UDim2.fromOffset(100, 14), UDim2.fromOffset(8, 26), 10, true)
	nmLbl:SetAttribute("ZOffset", 10)
	local nameInput = ClassicTheme.createTextBox(createPanel, "NameInput", "My Classic Lounge", UDim2.fromOffset(322, 20), UDim2.fromOffset(8, 40))
	nameInput:SetAttribute("ZOffset", 10)

	local dsLbl = ClassicTheme.createLabel(createPanel, "DsLbl", "Description:", UDim2.fromOffset(100, 14), UDim2.fromOffset(8, 63), 10, true)
	dsLbl:SetAttribute("ZOffset", 10)
	local descInput = ClassicTheme.createTextBox(createPanel, "DescInput", "Come hang out & trade!", UDim2.fromOffset(322, 20), UDim2.fromOffset(8, 77))
	descInput:SetAttribute("ZOffset", 10)

	local flLbl = ClassicTheme.createLabel(createPanel, "FlLbl", "Floorplan:", UDim2.fromOffset(120, 14), UDim2.fromOffset(8, 100), 10, true)
	flLbl:SetAttribute("ZOffset", 10)

	local modelButtons: { [string]: TextButton } = {}
	for idx, mId in { "model_a", "model_b", "model_c" } do
		local def = RoomModels[mId]
		local mb = createClassicPillButton(
			createPanel,
			"Model_" .. mId,
			if def ~= nil then def.displayName else mId,
			UDim2.fromOffset(102, 20),
			UDim2.fromOffset(8 + (idx - 1) * 110, 114),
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
			UDim2.fromOffset(102, 20),
			UDim2.fromOffset(8 + (idx - 1) * 110, 152),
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
		UDim2.fromOffset(178, 18),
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
		UDim2.fromOffset(140, 22),
		UDim2.fromOffset(190, 178),
		ClassicTheme.Colors.ButtonPrimary,
		NAV_COL.TextWhite,
		10
	)

	-- =========================================================================
	-- 3. BOTTOM INFO / SELECTED ROOM DETAIL PANEL (y = 311..409, height = 98)
	-- =========================================================================
	local infoPanel = Instance.new("Frame")
	infoPanel.Name = "InfoPanel"
	infoPanel.Size = UDim2.fromOffset(350, 98)
	infoPanel.Position = UDim2.fromOffset(0, 311)
	infoPanel.BackgroundColor3 = NAV_COL.TabActive
	infoPanel.BorderSizePixel = 0
	infoPanel:SetAttribute("ZOffset", 5)
	addCorner(infoPanel, 6)
	addStroke(infoPanel, NAV_COL.BorderDark, 1)
	infoPanel.Parent = body

	local infoArtBorder = Instance.new("Frame")
	infoArtBorder.Name = "ArtBorder"
	infoArtBorder.Size = UDim2.fromOffset(59, 69)
	infoArtBorder.Position = UDim2.fromOffset(11, 14)
	infoArtBorder.BackgroundColor3 = Color3.fromRGB(20, 24, 28)
	infoArtBorder.BorderSizePixel = 0
	infoArtBorder.Visible = false
	infoArtBorder:SetAttribute("ZOffset", 6)
	infoArtBorder.Parent = infoPanel

	local infoArt = Instance.new("ImageLabel")
	infoArt.Name = "InfoArt"
	infoArt.Size = UDim2.fromOffset(49, 70)
	infoArt.Position = UDim2.fromOffset(14, 14)
	infoArt.BackgroundTransparency = 1
	infoArt:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(infoArt, "ui_chrome", "nav_bellhop")
	infoArt.Parent = infoPanel

	local infoTitle = ClassicTheme.createLabel(
		infoPanel,
		"InfoTitle",
		"Public Spaces",
		UDim2.fromOffset(246, 14),
		UDim2.fromOffset(74, 14),
		11,
		true,
		NAV_COL.TextDark
	)
	infoTitle.TextTruncate = Enum.TextTruncate.AtEnd
	infoTitle:SetAttribute("ZOffset", 7)

	local infoSubline = ClassicTheme.createLabel(
		infoPanel,
		"InfoSubline",
		"",
		UDim2.fromOffset(256, 13),
		UDim2.fromOffset(74, 28),
		10,
		false,
		NAV_COL.TextDark
	)
	infoSubline.Visible = false
	infoSubline:SetAttribute("ZOffset", 7)

	local infoBody = ClassicTheme.createLabel(
		infoPanel,
		"InfoBody",
		"All the cool places to meet and greet in Habbo Hotel! Find a room you like, click Go and start chatting with your fellow Habbos.",
		UDim2.fromOffset(260, 56),
		UDim2.fromOffset(74, 30),
		10,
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
		UDim2.fromOffset(58, 20),
		UDim2.fromOffset(162, 70),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		8
	)
	infoModifyBtn.Visible = false

	local infoFavBtn = createClassicPillButton(
		infoPanel,
		"InfoFavBtn",
		"+ Fav",
		UDim2.fromOffset(52, 20),
		UDim2.fromOffset(228, 70),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		8
	)
	infoFavBtn.Visible = false

	local infoGoBtn = createClassicPillButton(
		infoPanel,
		"InfoGoBtn",
		"Go",
		UDim2.fromOffset(52, 20),
		UDim2.fromOffset(288, 70),
		NAV_COL.ButtonBg,
		NAV_COL.TextDark,
		8
	)
	infoGoBtn.Visible = false

	local infoCloseBtn = Instance.new("TextButton")
	infoCloseBtn.Name = "InfoCloseBtn"
	infoCloseBtn.Text = ""
	infoCloseBtn.AutoButtonColor = false
	infoCloseBtn.Size = UDim2.fromOffset(13, 13)
	infoCloseBtn.Position = UDim2.fromOffset(330, 6)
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
		_roomsSubTab = "categories",
		_creatingRoom = false,
		_hideFullRooms = false,
		_searchQuery = "",
		_rooms = {},
		_currentRoomId = nil,
		_selectedPublicRoomId = nil,
		_selectedGuestRoomId = nil,
		_expandedCategories = {},
		_expandedGuestCats = {},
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
		_subTabSearchIcon = subTabSearchIcon,
		_subTabOwnBtn = subTabOwnBtn,
		_subTabOwnIcon = subTabOwnIcon,
		_subTabFavBtn = subTabFavBtn,
		_subTabFavIcon = subTabFavIcon,
		_roomsActionLeftBtn = roomsActionLeftBtn,
		_roomsHideFullBtn = roomsHideFullBtn,
		_ownCreateBanner = ownCreateBanner,
		_searchBarFrame = searchBarFrame,
		_searchBox = searchBox,
		_favHintFrame = favHintFrame,
		_roomsListCard = roomsListCard,
		_roomsListHeader = roomsListHeader,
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
		self._roomsSubTab = "categories"
		self._creatingRoom = false
		self._showBottomInfo = true
		refreshAll(self)
	end)

	pubActionLeftBtn.MouseButton1Click:Connect(function()
		if callbacks.onHotelView ~= nil then
			callbacks.onHotelView()
		end
	end)

	roomsActionLeftBtn.MouseButton1Click:Connect(function()
		if self._roomsSubTab == "categories" and not self._creatingRoom then
			if callbacks.onHotelView ~= nil then
				callbacks.onHotelView()
			end
		else
			self._roomsSubTab = "categories"
			self._creatingRoom = false
			self._selectedGuestRoomId = nil
			refreshAll(self)
		end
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

function NavigatorWindow.hide(self: NavigatorState)
	self.window:hide()
end

function NavigatorWindow.isOpen(self: NavigatorState): boolean
	return self.window:isVisible()
end

function NavigatorWindow.toggle(self: NavigatorState)
	if self.window:isVisible() then
		self.window:hide()
	else
		NavigatorWindow.show(self)
	end
end

return NavigatorWindow
