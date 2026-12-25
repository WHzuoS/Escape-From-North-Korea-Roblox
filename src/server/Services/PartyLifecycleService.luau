--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local RunStateService = require(script.Parent:WaitForChild("RunStateService"))

local PartyLifecycleService = {
	Priority = 15,
}

local JOIN_GRACE_SECONDS = 10
local SPECTATOR_PAD_POSITION = Vector3.new(-2000, 100, 0)
local SPECTATOR_PAD_SIZE = Vector3.new(24, 2, 24)
local SPECTATOR_WALL_HEIGHT = 10
local SPECTATOR_WALL_THICKNESS = 1
local SPECTATOR_SPAWN_OFFSET = Vector3.new(0, 4, 0)
local SPECTATOR_DRIFT_LIMIT = 16
local SPECTATOR_GUARD_INTERVAL_SECONDS = 0.5
local SPECTATOR_RECHECK_DELAY_SECONDS = 0.15
local SPAWN_VERTICAL_OFFSET = Vector3.new(0, 3, 0)
local FAN_OUT_SPACING = 3.5

local HOLDING_AREA_NAME = "SpectatorHoldingArea"
local HOLDING_PAD_NAME = "SpectatorHoldingPlatform"

local initialized = false
local started = false
local runInProgress = false
local graceWindowDeadline = 0
local restartGuard = false
local holdingPad: BasePart? = nil

local playerConnections: { [Player]: RBXScriptConnection } = {}

local function getInitialCheckpointForChapter(chapterId: string): string
	if chapterId == ChapterConfig.Chapters.Mansion then
		return ChapterConfig.MansionCheckpointOrder[1]
	end
	return ChapterConfig.Chapter1CheckpointOrder[1]
end

local function hasRunProgressed(): boolean
	if RunStateService.GetPhase() ~= "Active" then
		return true
	end

	local state = RunStateService.GetState()
	local initialCheckpoint = getInitialCheckpointForChapter(state.chapterId)
	if state.highestPartyCheckpoint ~= initialCheckpoint then
		return true
	end
	if next(state.partyFlags) ~= nil then
		return true
	end
	if next(state.openedGates) ~= nil then
		return true
	end

	return false
end

local function evaluateRunInProgress(): boolean
	if runInProgress then
		return true
	end

	if hasRunProgressed() then
		runInProgress = true
		return true
	end

	local activeCount = #RunStateService.GetActiveParticipants()
	if activeCount > 0 and os.clock() >= graceWindowDeadline then
		runInProgress = true
		return true
	end

	return false
end

local function createInvisibleWall(
	parent: Instance,
	name: string,
	size: Vector3,
	position: Vector3
): BasePart
	local wall = Instance.new("Part")
	wall.Name = name
	wall.Size = size
	wall.Position = position
	wall.Anchored = true
	wall.CanCollide = true
	wall.CanTouch = false
	wall.CanQuery = false
	wall.CastShadow = false
	wall.Transparency = 1
	wall.Parent = parent
	return wall
end

