--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local RespawnService = require(script.Parent:WaitForChild("RespawnService"))
local RunStateService = require(script.Parent:WaitForChild("RunStateService"))

type RatBossApi = {
	GetState: () -> Types.EncounterState,
	GetActiveArenaPlayerIds: () -> { number },
	TriggerWipeReset: () -> (),
}

local CATCH_UP_DEBOUNCE_SECONDS = 2.0
local SPAWN_VERTICAL_OFFSET = Vector3.new(0, 4, 0)
local MAX_FAN_OUT_OFFSET = 1.5
local ARENA_EXIT_MARGIN = 1.0
local RAT_ENCOUNTER_ID = "RatBoss"

local CoopRecoveryService = {
	Priority = 20,
}

local initialized = false
local started = false
local wipeCheckInFlight = false

local ratBossService: RatBossApi? = nil
local lastCatchUpAtByUserId: { [number]: number } = {}

local catchUpRemoteConn: RBXScriptConnection? = nil
local playerRemovingConn: RBXScriptConnection? = nil
local encounterResetConn: RunStateService.Connection? = nil
local runResetConn: RunStateService.Connection? = nil

local function getCheckpointRank(chapterId: string, checkpointId: string): number
	local chapterRanks = ChapterConfig.CheckpointRank[chapterId]
	if chapterRanks == nil then
		return 0
	end
	return chapterRanks[checkpointId] or 0
end

function CoopRecoveryService.GetCatchUpCooldownSeconds(): number
	return CATCH_UP_DEBOUNCE_SECONDS
end

function CoopRecoveryService.ResolveBestCheckpoint(
	chapterId: string,
	playerCheckpoint: string,
	partyHighestCheckpoint: string
): (string, boolean)
	local playerRank = getCheckpointRank(chapterId, playerCheckpoint)
	local partyRank = getCheckpointRank(chapterId, partyHighestCheckpoint)
	if partyRank > playerRank then
		return partyHighestCheckpoint, true
	end
	return playerCheckpoint, false
end

function CoopRecoveryService.ShouldAllowCatchUpTeleport(
	chapterId: string,
	playerCheckpoint: string,
	partyHighestCheckpoint: string
): boolean
	local playerRank = getCheckpointRank(chapterId, playerCheckpoint)
	local partyRank = getCheckpointRank(chapterId, partyHighestCheckpoint)
	return partyRank > playerRank
end

function CoopRecoveryService.ShouldTriggerBossWipe(
	bossState: Types.EncounterState,
	remainingParticipantCount: number,
	remainingArenaPlayerCount: number
): boolean
	if bossState == "Idle" or bossState == "Defeated" then
		return false
	end
	return remainingParticipantCount <= 0 or remainingArenaPlayerCount <= 0
end

local function loadRatBossService(): RatBossApi?
	if ratBossService ~= nil then
		return ratBossService
	end

	local serverRoot = script.Parent.Parent
	local chaptersFolder = serverRoot:FindFirstChild("Chapters")
	local chapter1Folder = if chaptersFolder ~= nil
		then chaptersFolder:FindFirstChild("Chapter1")
		else nil
	local ratModule = if chapter1Folder ~= nil
		then chapter1Folder:FindFirstChild("RatBossService")
		else nil

	if ratModule == nil or not ratModule:IsA("ModuleScript") then
		return nil
	end

	local ok, result = pcall(function()
		return (require :: any)(ratModule)
	end)
	if
		ok
		and type(result) == "table"
		and type(result.GetState) == "function"
		and type(result.TriggerWipeReset) == "function"
		and type(result.GetActiveArenaPlayerIds) == "function"
	then
		ratBossService = result :: RatBossApi
	elseif not ok then
		warn(`[CoopRecoveryService] Failed to require RatBossService: {tostring(result)}`)
	end

	return ratBossService
end

local function findTaggedPad(tagName: string, chapterId: string, checkpointId: string?): Instance?
	local tagged = CollectionService:GetTagged(tagName)
	local chapterFallback: Instance? = nil

	for _, instance in tagged do
		local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= chapterId then
			continue
		end

		if checkpointId ~= nil then
			local idAttr = instance:GetAttribute(Tags.Attributes.Id)
			if idAttr == checkpointId then
				return instance
			end
		elseif chapterFallback == nil then
			chapterFallback = instance
		end
	end

	return chapterFallback
