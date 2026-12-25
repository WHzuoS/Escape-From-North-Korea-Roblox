--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

export type CueDefinition = {
	soundId: string?,
	volume: number?,
	playbackSpeed: number?,
	icon: string?,
	label: string?,
	color: Color3?,
	duration: number?,
	shape: string?,
}

local CueController = {
	Priority = 10,
}

local GUI_NAME = "EscapeCueGui"
local SOUND_GROUP_NAME = "EscapeCues"
local DEFAULT_DURATION = 1.6
local DEFAULT_COLOR = Color3.fromRGB(226, 232, 240)
local BADGE_BG = Color3.fromRGB(16, 20, 28)
local REST_POS = UDim2.fromScale(0.985, 0.015)
local HIDDEN_POS = UDim2.fromScale(1.02, 0.015)

local ICON_GLYPHS: { [string]: string } = {
	checkpoint = "◆",
	objective = "▶",
	narrative = "◈",
	radio = "♫",
	warning = "▲",
	alert = "!",
	flashlight = "◈",
	laser = "⚡",
	hazard = "▲",
	rat = "◉",
	plushie = "★",
	debris = "◆",
	timer = "◷",
	keycard = "■",
	star = "★",
	diamond = "◆",
	circle = "●",
	triangle = "▲",
	square = "■",
}

local cueRegistry: { [string]: CueDefinition } = {
	CheckpointReached = {
		soundId = "",
		volume = 0.6,
		icon = "◆",
		shape = "diamond",
		label = "CHECKPOINT",
		color = Color3.fromRGB(52, 211, 153),
		duration = 2.0,
	},
	ObjectiveUpdated = {
		soundId = "",
		volume = 0.45,
		icon = "▶",
		shape = "triangle",
		label = "OBJECTIVE",
		color = Color3.fromRGB(245, 197, 66),
		duration = 1.6,
	},
	Narrative = {
		soundId = "",
		volume = 0.4,
		icon = "◈",
		shape = "diamond",
		label = "RADIO",
		color = Color3.fromRGB(56, 189, 248),
		duration = 1.6,
	},
	GuardAlert = {
		soundId = "",
		volume = 0.75,
		icon = "!",
		shape = "triangle",
		label = "GUARD ALERT",
		color = Color3.fromRGB(251, 191, 36),
		duration = 1.8,
	},
	LaserWarning = {
		soundId = "",
		volume = 0.65,
		icon = "⚡",
		shape = "triangle",
		label = "LASER WARNING",
		color = Color3.fromRGB(251, 146, 60),
		duration = 1.2,
	},
	PlushieSqueak = {
		soundId = "",
		volume = 0.7,
		icon = "★",
		shape = "star",
		label = "SQUEAK!",
		color = Color3.fromRGB(244, 114, 182),
		duration = 1.3,
	},
	RatCharge = {
		soundId = "",
		volume = 0.8,
		icon = "▲",
		shape = "triangle",
		label = "RAT CHARGE",
		color = Color3.fromRGB(248, 113, 113),
		duration = 1.4,
	},
	RatHit = {
		soundId = "",
		volume = 0.85,
		icon = "✦",
		shape = "star",
		label = "RAT STUNNED!",
		color = Color3.fromRGB(52, 211, 153),
		duration = 1.8,
	},
	GrateOpen = {
		soundId = "",
		volume = 0.7,
		icon = "■",
		shape = "square",
		label = "GRATE OPEN",
		color = Color3.fromRGB(96, 165, 250),
		duration = 1.8,
	},
	ItemPickup = {
		soundId = "",
		volume = 0.6,
		icon = "◆",
		shape = "diamond",
		label = "ITEM FOUND",
		color = Color3.fromRGB(250, 204, 21),
		duration = 1.6,
	},
	MansionAlarm = {
		soundId = "",
		volume = 0.85,
		icon = "!",
		shape = "triangle",
		label = "ALARM!",
		color = Color3.fromRGB(239, 68, 68),
		duration = 2.2,
	},
	Failure = {
		soundId = "",
		volume = 0.7,
		icon = "✕",
		shape = "square",
		label = "CAUGHT",
		color = Color3.fromRGB(248, 113, 113),
		duration = 1.6,
	},
	ChapterComplete = {
		soundId = "",
		volume = 0.8,
		icon = "★",
		shape = "star",
		label = "ESCAPED!",
		color = Color3.fromRGB(250, 204, 21),
		duration = 2.5,
	},
	ComputerSend = {
		soundId = "",
		volume = 0.55,
		icon = "▶",
		shape = "circle",
		label = "MESSAGE SENT",
		color = Color3.fromRGB(56, 189, 248),
		duration = 1.6,
	},
	ArrestCut = {
		soundId = "",
		volume = 0.8,
		icon = "!",
		shape = "triangle",
		label = "BUSTED!",
		color = Color3.fromRGB(248, 113, 113),
		duration = 2.0,
	},
	GarageEscape = {
		soundId = "",
		volume = 0.85,
		icon = "▶",
		shape = "star",
		label = "GETAWAY!",
		color = Color3.fromRGB(52, 211, 153),
		duration = 2.2,
	},
}

