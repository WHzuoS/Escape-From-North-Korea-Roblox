--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Types = require(Shared:WaitForChild("Types"))

local NarrativeToast =
	require(script.Parent.Parent:WaitForChild("UI"):WaitForChild("NarrativeToast"))

local MansionCountdownUI = {
	Priority = 40,
}

local GUI_NAME = "MansionCountdownGui"
local PILL_NAME = "CountdownPill"

local BG_COLOR = Color3.fromRGB(16, 20, 28)
local TRACK_COLOR = Color3.fromRGB(40, 48, 62)
local TEXT_COLOR = Color3.fromRGB(255, 255, 255)
local ACCENT_NORMAL = Color3.fromRGB(245, 158, 11)
local ACCENT_TENSE = Color3.fromRGB(249, 115, 22)
local ACCENT_URGENT = Color3.fromRGB(239, 68, 68)
local ACCENT_FLASH = Color3.fromRGB(254, 226, 226)

local SHAKE_RAMP_THRESHOLD_SECONDS = 15
local URGENT_THRESHOLD_SECONDS = 10
local WAVE_PULSE_INTERVAL_SECONDS = ChapterConfig.MansionDebrisWaveIntervalSeconds
local WAVE_PULSE_DURATION_SECONDS = 0.42
local MAX_SHAKE_STUDS = 0.34

local initialized = false
local started = false

local pillFrame: Frame? = nil
local pillScale: UIScale? = nil
local pillStroke: UIStroke? = nil
local badgeFrame: Frame? = nil
local badgeGlyph: TextLabel? = nil
local clockIconFrame: Frame? = nil
local timerLabel: TextLabel? = nil
local fillBar: Frame? = nil

local timerActive = false
local displayRemaining = ChapterConfig.MansionCountdownSeconds
local totalSeconds = ChapterConfig.MansionCountdownSeconds
local pulseClock = 0
local wavePulseClock = 0
local wavePulseStrength = 0

local activeHumanoid: Humanoid? = nil
local lastAppliedOffset = Vector3.zero

local timerConnection: RBXScriptConnection? = nil
local renderConnection: RBXScriptConnection? = nil
local characterAddedConnection: RBXScriptConnection? = nil
local characterRemovingConnection: RBXScriptConnection? = nil
local destroyConnection: RBXScriptConnection? = nil

local function getLocalPlayer(): Player
	local player = Players.LocalPlayer
	assert(player ~= nil, "MansionCountdownUI requires Players.LocalPlayer")
	return player
end

local function clearCameraOffset()
	local hum = activeHumanoid
	if hum ~= nil and hum.Parent ~= nil and lastAppliedOffset ~= Vector3.zero then
		hum.CameraOffset -= lastAppliedOffset
	end
	lastAppliedOffset = Vector3.zero
end

local function bindHumanoidFromCharacter(character: Model?)
	clearCameraOffset()
	if character == nil then
		activeHumanoid = nil
		return
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	activeHumanoid = hum
end

local function applyCameraOffset(nextOffset: Vector3)
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end

	local character = localPlayer.Character
	local hum = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	if hum ~= activeHumanoid then
		clearCameraOffset()
		activeHumanoid = hum
	end

	if hum == nil or hum.Parent == nil then
		lastAppliedOffset = Vector3.zero
		return
	end

	if lastAppliedOffset ~= nextOffset then
		hum.CameraOffset = hum.CameraOffset - lastAppliedOffset + nextOffset
		lastAppliedOffset = nextOffset
	end
end

local function formatCountdown(seconds: number): string
	local clamped = math.max(0, seconds)
	if clamped >= 100 then
		return string.format("%.1f", clamped)
	end
	return string.format("%04.1f", clamped)
end

local function getAccentColor(remaining: number): Color3
	if remaining < URGENT_THRESHOLD_SECONDS then
		return ACCENT_URGENT
	elseif remaining < SHAKE_RAMP_THRESHOLD_SECONDS then
		return ACCENT_TENSE
	end
	return ACCENT_NORMAL
end

