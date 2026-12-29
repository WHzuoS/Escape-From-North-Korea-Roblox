--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Types = require(Shared:WaitForChild("Types"))

local NarrativeToast = {}

local CONTAINER_NAME = "NarrativeToast"
local DEFAULT_DURATION = 4.5
local MAX_QUEUE_SIZE = 6
local BASE_REST_POSITION = UDim2.fromScale(0.5, 0.96)
local BASE_HIDDEN_POSITION = UDim2.fromScale(0.5, 1.04)
local COUNTDOWN_REST_POSITION = UDim2.fromScale(0.5, 0.96)
local COUNTDOWN_HIDDEN_POSITION = UDim2.fromScale(0.5, 1.04)
local restPosition = BASE_REST_POSITION
local hiddenPosition = BASE_HIDDEN_POSITION
local DEFAULT_ACCENT = Color3.fromRGB(96, 165, 250)
local BG_COLOR = Color3.fromRGB(18, 22, 32)
local TEXT_COLOR = Color3.fromRGB(245, 248, 255)

local ICON_GLYPHS: { [string]: string } = {
	info = "i",
	narrative = "◈",
	radio = "♫",
	warning = "▲",
	alert = "!",
	checkpoint = "◆",
	objective = "▶",
	rat = "◉",
	plushie = "★",
	laser = "⚡",
	flashlight = "◈",
	hazard = "▲",
	debris = "◆",
	timer = "!",
	keycard = "■",
	star = "★",
	diamond = "◆",
	circle = "●",
	triangle = "▲",
	square = "■",
}

local rootFrame: Frame? = nil
local accentBar: Frame? = nil
local cardStroke: UIStroke? = nil
local glyphLabel: TextLabel? = nil
local glyphBadge: Frame? = nil
local speakerLabel: TextLabel? = nil
local messageLabel: TextLabel? = nil

local queue: { Types.CuePayload } = {}
local isShowing = false
local displayToken = 0
local activeTweens: { Tween } = {}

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
	return "◈"
end

local function resolveAccent(payload: Types.CuePayload): Color3
	if payload.colorHex ~= nil and payload.colorHex ~= "" then
		return parseHexColor(payload.colorHex, DEFAULT_ACCENT)
	end
	if payload.speaker == "Big Bao" then
		return Color3.fromRGB(56, 189, 248)
	elseif payload.speaker == "Big Kim" then
		return Color3.fromRGB(248, 113, 113)
	elseif payload.speaker == "Guard" then
		return Color3.fromRGB(251, 191, 36)
	elseif payload.speaker == "SYSTEM" then
		return Color3.fromRGB(52, 211, 153)
	end
	return DEFAULT_ACCENT
end

local function setCardTransparency(alpha: number)
	local frame = rootFrame
	if frame == nil then
		return
	end
	frame.BackgroundTransparency = math.clamp(0.12 + alpha * 0.88, 0.12, 1)
	if accentBar ~= nil then
		accentBar.BackgroundTransparency = alpha
	end
	if cardStroke ~= nil then
		cardStroke.Transparency = math.clamp(0.35 + alpha * 0.65, 0.35, 1)
	end
	if glyphBadge ~= nil then
		glyphBadge.BackgroundTransparency = math.clamp(0.15 + alpha * 0.85, 0.15, 1)
	end
	if glyphLabel ~= nil then
		glyphLabel.TextTransparency = alpha
	end
	if speakerLabel ~= nil then
		speakerLabel.TextTransparency = alpha
	end
	if messageLabel ~= nil then
		messageLabel.TextTransparency = alpha
	end
end

