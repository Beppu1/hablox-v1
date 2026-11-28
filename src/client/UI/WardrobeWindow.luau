--!strict
--[[
	WardrobeWindow.luau
	Authentic 1:1 2005-2006 Habbo Hotel "Change Your Look" Avatar Editor
	(modeled directly on `hh_registrat.cst` character creator + Habborator reference):
	- REAL 12-layer Shockwave V7 Habbo avatar standing on `info_plate` stone tile!
	- Full 8-direction rotation (`dir = 0..7`) via real `char_btn_left` / `char_btn_right`
	- Real `radio_on` / `radio_off` Boy & Girl selectors
	- Edits authentic V7 25-digit figure strings (hr, hd, lg, sh, ch) + color swatch picker
	- Real 3-slice `button.a` [Randomize] & [Save Changes] buttons
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local FigureCodec = require(Shared.Avatar.FigureCodec)
local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type WardrobeCallbacks = {
	onSaveLook: (figure: string, gender: "M" | "F") -> (),
}

export type WardrobeInstance = {
	window: WindowManager.WindowHandle,
	openWithLook: (self: WardrobeInstance, figure: string, gender: "M" | "F") -> (),
	toggleWithLook: (self: WardrobeInstance, figure: string, gender: "M" | "F") -> (),
}

type PartKey = "hr" | "hd" | "ch" | "lg" | "sh"

type AvatarLayerWidget = {
	part: string,
	img: ImageLabel,
}

type WardrobeState = {
	window: WindowManager.WindowHandle,
	_callbacks: WardrobeCallbacks,
	_parts: { [PartKey]: { setId: number, colorId: number } },
	_gender: "M" | "F",
	_activePart: PartKey,
	_previewDir: number,
	_partButtons: { [PartKey]: TextButton },
	_boyRadioImg: ImageLabel,
	_girlRadioImg: ImageLabel,
	_styleLabel: TextLabel,
	_swatchContainer: Frame,
	_avatarLayers: { AvatarLayerWidget },
}

local WardrobeWindow = {}
WardrobeWindow.__index = WardrobeWindow

local PART_CATALOG: { [PartKey]: { label: string, sets: { number }, colors: { number } } } = {
	hr = {
		label = "Hair",
		sets = { 100, 105, 110, 115, 120, 500, 505, 510 },
		colors = { 1, 2, 3, 4, 5, 6, 7, 8 },
	},
	hd = {
		label = "Skin",
		sets = { 180, 185, 190, 600, 605 },
		colors = { 1, 2, 3, 4, 5, 6 },
	},
	ch = {
		label = "Shirt",
		sets = { 210, 215, 220, 225, 630, 635 },
		colors = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 },
	},
	lg = {
		label = "Pants",
		sets = { 270, 275, 280, 700, 705 },
		colors = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 },
	},
	sh = {
		label = "Shoes",
		sets = { 290, 295, 300, 730, 735 },
		colors = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 },
	},
}

local LAYER_ORDER = { "lh", "ls", "bd", "sh", "lg", "ch", "hd", "fc", "ey", "hr", "rh", "rs" }

local function rgbColor(partKey: string, colorId: number): Color3
	local rgb = FigureCodec.resolvePartRGB(partKey, colorId)
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function updatePreview(self: WardrobeState)
	local skinC = rgbColor("hd", self._parts.hd.colorId)
	local hairC = rgbColor("hr", self._parts.hr.colorId)
	local shirtC = rgbColor("ch", self._parts.ch.colorId)
	local pantsC = rgbColor("lg", self._parts.lg.colorId)
	local shoeC = rgbColor("sh", self._parts.sh.colorId)
	local dir = self._previewDir % 8

	for _, layer in self._avatarLayers do
		local tint = Color3.fromRGB(255, 255, 255)
		if layer.part == "bd" or layer.part == "hd" or layer.part == "lh" or layer.part == "rh" then
			tint = skinC
		elseif layer.part == "hr" then
			tint = hairC
		elseif layer.part == "ch" or layer.part == "ls" or layer.part == "rs" then
			tint = shirtC
		elseif layer.part == "lg" then
			tint = pantsC
		elseif layer.part == "sh" then
			tint = shoeC
		end

		local spriteKey = string.format("std_%s_001_%d_0", layer.part, dir)
		local rect = RealV7SpriteCache.applySprite(layer.img, "avatars", spriteKey, tint)
		if rect == nil then
			-- Graceful fallback for back-facing face/eyes (not drawn from behind)
			layer.img.Visible = false
		else
			layer.img.Size = UDim2.fromOffset(rect.w, rect.h)
			layer.img.Position = UDim2.fromOffset(59 - rect.ax, 134 - rect.ay)
			layer.img.Visible = true
		end
	end

	RealV7SpriteCache.applySprite(self._boyRadioImg, "ui_chrome", if self._gender == "M" then "radio_on" else "radio_off")
	RealV7SpriteCache.applySprite(self._girlRadioImg, "ui_chrome", if self._gender == "F" then "radio_on" else "radio_off")
