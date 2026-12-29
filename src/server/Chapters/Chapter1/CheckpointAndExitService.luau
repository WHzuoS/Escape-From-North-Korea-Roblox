--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

local RESET_COOLDOWN_SECONDS = 1.0
local FAN_OUT_SPACING = 2.0
local SPAWN_VERTICAL_OFFSET = Vector3.new(0, 3.5, 0)
local M1_RAT_GATE_PROMPT_NAME = "M1RatGateFallbackPrompt"

local CHAPTER1_OBJECTIVE_ORDER: { [string]: number } = {
	CollectComputerParts = 1,
	CollectComputerParts_1 = 2,
	CollectComputerParts_2 = 3,
	CollectComputerParts_3 = 4,
	BuildComputer = 5,
	SendBaoMessage = 6,
	FindTool = 7,
	OpenCellDoor = 8,
	ReachControlRoom = 9,
	GetPastGuard = 9,
	DisableLaserGate = 10,
	CrossLaserRoom = 10,
	EnterSecurityWing = 11,
	CrossCatwalk = 11,
	FindShovel = 12,
	DigShaft = 13,
	DigExitGrate = 13,
	CrossSewer = 14,
	DefeatRat = 15,
	ReachSewerExit = 16,
	EscapeComplete = 17,
}

local CHECKPOINT_OBJECTIVE_TARGETS: { [string]: string } = {
	ControlRoom = "DisableLaserGate",
	SecurityOffice = "FindShovel",
	SewerEntry = "CrossSewer",
	SewerMid = "CrossSewer",
	PreRat = "DefeatRat",
}

local CheckpointAndExitService = {
	Priority = 25,
}

local started = false
local isResetting = false
local lastResetTime = -math.huge

local checkpointConnections: { [Instance]: RBXScriptConnection } = {}
local sewerExitConnections: { [Instance]: RBXScriptConnection } = {}
local ratGateTouchConnections: { [Instance]: RBXScriptConnection } = {}
local ratGatePromptConnections: { [Instance]: RBXScriptConnection } = {}
local characterAddedConnections: { [Player]: RBXScriptConnection } = {}

local function isValidChapterId(value: any): boolean
	return value == ChapterConfig.Chapters.Chapter1 or value == ChapterConfig.Chapters.Mansion
end

local function getInitialCheckpointForChapter(chapterId: string): string
	if chapterId == ChapterConfig.Chapters.Mansion then
		return ChapterConfig.MansionCheckpointOrder[1]
	end
	return ChapterConfig.Chapter1CheckpointOrder[1]
end

local function getPlayerFromHit(hit: BasePart): Player?
	local parent = hit.Parent
	if parent == nil then
		return nil
	end
	local directPlayer = Players:GetPlayerFromCharacter(parent)
	if directPlayer ~= nil then
		return directPlayer
	end
	local ancestorModel = hit:FindFirstAncestorOfClass("Model")
	if ancestorModel ~= nil then
		return Players:GetPlayerFromCharacter(ancestorModel)
	end
	return nil
end

local function getAlivePlayerFromHit(hit: BasePart): Player?
	local player = getPlayerFromHit(hit)
	if player == nil then
		return nil
	end
	local character = player.Character
	if character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return player
end

local function ensureM1Participant(player: Player): boolean
	if RunStateService.IsActiveParticipant(player.UserId) then
		return true
	end
	if
		RunStateService.GetPhase() == "Active"
		and not RunStateService.IsSpectator(player.UserId)
		and Workspace:GetAttribute("PartyLifecycleManaged") ~= true
	then
		return RunStateService.AddParticipant(player.UserId)
	end
	return false
end

local function advanceObjectiveForward(targetObjectiveId: string)
	if RunStateService.GetChapterId() ~= ChapterConfig.Chapters.Chapter1 then
		return
	end
	if RunStateService.GetPhase() ~= "Active" then
		return
	end

	local currentId = RunStateService.GetObjective()
	local currentRank = CHAPTER1_OBJECTIVE_ORDER[currentId]
	local targetRank = CHAPTER1_OBJECTIVE_ORDER[targetObjectiveId]
	if currentRank ~= nil and targetRank ~= nil and currentRank < targetRank then
		RunStateService.SetObjective(targetObjectiveId)
	end
