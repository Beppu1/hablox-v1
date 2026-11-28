--!strict
--[[
	WindowManager.luau
	Classic Habbo desktop-style floating window manager.
	Delegates Z-order focus stack and viewport clamping math to shared WindowLayoutLogic.
	Provides draggable titlebars, close [X] buttons, and automatic ZIndex re-stacking.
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
}

type ManagedWindow = {
	id: string,
	root: Frame,
	titleBar: Frame,
	titleLabel: TextLabel,
	body: Frame,
	width: number,
	height: number,
	onClose: (() -> ())?,
}

type ManagerState = {
	_parent: GuiObject,
	_layout: WindowLayoutLogic.WindowLayoutInstance,
	_windows: { [string]: ManagedWindow },
	_dragging: {
		win: ManagedWindow,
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
	focusWindow: (self: WindowManagerInstance, id: string) -> (),
	hideAll: (self: WindowManagerInstance) -> (),
	destroy: (self: WindowManagerInstance) -> (),
}

local WindowManager = {}
WindowManager.__index = WindowManager

local TITLE_BAR_H = 24
local Z_STRIDE = 40

local function applyRecursiveZ(root: Instance, baseZ: number)
	if root:IsA("GuiObject") then
		root.ZIndex = baseZ
	end
	for _, desc in root:GetDescendants() do
		if desc:IsA("GuiObject") then
			local offset = desc:GetAttribute("ZOffset")
			local add = if type(offset) == "number" then offset else 1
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
		win.titleBar.BackgroundColor3 = if id == topId
			then ClassicTheme.Colors.TitleBarBg
			else ClassicTheme.Colors.TitleBarInactive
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
	local root = Instance.new("Frame")
	root.Name = "Win_" .. id
	root.Size = UDim2.fromOffset(width, height)
	root.Position = UDim2.fromOffset(initialX, initialY)
	root.BackgroundColor3 = ClassicTheme.Colors.WindowBg
	root.BorderSizePixel = 1
	root.BorderColor3 = ClassicTheme.Colors.BorderDark
	root.Active = true
	root.Visible = false
	root.Parent = self._parent

	-- Classic Habbo Title Bar
	local titleBar = Instance.new("Frame")
	titleBar.Name = "TitleBar"
	titleBar.Size = UDim2.new(1, 0, 0, TITLE_BAR_H)
	titleBar.Position = UDim2.fromOffset(0, 0)
	titleBar.BackgroundColor3 = ClassicTheme.Colors.TitleBarBg
	titleBar.BorderSizePixel = 0
	titleBar.Active = true
	titleBar:SetAttribute("ZOffset", 2)
	titleBar.Parent = root

	local topHighlight = Instance.new("Frame")
	topHighlight.Name = "BevelTop"
	topHighlight.Size = UDim2.new(1, 0, 0, 1)
	topHighlight.BackgroundColor3 = ClassicTheme.Colors.TitleBarHighlight
	topHighlight.BorderSizePixel = 0
	topHighlight:SetAttribute("ZOffset", 3)
	topHighlight.Parent = titleBar

	local bottomDivider = Instance.new("Frame")
	bottomDivider.Name = "Divider"
	bottomDivider.Size = UDim2.new(1, 0, 0, 1)
	bottomDivider.Position = UDim2.new(0, 0, 1, -1)
	bottomDivider.BackgroundColor3 = ClassicTheme.Colors.BorderDark
	bottomDivider.BorderSizePixel = 0
	bottomDivider:SetAttribute("ZOffset", 3)
	bottomDivider.Parent = titleBar

	local titleLabel = ClassicTheme.createLabel(
		titleBar,
		"TitleLabel",
		title,
		UDim2.new(1, -30, 1, 0),
		UDim2.fromOffset(8, 0),
		12,
		true,
		ClassicTheme.Colors.TitleText,
		Enum.TextXAlignment.Left
	)
	titleLabel:SetAttribute("ZOffset", 4)

	local closeBtn = ClassicTheme.createButton(
		titleBar,
		"CloseBtn",
		"",
		UDim2.fromOffset(17, 17),
		UDim2.new(1, -21, 0, 3),
		ClassicTheme.Colors.TitleBarBg,
		ClassicTheme.Colors.BorderDark
	)
	closeBtn.BorderSizePixel = 0
	closeBtn.BackgroundTransparency = 1
	closeBtn:SetAttribute("ZOffset", 5)
	local closeImg = Instance.new("ImageLabel")
	closeImg.Name = "CloseSprite"
	closeImg.Size = UDim2.fromScale(1, 1)
	closeImg:SetAttribute("ZOffset", 6)
	RealV7SpriteCache.applySprite(closeImg, "ui_chrome", "btn_close_up")
	closeImg.Parent = closeBtn

	local body = Instance.new("Frame")
	body.Name = "Body"
	body.Size = UDim2.new(1, -8, 1, -(TITLE_BAR_H + 8))
	body.Position = UDim2.fromOffset(4, TITLE_BAR_H + 4)
	body.BackgroundTransparency = 1
	body.BorderSizePixel = 0
	body:SetAttribute("ZOffset", 2)
	body.Parent = root

	local managed: ManagedWindow = {
		id = id,
		root = root,
		titleBar = titleBar,
		titleLabel = titleLabel,
		body = body,
		width = width,
		height = height,
		onClose = onClose,
	}
	self._windows[id] = managed
	self._layout:register(id, initialX, initialY, width, height)

	root.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			WindowManager.focusWindow(self, id)
		end
	end)

	titleBar.InputBegan:Connect(function(input: InputObject)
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

	closeBtn.MouseButton1Click:Connect(function()
		root.Visible = false
		self._layout:setVisible(id, false)
		refreshZOrder(self)
		if managed.onClose ~= nil then
			managed.onClose()
		end
	end)

	local handle: WindowHandle = {
		id = id,
		root = root,
		body = body,
		titleLabel = titleLabel,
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
			titleLabel.Text = newTitle
		end,
		focus = function(_self: WindowHandle)
			WindowManager.focusWindow(self, id)
		end,
	}

	return handle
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
