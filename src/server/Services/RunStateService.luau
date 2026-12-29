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

local RunStateModel = require(script.Parent:WaitForChild("RunStateModel"))

export type PlayerOrUserId = Player | number

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
}

local function createSignal<T...>(): Signal<T...>
	local listeners: { (T...) -> () } = {}

	local signal = {} :: any

	function signal.Connect(_self: any, fn: (T...) -> ()): Connection
		table.insert(listeners, fn)
		local connection: Connection = {
			Connected = true,
			Disconnect = function(self: Connection)
				if not self.Connected then
					return
				end
				self.Connected = false
				local idx = table.find(listeners, fn)
				if idx ~= nil then
					table.remove(listeners, idx)
				end
			end,
		}
		return connection
	end

	function signal.Fire(_self: any, ...: T...)
		local snapshot = table.clone(listeners)
		for _, fn in snapshot do
			local ok, err = pcall(fn, ...)
			if not ok then
				warn(`[RunStateService] Signal listener error: {tostring(err)}`)
			end
		end
	end

	return signal :: Signal<T...>
end

local function resolveUserId(playerOrUserId: PlayerOrUserId): number
	if typeof(playerOrUserId) == "Instance" then
		assert(playerOrUserId:IsA("Player"), "Expected a Player Instance or numeric userId")
		return playerOrUserId.UserId
	end
	assert(type(playerOrUserId) == "number", "Expected a Player Instance or numeric userId")
	return playerOrUserId
end

local function resolveOptionalUserId(actor: PlayerOrUserId?): number?
	if actor == nil then
		return nil
	end
	return resolveUserId(actor)
end

local function getInstanceSpawnCFrame(instance: Instance): CFrame?
	if instance:IsA("BasePart") then
		return instance.CFrame + Vector3.new(0, 3, 0)
	elseif instance:IsA("Model") then
		return instance:GetPivot() + Vector3.new(0, 3, 0)
	end
	return nil
end

local function findTaggedTarget(tagName: string, checkpointId: string, chapterId: string): Instance?
	local tagged = CollectionService:GetTagged(tagName)
	local chapterFallback: Instance? = nil
	local idFallback: Instance? = nil

	for _, instance in tagged do
		local idAttr = instance:GetAttribute(Tags.Attributes.Id)
		local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
		local matchesChapter = (chapterAttr == nil or chapterAttr == chapterId)
		local matchesId = (idAttr == checkpointId)

		if matchesId and matchesChapter then
			return instance
		elseif matchesId and idFallback == nil then
			idFallback = instance
		elseif matchesChapter and chapterFallback == nil then
			chapterFallback = instance
		end
	end

	return idFallback or chapterFallback or tagged[1]
end

local OnGateOpened: Signal<string, number?> = createSignal()
local OnFlagSet: Signal<string, number?> = createSignal()
local OnCheckpointReached: Signal<number, string, boolean> = createSignal()
local OnRunReset: Signal<number, Types.ChapterId> = createSignal()
local OnEncounterReset: Signal<string?> = createSignal()
local OnChapterCompleted: Signal<Types.ChapterId, number, number> = createSignal()
local OnObjectiveChanged: Signal<string, string, Types.ChapterId> = createSignal()
local OnPartyChanged: Signal<{ number }, { number }> = createSignal()

local RunStateService = {
	Priority = 1,

	OnGateOpened = OnGateOpened,
	OnFlagSet = OnFlagSet,
	OnCheckpointReached = OnCheckpointReached,
	OnRunReset = OnRunReset,
	OnEncounterReset = OnEncounterReset,
	OnChapterCompleted = OnChapterCompleted,
	OnObjectiveChanged = OnObjectiveChanged,
	OnPartyChanged = OnPartyChanged,
}

local _model: RunStateModel.RunStateModelImpl? = nil
local _respawnHandler: ((player: Player, reason: Types.FailureReason) -> ())? = nil
local _bossOwnsRatGate: boolean = false

