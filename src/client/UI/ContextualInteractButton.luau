--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Strings = require(Shared:WaitForChild("Strings"))

export type TriggerCallback = (prompt: ProximityPrompt) -> ()

local ContextualInteractButton = {}

local BUTTON_NAME = "ContextualInteractButton"
local BG_COLOR = Color3.fromRGB(16, 22, 34)
local BG_PRESSED_COLOR = Color3.fromRGB(30, 41, 59)
local ACCENT_COLOR = Color3.fromRGB(245, 197, 66)
local ACCENT_PULSE_COLOR = Color3.fromRGB(254, 240, 138)
local TEXT_WHITE = Color3.fromRGB(255, 255, 255)
local TEXT_MUTED = Color3.fromRGB(226, 232, 240)
local TRACK_BG = Color3.fromRGB(30, 41, 59)

-- Right-side thumb-reachable placement cleanly above Roblox's bottom-right jump button.
local REST_POSITION = UDim2.new(1, -24, 1, -152)
local DEFAULT_SIZE = UDim2.fromScale(0.13, 0.2)
local MIN_TOUCH_SIZE = Vector2.new(84, 76)
local MAX_TOUCH_SIZE = Vector2.new(118, 106)

local rootButton: TextButton? = nil
local buttonScale: UIScale? = nil
local buttonStroke: UIStroke? = nil
local iconCircle: Frame? = nil
local primaryLabel: TextLabel? = nil
local actionLabel: TextLabel? = nil
local holdTrack: Frame? = nil
local holdFill: Frame? = nil

local activePrompt: ProximityPrompt? = nil
local isVisible = false
local visibilityToken = 0
local isHolding = false
local activeHoldInput: InputObject? = nil
local onTriggeredCallback: TriggerCallback? = nil

local promptConnections: { RBXScriptConnection } = {}
local buttonConnections: { RBXScriptConnection } = {}
local pulseTween: Tween? = nil
local scaleTween: Tween? = nil
local holdProgressTween: Tween? = nil

local function disconnectList(list: { RBXScriptConnection })
	for _, conn in list do
		conn:Disconnect()
	end
	table.clear(list)
end

local function cancelPulseTween()
	if pulseTween ~= nil then
		pulseTween:Cancel()
		pulseTween = nil
	end
end

local function cancelScaleTween()
	if scaleTween ~= nil then
		scaleTween:Cancel()
		scaleTween = nil
	end
end

local function cancelHoldProgressTween()
	if holdProgressTween ~= nil then
		holdProgressTween:Cancel()
		holdProgressTween = nil
	end
end

local function resetHoldVisual()
	cancelHoldProgressTween()
	if holdFill ~= nil then
		holdFill.Size = UDim2.fromScale(0, 1)
	end
	if rootButton ~= nil then
		rootButton.BackgroundColor3 = BG_COLOR
	end
end

