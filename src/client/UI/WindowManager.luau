--!strict
--[[
	WindowManager.luau
	Authentic 2005-2006 Habbo Hotel V7-V9 Shockwave floating window manager.
	- Standard windows match hh_interface.cst `habbo_full.window` 1:1:
	  +4px 30% drop shadow, #6794A7 steel-blue outer border with 1px pixel bevel,
	  real dotted titlebar grille (grid_tl / grid_tm / grid_tr), centered #6794A7 title pill
	  with #EEEEEE text, real 13x13 button.close.up/down [X], and crisp inset content box.
	- `createCustomWindow` allows exact 1:1 shaped Sulake windows (Leather Purse, Yellow PDA
	  Console, Spiral-Bound Catalogue, Giant Hand) to participate in focus, drag & clamping.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local WindowLayoutLogic = require(Shared.UI.WindowLayoutLogic)
local ClassicTheme = require(script.Parent.ClassicTheme)
local RealV7SpriteCache = require(script.Parent.Parent.Render.RealV7SpriteCache)

export type WindowHandle = {
	id: string,
	root: Frame,
	body: Frame,
	titleLabel: TextLabel,
	show: (self: WindowHandle) -> (),
	hide: (self: WindowHandle) -> (),
	toggle: (self: WindowHandle) -> (),
	isVisible: (self: WindowHandle) -> boolean,
	setTitle: (self: WindowHandle, title: string) -> (),
	focus: (self: WindowHandle) -> (),
	attachDragHandle: (self: WindowHandle, dragArea: GuiObject) -> (),
}

export type ManagedWindow = WindowHandle

type InternalWindow = {
	id: string,
	root: Frame,
	titleBar: Frame?,
	titlePill: Frame?,
	titleLabel: TextLabel,
	body: Frame,
	width: number,
	height: number,
	isCustom: boolean,
	onClose: (() -> ())?,
}

type ManagerState = {
	_parent: GuiObject,
	_layout: WindowLayoutLogic.WindowLayoutInstance,
	_windows: { [string]: InternalWindow },
	_dragging: {
		win: InternalWindow,
		startMouseX: number,
		startMouseY: number,
		startPosX: number,
		startPosY: number,
	}?,
	_connections: { RBXScriptConnection },
}

export type WindowManagerInstance = {
	createWindow: (
		self: WindowManagerInstance,
		id: string,
		title: string,
		width: number,
		height: number,
		initialX: number,
		initialY: number,
		onClose: (() -> ())?
	) -> WindowHandle,
	createCustomWindow: (
		self: WindowManagerInstance,
		id: string,
		width: number,
		height: number,
		initialX: number,
		initialY: number,
		onClose: (() -> ())?
	) -> WindowHandle,
	focusWindow: (self: WindowManagerInstance, id: string) -> (),
	hideAll: (self: WindowManagerInstance) -> (),
	destroy: (self: WindowManagerInstance) -> (),
}

local WindowManager = {}
WindowManager.__index = WindowManager

local TITLE_BAR_H = 24
local FRAME_PAD = 6

local function applyRecursiveZ(root: Instance, baseZ: number)
	if root:IsA("GuiObject") then
		local rootOff = root:GetAttribute("ZOffset")
		root.ZIndex = baseZ + (if type(rootOff) == "number" then rootOff else 0)
	end
	for _, desc in root:GetDescendants() do
		if desc:IsA("GuiObject") then
			local offset = desc:GetAttribute("ZOffset")
			local add = if type(offset) == "number" then offset else 2
			desc.ZIndex = baseZ + add
		end
	end
end

local function refreshZOrder(self: ManagerState)
	local topId = self._layout:getTopVisibleWindowId()
	for id, win in self._windows do
		local rect = self._layout:getWindow(id)
		local z = if rect ~= nil then rect.zBase else 601000
		applyRecursiveZ(win.root, z)
		if not win.isCustom then
			local isFocused = (id == topId)
			local chromeColor = if isFocused
				then ClassicTheme.Colors.TitleBarBg
				else ClassicTheme.Colors.TitleBarInactive
			win.root.BackgroundColor3 = chromeColor
			if win.titleBar ~= nil then
				win.titleBar.BackgroundColor3 = chromeColor
			end
			if win.titlePill ~= nil then
				win.titlePill.BackgroundColor3 = chromeColor
			end
		end
	end
end

function WindowManager.new(parent: GuiObject, _baseZ: number?): WindowManagerInstance
	local self: ManagerState = {
		_parent = parent,
		_layout = WindowLayoutLogic.new(),
		_windows = {},
		_dragging = nil,
		_connections = {},
	}

	table.insert(
		self._connections,
		UserInputService.InputChanged:Connect(function(input: InputObject)
			if self._dragging == nil then
				return
			end
			if input.UserInputType ~= Enum.UserInputType.MouseMovement then
				return
			end
			local drag = self._dragging
			local dx = input.Position.X - drag.startMouseX
			local dy = input.Position.Y - drag.startMouseY
			local vp = self._parent.AbsoluteSize
			local cx, cy = self._layout:moveWindow(
				drag.win.id,
				drag.startPosX + dx,
				drag.startPosY + dy,
				vp.X,
				vp.Y
			)
			drag.win.root.Position = UDim2.fromOffset(cx, cy)
		end)
	)

	table.insert(
		self._connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				self._dragging = nil
			end
		end)
	)

	setmetatable(self :: any, WindowManager)
	return (self :: any) :: WindowManagerInstance
end

function WindowManager.focusWindow(self: ManagerState, id: string)
	self._layout:bringToFront(id)
	refreshZOrder(self)
end

local function buildHandle(self: ManagerState, managed: InternalWindow): WindowHandle
	local id = managed.id
	local root = managed.root
	local width = managed.width
	local height = managed.height

	local function bindDrag(dragArea: GuiObject)
		dragArea.Active = true
		dragArea.InputBegan:Connect(function(input: InputObject)
			if input.UserInputType == Enum.UserInputType.MouseButton1 then
				WindowManager.focusWindow(self, id)
				self._dragging = {
					win = managed,
					startMouseX = input.Position.X,
					startMouseY = input.Position.Y,
					startPosX = root.Position.X.Offset,
					startPosY = root.Position.Y.Offset,
				}
			end
		end)
	end

	root.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			WindowManager.focusWindow(self, id)
		end
	end)

	local handle: WindowHandle = {
		id = id,
		root = root,
		body = managed.body,
		titleLabel = managed.titleLabel,
		show = function(_self: WindowHandle)
			local vp = self._parent.AbsoluteSize
			local cx, cy = self._layout:moveWindow(
				id,
				root.Position.X.Offset,
				root.Position.Y.Offset,
				math.max(vp.X, width + 32),
				math.max(vp.Y, height + 80)
			)
			root.Position = UDim2.fromOffset(cx, cy)
			root.Visible = true
			self._layout:setVisible(id, true)
			refreshZOrder(self)
		end,
		hide = function(_self: WindowHandle)
			root.Visible = false
			self._layout:setVisible(id, false)
			refreshZOrder(self)
		end,
		toggle = function(h: WindowHandle)
			if root.Visible then
				h:hide()
			else
				h:show()
			end
		end,
		isVisible = function(_self: WindowHandle): boolean
			return root.Visible
		end,
		setTitle = function(_self: WindowHandle, newTitle: string)
			managed.titleLabel.Text = newTitle
			if managed.titlePill ~= nil then
				local pillW = math.clamp(#newTitle * 7 + 16, 68, math.max(80, width - 64))
				managed.titlePill.Size = UDim2.fromOffset(pillW, 15)
				managed.titlePill.Position = UDim2.new(0.5, -math.floor(pillW * 0.5), 0, 4)
			end
		end,
		focus = function(_self: WindowHandle)
			WindowManager.focusWindow(self, id)
		end,
		attachDragHandle = function(_self: WindowHandle, dragArea: GuiObject)
			bindDrag(dragArea)
		end,
	}

	return handle
end

function WindowManager.createWindow(
	self: ManagerState,
	id: string,
	title: string,
	width: number,
	height: number,
	initialX: number,
	initialY: number,
	onClose: (() -> ())?
): WindowHandle
	-- Authentic habbo_full.window outer steel-blue chrome (#6794A7)
	local root = Instance.new("Frame")
	root.Name = "Win_" .. id
	root.Size = UDim2.fromOffset(width, height)
	root.Position = UDim2.fromOffset(initialX, initialY)
	root.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	root.BorderSizePixel = 1
	root.BorderColor3 = ClassicTheme.Colors.BorderDark
	root.Active = true
	root.Visible = false
	root:SetAttribute("ZOffset", 1)
	root.Parent = self._parent

	-- Authentic +4px 30% drop shadow (habbo_full.window: #blend: 30)
	local shadow = Instance.new("Frame")
	shadow.Name = "DropShadow"
	shadow.Size = UDim2.fromScale(1, 1)
	shadow.Position = UDim2.fromOffset(4, 4)
	shadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	shadow.BackgroundTransparency = 0.70
	shadow.BorderSizePixel = 0
	shadow:SetAttribute("ZOffset", 0)
	shadow.Parent = root

	-- 1px inner pixel bevel on steel-blue shell
	local topHi = Instance.new("Frame")
	topHi.Name = "ShellHiT"
	topHi.Size = UDim2.new(1, 0, 0, 1)
	topHi.BackgroundColor3 = ClassicTheme.Colors.TitleBarHighlight
	topHi.BorderSizePixel = 0
	topHi:SetAttribute("ZOffset", 2)
	topHi.Parent = root

	local leftHi = Instance.new("Frame")
	leftHi.Name = "ShellHiL"
	leftHi.Size = UDim2.new(0, 1, 1, 0)
	leftHi.BackgroundColor3 = ClassicTheme.Colors.TitleBarHighlight
	leftHi.BorderSizePixel = 0
	leftHi:SetAttribute("ZOffset", 2)
	leftHi.Parent = root

	local botSh = Instance.new("Frame")
	botSh.Name = "ShellShB"
	botSh.Size = UDim2.new(1, 0, 0, 1)
	botSh.Position = UDim2.new(0, 0, 1, -1)
	botSh.BackgroundColor3 = ClassicTheme.Colors.TitleBarShadow
	botSh.BorderSizePixel = 0
	botSh:SetAttribute("ZOffset", 2)
	botSh.Parent = root

	local rightSh = Instance.new("Frame")
	rightSh.Name = "ShellShR"
	rightSh.Size = UDim2.new(0, 1, 1, 0)
	rightSh.Position = UDim2.new(1, -1, 0, 0)
	rightSh.BackgroundColor3 = ClassicTheme.Colors.TitleBarShadow
	rightSh.BorderSizePixel = 0
	rightSh:SetAttribute("ZOffset", 2)
	rightSh.Parent = root

	-- Title Bar with REAL hh_interface.cst dotted grille (grid_tl + grid_tm + grid_tr)!
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, -2, 0, TITLE_BAR_H)
	titleBar.Position = UDim2.fromOffset(1, 1)
	titleBar.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	titleBar.BorderSizePixel = 0
	titleBar.Active = true
	titleBar:SetAttribute("ZOffset", 2)
	titleBar.Parent = root

	local gridL = Instance.new("ImageLabel")
	gridL.Name = "GridLeft"
	gridL.Size = UDim2.fromOffset(16, 17)
	gridL.Position = UDim2.fromOffset(3, 3)
	gridL.BackgroundTransparency = 1
	gridL:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gridL, "ui_chrome", "grid_tl")
	gridL.Parent = titleBar

	local gridM = Instance.new("ImageLabel")
	gridM.Name = "GridMid"
	gridM.Size = UDim2.new(1, -38, 0, 17)
	gridM.Position = UDim2.fromOffset(19, 3)
	gridM.BackgroundTransparency = 1
	gridM.ScaleType = Enum.ScaleType.Tile
	gridM.TileSize = UDim2.fromOffset(2, 17)
	gridM:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gridM, "ui_chrome", "grid_tm")
	gridM.Parent = titleBar

	local gridR = Instance.new("ImageLabel")
	gridR.Name = "GridRight"
	gridR.Size = UDim2.fromOffset(17, 17)
	gridR.Position = UDim2.new(1, -20, 0, 3)
	gridR.BackgroundTransparency = 1
	gridR:SetAttribute("ZOffset", 3)
	RealV7SpriteCache.applySprite(gridR, "ui_chrome", "grid_tr")
	gridR.Parent = titleBar

	-- Centered #6794A7 title pill over the dotted grille (habbo_full.window exact spec!)
	local pillW = math.clamp(#title * 7 + 16, 68, math.max(80, width - 64))
	local titlePill = Instance.new("Frame")
	titlePill.Name = "TitlePill"
	titlePill.Size = UDim2.fromOffset(pillW, 15)
	titlePill.Position = UDim2.new(0.5, -math.floor(pillW * 0.5), 0, 4)
	titlePill.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	titlePill.BorderSizePixel = 0
	titlePill:SetAttribute("ZOffset", 4)
	titlePill.Parent = titleBar

	local titleLabel = ClassicTheme.createLabel(
		titlePill,
		"TitleLabel",
		title,
		UDim2.fromScale(1, 1),
		UDim2.fromOffset(0, 0),
		11,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Center
	)
	titleLabel:SetAttribute("ZOffset", 5)

	-- Real 13x13 hh_interface.cst button.close.up/down [X] button
	local closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseBtn"
	closeBtn.Text = ""
	closeBtn.Size = UDim2.fromOffset(15, 15)
	closeBtn.Position = UDim2.new(1, -21, 0, 4)
	closeBtn.BackgroundTransparency = 1
	closeBtn.BorderSizePixel = 0
	closeBtn:SetAttribute("ZOffset", 6)
	closeBtn.Parent = titleBar

	local closeImg = Instance.new("ImageLabel")
	closeImg.Name = "CloseSprite"
	closeImg.Size = UDim2.fromOffset(13, 13)
	closeImg.Position = UDim2.fromOffset(1, 1)
	closeImg.BackgroundTransparency = 1
	closeImg:SetAttribute("ZOffset", 7)
	RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "btn_close_up")
	closeImg.Parent = closeBtn

	closeBtn.MouseButton1Down:Connect(function()
		RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "btn_close_down")
	end)
	closeBtn.MouseButton1Up:Connect(function()
		RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "btn_close_up")
	end)
	closeBtn.MouseLeave:Connect(function()
		RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "btn_close_up")
	end)

	-- Inset light-silver content container inside steel-blue border (habbo_full.window `content.*`)
	local contentWell = Instance.new("Frame")
	contentWell.Name = "ContentWell"
	contentWell.Size = UDim2.new(1, -(FRAME_PAD * 2), 1, -(TITLE_BAR_H + FRAME_PAD + 2))
	contentWell.Position = UDim2.fromOffset(FRAME_PAD, TITLE_BAR_H + 1)
	contentWell.BackgroundColor3 = ClassicTheme.Colors.WindowBg
	contentWell.BorderSizePixel = 1
	contentWell.BorderColor3 = ClassicTheme.Colors.BorderDark
	contentWell:SetAttribute("ZOffset", 2)
	contentWell.Parent = root

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, -6, 1, -6)
	body.Position = UDim2.fromOffset(3, 3)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body:SetAttribute("ZOffset", 3)
	body.Parent = contentWell

	local managed: InternalWindow = {
		id = id,
		root = root,
		titleBar = titleBar,
		titlePill = titlePill,
		titleLabel = titleLabel,
		body = body,
		width = width,
		height = height,
		isCustom = false,
		onClose = onClose,
	}
	self._windows[id] = managed
	self._layout:register(id, initialX, initialY, width, height)

	local handle = buildHandle(self, managed)
	handle:attachDragHandle(titleBar)

	closeBtn.MouseButton1Click:Connect(function()
		handle:hide()
		if managed.onClose ~= nil then
			managed.onClose()
		end
	end)

	return handle
