--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local CueController = require(script.Parent:WaitForChild("CueController"))

local RatBossVisualsController = {
	Priority = 45,
}

local ENCOUNTER_ID = "RatBoss"
local GUI_NAME = "RatBossStatusGui"
local SHAKE_MAX_DISTANCE = 68
local STATUS_MAX_DISTANCE = 72
local LUNGE_SHAKE_INTENSITY = 0.42
local LUNGE_SHAKE_DURATION = 0.28
local STUN_SHAKE_INTENSITY = 0.65
local STUN_SHAKE_DURATION = 0.36
local FLASH_FADE_DURATION = 0.45

local COLOR_CHARGE = Color3.fromRGB(248, 113, 113)
local COLOR_RECOVERY = Color3.fromRGB(250, 204, 21)
local COLOR_STUNNED = Color3.fromRGB(52, 211, 153)
local COLOR_DEFEATED = Color3.fromRGB(96, 165, 250)
local COLOR_BG = Color3.fromRGB(16, 20, 28)
local COLOR_PIP_EMPTY = Color3.fromRGB(52, 58, 68)

local initialized = false
local started = false

local remoteConn: RBXScriptConnection? = nil
local renderConn: RBXScriptConnection? = nil

local statusGui: ScreenGui? = nil
local bannerFrame: Frame? = nil
local bannerStroke: UIStroke? = nil
local bannerScale: UIScale? = nil
local bannerIcon: TextLabel? = nil
local bannerText: TextLabel? = nil
local pipFrames: { Frame } = {}
local flashOverlay: Frame? = nil

local currentState: Types.EncounterState = "Idle"
local currentHits = 0
local currentHitsRequired = ChapterConfig.RatHitsRequired
local lastStateChangeAt = 0

local shakeTimeRemaining = 0
local shakeDuration = 0.01
local shakeIntensity = 0
local activeAppliedOffset = Vector3.zero
local lastOffsetHumanoid: Humanoid? = nil
local activeTweens: { Tween } = {}
local victoryHideToken = 0
local bannerActive = false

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

local function clearCameraShakeOffset()
	if lastOffsetHumanoid ~= nil and lastOffsetHumanoid.Parent ~= nil then
		if activeAppliedOffset.Magnitude > 0 then
			lastOffsetHumanoid.CameraOffset = lastOffsetHumanoid.CameraOffset - activeAppliedOffset
		end
	end
	activeAppliedOffset = Vector3.zero
	lastOffsetHumanoid = nil
end

local function getArenaReferencePosition(): Vector3?
	for _, inst in CollectionService:GetTagged(Tags.Names.RatArena) do
		if inst:IsA("BasePart") then
			local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
			if chapterAttr == nil or chapterAttr == ChapterConfig.Chapters.Chapter1 then
				return inst.Position
			end
		end
	end
	local boss = Workspace:FindFirstChild("GiantRatBoss", true)
	if boss ~= nil and boss:IsA("Model") then
		return boss:GetPivot().Position
	end
	return nil
end

local function isLocalPlayerNearArena(maxDistance: number): boolean
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return false
	end
	local character = localPlayer.Character
	if character == nil then
		return false
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart == nil or not rootPart:IsA("BasePart") then
		return false
	end
	local arenaPos = getArenaReferencePosition()
	if arenaPos == nil then
		return false
	end
	local dx = rootPart.Position.X - arenaPos.X
	local dz = rootPart.Position.Z - arenaPos.Z
	return math.sqrt(dx * dx + dz * dz) <= maxDistance
end

local function triggerCameraShake(intensity: number, duration: number)
	if not isLocalPlayerNearArena(SHAKE_MAX_DISTANCE) then
		return
	end
	shakeIntensity = math.max(shakeIntensity, intensity)
	shakeDuration = math.max(duration, 0.05)
	shakeTimeRemaining = math.max(shakeTimeRemaining, duration)
end

local function triggerVictoryFlash()
	local overlay = flashOverlay
	if overlay == nil then
		return
	end
	if not isLocalPlayerNearArena(STATUS_MAX_DISTANCE) then
		return
	end
	overlay.BackgroundColor3 = Color3.fromRGB(250, 252, 240)
	overlay.BackgroundTransparency = 0.55
	overlay.Visible = true
	local tween = TweenService:Create(
		overlay,
		TweenInfo.new(FLASH_FADE_DURATION, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ BackgroundTransparency = 1 }
	)
	trackTween(tween)
	tween.Completed:Connect(function()
		if overlay.BackgroundTransparency >= 0.99 then
			overlay.Visible = false
		end
	end)
	tween:Play()
