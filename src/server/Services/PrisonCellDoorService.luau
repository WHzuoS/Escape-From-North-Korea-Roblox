--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PrisonCellDoorState = require(Shared:WaitForChild("PrisonCellDoorState"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

export type AccessValidator = (player: Player, doorModel: Model, doorId: string) -> boolean?

type DoorSounds = {
	lock: Sound?,
	unlock: Sound?,
	slide: Sound?,
	closeSlam: Sound?,
	lockedRattle: Sound?,
}

type DoorEntry = {
	model: Model,
	doorId: string,
	movingLeaf: Model,
	obstructionZone: BasePart?,
	interactionAnchor: BasePart,
	prompt: ProximityPrompt,
	promptConn: RBXScriptConnection,
	progressValue: NumberValue,
	progressConn: RBXScriptConnection,
	closedPivot: CFrame,
	deadbolt: BasePart?,
	deadboltLockedOffset: CFrame?,
	deadboltUnlockedOffset: CFrame?,
	deadboltProgress: NumberValue?,
	deadboltConn: RBXScriptConnection?,
	deadboltTween: Tween?,
	stateMachine: PrisonCellDoorState.DoorStateMachineImpl,
	overlapParams: OverlapParams,
	sounds: DoorSounds,
	activeTween: Tween?,
	tweenToken: number,
	autoCloseToken: number,
	lastObstructionTrigger: number,
}

local Attr = PrisonCellDoorState.Attributes
local Defaults = PrisonCellDoorState.Defaults
local States = PrisonCellDoorState.States

local PROMPT_NAME = "CellDoorPrompt"
local DEADBOLT_RETRACT_STUDS = 0.24
local DEADBOLT_TWEEN_SECONDS = 0.18
local SERVER_DISTANCE_TOLERANCE = 6.0
local OBSTRUCTION_RETRIGGER_COOLDOWN = 0.25

local PrisonCellDoorService = {
	Priority = 30,
}

local stateChangedEvent = Instance.new("BindableEvent")
stateChangedEvent.Name = "PrisonCellDoorStateChanged"
PrisonCellDoorService.OnDoorStateChanged = stateChangedEvent.Event

local started = false
local runtimeFolder: Folder? = nil
local entriesByModel: { [Model]: DoorEntry } = {}

local function ensureRuntimeFolder(): Folder
	if runtimeFolder ~= nil and runtimeFolder.Parent == ServerStorage then
		return runtimeFolder
	end
	local existing = ServerStorage:FindFirstChild("PrisonCellDoorRuntime")
	if existing ~= nil and existing:IsA("Folder") then
		runtimeFolder = existing
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "PrisonCellDoorRuntime"
	folder.Parent = ServerStorage
	runtimeFolder = folder
	return folder
end
local entriesById: { [string]: DoorEntry } = {}
local accessValidators: { AccessValidator } = {}
local globalConnections: { RBXScriptConnection } = {}
local obstructionConn: RBXScriptConnection? = nil

local function readStringAttr(inst: Instance, key: string, fallback: string): string
	local val = inst:GetAttribute(key)
	if type(val) == "string" then
		return val
	end
	return fallback
end

local function readNumberAttr(inst: Instance, key: string, fallback: number): number
	local val = inst:GetAttribute(key)
	if type(val) == "number" then
		return val
	end
	return fallback
end

local function readBoolAttr(inst: Instance, key: string, fallback: boolean): boolean
	local val = inst:GetAttribute(key)
	if type(val) == "boolean" then
		return val
	end
	return fallback
end

local function readDoorConfig(model: Model): PrisonCellDoorState.DoorConfig
	local doorId = readStringAttr(model, Attr.DoorId, "")
	if doorId == "" then
		doorId = model.Name
	end

	return {
		doorId = doorId,
		cellNumber = readStringAttr(model, Attr.CellNumber, Defaults.CellNumber),
		locked = readBoolAttr(model, Attr.Locked, Defaults.Locked),
		openDuration = readNumberAttr(model, Attr.OpenDuration, Defaults.OpenDuration),
		closeDuration = readNumberAttr(model, Attr.CloseDuration, Defaults.CloseDuration),
		slideDistance = readNumberAttr(model, Attr.SlideDistance, Defaults.SlideDistance),
		slideDirection = readNumberAttr(model, Attr.SlideDirection, Defaults.SlideDirection),
		debounceSeconds = readNumberAttr(model, Attr.DebounceSeconds, Defaults.DebounceSeconds),
		requiredFlag = readStringAttr(model, Attr.RequiredFlag, Defaults.RequiredFlag),
		requiredKeyAttribute = readStringAttr(
			model,
			Attr.RequiredKeyAttribute,
			Defaults.RequiredKeyAttribute
		),
		autoCloseDelay = readNumberAttr(model, Attr.AutoCloseDelay, Defaults.AutoCloseDelay),
		obstructionCheckEnabled = readBoolAttr(
			model,
			Attr.ObstructionCheckEnabled,
			Defaults.ObstructionCheckEnabled
		),
		promptDistance = readNumberAttr(model, Attr.PromptDistance, Defaults.PromptDistance),
		promptHoldDuration = readNumberAttr(
			model,
			Attr.PromptHoldDuration,
			Defaults.PromptHoldDuration
		),
		gateId = readStringAttr(model, Attr.GateId, Defaults.GateId),
		nextObjectiveId = readStringAttr(model, Attr.NextObjectiveId, Defaults.NextObjectiveId),
		lockedHint = readStringAttr(model, Attr.LockedHint, Defaults.LockedHint),
		soundLockId = readStringAttr(model, Attr.SoundLockId, Defaults.SoundLockId),
		soundUnlockId = readStringAttr(model, Attr.SoundUnlockId, Defaults.SoundUnlockId),
		soundSlideId = readStringAttr(model, Attr.SoundSlideId, Defaults.SoundSlideId),
		soundCloseSlamId = readStringAttr(model, Attr.SoundCloseSlamId, Defaults.SoundCloseSlamId),
		soundLockedRattleId = readStringAttr(
			model,
			Attr.SoundLockedRattleId,
			Defaults.SoundLockedRattleId
		),
		soundVolume = readNumberAttr(model, Attr.SoundVolume, Defaults.SoundVolume),
	}
end

local function createOrUpdateSound(
	parent: Instance,
	name: string,
	soundId: string,
	volume: number,
	looped: boolean
): Sound?
	if soundId == "" then
		return nil
	end
	local existing = parent:FindFirstChild(name)
	local sound: Sound
	if existing ~= nil and existing:IsA("Sound") then
		sound = existing
	else
		sound = Instance.new("Sound")
		sound.Name = name
		sound.Parent = parent
	end
	sound.SoundId = soundId
	sound.Volume = volume
	sound.Looped = looped
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 6
	sound.RollOffMaxDistance = 42
	return sound
end

local function playOneShot(sound: Sound?)
	if sound == nil or sound.SoundId == "" then
		return
	end
	sound.TimePosition = 0
	sound:Play()
end

local function startSlideSound(entry: DoorEntry)
	local slide = entry.sounds.slide
	if slide == nil or slide.SoundId == "" then
		return
	end
	if not slide.IsPlaying then
		slide.TimePosition = 0
		slide:Play()
	end
end

local function stopSlideSound(entry: DoorEntry)
	local slide = entry.sounds.slide
	if slide ~= nil and slide.IsPlaying then
		slide:Stop()
	end
end

local function applyDeadboltAlpha(entry: DoorEntry, alpha: number)
	if
		entry.deadbolt == nil
		or entry.deadbolt.Parent == nil
		or entry.deadboltLockedOffset == nil
		or entry.deadboltUnlockedOffset == nil
	then
		return
	end
	local pivot = entry.movingLeaf:GetPivot()
	local localOffset = entry.deadboltLockedOffset:Lerp(entry.deadboltUnlockedOffset, alpha)
	entry.deadbolt.CFrame = pivot * localOffset
end

local function animateDeadbolt(entry: DoorEntry, retracted: boolean, instant: boolean?)
	local dp = entry.deadboltProgress
	if entry.deadbolt == nil or dp == nil then
		return
	end
	if entry.deadboltTween ~= nil then
		entry.deadboltTween:Cancel()
		entry.deadboltTween = nil
	end

	local target = if retracted then 1 else 0
	if instant then
		dp.Value = target
		applyDeadboltAlpha(entry, target)
		return
	end

	local tween = TweenService:Create(
		dp,
		TweenInfo.new(DEADBOLT_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = target }
	)
	entry.deadboltTween = tween
	tween:Play()
end

local function updatePrompt(entry: DoorEntry)
	local prompt = entry.prompt
	if prompt.Parent == nil then
		return
	end

	local cfg = entry.stateMachine:GetConfig()
	local state = entry.stateMachine:GetState()
	prompt.ObjectText = `Cell {cfg.cellNumber}`

	if state == States.Locked then
		local hasUnlockMechanic = cfg.requiredFlag ~= "" or cfg.requiredKeyAttribute ~= ""
		prompt.ActionText = if hasUnlockMechanic then "Unlock" else "Locked"
		prompt.Enabled = true
	elseif state == States.Unlocked then
		prompt.ActionText = "Open"
		prompt.Enabled = true
	elseif state == States.Open then
		prompt.ActionText = "Close"
		prompt.Enabled = true
	else
		prompt.Enabled = false
	end
end

local function syncAttributes(
	entry: DoorEntry,
	previousState: PrisonCellDoorState.DoorState?,
	actorUserId: number?
)
	local state = entry.stateMachine:GetState()
	entry.model:SetAttribute(Attr.State, state)
	entry.model:SetAttribute(Attr.Locked, state == States.Locked)
	updatePrompt(entry)

	if previousState ~= nil and previousState ~= state then
		stateChangedEvent:Fire(entry.model, state, previousState, actorUserId)
	end
end

local function cancelAutoClose(entry: DoorEntry)
	entry.autoCloseToken += 1
end

local function cancelActiveTween(entry: DoorEntry)
	entry.tweenToken += 1
	if entry.activeTween ~= nil then
		entry.activeTween:Cancel()
		entry.activeTween = nil
	end
end

local function scheduleAutoCloseIfNeeded(entry: DoorEntry)
	cancelAutoClose(entry)
	local delaySeconds = entry.stateMachine:GetConfig().autoCloseDelay
	if delaySeconds <= 0 then
		return
	end
	if entry.stateMachine:GetState() ~= States.Open then
		return
	end
	local myToken = entry.autoCloseToken
	task.delay(delaySeconds, function()
		if entry.autoCloseToken ~= myToken then
			return
		end
		if entriesByModel[entry.model] ~= entry then
			return
		end
		if entry.stateMachine:GetState() ~= States.Open then
			return
		end
		PrisonCellDoorService.CloseDoor(entry.model, nil)
	end)
end

local function hasAnyClosingDoor(): boolean
	for _, entry in entriesByModel do
		if
			entry.stateMachine:GetState() == States.Closing
			and entry.stateMachine:GetConfig().obstructionCheckEnabled
			and entry.obstructionZone ~= nil
		then
			return true
		end
	end
	return false
end

local function isPlayerInObstructionZone(entry: DoorEntry): boolean
	local zone = entry.obstructionZone
	if zone == nil or zone.Parent == nil then
		return false
	end
	local parts = Workspace:GetPartBoundsInBox(zone.CFrame, zone.Size, entry.overlapParams)
	for _, part in parts do
		local ancestor: Instance? = part
		while ancestor ~= nil and ancestor ~= Workspace do
			if ancestor:IsA("Model") then
				local player = Players:GetPlayerFromCharacter(ancestor)
				if player ~= nil then
					local humanoid = ancestor:FindFirstChildOfClass("Humanoid")
					if humanoid ~= nil and humanoid.Health > 0 then
						return true
					end
				end
			end
			ancestor = ancestor.Parent
		end
	end
	return false
end

local function stopObstructionLoopIfIdle()
	if obstructionConn ~= nil and not hasAnyClosingDoor() then
		obstructionConn:Disconnect()
		obstructionConn = nil
	end
end

local function startMotionTween(
	entry: DoorEntry,
	targetProgress: number,
	duration: number,
	actorUserId: number?
)
	cancelActiveTween(entry)
	cancelAutoClose(entry)

	-- Cancel deadbolt tween before sliding so deadbolt stays welded relative to MovingLeaf.
	if entry.deadboltTween ~= nil then
		entry.deadboltTween:Cancel()
		entry.deadboltTween = nil
	end

	local myToken = entry.tweenToken
	startSlideSound(entry)

	local tween = TweenService:Create(
		entry.progressValue,
		TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ Value = targetProgress }
	)
	entry.activeTween = tween

	tween.Completed:Connect(function(playbackState: Enum.PlaybackState)
		if entry.tweenToken ~= myToken then
			return
		end
		entry.activeTween = nil
		if playbackState ~= Enum.PlaybackState.Completed then
			return
		end

		entry.stateMachine:SetProgress(targetProgress)
		local transition = entry.stateMachine:NotifyMotionCompleted()
		stopSlideSound(entry)

		if transition.soundEvent == "CloseSlam" then
			playOneShot(entry.sounds.closeSlam)
		end

		syncAttributes(entry, transition.previousState, actorUserId)

		if entry.stateMachine:GetState() == States.Open then
			scheduleAutoCloseIfNeeded(entry)
		end
		stopObstructionLoopIfIdle()
	end)

	tween:Play()
end

local function ensureObstructionLoop()
	if obstructionConn ~= nil then
		return
	end
	obstructionConn = RunService.Heartbeat:Connect(function()
		local now = os.clock()
		local anyClosing = false
		for _, entry in entriesByModel do
			if
				entry.stateMachine:GetState() == States.Closing
				and entry.stateMachine:GetConfig().obstructionCheckEnabled
				and entry.obstructionZone ~= nil
			then
				anyClosing = true
				if
					now - entry.lastObstructionTrigger >= OBSTRUCTION_RETRIGGER_COOLDOWN
					and isPlayerInObstructionZone(entry)
				then
					entry.lastObstructionTrigger = now
					local currentProgress = entry.progressValue.Value
					local transition = entry.stateMachine:NotifyObstructionDetected(currentProgress)
					if transition.changed and transition.targetProgress ~= nil then
						stopSlideSound(entry)
						playOneShot(entry.sounds.lockedRattle)
						syncAttributes(entry, transition.previousState, nil)
						startMotionTween(
							entry,
							transition.targetProgress,
							transition.duration or entry.stateMachine:GetConfig().openDuration,
							nil
						)
					end
				end
			end
		end

		if not anyClosing and obstructionConn ~= nil then
			obstructionConn:Disconnect()
			obstructionConn = nil
		end
	end)
end

local function evaluatePlayerAccess(player: Player, entry: DoorEntry): boolean
	local cfg = entry.stateMachine:GetConfig()

	-- Custom validators registered by future key/escape/control-room systems take precedence.
	for _, validator in accessValidators do
		local ok, result = pcall(validator, player, entry.model, entry.doorId)
		if ok and result == true then
			return true
		end
	end

	local hasRequirement = false

	if cfg.requiredFlag ~= "" then
		hasRequirement = true
		if RunStateService.GetPartyFlag(cfg.requiredFlag) then
			return true
		end
	end

	if cfg.requiredKeyAttribute ~= "" then
		hasRequirement = true
		if player:GetAttribute(cfg.requiredKeyAttribute) == true then
			return true
		end
		local backpack = player:FindFirstChildOfClass("Backpack")
		if backpack ~= nil and backpack:FindFirstChild(cfg.requiredKeyAttribute) ~= nil then
			return true
		end
		local character = player.Character
		if character ~= nil and character:FindFirstChild(cfg.requiredKeyAttribute) ~= nil then
			return true
		end
	end

	if not hasRequirement then
		return false
	end
	return false
end

local function handlePromptTriggered(player: Player, entry: DoorEntry)
	if entriesByModel[entry.model] ~= entry then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end

	-- Basic server-authoritative distance and alive check
	local character = player.Character
	local root = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character ~= nil then character:FindFirstChildOfClass("Humanoid") else nil
	if root == nil or not root:IsA("BasePart") or humanoid == nil or humanoid.Health <= 0 then
		return
	end
	local maxDist = entry.stateMachine:GetConfig().promptDistance + SERVER_DISTANCE_TOLERANCE
	if (root.Position - entry.interactionAnchor.Position).Magnitude > maxDist then
		return
	end

	local hasAccess = false
	if entry.stateMachine:IsLocked() then
		hasAccess = evaluatePlayerAccess(player, entry)
	end

	local result = entry.stateMachine:RequestInteract(hasAccess, os.clock())
	if not result.accepted then
		if result.reason == "Locked" then
			playOneShot(entry.sounds.lockedRattle)
			local cfg = entry.stateMachine:GetConfig()
			local hintCue: Types.CuePayload = {
				id = "Hint",
				speaker = Strings.Characters.System,
				title = `Cell {cfg.cellNumber}`,
				message = cfg.lockedHint,
				icon = "warning",
				shape = "triangle",
				colorHex = "#FBBF24",
				duration = 2.0,
			}
			RunStateService.SendNarrativeCue(hintCue, player)
		end
		return
	end

	for _, soundEvent in result.soundEvents do
		if soundEvent == "Unlock" then
			playOneShot(entry.sounds.unlock)
		elseif soundEvent == "Lock" then
			playOneShot(entry.sounds.lock)
		end
	end

	if result.unlocked then
		animateDeadbolt(entry, true, true)
		local cfg = entry.stateMachine:GetConfig()
		if cfg.gateId ~= "" then
			RunStateService.UnlockGate(cfg.gateId :: Types.GateId, player.UserId)
		end
		if cfg.nextObjectiveId ~= "" then
			RunStateService.SetObjective(cfg.nextObjectiveId)
		end
	end

	syncAttributes(entry, result.previousState, player.UserId)

	if result.targetProgress ~= nil and result.duration ~= nil then
		startMotionTween(entry, result.targetProgress, result.duration, player.UserId)
		if entry.stateMachine:GetState() == States.Closing then
			ensureObstructionLoop()
		end
	end
end

local function resolveEntry(doorOrId: Model | string): DoorEntry?
	if typeof(doorOrId) == "Instance" and doorOrId:IsA("Model") then
		return entriesByModel[doorOrId]
	end
	if type(doorOrId) == "string" then
		return entriesById[doorOrId]
	end
	return nil
end

local function bindDoor(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	if entriesByModel[instance] ~= nil then
		return
	end

	local stationary = instance:FindFirstChild("Stationary")
	local movingLeaf = instance:FindFirstChild("MovingLeaf")
	if stationary == nil or movingLeaf == nil or not movingLeaf:IsA("Model") then
		warn(
			`[PrisonCellDoorService] Skipping {instance:GetFullName()}: missing Stationary or MovingLeaf`
		)
		return
	end
	if movingLeaf.PrimaryPart == nil then
		warn(
			`[PrisonCellDoorService] Skipping {instance:GetFullName()}: MovingLeaf has no PrimaryPart`
		)
		return
	end

	local anchor = stationary:FindFirstChild("InteractionAnchor")
	if anchor == nil or not anchor:IsA("BasePart") then
		warn(
			`[PrisonCellDoorService] Skipping {instance:GetFullName()}: missing Stationary.InteractionAnchor`
		)
		return
	end

	local obstructionInst = stationary:FindFirstChild("ObstructionZone")
	local obstructionZone = if obstructionInst ~= nil and obstructionInst:IsA("BasePart")
		then obstructionInst
		else nil

	local cfg = readDoorConfig(instance)
	local machine = PrisonCellDoorState.new(cfg, os.clock)
	local resolved = machine:GetConfig()

	local closedPivot = movingLeaf:GetPivot()
	local deadboltInst = movingLeaf:FindFirstChild("Deadbolt")
	local deadbolt = if deadboltInst ~= nil and deadboltInst:IsA("BasePart")
		then deadboltInst
		else nil
	local deadboltLockedOffset: CFrame? = nil
	local deadboltUnlockedOffset: CFrame? = nil
	local deadboltProgress: NumberValue? = nil
	if deadbolt ~= nil then
		deadboltLockedOffset = closedPivot:ToObjectSpace(deadbolt.CFrame)
		deadboltUnlockedOffset = deadboltLockedOffset
			* CFrame.new(resolved.slideDirection * DEADBOLT_RETRACT_STUDS, 0, 0)
		local dp = Instance.new("NumberValue")
		dp.Name = `{resolved.doorId}_DeadboltProgress`
		dp.Value = if resolved.locked then 0 else 1
		dp.Parent = ensureRuntimeFolder()
		deadboltProgress = dp
	end

	local existingPrompt = anchor:FindFirstChild(PROMPT_NAME)
	local prompt: ProximityPrompt
	if existingPrompt ~= nil and existingPrompt:IsA("ProximityPrompt") then
		prompt = existingPrompt
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = PROMPT_NAME
		prompt.Parent = anchor
	end
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = resolved.promptDistance
	prompt.HoldDuration = resolved.promptHoldDuration

	local sounds: DoorSounds = {
		lock = createOrUpdateSound(
			anchor,
			"LockSound",
			resolved.soundLockId,
			resolved.soundVolume,
			false
		),
		unlock = createOrUpdateSound(
			anchor,
			"UnlockSound",
			resolved.soundUnlockId,
			resolved.soundVolume,
			false
		),
		slide = createOrUpdateSound(
			anchor,
			"SlideSound",
			resolved.soundSlideId,
			resolved.soundVolume * 0.85,
			false
		),
		closeSlam = createOrUpdateSound(
			anchor,
			"CloseSlamSound",
			resolved.soundCloseSlamId,
			resolved.soundVolume,
			false
		),
		lockedRattle = createOrUpdateSound(
			anchor,
			"LockedRattleSound",
			resolved.soundLockedRattleId,
			resolved.soundVolume * 0.9,
			false
		),
	}

	local overlapParams = OverlapParams.new()
	overlapParams.FilterType = Enum.RaycastFilterType.Exclude
	overlapParams.FilterDescendantsInstances = { instance }

	local progressValue = Instance.new("NumberValue")
	progressValue.Name = `{resolved.doorId}_DoorProgress`
	progressValue.Value = 0
	progressValue.Parent = ensureRuntimeFolder()

	local entry: DoorEntry = {
		model = instance,
		doorId = resolved.doorId,
		movingLeaf = movingLeaf,
		obstructionZone = obstructionZone,
		interactionAnchor = anchor,
		prompt = prompt,
		promptConn = nil :: any,
		progressValue = progressValue,
		progressConn = nil :: any,
		closedPivot = closedPivot,
		deadbolt = deadbolt,
		deadboltLockedOffset = deadboltLockedOffset,
		deadboltUnlockedOffset = deadboltUnlockedOffset,
		deadboltProgress = deadboltProgress,
		deadboltConn = nil,
		deadboltTween = nil,
		stateMachine = machine,
		overlapParams = overlapParams,
		sounds = sounds,
		activeTween = nil,
		tweenToken = 0,
		autoCloseToken = 0,
		lastObstructionTrigger = -math.huge,
	}

	entry.progressConn = progressValue:GetPropertyChangedSignal("Value"):Connect(function()
		local p = progressValue.Value
		machine:SetProgress(p)
		if entry.movingLeaf.Parent ~= nil then
			entry.movingLeaf:PivotTo(
				PrisonCellDoorState.ComputeLeafCFrame(
					entry.closedPivot,
					resolved.slideDirection,
					resolved.slideDistance,
					p
				)
			)
		end
	end)

	if deadboltProgress ~= nil then
		entry.deadboltConn = deadboltProgress:GetPropertyChangedSignal("Value"):Connect(function()
			applyDeadboltAlpha(entry, deadboltProgress.Value)
		end)
		applyDeadboltAlpha(entry, deadboltProgress.Value)
	end

	entry.promptConn = prompt.Triggered:Connect(function(player: Player)
		handlePromptTriggered(player, entry)
	end)

	entriesByModel[instance] = entry
	if entriesById[resolved.doorId] == nil then
		entriesById[resolved.doorId] = entry
	end

	syncAttributes(entry, nil, nil)
end

local function unbindDoor(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local entry = entriesByModel[instance]
	if entry == nil then
		return
	end
	cancelActiveTween(entry)
	cancelAutoClose(entry)
	stopSlideSound(entry)
	if entry.deadboltTween ~= nil then
		entry.deadboltTween:Cancel()
	end
	if entry.deadboltConn ~= nil then
		entry.deadboltConn:Disconnect()
	end
	entry.promptConn:Disconnect()
	entry.progressConn:Disconnect()
	entry.progressValue:Destroy()
	if entry.deadboltProgress ~= nil then
		entry.deadboltProgress:Destroy()
	end
	entriesByModel[instance] = nil
	if entriesById[entry.doorId] == entry then
		entriesById[entry.doorId] = nil
	end
	stopObstructionLoopIfIdle()
end

function PrisonCellDoorService.UnlockDoor(doorOrId: Model | string, actorUserId: number?): boolean
	local entry = resolveEntry(doorOrId)
	if entry == nil then
		return false
	end
	local transition = entry.stateMachine:Unlock()
	if not transition.changed then
		return false
	end
	playOneShot(entry.sounds.unlock)
	animateDeadbolt(entry, true, false)
	syncAttributes(entry, transition.previousState, actorUserId)
	return true
end

function PrisonCellDoorService.LockDoor(doorOrId: Model | string, actorUserId: number?): boolean
	local entry = resolveEntry(doorOrId)
	if entry == nil then
		return false
	end
	local transition = entry.stateMachine:Lock()
	if not transition.changed then
		return false
	end
	playOneShot(entry.sounds.lock)
	animateDeadbolt(entry, false, false)
	syncAttributes(entry, transition.previousState, actorUserId)
	return true
end

function PrisonCellDoorService.OpenDoor(doorOrId: Model | string, actorUserId: number?): boolean
	local entry = resolveEntry(doorOrId)
	if entry == nil then
		return false
	end
	local transition = entry.stateMachine:RequestOpen()
	if not transition.changed or transition.targetProgress == nil then
		return false
	end
	syncAttributes(entry, transition.previousState, actorUserId)
	startMotionTween(
		entry,
		transition.targetProgress,
		transition.duration or entry.stateMachine:GetConfig().openDuration,
		actorUserId
	)
	return true
end

function PrisonCellDoorService.CloseDoor(doorOrId: Model | string, actorUserId: number?): boolean
	local entry = resolveEntry(doorOrId)
	if entry == nil then
		return false
	end
	local transition = entry.stateMachine:RequestClose()
	if not transition.changed or transition.targetProgress == nil then
		return false
	end
	syncAttributes(entry, transition.previousState, actorUserId)
	startMotionTween(
		entry,
		transition.targetProgress,
		transition.duration or entry.stateMachine:GetConfig().closeDuration,
		actorUserId
	)
	ensureObstructionLoop()
	return true
end

function PrisonCellDoorService.ResetDoor(doorOrId: Model | string): boolean
	local entry = resolveEntry(doorOrId)
	if entry == nil then
		return false
	end
	local previous = entry.stateMachine:GetState()
	cancelActiveTween(entry)
	cancelAutoClose(entry)
	stopSlideSound(entry)
	entry.stateMachine:Reset()
	entry.progressValue.Value = 0
	if entry.movingLeaf.Parent ~= nil then
		entry.movingLeaf:PivotTo(entry.closedPivot)
	end
	animateDeadbolt(entry, not entry.stateMachine:IsLocked(), true)
	syncAttributes(entry, previous, nil)
	stopObstructionLoopIfIdle()
	return true
end

function PrisonCellDoorService.GetDoorState(
	doorOrId: Model | string
): PrisonCellDoorState.DoorState?
	local entry = resolveEntry(doorOrId)
	if entry == nil then
		return nil
	end
	return entry.stateMachine:GetState()
end

function PrisonCellDoorService.GetDoorById(doorId: string): Model?
	local entry = entriesById[doorId]
	return if entry ~= nil then entry.model else nil
end

function PrisonCellDoorService.GetAllDoors(): { Model }
	local list: { Model } = {}
	for model in entriesByModel do
		table.insert(list, model)
	end
	return list
end

function PrisonCellDoorService.RegisterAccessValidator(validator: AccessValidator): () -> ()
	table.insert(accessValidators, validator)
	return function()
		local idx = table.find(accessValidators, validator)
		if idx ~= nil then
			table.remove(accessValidators, idx)
		end
	end
end

function PrisonCellDoorService.Init()
	-- Nothing heavy required before LevelsLoaded.
end

function PrisonCellDoorService.Start()
	if started then
		return
	end
	started = true

	for _, inst in CollectionService:GetTagged(Tags.Names.PrisonCellDoor) do
		bindDoor(inst)
	end

	table.insert(
		globalConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.PrisonCellDoor):Connect(bindDoor)
	)
	table.insert(
		globalConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.PrisonCellDoor):Connect(unbindDoor)
	)
	table.insert(
		globalConnections,
		RunStateService.OnRunReset:Connect(function()
			for model in entriesByModel do
				PrisonCellDoorService.ResetDoor(model)
			end
		end)
	)
end

function PrisonCellDoorService.Stop()
	if not started then
		return
	end
	started = false

	for _, conn in globalConnections do
		conn:Disconnect()
	end
	table.clear(globalConnections)

	if obstructionConn ~= nil then
		obstructionConn:Disconnect()
		obstructionConn = nil
	end

	for model in table.clone(entriesByModel) do
		unbindDoor(model)
	end
end

return PrisonCellDoorService
