--!strict
--[[
	ClassicTheme.luau
	Authentic 2005-2006 Habbo Hotel (V7-V9 Shockwave) UI palette and crisp pixel widget factories.
	Exact RGB values sourced directly from hh_interface.cst (habbo_full.window),
	hh_messenger.cst (habbo_messenger.window), hh_purse.cst (purse.window), and
	hh_navigator.cst (nav_pr.window).
	Strictly 1px black pixel borders, classic bevel highlights, zero modern rounded glassmorphism.
]]

local ClassicTheme = {}

ClassicTheme.Colors = table.freeze({
	-- Authentic Sulake Shockwave Steel-Blue Window Chrome (habbo_full.window: #6794A7 / #EEEEEE)
	BorderDark = Color3.fromRGB(0, 0, 0),
	TitleBarBg = Color3.fromRGB(103, 148, 167),
	TitleBarInactive = Color3.fromRGB(132, 160, 174),
	TitleBarHighlight = Color3.fromRGB(148, 188, 204),
	TitleBarShadow = Color3.fromRGB(68, 104, 120),
	TitleText = Color3.fromRGB(238, 238, 238),

	-- Classic V7 light silver / white window body
	WindowBg = Color3.fromRGB(238, 238, 238),
	PanelBg = Color3.fromRGB(224, 224, 224),
	PanelInset = Color3.fromRGB(255, 255, 255),
	ToolbarBg = Color3.fromRGB(48, 52, 58),
	ToolbarTopLine = Color3.fromRGB(108, 116, 126),

	-- Console Yellow PDA (#FFCB00 / #996600) & Purse Gold (#AF8349 / #FFD365)
	ConsoleYellow = Color3.fromRGB(255, 203, 0),
	ConsoleYellowHi = Color3.fromRGB(255, 232, 118),
	ConsoleYellowDark = Color3.fromRGB(186, 140, 0),
	ConsoleTitleText = Color3.fromRGB(153, 102, 0),
	ConsoleLcdBg = Color3.fromRGB(56, 56, 56),
	ConsoleLcdText = Color3.fromRGB(238, 238, 238),

	PurseLeather = Color3.fromRGB(175, 131, 73),
	PurseGoldText = Color3.fromRGB(255, 211, 101),

	-- Classic Habbo accent colors
	GoldAccent = Color3.fromRGB(255, 203, 0),
	GoldDark = Color3.fromRGB(178, 118, 12),
	GreenOk = Color3.fromRGB(72, 168, 56),
	OrangeWarn = Color3.fromRGB(232, 146, 36),
	RedFull = Color3.fromRGB(204, 58, 52),
	BlueLink = Color3.fromRGB(42, 92, 146),

	-- Text
	TextDark = Color3.fromRGB(0, 0, 0),
	TextMuted = Color3.fromRGB(88, 88, 88),
	TextLight = Color3.fromRGB(255, 255, 255),

	-- Classic V7 Bevelled Pixel Buttons (button.a / button.b)
	ButtonBg = Color3.fromRGB(236, 236, 236),
	ButtonHover = Color3.fromRGB(250, 250, 250),
	ButtonPrimary = Color3.fromRGB(82, 152, 68),
	ButtonTabActive = Color3.fromRGB(255, 255, 255),
	ButtonTabIdle = Color3.fromRGB(176, 198, 208),
})

ClassicTheme.FontMain = Enum.Font.Code
ClassicTheme.FontBold = Enum.Font.GothamBold

function ClassicTheme.addBevel(frame: GuiObject, inset: boolean?, baseZOffset: number?)
	local zAdd = baseZOffset or 1
	local topC = if inset then Color3.fromRGB(156, 156, 156) else Color3.fromRGB(255, 255, 255)
	local botC = if inset then Color3.fromRGB(255, 255, 255) else Color3.fromRGB(152, 152, 152)

	local top = Instance.new("Frame")
	top.Name = "BevelT"
	top.Size = UDim2.new(1, 0, 0, 1)
	top.Position = UDim2.fromOffset(0, 0)
	top.BackgroundColor3 = topC
	top.BorderSizePixel = 0
	top:SetAttribute("ZOffset", zAdd)
	top.Parent = frame

	local left = Instance.new("Frame")
	left.Name = "BevelL"
	left.Size = UDim2.new(0, 1, 1, 0)
	left.Position = UDim2.fromOffset(0, 0)
	left.BackgroundColor3 = topC
	left.BorderSizePixel = 0
	left:SetAttribute("ZOffset", zAdd)
	left.Parent = frame

	local bot = Instance.new("Frame")
	bot.Name = "BevelB"
	bot.Size = UDim2.new(1, 0, 0, 1)
	bot.Position = UDim2.new(0, 0, 1, -1)
	bot.BackgroundColor3 = botC
	bot.BorderSizePixel = 0
	bot:SetAttribute("ZOffset", zAdd)
	bot.Parent = frame

	local right = Instance.new("Frame")
	right.Name = "BevelR"
	right.Size = UDim2.new(0, 1, 1, 0)
	right.Position = UDim2.new(1, -1, 0, 0)
	right.BackgroundColor3 = botC
	right.BorderSizePixel = 0
	right:SetAttribute("ZOffset", zAdd)
	right.Parent = frame
end

function ClassicTheme.createPanel(
	parent: Instance,
	name: string,
	size: UDim2,
	position: UDim2,
	bgColor: Color3?
): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.Size = size
	frame.Position = position
	frame.BackgroundColor3 = bgColor or ClassicTheme.Colors.PanelBg
	frame.BorderSizePixel = 1
	frame.BorderColor3 = ClassicTheme.Colors.BorderDark
	frame.Parent = parent
	return frame
end

function ClassicTheme.createButton(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2,
	position: UDim2,
	bgColor: Color3?,
	textColor: Color3?
): TextButton
	local btn = Instance.new("TextButton")
	btn.Name = name
	btn.Size = size
	btn.Position = position
	btn.BackgroundColor3 = bgColor or ClassicTheme.Colors.ButtonBg
	btn.BorderSizePixel = 1
	btn.BorderColor3 = ClassicTheme.Colors.BorderDark
	btn.Font = ClassicTheme.FontBold
	btn.Text = text
	btn.TextSize = 11
	btn.TextColor3 = textColor or ClassicTheme.Colors.TextDark
	btn.AutoButtonColor = true
	btn.Parent = parent

	-- Subtle crisp 1px top highlight bevel like classic Habbo button.a / button.b
	local hi = Instance.new("Frame")
	hi.Name = "BtnHi"
	hi.Size = UDim2.new(1, 0, 0, 1)
	hi.Position = UDim2.fromOffset(0, 0)
	hi.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	hi.BackgroundTransparency = 0.35
	hi.BorderSizePixel = 0
	hi.Parent = btn

	local sh = Instance.new("Frame")
	sh.Name = "BtnSh"
	sh.Size = UDim2.new(1, 0, 0, 1)
	sh.Position = UDim2.new(0, 0, 1, -1)
	sh.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	sh.BackgroundTransparency = 0.72
	sh.BorderSizePixel = 0
	sh.Parent = btn

	return btn
end

function ClassicTheme.createLabel(
	parent: Instance,
	name: string,
	text: string,
	size: UDim2,
	position: UDim2,
	textSize: number?,
	bold: boolean?,
	color: Color3?,
	xAlign: Enum.TextXAlignment?
): TextLabel
	local lbl = Instance.new("TextLabel")
	lbl.Name = name
	lbl.BackgroundTransparency = 1
	lbl.Size = size
	lbl.Position = position
	lbl.Font = if bold then ClassicTheme.FontBold else ClassicTheme.FontMain
	lbl.Text = text
	lbl.TextSize = textSize or 11
	lbl.TextColor3 = color or ClassicTheme.Colors.TextDark
	lbl.TextXAlignment = xAlign or Enum.TextXAlignment.Left
	lbl.TextTruncate = Enum.TextTruncate.AtEnd
	lbl.Parent = parent
	return lbl
end

function ClassicTheme.createTextBox(
	parent: Instance,
	name: string,
	placeholder: string,
	size: UDim2,
	position: UDim2
): TextBox
	local box = Instance.new("TextBox")
	box.Name = name
	box.Size = size
	box.Position = position
	box.BackgroundColor3 = ClassicTheme.Colors.PanelInset
	box.BorderSizePixel = 1
	box.BorderColor3 = ClassicTheme.Colors.BorderDark
	box.Font = ClassicTheme.FontMain
	box.Text = ""
	box.PlaceholderText = placeholder
	box.PlaceholderColor3 = ClassicTheme.Colors.TextMuted
	box.TextSize = 11
	box.TextColor3 = ClassicTheme.Colors.TextDark
	box.TextXAlignment = Enum.TextXAlignment.Left
	box.ClearTextOnFocus = false
	box.Parent = parent

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 5)
	pad.PaddingRight = UDim.new(0, 5)
	pad.Parent = box
	return box
end

function ClassicTheme.getOccupancyColor(occupantCount: number, maxUsers: number): Color3
	if occupantCount <= 0 then
		return Color3.fromRGB(168, 174, 178)
	end
	local ratio = occupantCount / math.max(1, maxUsers)
	if ratio >= 0.95 then
		return ClassicTheme.Colors.RedFull
	elseif ratio >= 0.70 then
		return ClassicTheme.Colors.OrangeWarn
	elseif ratio >= 0.45 then
		return Color3.fromRGB(224, 186, 44)
	end
	return ClassicTheme.Colors.GreenOk
end

return table.freeze(ClassicTheme)