local function showNext()
	local frame = rootFrame
	if frame == nil then
		isShowing = false
		return
	end

	local nextPayload = table.remove(queue, 1)
	if nextPayload == nil then
		isShowing = false
		frame.Visible = false
		return
	end

	isShowing = true
	displayToken += 1
	local myToken = displayToken

	cancelTweens()

	local accent = resolveAccent(nextPayload)
	local speakerText = if nextPayload.speaker ~= nil and nextPayload.speaker ~= ""
		then nextPayload.speaker
		elseif nextPayload.title ~= nil and nextPayload.title ~= "" then nextPayload.title
		else "SYSTEM"
	local bodyText = if nextPayload.message ~= nil and nextPayload.message ~= ""
		then nextPayload.message
		elseif nextPayload.title ~= nil and nextPayload.title ~= "" then nextPayload.title
		else ""

	if accentBar ~= nil then
		accentBar.BackgroundColor3 = accent
	end
	if cardStroke ~= nil then
		cardStroke.Color = accent
	end
	if glyphBadge ~= nil then
		glyphBadge.BackgroundColor3 = accent
	end
	if glyphLabel ~= nil then
		glyphLabel.Text = resolveGlyph(nextPayload.icon, nextPayload.shape)
	end
	if speakerLabel ~= nil then
		speakerLabel.Text = string.upper(speakerText)
		speakerLabel.TextColor3 = accent
	end
	if messageLabel ~= nil then
		messageLabel.Text = bodyText
	end

	frame.Position = hiddenPosition
	frame.Visible = true
	setCardTransparency(1)

	local slideIn = TweenService:Create(
		frame,
		TweenInfo.new(0.22, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Position = restPosition, BackgroundTransparency = 0.12 }
	)
	table.insert(activeTweens, slideIn)
	slideIn:Play()

	local fadeTargets: { { inst: Instance, props: { [string]: any } } } = {}
	if accentBar ~= nil then
		table.insert(fadeTargets, { inst = accentBar, props = { BackgroundTransparency = 0 } })
	end
	if cardStroke ~= nil then
		table.insert(fadeTargets, { inst = cardStroke, props = { Transparency = 0.35 } })
	end
	if glyphBadge ~= nil then
		table.insert(fadeTargets, { inst = glyphBadge, props = { BackgroundTransparency = 0.15 } })
	end
	if glyphLabel ~= nil then
		table.insert(fadeTargets, { inst = glyphLabel, props = { TextTransparency = 0 } })
	end
	if speakerLabel ~= nil then
		table.insert(fadeTargets, { inst = speakerLabel, props = { TextTransparency = 0 } })
	end
	if messageLabel ~= nil then
		table.insert(fadeTargets, { inst = messageLabel, props = { TextTransparency = 0 } })
	end

	local inInfo = TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, target in fadeTargets do
		local tween = TweenService:Create(target.inst, inInfo, target.props)
		table.insert(activeTweens, tween)
		tween:Play()
	end

	local duration = if nextPayload.duration ~= nil and nextPayload.duration > 0
		then nextPayload.duration
		else DEFAULT_DURATION

	task.delay(duration, function()
		if displayToken ~= myToken then
			return
		end
		if rootFrame == nil then
			return
		end

		cancelTweens()

		local outInfo = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local slideOut = TweenService:Create(rootFrame, outInfo, {
			Position = hiddenPosition,
			BackgroundTransparency = 1,
		})
		table.insert(activeTweens, slideOut)

		if accentBar ~= nil then
			local t = TweenService:Create(accentBar, outInfo, { BackgroundTransparency = 1 })
			table.insert(activeTweens, t)
			t:Play()
		end
		if cardStroke ~= nil then
			local t = TweenService:Create(cardStroke, outInfo, { Transparency = 1 })
			table.insert(activeTweens, t)
			t:Play()
		end
		if glyphBadge ~= nil then
			local t = TweenService:Create(glyphBadge, outInfo, { BackgroundTransparency = 1 })
			table.insert(activeTweens, t)
			t:Play()
		end
		if glyphLabel ~= nil then
			local t = TweenService:Create(glyphLabel, outInfo, { TextTransparency = 1 })
			table.insert(activeTweens, t)
			t:Play()
		end
		if speakerLabel ~= nil then
			local t = TweenService:Create(speakerLabel, outInfo, { TextTransparency = 1 })
			table.insert(activeTweens, t)
			t:Play()
		end
		if messageLabel ~= nil then
			local t = TweenService:Create(messageLabel, outInfo, { TextTransparency = 1 })
			table.insert(activeTweens, t)
			t:Play()
		end

		slideOut.Completed:Connect(function()
			if displayToken ~= myToken then
				return
			end
			showNext()
		end)
		slideOut:Play()
	end)
end