end

local function ensureStatusGui()
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 14
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local flash = Instance.new("Frame")
	flash.Name = "VictoryFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.Active = false
	flash.Visible = false
	flash.ZIndex = 1
	flash.Parent = gui

	local frame = Instance.new("Frame")
	frame.Name = "RatBossBanner"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.fromScale(0.5, 0.14)
	frame.Size = UDim2.fromScale(0.36, 0.068)
	frame.BackgroundColor3 = COLOR_BG
	frame.BackgroundTransparency = 0.1
	frame.BorderSizePixel = 0
	frame.Active = false
	frame.Visible = false
	frame.ZIndex = 5

	local constraint = Instance.new("UISizeConstraint")
	constraint.MinSize = Vector2.new(220, 38)
	constraint.MaxSize = Vector2.new(410, 56)
	constraint.Parent = frame

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.45, 0)
	corner.Parent = frame

	local stroke = Instance.new("UIStroke")
	stroke.Color = COLOR_CHARGE
	stroke.Thickness = 2.5
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = frame

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 12)
	padding.PaddingRight = UDim.new(0, 12)
	padding.PaddingTop = UDim.new(0, 5)
	padding.PaddingBottom = UDim.new(0, 5)
	padding.Parent = frame

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = frame

	local icon = Instance.new("TextLabel")
	icon.Name = "Icon"
	icon.LayoutOrder = 1
	icon.Size = UDim2.new(0, 24, 1, 0)
	icon.BackgroundTransparency = 1
	icon.Text = "▲"
	icon.TextColor3 = COLOR_CHARGE
	icon.Font = Enum.Font.GothamBlack
	icon.TextScaled = true
	icon.Active = false
	icon.ZIndex = 6
	icon.Parent = frame

	local text = Instance.new("TextLabel")
	text.Name = "Label"
	text.LayoutOrder = 2
	text.Size = UDim2.new(1, -96, 1, 0)
	text.BackgroundTransparency = 1
	text.Text = "CHARGE!"
	text.TextColor3 = Color3.fromRGB(255, 255, 255)
	text.Font = Enum.Font.GothamBlack
	text.TextScaled = true
	text.TextXAlignment = Enum.TextXAlignment.Center
	text.TextTruncate = Enum.TextTruncate.AtEnd
	text.Active = false
	text.ZIndex = 6

	local textSizeConstraint = Instance.new("UITextSizeConstraint")
	textSizeConstraint.MinTextSize = 11
	textSizeConstraint.MaxTextSize = 18
	textSizeConstraint.Parent = text
	text.Parent = frame

	local pipsContainer = Instance.new("Frame")
	pipsContainer.Name = "HitPips"
	pipsContainer.LayoutOrder = 3
	pipsContainer.Size = UDim2.fromOffset(56, 16)
	pipsContainer.BackgroundTransparency = 1
	pipsContainer.Active = false
	pipsContainer.ZIndex = 6
	pipsContainer.Parent = frame

	local pipsLayout = Instance.new("UIListLayout")
	pipsLayout.FillDirection = Enum.FillDirection.Horizontal
	pipsLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	pipsLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pipsLayout.Padding = UDim.new(0, 5)
	pipsLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pipsLayout.Parent = pipsContainer

	table.clear(pipFrames)
	for i = 1, 3 do
		local pip = Instance.new("Frame")
		pip.Name = `Pip_{i}`
		pip.LayoutOrder = i
		pip.Size = UDim2.fromOffset(14, 14)
		pip.BackgroundColor3 = COLOR_PIP_EMPTY
		pip.BorderSizePixel = 0
		pip.Active = false
		pip.ZIndex = 7

		local pipCorner = Instance.new("UICorner")
		pipCorner.CornerRadius = UDim.new(0.5, 0)
		pipCorner.Parent = pip

		local pipStroke = Instance.new("UIStroke")
		pipStroke.Color = Color3.fromRGB(255, 255, 255)
		pipStroke.Thickness = 1.5
		pipStroke.Transparency = 0.25
		pipStroke.Parent = pip

		pip.Parent = pipsContainer
		table.insert(pipFrames, pip)
	end

	frame.Parent = gui
	gui.Parent = playerGui

	statusGui = gui
	bannerFrame = frame
	bannerStroke = stroke
	bannerScale = scale
	bannerIcon = icon
	bannerText = text
	flashOverlay = flash
end