local function getModel(): RunStateModel.RunStateModelImpl
	if _model == nil then
		RunStateService.Init()
	end
	assert(_model ~= nil, "RunStateService model failed to initialize")
	return _model
end

local function broadcastObjective(objectiveId: string, chapterId: Types.ChapterId)
	local text = Strings.GetObjective(objectiveId)
	local payload: Types.ObjectivePayload = {
		objectiveId = objectiveId,
		text = text,
		chapterId = chapterId,
	}
	OnObjectiveChanged:Fire(objectiveId, text, chapterId)
	Remotes.GetEvent(Remotes.Names.ObjectiveChanged):FireAllClients(payload)
end

local function findFallbackCheckpointCFrame(checkpointId: string, chapterId: string): CFrame?
	local checkpointTarget = findTaggedTarget(Tags.Names.Checkpoint, checkpointId, chapterId)
	if checkpointTarget ~= nil then
		local cf = getInstanceSpawnCFrame(checkpointTarget)
		if cf ~= nil then
			return cf
		end
	end

	local spawnTarget = findTaggedTarget(Tags.Names.SpawnPoint, checkpointId, chapterId)
	if spawnTarget ~= nil then
		local cf = getInstanceSpawnCFrame(spawnTarget)
		if cf ~= nil then
			return cf
		end
	end

	return nil
end

function RunStateService.Init()
	Remotes.EnsureRemotes()
	if _model == nil then
		_model = RunStateModel.new(ChapterConfig, os.clock)
	end
end

function RunStateService.GetState(): Types.RunState
	return getModel():GetState() :: any
end

function RunStateService.GetRunId(): number
	return getModel():GetState().runId
end

function RunStateService.GetChapterId(): Types.ChapterId
	return getModel():GetState().chapterId :: Types.ChapterId
end

function RunStateService.GetPhase(): Types.RunPhase
	return getModel():GetState().phase :: Types.RunPhase
end

function RunStateService.GetStartTime(): number
	return getModel():GetState().startTime
end

function RunStateService.BroadcastPartyState()
	local model = getModel()
	local state = model:GetState()
	local remote = Remotes.GetEvent(Remotes.Names.PartyStateChanged)

	for _, player in Players:GetPlayers() do
		local payload: Types.PartyStatePayload = {
			runId = state.runId,
			chapterId = state.chapterId :: Types.ChapterId,
			phase = state.phase :: Types.RunPhase,
			participants = state.participants,
			spectators = state.spectators,
			isLocalSpectator = model:IsSpectator(player.UserId),
			maxPartySize = ChapterConfig.MaxPartySize,
		}
		remote:FireClient(player, payload)
	end
end

function RunStateService.AddParticipant(playerOrUserId: PlayerOrUserId): boolean
	local model = getModel()
	local userId = resolveUserId(playerOrUserId)
	local added = model:AddParticipant(userId)
	if added then
		OnPartyChanged:Fire(model:GetActiveParticipants(), model:GetSpectators())
		RunStateService.BroadcastPartyState()
	end
	return added
end

function RunStateService.AddSpectator(playerOrUserId: PlayerOrUserId): boolean
	local model = getModel()
	local userId = resolveUserId(playerOrUserId)
	local added = model:AddSpectator(userId)
	if added then
		OnPartyChanged:Fire(model:GetActiveParticipants(), model:GetSpectators())
		RunStateService.BroadcastPartyState()
	end
	return added
end

function RunStateService.RemovePlayer(playerOrUserId: PlayerOrUserId): (boolean, boolean)
	local model = getModel()
	local userId = resolveUserId(playerOrUserId)
	local wasParticipant, wasSpectator = model:RemovePlayer(userId)
	if wasParticipant or wasSpectator then
		OnPartyChanged:Fire(model:GetActiveParticipants(), model:GetSpectators())
		RunStateService.BroadcastPartyState()
	end
	return wasParticipant, wasSpectator
end