local function endHold()
	if not isHolding then
		activeHoldInput = nil
		return
	end
	local prompt = activePrompt
	isHolding = false
	activeHoldInput = nil
	resetHoldVisual()

	if buttonScale ~= nil and isVisible then
		cancelScaleTween()
		scaleTween = TweenService:Create(
			buttonScale,
			TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
		scaleTween:Play()
	end

	if prompt ~= nil and prompt.Parent ~= nil then
		pcall(function()
			prompt:InputHoldEnd()
		end)
	end
end

local function startHold(inputObject: InputObject)
	local prompt = activePrompt
	if prompt == nil or not isVisible or not prompt.Enabled or prompt.Parent == nil then
		return
	end
	if isHolding then
		return
	end

	isHolding = true
	activeHoldInput = inputObject

	if rootButton ~= nil then
		rootButton.BackgroundColor3 = BG_PRESSED_COLOR
	end

	if buttonScale ~= nil then
		cancelScaleTween()
		scaleTween = TweenService:Create(
			buttonScale,
			TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Scale = 0.92 }
		)
		scaleTween:Play()
	end

	local holdDuration = 0
	local okDuration, value = pcall(function()
		return prompt.HoldDuration
	end)
	if okDuration and type(value) == "number" and value > 0 then
		holdDuration = value
	end

	if holdTrack ~= nil and holdFill ~= nil then
		if holdDuration > 0 then
			holdTrack.Visible = true
			holdFill.Size = UDim2.fromScale(0, 1)
			cancelHoldProgressTween()
			holdProgressTween = TweenService:Create(
				holdFill,
				TweenInfo.new(holdDuration, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
				{ Size = UDim2.fromScale(1, 1) }
			)
			holdProgressTween:Play()
		else
			holdTrack.Visible = false
			holdFill.Size = UDim2.fromScale(0, 1)
		end
	end

	pcall(function()
		prompt:InputHoldBegin()
	end)
end

local function resolvePromptLabel(prompt: ProximityPrompt): string
	local actionText = prompt.ActionText
	if type(actionText) == "string" and actionText ~= "" then
		return actionText
	end
	local objectText = prompt.ObjectText
	if type(objectText) == "string" and objectText ~= "" then
		return objectText
	end
	return Strings.UI.InteractButton
end

local function refreshPromptText(prompt: ProximityPrompt)
	if actionLabel ~= nil then
		actionLabel.Text = resolvePromptLabel(prompt)
	end
	if holdTrack ~= nil then
		holdTrack.Visible = prompt.HoldDuration > 0
	end
end

local function startPulse()
	cancelPulseTween()
	local stroke = buttonStroke
	if stroke == nil then
		return
	end
	stroke.Color = ACCENT_COLOR
	stroke.Thickness = 3.5
	stroke.Transparency = 0.05

	pulseTween = TweenService:Create(
		stroke,
		TweenInfo.new(0.85, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{
			Color = ACCENT_PULSE_COLOR,
			Thickness = 4.5,
			Transparency = 0,
		}
	)
	pulseTween:Play()
end

function ContextualInteractButton.Create(parent: ScreenGui): TextButton
	local existing = parent:FindFirstChild(BUTTON_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	disconnectList(promptConnections)
	disconnectList(buttonConnections)
	cancelPulseTween()
	cancelScaleTween()
	resetHoldVisual()

	activePrompt = nil
	isVisible = false
	isHolding = false
	activeHoldInput = nil

	local button = Instance.new("TextButton")
	button.Name = BUTTON_NAME
	button.AnchorPoint = Vector2.new(1, 1)
	button.Position = REST_POSITION
	button.Size = DEFAULT_SIZE
	button.BackgroundColor3 = BG_COLOR
	button.BackgroundTransparency = 0.08
	button.BorderSizePixel = 0
	button.AutoButtonColor = false
	button.Text = ""
	button.Visible = false
	button.Active = true
	button.Selectable = true
	button.Modal = false
	button.ZIndex = 10

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = MIN_TOUCH_SIZE
	sizeConstraint.MaxSize = MAX_TOUCH_SIZE
	sizeConstraint.Parent = button

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 22)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = ACCENT_COLOR
	stroke.Thickness = 3.5
	stroke.Transparency = 0.05
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = button

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0, 6)
	padding.PaddingBottom = UDim.new(0, 8)
	padding.PaddingLeft = UDim.new(0, 6)
	padding.PaddingRight = UDim.new(0, 6)
	padding.Parent = button

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Vertical
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 3)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = button

	local iconHolder = Instance.new("Frame")
	iconHolder.Name = "GlyphBadge"
	iconHolder.LayoutOrder = 1
	iconHolder.Size = UDim2.fromOffset(28, 28)
	iconHolder.BackgroundColor3 = ACCENT_COLOR
	iconHolder.BorderSizePixel = 0
	iconHolder.Active = false
	iconHolder.ZIndex = 11

	local iconCorner = Instance.new("UICorner")
	iconCorner.CornerRadius = UDim.new(0.5, 0)
	iconCorner.Parent = iconHolder

	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.BackgroundTransparency = 1
	glyph.Text = "⚡"
	glyph.TextColor3 = BG_COLOR
	glyph.Font = Enum.Font.GothamBlack
	glyph.TextScaled = true
	glyph.Active = false
	glyph.ZIndex = 12

	local glyphConstraint = Instance.new("UITextSizeConstraint")
	glyphConstraint.MinTextSize = 12
	glyphConstraint.MaxTextSize = 18
	glyphConstraint.Parent = glyph

	glyph.Parent = iconHolder
	iconHolder.Parent = button

	local useLabel = Instance.new("TextLabel")
	useLabel.Name = "UseLabel"
	useLabel.LayoutOrder = 2
	useLabel.Size = UDim2.new(1, 0, 0, 14)
	useLabel.BackgroundTransparency = 1
	useLabel.Text = Strings.UI.InteractButton
	useLabel.TextColor3 = ACCENT_COLOR
	useLabel.Font = Enum.Font.GothamBlack
	useLabel.TextScaled = true
	useLabel.Active = false
	useLabel.ZIndex = 11

	local useConstraint = Instance.new("UITextSizeConstraint")
	useConstraint.MinTextSize = 10
	useConstraint.MaxTextSize = 14
	useConstraint.Parent = useLabel
	useLabel.Parent = button

	local subLabel = Instance.new("TextLabel")
	subLabel.Name = "ActionLabel"
	subLabel.LayoutOrder = 3
	subLabel.Size = UDim2.new(1, 0, 0, 22)
	subLabel.BackgroundTransparency = 1
	subLabel.Text = Strings.UI.InteractButton
	subLabel.TextColor3 = TEXT_WHITE
	subLabel.Font = Enum.Font.GothamBold
	subLabel.TextScaled = true
	subLabel.TextWrapped = true
	subLabel.TextTruncate = Enum.TextTruncate.AtEnd
	subLabel.Active = false
	subLabel.ZIndex = 11

	local subConstraint = Instance.new("UITextSizeConstraint")
	subConstraint.MinTextSize = 9
	subConstraint.MaxTextSize = 13
	subConstraint.Parent = subLabel
	subLabel.Parent = button

	-- Hold progress indicator inside button for zero-sound tactile feedback on hold prompts.
	local track = Instance.new("Frame")
	track.Name = "HoldTrack"
	track.LayoutOrder = 4
	track.Size = UDim2.new(0.82, 0, 0, 4)
	track.BackgroundColor3 = TRACK_BG
	track.BorderSizePixel = 0
	track.Visible = false
	track.ClipsDescendants = true
	track.Active = false
	track.ZIndex = 11

	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track

	local fill = Instance.new("Frame")
	fill.Name = "HoldFill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BackgroundColor3 = TEXT_MUTED
	fill.BorderSizePixel = 0
	fill.Active = false
	fill.ZIndex = 12

	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill

	fill.Parent = track
	track.Parent = button

	table.insert(
		buttonConnections,
		button.InputBegan:Connect(function(input: InputObject)
			if
				input.UserInputType == Enum.UserInputType.Touch
				or input.UserInputType == Enum.UserInputType.MouseButton1
			then
				startHold(input)
			end
		end)
	)

	table.insert(
		buttonConnections,
		button.InputEnded:Connect(function(input: InputObject)
			if activeHoldInput == input then
				endHold()
			end
		end)
	)

	-- Fallback in case thumb slides off the button before releasing.
	table.insert(
		buttonConnections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if activeHoldInput == input then
				endHold()
			end
		end)
	)

	table.insert(
		buttonConnections,
		button.Activated:Connect(function()
			local prompt = activePrompt
			if prompt ~= nil and onTriggeredCallback ~= nil then
				onTriggeredCallback(prompt)
			end
		end)
	)

	button.Parent = parent

	rootButton = button
	buttonScale = scale
	buttonStroke = stroke
	iconCircle = iconHolder
	primaryLabel = useLabel
	actionLabel = subLabel
	holdTrack = track
	holdFill = fill

	return button
