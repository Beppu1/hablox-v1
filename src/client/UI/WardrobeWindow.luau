--!strict
--[[
	WardrobeWindow.luau
	Classic 2005-2006 Habbo "Change Your Look" avatar customization window.
	Edits authentic V7 25-digit figure strings (hr, hd, lg, sh, ch) + gender (M/F),
	with live pixel-art avatar preview, 8-dir rotation, color swatch picker, and Randomize.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local FigureCodec = require(Shared.Avatar.FigureCodec)
local ClassicTheme = require(script.Parent.ClassicTheme)
local WindowManager = require(script.Parent.WindowManager)

export type WardrobeCallbacks = {
	onSaveLook: (figure: string, gender: "M" | "F") -> (),
}

export type WardrobeInstance = {
	window: WindowManager.WindowHandle,
	openWithLook: (self: WardrobeInstance, figure: string, gender: "M" | "F") -> (),
	toggleWithLook: (self: WardrobeInstance, figure: string, gender: "M" | "F") -> (),
}

type PartKey = "hr" | "hd" | "ch" | "lg" | "sh"

type WardrobeState = {
	window: WindowManager.WindowHandle,
	_callbacks: WardrobeCallbacks,
	_parts: { [PartKey]: { setId: number, colorId: number } },
	_gender: "M" | "F",
	_activePart: PartKey,
	_previewDir: number,
	_partButtons: { [PartKey]: TextButton },
	_genderButtons: { M: TextButton, F: TextButton },
	_styleLabel: TextLabel,
	_swatchContainer: Frame,
	_previewParts: {
		hair: Frame,
		head: Frame,
		torso: Frame,
		armL: Frame,
		armR: Frame,
		legL: Frame,
		legR: Frame,
		shoeL: Frame,
		shoeR: Frame,
		eyeL: Frame,
		eyeR: Frame,
	},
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

local function rgbColor(partKey: string, colorId: number): Color3
	local rgb = FigureCodec.resolvePartRGB(partKey, colorId)
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function updatePreview(self: WardrobeState)
	local p = self._previewParts
	p.hair.BackgroundColor3 = rgbColor("hr", self._parts.hr.colorId)
	p.head.BackgroundColor3 = rgbColor("hd", self._parts.hd.colorId)
	local shirtC = rgbColor("ch", self._parts.ch.colorId)
	p.torso.BackgroundColor3 = shirtC
	p.armL.BackgroundColor3 = shirtC
	p.armR.BackgroundColor3 = shirtC
	local pantsC = rgbColor("lg", self._parts.lg.colorId)
	p.legL.BackgroundColor3 = pantsC
	p.legR.BackgroundColor3 = pantsC
	local shoeC = rgbColor("sh", self._parts.sh.colorId)
	p.shoeL.BackgroundColor3 = shoeC
	p.shoeR.BackgroundColor3 = shoeC

	-- Reflect rotation direction on eyes visibility/shift
	local showFace = (self._previewDir <= 3 or self._previewDir == 7)
	p.eyeL.Visible = showFace
	p.eyeR.Visible = showFace
	local shift = if self._previewDir >= 4 then -4 else 4
	p.eyeL.Position = UDim2.fromOffset(10 + shift, 14)
	p.eyeR.Position = UDim2.fromOffset(20 + shift, 14)

	-- Reflect hair height variation from setId
	local hairH = 12 + ((self._parts.hr.setId % 20) // 5) * 2
	p.hair.Size = UDim2.fromOffset(40, hairH)

	self._genderButtons.M.BackgroundColor3 = if self._gender == "M"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonBg
	self._genderButtons.F.BackgroundColor3 = if self._gender == "F"
		then ClassicTheme.Colors.GoldAccent
		else ClassicTheme.Colors.ButtonBg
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
		btn.BackgroundColor3 = if partKey == self._activePart
			then ClassicTheme.Colors.ButtonTabActive
			else ClassicTheme.Colors.ButtonTabIdle
	end

	local cols = 6
	for idx, colorId in cat.colors do
		local row = (idx - 1) // cols
		local col = (idx - 1) % cols
		local sw = Instance.new("TextButton")
		sw.Name = "C_" .. tostring(colorId)
		sw.Text = ""
		sw.Size = UDim2.fromOffset(24, 22)
		sw.Position = UDim2.fromOffset(6 + col * 28, 6 + row * 26)
		sw.BackgroundColor3 = rgbColor(self._activePart, colorId)
		sw.BorderSizePixel = if colorId == current.colorId then 2 else 1
		sw.BorderColor3 = if colorId == current.colorId
			then Color3.fromRGB(255, 214, 0)
			else ClassicTheme.Colors.BorderDark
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

function WardrobeWindow.new(wm: WindowManager.WindowManagerInstance, callbacks: WardrobeCallbacks): WardrobeInstance
	local win = wm:createWindow("wardrobe", "Change Your Look", 340, 310, 420, 56, nil)
	local body = win.body

	-- Left preview pedestal
	local previewBox = ClassicTheme.createPanel(
		body,
		"PreviewBox",
		UDim2.fromOffset(118, 226),
		UDim2.fromOffset(0, 0),
		Color3.fromRGB(204, 222, 236)
	)
	previewBox:SetAttribute("ZOffset", 4)

	local function pFrame(parent: Instance, name: string, w: number, h: number, x: number, y: number, z: number): Frame
		local f = Instance.new("Frame")
		f.Name = name
		f.Size = UDim2.fromOffset(w, h)
		f.Position = UDim2.fromOffset(x, y)
		f.BorderSizePixel = 1
		f.BorderColor3 = Color3.fromRGB(24, 24, 24)
		f:SetAttribute("ZOffset", z)
		f.Parent = parent
		return f
	end

	local previewParts = {
		shoeL = pFrame(previewBox, "ShoeL", 14, 10, 41, 166, 6),
		shoeR = pFrame(previewBox, "ShoeR", 14, 10, 61, 166, 6),
		legL = pFrame(previewBox, "LegL", 14, 28, 41, 138, 7),
		legR = pFrame(previewBox, "LegR", 14, 28, 61, 138, 7),
		torso = pFrame(previewBox, "Torso", 36, 38, 40, 100, 8),
		armL = pFrame(previewBox, "ArmL", 11, 30, 29, 104, 7),
		armR = pFrame(previewBox, "ArmR", 11, 30, 76, 104, 7),
		head = pFrame(previewBox, "Head", 36, 36, 40, 64, 9),
		hair = pFrame(previewBox, "Hair", 40, 14, 38, 56, 11),
		eyeL = pFrame(previewBox, "EyeL", 4, 5, 50, 78, 10),
		eyeR = pFrame(previewBox, "EyeR", 4, 5, 62, 78, 10),
	}
	previewParts.eyeL.Parent = previewParts.head
	previewParts.eyeR.Parent = previewParts.head
	previewParts.eyeL.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
	previewParts.eyeR.BackgroundColor3 = Color3.fromRGB(24, 24, 24)
	previewParts.eyeL.BorderSizePixel = 0
	previewParts.eyeR.BorderSizePixel = 0

	local rotLeft = ClassicTheme.createButton(previewBox, "RotL", "<", UDim2.fromOffset(26, 22), UDim2.fromOffset(10, 194))
	rotLeft:SetAttribute("ZOffset", 6)
	local rotRight = ClassicTheme.createButton(previewBox, "RotR", ">", UDim2.fromOffset(26, 22), UDim2.fromOffset(82, 194))
	rotRight:SetAttribute("ZOffset", 6)

	local boyBtn = ClassicTheme.createButton(previewBox, "Boy", "M", UDim2.fromOffset(24, 20), UDim2.fromOffset(8, 8))
	boyBtn:SetAttribute("ZOffset", 6)
	local girlBtn = ClassicTheme.createButton(previewBox, "Girl", "F", UDim2.fromOffset(24, 20), UDim2.fromOffset(36, 8))
	girlBtn:SetAttribute("ZOffset", 6)

	-- Right editor panel
	local rightX = 124
	local partKeys: { PartKey } = { "hr", "hd", "ch", "lg", "sh" }
	local partButtons: { [PartKey]: TextButton } = {} :: any
	for idx, pk in partKeys do
		local btn = ClassicTheme.createButton(
			body,
			"Part_" .. pk,
			PART_CATALOG[pk].label,
			UDim2.fromOffset(40, 22),
			UDim2.fromOffset(rightX + (idx - 1) * 41, 0),
			ClassicTheme.Colors.ButtonTabIdle
		)
		btn.TextSize = 10
		btn:SetAttribute("ZOffset", 5)
		partButtons[pk] = btn
	end

	local prevStyle = ClassicTheme.createButton(body, "PrevStyle", "<", UDim2.fromOffset(24, 22), UDim2.fromOffset(rightX, 28))
	prevStyle:SetAttribute("ZOffset", 5)
	local styleLabel = ClassicTheme.createLabel(
		body,
		"StyleLbl",
		"Hair Style #100",
		UDim2.fromOffset(152, 22),
		UDim2.fromOffset(rightX + 26, 28),
		11,
		true,
		ClassicTheme.Colors.TextDark,
		Enum.TextXAlignment.Center
	)
	styleLabel:SetAttribute("ZOffset", 5)
	local nextStyle = ClassicTheme.createButton(body, "NextStyle", ">", UDim2.fromOffset(24, 22), UDim2.fromOffset(rightX + 180, 28))
	nextStyle:SetAttribute("ZOffset", 5)

	local swatchContainer = ClassicTheme.createPanel(
		body,
		"Swatches",
		UDim2.fromOffset(204, 170),
		UDim2.fromOffset(rightX, 56),
		ClassicTheme.Colors.PanelInset
	)
	swatchContainer:SetAttribute("ZOffset", 5)

	local randomBtn = ClassicTheme.createButton(
		body,
		"RandomBtn",
		"Randomize",
		UDim2.fromOffset(118, 28),
		UDim2.fromOffset(0, 236),
		ClassicTheme.Colors.GoldAccent
	)
	randomBtn:SetAttribute("ZOffset", 5)

	local saveBtn = ClassicTheme.createButton(
		body,
		"SaveBtn",
		"Save Changes",
		UDim2.fromOffset(204, 28),
		UDim2.fromOffset(rightX, 236),
		ClassicTheme.Colors.ButtonPrimary,
		ClassicTheme.Colors.TextLight
	)
	saveBtn:SetAttribute("ZOffset", 5)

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
		_genderButtons = { M = boyBtn, F = girlBtn },
		_styleLabel = styleLabel,
		_swatchContainer = swatchContainer,
		_previewParts = previewParts,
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