local function updateHitPips(hits: number, hitsReq: number, accent: Color3)
	for i, pip in pipFrames do
		if i <= hitsReq then
			pip.Visible = true
			if i <= hits then
				pip.BackgroundColor3 = accent
			else
				pip.BackgroundColor3 = COLOR_PIP_EMPTY
			end
		else
			pip.Visible = false
		end
	end
end

local function popBannerScale(startScale: number)
	local scale = bannerScale
	if scale == nil then
		return
	end
	scale.Scale = startScale
	trackTween(
		TweenService:Create(
			scale,
			TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ Scale = 1 }
		)
	):Play()
end

local function hideBanner()
	bannerActive = false
	if bannerFrame ~= nil then
		bannerFrame.Visible = false
	end
end

local function showBanner(
	label: string,
	icon: string,
	accent: Color3,
	hits: number,
	hitsReq: number
)
	bannerActive = true
	local frame = bannerFrame
	if frame == nil then
		return
	end
	if not isLocalPlayerNearArena(STATUS_MAX_DISTANCE) then
		frame.Visible = false
		return
	end

	if bannerStroke ~= nil then
		bannerStroke.Color = accent
	end
	if bannerIcon ~= nil then
		bannerIcon.Text = icon
		bannerIcon.TextColor3 = accent
	end
	if bannerText ~= nil then
		bannerText.Text = label
	end
	updateHitPips(hits, hitsReq, accent)
	frame.Visible = true
end

local function applyEncounterState(snapshot: Types.EncounterSnapshot?)
	victoryHideToken += 1
	cancelTweens()

	if snapshot == nil then
		currentState = "Idle"
		currentHits = 0
		currentHitsRequired = ChapterConfig.RatHitsRequired
		hideBanner()
		return
	end

	if snapshot.encounterId ~= ENCOUNTER_ID then
		return
	end

	local prevState = currentState
	local prevHits = currentHits
	currentState = snapshot.state
	currentHits = snapshot.hits
	currentHitsRequired = snapshot.hitsRequired
	lastStateChangeAt = os.clock()

	local stateChanged = prevState ~= currentState
	local hitsIncreased = currentHits > prevHits

	if currentState == "Idle" then
		hideBanner()
	elseif currentState == "TelegraphCharge" then
		showBanner("▲ CHARGE!", "▲", COLOR_CHARGE, currentHits, currentHitsRequired)
		if stateChanged then
			popBannerScale(1.18)
			CueController.PlayCue("RatCharge", {
				id = "RatCharge",
				title = "▲ CHARGE!",
				icon = "triangle",
				shape = "triangle",
				colorHex = "#F87171",
				duration = ChapterConfig.RatTelegraphSeconds,
			})
		end
	elseif currentState == "LungeCharge" then
		showBanner("DODGE CHARGE!", "▲", COLOR_CHARGE, currentHits, currentHitsRequired)
		if stateChanged then
			triggerCameraShake(LUNGE_SHAKE_INTENSITY, LUNGE_SHAKE_DURATION)
		end
	elseif currentState == "Recovery" then
		showBanner(
			"DIZZY — SQUEAK PLUSHIE!",
			"★",
			COLOR_RECOVERY,
			currentHits,
			currentHitsRequired
		)
		if stateChanged then
			popBannerScale(1.14)
			CueController.PlayCue("RatRecovery", {
				id = "RatRecovery",
				title = "DIZZY — SQUEAK PLUSHIE!",
				icon = "star",
				shape = "star",
				colorHex = "#FACC15",
				duration = 3.0,
			})
		end
	elseif currentState == "StunnedOnGrate" then
		local progressLabel = `HIT {currentHits}/{currentHitsRequired}!`
		showBanner(
			`RAT STUNNED — {progressLabel}`,
			"✦",
			COLOR_STUNNED,
			currentHits,
			currentHitsRequired
		)
		if stateChanged or hitsIncreased then
			popBannerScale(1.24)
			triggerCameraShake(STUN_SHAKE_INTENSITY, STUN_SHAKE_DURATION)
			CueController.PlayCue("RatHit", {
				id = "RatHit",
				title = `RAT HIT {currentHits}/{currentHitsRequired}!`,
				icon = "star",
				shape = "star",
				colorHex = "#34D399",
				duration = 1.8,
			})
		end
	elseif currentState == "Defeated" then
		showBanner(
			"RAT DEFEATED — EXIT OPEN!",
			"★",
			COLOR_DEFEATED,
			currentHitsRequired,
			currentHitsRequired
		)
		if stateChanged then
			popBannerScale(1.25)
			triggerVictoryFlash()
			CueController.PlayCue("GrateOpen", {
				id = "GrateOpen",
				title = "EXIT OPEN!",
				icon = "square",
				shape = "square",
				colorHex = "#60A5FA",
				duration = 2.4,
			})
		end
		local myToken = victoryHideToken
		task.delay(3.5, function()
			if victoryHideToken == myToken and currentState == "Defeated" then
				hideBanner()
			end
		end)
	end