local soundGroup: SoundGroup? = nil
local badgeFrame: Frame? = nil
local badgeIconFrame: Frame? = nil
local badgeIconLabel: TextLabel? = nil
local badgeTextLabel: TextLabel? = nil
local badgeStroke: UIStroke? = nil
local badgeScale: UIScale? = nil

local pulseToken = 0
local activeTweens: { Tween } = {}
local initialized = false

local function cancelTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function parseHexColor(hex: string?, fallback: Color3): Color3
	if hex == nil or hex == "" then
		return fallback
	end
	local cleaned = string.gsub(hex, "^#", "")
	if #cleaned ~= 6 then
		return fallback
	end
	local ok, color = pcall(Color3.fromHex, "#" .. cleaned)
	if ok then
		return color
	end
	return fallback
end

local function resolveGlyph(icon: string?, shape: string?): string
	if icon ~= nil and icon ~= "" then
		local mapped = ICON_GLYPHS[string.lower(icon)]
		if mapped ~= nil then
			return mapped
		end
		if utf8.len(icon) ~= nil and (utf8.len(icon) :: number) <= 2 then
			return icon
		end
	end
	if shape ~= nil and shape ~= "" then
		local mappedShape = ICON_GLYPHS[string.lower(shape)]
		if mappedShape ~= nil then
			return mappedShape
		end
	end
	return "●"
end

local function ensureSoundGroup(): SoundGroup
	if soundGroup ~= nil and soundGroup.Parent == SoundService then
		return soundGroup
	end

	local existing = SoundService:FindFirstChild(SOUND_GROUP_NAME)
	if existing ~= nil and existing:IsA("SoundGroup") then
		soundGroup = existing
		return existing
	end

	local created = Instance.new("SoundGroup")
	created.Name = SOUND_GROUP_NAME
	created.Volume = 1
	created.Parent = SoundService
	soundGroup = created
	return created
end

