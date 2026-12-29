--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local CueController = require(script.Parent:WaitForChild("CueController"))

local OpeningCutsceneController = {
	Priority = 30,
}

local GUI_NAME = "OpeningCutsceneGui"
local BAR_HEIGHT_SCALE = 0.12
local TOP_BAR_HIDDEN = UDim2.fromScale(0, -BAR_HEIGHT_SCALE - 0.02)
local TOP_BAR_SHOWN = UDim2.fromScale(0, 0)
local BOTTOM_BAR_HIDDEN = UDim2.fromScale(0, 1.02)
local BOTTOM_BAR_SHOWN = UDim2.fromScale(0, 1 - BAR_HEIGHT_SCALE)

local FADE_OUT_SECONDS = 0.45
local IMPACT_FLASH_SECONDS = 0.28

local screenGui: ScreenGui? = nil
local blackoutOverlay: Frame? = nil
local impactFlash: Frame? = nil
local topBar: Frame? = nil
local bottomBar: Frame? = nil
local vignetteFrames: { Frame } = {}
local bustedLabel: TextLabel? = nil
local bustedStroke: UIStroke? = nil
local bustedScale: UIScale? = nil

local eventConnection: RBXScriptConnection? = nil
local activeTweens: { Tween } = {}
local cutsceneToken = 0
local initialized = false
local started = false

local function cancelTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function trackTween(tween: Tween): Tween
	table.insert(activeTweens, tween)
	return tween
end

local function setVignetteTransparency(alpha: number)
	for _, frame in vignetteFrames do
		frame.BackgroundTransparency = alpha
	end
end

local function hideOverlayImmediate()
	cutsceneToken += 1
	cancelTweens()

	if blackoutOverlay ~= nil then
		blackoutOverlay.BackgroundTransparency = 1
		blackoutOverlay.Visible = false
	end
	if impactFlash ~= nil then
		impactFlash.BackgroundTransparency = 1
	end
	if topBar ~= nil then
		topBar.Position = TOP_BAR_HIDDEN
		topBar.BackgroundTransparency = 1
	end
	if bottomBar ~= nil then
		bottomBar.Position = BOTTOM_BAR_HIDDEN
		bottomBar.BackgroundTransparency = 1
	end
	setVignetteTransparency(1)

	if bustedLabel ~= nil then
		bustedLabel.TextTransparency = 1
		bustedLabel.Visible = false
	end
	if bustedStroke ~= nil then
		bustedStroke.Transparency = 1
	end
	if bustedScale ~= nil then
		bustedScale.Scale = 1
	end
end

local function createVignetteEdge(
	parent: Instance,
	name: string,
	position: UDim2,
	size: UDim2,
	rotation: number
): Frame
	local edge = Instance.new("Frame")
	edge.Name = name
	edge.Position = position
	edge.Size = size
	edge.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	edge.BackgroundTransparency = 1
	edge.BorderSizePixel = 0
	edge.Active = false
	edge.ZIndex = 2

	local gradient = Instance.new("UIGradient")
	gradient.Rotation = rotation
	gradient.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(1, 1),
	})
	gradient.Parent = edge

	edge.Parent = parent
	return edge
end