local function updateVisuals(
	remaining: number,
	total: number,
	scaleValue: number,
	flashFactor: number
)
	local safeTotal = if total > 0 then total else ChapterConfig.MansionCountdownSeconds
	local ratio = math.clamp(remaining / safeTotal, 0, 1)
	local baseAccent = getAccentColor(remaining)
	local accent = baseAccent:Lerp(ACCENT_FLASH, math.clamp(flashFactor, 0, 0.7))

	if timerLabel ~= nil then
		timerLabel.Text = formatCountdown(remaining)
		timerLabel.TextColor3 = if remaining < URGENT_THRESHOLD_SECONDS then accent else TEXT_COLOR
	end

	if fillBar ~= nil then
		fillBar.Size = UDim2.fromScale(ratio, 1)
		fillBar.BackgroundColor3 = accent
	end

	if pillStroke ~= nil then
		pillStroke.Color = accent
		pillStroke.Thickness = if remaining < URGENT_THRESHOLD_SECONDS then 2.6 else 2.0
		pillStroke.Transparency = if remaining < URGENT_THRESHOLD_SECONDS then 0.05 else 0.2
	end

	if badgeFrame ~= nil then
		badgeFrame.BackgroundColor3 = accent
	end

	local isUrgent = remaining < URGENT_THRESHOLD_SECONDS
	if badgeGlyph ~= nil then
		badgeGlyph.Text = "!"
		badgeGlyph.Visible = isUrgent
	end
	if clockIconFrame ~= nil then
		clockIconFrame.Visible = not isUrgent
	end

	if pillScale ~= nil then
		pillScale.Scale = scaleValue
	end
end

local function setPillHidden()
	timerActive = false
	pulseClock = 0
	wavePulseClock = 0
	wavePulseStrength = 0
	clearCameraOffset()
	NarrativeToast.SetCountdownActive(false)

	if pillFrame ~= nil then
		pillFrame.Visible = false
	end
	if pillScale ~= nil then
		pillScale.Scale = 1
	end
	if pillStroke ~= nil then
		pillStroke.Color = ACCENT_NORMAL
		pillStroke.Thickness = 2.0
		pillStroke.Transparency = 0.2
	end
	if fillBar ~= nil then
		fillBar.Size = UDim2.fromScale(1, 1)
		fillBar.BackgroundColor3 = ACCENT_NORMAL
	end
end

