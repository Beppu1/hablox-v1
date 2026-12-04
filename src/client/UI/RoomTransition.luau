--!strict
--[[
	RoomTransition.luau
	Stage 1 — Authentic 2005 Shockwave Room-Entry Loader (`habbo_simple.window` + `room_loader_small.window`).
	Primary Sources:
	- Quackster/habbo_src `release7/hh_room/Cast External ParentScript 3 - Room Interface Class.ls` (lines 440–500):
	    * `createWindow(pLoaderBarID, "habbo_simple.window")` merged with `"room_loader_small.window"`, centered
	    * `showLoadingBar(tCastLoadId, [#buffer: tBuffer, #bgColor: rgb(255, 255, 255)])`
	    * `showTrashCover` opaque rgb(0, 0, 0) backdrop (blend=100); `hideLoaderBar` removes immediately (no alpha fade)
	- StargazerDevelopments/Habbo-Client-V9 `hh_interface.cst :: "habbo_simple.window"` (dated 22.9.2003):
	    * 12px outer frame (`win_tl..win_br`, center `rgb(103, 148, 167)`), 30% drop shadow (`shadow_tr/bl/br`, +4px)
	    * No title bar, no dotted grille, no hotel icon
	- StargazerDevelopments/Habbo-Client-V9 `hh_room.cst :: "room_loader_small.window"` (dated 17.12.2002):
	    * 188x82 content box (`content_tl..content_br`, center `rgb(239, 239, 239)`)
	    * `general_loader_text` at (10, 11) 165x24 centered 9pt (`room_loading=Loading room...`)
	    * `gen_loaderbar` at (10, 37) 165x13 white (#FFFFFF) buffer holding centered 128x13 #808080 bar
	    * `room_cancel` model-1 button at (63, 53) 62x20 (`cancel=Cancel`)
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type RoomTransitionInstance = {
	showLoading: (self: RoomTransitionInstance, roomName: string, onCancel: (() -> ())?) -> (),
	complete: (self: RoomTransitionInstance) -> (),
	cancel: (self: RoomTransitionInstance) -> (),
	update: (self: RoomTransitionInstance, dt: number) -> (),
	destroy: (self: RoomTransitionInstance) -> (),
}

type TransitionState = {
	_overlay: Frame,
	_card: Frame,
	_roomLabel: TextLabel,
	_barFill: Frame,
	_active: boolean,
	_completed: boolean,
	_drawPoint: number,
	_frameAccum: number,
	_elapsed: number,
	_defaultOnCancel: (() -> ())?,
	_onCancel: (() -> ())?,
	_resizeConn: RBXScriptConnection?,
}

local RoomTransition = {}
RoomTransition.__index = RoomTransition

local TRANS_Z = 650000
local CONTENT_W = 188
local CONTENT_H = 82
local BORDER_PX = 12
local WIN_W = CONTENT_W + BORDER_PX * 2 -- 212 px
local WIN_H = CONTENT_H + BORDER_PX * 2 -- 106 px
local BAR_W = 128
local BAR_H = 13
local MAX_FILL_W = BAR_W - 4 -- 124 px (2px inset each side per Loading Bar Class.ls)
local FILL_H = BAR_H - 4 -- 9 px
local BAR_GRAY = Color3.fromRGB(128, 128, 128)
local WHITE = Color3.fromRGB(255, 255, 255)
local CONTENT_BG = Color3.fromRGB(239, 239, 239) -- hh_interface.cst content.middle.middle
local WIN_BG = Color3.fromRGB(103, 148, 167) -- hh_interface.cst window.middle.middle
local SHADOW_BG = Color3.fromRGB(0, 0, 0) -- hh_interface.cst shadow.pixel
local TEMPO_HZ = 24

local function addSlice(parent: Instance, name: string, key: string, x: number, y: number, w: number, h: number, z: number, trans: number?): ImageLabel
	local img = Instance.new("ImageLabel")
	img.Name = name
	img.Position = UDim2.fromOffset(x, y)
	img.Size = UDim2.fromOffset(w, h)
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.ResampleMode = Enum.ResamplerMode.Pixelated
	img.ScaleType = Enum.ScaleType.Stretch
	img.ImageTransparency = trans or 0
	img.ZIndex = z
	RealV7SpriteCache.applySprite(img, "ui_chrome", key)
	img.Parent = parent
	return img
end

local function centerCard(overlay: Frame, card: Frame)
	local abs = overlay.AbsoluteSize
	local w = if abs ~= nil and abs.X > 0 then abs.X else 720
	local h = if abs ~= nil and abs.Y > 0 then abs.Y else 486
	card.Position = UDim2.fromOffset(math.floor(w * 0.5 - WIN_W * 0.5), math.floor(h * 0.5 - WIN_H * 0.5))
end

function RoomTransition.new(parent: Instance, defaultOnCancel: (() -> ())?): RoomTransitionInstance
	-- Opaque #000000 Trash Cover above room stage & below 54px bottom bar (Room Interface Class.ls `showTrashCover`)
	local overlay = Instance.new("Frame")
	overlay.Name = "RoomTransitionOverlay"
	overlay.Size = UDim2.new(1, 0, 1, -54)
	overlay.Position = UDim2.fromOffset(0, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	overlay.BackgroundTransparency = 0
	overlay.BorderSizePixel = 0
	overlay.Active = true
	overlay.ZIndex = TRANS_Z
	overlay.Visible = false
	overlay.Parent = parent

	-- Centered `habbo_simple.window` (212x106)
	local card = Instance.new("Frame")
	card.Name = "LoadingCard"
	card.Size = UDim2.fromOffset(WIN_W, WIN_H)
	card.BackgroundTransparency = 1
	card.BorderSizePixel = 0
	card.ZIndex = TRANS_Z + 1
	card.Parent = overlay

	-- 30% drop shadow (+4px offset per habbo_simple.window: blend=30 => ImageTransparency=0.70)
	local shadowFill = Instance.new("Frame")
	shadowFill.Name = "ShadowFill"
	shadowFill.Size = UDim2.fromOffset(WIN_W - 11, WIN_H - 11)
	shadowFill.Position = UDim2.fromOffset(4, 4)
	shadowFill.BackgroundColor3 = SHADOW_BG
	shadowFill.BackgroundTransparency = 0.70
	shadowFill.BorderSizePixel = 0
	shadowFill.ZIndex = TRANS_Z + 1
	shadowFill.Parent = card
	addSlice(card, "ShadowTR", "shadow_tr", WIN_W - 7, 4, 11, 11, TRANS_Z + 1, 0.70)
	addSlice(card, "ShadowBL", "shadow_bl", 4, WIN_H - 7, 11, 11, TRANS_Z + 1, 0.70)
	addSlice(card, "ShadowBR", "shadow_br", WIN_W - 7, WIN_H - 7, 11, 11, TRANS_Z + 1, 0.70)

	-- Authentic `habbo_simple.window` 9-slice frame (`win_tl..win_br` over #6794A7)
	local winCenter = Instance.new("Frame")
	winCenter.Name = "WinCenter"
	winCenter.Size = UDim2.fromOffset(WIN_W - 24, WIN_H - 24)
	winCenter.Position = UDim2.fromOffset(12, 12)
	winCenter.BackgroundColor3 = WIN_BG
	winCenter.BorderSizePixel = 0
	winCenter.ZIndex = TRANS_Z + 2
	winCenter.Parent = card

	addSlice(card, "WinTL", "win_tl", 1, 1, 11, 11, TRANS_Z + 2)
	addSlice(card, "WinTM", "win_tm", 12, 0, WIN_W - 24, 12, TRANS_Z + 2)
	addSlice(card, "WinTR", "win_tr", WIN_W - 12, 1, 11, 11, TRANS_Z + 2)
	addSlice(card, "WinML", "win_ml", 0, 12, 12, WIN_H - 24, TRANS_Z + 2)
	addSlice(card, "WinMR", "win_mr", WIN_W - 12, 12, 12, WIN_H - 24, TRANS_Z + 2)
	addSlice(card, "WinBL", "win_bl", 1, WIN_H - 12, 11, 11, TRANS_Z + 2)
	addSlice(card, "WinBM", "win_bm", 12, WIN_H - 12, WIN_W - 24, 12, TRANS_Z + 2)
	addSlice(card, "WinBR", "win_br", WIN_W - 12, WIN_H - 12, 11, 11, TRANS_Z + 2)

	-- Inner `room_loader_small.window` 188x82 content box at (12, 12) (`content_tl..content_br` over #EFEFEF)
	local well = Instance.new("Frame")
	well.Name = "Well"
	well.Size = UDim2.fromOffset(CONTENT_W, CONTENT_H)
	well.Position = UDim2.fromOffset(BORDER_PX, BORDER_PX)
	well.BackgroundColor3 = CONTENT_BG
	well.BorderSizePixel = 0
	well.ZIndex = TRANS_Z + 3
	well.Parent = card

	addSlice(well, "ContentTL", "content_tl", 0, 0, 6, 6, TRANS_Z + 3)
	addSlice(well, "ContentTM", "content_tm", 6, 0, CONTENT_W - 13, 6, TRANS_Z + 3)
	addSlice(well, "ContentTR", "content_tr", CONTENT_W - 7, 0, 7, 6, TRANS_Z + 3)
	addSlice(well, "ContentML", "content_ml", 0, 6, 6, CONTENT_H - 13, TRANS_Z + 3)
	addSlice(well, "ContentMR", "content_mr", CONTENT_W - 7, 6, 7, CONTENT_H - 13, TRANS_Z + 3)
	addSlice(well, "ContentBL", "content_bl", 0, CONTENT_H - 7, 6, 7, TRANS_Z + 3)
	addSlice(well, "ContentBM", "content_bm", 6, CONTENT_H - 7, CONTENT_W - 13, 7, TRANS_Z + 3)
	addSlice(well, "ContentBR", "content_br", CONTENT_W - 7, CONTENT_H - 7, 7, 7, TRANS_Z + 3)

	-- `general_loader_text` at (10, 11), 165x24, centered, 9pt, verbatim `room_loading=Loading room...`
	local roomLabel = ClassicTheme.createLabel(
		well,
		"RoomName",
		"Loading room...",
		UDim2.fromOffset(165, 24),
		UDim2.fromOffset(10, 11),
		9,
		false,
		Color3.fromRGB(0, 0, 0),
		Enum.TextXAlignment.Center
	)
	roomLabel.ZIndex = TRANS_Z + 4

	-- `gen_loaderbar` at (10, 37), 165x13 white (#FFFFFF) buffer holding centered 128x13 #808080 loading bar
	local barBuffer = Instance.new("Frame")
	barBuffer.Name = "BarTrack"
	barBuffer.Size = UDim2.fromOffset(165, BAR_H)
	barBuffer.Position = UDim2.fromOffset(10, 37)
	barBuffer.BackgroundColor3 = WHITE
	barBuffer.BorderSizePixel = 0
	barBuffer.ZIndex = TRANS_Z + 4
	barBuffer.Parent = well

	-- Centered 128x13 outer #808080 border drawn inward
	local barOutline = Instance.new("Frame")
	barOutline.Name = "BarOutline"
	barOutline.Size = UDim2.fromOffset(BAR_W, BAR_H)
	barOutline.Position = UDim2.fromOffset(math.floor((165 - BAR_W) * 0.5), 0)
	barOutline.BackgroundColor3 = BAR_GRAY
	barOutline.BorderSizePixel = 0
	barOutline.ZIndex = TRANS_Z + 5
	barOutline.Parent = barBuffer

	local barInnerBg = Instance.new("Frame")
	barInnerBg.Name = "BarInnerBg"
	barInnerBg.Size = UDim2.fromOffset(BAR_W - 2, BAR_H - 2)
	barInnerBg.Position = UDim2.fromOffset(1, 1)
	barInnerBg.BackgroundColor3 = WHITE
	barInnerBg.BorderSizePixel = 0
	barInnerBg.ZIndex = TRANS_Z + 6
	barInnerBg.Parent = barOutline

	local barFill = Instance.new("Frame")
	barFill.Name = "BarFill"
	barFill.Size = UDim2.fromOffset(0, FILL_H)
	barFill.Position = UDim2.fromOffset(1, 1) -- (2, 2) relative to barOutline
	barFill.BackgroundColor3 = BAR_GRAY
	barFill.BorderSizePixel = 0
	barFill.ZIndex = TRANS_Z + 7
	barFill.Parent = barInnerBg

	-- `room_cancel` model-1 button at (63, 53), 62x20 (`cancel=Cancel`)
	local cancelBtn = ClassicTheme.createRealButton(
		well,
		"CancelBtn",
		"Cancel",
		62,
		UDim2.fromOffset(63, 53),
		TRANS_Z + 5
	)

	centerCard(overlay, card)
	local resizeConn = overlay:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		centerCard(overlay, card)
	end)

	local self: TransitionState = {
		_overlay = overlay,
		_card = card,
		_roomLabel = roomLabel,
		_barFill = barFill,
		_active = false,
		_completed = false,
		_drawPoint = 0,
		_frameAccum = 0,
		_elapsed = 0,
		_defaultOnCancel = defaultOnCancel,
		_onCancel = nil,
		_resizeConn = resizeConn,
	}
	setmetatable(self :: any, RoomTransition)

	cancelBtn.MouseButton1Click:Connect(function()
		RoomTransition.cancel(self)
	end)

	return (self :: any) :: RoomTransitionInstance
end

function RoomTransition.showLoading(self: TransitionState, _roomName: string, onCancel: (() -> ())?)
	-- Verbatim external_texts.txt `room_loading=Loading room...`
	self._roomLabel.Text = "Loading room..."
	self._active = true
	self._completed = false
	self._drawPoint = 0
	self._frameAccum = 0
	self._elapsed = 0
	self._onCancel = if onCancel ~= nil then onCancel else self._defaultOnCancel
	self._barFill.Size = UDim2.fromOffset(0, FILL_H)
	centerCard(self._overlay, self._card)
	self._overlay.Visible = true
end

function RoomTransition.complete(self: TransitionState)
	if self._active then
		self._completed = true
		self._drawPoint = MAX_FILL_W
		self._barFill.Size = UDim2.fromOffset(MAX_FILL_W, FILL_H)
		-- Hide immediately on room load completion (`hideLoaderBar` removes window cleanly with zero fade)
		self._active = false
		self._overlay.Visible = false
		self._onCancel = nil
	end
end

function RoomTransition.cancel(self: TransitionState)
	if not self._active then
		return
	end
	local cb = self._onCancel
	self._active = false
	self._completed = false
	self._overlay.Visible = false
	self._onCancel = nil
	if cb ~= nil then
		cb()
	end
end

function RoomTransition.update(self: TransitionState, dt: number)
	if not self._active then
		return
	end
	local safeDt = math.clamp(dt, 0, 0.25)
	self._elapsed += safeDt
	self._frameAccum += safeDt
	local stepInterval = 1 / TEMPO_HZ
	while self._frameAccum >= stepInterval do
		self._frameAccum -= stepInterval
		if self._completed then
			self._active = false
			self._overlay.Visible = false
			return
		end
		-- Advance whole pixels up to 85% while awaiting server snapshot (`Loading Bar Class.ls`)
		local capPx = math.floor(MAX_FILL_W * 0.85)
		if self._drawPoint < capPx then
			self._drawPoint = math.min(capPx, self._drawPoint + 4)
			self._barFill.Size = UDim2.fromOffset(self._drawPoint, FILL_H)
		end
	end
end

function RoomTransition.destroy(self: TransitionState)
	if self._resizeConn ~= nil then
		self._resizeConn:Disconnect()
		self._resizeConn = nil
	end
	self._overlay:Destroy()
end

return RoomTransition