local function ensureBadgeGui()
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 15
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local badge = Instance.new("Frame")
	badge.Name = "CueBadge"
	badge.AnchorPoint = Vector2.new(1, 0)
	badge.Position = HIDDEN_POS
	badge.Size = UDim2.fromScale(0.22, 0.06)
	badge.BackgroundColor3 = BADGE_BG
	badge.BackgroundTransparency = 0.14
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.Visible = false
	badge.ZIndex = 10

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(136, 34)
	sizeConstraint.MaxSize = Vector2.new(256, 48)
	sizeConstraint.Parent = badge

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = badge

	local stroke = Instance.new("UIStroke")
	stroke.Color = DEFAULT_COLOR
	stroke.Thickness = 2
	stroke.Transparency = 0.2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = badge

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = badge

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.PaddingRight = UDim.new(0, 12)
	padding.PaddingTop = UDim.new(0, 4)
	padding.PaddingBottom = UDim.new(0, 4)
	padding.Parent = badge

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = badge

	local iconFrame = Instance.new("Frame")
	iconFrame.Name = "IconBadge"
	iconFrame.LayoutOrder = 1
	iconFrame.Size = UDim2.fromScale(1, 1)
	iconFrame.BackgroundColor3 = DEFAULT_COLOR
	iconFrame.BorderSizePixel = 0
	iconFrame.Active = false
	iconFrame.ZIndex = 11

	local iconAspect = Instance.new("UIAspectRatioConstraint")
	iconAspect.AspectRatio = 1
	iconAspect.Parent = iconFrame

	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(0.5, 0)
	iconCorner.Parent = iconFrame

	local iconLabel = Instance.new("TextLabel")
	iconLabel.Name = "Glyph"
	iconLabel.Size = UDim2.fromScale(1, 1)
	iconLabel.BackgroundTransparency = 1
	iconLabel.Text = "●"
	iconLabel.TextColor3 = BADGE_BG
	iconLabel.Font = Enum.Font.GothamBlack
	iconLabel.TextScaled = true
	iconLabel.Active = false
	iconLabel.ZIndex = 12

	local iconConstraint = Instance.new("UITextSizeConstraint")
	iconConstraint.MinTextSize = 10
	iconConstraint.MaxTextSize = 16
	iconConstraint.Parent = iconLabel

	iconLabel.Parent = iconFrame
	iconFrame.Parent = badge

	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "CueLabel"
	textLabel.LayoutOrder = 2
	textLabel.Size = UDim2.new(1, -34, 1, 0)
	textLabel.BackgroundTransparency = 1
	textLabel.Text = ""
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.Font = Enum.Font.GothamBold
	textLabel.TextScaled = true
	textLabel.TextXAlignment = Enum.TextXAlignment.Left
	textLabel.TextTruncate = Enum.TextTruncate.AtEnd
	textLabel.Active = false
	textLabel.ZIndex = 11

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MinTextSize = 10
	textConstraint.MaxTextSize = 16
	textConstraint.Parent = textLabel

	textLabel.Parent = badge
	badge.Parent = gui
	gui.Parent = playerGui

	badgeFrame = badge
	badgeIconFrame = iconFrame
	badgeIconLabel = iconLabel
	badgeTextLabel = textLabel
	badgeStroke = stroke
	badgeScale = scale
end

local function playSoundSafe(soundId: string?, volume: number, playbackSpeed: number)
	if soundId == nil or soundId == "" or volume <= 0 then
		return
	end

	local group = ensureSoundGroup()
	if group.Volume <= 0 then
		return
	end

	local ok, sound = pcall(function()
		local s = Instance.new("Sound")
		s.Name = "CueSound"
		s.SoundId = soundId
		s.Volume = volume
		s.PlaybackSpeed = playbackSpeed
		s.SoundGroup = group
		s.Parent = group
		return s
	end)

	if not ok or sound == nil then
		return
	end

	local cleaned = false
	local function cleanup()
		if cleaned then
			return
		end
		cleaned = true
		sound:Destroy()
	end

	sound.Ended:Connect(cleanup)
	task.delay(6, cleanup)

	pcall(function()
		sound:Play()
	end)
end

function CueController.Init()
	if initialized then
		return
	end
	initialized = true
	ensureSoundGroup()
	ensureBadgeGui()
end

function CueController.Start()
	if not initialized then
		CueController.Init()
	end
end

function CueController.RegisterCue(cueId: string, definition: CueDefinition)
	assert(type(cueId) == "string" and cueId ~= "", "cueId must be a non-empty string")
	local existing = cueRegistry[cueId]
	if existing == nil then
		cueRegistry[cueId] = {
			soundId = definition.soundId,
			volume = definition.volume,
			playbackSpeed = definition.playbackSpeed,
			icon = definition.icon,
			label = definition.label,
			color = definition.color,
			duration = definition.duration,
			shape = definition.shape,
		}
		return
	end

	-- Merge non-nil fields so audio modules can override soundId without wiping visuals.
	cueRegistry[cueId] = {
		soundId = if definition.soundId ~= nil then definition.soundId else existing.soundId,
		volume = if definition.volume ~= nil then definition.volume else existing.volume,
		playbackSpeed = if definition.playbackSpeed ~= nil
			then definition.playbackSpeed
			else existing.playbackSpeed,
		icon = if definition.icon ~= nil then definition.icon else existing.icon,
		label = if definition.label ~= nil then definition.label else existing.label,
		color = if definition.color ~= nil then definition.color else existing.color,
		duration = if definition.duration ~= nil then definition.duration else existing.duration,
		shape = if definition.shape ~= nil then definition.shape else existing.shape,
	}
