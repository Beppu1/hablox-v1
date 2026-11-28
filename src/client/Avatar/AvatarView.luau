--!strict
--[[
	AvatarView.luau
	Client-side 2D Habbo V7 layered pixel-art avatar renderer (Milestones 1 & 2).
	Renders inside the room Stage frame in stage coordinates scaled by integer zoom (1x / 2x).
	Integrates AvatarAnimator (12 FPS posture, walk, sit, 4 dances, wave, speaking mouth,
	facial expressions, blink, idle Zzz, independent headDir, exact V7 layer ordering).
	Supports avatar click hit-testing, selection indicator arrow, badge pip, and shirt RGB export.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")

local Constants = require(Shared.Config.Constants)
local FigureCodec = require(Shared.Avatar.FigureCodec)
local AvatarAnimator = require(Shared.Avatar.AvatarAnimator)
local BadgeCatalog = require(Shared.Avatar.BadgeCatalog)
local IsoCoord = require(Shared.Isometric.IsoCoord)

export type AvatarStateData = {
	userId: number,
	name: string,
	figure: string,
	gender: "M" | "F",
	motto: string?,
	badgeCode: string?,
	badgeVisible: boolean?,
	ownedBadges: { string }?,
	x: number,
	y: number,
	z: number,
	bodyDir: number,
	headDir: number,
	action: string,
	danceStyle: number?,
	isMoving: boolean,
}

type StepAnim = {
	fromX: number,
	fromY: number,
	fromZ: number,
	toX: number,
	toY: number,
	toZ: number,
	startSec: number,
	durationSec: number,
}

type AvatarViewState = {
	userId: number,
	name: string,
	figure: string,
	gender: "M" | "F",
	motto: string,
	badgeCode: string,
	badgeVisible: boolean,
	ownedBadges: { string },
	gridX: number,
	gridY: number,
	gridZ: number,
	renderX: number,
	renderY: number,
	renderZ: number,
	bodyDir: number,
	headDir: number,
	action: string,
	danceStyle: number,
	selected: boolean,
	_animator: AvatarAnimator.AvatarAnimatorInstance,
	_animTick: number,
	_step: StepAnim?,
	_root: Frame,
	_shadow: Frame,
	_parts: { [string]: Frame },
	_mouth: Frame,
	_leftEye: Frame,
	_rightEye: Frame,
	_zzzLabel: TextLabel,
	_selectArrow: Frame,
	_namePlate: Frame,
	_nameLabel: TextLabel,
	_badgePip: Frame,
	_badgeText: TextLabel,
	_palette: {
		hair: Color3,
		skin: Color3,
		shirt: Color3,
		pants: Color3,
		shoes: Color3,
		shirtRgb: { number },
	},
	_lastStageX: number,
	_lastStageY: number,
}

export type AvatarViewInstance = {
	userId: number,
	name: string,
	figure: string,
	gender: "M" | "F",
	motto: string,
	badgeCode: string,
	badgeVisible: boolean,
	ownedBadges: { string },
	gridX: number,
	gridY: number,
	gridZ: number,
	renderX: number,
	renderY: number,
	renderZ: number,
	bodyDir: number,
	headDir: number,
	action: string,
	danceStyle: number,
	startStep: (
		self: AvatarViewInstance,
		fromX: number,
		fromY: number,
		fromZ: number,
		toX: number,
		toY: number,
		toZ: number,
		bodyDir: number,
		headDir: number,
		durationMs: number,
		nowSec: number
	) -> (),
	stopAt: (
		self: AvatarViewInstance,
		x: number,
		y: number,
		z: number,
		bodyDir: number,
		headDir: number,
		action: string
	) -> (),
	applyUpdate: (self: AvatarViewInstance, packet: any) -> (),
	setSelected: (self: AvatarViewInstance, isSelected: boolean) -> (),
	update: (self: AvatarViewInstance, nowSec: number, dt: number) -> (),
	render: (self: AvatarViewInstance, zoom: number, baseZIndex: number) -> (),
	hitTestStage: (self: AvatarViewInstance, stageX: number, stageY: number) -> boolean,
	getShirtRgb: (self: AvatarViewInstance) -> { number },
	getStageHeadPosition: (self: AvatarViewInstance) -> (number, number),
	destroy: (self: AvatarViewInstance) -> (),
}

local AvatarView = {}
AvatarView.__index = AvatarView

local function colorFromRgb(rgb: { number }): Color3
	return Color3.fromRGB(rgb[1], rgb[2], rgb[3])
end

local function makePartFrame(parent: Instance, name: string, color: Color3, stroke: boolean): Frame
	local f = Instance.new("Frame")
	f.Name = name
	f.BackgroundColor3 = color
	f.BorderSizePixel = if stroke then 1 else 0
	f.BorderColor3 = Color3.fromRGB(24, 24, 24)
	f.Parent = parent
	return f
end

local function decodePalette(figure: string)
	local parsed = FigureCodec.decode(figure) or FigureCodec.decode(FigureCodec.DEFAULT_FIGURE_M)
	assert(parsed ~= nil, "default figure valid")
	local shirtRgb = FigureCodec.resolvePartRGB("ch", parsed.ch.colorId)
	return {
		hair = colorFromRgb(FigureCodec.resolvePartRGB("hr", parsed.hr.colorId)),
		skin = colorFromRgb(FigureCodec.resolvePartRGB("hd", parsed.hd.colorId)),
		shirt = colorFromRgb(shirtRgb),
		pants = colorFromRgb(FigureCodec.resolvePartRGB("lg", parsed.lg.colorId)),
		shoes = colorFromRgb(FigureCodec.resolvePartRGB("sh", parsed.sh.colorId)),
		shirtRgb = shirtRgb,
	}
end

local function applyPaletteToParts(self: AvatarViewState)
	self._parts.sh_l.BackgroundColor3 = self._palette.shoes
	self._parts.sh_r.BackgroundColor3 = self._palette.shoes
	self._parts.lg_l.BackgroundColor3 = self._palette.pants
	self._parts.lg_r.BackgroundColor3 = self._palette.pants
	self._parts.bd.BackgroundColor3 = self._palette.shirt
	self._parts.lh.BackgroundColor3 = self._palette.shirt
	self._parts.rh.BackgroundColor3 = self._palette.shirt
	self._parts.hd.BackgroundColor3 = self._palette.skin
	self._parts.hr.BackgroundColor3 = self._palette.hair
end

local function refreshBadgePip(self: AvatarViewState)
	local show = self.badgeVisible and self.badgeCode ~= ""
	self._badgePip.Visible = show
	if show then
		local def = BadgeCatalog.get(self.badgeCode)
		if def ~= nil then
			self._badgePip.BackgroundColor3 = colorFromRgb(def.bgRGB)
			self._badgePip.BorderColor3 = colorFromRgb(def.borderRGB)
			self._badgeText.Text = def.glyph
			self._badgeText.TextColor3 = colorFromRgb(def.fgRGB)
		else
			self._badgePip.BackgroundColor3 = Color3.fromRGB(218, 172, 44)
			self._badgeText.Text = string.sub(self.badgeCode, 1, 2)
			self._badgeText.TextColor3 = Color3.fromRGB(30, 20, 0)
		end
	end
end

function AvatarView.new(parent: Instance, data: AvatarStateData): AvatarViewInstance
	local palette = decodePalette(data.figure)

	local root = Instance.new("Frame")
	root.Name = "Avatar_" .. tostring(data.userId)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Size = UDim2.fromOffset(Constants.AVATAR_STD_WIDTH, Constants.AVATAR_STD_HEIGHT)
	root.Parent = parent

	-- V7 Ground shadow (Human Class EX.ls: blend 16 -> ~84% transparent)
	local shadow = Instance.new("Frame")
	shadow.Name = "sd"
	shadow.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	shadow.BackgroundTransparency = Constants.AVATAR_SHADOW_TRANSPARENCY
	shadow.BorderSizePixel = 0
	shadow.Parent = root
	local shadowCorner = Instance.new("UICorner")
	shadowCorner.CornerRadius = UDim.new(1, 0)
	shadowCorner.Parent = shadow

	-- Classic Habbo layered pixel bodyparts
	local parts: { [string]: Frame } = {
		sh_l = makePartFrame(root, "sh_l", palette.shoes, true),
		sh_r = makePartFrame(root, "sh_r", palette.shoes, true),
		lg_l = makePartFrame(root, "lg_l", palette.pants, true),
		lg_r = makePartFrame(root, "lg_r", palette.pants, true),
		bd = makePartFrame(root, "bd", palette.shirt, true),
		lh = makePartFrame(root, "lh", palette.shirt, true),
		rh = makePartFrame(root, "rh", palette.shirt, true),
		hd = makePartFrame(root, "hd", palette.skin, true),
		hr = makePartFrame(root, "hr", palette.hair, true),
	}

	local leftEye = makePartFrame(parts.hd, "ey_l", Color3.fromRGB(24, 24, 24), false)
	local rightEye = makePartFrame(parts.hd, "ey_r", Color3.fromRGB(24, 24, 24), false)
	local mouth = makePartFrame(parts.hd, "fc_mouth", Color3.fromRGB(48, 28, 28), false)

	-- Floating idle "Zzz" indicator
	local zzzLabel = Instance.new("TextLabel")
	zzzLabel.Name = "Zzz"
	zzzLabel.BackgroundTransparency = 1
	zzzLabel.Font = Enum.Font.Code
	zzzLabel.Text = "Zzz"
	zzzLabel.TextSize = 11
	zzzLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	zzzLabel.TextStrokeColor3 = Color3.fromRGB(28, 52, 92)
	zzzLabel.TextStrokeTransparency = 0
	zzzLabel.Size = UDim2.fromOffset(32, 14)
	zzzLabel.Visible = false
	zzzLabel.Parent = root

	-- Classic yellow selection indicator above head
	local selectArrow = Instance.new("Frame")
	selectArrow.Name = "SelectArrow"
	selectArrow.BackgroundColor3 = Color3.fromRGB(255, 214, 42)
	selectArrow.BorderSizePixel = 1
	selectArrow.BorderColor3 = Color3.fromRGB(40, 28, 0)
	selectArrow.Size = UDim2.fromOffset(8, 8)
	selectArrow.Rotation = 45
	selectArrow.Visible = false
	selectArrow.Parent = root

	-- Nameplate + Badge Pip
	local namePlate = Instance.new("Frame")
	namePlate.Name = "NamePlate"
	namePlate.BackgroundTransparency = 1
	namePlate.BorderSizePixel = 0
	namePlate.Size = UDim2.fromOffset(128, 16)
	namePlate.Parent = root

	local badgePip = Instance.new("Frame")
	badgePip.Name = "BadgePip"
	badgePip.Size = UDim2.fromOffset(16, 13)
	badgePip.Position = UDim2.fromOffset(0, 1)
	badgePip.BorderSizePixel = 1
	badgePip.BorderColor3 = Color3.fromRGB(24, 24, 24)
	badgePip.Parent = namePlate

	local badgeText = Instance.new("TextLabel")
	badgeText.Name = "Code"
	badgeText.BackgroundTransparency = 1
	badgeText.Size = UDim2.fromScale(1, 1)
	badgeText.Font = Enum.Font.Code
	badgeText.TextSize = 9
	badgeText.TextXAlignment = Enum.TextXAlignment.Center
	badgeText.Parent = badgePip

	local nameLabel = Instance.new("TextLabel")
	nameLabel.Name = "NameLabel"
	nameLabel.BackgroundTransparency = 1
	nameLabel.Font = Enum.Font.Code
	nameLabel.Text = data.name
	nameLabel.TextSize = 11
	nameLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	nameLabel.TextStrokeColor3 = Color3.fromRGB(16, 16, 16)
	nameLabel.TextStrokeTransparency = 0
	nameLabel.Size = UDim2.fromOffset(108, 15)
	nameLabel.Position = UDim2.fromOffset(18, 0)
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	nameLabel.Parent = namePlate

	local anim = AvatarAnimator.new(data.bodyDir)
	anim:setDirections(data.bodyDir, data.headDir)
	anim:setPosture((data.action :: any) or "std", data.danceStyle)

	local sx, sy = IsoCoord.gridToStage(data.x, data.y, data.z)

	local self: AvatarViewState = {
		userId = data.userId,
		name = data.name,
		figure = data.figure,
		gender = data.gender,
		motto = data.motto or "",
		badgeCode = data.badgeCode or "NEW",
		badgeVisible = if data.badgeVisible ~= nil then data.badgeVisible else true,
		ownedBadges = data.ownedBadges or { "NEW" },
		gridX = data.x,
		gridY = data.y,
		gridZ = data.z,
		renderX = data.x,
		renderY = data.y,
		renderZ = data.z,
		bodyDir = data.bodyDir,
		headDir = data.headDir,
		action = data.action,
		danceStyle = data.danceStyle or 0,
		selected = false,
		_animator = anim,
		_animTick = 0,
		_step = nil,
		_root = root,
		_shadow = shadow,
		_parts = parts,
		_mouth = mouth,
		_leftEye = leftEye,
		_rightEye = rightEye,
		_zzzLabel = zzzLabel,
		_selectArrow = selectArrow,
		_namePlate = namePlate,
		_nameLabel = nameLabel,
		_badgePip = badgePip,
		_badgeText = badgeText,
		_palette = palette,
		_lastStageX = sx,
		_lastStageY = sy,
	}

	refreshBadgePip(self)
	setmetatable(self :: any, AvatarView)
	return (self :: any) :: AvatarViewInstance
end

function AvatarView.startStep(
	self: AvatarViewState,
	fromX: number,
	fromY: number,
	fromZ: number,
	toX: number,
	toY: number,
	toZ: number,
	bodyDir: number,
	headDir: number,
	durationMs: number,
	nowSec: number
)
	self.gridX = toX
	self.gridY = toY
	self.gridZ = toZ
	self.bodyDir = bodyDir
	self.headDir = headDir
	self.action = "wlk"
	self.danceStyle = 0
	self._animator:setDirections(bodyDir, headDir)
	self._animator:setPosture("wlk", 0)
	self._step = {
		fromX = fromX,
		fromY = fromY,
		fromZ = fromZ,
		toX = toX,
		toY = toY,
		toZ = toZ,
		startSec = nowSec,
		durationSec = math.max(0.05, durationMs / 1000),
	}
end

function AvatarView.stopAt(
	self: AvatarViewState,
	x: number,
	y: number,
	z: number,
	bodyDir: number,
	headDir: number,
	action: string
)
	self.gridX = x
	self.gridY = y
	self.gridZ = z
	self.renderX = x
	self.renderY = y
	self.renderZ = z
	self.bodyDir = bodyDir
	self.headDir = headDir
	self.action = action
	self.danceStyle = 0
	self._step = nil
	self._animator:setDirections(bodyDir, headDir)
	self._animator:setPosture((action :: any) or "std", 0)
end

function AvatarView.applyUpdate(self: AvatarViewState, packet: any)
	if type(packet.figure) == "string" then
		self.figure = packet.figure
		self._palette = decodePalette(packet.figure)
		applyPaletteToParts(self)
	end
	if packet.gender == "M" or packet.gender == "F" then
		self.gender = packet.gender
	end
	if type(packet.motto) == "string" then
		self.motto = packet.motto
	end
	if type(packet.badgeCode) == "string" then
		self.badgeCode = packet.badgeCode
		refreshBadgePip(self)
	end
	if type(packet.badgeVisible) == "boolean" then
		self.badgeVisible = packet.badgeVisible
		refreshBadgePip(self)
	end
	if type(packet.bodyDir) == "number" then
		self.bodyDir = packet.bodyDir
	end
	if type(packet.headDir) == "number" then
		self.headDir = packet.headDir
	end
	self._animator:setDirections(self.bodyDir, self.headDir)

	if type(packet.action) == "string" then
		self.action = packet.action
		self.danceStyle = if type(packet.danceStyle) == "number" then packet.danceStyle else 0
		self._animator:setPosture(packet.action :: any, self.danceStyle)
	end
	if packet.wave == true then
		self._animator:triggerWave(1.8)
	end
	if packet.speak == true then
		self._animator:triggerSpeak(1.6)
	end
	if type(packet.gesture) == "string" then
		self._animator:triggerGesture(packet.gesture :: any, 2.8)
	end
end

function AvatarView.setSelected(self: AvatarViewState, isSelected: boolean)
	self.selected = isSelected
	self._selectArrow.Visible = isSelected
end

function AvatarView.update(self: AvatarViewState, nowSec: number, dt: number)
	local step = self._step
	if step ~= nil then
		local alpha = math.clamp((nowSec - step.startSec) / step.durationSec, 0, 1)
		self.renderX = step.fromX + (step.toX - step.fromX) * alpha
		self.renderY = step.fromY + (step.toY - step.fromY) * alpha
		self.renderZ = step.fromZ + (step.toZ - step.fromZ) * alpha
		if alpha >= 1 then
			self._step = nil
		end
	else
		self.renderX = self.gridX
		self.renderY = self.gridY
		self.renderZ = self.gridZ
	end

	self._animTick += dt * 12
	self._animator:step(dt)
end

function AvatarView.render(self: AvatarViewState, zoom: number, baseZIndex: number)
	local stageX, stageY = IsoCoord.gridToStage(self.renderX, self.renderY, self.renderZ)
	self._lastStageX = stageX
	self._lastStageY = stageY

	local sx = stageX * zoom
	local sy = stageY * zoom

	local frame = self._animator:getSnapshot()
	local canvasW = Constants.AVATAR_STD_WIDTH * zoom
	local canvasH = Constants.AVATAR_STD_HEIGHT * zoom
	local anchorX = math.round(sx - canvasW * 0.5)
	local anchorY = math.round(sy - (Constants.AVATAR_STD_HEIGHT - 16) * zoom)

	self._root.Size = UDim2.fromOffset(canvasW, canvasH)
	self._root.Position = UDim2.fromOffset(anchorX, anchorY)

	local isSitting = (frame.posture == "sit")
	local sitOffsetY = if isSitting then 10 * zoom else 0

	-- Walk stride & 4 classic dance sway/hop kinematics driven by 12 FPS frame counters
	local stridePx = 0
	local bodyBobPx = 0
	local bodySwayPx = 0
	if frame.posture == "wlk" then
		local strideSeq = { [0] = -3, [1] = 0, [2] = 3, [3] = 0 }
		local bobSeq = { [0] = -1, [1] = 0, [2] = -1, [3] = 0 }
		stridePx = strideSeq[frame.walkFrame] or 0
		bodyBobPx = bobSeq[frame.walkFrame] or 0
	elseif frame.posture == "dance" then
		local swaySeq = { [0] = -2, [1] = 0, [2] = 2, [3] = 0 }
		local hopSeq = { [0] = -2, [1] = 0, [2] = -3, [3] = 0 }
		bodySwayPx = (swaySeq[frame.danceFrame] or 0) * (if frame.danceStyle % 2 == 0 then 1 else -1)
		bodyBobPx = if frame.danceStyle == 4 then (hopSeq[frame.danceFrame] or 0) * 2 else (hopSeq[frame.danceFrame] or 0)
	end

	local bodyBobY = bodyBobPx * zoom
	local bodySwayX = bodySwayPx * zoom
	local stride = stridePx * zoom
	local headDiff = (frame.headDir - frame.bodyDir) % 8
	if headDiff > 4 then
		headDiff -= 8
	end
	local headShiftX = headDiff * 2 * zoom

	local _, bodyFlipX = IsoCoord.getMirroredDirection(frame.bodyDir)
	local headSpriteDir, headFlipX = IsoCoord.getMirroredDirection(frame.headDir)
	local showFace = (headSpriteDir <= 3 or headSpriteDir == 7)
	local mirrorSign = if bodyFlipX then -1 else 1
	local headMirrorSign = if headFlipX then -1 else 1

	local layerOrder = AvatarAnimator.getV7LayerOrder(
		frame.bodyDir,
		frame.posture,
		if frame.isWaving then "wav" else "none"
	)
	local zMap: { [string]: number } = {}
	for idx, tag in layerOrder do
		zMap[tag] = baseZIndex + idx
	end

	-- Ground shadow
	self._shadow.Size = UDim2.fromOffset(26 * zoom, 12 * zoom)
	self._shadow.Position = UDim2.fromOffset(19 * zoom, 82 * zoom)
	self._shadow.ZIndex = baseZIndex

	-- Feet & legs
	local legH = if isSitting then 11 * zoom else 18 * zoom
	local legY = 63 * zoom + sitOffsetY + bodyBobY
	local shoeY = legY + legH - 1 * zoom

	self._parts.sh_l.Size = UDim2.fromOffset(9 * zoom, 6 * zoom)
	self._parts.sh_l.Position = UDim2.fromOffset(22 * zoom + bodySwayX - stride, shoeY)
	self._parts.sh_l.ZIndex = zMap.sh or (baseZIndex + 2)

	self._parts.sh_r.Size = UDim2.fromOffset(9 * zoom, 6 * zoom)
	self._parts.sh_r.Position = UDim2.fromOffset(33 * zoom + bodySwayX + stride, shoeY)
	self._parts.sh_r.ZIndex = (zMap.sh or (baseZIndex + 2)) + 1

	self._parts.lg_l.Size = UDim2.fromOffset(9 * zoom, legH)
	self._parts.lg_l.Position = UDim2.fromOffset(22 * zoom + bodySwayX - stride, legY)
	self._parts.lg_l.ZIndex = zMap.lg or (baseZIndex + 3)

	self._parts.lg_r.Size = UDim2.fromOffset(9 * zoom, legH)
	self._parts.lg_r.Position = UDim2.fromOffset(33 * zoom + bodySwayX + stride, legY)
	self._parts.lg_r.ZIndex = (zMap.lg or (baseZIndex + 3)) + 1

	-- Torso
	local torsoY = 41 * zoom + sitOffsetY + bodyBobY
	self._parts.bd.Size = UDim2.fromOffset(22 * zoom, 24 * zoom)
	self._parts.bd.Position = UDim2.fromOffset(21 * zoom + bodySwayX, torsoY)
	self._parts.bd.ZIndex = zMap.bd or (baseZIndex + 4)

	-- Arms (left arm raises & waves on V7 alternating frame)
	local waveLift = if frame.isWaving then (14 + frame.waveFrame * 3) * zoom else 0
	local armSwing = if frame.posture == "dance" then bodySwayX * 2 else stride

	self._parts.lh.Size = UDim2.fromOffset(7 * zoom, 19 * zoom)
	self._parts.lh.Position = UDim2.fromOffset(15 * zoom + bodySwayX, torsoY + 2 * zoom - waveLift + armSwing)
	self._parts.lh.ZIndex = zMap.lh or (baseZIndex + 5)

	self._parts.rh.Size = UDim2.fromOffset(7 * zoom, 19 * zoom)
	self._parts.rh.Position = UDim2.fromOffset(42 * zoom + bodySwayX, torsoY + 2 * zoom - armSwing)
	self._parts.rh.ZIndex = zMap.rh or (baseZIndex + 5)

	-- Head & Hair
	local headX = 20 * zoom + bodySwayX + headShiftX + mirrorSign * 1 * zoom
	local headY = 17 * zoom + sitOffsetY + bodyBobY
	self._parts.hd.Size = UDim2.fromOffset(24 * zoom, 24 * zoom)
	self._parts.hd.Position = UDim2.fromOffset(headX, headY)
	self._parts.hd.ZIndex = zMap.hd or (baseZIndex + 6)

	local hairBobY = if frame.isSpeaking and frame.speakFrame == 0 then -1 * zoom else 0
	self._parts.hr.Size = UDim2.fromOffset(26 * zoom, 10 * zoom)
	self._parts.hr.Position = UDim2.fromOffset(headX - 1 * zoom, headY - 4 * zoom + hairBobY)
	self._parts.hr.ZIndex = zMap.hr or (baseZIndex + 9)

	-- Eyes (blink + V7 Bodypart Class EX pYFix = -1 during speaking)
	local eyeH = if frame.isBlinking or frame.isIdleSleep then 1 * zoom else 3 * zoom
	local eyeShiftX = if headMirrorSign > 0 then 3 * zoom else -3 * zoom
	local eyeY = 10 * zoom + frame.eyeYFix * zoom
	self._leftEye.Visible = showFace
	self._rightEye.Visible = showFace
	self._leftEye.Size = UDim2.fromOffset(2 * zoom, eyeH)
	self._leftEye.Position = UDim2.fromOffset(8 * zoom + eyeShiftX, eyeY)
	self._leftEye.ZIndex = zMap.ey or (baseZIndex + 8)
	self._rightEye.Size = UDim2.fromOffset(2 * zoom, eyeH)
	self._rightEye.Position = UDim2.fromOffset(14 * zoom + eyeShiftX, eyeY)
	self._rightEye.ZIndex = zMap.ey or (baseZIndex + 8)

	-- Mouth (V7 speak open/closed + classic gestures)
	self._mouth.Visible = showFace
	local mouthW = 4 * zoom
	local mouthH = 1 * zoom
	local mouthY = 16 * zoom
	if frame.isSpeaking and frame.speakFrame == 1 then
		mouthW = 5 * zoom
		mouthH = 3 * zoom
		mouthY = 15 * zoom
	elseif frame.gesture == "srp" then
		mouthW = 3 * zoom
		mouthH = 3 * zoom
		mouthY = 15 * zoom
	elseif frame.gesture == "sml" then
		mouthW = 6 * zoom
		mouthH = 2 * zoom
	elseif frame.gesture == "sad" or frame.gesture == "agr" then
		mouthW = 5 * zoom
		mouthH = 1 * zoom
		mouthY = 17 * zoom
	end
	self._mouth.Size = UDim2.fromOffset(mouthW, mouthH)
	self._mouth.Position = UDim2.fromOffset(10 * zoom + eyeShiftX, mouthY)
	self._mouth.ZIndex = zMap.fc or (baseZIndex + 7)

	-- Idle Zzz floating label
	self._zzzLabel.Visible = frame.isIdleSleep
	if frame.isIdleSleep then
		local zBob = math.floor(math.sin(self._animTick * 0.4) * 3) * zoom
		self._zzzLabel.Position = UDim2.fromOffset(headX + 18 * zoom, headY - 12 * zoom + zBob)
		self._zzzLabel.ZIndex = baseZIndex + 12
	end

	-- Yellow selection indicator above head
	if self.selected then
		local arrowBob = math.floor(math.sin(self._animTick * 0.6) * 2) * zoom
		self._selectArrow.Size = UDim2.fromOffset(7 * zoom, 7 * zoom)
		self._selectArrow.Position = UDim2.fromOffset(headX + 9 * zoom, headY - 18 * zoom + arrowBob)
		self._selectArrow.ZIndex = baseZIndex + 13
	end

	-- Nameplate + Badge Pip
	self._namePlate.Position = UDim2.fromOffset(math.round(canvasW * 0.5 - 50), -2 * zoom + sitOffsetY)
	self._namePlate.ZIndex = baseZIndex + 14
	self._nameLabel.ZIndex = baseZIndex + 14
	self._badgePip.ZIndex = baseZIndex + 14
	self._badgeText.ZIndex = baseZIndex + 15
end

function AvatarView.hitTestStage(self: AvatarViewState, stageX: number, stageY: number): boolean
	return stageX >= (self._lastStageX - 18)
		and stageX <= (self._lastStageX + 18)
		and stageY >= (self._lastStageY - 76)
		and stageY <= (self._lastStageY + 8)
end

function AvatarView.getShirtRgb(self: AvatarViewState): { number }
	return self._palette.shirtRgb
end

function AvatarView.getStageHeadPosition(self: AvatarViewState): (number, number)
	return self._lastStageX, self._lastStageY - 72
end

function AvatarView.destroy(self: AvatarViewState)
	self._root:Destroy()
end

return AvatarView