end

local function findChapterSpawnPart(chapterId: string): BasePart?
	for _, inst in CollectionService:GetTagged(Tags.Names.SpawnPoint) do
		if inst:IsA("BasePart") and inst:GetAttribute(Tags.Attributes.Chapter) == chapterId then
			return inst
		end
	end
	return nil
end

local function findCheckpointPart(chapterId: string, checkpointId: string): BasePart?
	for _, inst in CollectionService:GetTagged(Tags.Names.Checkpoint) do
		if
			inst:IsA("BasePart")
			and inst:GetAttribute(Tags.Attributes.Chapter) == chapterId
			and inst:GetAttribute(Tags.Attributes.Id) == checkpointId
		then
			return inst
		end
	end
	return nil
end

local function resolveSpawnOrCheckpointCFrame(chapterId: string, checkpointId: string): CFrame?
	local initialCheckpoint = getInitialCheckpointForChapter(chapterId)
	if checkpointId ~= initialCheckpoint then
		local checkpointPart = findCheckpointPart(chapterId, checkpointId)
		if checkpointPart ~= nil then
			return checkpointPart.CFrame + SPAWN_VERTICAL_OFFSET
		end
	end

	local spawnPart = findChapterSpawnPart(chapterId)
	if spawnPart ~= nil then
		return spawnPart.CFrame + SPAWN_VERTICAL_OFFSET
	end

	return nil
end

local function teleportCharacterToCFrame(character: Model, targetCFrame: CFrame)
	character:PivotTo(targetCFrame)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil and humanoid.Health > 0 then
		humanoid.Health = humanoid.MaxHealth
	end
end

local function computeFanOutOffset(index: number, count: number): Vector3
	if count <= 1 then
		return Vector3.zero
	end
	local centered = index - (count + 1) / 2
	return Vector3.new(centered * FAN_OUT_SPACING, 0, 0)
end

local function teleportParticipantsToChapterSpawn(chapterId: string)
	local spawnPart = findChapterSpawnPart(chapterId)
	if spawnPart == nil then
		warn(`[CheckpointAndExitService] Missing SpawnPoint for chapter: {chapterId}`)
		return
	end

	local baseCFrame = spawnPart.CFrame + SPAWN_VERTICAL_OFFSET
	local activePlayers = RunStateService.GetActivePlayers()
	local totalPlayers = #activePlayers

	for index, player in activePlayers do
		local character = player.Character
		local humanoid = if character ~= nil
			then character:FindFirstChildOfClass("Humanoid")
			else nil
		if character == nil or humanoid == nil or humanoid.Health <= 0 then
			task.spawn(function()
				if player.Parent ~= nil then
					player:LoadCharacter()
				end
			end)
		else
			local offset = computeFanOutOffset(index, totalPlayers)
			teleportCharacterToCFrame(character, baseCFrame * CFrame.new(offset))
		end
	end
end

local function resetLevelVisuals(_targetChapter: Types.ChapterId)
	local grayboxBuilders = ServerStorage:FindFirstChild("GrayboxBuilders")
	if grayboxBuilders == nil then
		warn("[CheckpointAndExitService] ServerStorage.GrayboxBuilders not found")
		return
	end

	local chapter1Module = grayboxBuilders:FindFirstChild("Chapter1Builder")
	if chapter1Module ~= nil and chapter1Module:IsA("ModuleScript") then
		local ok, builderOrErr = pcall(function()
			return (require :: any)(chapter1Module)
		end)
		if
			ok
			and type(builderOrErr) == "table"
			and type(builderOrErr.ResetVisuals) == "function"
		then
			local resetOk, resetErr = pcall(builderOrErr.ResetVisuals)
			if not resetOk then
				warn(
					`[CheckpointAndExitService] Chapter1Builder.ResetVisuals failed: {tostring(
						resetErr
					)}`
				)
			end
		elseif not ok then
			warn(
				`[CheckpointAndExitService] Failed to require Chapter1Builder: {tostring(
					builderOrErr
				)}`
			)
		end
	end

	local mansionModule = grayboxBuilders:FindFirstChild("MansionBuilder")
	if mansionModule ~= nil and mansionModule:IsA("ModuleScript") then
		local ok, builderOrErr = pcall(function()
			return (require :: any)(mansionModule)
		end)
		if
			ok
			and type(builderOrErr) == "table"
			and type(builderOrErr.ResetHallway) == "function"
		then
			local resetOk, resetErr = pcall(builderOrErr.ResetHallway)
			if not resetOk then
				warn(
					`[CheckpointAndExitService] MansionBuilder.ResetHallway failed: {tostring(
						resetErr
					)}`
				)
			end
		elseif not ok then
			warn(
				`[CheckpointAndExitService] Failed to require MansionBuilder: {tostring(
					builderOrErr
				)}`
			)
		end
	end
