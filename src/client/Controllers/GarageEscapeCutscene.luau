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

local CueController = require(script.Parent:WaitForChild("CueController"))

local GarageEscapeCutscene = {
	Priority = 45,
}

local CHAPTER_ID = ChapterConfig.Chapters.Mansion
local GUI_NAME = "GarageEscapeCutsceneGui"
local DEFAULT_DURATION_SECONDS = 3.6
local RESTORE_BLEND_SECONDS = 0.28
local DOORWAY_CLEAR_Z_OFFSET = -24

local initialized = false
local started = false
local cutsceneActive = false
local cutsceneToken = 0

local screenGui: ScreenGui? = nil
local comicLabel: TextLabel? = nil
local comicStroke: UIStroke? = nil
local comicScale: UIScale? = nil

local eventConnection: RBXScriptConnection? = nil
local renderConnection: RBXScriptConnection? = nil
local characterAddedConnection: RBXScriptConnection? = nil
local characterRemovingConnection: RBXScriptConnection? = nil
local activeTweens: { Tween } = {}

local cachedCar: Model? = nil
local startCarPivot: CFrame? = nil
local cutsceneStartTime = 0
local cutsceneDuration = DEFAULT_DURATION_SECONDS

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

local function disconnectRender()
	if renderConnection ~= nil then
		renderConnection:Disconnect()
		renderConnection = nil
	end
end

local function hideComicPulseImmediate()
	cancelTweens()
	if comicLabel ~= nil then
		comicLabel.Visible = false
		comicLabel.TextTransparency = 1
	end
	if comicStroke ~= nil then
		comicStroke.Transparency = 1
	end
	if comicScale ~= nil then
		comicScale.Scale = 1
	end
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

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 45
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local label = Instance.new("TextLabel")
	label.Name = "ComicPulseLabel"
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.22)
	label.Size = UDim2.fromScale(0.58, 0.14)
	label.BackgroundTransparency = 1
	label.Text = "HONK! SCREEECH!"
	label.TextColor3 = Color3.fromRGB(254, 240, 138)
	label.TextTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Rotation = -5
	label.Active = false
	label.Visible = false
	label.ZIndex = 10

	local textConstraint = Instance.new("UITextSizeConstraint")
	textConstraint.MinTextSize = 22
	textConstraint.MaxTextSize = 68
	textConstraint.Parent = label

	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(20, 24, 34)
	stroke.Thickness = 4
	stroke.Transparency = 1
	stroke.Parent = label

	local scale = Instance.new("UIScale")
	scale.Scale = 1
	scale.Parent = label

	label.Parent = gui
	gui.Parent = playerGui

	screenGui = gui
	comicLabel = label
	comicStroke = stroke
	comicScale = scale
end