local function ensureOverlayGui()
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil and existing:IsA("ScreenGui") then
		existing:Destroy()
	end

	table.clear(vignetteFrames)

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.DisplayOrder = 50
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local overlay = Instance.new("Frame")
	overlay.Name = "BlackoutOverlay"
	overlay.Size = UDim2.fromScale(1, 1)
	overlay.Position = UDim2.fromScale(0, 0)
	overlay.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
	overlay.BackgroundTransparency = 1
	overlay.BorderSizePixel = 0
	overlay.Active = false
	overlay.Visible = false
	overlay.ZIndex = 1
	overlay.Parent = gui

	local flash = Instance.new("Frame")
	flash.Name = "ImpactFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(200, 32, 32)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Active = false
	flash.ZIndex = 3
	flash.Parent = overlay

	table.insert(
		vignetteFrames,
		createVignetteEdge(
			overlay,
			"TopVignette",
			UDim2.fromScale(0, 0),
			UDim2.fromScale(1, 0.24),
			90
		)
	)
	table.insert(
		vignetteFrames,
		createVignetteEdge(
			overlay,
			"BottomVignette",
			UDim2.fromScale(0, 0.76),
			UDim2.fromScale(1, 0.24),
			270
		)
	)
	table.insert(
		vignetteFrames,
		createVignetteEdge(
			overlay,
			"LeftVignette",
			UDim2.fromScale(0, 0),
			UDim2.fromScale(0.18, 1),
			0
		)
	)
	table.insert(
		vignetteFrames,
		createVignetteEdge(
			overlay,
			"RightVignette",
			UDim2.fromScale(0.82, 0),
			UDim2.fromScale(0.18, 1),
			180
		)
	)

	local tBar = Instance.new("Frame")
	tBar.Name = "TopBar"
	tBar.Position = TOP_BAR_HIDDEN
	tBar.Size = UDim2.fromScale(1, BAR_HEIGHT_SCALE)
	tBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	tBar.BackgroundTransparency = 1
	tBar.BorderSizePixel = 0
	tBar.Active = false
	tBar.ZIndex = 4
	tBar.Parent = overlay

	local bBar = Instance.new("Frame")
	bBar.Name = "BottomBar"
	bBar.Position = BOTTOM_BAR_HIDDEN
	bBar.Size = UDim2.fromScale(1, BAR_HEIGHT_SCALE)
	bBar.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	bBar.BackgroundTransparency = 1
	bBar.BorderSizePixel = 0
	bBar.Active = false
	bBar.ZIndex = 4
	bBar.Parent = overlay

	local busted = Instance.new("TextLabel")
	busted.Name = "BustedFlash"
	busted.AnchorPoint = Vector2.new(0.5, 0.5)
	busted.Position = UDim2.fromScale(0.5, 0.5)
	busted.Size = UDim2.fromScale(0.7, 0.2)
	busted.BackgroundTransparency = 1
	busted.Text = "BUSTED!"
	busted.TextColor3 = Color3.fromRGB(255, 214, 70)
	busted.TextTransparency = 1
	busted.Font = Enum.Font.GothamBlack
	busted.TextScaled = true
	busted.Rotation = -4
	busted.Active = false
	busted.Visible = false
	busted.ZIndex = 5

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MinTextSize = 28
	textConstraint.MaxTextSize = 96
	textConstraint.Parent = busted

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(165, 22, 22)
	stroke.Thickness = 4
	stroke.Transparency = 1
	stroke.Parent = busted

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = busted

	busted.Parent = overlay
	gui.Parent = playerGui

	screenGui = gui
	blackoutOverlay = overlay
	impactFlash = flash
	topBar = tBar
	bottomBar = bBar
	bustedLabel = busted
	bustedStroke = stroke
	bustedScale = scale
end

local function playArrestBlackout(durationSeconds: number)
	if blackoutOverlay == nil then
		ensureOverlayGui()
	end
	local overlay = blackoutOverlay
	if overlay == nil then
		return
	end

	cutsceneToken += 1
	cancelTweens()

	local fadeInSeconds = math.clamp(durationSeconds * 0.35, 0.22, 0.6)
	local fadeInfo = TweenInfo.new(fadeInSeconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)

	overlay.BackgroundTransparency = 1
	overlay.Visible = true

	trackTween(TweenService:Create(overlay, fadeInfo, { BackgroundTransparency = 0 })):Play()

	if impactFlash ~= nil then
		impactFlash.BackgroundTransparency = 0.58
		trackTween(
			TweenService:Create(
				impactFlash,
				TweenInfo.new(IMPACT_FLASH_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{ BackgroundTransparency = 1 }
			)
		):Play()
	end

	if topBar ~= nil then
		topBar.Position = TOP_BAR_HIDDEN
		topBar.BackgroundTransparency = 0
		trackTween(TweenService:Create(topBar, fadeInfo, { Position = TOP_BAR_SHOWN })):Play()
	end

	if bottomBar ~= nil then
		bottomBar.Position = BOTTOM_BAR_HIDDEN
		bottomBar.BackgroundTransparency = 0
		trackTween(TweenService:Create(bottomBar, fadeInfo, { Position = BOTTOM_BAR_SHOWN })):Play()
	end

	for _, frame in vignetteFrames do
		frame.BackgroundTransparency = 1
		trackTween(TweenService:Create(frame, fadeInfo, { BackgroundTransparency = 0.1 })):Play()
	end

	if bustedLabel ~= nil then
		bustedLabel.TextTransparency = 0
		bustedLabel.Visible = true
	end
	if bustedStroke ~= nil then
		bustedStroke.Transparency = 0
	end
	if bustedScale ~= nil then
		bustedScale.Scale = 1.4
		trackTween(
			TweenService:Create(
				bustedScale,
				TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1 }
			)
		):Play()
	end