end

local function getPadCFrameAndRadius(instance: Instance): (CFrame?, number)
	if instance:IsA("BasePart") then
		local minAxis = math.min(instance.Size.X, instance.Size.Z)
		local safeRadius = math.clamp(minAxis * 0.5 - 1.5, 0, MAX_FAN_OUT_OFFSET)
		return instance.CFrame + SPAWN_VERTICAL_OFFSET, safeRadius
	elseif instance:IsA("Model") then
		return instance:GetPivot() + SPAWN_VERTICAL_OFFSET, MAX_FAN_OUT_OFFSET
	end
	return nil, 0
end

local function computeFanOutOffset(userId: number, maxRadius: number): Vector3
	if maxRadius <= 0 then
		return Vector3.zero
	end

	local participants = RunStateService.GetActiveParticipants()
	local count = #participants
	if count <= 1 then
		return Vector3.zero
	end

	local index = table.find(participants, userId)
	if index == nil then
		return Vector3.zero
	end

	local angle = ((index - 1) / count) * math.pi * 2
	return Vector3.new(math.cos(angle) * maxRadius, 0, math.sin(angle) * maxRadius)
end

local function resolveCheckpointCFrame(
	userId: number,
	chapterId: string,
	checkpointId: string
): CFrame?
	local targetPad = findTaggedPad(Tags.Names.Checkpoint, chapterId, checkpointId)
	if targetPad == nil then
		targetPad = findTaggedPad(Tags.Names.SpawnPoint, chapterId, nil)
	end
	if targetPad == nil then
		targetPad = findTaggedPad(Tags.Names.Checkpoint, chapterId, nil)
	end
	if targetPad == nil then
		return nil
	end

	local baseCFrame, safeRadius = getPadCFrameAndRadius(targetPad)
	if baseCFrame == nil then
		return nil
	end

	local offset = computeFanOutOffset(userId, safeRadius)
	return baseCFrame * CFrame.new(offset)
end

local function isPositionInRatArena(pos: Vector3): boolean
	for _, inst in CollectionService:GetTagged(Tags.Names.RatArena) do
		if inst:IsA("BasePart") then
			local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
			if chapterAttr == nil or chapterAttr == ChapterConfig.Chapters.Chapter1 then
				local center = inst.Position
				local halfSize = inst.Size * 0.5
				local floorY = center.Y - halfSize.Y
				local dx = math.abs(pos.X - center.X)
				local dz = math.abs(pos.Z - center.Z)
				local dy = pos.Y - floorY
				if
					dx <= (halfSize.X + ARENA_EXIT_MARGIN)
					and dz <= (halfSize.Z + ARENA_EXIT_MARGIN)
					and dy >= -2
					and dy <= (halfSize.Y * 2 + 2)
				then
					return true
				end
			end
		end
	end
	return false
end

local function isPlayerLiveActiveParticipant(player: Player, excludedUserId: number?): boolean
	local userId = player.UserId
	if excludedUserId ~= nil and userId == excludedUserId then
		return false
	end
	if player.Parent == nil then
		return false
	end
	if not RunStateService.IsActiveParticipant(userId) then
		return false
	end
	if RunStateService.IsSpectator(userId) then
		return false
	end
	if RespawnService.IsPlayerRespawning(userId) then
		return false
	end

	local character = player.Character
	if character == nil or character.Parent == nil then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart == nil or not rootPart:IsA("BasePart") then
		return false
	end
	return true
end

local function countRemainingParticipants(excludedUserId: number?): number
	local count = 0
	for _, userId in RunStateService.GetActiveParticipants() do
		if excludedUserId == nil or userId ~= excludedUserId then
			local player = Players:GetPlayerByUserId(userId)
			if player ~= nil and player.Parent ~= nil then
				count += 1
			end
		end
	end
	return count
end

