--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Types = require(Shared:WaitForChild("Types"))

type IconStyle = {
	glyph: string,
	color: Color3,
	cornerRadius: UDim,
	rotation: number,
	strokeThickness: number,
	badgeTag: string,
}

local FailureOverlay = {}

local CONTAINER_NAME = "FailureOverlay"
local CARD_BG = Color3.fromRGB(14, 18, 28)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_MUTED = Color3.fromRGB(226, 232, 240)
local TRACK_BG = Color3.fromRGB(30, 41, 59)
local DEFAULT_ACCENT = Color3.fromRGB(248, 113, 113)
local DEFAULT_RESTORE_SECONDS = ChapterConfig.RespawnFreezeSeconds

local ICON_STYLES: { [string]: IconStyle } = {
	flashlight = {
		glyph = "◈",
		color = Color3.fromRGB(251, 191, 36),
		cornerRadius = UDim.new(0.18, 0),
		rotation = 45,
		strokeThickness = 2.5,
		badgeTag = "SPOT",
	},
	soldiers = {
		glyph = "!",
		color = Color3.fromRGB(239, 68, 68),
		cornerRadius = UDim.new(0.12, 0),
		rotation = 0,
		strokeThickness = 3,
		badgeTag = "TRAP",
	},
	laser = {
		glyph = "⚡",
		color = Color3.fromRGB(248, 113, 113),
		cornerRadius = UDim.new(0.1, 0),
		rotation = 0,
		strokeThickness = 3,
		badgeTag = "BEAM",
	},
	hazard = {
		glyph = "▲",
		color = Color3.fromRGB(163, 230, 53),
		cornerRadius = UDim.new(0.24, 0),
		rotation = 0,
		strokeThickness = 2.5,
		badgeTag = "TOXIC",
	},
	pit = {
		glyph = "▼",
		color = Color3.fromRGB(96, 165, 250),
		cornerRadius = UDim.new(0.2, 0),
		rotation = 0,
		strokeThickness = 2.5,
		badgeTag = "FALL",
	},
	sweeper = {
		glyph = "✦",
		color = Color3.fromRGB(249, 115, 22),
		cornerRadius = UDim.new(0.14, 0),
		rotation = 45,
		strokeThickness = 2.5,
		badgeTag = "SWEEP",
	},
	rat = {
		glyph = "◉",
		color = Color3.fromRGB(251, 113, 133),
		cornerRadius = UDim.new(0.5, 0),
		rotation = 0,
		strokeThickness = 2.5,
		badgeTag = "RAT",
	},
	debris = {
		glyph = "◆",
		color = Color3.fromRGB(251, 146, 60),
		cornerRadius = UDim.new(0.08, 0),
		rotation = 45,
		strokeThickness = 2.5,
		badgeTag = "FALL",
	},
	timer = {
		glyph = "!",
		color = Color3.fromRGB(239, 68, 68),
		cornerRadius = UDim.new(0.5, 0),
		rotation = 0,
		strokeThickness = 3.5,
		badgeTag = "TIME",
	},
}

local DEFAULT_ICON_STYLE: IconStyle = {
	glyph = "▲",
	color = DEFAULT_ACCENT,
	cornerRadius = UDim.new(0.2, 0),
	rotation = 0,
	strokeThickness = 2.5,
	badgeTag = "HIT",
}

local rootFrame: Frame? = nil
local flashFrame: Frame? = nil
local cardFrame: Frame? = nil
local cardStroke: UIStroke? = nil
local cardScale: UIScale? = nil
local badgeShape: Frame? = nil
local badgeCorner: UICorner? = nil
local badgeStroke: UIStroke? = nil
local glyphLabel: TextLabel? = nil
local titleLabel: TextLabel? = nil
local detailLabel: TextLabel? = nil
local statusLabel: TextLabel? = nil
local barFill: Frame? = nil

local displayToken = 0
local isVisible = false
local activeTweens: { Tween } = {}

