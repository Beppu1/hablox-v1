--!strict
--[[
	ClassicTheme.luau
	Authentic 2005-2006 Habbo Hotel (V7-V9 Shockwave) UI palette and crisp pixel widget factories.
	Strictly 1px dark borders, classic bevel highlights, zero modern rounded glassmorphism.
]]

local ClassicTheme = {}

ClassicTheme.Colors = table.freeze({
	-- Window chrome
	BorderDark = Color3.fromRGB(22, 22, 22),
	TitleBarBg = Color3.fromRGB(70, 118, 154),
	TitleBarInactive = Color3.fromRGB(114, 134, 150),
	TitleBarHighlight = Color3.fromRGB(116, 166, 202),
	TitleText = Color3.fromRGB(255, 255, 255),

	-- Classic warm silver / cream window body
	WindowBg = Color3.fromRGB(232, 230, 222),
	PanelBg = Color3.fromRGB(214, 211, 200),
	PanelInset = Color3.fromRGB(246, 245, 240),
	ToolbarBg = Color3.fromRGB(48, 52, 58),
	ToolbarTopLine = Color3.fromRGB(108, 116, 126),

	-- Classic Habbo accent colors
	GoldAccent = Color3.fromRGB(244, 178, 36),
	GoldDark = Color3.fromRGB(178, 118, 12),
	GreenOk = Color3.fromRGB(82, 168, 62),
	OrangeWarn = Color3.fromRGB(232, 146, 36),
	RedFull = Color3.fromRGB(204, 58, 52),
	BlueLink = Color3.fromRGB(42, 92, 146),

	-- Text
	TextDark = Color3.fromRGB(24, 24, 24),
	TextMuted = Color3.fromRGB(92, 92, 92),
	TextLight = Color3.fromRGB(255, 255, 255),

	-- Buttons
	ButtonBg = Color3.fromRGB(226, 224, 214),
	ButtonHover = Color3.fromRGB(242, 240, 232),
	ButtonPrimary = Color3.fromRGB(92, 154, 72),
	ButtonTabActive = Color3.fromRGB(244, 178, 36),
	ButtonTabIdle = Color3.fromRGB(186, 184, 174),
})

ClassicTheme.FontMain = Enum.Font.Code
ClassicTheme.FontBold = Enum.Font.GothamBold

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
	box.TextSize = 12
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
		return Color3.fromRGB(162, 166, 170)
	end
	local ratio = occupantCount / math.max(1, maxUsers)
	if ratio >= 0.95 then
		return ClassicTheme.Colors.RedFull
	elseif ratio >= 0.70 then
		return ClassicTheme.Colors.OrangeWarn
	end
	return ClassicTheme.Colors.GreenOk
end

return table.freeze(ClassicTheme)
