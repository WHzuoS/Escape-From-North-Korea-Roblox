--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

local CollapsingHallwayService = require(script.Parent:WaitForChild("CollapsingHallwayService"))

type ExitEntry = {
	instance: Instance,
	prompt: ProximityPrompt,
	promptConnection: RBXScriptConnection,
	touchConnection: RBXScriptConnection?,
}

type DoorState = {
	part: BasePart,
	closedCFrame: CFrame,
	closedTransparency: number,
	closedCanCollide: boolean,
	activeTween: Tween?,
}

type SeatedEntry = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	rootPart: BasePart,
	seatAnchor: BasePart,
	relativeOffset: CFrame,
	seatIndex: number,
	originalAnchored: boolean,
	originalSit: boolean,
	originalAutoRotate: boolean,
	originalPlatformStand: boolean,
	weld: WeldConstraint?,
}

local CHAPTER_ID = ChapterConfig.Chapters.Mansion
local KEYCARD_FLAG_ID = ChapterConfig.Flags.MansionKeycardStolen
local GARAGE_GATE_ID = ChapterConfig.Gates.MansionGarageDoor
local ESCAPE_OBJECTIVE_ID = "EscapeComplete"

local PROMPT_NAME = "MansionGarageExitPrompt"
local PROMPT_MAX_DISTANCE = 14
local HINT_DEBOUNCE_SECONDS = 2.5

local DOOR_OPEN_SECONDS = 0.45
local DOOR_OPEN_LIFT_RATIO = 0.95

local ESCAPE_DURATION_SECONDS = 3.6
local REV_PHASE_SECONDS = 0.7
local DRIVE_DURATION_SECONDS = 2.6
local DRIVE_DISTANCE_STUDS = 80
local SEAT_ROOT_HEIGHT_OFFSET = 1.05

local GarageEscapeService = {
	Priority = 40,
}

local initialized = false
local started = false
local escaping = false
local escapeToken = 0

local exitEntries: { [Instance]: ExitEntry } = {}
local doorStates: { [BasePart]: DoorState } = {}
local seatedEntries: { [number]: SeatedEntry } = {}
local lastHintTimeByUserId: { [number]: number } = {}

local exitAddedConnection: RBXScriptConnection? = nil
local exitRemovedConnection: RBXScriptConnection? = nil
local doorAddedConnection: RBXScriptConnection? = nil
local doorRemovedConnection: RBXScriptConnection? = nil
local runResetConnection: RunStateService.Connection? = nil
local playerRemovingConnection: RBXScriptConnection? = nil