end

local function handleCheckpointTouched(pad: BasePart, hit: BasePart)
	if RunStateService.GetPhase() ~= "Active" then
		return
	end

	local checkpointChapter = pad:GetAttribute(Tags.Attributes.Chapter)
	if checkpointChapter ~= RunStateService.GetChapterId() then
		return
	end

	local checkpointId = pad:GetAttribute(Tags.Attributes.Id)
	if type(checkpointId) ~= "string" or checkpointId == "" then
		return
	end

	local player = getAlivePlayerFromHit(hit)
	if player == nil then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end
	if not ensureM1Participant(player) then
		return
	end

	RunStateService.SetPlayerCheckpoint(player.UserId, checkpointId)

	if checkpointChapter == ChapterConfig.Chapters.Chapter1 then
		local targetObjective = CHECKPOINT_OBJECTIVE_TARGETS[checkpointId]
		if targetObjective ~= nil then
			advanceObjectiveForward(targetObjective)
		end
	end
end

local function bindCheckpoint(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	if checkpointConnections[instance] ~= nil then
		return
	end

	checkpointConnections[instance] = instance.Touched:Connect(function(hit: BasePart)
		handleCheckpointTouched(instance, hit)
	end)
end

local function unbindCheckpoint(instance: Instance)
	local conn = checkpointConnections[instance]
	if conn ~= nil then
		conn:Disconnect()
		checkpointConnections[instance] = nil
	end
end

local function handleSewerExitTouched(hit: BasePart)
	if RunStateService.GetChapterId() ~= ChapterConfig.Chapters.Chapter1 then
		return
	end
	if RunStateService.GetPhase() ~= "Active" then
		return
	end

	local player = getAlivePlayerFromHit(hit)
	if player == nil then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end
	if not ensureM1Participant(player) then
		return
	end

	local didComplete = RunStateService.CompleteChapter()
	if didComplete then
		RunStateService.SetObjective("EscapeComplete")
	end
end

local function bindSewerExit(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	if sewerExitConnections[instance] ~= nil then
		return
	end

	sewerExitConnections[instance] = instance.Touched:Connect(handleSewerExitTouched)
end

local function unbindSewerExit(instance: Instance)
	local conn = sewerExitConnections[instance]
	if conn ~= nil then
		conn:Disconnect()
		sewerExitConnections[instance] = nil
	end
end

local function isRatExitGate(instance: Instance): boolean
	if not instance:IsA("BasePart") then
		return false
	end
	if instance:GetAttribute(Tags.Attributes.Id) ~= ChapterConfig.Gates.RatExitGate then
		return false
	end
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == ChapterConfig.Chapters.Chapter1
end

local function setRatGatePromptEnabled(gate: BasePart, enabled: boolean)
	local prompt = gate:FindFirstChild(M1_RAT_GATE_PROMPT_NAME)
	if prompt ~= nil and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = enabled
	end
end

local function handleRatGateFallback(gate: BasePart, player: Player)
	if RunStateService.DoesBossOwnRatGate() then
		return
	end
	if RunStateService.GetChapterId() ~= ChapterConfig.Chapters.Chapter1 then
		return
	end
	if RunStateService.GetPhase() ~= "Active" then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end
	if not ensureM1Participant(player) then
		return
	end

	local unlocked = RunStateService.UnlockGate(ChapterConfig.Gates.RatExitGate, player.UserId)
	if unlocked or RunStateService.IsGateOpened(ChapterConfig.Gates.RatExitGate) then
		gate.CanCollide = false
		gate.Transparency = 0.8
		setRatGatePromptEnabled(gate, false)
		advanceObjectiveForward("ReachSewerExit")
	end
end

local function syncRatGateFallback(gate: BasePart)
	local existingPrompt = gate:FindFirstChild(M1_RAT_GATE_PROMPT_NAME)
	local bossOwns = RunStateService.DoesBossOwnRatGate()

	if bossOwns then
		local promptConn = ratGatePromptConnections[gate]
		if promptConn ~= nil then
			promptConn:Disconnect()
			ratGatePromptConnections[gate] = nil
		end
		if existingPrompt ~= nil then
			existingPrompt:Destroy()
		end
		return
	end

	local prompt: ProximityPrompt
	if existingPrompt ~= nil and existingPrompt:IsA("ProximityPrompt") then
		prompt = existingPrompt
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = M1_RAT_GATE_PROMPT_NAME
		prompt.ActionText = "Open Exit"
		prompt.ObjectText = "Sewer Exit Gate"
		prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 14
		prompt.RequiresLineOfSight = false
		prompt.Parent = gate
	end

	if ratGatePromptConnections[gate] == nil then
		ratGatePromptConnections[gate] = prompt.Triggered:Connect(function(player: Player)
			handleRatGateFallback(gate, player)
		end)
	end

	prompt.Enabled = not RunStateService.IsGateOpened(ChapterConfig.Gates.RatExitGate)
end

local function syncAllRatGateFallbacks()
	for _, inst in CollectionService:GetTagged(Tags.Names.PartyGate) do
		if isRatExitGate(inst) and inst:IsA("BasePart") then
			syncRatGateFallback(inst)
		end
	end
end

local function bindRatExitGate(instance: Instance)
	if not isRatExitGate(instance) or not instance:IsA("BasePart") then
		return
	end
	if ratGateTouchConnections[instance] == nil then
		ratGateTouchConnections[instance] = instance.Touched:Connect(function(hit: BasePart)
			if RunStateService.DoesBossOwnRatGate() then
				return
			end
			local player = getAlivePlayerFromHit(hit)
			if player == nil then
				return
			end
			handleRatGateFallback(instance, player)
		end)
	end
	syncRatGateFallback(instance)
end

local function unbindRatExitGate(instance: Instance)
	local touchConn = ratGateTouchConnections[instance]
	if touchConn ~= nil then
		touchConn:Disconnect()
		ratGateTouchConnections[instance] = nil
	end
	local promptConn = ratGatePromptConnections[instance]
	if promptConn ~= nil then
		promptConn:Disconnect()
		ratGatePromptConnections[instance] = nil
	end
end

local function performRunReset(targetChapter: Types.ChapterId)
	local now = os.clock()
	if isResetting or (now - lastResetTime < RESET_COOLDOWN_SECONDS) then
		return
	end
	isResetting = true
	lastResetTime = now

	local ok, err = pcall(function()
		resetLevelVisuals(targetChapter)
		Workspace:SetAttribute("ActiveChapter", targetChapter)
		RunStateService.RestartRun(targetChapter)
		teleportParticipantsToChapterSpawn(targetChapter)
	end)

	isResetting = false

	if not ok then
		warn(`[CheckpointAndExitService] Run reset failed: {tostring(err)}`)
	end
end

local function handleRestartRequest(_player: Player, requestedChapterId: any)
	local targetChapter: Types.ChapterId = if isValidChapterId(requestedChapterId)
		then requestedChapterId :: Types.ChapterId
		else RunStateService.GetChapterId()
	performRunReset(targetChapter)
end

local function handleSwitchChapterRequest(_player: Player, targetChapterId: any)
	if not isValidChapterId(targetChapterId) then
		warn(
			`[CheckpointAndExitService] Ignoring invalid chapter switch target: {tostring(
				targetChapterId
			)}`
		)
		return
	end
	performRunReset(targetChapterId :: Types.ChapterId)
end

local function onCharacterAdded(player: Player, character: Model)
	task.defer(function()
		if character.Parent == nil or player.Character ~= character then
			return
		end
		local root = character:WaitForChild("HumanoidRootPart", 5)
		if root == nil or player.Character ~= character then
			return
		end

		local chapterId = RunStateService.GetChapterId()
		local checkpointId = RunStateService.GetPlayerCheckpoint(player.UserId)
		local targetCFrame = resolveSpawnOrCheckpointCFrame(chapterId, checkpointId)
		if targetCFrame ~= nil then
			teleportCharacterToCFrame(character, targetCFrame)
		end
	end)
end

local function onPlayerAdded(player: Player)
	if
		Workspace:GetAttribute("PartyLifecycleManaged") ~= true
		and RunStateService.GetPhase() == "Active"
		and not RunStateService.IsSpectator(player.UserId)
	then
		RunStateService.AddParticipant(player.UserId)
	end

	if characterAddedConnections[player] == nil then
		characterAddedConnections[player] = player.CharacterAdded:Connect(function(character: Model)
			onCharacterAdded(player, character)
		end)
	end

	if player.Character ~= nil then
		onCharacterAdded(player, player.Character)
	end
end

local function onPlayerRemoving(player: Player)
	local conn = characterAddedConnections[player]
	if conn ~= nil then
		conn:Disconnect()
		characterAddedConnections[player] = nil
	end
end

function CheckpointAndExitService.Init()
	-- Nothing required before LevelsLoaded; bindings run in Start() after builders finish.
end

function CheckpointAndExitService.Start()
	if started then
		return
	end
	started = true

	-- 1. Checkpoint pads
	for _, inst in CollectionService:GetTagged(Tags.Names.Checkpoint) do
		bindCheckpoint(inst)
	end
	CollectionService:GetInstanceAddedSignal(Tags.Names.Checkpoint):Connect(bindCheckpoint)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.Checkpoint):Connect(unbindCheckpoint)

	-- 2. M1 fallback for RatExitGate (inactive when RatBossService owns the gate)
	for _, inst in CollectionService:GetTagged(Tags.Names.PartyGate) do
		bindRatExitGate(inst)
	end
	CollectionService:GetInstanceAddedSignal(Tags.Names.PartyGate):Connect(bindRatExitGate)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.PartyGate):Connect(unbindRatExitGate)

	-- 3. SewerExit completion trigger
	for _, inst in CollectionService:GetTagged(Tags.Names.SewerExit) do
		bindSewerExit(inst)
	end
	CollectionService:GetInstanceAddedSignal(Tags.Names.SewerExit):Connect(bindSewerExit)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.SewerExit):Connect(unbindSewerExit)

	-- 4. RunStateService lifecycle hooks
	RunStateService.OnRunReset:Connect(function(_runId: number, _chapterId: Types.ChapterId)
		syncAllRatGateFallbacks()
	end)
	RunStateService.OnGateOpened:Connect(function(gateId: string, _actorUserId: number?)
		if gateId == ChapterConfig.Gates.RatExitGate then
			for _, inst in CollectionService:GetTagged(Tags.Names.PartyGate) do
				if isRatExitGate(inst) and inst:IsA("BasePart") then
					setRatGatePromptEnabled(inst, false)
				end
			end
		end
	end)

	-- 5. Replay & chapter switch remotes
	Remotes.GetEvent(Remotes.Names.RequestRestartRun).OnServerEvent:Connect(handleRestartRequest)
	Remotes.GetEvent(Remotes.Names.RequestSwitchChapter).OnServerEvent
		:Connect(handleSwitchChapterRequest)

	-- 6. Player join & character respawn hooks
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		onPlayerAdded(player)
	end
end

return CheckpointAndExitService