end

function ContextualInteractButton.ShowForPrompt(prompt: ProximityPrompt)
	local button = rootButton
	if button == nil then
		return
	end

	local switchedPrompt = activePrompt ~= prompt
	if switchedPrompt and isHolding then
		endHold()
	end

	disconnectList(promptConnections)
	activePrompt = prompt
	refreshPromptText(prompt)

	table.insert(
		promptConnections,
		prompt:GetPropertyChangedSignal("ActionText"):Connect(function()
			if activePrompt == prompt then
				refreshPromptText(prompt)
			end
		end)
	)
	table.insert(
		promptConnections,
		prompt:GetPropertyChangedSignal("ObjectText"):Connect(function()
			if activePrompt == prompt then
				refreshPromptText(prompt)
			end
		end)
	)
	table.insert(
		promptConnections,
		prompt:GetPropertyChangedSignal("HoldDuration"):Connect(function()
			if activePrompt == prompt then
				refreshPromptText(prompt)
			end
		end)
	)

	visibilityToken += 1
	local wasVisible = isVisible
	isVisible = true
	button.Visible = true

	if iconCircle ~= nil then
		iconCircle.BackgroundColor3 = ACCENT_COLOR
	end
	if primaryLabel ~= nil then
		primaryLabel.Text = Strings.UI.InteractButton
	end

	if not wasVisible or switchedPrompt then
		cancelScaleTween()
		if buttonScale ~= nil then
			buttonScale.Scale = if wasVisible then 1.06 else 0.84
			scaleTween = TweenService:Create(
				buttonScale,
				TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
			scaleTween:Play()
		end
		startPulse()
	end
end

function ContextualInteractButton.Hide()
	endHold()
	disconnectList(promptConnections)
	cancelPulseTween()
	cancelScaleTween()
	resetHoldVisual()

	activePrompt = nil
	visibilityToken += 1
	local myToken = visibilityToken

	if not isVisible then
		if rootButton ~= nil then
			rootButton.Visible = false
		end
		return
	end

	isVisible = false

	local button = rootButton
	if button == nil then
		return
	end

	if buttonScale ~= nil then
		local tween = TweenService:Create(
			buttonScale,
			TweenInfo.new(0.14, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Scale = 0.84 }
		)
		scaleTween = tween
		tween.Completed:Connect(function()
			if visibilityToken ~= myToken then
				return
			end
			if rootButton ~= nil then
				rootButton.Visible = false
			end
		end)
		tween:Play()
	else
		button.Visible = false
	end
end

function ContextualInteractButton.IsVisible(): boolean
	return isVisible
end

function ContextualInteractButton.GetButton(): TextButton
	assert(rootButton ~= nil, "ContextualInteractButton.Create must be called before GetButton")
	return rootButton
end

function ContextualInteractButton.SetOnTriggered(fn: TriggerCallback?)
	onTriggeredCallback = fn
end

return ContextualInteractButton