local function buildUI(parent: ScreenGui): Frame
	local existing = parent:FindFirstChild(PILL_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	-- Positioned cleanly below ObjectiveBanner, keeping bottom corners 100% clear for mobile touch.
	local frame = Instance.new("Frame")
	frame.Name = PILL_NAME
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.new(0.5, 0, 0.010, 46)
	frame.Size = UDim2.fromScale(0.24, 0.048)
	frame.BackgroundColor3 = BG_COLOR
	frame.BackgroundTransparency = 0.12
	frame.BorderSizePixel = 0
	frame.ClipsDescendants = true
	frame.Visible = false
	frame.Active = false
	frame.ZIndex = 6

	local sizeConstraint = Instance.new("UISizeConstraint")
	sizeConstraint.MinSize = Vector2.new(176, 32)
	sizeConstraint.MaxSize = Vector2.new(252, 38)
	sizeConstraint.Parent = frame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 12)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = ACCENT_NORMAL
	stroke.Thickness = 2.0
	stroke.Transparency = 0.2
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = frame

	-- Top content row: badge + label + SS.d readout
	local content = Instance.new("Frame")
	content.Name = "Content"
	content.Position = UDim2.fromOffset(10, 4)
	content.Size = UDim2.new(1, -20, 1, -12)
	content.BackgroundTransparency = 1
	content.Active = false
	content.ZIndex = 7
	content.Parent = frame

	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.AnchorPoint = Vector2.new(0, 0.5)
	badge.Position = UDim2.fromScale(0, 0.5)
	badge.Size = UDim2.fromOffset(22, 22)
	badge.BackgroundColor3 = ACCENT_NORMAL
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 8

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.5, 0)
	badgeCorner.Parent = badge

	-- Crisp vector clock face icon (avoids missing Unicode glyph tofu boxes in GothamBlack)
	local clockIcon = Instance.new("Frame")
	clockIcon.Name = "ClockIcon"
	clockIcon.AnchorPoint = Vector2.new(0.5, 0.5)
	clockIcon.Position = UDim2.fromScale(0.5, 0.5)
	clockIcon.Size = UDim2.fromOffset(14, 14)
	clockIcon.BackgroundTransparency = 1
	clockIcon.Active = false
	clockIcon.ZIndex = 9
	clockIcon.Parent = badge

	local clockRing = Instance.new("UIStroke")
	clockRing.Color = BG_COLOR
	clockRing.Thickness = 2
	clockRing.Parent = clockIcon

	local clockRingCorner = Instance.new("UICorner")
	clockRingCorner.CornerRadius = UDim.new(0.5, 0)
	clockRingCorner.Parent = clockIcon

	local handVert = Instance.new("Frame")
	handVert.Name = "MinuteHand"
	handVert.AnchorPoint = Vector2.new(0.5, 1)
	handVert.Position = UDim2.fromScale(0.5, 0.52)
	handVert.Size = UDim2.fromOffset(2, 5)
	handVert.BackgroundColor3 = BG_COLOR
	handVert.BorderSizePixel = 0
	handVert.Active = false
	handVert.ZIndex = 10
	handVert.Parent = clockIcon

	local handHoriz = Instance.new("Frame")
	handHoriz.Name = "HourHand"
	handHoriz.AnchorPoint = Vector2.new(0, 0.5)
	handHoriz.Position = UDim2.fromScale(0.46, 0.5)
	handHoriz.Size = UDim2.fromOffset(4, 2)
	handHoriz.BackgroundColor3 = BG_COLOR
	handHoriz.BorderSizePixel = 0
	handHoriz.Active = false
	handHoriz.ZIndex = 10
	handHoriz.Parent = clockIcon

	local glyph = Instance.new("TextLabel")
	glyph.Name = "Glyph"
	glyph.Size = UDim2.fromScale(1, 1)
	glyph.BackgroundTransparency = 1
	glyph.Text = "!"
	glyph.TextColor3 = BG_COLOR
	glyph.Font = Enum.Font.GothamBlack
	glyph.TextScaled = true
	glyph.Visible = false
	glyph.Active = false
	glyph.ZIndex = 9

	local glyphConstraint = Instance.new("UITextSizeConstraint")
	glyphConstraint.MinTextSize = 10
	glyphConstraint.MaxTextSize = 14
	glyphConstraint.Parent = glyph

	glyph.Parent = badge
	badge.Parent = content

	local label = Instance.new("TextLabel")
	label.Name = "Title"
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.new(0, 29, 0.5, 0)
	label.Size = UDim2.new(0.56, -29, 1, 0)
	label.BackgroundTransparency = 1
	label.Text = Strings.UI.MansionTimerLabel
	label.TextColor3 = Color3.fromRGB(226, 232, 240)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextYAlignment = Enum.TextYAlignment.Center
	label.Active = false
	label.ZIndex = 8

	local labelConstraint = Instance.new("UITextSizeConstraint")
	labelConstraint.MinTextSize = 10
	labelConstraint.MaxTextSize = 15
	labelConstraint.Parent = label

	label.Parent = content

	local readout = Instance.new("TextLabel")
	readout.Name = "Readout"
	readout.AnchorPoint = Vector2.new(1, 0.5)
	readout.Position = UDim2.fromScale(1, 0.5)
	readout.Size = UDim2.fromScale(0.42, 1)
	readout.BackgroundTransparency = 1
	readout.Text = formatCountdown(ChapterConfig.MansionCountdownSeconds)
	readout.TextColor3 = TEXT_COLOR
	readout.Font = Enum.Font.GothamBlack
	readout.TextScaled = true
	readout.TextXAlignment = Enum.TextXAlignment.Right
	readout.TextYAlignment = Enum.TextYAlignment.Center
	readout.Active = false
	readout.ZIndex = 8

	local readoutConstraint = Instance.new("UITextSizeConstraint")
	readoutConstraint.MinTextSize = 13
	readoutConstraint.MaxTextSize = 22
	readoutConstraint.Parent = readout

	readout.Parent = content

	-- Bottom shrinking progress bar inside the pill
	local track = Instance.new("Frame")
	track.Name = "ProgressTrack"
	track.AnchorPoint = Vector2.new(0, 1)
	track.Position = UDim2.fromScale(0, 1)
	track.Size = UDim2.new(1, 0, 0, 5)
	track.BackgroundColor3 = TRACK_COLOR
	track.BorderSizePixel = 0
	track.Active = false
	track.ZIndex = 7
	track.Parent = frame

	local fill = Instance.new("Frame")
	fill.Name = "ProgressFill"
	fill.AnchorPoint = Vector2.new(0, 0)
	fill.Position = UDim2.fromScale(0, 0)
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = ACCENT_NORMAL
	fill.BorderSizePixel = 0
	fill.Active = false
	fill.ZIndex = 8
	fill.Parent = track

	frame.Parent = parent

	pillFrame = frame
	pillScale = scale
	pillStroke = stroke
	badgeFrame = badge
	badgeGlyph = glyph
	clockIconFrame = clockIcon
	timerLabel = readout
	fillBar = fill

	return frame
end

local function onTimerChanged(rawPayload: any)
	if type(rawPayload) ~= "table" then
		return
	end

	local payload = rawPayload :: Types.MansionTimerPayload
	local isActive = payload.active == true
	local nextTotal = if type(payload.total) == "number" and payload.total > 0
		then payload.total
		else ChapterConfig.MansionCountdownSeconds
	local nextRemaining = if type(payload.remaining) == "number"
		then math.clamp(payload.remaining, 0, nextTotal)
		else nextTotal

	totalSeconds = nextTotal
	displayRemaining = nextRemaining

	if not isActive then
		setPillHidden()
		return
	end

	local wasInactive = not timerActive
	timerActive = true

	if pillFrame ~= nil then
		pillFrame.Visible = true
	end
	NarrativeToast.SetCountdownActive(true)

	if wasInactive then
		pulseClock = 0
		wavePulseClock = 0
		wavePulseStrength = 1.0
	end

	updateVisuals(
		displayRemaining,
		totalSeconds,
		if pillScale ~= nil then pillScale.Scale else 1,
		0
	)