local function ensureHoldingPlatform(): BasePart
	if holdingPad ~= nil and holdingPad.Parent ~= nil then
		return holdingPad
	end

	local existingArea = workspace:FindFirstChild(HOLDING_AREA_NAME)
	local area: Folder
	if existingArea ~= nil and existingArea:IsA("Folder") then
		area = existingArea
	else
		if existingArea ~= nil then
			existingArea:Destroy()
		end
		area = Instance.new("Folder")
		area.Name = HOLDING_AREA_NAME
		area.Parent = workspace
	end

	local existingPad = area:FindFirstChild(HOLDING_PAD_NAME)
	if existingPad ~= nil and existingPad:IsA("BasePart") then
		holdingPad = existingPad
		return existingPad
	end

	local pad = Instance.new("Part")
	pad.Name = HOLDING_PAD_NAME
	pad.Size = SPECTATOR_PAD_SIZE
	pad.Position = SPECTATOR_PAD_POSITION
	pad.Anchored = true
	pad.CanCollide = true
	pad.CanTouch = false
	pad.CanQuery = false
	pad.CastShadow = false
	pad.Transparency = 1
	pad.Material = Enum.Material.SmoothPlastic
	pad.Parent = area

	local halfX = SPECTATOR_PAD_SIZE.X / 2
	local halfZ = SPECTATOR_PAD_SIZE.Z / 2
	local wallY = SPECTATOR_PAD_POSITION.Y + (SPECTATOR_PAD_SIZE.Y + SPECTATOR_WALL_HEIGHT) / 2

	createInvisibleWall(
		area,
		"WallNorth",
		Vector3.new(
			SPECTATOR_PAD_SIZE.X + SPECTATOR_WALL_THICKNESS * 2,
			SPECTATOR_WALL_HEIGHT,
			SPECTATOR_WALL_THICKNESS
		),
		Vector3.new(
			SPECTATOR_PAD_POSITION.X,
			wallY,
			SPECTATOR_PAD_POSITION.Z - halfZ - SPECTATOR_WALL_THICKNESS / 2
		)
	)
	createInvisibleWall(
		area,
		"WallSouth",
		Vector3.new(
			SPECTATOR_PAD_SIZE.X + SPECTATOR_WALL_THICKNESS * 2,
			SPECTATOR_WALL_HEIGHT,
			SPECTATOR_WALL_THICKNESS
		),
		Vector3.new(
			SPECTATOR_PAD_POSITION.X,
			wallY,
			SPECTATOR_PAD_POSITION.Z + halfZ + SPECTATOR_WALL_THICKNESS / 2
		)
	)
	createInvisibleWall(
		area,
		"WallWest",
		Vector3.new(SPECTATOR_WALL_THICKNESS, SPECTATOR_WALL_HEIGHT, SPECTATOR_PAD_SIZE.Z),
		Vector3.new(
			SPECTATOR_PAD_POSITION.X - halfX - SPECTATOR_WALL_THICKNESS / 2,
			wallY,
			SPECTATOR_PAD_POSITION.Z
		)
	)
	createInvisibleWall(
		area,
		"WallEast",
		Vector3.new(SPECTATOR_WALL_THICKNESS, SPECTATOR_WALL_HEIGHT, SPECTATOR_PAD_SIZE.Z),
		Vector3.new(
			SPECTATOR_PAD_POSITION.X + halfX + SPECTATOR_WALL_THICKNESS / 2,
			wallY,
			SPECTATOR_PAD_POSITION.Z
		)
	)

	holdingPad = pad
	return pad
end

local function resetCharacterPhysics(character: Model)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		rootPart.Anchored = false
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil then
		humanoid.PlatformStand = false
		humanoid.Sit = false
		if humanoid.Health > 0 then
			humanoid.Health = humanoid.MaxHealth
		end
	end
end

local function moveCharacterToSpectatorPad(character: Model)
	ensureHoldingPlatform()
	local targetCFrame = CFrame.new(SPECTATOR_PAD_POSITION + SPECTATOR_SPAWN_OFFSET)
	character:PivotTo(targetCFrame)
	resetCharacterPhysics(character)
end

local function movePlayerToSpectatorPad(player: Player)
	local character = player.Character
	if character == nil or character.Parent == nil then
		return
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart == nil then
		return
	end
	moveCharacterToSpectatorPad(character)
end

local function findChapterSpawnPart(chapterId: string): BasePart?
	for _, inst in CollectionService:GetTagged(Tags.Names.SpawnPoint) do
		if inst:IsA("BasePart") and inst:GetAttribute(Tags.Attributes.Chapter) == chapterId then
			return inst
		end
	end
	return nil
end

local function computeFanOutOffset(index: number, count: number): Vector3
	if count <= 1 then
		return Vector3.zero
	end
	local centered = index - (count + 1) / 2
	return Vector3.new(centered * FAN_OUT_SPACING, 0, 0)
end