local function matchesMansionChapter(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_ID
end

local function isMansionActivePhase(): boolean
	return RunStateService.GetChapterId() == CHAPTER_ID and RunStateService.GetPhase() == "Active"
end

local function getPromptParent(instance: Instance): Instance?
	if instance:IsA("BasePart") or instance:IsA("Attachment") then
		return instance
	end
	if instance:IsA("Model") then
		if instance.PrimaryPart ~= nil then
			return instance.PrimaryPart
		end
		return instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function getPlayerFromHit(hit: BasePart): Player?
	local model = hit:FindFirstAncestorOfClass("Model")
	if model == nil then
		return nil
	end
	return Players:GetPlayerFromCharacter(model)
end

local function getGetawayCar(): Model?
	for _, instance in CollectionService:GetTagged(Tags.Names.MansionGetawayCar) do
		if instance:IsA("Model") and matchesMansionChapter(instance) then
			return instance
		end
	end
	return nil
end

local function collectSeatAnchors(car: Model): { BasePart }
	local anchors: { BasePart } = {}
	for i = 1, ChapterConfig.MaxPartySize do
		local found = car:FindFirstChild(`SeatAnchor{i}`, true)
		if found ~= nil and found:IsA("BasePart") then
			table.insert(anchors, found)
		end
	end
	return anchors
end

local function setAllPromptsEnabled(enabled: boolean)
	for _, entry in exitEntries do
		if entry.prompt.Parent ~= nil then
			entry.prompt.Enabled = enabled
		end
	end
end

local function cancelDoorTween(state: DoorState)
	if state.activeTween ~= nil then
		pcall(function()
			state.activeTween:Cancel()
		end)
		state.activeTween = nil
	end
end

local function registerDoor(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	if not matchesMansionChapter(instance) then
		return
	end
	if doorStates[instance] ~= nil then
		return
	end

	local closedCFrameAttr = instance:GetAttribute("ClosedCFrame")
	local closedTransparencyAttr = instance:GetAttribute("ClosedTransparency")
	local closedCFrame = if typeof(closedCFrameAttr) == "CFrame"
		then closedCFrameAttr
		else instance.CFrame
	local closedTransparency = if type(closedTransparencyAttr) == "number"
		then closedTransparencyAttr
		else instance.Transparency

	doorStates[instance] = {
		part = instance,
		closedCFrame = closedCFrame,
		closedTransparency = closedTransparency,
		closedCanCollide = true,
		activeTween = nil,
	}
end

local function unregisterDoor(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local state = doorStates[instance]
	if state == nil then
		return
	end
	cancelDoorTween(state)
	doorStates[instance] = nil
end

local function openGarageDoors()
	for part, state in doorStates do
		if part.Parent == nil then
			continue
		end
		cancelDoorTween(state)
		part.CanCollide = false
		local liftDistance = math.max(part.Size.Y * DOOR_OPEN_LIFT_RATIO, 10)
		local targetCFrame = state.closedCFrame + Vector3.new(0, liftDistance, 0)
		local tween = TweenService:Create(
			part,
			TweenInfo.new(DOOR_OPEN_SECONDS, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
			{ CFrame = targetCFrame }
		)
		state.activeTween = tween
		tween:Play()
	end
end

local function resetGarageDoors()
	for part, state in doorStates do
		cancelDoorTween(state)
		if part.Parent == nil then
			continue
		end
		part.CFrame = state.closedCFrame
		part.Transparency = state.closedTransparency
		part.CanCollide = state.closedCanCollide
		part.Anchored = true
	end
end

local function resetGetawayCar()
	local car = getGetawayCar()
	if car == nil or car.Parent == nil then
		return
	end
	local initialCFrame = car:GetAttribute("InitialCFrame")
	if typeof(initialCFrame) == "CFrame" then
		car:PivotTo(initialCFrame)
	end
end

local function releaseSeatedPlayer(entry: SeatedEntry, finalCarPivot: CFrame?)
	if entry.weld ~= nil then
		if entry.weld.Parent ~= nil then
			entry.weld:Destroy()
		end
		entry.weld = nil
	end

	local character = entry.character
	local rootPart = entry.rootPart
	local humanoid = entry.humanoid

	if character.Parent == nil or rootPart.Parent == nil then
		return
	end
	if entry.player.Character ~= character then
		return
	end

	if humanoid.Parent ~= nil then
		humanoid.Sit = entry.originalSit
		humanoid.AutoRotate = entry.originalAutoRotate
		humanoid.PlatformStand = entry.originalPlatformStand
	end

	if finalCarPivot ~= nil then
		-- Place each participant cleanly on the driveway beside/behind the parked car
		-- so they never pop into the solid car body after releasing the anchor.
		local sideSign = if entry.seatIndex % 2 == 1 then -1 else 1
		local rowOffset = math.floor((entry.seatIndex - 1) / 2) * 3.5
		local exitPos = (finalCarPivot * CFrame.new(sideSign * 6.8, 0, rowOffset - 2.0)).Position
		local groundCFrame = CFrame.lookAt(
			Vector3.new(exitPos.X, 3.2, exitPos.Z),
			Vector3.new(exitPos.X, 3.2, exitPos.Z - 10)
		)
		rootPart.CFrame = groundCFrame
	end

	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
	rootPart.Anchored = entry.originalAnchored
end

local function releaseAllSeatedPlayers(finalCarPivot: CFrame?)
	for userId, entry in seatedEntries do
		seatedEntries[userId] = nil
		releaseSeatedPlayer(entry, finalCarPivot)
	end
end

local function seatActiveParticipants(car: Model, initialCarPivot: CFrame)
	local seatAnchors = collectSeatAnchors(car)
	if #seatAnchors == 0 then
		return
	end

	local activePlayers = RunStateService.GetActivePlayers()
	for index, player in activePlayers do
		if RunStateService.IsSpectator(player.UserId) then
			continue
		end

		local character = player.Character
		if character == nil then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local root = character:FindFirstChild("HumanoidRootPart")
		if humanoid == nil or root == nil or not root:IsA("BasePart") then
			continue
		end
		if humanoid.Health <= 0 then
			continue
		end

		local seatIndex = ((index - 1) % #seatAnchors) + 1
		local seatAnchor = seatAnchors[seatIndex]
		local seatTargetCFrame = seatAnchor.CFrame * CFrame.new(0, SEAT_ROOT_HEIGHT_OFFSET, 0)
		local relativeOffset = initialCarPivot:ToObjectSpace(seatTargetCFrame)

		local entry: SeatedEntry = {
			player = player,
			character = character,
			humanoid = humanoid,
			rootPart = root,
			seatAnchor = seatAnchor,
			relativeOffset = relativeOffset,
			seatIndex = seatIndex,
			originalAnchored = root.Anchored,
			originalSit = humanoid.Sit,
			originalAutoRotate = humanoid.AutoRotate,
			originalPlatformStand = humanoid.PlatformStand,
			weld = nil,
		}

		-- Anchor the root part and drive it synchronously with the car pivot each frame
		-- so up to 5 participants stay locked in place with zero physics jitter or flinging.
		humanoid.AutoRotate = false
		humanoid.PlatformStand = false
		humanoid.Sit = true
		root.Anchored = true
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
		root.CFrame = seatTargetCFrame

		seatedEntries[player.UserId] = entry
	end
end

local function moveCarAndCrew(nextCarPivot: CFrame, car: Model?)
	if car ~= nil and car.Parent ~= nil then
		car:PivotTo(nextCarPivot)
	end
	for _, entry in seatedEntries do
		if
			entry.player.Character == entry.character
			and entry.character.Parent ~= nil
			and entry.rootPart.Parent ~= nil
		then
			entry.rootPart.CFrame = nextCarPivot * entry.relativeOffset
			entry.rootPart.AssemblyLinearVelocity = Vector3.zero
			entry.rootPart.AssemblyAngularVelocity = Vector3.zero
		end
	end
end

local function sendNeedKeycardHint(player: Player)
	local now = os.clock()
	local lastTime = lastHintTimeByUserId[player.UserId]
	if lastTime ~= nil and (now - lastTime) < HINT_DEBOUNCE_SECONDS then
		return
	end
	lastHintTimeByUserId[player.UserId] = now

	local payload: Types.CuePayload = {
		id = "Hint",
		speaker = Strings.Characters.System,
		title = "LOCKED",
		message = Strings.Hints.NeedKeycard,
		icon = "keycard",
		shape = "square",
		colorHex = "#F59E0B",
		duration = 2.4,
	}
	RunStateService.SendNarrativeCue(payload, player)
end

local function broadcastEscapeEvent(payload: { [string]: any })
	Remotes.GetEvent(Remotes.Names.GarageEscapeEvent):FireAllClients(payload)
end

local function runEscapeSequence(triggerPlayer: Player)
	escaping = true
	escapeToken += 1
	local myToken = escapeToken

	-- 1. Immediately halt collapse countdown so players can never die during victory.
	CollapsingHallwayService.StopCountdown()

	-- 2. Disable garage exit prompts so sequence cannot re-trigger.
	setAllPromptsEnabled(false)

	-- 3. Send getaway narrative cue.
	RunStateService.SendNarrativeCue({
		id = "GarageEscape",
		speaker = Strings.Characters.System,
		title = "GETAWAY!",
		message = Strings.Narrative.GarageEscape,
		icon = "star",
		shape = "star",
		colorHex = "#34D399",
		duration = 3.2,
	})

	-- 4. Unlock garage door in authoritative run state.
	RunStateService.UnlockGate(GARAGE_GATE_ID, triggerPlayer.UserId)

	-- 5. Resolve getaway car and seat active participants onto SeatAnchor1..5.
	local car = getGetawayCar()
	local initialCarPivot = if car ~= nil
		then (if typeof(car:GetAttribute("InitialCFrame")) == "CFrame"
			then car:GetAttribute("InitialCFrame") :: CFrame
			else car:GetPivot())
		else CFrame.new()

	if car ~= nil then
		car:PivotTo(initialCarPivot)
		seatActiveParticipants(car, initialCarPivot)
	end

	-- 6. Broadcast start event so client cutscene tracks the car immediately.
	broadcastEscapeEvent({
		stage = "Start",
		carPivot = initialCarPivot,
		duration = ESCAPE_DURATION_SECONDS,
	})

	-- 7. Burst garage door open, rev car playfully, then drive down exterior driveway.
	openGarageDoors()

	task.spawn(function()
		local revElapsed = 0
		while revElapsed < REV_PHASE_SECONDS do
			if escapeToken ~= myToken then
				return
			end
			local dt = RunService.Heartbeat:Wait()
			revElapsed += dt
			local t = math.clamp(revElapsed / REV_PHASE_SECONDS, 0, 1)
			local bounceY = math.abs(math.sin(t * math.pi * 6)) * 0.22 * (1 - t * 0.25)
			local pitch = math.rad(math.sin(t * math.pi * 6) * 2.2)
			local jitterZ = math.sin(t * math.pi * 10) * 0.14
			local revPivot = initialCarPivot
				* CFrame.new(0, bounceY, jitterZ)
				* CFrame.Angles(pitch, 0, 0)
			moveCarAndCrew(revPivot, car)
		end

		if escapeToken ~= myToken then
			return
		end

		-- Drive smoothly 80 studs along -Z down the exterior driveway runway (~2.6s).
		local driveElapsed = 0
		while driveElapsed < DRIVE_DURATION_SECONDS do
			if escapeToken ~= myToken then
				return
			end
			local dt = RunService.Heartbeat:Wait()
			driveElapsed += dt
			local alpha = math.clamp(driveElapsed / DRIVE_DURATION_SECONDS, 0, 1)
			-- Punchy peel-out acceleration curve.
			local eased = alpha * alpha * (1.85 - 0.85 * alpha)
			local zOffset = -DRIVE_DISTANCE_STUDS * eased
			local bounceY = math.sin(alpha * math.pi * 8) * 0.08 * (1 - alpha)
			local launchPitch = math.rad(2.8 * (1 - alpha) * math.sin(alpha * math.pi))
			local drivePivot = (initialCarPivot + Vector3.new(0, bounceY, zOffset))
				* CFrame.Angles(launchPitch, 0, 0)
			moveCarAndCrew(drivePivot, car)
		end

		if escapeToken ~= myToken then
			return
		end

		local finalCarPivot = initialCarPivot + Vector3.new(0, 0, -DRIVE_DISTANCE_STUDS)
		moveCarAndCrew(finalCarPivot, car)

		-- Brief celebratory settle beat so total escape sequence matches ~3.6s.
		local settleSeconds =
			math.max(0, ESCAPE_DURATION_SECONDS - REV_PHASE_SECONDS - DRIVE_DURATION_SECONDS)
		local settleElapsed = 0
		while settleElapsed < settleSeconds do
			if escapeToken ~= myToken then
				return
			end
			settleElapsed += RunService.Heartbeat:Wait()
		end

		if escapeToken ~= myToken then
			return
		end

		-- 8. Complete escape: notify clients, release anchors safely, update objective & finish chapter.
		broadcastEscapeEvent({
			stage = "Complete",
		})
		releaseAllSeatedPlayers(finalCarPivot)
		RunStateService.SetObjective(ESCAPE_OBJECTIVE_ID)
		RunStateService.CompleteChapter()
	end)
end

local function handleExitAttempt(player: Player)
	if not isMansionActivePhase() then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end
	if escaping then
		return
	end

	if not RunStateService.GetPartyFlag(KEYCARD_FLAG_ID) then
		sendNeedKeycardHint(player)
		return
	end

	runEscapeSequence(player)
end

local function registerExit(instance: Instance)
	if exitEntries[instance] ~= nil then
		return
	end
	if not matchesMansionChapter(instance) then
		return
	end

	local promptParent = getPromptParent(instance)
	if promptParent == nil then
		return
	end

	local existingPrompt = promptParent:FindFirstChild(PROMPT_NAME)
	local prompt: ProximityPrompt
	if existingPrompt ~= nil and existingPrompt:IsA("ProximityPrompt") then
		prompt = existingPrompt
	else
		local created = Instance.new("ProximityPrompt")
		created.Name = PROMPT_NAME
		created.Parent = promptParent
		prompt = created
	end

	prompt.ActionText = Strings.Prompts.MansionGarageExit.actionText
	prompt.ObjectText = Strings.Prompts.MansionGarageExit.objectText
	prompt.MaxActivationDistance = PROMPT_MAX_DISTANCE
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Enabled = not escaping

	local promptConnection = prompt.Triggered:Connect(function(player: Player)
		handleExitAttempt(player)
	end)

	local touchConnection: RBXScriptConnection? = nil
	if instance:IsA("BasePart") then
		touchConnection = instance.Touched:Connect(function(hit: BasePart)
			local player = getPlayerFromHit(hit)
			if player ~= nil then
				handleExitAttempt(player)
			end
		end)
	end

	exitEntries[instance] = {
		instance = instance,
		prompt = prompt,
		promptConnection = promptConnection,
		touchConnection = touchConnection,
	}
end

local function unregisterExit(instance: Instance)
	local entry = exitEntries[instance]
	if entry == nil then
		return
	end
	entry.promptConnection:Disconnect()
	if entry.touchConnection ~= nil then
		entry.touchConnection:Disconnect()
	end
	if entry.prompt.Parent ~= nil then
		entry.prompt:Destroy()
	end
	exitEntries[instance] = nil
end

local function handleRunReset(_runId: number, _chapterId: Types.ChapterId)
	escapeToken += 1
	releaseAllSeatedPlayers(nil)
	resetGarageDoors()
	resetGetawayCar()
	table.clear(lastHintTimeByUserId)
	escaping = false
	setAllPromptsEnabled(true)
	broadcastEscapeEvent({
		stage = "Reset",
	})
end

function GarageEscapeService.Init()
	if initialized then
		return
	end
	initialized = true
end

function GarageEscapeService.Start()
	if not initialized then
		GarageEscapeService.Init()
	end
	if started then
		return
	end
	started = true

	for _, instance in CollectionService:GetTagged(Tags.Names.MansionGarageDoor) do
		registerDoor(instance)
	end
	for _, instance in CollectionService:GetTagged(Tags.Names.MansionGarageExit) do
		registerExit(instance)
	end

	if doorAddedConnection == nil then
		doorAddedConnection = CollectionService:GetInstanceAddedSignal(Tags.Names.MansionGarageDoor)
			:Connect(registerDoor)
	end
	if doorRemovedConnection == nil then
		doorRemovedConnection = CollectionService
			:GetInstanceRemovedSignal(Tags.Names.MansionGarageDoor)
			:Connect(unregisterDoor)
	end
	if exitAddedConnection == nil then
		exitAddedConnection = CollectionService:GetInstanceAddedSignal(Tags.Names.MansionGarageExit)
			:Connect(registerExit)
	end
	if exitRemovedConnection == nil then
		exitRemovedConnection = CollectionService
			:GetInstanceRemovedSignal(Tags.Names.MansionGarageExit)
			:Connect(unregisterExit)
	end
	if runResetConnection == nil then
		runResetConnection = RunStateService.OnRunReset:Connect(handleRunReset)
	end
	if playerRemovingConnection == nil then
		playerRemovingConnection = Players.PlayerRemoving:Connect(function(player: Player)
			local entry = seatedEntries[player.UserId]
			if entry ~= nil then
				seatedEntries[player.UserId] = nil
				releaseSeatedPlayer(entry, nil)
			end
			lastHintTimeByUserId[player.UserId] = nil
		end)
	end
end

function GarageEscapeService.IsEscaping(): boolean
	return escaping
end

return GarageEscapeService