function RunStateService.PromoteSpectators(): { number }
	local model = getModel()
	local promoted = model:PromoteSpectators()
	if #promoted > 0 then
		OnPartyChanged:Fire(model:GetActiveParticipants(), model:GetSpectators())
		RunStateService.BroadcastPartyState()
	end
	return promoted
end

function RunStateService.IsActiveParticipant(playerOrUserId: PlayerOrUserId): boolean
	return getModel():IsActiveParticipant(resolveUserId(playerOrUserId))
end

function RunStateService.IsSpectator(playerOrUserId: PlayerOrUserId): boolean
	return getModel():IsSpectator(resolveUserId(playerOrUserId))
end

function RunStateService.GetActiveParticipants(): { number }
	return getModel():GetActiveParticipants()
end

function RunStateService.GetSpectators(): { number }
	return getModel():GetSpectators()
end

function RunStateService.GetActivePlayers(): { Player }
	local model = getModel()
	local activePlayers: { Player } = {}
	for _, userId in model:GetActiveParticipants() do
		local player = Players:GetPlayerByUserId(userId)
		if player ~= nil then
			table.insert(activePlayers, player)
		end
	end
	return activePlayers
end

function RunStateService.SetPlayerCheckpoint(
	playerOrUserId: PlayerOrUserId,
	checkpointId: string,
	silent: boolean?
): (boolean, boolean)
	local model = getModel()
	local userId = resolveUserId(playerOrUserId)
	local updatedPlayer, updatedPartyBest = model:SetPlayerCheckpoint(userId, checkpointId)

	if updatedPlayer then
		OnCheckpointReached:Fire(userId, checkpointId, updatedPartyBest)

		if silent ~= true then
			local payload: Types.CheckpointPayload = {
				checkpointId = checkpointId :: Types.CheckpointId,
				userId = userId,
				isPartyBest = updatedPartyBest,
			}
			local remote = Remotes.GetEvent(Remotes.Names.CheckpointReached)
			if updatedPartyBest then
				remote:FireAllClients(payload)
			else
				local player = Players:GetPlayerByUserId(userId)
				if player ~= nil then
					remote:FireClient(player, payload)
				end
			end
		end
	end

	return updatedPlayer, updatedPartyBest
end

function RunStateService.GetPlayerCheckpoint(playerOrUserId: PlayerOrUserId): string
	return getModel():GetPlayerCheckpoint(resolveUserId(playerOrUserId))
end

function RunStateService.GetHighestPartyCheckpoint(): string
	return getModel():GetHighestPartyCheckpoint()
end

function RunStateService.UnlockGate(gateId: string, actorPlayerOrUserId: PlayerOrUserId?): boolean
	local model = getModel()
	local actorUserId = resolveOptionalUserId(actorPlayerOrUserId)
	local opened = model:UnlockGate(gateId, actorUserId)
	if opened then
		OnGateOpened:Fire(gateId, actorUserId)
	end
	return opened
end

function RunStateService.IsGateOpened(gateId: string): boolean
	return getModel():IsGateOpened(gateId)
end

function RunStateService.SetPartyFlag(flagId: string, actorPlayerOrUserId: PlayerOrUserId?): boolean
	local model = getModel()
	local actorUserId = resolveOptionalUserId(actorPlayerOrUserId)
	local didSet = model:SetPartyFlag(flagId, actorUserId)
	if didSet then
		OnFlagSet:Fire(flagId, actorUserId)
	end
	return didSet
end

function RunStateService.GetPartyFlag(flagId: string): boolean
	return getModel():GetPartyFlag(flagId)
end

function RunStateService.SetObjective(objectiveId: string): boolean
	local model = getModel()
	local changed = model:SetObjective(objectiveId)
	if changed then
		broadcastObjective(objectiveId, model:GetState().chapterId :: Types.ChapterId)
	end
	return changed
end

function RunStateService.GetObjective(): string
	return getModel():GetObjective()
end

function RunStateService.UpdateEncounter(snapshot: Types.EncounterSnapshot)
	local model = getModel()
	model:UpdateEncounter(snapshot)
	local stored = model:GetState().activeEncounter
	Remotes.GetEvent(Remotes.Names.EncounterStateChanged):FireAllClients(stored)