end

local function rebuildSwatches(self: WardrobeState)
	for _, child in self._swatchContainer:GetChildren() do
		if child:IsA("GuiObject") then
			child:Destroy()
		end
	end

	local cat = PART_CATALOG[self._activePart]
	local current = self._parts[self._activePart]
	self._styleLabel.Text = string.format("%s Style #%d", cat.label, current.setId)

	for partKey, btn in self._partButtons do
		local isAct = (partKey == self._activePart)
		btn.BackgroundColor3 = if isAct then Color3.fromRGB(255, 255, 255) else ClassicTheme.Colors.ButtonTabIdle
		btn.TextColor3 = Color3.fromRGB(0, 0, 0)
	end

	local cols = 6
	for idx, colorId in cat.colors do
		local row = (idx - 1) // cols
		local col = (idx - 1) % cols
		local sw = Instance.new("TextButton")
		sw.Name = "C_" .. tostring(colorId)
		sw.Text = ""
		sw.Size = UDim2.fromOffset(24, 22)
		sw.Position = UDim2.fromOffset(8 + col * 28, 8 + row * 26)
		sw.BackgroundColor3 = rgbColor(self._activePart, colorId)
		sw.BorderSizePixel = if colorId == current.colorId then 2 else 1
		sw.BorderColor3 = if colorId == current.colorId
			then Color3.fromRGB(255, 214, 0)
			else Color3.fromRGB(0, 0, 0)
		sw:SetAttribute("ZOffset", 7)
		sw.Parent = self._swatchContainer

		sw.MouseButton1Click:Connect(function()
			self._parts[self._activePart].colorId = colorId
			updatePreview(self)
			rebuildSwatches(self)
		end)
	end
end

local function encodeCurrentFigure(self: WardrobeState): string
	return FigureCodec.encode({
		hr = self._parts.hr,
		hd = self._parts.hd,
		lg = self._parts.lg,
		sh = self._parts.sh,
		ch = self._parts.ch,
	})
end

local function makeArrowBtn(parent: Instance, name: string, key: string, pos: UDim2, zOff: number): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Text = ""
	btn.Size = UDim2.fromOffset(17, 17)
	btn.Position = pos
	btn.BackgroundTransparency = 1
	btn.BorderSizePixel = 0
	btn:SetAttribute("ZOffset", zOff)
	btn.Parent = parent

	local img = Instance.new("ImageLabel")
	img.Size = UDim2.fromOffset(17, 17)
	img.BackgroundTransparency = 1
	img:SetAttribute("ZOffset", zOff + 1)
	RealV7SpriteCache.applySprite(img, "ui_chrome", key)
	img.Parent = btn
	return btn
end

function WardrobeWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: WardrobeCallbacks): WardrobeInstance
	local win = wm:createWindow("wardrobe", "Change Your Look", 346, 316, 420, 56, nil)
	local body = win.body

	-- Left preview pedestal (recessed white card + real `info_plate` + REAL 12-layer Habbo avatar!)
	local previewBox = ClassicTheme.createContentBox(
		body,
		"PreviewBox",
		UDim2.fromOffset(118, 224),
		UDim2.fromOffset(0, 0),
		Color3.fromRGB(218, 232, 240),
		4
	)

	local plateImg = Instance.new("ImageLabel")
	plateImg.Name = "InfoPlate"
	plateImg.Size = UDim2.fromOffset(94, 50)
	plateImg.Position = UDim2.fromOffset(12, 108)
	plateImg.BackgroundTransparency = 1
	plateImg:SetAttribute("ZOffset", 5)
	RealV7SpriteCache.applySprite(plateImg, "ui_chrome", "info_plate")
	plateImg.Parent = previewBox

	local avatarLayers: { AvatarLayerWidget } = {}
	for idx, part in LAYER_ORDER do
		local img = Instance.new("ImageLabel")
		img.Name = "Part_" .. part
		img.BackgroundTransparency = 1
		img:SetAttribute("ZOffset", 6 + idx)
		img.Parent = previewBox
		table.insert(avatarLayers, { part = part, img = img })
	end

	-- Rotate left/right with real `char_btn_left` / `char_btn_right`!
	local rotLeft = makeArrowBtn(previewBox, "RotL", "char_btn_left", UDim2.fromOffset(22, 166), 20)
	local rotLbl = ClassicTheme.createLabel(
		previewBox,
		"RotLbl",
		"Turn",
		UDim2.fromOffset(40, 17),
		UDim2.fromOffset(39, 166),
		9,
		true,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Center
	)
	rotLbl:SetAttribute("ZOffset", 20)
	local rotRight = makeArrowBtn(previewBox, "RotR", "char_btn_right", UDim2.fromOffset(79, 166), 20)

	-- Boy / Girl real `radio_on` / `radio_off` selectors!
	local function makeRadio(name: string, label: string, x: number): (TextButton, ImageLabel)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Text = ""
		btn.Size = UDim2.fromOffset(52, 20)
		btn.Position = UDim2.fromOffset(x, 194)
		btn.BackgroundTransparency = 1
		btn.BorderSizePixel = 0
		btn:SetAttribute("ZOffset", 20)
		btn.Parent = previewBox

		local rImg = Instance.new("ImageLabel")
		rImg.Size = UDim2.fromOffset(16, 16)
		rImg.Position = UDim2.fromOffset(2, 2)
		rImg.BackgroundTransparency = 1
		rImg:SetAttribute("ZOffset", 21)
		RealV7SpriteCache.applySprite(rImg, "ui_chrome", "radio_off")
		rImg.Parent = btn

		local lbl = ClassicTheme.createLabel(
			btn,
			"Lbl",
			label,
			UDim2.fromOffset(32, 16),
			UDim2.fromOffset(20, 2),
			10,
			true,
			Color3.fromRGB(0, 0, 0)
		)
		lbl:SetAttribute("ZOffset", 21)
		return btn, rImg
	end

	local boyBtn, boyRadioImg = makeRadio("BoyBtn", "Boy", 6)
	local girlBtn, girlRadioImg = makeRadio("GirlBtn", "Girl", 60)

	-- Right editor tabs & swatches
	local rightX = 126
	local partKeys: { PartKey } = { "hr", "hd", "ch", "lg", "sh" }
	local partButtons: { [PartKey]: TextButton } = {}
	for i, pk in partKeys do
		local tb = ClassicTheme.createButton(
			body,
			"Part_" .. pk,
			PART_CATALOG[pk].label,
			UDim2.fromOffset(39, 22),
			UDim2.fromOffset(rightX + (i - 1) * 41, 0)
		)
		tb.TextSize = 9
		tb:SetAttribute("ZOffset", 5)
		partButtons[pk] = tb
	end

	local prevStyle = makeArrowBtn(body, "PrevStyle", "char_btn_left", UDim2.fromOffset(rightX + 2, 30), 6)
	local styleLabel = ClassicTheme.createLabel(
		body,
		"StyleLbl",
		"Hair Style #100",
		UDim2.fromOffset(158, 18),
		UDim2.fromOffset(rightX + 22, 30),
		11,
		true,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Center
	)
	styleLabel:SetAttribute("ZOffset", 6)
	local nextStyle = makeArrowBtn(body, "NextStyle", "char_btn_right", UDim2.fromOffset(rightX + 184, 30), 6)

	local swatchContainer = ClassicTheme.createContentBox(
		body,
		"Swatches",
		UDim2.fromOffset(204, 168),
		UDim2.fromOffset(rightX, 56),
		Color3.fromRGB(255, 255, 255),
		5
	)

	local randomBtn = ClassicTheme.createRealButton(body, "RandomBtn", "Randomize", 118, UDim2.fromOffset(0, 236), 6)
	local saveBtn = ClassicTheme.createRealButton(body, "SaveBtn", "Save Changes", 204, UDim2.fromOffset(rightX, 236), 6)

	local initial = FigureCodec.decode(FigureCodec.DEFAULT_FIGURE_M)
	assert(initial ~= nil, "default figure valid")
	local self: WardrobeState = {
		window = win,
		_callbacks = callbacks,
		_parts = {
			hr = { setId = initial.hr.setId, colorId = initial.hr.colorId },
			hd = { setId = initial.hd.setId, colorId = initial.hd.colorId },
			ch = { setId = initial.ch.setId, colorId = initial.ch.colorId },
			lg = { setId = initial.lg.setId, colorId = initial.lg.colorId },
			sh = { setId = initial.sh.setId, colorId = initial.sh.colorId },
		},
		_gender = "M",
		_activePart = "hr",
		_previewDir = 2,
		_partButtons = partButtons,
		_boyRadioImg = boyRadioImg,
		_girlRadioImg = girlRadioImg,
		_styleLabel = styleLabel,
		_swatchContainer = swatchContainer,
		_avatarLayers = avatarLayers,
	}

	for pk, btn in partButtons do
		btn.MouseButton1Click:Connect(function()
			self._activePart = pk
			rebuildSwatches(self)
		end)
	end

	local function stepStyle(delta: number)
		local sets = PART_CATALOG[self._activePart].sets
		local currentSet = self._parts[self._activePart].setId
		local found = 1
		for i, s in sets do
			if s == currentSet then
				found = i
				break
			end
		end
		local nextIdx = ((found - 1 + delta) % #sets) + 1
		self._parts[self._activePart].setId = sets[nextIdx]
		updatePreview(self)
		rebuildSwatches(self)
	end

	prevStyle.MouseButton1Click:Connect(function()
		stepStyle(-1)
	end)
	nextStyle.MouseButton1Click:Connect(function()
		stepStyle(1)
	end)

	rotLeft.MouseButton1Click:Connect(function()
		self._previewDir = (self._previewDir + 7) % 8
		updatePreview(self)
	end)
	rotRight.MouseButton1Click:Connect(function()
		self._previewDir = (self._previewDir + 1) % 8
		updatePreview(self)
	end)

	boyBtn.MouseButton1Click:Connect(function()
		self._gender = "M"
		updatePreview(self)
	end)
	girlBtn.MouseButton1Click:Connect(function()
		self._gender = "F"
		updatePreview(self)
	end)

	randomBtn.MouseButton1Click:Connect(function()
		for _, pk in partKeys do
			local cat = PART_CATALOG[pk]
			self._parts[pk].setId = cat.sets[math.random(1, #cat.sets)]
			self._parts[pk].colorId = cat.colors[math.random(1, #cat.colors)]
		end
		updatePreview(self)
		rebuildSwatches(self)
	end)

	saveBtn.MouseButton1Click:Connect(function()
		callbacks.onSaveLook(encodeCurrentFigure(self), self._gender)
		win:hide()
	end)

	updatePreview(self)
	rebuildSwatches(self)

	setmetatable(self :: any, WardrobeWindow)
	return (self :: any) :: WardrobeInstance
end

function WardrobeWindow.openWithLook(self: WardrobeState, figure: string, gender: "M" | "F")
	local decoded = FigureCodec.decode(figure) or FigureCodec.decode(FigureCodec.DEFAULT_FIGURE_M)
	assert(decoded ~= nil, "default figure valid")
	self._parts.hr = { setId = decoded.hr.setId, colorId = decoded.hr.colorId }
	self._parts.hd = { setId = decoded.hd.setId, colorId = decoded.hd.colorId }
	self._parts.ch = { setId = decoded.ch.setId, colorId = decoded.ch.colorId }
	self._parts.lg = { setId = decoded.lg.setId, colorId = decoded.lg.colorId }
	self._parts.sh = { setId = decoded.sh.setId, colorId = decoded.sh.colorId }
	self._gender = gender
	updatePreview(self)
	rebuildSwatches(self)
	self.window:show()
end

function WardrobeWindow.toggleWithLook(self: WardrobeState, figure: string, gender: "M" | "F")
	if self.window:isVisible() then
		self.window:hide()
	else
		WardrobeWindow.openWithLook(self, figure, gender)
	end
end

return WardrobeWindow