end

local function onRenderStep(dt: number)
	if not timerActive then
		if lastAppliedOffset ~= Vector3.zero then
			clearCameraOffset()
		end
		return
	end

	local safeDt = math.min(dt, 0.1)
	pulseClock += safeDt
	displayRemaining = math.max(0, displayRemaining - safeDt)

	-- Periodic rumble pulse approximating debris wave impacts.
	local waveInterval = if displayRemaining <= 10
		then math.max(1.05, WAVE_PULSE_INTERVAL_SECONDS * 0.72)
		elseif displayRemaining <= 20 then math.max(1.25, WAVE_PULSE_INTERVAL_SECONDS * 0.85)
		else WAVE_PULSE_INTERVAL_SECONDS

	wavePulseClock += safeDt
	if wavePulseClock >= waveInterval then
		wavePulseClock -= waveInterval
		wavePulseStrength = 1.0
	end
	if wavePulseStrength > 0 then
		wavePulseStrength = math.max(0, wavePulseStrength - safeDt / WAVE_PULSE_DURATION_SECONDS)
	end

	-- Urgency visual pulse below 10s + subtle bump on wave rumble.
	local scaleValue = 1.0
	local flashFactor = wavePulseStrength * 0.35
	if displayRemaining < URGENT_THRESHOLD_SECONDS then
		local urgency = 1 - math.clamp(displayRemaining / URGENT_THRESHOLD_SECONDS, 0, 1)
		local wave = (math.sin(pulseClock * (9 + urgency * 5)) + 1) * 0.5
		scaleValue = 1 + wave * (0.035 + urgency * 0.03)
		flashFactor = math.max(flashFactor, wave * 0.55)
	end
	scaleValue += wavePulseStrength * 0.03

	updateVisuals(displayRemaining, totalSeconds, scaleValue, flashFactor)

	-- Subtle escalating camera shake below 15s plus brief wave impact rumble.
	local ambientShake = 0
	if displayRemaining < SHAKE_RAMP_THRESHOLD_SECONDS then
		local ramp = 1 - math.clamp(displayRemaining / SHAKE_RAMP_THRESHOLD_SECONDS, 0, 1)
		ambientShake = 0.04 + ramp * 0.22
	end
	local shakeMag = math.min(MAX_SHAKE_STUDS, ambientShake + wavePulseStrength * 0.14)

	if shakeMag > 0.001 then
		local ox = (math.sin(pulseClock * 37.3) + math.cos(pulseClock * 19.7)) * 0.5 * shakeMag
		local oy = (math.cos(pulseClock * 43.1) - math.sin(pulseClock * 23.9)) * 0.5 * shakeMag
		applyCameraOffset(Vector3.new(ox, oy, 0))
	else
		applyCameraOffset(Vector3.zero)
	end
end

local function cleanup()
	setPillHidden()
	if timerConnection ~= nil then
		timerConnection:Disconnect()
		timerConnection = nil
	end
	if renderConnection ~= nil then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	if characterAddedConnection ~= nil then
		characterAddedConnection:Disconnect()
		characterAddedConnection = nil
	end
	if characterRemovingConnection ~= nil then
		characterRemovingConnection:Disconnect()
		characterRemovingConnection = nil
	end
	if destroyConnection ~= nil then
		destroyConnection:Disconnect()
		destroyConnection = nil
	end
	activeHumanoid = nil
end

function MansionCountdownUI.Init()
	if initialized then
		return
	end
	initialized = true

	local localPlayer = getLocalPlayer()
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 14
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	buildUI(gui)
	gui.Parent = playerGui

	destroyConnection = gui.Destroying:Connect(cleanup)

	bindHumanoidFromCharacter(localPlayer.Character)
	characterAddedConnection = localPlayer.CharacterAdded:Connect(function(character: Model)
		bindHumanoidFromCharacter(character)
	end)
	characterRemovingConnection = localPlayer.CharacterRemoving:Connect(function()
		clearCameraOffset()
		activeHumanoid = nil
	end)
end

function MansionCountdownUI.Start()
	if not initialized then
		MansionCountdownUI.Init()
	end
	if started then
		return
	end
	started = true

	timerConnection = Remotes.GetEvent(Remotes.Names.MansionTimerChanged).OnClientEvent
		:Connect(onTimerChanged)
	renderConnection = RunService.RenderStepped:Connect(onRenderStep)
end

return MansionCountdownUI