end

local function onRenderStepped(dt: number)
	-- Keep camera micro-shake additive & clean without fighting Roblox camera scripts.
	clearCameraShakeOffset()
	if shakeTimeRemaining > 0 then
		shakeTimeRemaining = math.max(0, shakeTimeRemaining - dt)
		local falloff = shakeTimeRemaining / math.max(shakeDuration, 0.05)
		local amp = shakeIntensity * falloff
		if amp > 0.005 then
			local localPlayer = Players.LocalPlayer
			local character = if localPlayer ~= nil then localPlayer.Character else nil
			local humanoid = if character ~= nil
				then character:FindFirstChildOfClass("Humanoid")
				else nil
			if humanoid ~= nil and humanoid.Health > 0 then
				local offset = Vector3.new(
					(math.random() * 2 - 1) * amp,
					(math.random() * 2 - 1) * amp * 0.7,
					0
				)
				humanoid.CameraOffset = humanoid.CameraOffset + offset
				activeAppliedOffset = offset
				lastOffsetHumanoid = humanoid
			end
		else
			shakeIntensity = 0
		end
	else
		shakeIntensity = 0
	end

	-- Pulse border brightness for active high-priority boss states (readable in grayscale).
	if bannerFrame ~= nil and bannerActive then
		if not isLocalPlayerNearArena(STATUS_MAX_DISTANCE) then
			bannerFrame.Visible = false
		else
			bannerFrame.Visible = true
			if currentState == "TelegraphCharge" or currentState == "Recovery" then
				local elapsed = os.clock() - lastStateChangeAt
				local freq = if currentState == "TelegraphCharge" then 18 else 8
				local wave = 0.5 + 0.5 * math.sin(elapsed * freq)
				if bannerStroke ~= nil then
					bannerStroke.Thickness = 2.2 + wave * 2.0
				end
				if bannerScale ~= nil and elapsed > 0.24 then
					local amp = if currentState == "TelegraphCharge" then 0.06 else 0.04
					bannerScale.Scale = 1.0 + wave * amp
				end
			elseif bannerStroke ~= nil then
				bannerStroke.Thickness = 2.5
			end
		end
	end
end

local function isValidEncounterState(value: any): boolean
	return value == "Idle"
		or value == "TelegraphCharge"
		or value == "LungeCharge"
		or value == "Recovery"
		or value == "StunnedOnGrate"
		or value == "Defeated"
end

local function onEncounterStateChanged(payload: any)
	if payload == nil then
		applyEncounterState(nil)
		return
	end
	if type(payload) ~= "table" then
		return
	end
	if payload.encounterId ~= ENCOUNTER_ID then
		return
	end
	if not isValidEncounterState(payload.state) then
		return
	end

	local hits = if type(payload.hits) == "number" then payload.hits else 0
	local hitsReq = if type(payload.hitsRequired) == "number"
		then payload.hitsRequired
		else ChapterConfig.RatHitsRequired
	local ids: { number } = if type(payload.activePlayerIds) == "table"
		then payload.activePlayerIds
		else {}

	applyEncounterState({
		encounterId = ENCOUNTER_ID,
		state = payload.state :: Types.EncounterState,
		hits = hits,
		hitsRequired = hitsReq,
		activePlayerIds = ids,
	})
end

function RatBossVisualsController.Init()
	if initialized then
		return
	end
	initialized = true

	CueController.RegisterCue("RatRecovery", {
		soundId = "",
		volume = 0.35,
		icon = "★",
		shape = "star",
		label = "DIZZY — SQUEAK PLUSHIE!",
		color = COLOR_RECOVERY,
		duration = 2.6,
	})

	ensureStatusGui()
end

function RatBossVisualsController.Start()
	if not initialized then
		RatBossVisualsController.Init()
	end
	if started then
		return
	end
	started = true

	if statusGui == nil or statusGui.Parent == nil then
		ensureStatusGui()
	end

	if remoteConn == nil then
		remoteConn = Remotes.GetEvent(Remotes.Names.EncounterStateChanged).OnClientEvent
			:Connect(onEncounterStateChanged)
	end

	if renderConn == nil then
		renderConn = RunService.RenderStepped:Connect(onRenderStepped)
	end
end

return RatBossVisualsController