end

local function playArrestComplete()
	local overlay = blackoutOverlay
	if overlay == nil or not overlay.Visible then
		return
	end

	cutsceneToken += 1
	local myToken = cutsceneToken
	cancelTweens()

	local outInfo = TweenInfo.new(FADE_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	local fadeOut = trackTween(TweenService:Create(overlay, outInfo, {
		BackgroundTransparency = 1,
	}))

	if topBar ~= nil then
		trackTween(TweenService:Create(topBar, outInfo, {
			Position = TOP_BAR_HIDDEN,
			BackgroundTransparency = 1,
		})):Play()
	end
	if bottomBar ~= nil then
		trackTween(TweenService:Create(bottomBar, outInfo, {
			Position = BOTTOM_BAR_HIDDEN,
			BackgroundTransparency = 1,
		})):Play()
	end
	for _, frame in vignetteFrames do
		trackTween(TweenService:Create(frame, outInfo, { BackgroundTransparency = 1 })):Play()
	end
	if impactFlash ~= nil then
		impactFlash.BackgroundTransparency = 1
	end
	if bustedLabel ~= nil then
		trackTween(TweenService:Create(bustedLabel, outInfo, { TextTransparency = 1 })):Play()
	end
	if bustedStroke ~= nil then
		trackTween(TweenService:Create(bustedStroke, outInfo, { Transparency = 1 })):Play()
	end
	if bustedScale ~= nil then
		trackTween(TweenService:Create(bustedScale, outInfo, { Scale = 0.9 })):Play()
	end

	fadeOut.Completed:Connect(function()
		if myToken ~= cutsceneToken then
			return
		end
		hideOverlayImmediate()
	end)
	fadeOut:Play()
end

local function onOpeningEvent(payload: any)
	if type(payload) ~= "table" then
		return
	end

	local stage = payload.stage
	if stage == "Assembled" then
		CueController.PlayCue("ComputerAssemble")
	elseif stage == "MessageSent" then
		CueController.PlayCue("ComputerSend")
	elseif stage == "ArrestBlackout" then
		CueController.PlayCue("ArrestCut")
		local duration = if type(payload.duration) == "number" and payload.duration > 0
			then payload.duration
			else ChapterConfig.OpeningBlackoutSeconds
		playArrestBlackout(duration)
	elseif stage == "ArrestComplete" then
		playArrestComplete()
	elseif stage == "Reset" then
		hideOverlayImmediate()
	end
end

function OpeningCutsceneController.Init()
	if initialized then
		return
	end
	initialized = true
	ensureOverlayGui()
end

function OpeningCutsceneController.Start()
	if not initialized then
		OpeningCutsceneController.Init()
	end
	if started then
		return
	end
	started = true

	local remote = Remotes.GetEvent(Remotes.Names.OpeningSequenceEvent)
	eventConnection = remote.OnClientEvent:Connect(onOpeningEvent)
end

function OpeningCutsceneController.Destroy()
	hideOverlayImmediate()
	if eventConnection ~= nil then
		eventConnection:Disconnect()
		eventConnection = nil
	end
	if screenGui ~= nil then
		screenGui:Destroy()
		screenGui = nil
	end
	blackoutOverlay = nil
	impactFlash = nil
	topBar = nil
	bottomBar = nil
	table.clear(vignetteFrames)
	bustedLabel = nil
	bustedStroke = nil
	bustedScale = nil
	started = false
end

return OpeningCutsceneController