function NarrativeToast.Create(parent: ScreenGui): Frame
	local existing = parent:FindFirstChild(CONTAINER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	displayToken += 1
	cancelTweens()
	table.clear(queue)
	isShowing = false

	local frame = Instance.new("Frame")
	frame.Name = CONTAINER_NAME
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = hiddenPosition
	frame.Size = UDim2.fromScale(0.46, 0.085)
	frame.BackgroundColor3 = BG_COLOR
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Visible = false
	frame.ClipsDescendants = true
	frame.ZIndex = 4

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(220, 48)
	sizeConstraint.MaxSize = Vector2.new(520, 74)
	sizeConstraint.Parent = frame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = DEFAULT_ACCENT
	stroke.Thickness = 1.5
	stroke.Transparency = 0.35
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local bar = Instance.new("Frame")
	bar.Name = "AccentBar"
	bar.Size = UDim2.new(0, 5, 1, 0)
	bar.BackgroundColor3 = DEFAULT_ACCENT
	bar.BorderSizePixel = 0
	bar.Active = false
	bar.ZIndex = 5
	bar.Parent = frame

	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(14, 6)
	content.Size = UDim2.new(1, -24, 1, -12)
	content.BackgroundTransparency = 1
	content.Active = false
	content.ZIndex = 5
	content.Parent = frame

	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.fromScale(1, 0.36)
	header.BackgroundTransparency = 1
	header.Active = false
	header.ZIndex = 5
	header.Parent = content

	local headerLayout = Instance.new("UIListLayout")
	headerLayout.FillDirection = Enum.FillDirection.Horizontal
	headerLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	headerLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	headerLayout.Padding = UDim.new(0, 6)
	headerLayout.SortOrder = Enum.SortOrder.LayoutOrder
	headerLayout.Parent = header

	local badge = Instance.new("Frame")
	badge.Name = "GlyphBadge"
	badge.LayoutOrder = 1
	badge.Size = UDim2.fromScale(1, 1)
	badge.BackgroundColor3 = DEFAULT_ACCENT
	badge.BackgroundTransparency = 0.15
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 6

	local badgeAspect = Instance.new("UIAspectRatioConstraint")
	badgeAspect.AspectRatio = 1
	badgeAspect.Parent = badge

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.3, 0)
	badgeCorner.Parent = badge

	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.BackgroundTransparency = 1
	glyph.Text = "◈"
	glyph.TextColor3 = Color3.fromRGB(14, 18, 26)
	glyph.Font = Enum.Font.GothamBlack
	glyph.TextScaled = true
	glyph.Active = false
	glyph.ZIndex = 7

	local glyphConstraint = Instance.new("UITextSizeConstraint")
	glyphConstraint.MinTextSize = 9
	glyphConstraint.MaxTextSize = 14
	glyphConstraint.Parent = glyph

	glyph.Parent = badge
	badge.Parent = header

	local speaker = Instance.new("TextLabel")
	speaker.Name = "Speaker"
	speaker.LayoutOrder = 2
	speaker.Size = UDim2.new(1, -28, 1, 0)
	speaker.BackgroundTransparency = 1
	speaker.Text = "SYSTEM"
	speaker.TextColor3 = DEFAULT_ACCENT
	speaker.Font = Enum.Font.GothamBold
	speaker.TextScaled = true
	speaker.TextXAlignment = Enum.TextXAlignment.Left
	speaker.TextYAlignment = Enum.TextYAlignment.Center
	speaker.Active = false
	speaker.ZIndex = 6

	local speakerConstraint = Instance.new("UITextSizeConstraint")
	speakerConstraint.MinTextSize = 10
	speakerConstraint.MaxTextSize = 15
	speakerConstraint.Parent = speaker

	speaker.Parent = header

	local body = Instance.new("TextLabel")
	body.Name = "Message"
	body.Position = UDim2.fromScale(0, 0.38)
	body.Size = UDim2.fromScale(1, 0.62)
	body.BackgroundTransparency = 1
	body.Text = ""
	body.TextColor3 = TEXT_COLOR
	body.Font = Enum.Font.GothamMedium
	body.TextScaled = true
	body.TextWrapped = true
	body.TextXAlignment = Enum.TextXAlignment.Left
	body.TextYAlignment = Enum.TextYAlignment.Top
	body.Active = false
	body.ZIndex = 6

	local bodyConstraint = Instance.new("UITextSizeConstraint")
	bodyConstraint.MinTextSize = 11
	bodyConstraint.MaxTextSize = 18
	bodyConstraint.Parent = body

	body.Parent = content
	frame.Parent = parent

	rootFrame = frame
	accentBar = bar
	cardStroke = stroke
	glyphBadge = badge
	glyphLabel = glyph
	speakerLabel = speaker
	messageLabel = body

	return frame
end

function NarrativeToast.Show(payload: Types.CuePayload)
	if rootFrame == nil then
		return
	end

	local hasBody = (payload.message ~= nil and payload.message ~= "")
		or (payload.title ~= nil and payload.title ~= "")
	if not hasBody then
		return
	end

	if #queue >= MAX_QUEUE_SIZE then
		table.remove(queue, 1)
	end
	table.insert(queue, payload)

	if not isShowing then
		showNext()
	end
end

function NarrativeToast.Clear()
	displayToken += 1
	cancelTweens()
	table.clear(queue)
	isShowing = false
	if rootFrame ~= nil then
		rootFrame.Visible = false
		rootFrame.Position = hiddenPosition
	end
end

function NarrativeToast.SetCountdownActive(active: boolean)
	restPosition = if active then COUNTDOWN_REST_POSITION else BASE_REST_POSITION
	hiddenPosition = if active then COUNTDOWN_HIDDEN_POSITION else BASE_HIDDEN_POSITION
	if rootFrame ~= nil then
		if isShowing then
			TweenService:Create(
				rootFrame,
				TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ Position = restPosition }
			):Play()
		else
			rootFrame.Position = hiddenPosition
		end
	end
end

function NarrativeToast.GetFrame(): Frame
	assert(rootFrame ~= nil, "NarrativeToast.Create must be called before GetFrame")
	return rootFrame
end

return NarrativeToast