local function countRemainingArenaPlayers(boss: RatBossApi, excludedUserId: number?): number
	local trackedOk, trackedIds = pcall(boss.GetActiveArenaPlayerIds)
	local count = 0
	local counted: { [number]: boolean } = {}

	if trackedOk and type(trackedIds) == "table" then
		for _, userId in trackedIds do
			if type(userId) == "number" and not counted[userId] then
				local player = Players:GetPlayerByUserId(userId)
				if player ~= nil and isPlayerLiveActiveParticipant(player, excludedUserId) then
					local character = player.Character
					local rootPart = if character ~= nil
						then character:FindFirstChild("HumanoidRootPart")
						else nil
					if rootPart ~= nil and rootPart:IsA("BasePart") then
						if isPositionInRatArena(rootPart.Position) then
							counted[userId] = true
							count += 1
						end
					end
				end
			end
		end
	end

	if count > 0 then
		return count
	end

	-- Cross-check workspace RatArena bounds in case activeArenaPlayers is transiently stale.
	for _, player in Players:GetPlayers() do
		local userId = player.UserId
		if counted[userId] then
			continue
		end
		if isPlayerLiveActiveParticipant(player, excludedUserId) then
			local character = player.Character
			local rootPart = if character ~= nil
				then character:FindFirstChild("HumanoidRootPart")
				else nil
			if rootPart ~= nil and rootPart:IsA("BasePart") then
				if isPositionInRatArena(rootPart.Position) then
					counted[userId] = true
					count += 1
				end
			end
		end
	end

	return count
end

local function evaluateBossWipeSafety(reason: string, excludedUserId: number?, forceReset: boolean?)
	if wipeCheckInFlight then
		return
	end

	local boss = loadRatBossService()
	if boss == nil then
		return
	end

	local stateOk, bossState = pcall(boss.GetState)
	if not stateOk then
		warn(`[CoopRecoveryService] Failed reading boss state ({reason}): {tostring(bossState)}`)
		return
	end

	if bossState == "Idle" or bossState == "Defeated" then
		return
	end

	local shouldReset = forceReset == true
	if not shouldReset then
		local remainingParticipants = countRemainingParticipants(excludedUserId)
		local remainingArenaPlayers = if remainingParticipants > 0
			then countRemainingArenaPlayers(boss, excludedUserId)
			else 0
		shouldReset = CoopRecoveryService.ShouldTriggerBossWipe(
			bossState,
			remainingParticipants,
			remainingArenaPlayers
		)
	end

	if not shouldReset then
		return
	end

	wipeCheckInFlight = true
	local resetOk, resetErr = pcall(boss.TriggerWipeReset)
	wipeCheckInFlight = false

	if not resetOk then
		warn(`[CoopRecoveryService] Boss wipe reset failed ({reason}): {tostring(resetErr)}`)
	end
end

local function resolveCatchUpCheckpoint(
	player: Player,
	_reason: Types.FailureReason,
	defaultCheckpointId: string
): string?
	local userId = player.UserId
	if RunStateService.GetPhase() ~= "Active" then
		return defaultCheckpointId
	end
	if not RunStateService.IsActiveParticipant(userId) or RunStateService.IsSpectator(userId) then
		return defaultCheckpointId
	end

	local chapterId = RunStateService.GetChapterId()
	local ownCheckpoint = RunStateService.GetPlayerCheckpoint(userId)
	local baseCheckpoint, _ =
		CoopRecoveryService.ResolveBestCheckpoint(chapterId, defaultCheckpointId, ownCheckpoint)
	local partyBest = RunStateService.GetHighestPartyCheckpoint()

	local resolvedCheckpoint, caughtUp =
		CoopRecoveryService.ResolveBestCheckpoint(chapterId, baseCheckpoint, partyBest)
	if caughtUp then
		RunStateService.SetPlayerCheckpoint(userId, resolvedCheckpoint)
	end

	return resolvedCheckpoint
end