local function cancelTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function resolveIconStyle(icon: string?): IconStyle
	if type(icon) == "string" and icon ~= "" then
		local mapped = ICON_STYLES[string.lower(icon)]
		if mapped ~= nil then
			return mapped
		end
	end
	return DEFAULT_ICON_STYLE
end

local function trackTween(tween: Tween)
	table.insert(activeTweens, tween)
	tween:Play()
end

function FailureOverlay.Create(parent: ScreenGui): Frame
	local existing = parent:FindFirstChild(CONTAINER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	displayToken += 1
	cancelTweens()
	isVisible = false

	local root = Instance.new("Frame")
	root.Name = CONTAINER_NAME
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundTransparency = 1
	root.BorderSizePixel = 0
	root.Active = false
	root.Selectable = false
	root.Visible = false
	root.ZIndex = 18

	local flash = Instance.new("Frame")
	flash.Name = "FlashTint"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = DEFAULT_ACCENT
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Active = false
	flash.Selectable = false
	flash.ZIndex = 18
	flash.Parent = root

	local card = Instance.new("Frame")
	card.Name = "BannerCard"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.44)
	card.Size = UDim2.fromScale(0.62, 0.24)
	card.BackgroundColor3 = CARD_BG
	card.BackgroundTransparency = 0.08
	card.BorderSizePixel = 0
	card.Active = false
	card.Selectable = false
	card.ZIndex = 19

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(260, 128)
	sizeConstraint.MaxSize = Vector2.new(540, 192)
	sizeConstraint.Parent = card

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 16)
	corner.Parent = card

	local stroke = Instance.new("UIStroke")
	stroke.Color = DEFAULT_ACCENT
	stroke.Thickness = 3
	stroke.Transparency = 0.05
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = card

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = card

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 14)
	padding.PaddingBottom = UDim.new(0, 14)
	padding.PaddingLeft = UDim.new(0, 18)
	padding.PaddingRight = UDim.new(0, 18)
	padding.Parent = card

	local topRow = Instance.new("Frame")
	topRow.Name = "TopRow"
	topRow.Size = UDim2.fromScale(1, 0.68)
	topRow.BackgroundTransparency = 1
	topRow.Active = false
	topRow.ZIndex = 20
	topRow.Parent = card

	local badgeHolder = Instance.new("Frame")
	badgeHolder.Name = "BadgeHolder"
	badgeHolder.AnchorPoint = Vector2.new(0, 0.5)
	badgeHolder.Position = UDim2.fromScale(0, 0.5)
	badgeHolder.Size = UDim2.fromOffset(58, 58)
	badgeHolder.BackgroundTransparency = 1
	badgeHolder.Active = false
	badgeHolder.ZIndex = 20
	badgeHolder.Parent = topRow

	local badge = Instance.new("Frame")
	badge.Name = "IconBadge"
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(0.5, 0.5)
	badge.Size = UDim2.fromOffset(48, 48)
	badge.BackgroundColor3 = DEFAULT_ACCENT
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 21

	local bCorner = Instance.new("UICorner")
	bCorner.CornerRadius = UDim.new(0.2, 0)
	bCorner.Parent = badge

	local bStroke = Instance.new("UIStroke")
	bStroke.Color = Color3.fromRGB(255, 255, 255)
	bStroke.Thickness = 2.5
	bStroke.Transparency = 0.08
	bStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	bStroke.Parent = badge

	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.AnchorPoint = Vector2.new(0.5, 0.5)
	glyph.Position = UDim2.fromScale(0.5, 0.5)
	glyph.Size = UDim2.fromScale(0.84, 0.84)
	glyph.BackgroundTransparency = 1
	glyph.Text = "▲"
	glyph.TextColor3 = CARD_BG
	glyph.Font = Enum.Font.GothamBlack
	glyph.TextScaled = true
	glyph.Active = false
	glyph.ZIndex = 22

	local glyphConstraint = Instance.new("UITextSizeConstraint")
	glyphConstraint.MinTextSize = 16
	glyphConstraint.MaxTextSize = 30
	glyphConstraint.Parent = glyph

	glyph.Parent = badge
	badge.Parent = badgeHolder

	local textStack = Instance.new("Frame")
	textStack.Name = "TextStack"
	textStack.AnchorPoint = Vector2.new(0, 0.5)
	textStack.Position = UDim2.new(0, 72, 0.5, 0)
	textStack.Size = UDim2.new(1, -72, 1, 0)
	textStack.BackgroundTransparency = 1
	textStack.Active = false
	textStack.ZIndex = 20
	textStack.Parent = topRow

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.Size = UDim2.fromScale(1, 0.44)
	title.BackgroundTransparency = 1
	title.Text = "CAUGHT"
	title.TextColor3 = DEFAULT_ACCENT
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextWrapped = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextYAlignment = Enum.TextYAlignment.Bottom
	title.Active = false
	title.ZIndex = 21

	local titleConstraint = Instance.new("UITextSizeConstraint")
	titleConstraint.MinTextSize = 16
	titleConstraint.MaxTextSize = 30
	titleConstraint.Parent = title
	title.Parent = textStack

	local detail = Instance.new("TextLabel")
	detail.Name = "Detail"
	detail.Position = UDim2.fromScale(0, 0.48)
	detail.Size = UDim2.fromScale(1, 0.52)
	detail.BackgroundTransparency = 1
	detail.Text = ""
	detail.TextColor3 = TEXT_MUTED
	detail.Font = Enum.Font.GothamMedium
	detail.TextScaled = true
	detail.TextWrapped = true
	detail.TextXAlignment = Enum.TextXAlignment.Left
	detail.TextYAlignment = Enum.TextYAlignment.Top
	detail.Active = false
	detail.ZIndex = 21

	local detailConstraint = Instance.new("UITextSizeConstraint")
	detailConstraint.MinTextSize = 11
	detailConstraint.MaxTextSize = 18
	detailConstraint.Parent = detail
	detail.Parent = textStack

	local progressRow = Instance.new("Frame")
	progressRow.Name = "ProgressRow"
	progressRow.AnchorPoint = Vector2.new(0, 1)
	progressRow.Position = UDim2.fromScale(0, 1)
	progressRow.Size = UDim2.fromScale(1, 0.24)
	progressRow.BackgroundTransparency = 1
	progressRow.Active = false
	progressRow.ZIndex = 20
	progressRow.Parent = card

	local status = Instance.new("TextLabel")
	status.Name = "StatusLabel"
	status.Size = UDim2.fromScale(0.36, 1)
	status.BackgroundTransparency = 1
	status.Text = "RESPAWNING..."
	status.TextColor3 = TEXT_WHITE
	status.Font = Enum.Font.GothamBold
	status.TextScaled = true
	status.TextXAlignment = Enum.TextXAlignment.Left
	status.TextYAlignment = Enum.TextYAlignment.Center
	status.Active = false
	status.ZIndex = 21

	local statusConstraint = Instance.new("UITextSizeConstraint")
	statusConstraint.MinTextSize = 10
	statusConstraint.MaxTextSize = 14
	statusConstraint.Parent = status
	status.Parent = progressRow

	local barTrack = Instance.new("Frame")
	barTrack.Name = "BarTrack"
	barTrack.AnchorPoint = Vector2.new(1, 0.5)
	barTrack.Position = UDim2.fromScale(1, 0.5)
	barTrack.Size = UDim2.fromScale(0.61, 0.34)
	barTrack.BackgroundColor3 = TRACK_BG
	barTrack.BorderSizePixel = 0
	barTrack.ClipsDescendants = true
	barTrack.Active = false
	barTrack.ZIndex = 21

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = barTrack

	local fill = Instance.new("Frame")
	fill.Name = "BarFill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = DEFAULT_ACCENT
	fill.BorderSizePixel = 0
	fill.Active = false
	fill.ZIndex = 22

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill

	fill.Parent = barTrack
	barTrack.Parent = progressRow

	card.Parent = root
	root.Parent = parent

	rootFrame = root
	flashFrame = flash
	cardFrame = card
	cardStroke = stroke
	cardScale = scale
	badgeShape = badge
	badgeCorner = bCorner
	badgeStroke = bStroke
	glyphLabel = glyph
	titleLabel = title
	detailLabel = detail
	statusLabel = status
	barFill = fill

	return root