local function reconcileAllPlayerPositions(chapterId: string)
	local spawnPart = findChapterSpawnPart(chapterId)
	local activePlayers = RunStateService.GetActivePlayers()
	local totalActive = #activePlayers

	for index, player in activePlayers do
		local character = player.Character
		local humanoid = if character ~= nil
			then character:FindFirstChildOfClass("Humanoid")
			else nil

		if character == nil or humanoid == nil or humanoid.Health <= 0 then
			task.spawn(function()
				if player.Parent ~= nil and RunStateService.IsActiveParticipant(player.UserId) then
					player:LoadCharacter()
				end
			end)
		else
			if spawnPart ~= nil then
				local offset = computeFanOutOffset(index, totalActive)
				local targetCFrame = (spawnPart.CFrame + SPAWN_VERTICAL_OFFSET) * CFrame.new(offset)
				character:PivotTo(targetCFrame)
			end
			resetCharacterPhysics(character)
		end
	end

	for _, userId in RunStateService.GetSpectators() do
		local spectator = Players:GetPlayerByUserId(userId)
		if spectator ~= nil then
			movePlayerToSpectatorPad(spectator)
		end
	end
end

local function sendPartyStateToPlayer(player: Player)
	if player.Parent == nil then
		return
	end
	local state = RunStateService.GetState()
	local payload: Types.PartyStatePayload = {
		runId = state.runId,
		chapterId = state.chapterId :: Types.ChapterId,
		phase = state.phase :: Types.RunPhase,
		participants = state.participants,
		spectators = state.spectators,
		isLocalSpectator = RunStateService.IsSpectator(player.UserId),
		maxPartySize = ChapterConfig.MaxPartySize,
	}
	Remotes.GetEvent(Remotes.Names.PartyStateChanged):FireClient(player, payload)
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

		if RunStateService.IsSpectator(player.UserId) then
			moveCharacterToSpectatorPad(character)
			sendPartyStateToPlayer(player)

			-- Re-verify after a short delay in case another service deferred a chapter spawn teleport.
			task.delay(SPECTATOR_RECHECK_DELAY_SECONDS, function()
				if
					character.Parent ~= nil
					and player.Character == character
					and RunStateService.IsSpectator(player.UserId)
				then
					local currentRoot = character:FindFirstChild("HumanoidRootPart")
					if currentRoot ~= nil and currentRoot:IsA("BasePart") then
						local distance = (currentRoot.Position - SPECTATOR_PAD_POSITION).Magnitude
						if distance > SPECTATOR_DRIFT_LIMIT then
							moveCharacterToSpectatorPad(character)
						end
					end
				end
			end)
		end
	end)
end

local function handlePlayerAdded(player: Player)
	if playerConnections[player] == nil then
		playerConnections[player] = player.CharacterAdded:Connect(function(character: Model)
			onCharacterAdded(player, character)
		end)
	end

	local userId = player.UserId
	if
		not RunStateService.IsActiveParticipant(userId) and not RunStateService.IsSpectator(userId)
	then
		local activeCount = #RunStateService.GetActiveParticipants()
		local phase = RunStateService.GetPhase()
		local partyHasRoom = activeCount < ChapterConfig.MaxPartySize
		local canJoinFreshEmptyServer = activeCount == 0
			and phase == "Active"
			and not hasRunProgressed()
		local canJoinDuringGraceWindow = phase == "Active" and not evaluateRunInProgress()

		if partyHasRoom and (canJoinFreshEmptyServer or canJoinDuringGraceWindow) then
			if activeCount == 0 then
				runInProgress = false
				graceWindowDeadline = os.clock() + JOIN_GRACE_SECONDS
			end
			RunStateService.AddParticipant(userId)
		else
			RunStateService.AddSpectator(userId)
		end
	end

	if RunStateService.IsSpectator(userId) and player.Character ~= nil then
		onCharacterAdded(player, player.Character)
	end

	-- Re-send targeted snapshot after client bootstrap settles (prevents late-joiner race).
	task.delay(1.5, function()
		sendPartyStateToPlayer(player)
	end)
end