local function playComicPulse(myToken: number)
	if comicLabel == nil then
		ensureOverlayGui()
	end
	local label = comicLabel
	if label == nil then
		return
	end

	cancelTweens()
	label.Text = "HONK! SCREEECH!"
	label.TextTransparency = 0
	label.Visible = true
	if comicStroke ~= nil then
		comicStroke.Transparency = 0
	end
	if comicScale ~= nil then
		comicScale.Scale = 0.55
		trackTween(
			TweenService:Create(
				comicScale,
				TweenInfo.new(0.24, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
				{ Scale = 1.08 }
			)
		):Play()
	end

	task.delay(1.1, function()
		if cutsceneToken ~= myToken or comicLabel == nil then
			return
		end
		local outInfo = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		local fade = trackTween(TweenService:Create(comicLabel, outInfo, { TextTransparency = 1 }))
		if comicStroke ~= nil then
			trackTween(TweenService:Create(comicStroke, outInfo, { Transparency = 1 })):Play()
		end
		if comicScale ~= nil then
			trackTween(TweenService:Create(comicScale, outInfo, { Scale = 1.28 })):Play()
		end
		fade.Completed:Connect(function()
			if cutsceneToken ~= myToken then
				return
			end
			hideComicPulseImmediate()
		end)
		fade:Play()
	end)
end

local function resolveGetawayCar(): Model?
	if cachedCar ~= nil and cachedCar.Parent ~= nil then
		return cachedCar
	end

	for _, instance in CollectionService:GetTagged(Tags.Names.MansionGetawayCar) do
		if instance:IsA("Model") then
			local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
			if chapterAttr == nil or chapterAttr == CHAPTER_ID then
				cachedCar = instance
				return instance
			end
		end
	end

	local mansionFolder = Workspace:FindFirstChild("MansionPrototype")
	if mansionFolder ~= nil then
		local found = mansionFolder:FindFirstChild("GetawayCar", true)
		if found ~= nil and found:IsA("Model") then
			cachedCar = found
			return found
		end
	end

	return nil
end

local function restoreCameraImmediate(characterOverride: Model?)
	cutsceneToken += 1
	cutsceneActive = false
	disconnectRender()
	hideComicPulseImmediate()

	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end

	local localPlayer = Players.LocalPlayer
	local character = characterOverride
		or (if localPlayer ~= nil then localPlayer.Character else nil)
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil

	camera.CameraType = Enum.CameraType.Custom
	if humanoid ~= nil then
		camera.CameraSubject = humanoid
	end
end

local function restoreCameraSmooth()
	if not cutsceneActive then
		restoreCameraImmediate(nil)
		return
	end

	cutsceneToken += 1
	local myToken = cutsceneToken
	cutsceneActive = false
	disconnectRender()
	hideComicPulseImmediate()

	local camera = Workspace.CurrentCamera
	local localPlayer = Players.LocalPlayer
	local character = if localPlayer ~= nil then localPlayer.Character else nil
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	local rootPart = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil

	if camera == nil or rootPart == nil or not rootPart:IsA("BasePart") then
		restoreCameraImmediate(character)
		return
	end

	local targetFocus = rootPart.Position + Vector3.new(0, 2.2, 0)
	local targetCFrame = CFrame.lookAt(targetFocus + Vector3.new(0, 5.5, 13), targetFocus)
	local startCFrame = camera.CFrame
	local elapsed = 0

	renderConnection = RunService.RenderStepped:Connect(function(dt: number)
		if cutsceneToken ~= myToken then
			disconnectRender()
			return
		end
		local activeCamera = Workspace.CurrentCamera
		if activeCamera == nil then
			restoreCameraImmediate(nil)
			return
		end

		elapsed += dt
		local alpha = math.clamp(elapsed / RESTORE_BLEND_SECONDS, 0, 1)
		local eased = 1 - (1 - alpha) * (1 - alpha)
		activeCamera.CFrame = startCFrame:Lerp(targetCFrame, eased)

		if alpha >= 1 then
			disconnectRender()
			activeCamera.CameraType = Enum.CameraType.Custom
			local activePlayer = Players.LocalPlayer
			local activeChar = if activePlayer ~= nil then activePlayer.Character else nil
			local activeHum = if activeChar ~= nil
				then activeChar:FindFirstChildOfClass("Humanoid")
				else nil
			if activeHum ~= nil then
				activeCamera.CameraSubject = activeHum
			elseif humanoid ~= nil and humanoid.Parent ~= nil then
				activeCamera.CameraSubject = humanoid
			end
		end
	end)
end

local function computeChaseCFrame(carPivot: CFrame, basePivot: CFrame, elapsed: number): CFrame
	local carPos = carPivot.Position
	local traveled = math.max(0, basePivot.Position.Z - carPos.Z)

	-- Keep lateral offset narrow enough to pass cleanly inside the 18-stud garage doorway
	-- before sweeping out to a punchy low-angle exterior side-chase view.
	local outsideBlend = math.clamp((traveled - math.abs(DOORWAY_CLEAR_Z_OFFSET) + 8) / 22, 0, 1)
	local camOffsetX = -6.0 - outsideBlend * 4.5
	local camOffsetY = 4.2 + outsideBlend * 1.1
	local camOffsetZ = 15.0 + outsideBlend * 2.5

	-- Playful engine-rev micro-shake during the first 0.75s, then subtle peel-out rumble.
	local shakeAmp = if elapsed < 0.75
		then 0.14
		elseif elapsed < 1.35 then 0.08 * (1 - (elapsed - 0.75) / 0.6)
		else 0
	local shake = if shakeAmp > 0
		then Vector3.new(
			math.sin(elapsed * 42) * shakeAmp,
			math.cos(elapsed * 37) * shakeAmp * 0.7,
			0
		)
		else Vector3.zero

	local camPos = carPos + Vector3.new(camOffsetX, camOffsetY, camOffsetZ) + shake
	local lookTarget = carPos + Vector3.new(0, 2.8, -8.5)
	return CFrame.lookAt(camPos, lookTarget)
end

local function startCutscene(payload: { [string]: any })
	cutsceneToken += 1
	local myToken = cutsceneToken
	disconnectRender()
	hideComicPulseImmediate()

	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end

	cutsceneActive = true
	cutsceneStartTime = os.clock()
	cutsceneDuration = if type(payload.duration) == "number" and payload.duration > 0
		then payload.duration
		else DEFAULT_DURATION_SECONDS

	cachedCar = resolveGetawayCar()
	if typeof(payload.carPivot) == "CFrame" then
		startCarPivot = payload.carPivot
	elseif cachedCar ~= nil then
		startCarPivot = cachedCar:GetPivot()
	else
		startCarPivot = nil
	end

	CueController.PlayCue("GarageEscape")
	task.delay(0.28, function()
		if cutsceneToken ~= myToken or not cutsceneActive then
			return
		end
		CueController.ShowVisualPulse("HONK! SCREEECH!", "★", Color3.fromRGB(250, 204, 21), 1.8)
		playComicPulse(myToken)
	end)

	camera.CameraType = Enum.CameraType.Scriptable

	if startCarPivot ~= nil then
		camera.CFrame = computeChaseCFrame(startCarPivot, startCarPivot, 0)
	end

	renderConnection = RunService.RenderStepped:Connect(function(dt: number)
		if cutsceneToken ~= myToken or not cutsceneActive then
			disconnectRender()
			return
		end

		local activeCamera = Workspace.CurrentCamera
		if activeCamera == nil then
			return
		end

		local car = resolveGetawayCar()
		local carPivot = if car ~= nil then car:GetPivot() else startCarPivot
		if carPivot == nil then
			return
		end
		local basePivot = startCarPivot or carPivot
		local elapsed = math.min(os.clock() - cutsceneStartTime, cutsceneDuration + 2)

		local desired = computeChaseCFrame(carPivot, basePivot, elapsed)
		local smoothAlpha = 1 - math.exp(-dt * 12)
		activeCamera.CFrame = activeCamera.CFrame:Lerp(desired, smoothAlpha)
	end)
end

local function onGarageEscapeEvent(payload: any)
	if type(payload) ~= "table" then
		return
	end

	local stage = payload.stage
	if stage == "Start" then
		startCutscene(payload)
	elseif stage == "Complete" then
		restoreCameraSmooth()
	elseif stage == "Reset" then
		restoreCameraImmediate(nil)
	end
end

local function bindCharacterLifecycle(localPlayer: Player)
	if characterAddedConnection ~= nil then
		characterAddedConnection:Disconnect()
		characterAddedConnection = nil
	end
	if characterRemovingConnection ~= nil then
		characterRemovingConnection:Disconnect()
		characterRemovingConnection = nil
	end

	characterAddedConnection = localPlayer.CharacterAdded:Connect(function(character: Model)
		if cutsceneActive or renderConnection ~= nil then
			restoreCameraImmediate(character)
		end
	end)
	characterRemovingConnection = localPlayer.CharacterRemoving:Connect(function(_character: Model)
		if cutsceneActive or renderConnection ~= nil then
			restoreCameraImmediate(nil)
		end
	end)
end

function GarageEscapeCutscene.Init()
	if initialized then
		return
	end
	initialized = true
	ensureOverlayGui()
end

function GarageEscapeCutscene.Start()
	if not initialized then
		GarageEscapeCutscene.Init()
	end
	if started then
		return
	end
	started = true

	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil then
		bindCharacterLifecycle(localPlayer)
	end

	local remote = Remotes.GetEvent(Remotes.Names.GarageEscapeEvent)
	eventConnection = remote.OnClientEvent:Connect(onGarageEscapeEvent)
end

function GarageEscapeCutscene.Destroy()
	restoreCameraImmediate(nil)
	if eventConnection ~= nil then
		eventConnection:Disconnect()
		eventConnection = nil
	end
	if characterAddedConnection ~= nil then
		characterAddedConnection:Disconnect()
		characterAddedConnection = nil
	end
	if characterRemovingConnection ~= nil then
		characterRemovingConnection:Disconnect()
		characterRemovingConnection = nil
	end
	if screenGui ~= nil then
		screenGui:Destroy()
		screenGui = nil
	end
	comicLabel = nil
	comicStroke = nil
	comicScale = nil
	cachedCar = nil
	startCarPivot = nil
	started = false
end

return GarageEscapeCutscene
