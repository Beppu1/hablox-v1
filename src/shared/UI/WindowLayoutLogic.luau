--!strict
--[[
	WindowLayoutLogic.luau
	Pure-Luau window focus Z-ordering and safe-area clamping math for the
	classic 2005 Shockwave floating WindowManager (unit-testable headless).
]]

local Constants = require("../Config/Constants")

export type WindowRect = {
	id: string,
	x: number,
	y: number,
	width: number,
	height: number,
	visible: boolean,
	collapsed: boolean,
	zBase: number,
}

export type WindowLayoutInstance = {
	register: (self: WindowLayoutInstance, id: string, x: number, y: number, width: number, height: number) -> WindowRect,
	unregister: (self: WindowLayoutInstance, id: string) -> (),
	bringToFront: (self: WindowLayoutInstance, id: string) -> number?,
	setVisible: (self: WindowLayoutInstance, id: string, visible: boolean) -> (),
	toggleCollapsed: (self: WindowLayoutInstance, id: string) -> boolean,
	moveWindow: (
		self: WindowLayoutInstance,
		id: string,
		x: number,
		y: number,
		viewportW: number,
		viewportH: number
	) -> (number, number),
	clampAllToViewport: (self: WindowLayoutInstance, viewportW: number, viewportH: number) -> (),
	getTopVisibleWindowId: (self: WindowLayoutInstance) -> string?,
	getWindow: (self: WindowLayoutInstance, id: string) -> WindowRect?,
	getOrderedWindows: (self: WindowLayoutInstance) -> { WindowRect },
}

type WindowLayoutState = {
	_windows: { [string]: WindowRect },
	_order: { string }, -- Back-to-front window IDs
}

local WINDOW_Z_STRIDE = 100
local TOP_MARGIN = 0 -- habbo.dir 720x540 stage has no top header bar (Window Instance Class.ls pBoundary top = 0)
local BOTTOM_TOOLBAR_RESERVE = 54 -- Exact 54px height of entry_bar.window & room_bar.window (alapalkki_bg)
local TITLEBAR_VISIBLE_MIN = 24

local WindowLayoutLogic = {}
WindowLayoutLogic.__index = WindowLayoutLogic

function WindowLayoutLogic.clampPosition(
	x: number,
	y: number,
	width: number,
	height: number,
	viewportW: number,
	viewportH: number
): (number, number)
	local minX = math.min(0, -(width - 80))
	local maxX = math.max(0, viewportW - math.min(width, 80))
	local minY = TOP_MARGIN
	local maxY = math.max(TOP_MARGIN, viewportH - BOTTOM_TOOLBAR_RESERVE - TITLEBAR_VISIBLE_MIN)
	-- Prefer keeping whole window inside viewport when it fits
	if width <= viewportW - 12 then
		minX = 6
		maxX = viewportW - width - 6
	end
	if height <= viewportH - BOTTOM_TOOLBAR_RESERVE - TOP_MARGIN then
		maxY = viewportH - BOTTOM_TOOLBAR_RESERVE - height
	end
	return math.round(math.clamp(x, minX, maxX)), math.round(math.clamp(y, minY, maxY))
end

local function recomputeZ(self: WindowLayoutState)
	local base = Constants.Z_BANDS.UI_MIN + 1000
	for i, id in self._order do
		local rect = self._windows[id]
		if rect ~= nil then
			rect.zBase = base + (i - 1) * WINDOW_Z_STRIDE
		end
	end
end

function WindowLayoutLogic.new(): WindowLayoutInstance
	local self: WindowLayoutState = {
		_windows = {},
		_order = {},
	}
	setmetatable(self :: any, WindowLayoutLogic)
	return (self :: any) :: WindowLayoutInstance
end

function WindowLayoutLogic.register(
	self: WindowLayoutState,
	id: string,
	x: number,
	y: number,
	width: number,
	height: number
): WindowRect
	local rect: WindowRect = {
		id = id,
		x = math.round(x),
		y = math.round(y),
		width = math.round(width),
		height = math.round(height),
		visible = false,
		collapsed = false,
		zBase = Constants.Z_BANDS.UI_MIN + 1000,
	}
	if self._windows[id] == nil then
		table.insert(self._order, id)
	end
	self._windows[id] = rect
	recomputeZ(self)
	return rect
end

function WindowLayoutLogic.unregister(self: WindowLayoutState, id: string)
	self._windows[id] = nil
	for i, wid in self._order do
		if wid == id then
			table.remove(self._order, i)
			break
		end
	end
	recomputeZ(self)
end

function WindowLayoutLogic.bringToFront(self: WindowLayoutState, id: string): number?
	local rect = self._windows[id]
	if rect == nil then
		return nil
	end
	for i, wid in self._order do
		if wid == id then
			table.remove(self._order, i)
			break
		end
	end
	table.insert(self._order, id)
	recomputeZ(self)
	return rect.zBase
end

function WindowLayoutLogic.setVisible(self: WindowLayoutState, id: string, visible: boolean)
	local rect = self._windows[id]
	if rect == nil then
		return
	end
	rect.visible = visible
	if visible then
		WindowLayoutLogic.bringToFront(self, id)
	end
end

function WindowLayoutLogic.toggleCollapsed(self: WindowLayoutState, id: string): boolean
	local rect = self._windows[id]
	if rect == nil then
		return false
	end
	rect.collapsed = not rect.collapsed
	return rect.collapsed
end

function WindowLayoutLogic.moveWindow(
	self: WindowLayoutState,
	id: string,
	x: number,
	y: number,
	viewportW: number,
	viewportH: number
): (number, number)
	local rect = self._windows[id]
	if rect == nil then
		return x, y
	end
	local effH = if rect.collapsed then TITLEBAR_VISIBLE_MIN else rect.height
	local cx, cy = WindowLayoutLogic.clampPosition(x, y, rect.width, effH, viewportW, viewportH)
	rect.x = cx
	rect.y = cy
	return cx, cy
end

function WindowLayoutLogic.clampAllToViewport(self: WindowLayoutState, viewportW: number, viewportH: number)
	for id, rect in self._windows do
		WindowLayoutLogic.moveWindow(self, id, rect.x, rect.y, viewportW, viewportH)
	end
end

function WindowLayoutLogic.getTopVisibleWindowId(self: WindowLayoutState): string?
	for i = #self._order, 1, -1 do
		local id = self._order[i]
		local rect = self._windows[id]
		if rect ~= nil and rect.visible then
			return id
		end
	end
	return nil
end

function WindowLayoutLogic.getWindow(self: WindowLayoutState, id: string): WindowRect?
	return self._windows[id]
end

function WindowLayoutLogic.getOrderedWindows(self: WindowLayoutState): { WindowRect }
	local out: { WindowRect } = {}
	for _, id in self._order do
		local rect = self._windows[id]
		if rect ~= nil then
			table.insert(out, rect)
		end
	end
	return out
end

return WindowLayoutLogic