local function handleCatchUpTeleportRequest(player: Player)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent == nil then
		return
	end

	local userId = player.UserId
	local now = os.clock()
	local lastRequestAt = lastCatchUpAtByUserId[userId]
	if lastRequestAt ~= nil and (now - lastRequestAt) < CATCH_UP_DEBOUNCE_SECONDS then
		return
	end
	lastCatchUpAtByUserId[userId] = now

	if RunStateService.GetPhase() ~= "Active" then
		return
	end
	if not RunStateService.IsActiveParticipant(userId) or RunStateService.IsSpectator(userId) then
		return
	end
	if RespawnService.IsPlayerRespawning(userId) then
		return
	end

	local chapterId = RunStateService.GetChapterId()
	local currentCheckpoint = RunStateService.GetPlayerCheckpoint(userId)
	local partyBest = RunStateService.GetHighestPartyCheckpoint()
	if
		not CoopRecoveryService.ShouldAllowCatchUpTeleport(chapterId, currentCheckpoint, partyBest)
	then
		return
	end

	local character = player.Character
	if character == nil or character.Parent == nil then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if
		humanoid == nil
		or humanoid.Health <= 0
		or rootPart == nil
		or not rootPart:IsA("BasePart")
	then
		return
	end

	local targetCFrame = resolveCheckpointCFrame(userId, chapterId, partyBest)
	if targetCFrame == nil then
		warn(`[CoopRecoveryService] Missing Checkpoint pad for catch-up: {chapterId}/{partyBest}`)
		return
	end

	character:PivotTo(targetCFrame)
	rootPart.Anchored = false
	rootPart.AssemblyLinearVelocity = Vector3.zero
	rootPart.AssemblyAngularVelocity = Vector3.zero
	humanoid.PlatformStand = false
	humanoid.Sit = false
	humanoid.Health = humanoid.MaxHealth

	local updated = RunStateService.SetPlayerCheckpoint(userId, partyBest)
	if updated then
		RunStateService.SendNarrativeCue({
			id = "CatchUpTeleport",
			speaker = Strings.Characters.System,
			title = Strings.UI.CheckpointReached,
			message = "Caught up with your party!",
			icon = "checkpoint",
			shape = "circle",
			colorHex = "#34D399",
			duration = 2.0,
		}, player)
	end
end

local function onPlayerRemoving(player: Player)
	local userId = player.UserId
	lastCatchUpAtByUserId[userId] = nil

	evaluateBossWipeSafety("PlayerRemoving", userId, false)

	-- Re-check deferred after PartyLifecycleService / RatBossService finish their removing hooks.
	task.defer(function()
		evaluateBossWipeSafety("PlayerRemovingDeferred", nil, false)
	end)
end

local function onEncounterReset(encounterId: string?)
	if encounterId ~= nil and encounterId ~= RAT_ENCOUNTER_ID then
		return
	end
	if wipeCheckInFlight then
		return
	end

	-- If encounter state was cleared/reset externally while boss stayed active, resync it.
	evaluateBossWipeSafety("EncounterResetDesync", nil, true)
end

local function onRunReset(_runId: number, _chapterId: Types.ChapterId)
	table.clear(lastCatchUpAtByUserId)

	task.defer(function()
		evaluateBossWipeSafety("RunResetDeferred", nil, false)
	end)
end

function CoopRecoveryService.Init()
	if initialized then
		return
	end
	initialized = true

	RespawnService.SetRespawnHook(resolveCatchUpCheckpoint)
end

function CoopRecoveryService.Start()
	if not initialized then
		CoopRecoveryService.Init()
	end
	if started then
		return
	end
	started = true

	RespawnService.SetRespawnHook(resolveCatchUpCheckpoint)
	loadRatBossService()

	if catchUpRemoteConn == nil then
		catchUpRemoteConn = Remotes.GetEvent(Remotes.Names.RequestCatchUpTeleport).OnServerEvent
			:Connect(handleCatchUpTeleportRequest)
	end

	if playerRemovingConn == nil then
		playerRemovingConn = Players.PlayerRemoving:Connect(onPlayerRemoving)
	end

	if encounterResetConn == nil then
		encounterResetConn = RunStateService.OnEncounterReset:Connect(onEncounterReset)
	end

	if runResetConn == nil then
		runResetConn = RunStateService.OnRunReset:Connect(onRunReset)
	end
end

return CoopRecoveryService