end

function FailureOverlay.Show(payload: Types.FailurePayload)
	local root = rootFrame
	if root == nil then
		return
	end

	displayToken += 1
	local myToken = displayToken
	cancelTweens()

	local style = resolveIconStyle(payload.icon)
	local restoreSeconds = if type(payload.restoreSeconds) == "number"
			and payload.restoreSeconds > 0
		then math.min(payload.restoreSeconds, ChapterConfig.MaxRespawnRestoreSeconds)
		else DEFAULT_RESTORE_SECONDS

	local accent = style.color
	if cardStroke ~= nil then
		cardStroke.Color = accent
		cardStroke.Transparency = 0.05
	end
	if cardFrame ~= nil then
		cardFrame.BackgroundTransparency = 0.08
	end
	if badgeShape ~= nil then
		badgeShape.BackgroundColor3 = accent
		badgeShape.Rotation = style.rotation
		badgeShape.Size = if style.rotation ~= 0
			then UDim2.fromOffset(40, 40)
			else UDim2.fromOffset(48, 48)
	end
	if badgeCorner ~= nil then
		badgeCorner.CornerRadius = style.cornerRadius
	end
	if badgeStroke ~= nil then
		badgeStroke.Thickness = style.strokeThickness
	end
	if glyphLabel ~= nil then
		glyphLabel.Text = style.glyph
		glyphLabel.Rotation = -style.rotation
	end
	if titleLabel ~= nil then
		titleLabel.Text = if type(payload.title) == "string" and payload.title ~= ""
			then string.upper(payload.title)
			else string.upper(tostring(payload.reason))
		titleLabel.TextColor3 = accent
	end
	if detailLabel ~= nil then
		detailLabel.Text = if type(payload.detail) == "string" then payload.detail else ""
	end
	if statusLabel ~= nil then
		statusLabel.Text = `RESPAWNING... ({style.badgeTag})`
	end
	if barFill ~= nil then
		barFill.BackgroundColor3 = accent
		barFill.Size = UDim2.fromScale(0, 1)
	end

	root.Visible = true
	isVisible = true

	if flashFrame ~= nil then
		flashFrame.BackgroundColor3 = accent
		flashFrame.BackgroundTransparency = 0.78
		trackTween(
			TweenService:Create(
				flashFrame,
				TweenInfo.new(
					math.min(restoreSeconds, 0.45),
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.Out
				),
				{ BackgroundTransparency = 1 }
			)
		)
	end

	if cardScale ~= nil then
		cardScale.Scale = 0.9
		trackTween(
			TweenService:Create(
				cardScale,
				TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
		)
	end

	if barFill ~= nil then
		trackTween(
			TweenService:Create(
				barFill,
				TweenInfo.new(restoreSeconds, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
				{ Size = UDim2.fromScale(1, 1) }
			)
		)
	end

	task.delay(restoreSeconds, function()
		if displayToken ~= myToken then
			return
		end
		FailureOverlay.Hide()
	end)
end

function FailureOverlay.Hide()
	displayToken += 1
	cancelTweens()
	isVisible = false
	if flashFrame ~= nil then
		flashFrame.BackgroundTransparency = 1
	end
	if rootFrame ~= nil then
		rootFrame.Visible = false
	end
end

function FailureOverlay.IsVisible(): boolean
	return isVisible
end

function FailureOverlay.GetFrame(): Frame
	assert(rootFrame ~= nil, "FailureOverlay.Create must be called before GetFrame")
	return rootFrame
end

return FailureOverlay
