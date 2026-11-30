--!strict
--[[
	FurniStand.luau
	Authentic 1:1 2005-2007 Habbo Shockwave Bottom-Right Furni Info-Stand
	(pixel-exact match to classic `info_stand.window` + `object_interface.window` / reference image-26.png):
	- Floating transparent 226x124 container anchored flush bottom-right directly above the 50px bottom toolbar
	- Right-aligned isometric gray display pedestal (`info_plate`, native 94x50 pixelated)
	- Exact 1:1 native `hh_furni_small.cst` furni sprite centered cleanly on top of the gray pedestal
	- Rounded dark translucent gray nameplate pill (154x19) with crisp 1px #FFFFFF border overlapping front corner
	- Pure white (#FFFFFF) rounded pill action buttons with true 1px #000000 Frame UIStroke border,
	  crisp black pixel icons (`act_pick_blk`, `act_rotate_blk`, `act_move_blk` embedded natively in `ui_chrome`),
	  and bold black text in exact left-to-right order right above the bottom bar:
	  [Hand] Pick up  |  [Rotate] Rotate  |  [Move] Move
]]

local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type FurniStandCallbacks = {
	onMove: (itemId: string, defId: string, dir: number) -> (),
	onRotate: (itemId: string, x: number, y: number, nextDir: number) -> (),
	onPickup: (itemId: string) -> (),
	onToggle: (itemId: string) -> (),
	onClose: () -> (),
}

export type FurniStandInstance = {
	showFurni: (self: FurniStandInstance, data: any, canModify: boolean) -> (),
	refreshIfShowing: (self: FurniStandInstance, data: any, canModify: boolean) -> (),
	getSelectedItemId: (self: FurniStandInstance) -> string?,
	hide: (self: FurniStandInstance) -> (),
	destroy: (self: FurniStandInstance) -> (),
}

type StandState = {
	_callbacks: FurniStandCallbacks,
	_frame: Frame,
	_selectedItemId: string?,
	_currentData: any?,
	_titleLabel: TextLabel,
	_descLabel: TextLabel,
	_stateLabel: TextLabel,
	_furniSprite: ImageLabel,
	_useBtn: TextButton,
	_moveBtn: TextButton,
	_rotateBtn: TextButton,
	_pickupBtn: TextButton,
}

local FurniStand = {}
FurniStand.__index = FurniStand

local Z_BASE = 580000
local STAND_W = 226
local STAND_H = 124
-- Right-aligned isometric gray display pedestal (`info_plate`, 94x50 at x=124, y=12)
local PLATE_X = 124
local PLATE_Y = 12
local PLATE_W = 94
local PLATE_H = 50
local SPRITE_BASE_CX = PLATE_X + math.floor(PLATE_W * 0.5)
local SPRITE_BASE_Y = PLATE_Y + 32

local function setPillText(btn: TextButton, txt: string)
	local lbl = btn:FindFirstChild("Label")
	if lbl ~= nil and lbl:IsA("TextLabel") then
		lbl.Text = txt
	else
		btn.Text = txt
	end
end

-- Authentic 1:1 2005-2007 Habbo white rounded pill command button (matching image-26.png!):
-- Uses a child `Frame` (`PillBg`) for `UIStroke` so Roblox ALWAYS renders the crisp 1px #000000
-- outer border (a `UIStroke` directly on a `TextButton` defaults to Contextual text stroke!).
local function makeWhitePillBtn(
	parent: Instance,
	name: string,
	text: string,
	width: number,
	pos: UDim2,
	iconKey: string?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Text = ""
	btn.Size = UDim2.fromOffset(width, 20)
	btn.Position = pos
	btn.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn.AutoButtonColor = false
	btn.ZIndex = Z_BASE + 22
	btn.Parent = parent

	local pillBg = Instance.new("Frame")
	pillBg.Name = "PillBg"
	pillBg.Size = UDim2.fromScale(1, 1)
	pillBg.Position = UDim2.fromOffset(0, 0)
	pillBg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	pillBg.BorderSizePixel = 0
	pillBg.ZIndex = Z_BASE + 22
	pillBg.Parent = btn

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = pillBg

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(0, 0, 0)
	stroke.Thickness = 1
	stroke.Parent = pillBg

	-- Subtle classic 1px bottom bevel highlight inside the white pill
	local bevel = Instance.new("Frame")
	bevel.Name = "Bevel"
	bevel.Size = UDim2.new(1, -12, 0, 1)
	bevel.Position = UDim2.new(0, 6, 1, -2)
	bevel.BackgroundColor3 = Color3.fromRGB(204, 204, 204)
	bevel.BorderSizePixel = 0
	bevel.ZIndex = Z_BASE + 23
	bevel.Parent = pillBg

	local textOffsetX = 6
	if iconKey ~= nil then
		local ico = Instance.new("ImageLabel")
		ico.Name = "Icon"
		ico.BackgroundTransparency = 1
		ico.BorderSizePixel = 0
		ico.ResampleMode = Enum.ResamplerMode.Pixelated
		ico.ScaleType = Enum.ScaleType.Stretch
		ico.ZIndex = Z_BASE + 24
		local rect = RealV7SpriteCache.applySprite(ico, "ui_chrome", iconKey)
		if rect ~= nil then
			ico.Size = UDim2.fromOffset(rect.w, rect.h)
			ico.Position = UDim2.fromOffset(6, math.floor((20 - rect.h) * 0.5))
			textOffsetX = 6 + rect.w + 4
		else
			ico.Visible = false
		end
		ico.Parent = btn
	end

	local lbl = Instance.new("TextLabel")
	lbl.Name = "Label"
	lbl.BackgroundTransparency = 1
	lbl.BorderSizePixel = 0
	lbl.Size = UDim2.new(1, -(textOffsetX + 4), 1, -1)
	lbl.Position = UDim2.fromOffset(textOffsetX, 0)
	lbl.Font = ClassicTheme.FontBold
	lbl.TextSize = 11
	lbl.TextColor3 = Color3.fromRGB(0, 0, 0)
	lbl.TextXAlignment = if iconKey ~= nil then Enum.TextXAlignment.Left else Enum.TextXAlignment.Center
	lbl.TextYAlignment = Enum.TextYAlignment.Center
	lbl.Text = text
	lbl.ZIndex = Z_BASE + 24
	lbl.Parent = btn

	btn.MouseEnter:Connect(function()
		pillBg.BackgroundColor3 = Color3.fromRGB(234, 234, 234)
	end)
	btn.MouseLeave:Connect(function()
		pillBg.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	end)
	btn.MouseButton1Down:Connect(function()
		pillBg.BackgroundColor3 = Color3.fromRGB(214, 214, 214)
	end)
	btn.MouseButton1Up:Connect(function()
		pillBg.BackgroundColor3 = Color3.fromRGB(234, 234, 234)
	end)

	return btn
end

local function resolvePreviewSpriteKey(defId: string, dir: number?, state: number?): string
	local st = state or 0
	local d = dir or 2
	local candidates = {
		string.format("%s_%d_%d", defId, d, st),
		string.format("%s_%d_0", defId, d),
		string.format("%s_2_%d", defId, st),
		string.format("%s_2_0", defId),
		string.format("%s_4_%d", defId, st),
		string.format("%s_4_0", defId),
		string.format("%s_0_%d", defId, st),
		string.format("%s_0_0", defId),
	}
	for _, k in ipairs(candidates) do
		if RealV7SpriteCache.getRect("furni", k) ~= nil then
			return k
		end
	end
	return defId .. "_0_0"
end

function FurniStand.new(parent: Instance, callbacks: FurniStandCallbacks): FurniStandInstance
	-- Floating transparent 226x124 container anchored flush bottom-right directly above the 50px bottom toolbar
	local frame = Instance.new("Frame")
	frame.Name = "FurniInfoStand"
	frame.Size = UDim2.fromOffset(STAND_W, STAND_H)
	frame.Position = UDim2.new(1, -(STAND_W + 8), 1, -(STAND_H + 50))
	frame.BackgroundTransparency = 1
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.ZIndex = Z_BASE
	frame.Parent = parent

	-- Right-aligned isometric gray display pedestal (`info_plate`, native 94x50 pixelated)
	local plateImg = Instance.new("ImageLabel")
	plateImg.Name = "InfoPlate"
	plateImg.Size = UDim2.fromOffset(PLATE_W, PLATE_H)
	plateImg.Position = UDim2.fromOffset(PLATE_X, PLATE_Y)
	plateImg.BackgroundTransparency = 1
	plateImg.ScaleType = Enum.ScaleType.Stretch
	plateImg.ResampleMode = Enum.ResamplerMode.Pixelated
	plateImg.ZIndex = Z_BASE + 2
	RealV7SpriteCache.applySprite(plateImg, "ui_chrome", "info_plate")
	plateImg.Parent = frame

	-- Exact 1:1 native pixel-art furni icon standing cleanly centered on top of `InfoPlate`!
	local furniSprite = Instance.new("ImageLabel")
	furniSprite.Name = "FurniSprite"
	furniSprite.BackgroundTransparency = 1
	furniSprite.ScaleType = Enum.ScaleType.Stretch
	furniSprite.ResampleMode = Enum.ResamplerMode.Pixelated
	furniSprite.ZIndex = Z_BASE + 5
	furniSprite.Parent = frame

	-- Iconic rounded dark-gray translucent nameplate pill (154x19) with crisp 1px #FFFFFF border
	-- overlapping the bottom-front tip of `info_plate` (1:1 match to reference image-26.png!)
	local namePill = Instance.new("Frame")
	namePill.Name = "NamePill"
	namePill.Size = UDim2.fromOffset(154, 19)
	namePill.Position = UDim2.fromOffset(64, 50)
	namePill.BackgroundColor3 = Color3.fromRGB(72, 72, 72)
	namePill.BackgroundTransparency = 0.22
	namePill.BorderSizePixel = 0
	namePill.ZIndex = Z_BASE + 11
	namePill.Parent = frame

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(0, 9)
	pillCorner.Parent = namePill

	local pillStroke = Instance.new("UIStroke")
	pillStroke.Color = Color3.fromRGB(255, 255, 255)
	pillStroke.Thickness = 1
	pillStroke.Parent = namePill

	local titleLabel = ClassicTheme.createLabel(
		namePill,
		"FurniTitle",
		"Furniture",
		UDim2.new(1, -16, 1, 0),
		UDim2.fromOffset(8, 0),
		11,
		false,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Center
	)
	titleLabel.TextTruncate = Enum.TextTruncate.AtEnd
	titleLabel.ZIndex = Z_BASE + 12

	-- Kept hidden cleanly to match image-26.png's uncluttered empty space above the white pills
	local descLabel = ClassicTheme.createLabel(
		frame,
		"Desc",
		"",
		UDim2.fromOffset(210, 14),
		UDim2.fromOffset(8, 72),
		10,
		false,
		Color3.fromRGB(255, 255, 255),
		Enum.TextXAlignment.Right
	)
	descLabel.Visible = false
	descLabel.ZIndex = Z_BASE + 12

	-- Compact interactive state badge (only visible for interactive dice/gate/power items)
	local stateLabel = ClassicTheme.createLabel(
		frame,
		"State",
		"",
		UDim2.fromOffset(100, 14),
		UDim2.fromOffset(8, 78),
		9,
		true,
		Color3.fromRGB(255, 224, 110),
		Enum.TextXAlignment.Right
	)
	stateLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	stateLabel.TextStrokeTransparency = 0.15
	stateLabel.Visible = false
	stateLabel.ZIndex = Z_BASE + 12

	-- Exact 1:1 white rounded pill buttons sitting 4px above the bottom bar (matching image-26.png!):
	-- [Hand] Pick up  |  [Rotate arrow] Rotate  |  [4-way move] Move
	local pickupBtn = makeWhitePillBtn(frame, "Pickup", "Pick up", 74, UDim2.fromOffset(2, 100), "act_pick_blk")
	local rotateBtn = makeWhitePillBtn(frame, "Rotate", "Rotate", 70, UDim2.fromOffset(80, 100), "act_rotate_blk")
	local moveBtn = makeWhitePillBtn(frame, "Move", "Move", 64, UDim2.fromOffset(154, 100), "act_move_blk")
	local useBtn = makeWhitePillBtn(frame, "Use", "Use", 104, UDim2.fromOffset(114, 75), nil)

	local self: StandState = {
		_callbacks = callbacks,
		_frame = frame,
		_selectedItemId = nil,
		_currentData = nil,
		_titleLabel = titleLabel,
		_descLabel = descLabel,
		_stateLabel = stateLabel,
		_furniSprite = furniSprite,
		_useBtn = useBtn,
		_moveBtn = moveBtn,
		_rotateBtn = rotateBtn,
		_pickupBtn = pickupBtn,
	}

	useBtn.MouseButton1Click:Connect(function()
		if self._selectedItemId ~= nil then
			callbacks.onToggle(self._selectedItemId)
		end
	end)

	moveBtn.MouseButton1Click:Connect(function()
		local d = self._currentData
		if d ~= nil then
			callbacks.onMove(d.itemId, d.defId, d.dir)
		end
	end)

	rotateBtn.MouseButton1Click:Connect(function()
		local d = self._currentData
		if d ~= nil and d.def ~= nil then
			local dirs = d.def.allowedDirs
			local nextDir = dirs[1] or 0
			for i, allowed in dirs do
				if allowed == d.dir then
					nextDir = dirs[(i % #dirs) + 1]
					break
				end
			end
			callbacks.onRotate(d.itemId, d.x, d.y, nextDir)
		end
	end)

	pickupBtn.MouseButton1Click:Connect(function()
		if self._selectedItemId ~= nil then
			callbacks.onPickup(self._selectedItemId)
		end
	end)

	setmetatable(self :: any, FurniStand)
	return (self :: any) :: FurniStandInstance
end

function FurniStand.showFurni(self: StandState, data: any, canModify: boolean)
	local def = data.def
	if def == nil then
		return
	end
	self._selectedItemId = data.itemId
	self._currentData = data
	self._titleLabel.Text = def.name
	self._descLabel.Text = def.description
	self._descLabel.Visible = false

	-- Render EXACT 1:1 authentic Sulake hh_furni_small.cst pixel-art icon centered cleanly on top
	-- of the isometric gray `info_plate` (exact 1:1 match to reference image-26.png!).
	-- Never stretches or pixel-distorts oversized room sprites!
	local smallRect = RealV7SpriteCache.applySprite(self._furniSprite, "furni_small", def.defId .. "_small")
	if smallRect ~= nil then
		local sw = smallRect.w
		local sh = smallRect.h
		self._furniSprite.Size = UDim2.fromOffset(sw, sh)
		local px = math.round(SPRITE_BASE_CX - sw * 0.5)
		local py = math.max(0, SPRITE_BASE_Y - sh + (if def.isRug then 7 else 2))
		self._furniSprite.Position = UDim2.fromOffset(px, py)
		self._furniSprite.Visible = true
	else
		local key = resolvePreviewSpriteKey(def.defId, data.dir, data.state)
		local rect = RealV7SpriteCache.applySprite(self._furniSprite, "furni", key)
		if rect ~= nil then
			local maxW = 52
			local maxH = 44
			local scale = math.min(1.0, maxW / math.max(1, rect.w), maxH / math.max(1, rect.h))
			local sw = math.max(16, math.round(rect.w * scale))
			local sh = math.max(16, math.round(rect.h * scale))
			self._furniSprite.Size = UDim2.fromOffset(sw, sh)
			local px = math.round(SPRITE_BASE_CX - sw * 0.5)
			local py = math.max(0, SPRITE_BASE_Y - sh + 2)
			self._furniSprite.Position = UDim2.fromOffset(px, py)
			self._furniSprite.Visible = true
		else
			self._furniSprite.Visible = false
		end
	end

	local isInteractive = (def.interactionType ~= "none" and def.stateCount > 1)
	if def.interactionType == "dispenser" then
		local itemName = if def.dispenseItem == "cola" or def.dispenseItem == "Cola"
			then "Habbo Cola"
			elseif def.dispenseItem == "tea" or def.dispenseItem == "Tea" then "Hot Tea"
			elseif def.dispenseItem == "icecream" then "Ice Cream"
			else "Drink"
		self._stateLabel.Text = ""
		self._stateLabel.Visible = false
		setPillText(self._useBtn, "Get " .. itemName)
		self._useBtn.Visible = true
	elseif def.interactionType == "gate" then
		self._stateLabel.Text = if data.state == 1 then "Gate: OPEN" else "Gate: CLOSED"
		self._stateLabel.Visible = true
		setPillText(self._useBtn, if data.state == 1 then "Close Gate" else "Open Gate")
		self._useBtn.Visible = canModify
	elseif def.interactionType == "dice" then
		self._stateLabel.Text = if data.state >= 1 then ("Rolled: " .. tostring(data.state)) else "Click Roll!"
		self._stateLabel.Visible = true
		setPillText(self._useBtn, "Roll Dice")
		self._useBtn.Visible = true
	elseif isInteractive then
		self._stateLabel.Text = if data.state == 1 then "Power: ON" else "Power: OFF"
		self._stateLabel.Visible = true
		setPillText(self._useBtn, if data.state == 1 then "Turn Off" else "Turn On")
		self._useBtn.Visible = true
	else
		self._stateLabel.Text = ""
		self._stateLabel.Visible = false
		self._useBtn.Visible = false
	end

	self._moveBtn.Visible = canModify
	self._rotateBtn.Visible = canModify and #def.allowedDirs > 1
	self._pickupBtn.Visible = canModify
	-- Sit Use pill cleanly above the main row when owner controls are visible, or flush on bottom row for guests
	if canModify then
		self._useBtn.Position = UDim2.fromOffset(114, 75)
	else
		self._useBtn.Position = UDim2.fromOffset(114, 100)
	end
	self._frame.Visible = true
end

function FurniStand.refreshIfShowing(self: StandState, data: any, canModify: boolean)
	if self._frame.Visible and self._selectedItemId == data.itemId then
		FurniStand.showFurni(self, data, canModify)
	end
end

function FurniStand.getSelectedItemId(self: StandState): string?
	return self._selectedItemId
end

function FurniStand.hide(self: StandState)
	self._selectedItemId = nil
	self._currentData = nil
	self._frame.Visible = false
end

function FurniStand.destroy(self: StandState)
	self._frame:Destroy()
end

return FurniStand