local function triggerSafeRestart(chapterId: Types.ChapterId)
	if restartGuard then
		return
	end
	restartGuard = true
	local ok, err = pcall(function()
		RunStateService.RestartRun(chapterId)
	end)
	restartGuard = false
	if not ok then
		warn(`[PartyLifecycleService] Auto-restart failed: {tostring(err)}`)
	end
end

local function handlePlayerRemoving(player: Player)
	local conn = playerConnections[player]
	if conn ~= nil then
		conn:Disconnect()
		playerConnections[player] = nil
	end

	RunStateService.RemovePlayer(player.UserId)

	local remainingParticipants = RunStateService.GetActiveParticipants()
	if #remainingParticipants > 0 then
		return
	end

	local currentChapter = RunStateService.GetChapterId()
	local waitingSpectators = RunStateService.GetSpectators()
	if #waitingSpectators > 0 then
		triggerSafeRestart(currentChapter)
	else
		runInProgress = false
		graceWindowDeadline = os.clock() + JOIN_GRACE_SECONDS
		if hasRunProgressed() then
			triggerSafeRestart(currentChapter)
		end
	end
end

local function startSpectatorContainmentLoop()
	task.spawn(function()
		while started do
			task.wait(SPECTATOR_GUARD_INTERVAL_SECONDS)

			local spectators = RunStateService.GetSpectators()
			if #spectators == 0 then
				continue
			end

			for _, userId in spectators do
				local player = Players:GetPlayerByUserId(userId)
				if player == nil then
					continue
				end
				local character = player.Character
				if character == nil or character.Parent == nil then
					continue
				end
				local rootPart = character:FindFirstChild("HumanoidRootPart")
				if rootPart == nil or not rootPart:IsA("BasePart") then
					continue
				end
				local distance = (rootPart.Position - SPECTATOR_PAD_POSITION).Magnitude
				if distance > SPECTATOR_DRIFT_LIMIT then
					moveCharacterToSpectatorPad(character)
				end
			end
		end
	end)
end

function PartyLifecycleService.Init()
	if initialized then
		return
	end
	initialized = true

	workspace:SetAttribute("PartyLifecycleManaged", true)
	ensureHoldingPlatform()
end

function PartyLifecycleService.Start()
	if not initialized then
		PartyLifecycleService.Init()
	end
	if started then
		return
	end
	started = true

	runInProgress = hasRunProgressed()
	graceWindowDeadline = os.clock() + JOIN_GRACE_SECONDS

	RunStateService.OnFlagSet:Connect(function(_flagId: string, _actorUserId: number?)
		runInProgress = true
	end)

	RunStateService.OnGateOpened:Connect(function(_gateId: string, _actorUserId: number?)
		runInProgress = true
	end)

	RunStateService.OnCheckpointReached:Connect(
		function(_userId: number, checkpointId: string, _isPartyBest: boolean)
			local initialCheckpoint = getInitialCheckpointForChapter(RunStateService.GetChapterId())
			if checkpointId ~= initialCheckpoint then
				runInProgress = true
			end
		end
	)

	RunStateService.OnRunReset:Connect(function(_runId: number, chapterId: Types.ChapterId)
		runInProgress = false
		graceWindowDeadline = os.clock() + JOIN_GRACE_SECONDS
		RunStateService.PromoteSpectators()
		reconcileAllPlayerPositions(chapterId)
	end)

	Players.PlayerAdded:Connect(handlePlayerAdded)
	Players.PlayerRemoving:Connect(handlePlayerRemoving)

	for _, player in Players:GetPlayers() do
		handlePlayerAdded(player)
	end

	-- Ensure every already-connected player receives their initial party snapshot.
	if #Players:GetPlayers() > 0 then
		RunStateService.BroadcastPartyState()
	end

	startSpectatorContainmentLoop()
end

function PartyLifecycleService.IsRunInProgress(): boolean
	return evaluateRunInProgress()
end

function PartyLifecycleService.GetSpectatorPadPosition(): Vector3
	return SPECTATOR_PAD_POSITION
end

return PartyLifecycleService