end

function WindowManager.createCustomWindow(
	self: ManagerState,
	id: string,
	width: number,
	height: number,
	initialX: number,
	initialY: number,
	onClose: (() -> ())?
): WindowHandle
	local root = Instance.new("Frame")
	root.Name = "Win_" .. id
	root.Size = UDim2.fromOffset(width, height)
	root.Position = UDim2.fromOffset(initialX, initialY)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Active = true
	root.Visible = false
	root:SetAttribute("ZOffset", 1)
	root.Parent = self._parent

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.fromScale(1, 1)
	body.Position = UDim2.fromOffset(0, 0)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body:SetAttribute("ZOffset", 2)
	body.Parent = root

	local dummyTitle = Instance.new("TextLabel")
	dummyTitle.Name = "HiddenTitle"
	dummyTitle.Visible = false
	dummyTitle.Parent = root

	local managed: InternalWindow = {
		id = id,
		root = root,
		titleBar = nil,
		titlePill = nil,
		titleLabel = dummyTitle,
		body = body,
		width = width,
		height = height,
		isCustom = true,
		onClose = onClose,
	}
	self._windows[id] = managed
	self._layout:register(id, initialX, initialY, width, height)

	return buildHandle(self, managed)
end

function WindowManager.hideAll(self: ManagerState)
	for _, win in self._windows do
		win.root.Visible = false
	end
end

function WindowManager.destroy(self: ManagerState)
	for _, conn in self._connections do
		conn:Disconnect()
	end
	table.clear(self._connections)
	for _, win in self._windows do
		win.root:Destroy()
	end
	table.clear(self._windows)
end

return WindowManager