end

function RunStateService.ResetEncounter(encounterId: string?)
	local model = getModel()
	model:ResetEncounter(encounterId)
	OnEncounterReset:Fire(encounterId)
	local stored = model:GetState().activeEncounter
	Remotes.GetEvent(Remotes.Names.EncounterStateChanged):FireAllClients(stored)
end

function RunStateService.CompleteChapter(): (boolean, number)
	local model = getModel()
	local didComplete, clearTime = model:CompleteChapter()
	if didComplete then
		local state = model:GetState()
		local chapterId = state.chapterId :: Types.ChapterId
		local runId = state.runId
		OnChapterCompleted:Fire(chapterId, clearTime, runId)

		local payload: Types.ChapterCompletedPayload = {
			chapterId = chapterId,
			clearTime = clearTime,
			runId = runId,
		}
		Remotes.GetEvent(Remotes.Names.ChapterCompleted):FireAllClients(payload)
	end
	return didComplete, clearTime
end

function RunStateService.RestartRun(chapterId: Types.ChapterId?): number
	local model = getModel()
	local existingUserIds: { number } = {}
	for _, player in Players:GetPlayers() do
		table.insert(existingUserIds, player.UserId)
	end

	local newRunId = model:RestartRun(chapterId, existingUserIds)
	local state = model:GetState()
	local nextChapterId = state.chapterId :: Types.ChapterId

	OnRunReset:Fire(newRunId, nextChapterId)
	broadcastObjective(state.currentObjectiveId, nextChapterId)
	OnPartyChanged:Fire(state.participants, state.spectators)
	RunStateService.BroadcastPartyState()
	Remotes.GetEvent(Remotes.Names.EncounterStateChanged):FireAllClients(nil)

	return newRunId
end

function RunStateService.SendNarrativeCue(payload: Types.CuePayload, targetPlayer: Player?)
	local remote = Remotes.GetEvent(Remotes.Names.NarrativeCue)
	if targetPlayer ~= nil then
		remote:FireClient(targetPlayer, payload)
	else
		remote:FireAllClients(payload)
	end
end

function RunStateService.RegisterRespawnHandler(fn: (
	player: Player,
	reason: Types.FailureReason
) -> ())
	_respawnHandler = fn
end

function RunStateService.RespawnPlayerAtCheckpoint(player: Player, reason: Types.FailureReason)
	if _respawnHandler ~= nil then
		_respawnHandler(player, reason)
		return
	end

	local model = getModel()
	local checkpointId = model:GetPlayerCheckpoint(player.UserId)
	local chapterId = model:GetState().chapterId
	local targetCFrame = findFallbackCheckpointCFrame(checkpointId, chapterId)

	local character = player.Character
	if targetCFrame ~= nil and character ~= nil then
		character:PivotTo(targetCFrame)
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if rootPart ~= nil and rootPart:IsA("BasePart") then
			rootPart.AssemblyLinearVelocity = Vector3.zero
			rootPart.AssemblyAngularVelocity = Vector3.zero
		end
	end

	local failureInfo = Strings.Failures[reason]
	local payload: Types.FailurePayload = {
		reason = reason,
		title = if failureInfo ~= nil then failureInfo.title else tostring(reason),
		detail = if failureInfo ~= nil then failureInfo.detail else "",
		icon = if failureInfo ~= nil then failureInfo.icon else "hazard",
		restoreSeconds = math.min(
			ChapterConfig.MaxRespawnRestoreSeconds,
			ChapterConfig.RespawnFreezeSeconds
		),
	}
	Remotes.GetEvent(Remotes.Names.FailureFeedback):FireClient(player, payload)
end

function RunStateService.SetBossOwnsRatGate(owned: boolean)
	_bossOwnsRatGate = owned
end

function RunStateService.DoesBossOwnRatGate(): boolean
	return _bossOwnsRatGate
end

return RunStateService
