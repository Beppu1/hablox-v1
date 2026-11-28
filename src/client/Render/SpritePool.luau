--!strict
--[[
	SpritePool.luau
	Zero-GC recycled GUI Instance pool for pixel-exact 2D rendering.
	Enforces ResampleMode = Enum.ResamplerMode.Pixelated on every ImageLabel
	and tracks active/pooled counts for Milestone 1 performance telemetry.
]]

export type PoolStats = {
	activeImages: number,
	pooledImages: number,
	activeFrames: number,
	pooledFrames: number,
}

export type SpritePoolInstance = {
	acquireImage: (self: SpritePoolInstance, parent: Instance) -> ImageLabel,
	releaseImage: (self: SpritePoolInstance, img: ImageLabel) -> (),
	acquireFrame: (self: SpritePoolInstance, parent: Instance) -> Frame,
	releaseFrame: (self: SpritePoolInstance, frame: Frame) -> (),
	getStats: (self: SpritePoolInstance) -> PoolStats,
	destroy: (self: SpritePoolInstance) -> (),
}

type SpritePoolState = {
	_freeImages: { ImageLabel },
	_freeFrames: { Frame },
	_activeImages: number,
	_activeFrames: number,
}

local SpritePool = {}
SpritePool.__index = SpritePool

function SpritePool.new(): SpritePoolInstance
	local self: SpritePoolState = {
		_freeImages = {},
		_freeFrames = {},
		_activeImages = 0,
		_activeFrames = 0,
	}
	setmetatable(self :: any, SpritePool)
	return (self :: any) :: SpritePoolInstance
end

function SpritePool.acquireImage(self: SpritePoolState, parent: Instance): ImageLabel
	local count = #self._freeImages
	local img: ImageLabel
	if count > 0 then
		img = self._freeImages[count]
		self._freeImages[count] = nil :: any
	else
		img = Instance.new("ImageLabel")
		img.BackgroundTransparency = 1
		img.BorderSizePixel = 0
		img.ResampleMode = Enum.ResamplerMode.Pixelated
		img.ScaleType = Enum.ScaleType.Stretch
		img.Active = false
	end

	img.ImageColor3 = Color3.fromRGB(255, 255, 255)
	img.ImageTransparency = 0
	img.ImageRectOffset = Vector2.zero
	img.ImageRectSize = Vector2.zero
	img.Visible = true
	img.Parent = parent
	self._activeImages += 1
	return img
end

function SpritePool.releaseImage(self: SpritePoolState, img: ImageLabel)
	img.Visible = false
	img.Parent = nil
	self._activeImages = math.max(0, self._activeImages - 1)
	table.insert(self._freeImages, img)
end

function SpritePool.acquireFrame(self: SpritePoolState, parent: Instance): Frame
	local count = #self._freeFrames
	local frame: Frame
	if count > 0 then
		frame = self._freeFrames[count]
		self._freeFrames[count] = nil :: any
	else
		frame = Instance.new("Frame")
		frame.BorderSizePixel = 0
		frame.Active = false
	end

	frame.BackgroundTransparency = 0
	frame.BorderSizePixel = 0
	frame.Rotation = 0
	frame.Visible = true
	frame.Parent = parent
	self._activeFrames += 1
	return frame
end

function SpritePool.releaseFrame(self: SpritePoolState, frame: Frame)
	frame.Visible = false
	frame.Parent = nil
	self._activeFrames = math.max(0, self._activeFrames - 1)
	table.insert(self._freeFrames, frame)
end

function SpritePool.getStats(self: SpritePoolState): PoolStats
	return {
		activeImages = self._activeImages,
		pooledImages = #self._freeImages,
		activeFrames = self._activeFrames,
		pooledFrames = #self._freeFrames,
	}
end

function SpritePool.destroy(self: SpritePoolState)
	for _, img in self._freeImages do
		img:Destroy()
	end
	for _, frame in self._freeFrames do
		frame:Destroy()
	end
	table.clear(self._freeImages)
	table.clear(self._freeFrames)
	self._activeImages = 0
	self._activeFrames = 0
end

return SpritePool