end

function CueController.ShowVisualPulse(
	label: string,
	icon: string,
	color: Color3?,
	duration: number?
)
	if badgeFrame == nil then
		return
	end

	local frame = badgeFrame
	local accent = color or DEFAULT_COLOR
	local showDuration = if duration ~= nil and duration > 0 then duration else DEFAULT_DURATION

	pulseToken += 1
	local myToken = pulseToken
	cancelTweens()

	if badgeStroke ~= nil then
		badgeStroke.Color = accent
	end
	if badgeIconFrame ~= nil then
		badgeIconFrame.BackgroundColor3 = accent
	end
	if badgeIconLabel ~= nil then
		badgeIconLabel.Text = icon
	end
	if badgeTextLabel ~= nil then
		badgeTextLabel.Text = label
	end

	frame.Position = HIDDEN_POS
	frame.Visible = true
	if badgeScale ~= nil then
		badgeScale.Scale = 1.08
		local scaleTween = TweenService:Create(
			badgeScale,
			TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		table.insert(activeTweens, scaleTween)
		scaleTween:Play()
	end

	local slideIn = TweenService:Create(
		frame,
		TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = REST_POS }
	)
	table.insert(activeTweens, slideIn)
	slideIn:Play()

	task.delay(showDuration, function()
		if pulseToken ~= myToken then
			return
		end
		if badgeFrame == nil then
			return
		end
		local slideOut = TweenService:Create(
			badgeFrame,
			TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Position = HIDDEN_POS }
		)
		table.insert(activeTweens, slideOut)
		slideOut.Completed:Connect(function()
			if pulseToken ~= myToken then
				return
			end
			if badgeFrame ~= nil then
				badgeFrame.Visible = false
			end
		end)
		slideOut:Play()
	end)
end

function CueController.PlayCue(cueId: string, overridePayload: Types.CuePayload?)
	local def = cueRegistry[cueId]

	local soundId: string? = if def ~= nil then def.soundId else nil
	local volume = if def ~= nil and def.volume ~= nil then def.volume else 0.6
	local playbackSpeed = if def ~= nil and def.playbackSpeed ~= nil then def.playbackSpeed else 1
	local rawIcon: string? = if def ~= nil then def.icon else nil
	local rawShape: string? = if def ~= nil then def.shape else nil
	local label = if def ~= nil and def.label ~= nil and def.label ~= "" then def.label else cueId
	local color = if def ~= nil and def.color ~= nil then def.color else DEFAULT_COLOR
	local duration = if def ~= nil and def.duration ~= nil then def.duration else DEFAULT_DURATION

	if overridePayload ~= nil then
		if overridePayload.soundId ~= nil and overridePayload.soundId ~= "" then
			soundId = overridePayload.soundId
		end
		if overridePayload.icon ~= nil and overridePayload.icon ~= "" then
			rawIcon = overridePayload.icon
		end
		if overridePayload.shape ~= nil and overridePayload.shape ~= "" then
			rawShape = overridePayload.shape
		end
		if overridePayload.title ~= nil and overridePayload.title ~= "" then
			label = string.upper(overridePayload.title)
		end
		if overridePayload.colorHex ~= nil and overridePayload.colorHex ~= "" then
			color = parseHexColor(overridePayload.colorHex, color)
		end
		if overridePayload.duration ~= nil and overridePayload.duration > 0 then
			duration = math.min(overridePayload.duration, 3.0)
		end
	end

	playSoundSafe(soundId, volume, playbackSpeed)
	CueController.ShowVisualPulse(label, resolveGlyph(rawIcon, rawShape), color, duration)
end

return CueController
