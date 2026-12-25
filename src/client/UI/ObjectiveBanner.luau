--!strict

local TweenService = game:GetService("TweenService")

local ObjectiveBanner = {}

local CONTAINER_NAME = "ObjectiveBanner"
local ACCENT_COLOR = Color3.fromRGB(245, 197, 66)
local BG_COLOR = Color3.fromRGB(16, 20, 28)
local TEXT_COLOR = Color3.fromRGB(255, 255, 255)
local STROKE_DEFAULT_COLOR = Color3.fromRGB(245, 197, 66)
local STROKE_PULSE_COLOR = Color3.fromRGB(255, 240, 175)

local rootFrame: Frame? = nil
local objectiveLabel: TextLabel? = nil
local bannerScale: UIScale? = nil
local bannerStroke: UIStroke? = nil
local activeScaleTween: Tween? = nil
local activeStrokeTween: Tween? = nil

local function cancelTweens()
	if activeScaleTween ~= nil then
		activeScaleTween:Cancel()
		activeScaleTween = nil
	end
	if activeStrokeTween ~= nil then
		activeStrokeTween:Cancel()
		activeStrokeTween = nil
	end
end

function ObjectiveBanner.Create(parent: ScreenGui): Frame
	local existing = parent:FindFirstChild(CONTAINER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end
	cancelTweens()

	local frame = Instance.new("Frame")
	frame.Name = CONTAINER_NAME
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.fromScale(0.5, 0.015)
	frame.Size = UDim2.fromScale(0.46, 0.068)
	frame.BackgroundColor3 = BG_COLOR
	frame.BackgroundTransparency = 0.16
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.ZIndex = 5

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(220, 38)
	sizeConstraint.MaxSize = Vector2.new(540, 56)
	sizeConstraint.Parent = frame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = STROKE_DEFAULT_COLOR
	stroke.Thickness = 2
	stroke.Transparency = 0.25
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = frame

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 10)
	padding.PaddingRight = UDim.new(0, 16)
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.Parent = frame

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 10)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame

	-- High-contrast directional badge (shape + glyph for accessibility)
	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.LayoutOrder = 1
	badge.Size = UDim2.fromOffset(26, 26)
	badge.BackgroundColor3 = ACCENT_COLOR
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 6

	local badgeAspect = Instance.new("UIAspectRatioConstraint")
	badgeAspect.AspectRatio = 1
	badgeAspect.Parent = badge

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.28, 0)
	badgeCorner.Parent = badge

	local badgeIcon = Instance.new("TextLabel")
	badgeIcon.Name = "Icon"
	badgeIcon.Size = UDim2.fromScale(1, 1)
	badgeIcon.BackgroundTransparency = 1
	badgeIcon.Text = "▶"
	badgeIcon.TextColor3 = BG_COLOR
	badgeIcon.Font = Enum.Font.GothamBlack
	badgeIcon.TextScaled = true
	badgeIcon.Active = false
	badgeIcon.ZIndex = 7

	local iconSizeConstraint = Instance.new("UITextSizeConstraint")
	iconSizeConstraint.MinTextSize = 10
	iconSizeConstraint.MaxTextSize = 16
	iconSizeConstraint.Parent = badgeIcon

	badgeIcon.Parent = badge
	badge.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "ObjectiveText"
	label.LayoutOrder = 2
	label.Size = UDim2.new(1, -36, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = ""
	label.TextColor3 = TEXT_COLOR
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.TextTruncate = Enum.TextTruncate.AtEnd
	label.Active = false
	label.ZIndex = 6

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MinTextSize = 12
	textConstraint.MaxTextSize = 21
	textConstraint.Parent = label

	label.Parent = frame
	frame.Parent = parent

	rootFrame = frame
	objectiveLabel = label
	bannerScale = scale
	bannerStroke = stroke

	return frame
end

function ObjectiveBanner.SetObjective(text: string)
	local label = objectiveLabel
	if label == nil then
		return
	end

	local changed = label.Text ~= text
	label.Text = text

	if not changed or text == "" then
		return
	end

	cancelTweens()

	local scale = bannerScale
	if scale ~= nil then
		scale.Scale = 1.05
		local tween = TweenService:Create(
			scale,
			TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		activeScaleTween = tween
		tween:Play()
	end

	local stroke = bannerStroke
	if stroke ~= nil then
		stroke.Color = STROKE_PULSE_COLOR
		stroke.Transparency = 0
		local tween = TweenService:Create(
			stroke,
			TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Color = STROKE_DEFAULT_COLOR, Transparency = 0.25 }
		)
		activeStrokeTween = tween
		tween:Play()
	end
end

function ObjectiveBanner.SetVisible(visible: boolean)
	local frame = rootFrame
	if frame ~= nil then
		frame.Visible = visible
	end
end

function ObjectiveBanner.GetFrame(): Frame
	assert(rootFrame ~= nil, "ObjectiveBanner.Create must be called before GetFrame")
	return rootFrame
end

return ObjectiveBanner
