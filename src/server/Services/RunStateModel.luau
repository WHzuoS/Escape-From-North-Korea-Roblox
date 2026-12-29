--!strict

export type ChapterId = string
export type RunPhase = "Active" | "Completed" | "Resetting"
export type EncounterState =
	"Idle"
	| "TelegraphCharge"
	| "LungeCharge"
	| "Recovery"
	| "StunnedOnGrate"
	| "Defeated"

export type EncounterSnapshot = {
	encounterId: string,
	state: EncounterState,
	hits: number,
	hitsRequired: number,
	activePlayerIds: { number },
}

export type RunState = {
	runId: number,
	chapterId: ChapterId,
	phase: RunPhase,
	startTime: number,
	endTime: number?,
	participants: { number },
	spectators: { number },
	openedGates: { [string]: boolean },
	partyFlags: { [string]: boolean },
	playerCheckpoints: { [number]: string },
	highestPartyCheckpoint: string,
	currentObjectiveId: string,
	activeEncounter: EncounterSnapshot?,
}

export type RunStateConfig = {
	DefaultChapter: string?,
	MaxPartySize: number?,
	Chapter1CheckpointOrder: { string }?,
	MansionCheckpointOrder: { string }?,
	CheckpointRank: { [string]: { [string]: number } }?,
	DefaultObjectiveByChapter: { [string]: string }?,
}

type InternalConfig = {
	defaultChapter: string,
	maxPartySize: number,
	checkpointOrderByChapter: { [string]: { string } },
	checkpointRankByChapter: { [string]: { [string]: number } },
	defaultObjectiveByChapter: { [string]: string },
}

local DEFAULT_CHAPTER1_ORDER: { string } = {
	"Opening",
	"Cell",
	"ControlRoom",
	"SecurityOffice",
	"SewerEntry",
	"SewerMid",
	"PreRat",
}

local DEFAULT_MANSION_ORDER: { string } = {
	"MansionStart",
	"MansionGallery",
	"MansionBedroom",
	"MansionCourtyard",
}

local DEFAULT_CHECKPOINT_RANKS: { [string]: { [string]: number } } = {
	Chapter1 = {
		Opening = 1,
		Cell = 2,
		ControlRoom = 3,
		SecurityOffice = 4,
		SewerEntry = 5,
		SewerMid = 6,
		PreRat = 7,
	},
	Mansion = {
		MansionStart = 1,
		MansionGallery = 2,
		MansionBedroom = 3,
		MansionCourtyard = 4,
	},
}

local DEFAULT_OBJECTIVES: { [string]: string } = {
	Chapter1 = "CollectComputerParts",
	Mansion = "StealUnderwear",
}

local function copyArray<T>(source: { T }): { T }
	return table.clone(source)
end

local function copyMap<K, V>(source: { [K]: V }): { [K]: V }
	return table.clone(source)
end

local function copyEncounter(snapshot: EncounterSnapshot?): EncounterSnapshot?
	if snapshot == nil then
		return nil
	end
	return {
		encounterId = snapshot.encounterId,
		state = snapshot.state,
		hits = snapshot.hits,
		hitsRequired = snapshot.hitsRequired,
		activePlayerIds = copyArray(snapshot.activePlayerIds),
	}
end

local function indexOf(list: { number }, target: number): number?
	for i, value in list do
		if value == target then
			return i
		end
	end
	return nil
end

local function buildRanksFromOrder(order: { string }): { [string]: number }
	local ranks: { [string]: number } = {}
	for index, checkpointId in order do
		ranks[checkpointId] = index
	end
	return ranks
end

local function buildOrderFromRanks(ranks: { [string]: number }): { string }
	local order: { string } = {}
	for checkpointId in ranks do
		table.insert(order, checkpointId)
	end
	table.sort(order, function(a: string, b: string): boolean
		local rankA = ranks[a]
		local rankB = ranks[b]
		if rankA ~= rankB then
			return rankA < rankB
		end
		return a < b
	end)
	return order
end

local function normalizeConfig(rawConfig: RunStateConfig?): InternalConfig
	local cfg: RunStateConfig = rawConfig or {}

	local checkpointOrderByChapter: { [string]: { string } } = {
		Chapter1 = copyArray(cfg.Chapter1CheckpointOrder or DEFAULT_CHAPTER1_ORDER),
		Mansion = copyArray(cfg.MansionCheckpointOrder or DEFAULT_MANSION_ORDER),
	}

	local checkpointRankByChapter: { [string]: { [string]: number } } = {}
	if cfg.CheckpointRank ~= nil then
		for chapterId, ranks in cfg.CheckpointRank do
			checkpointRankByChapter[chapterId] = copyMap(ranks)
			if checkpointOrderByChapter[chapterId] == nil then
				checkpointOrderByChapter[chapterId] = buildOrderFromRanks(ranks)
			end
		end
	else
		for chapterId, ranks in DEFAULT_CHECKPOINT_RANKS do
			checkpointRankByChapter[chapterId] = copyMap(ranks)
		end
	end

	for chapterId, order in checkpointOrderByChapter do
		if checkpointRankByChapter[chapterId] == nil then
			checkpointRankByChapter[chapterId] = buildRanksFromOrder(order)
		end
	end

	local defaultObjectiveByChapter: { [string]: string } = copyMap(DEFAULT_OBJECTIVES)
	if cfg.DefaultObjectiveByChapter ~= nil then
		for chapterId, objectiveId in cfg.DefaultObjectiveByChapter do
			defaultObjectiveByChapter[chapterId] = objectiveId
		end
	end

	local defaultChapter = cfg.DefaultChapter or "Chapter1"
	local maxPartySize = cfg.MaxPartySize or 5
	assert(maxPartySize >= 1, "MaxPartySize must be at least 1")
	assert(
		checkpointOrderByChapter[defaultChapter] ~= nil
			and #checkpointOrderByChapter[defaultChapter] > 0,
		`Unknown or empty checkpoint list for default chapter: {defaultChapter}`
	)

	return {
		defaultChapter = defaultChapter,
		maxPartySize = maxPartySize,
		checkpointOrderByChapter = checkpointOrderByChapter,
		checkpointRankByChapter = checkpointRankByChapter,
		defaultObjectiveByChapter = defaultObjectiveByChapter,
	}
end

local function getInitialCheckpoint(config: InternalConfig, chapterId: string): string
	local order = config.checkpointOrderByChapter[chapterId]
	assert(order ~= nil and #order > 0, `Unknown chapter: {chapterId}`)
	return order[1]
end

local function getDefaultObjective(config: InternalConfig, chapterId: string): string
	return config.defaultObjectiveByChapter[chapterId] or ""
end

local RunStateModel = {}
RunStateModel.__index = RunStateModel

export type RunStateModelImpl = typeof(setmetatable(
	{} :: {
		_config: InternalConfig,
		_nowFn: () -> number,
		_runId: number,
		_chapterId: ChapterId,
		_phase: RunPhase,
		_startTime: number,
		_endTime: number?,
		_participants: { number },
		_spectators: { number },
		_openedGates: { [string]: boolean },
		_partyFlags: { [string]: boolean },
		_playerCheckpoints: { [number]: string },
		_highestPartyCheckpoint: string,
		_currentObjectiveId: string,
		_activeEncounter: EncounterSnapshot?,
	},
	RunStateModel
))

function RunStateModel.new(config: RunStateConfig?, nowFn: (() -> number)?): RunStateModelImpl
	local internalConfig = normalizeConfig(config)
	local clockFn: () -> number = nowFn or os.clock
	local chapterId = internalConfig.defaultChapter
	local initialCheckpoint = getInitialCheckpoint(internalConfig, chapterId)
	local initialObjective = getDefaultObjective(internalConfig, chapterId)

	local self = {
		_config = internalConfig,
		_nowFn = clockFn,
		_runId = 1,
		_chapterId = chapterId,
		_phase = "Active" :: RunPhase,
		_startTime = clockFn(),
		_endTime = nil :: number?,
		_participants = {} :: { number },
		_spectators = {} :: { number },
		_openedGates = {} :: { [string]: boolean },
		_partyFlags = {} :: { [string]: boolean },
		_playerCheckpoints = {} :: { [number]: string },
		_highestPartyCheckpoint = initialCheckpoint,
		_currentObjectiveId = initialObjective,
		_activeEncounter = nil :: EncounterSnapshot?,
	}

	return setmetatable(self, RunStateModel)
end

function RunStateModel.GetState(self: RunStateModelImpl): RunState
	return {
		runId = self._runId,
		chapterId = self._chapterId,
		phase = self._phase,
		startTime = self._startTime,
		endTime = self._endTime,
		participants = copyArray(self._participants),
		spectators = copyArray(self._spectators),
		openedGates = copyMap(self._openedGates),
		partyFlags = copyMap(self._partyFlags),
		playerCheckpoints = copyMap(self._playerCheckpoints),
		highestPartyCheckpoint = self._highestPartyCheckpoint,
		currentObjectiveId = self._currentObjectiveId,
		activeEncounter = copyEncounter(self._activeEncounter),
	}
end

function RunStateModel.AddParticipant(self: RunStateModelImpl, userId: number): boolean
	if indexOf(self._participants, userId) ~= nil then
		return false
	end
	if #self._participants >= self._config.maxPartySize then
		return false
	end

	local spectatorIndex = indexOf(self._spectators, userId)
	if spectatorIndex ~= nil then
		table.remove(self._spectators, spectatorIndex)
	end

	table.insert(self._participants, userId)
	if self._playerCheckpoints[userId] == nil then
		self._playerCheckpoints[userId] = getInitialCheckpoint(self._config, self._chapterId)
	end
	return true
end

function RunStateModel.AddSpectator(self: RunStateModelImpl, userId: number): boolean
	if indexOf(self._participants, userId) ~= nil then
		return false
	end
	if indexOf(self._spectators, userId) ~= nil then
		return false
	end

	table.insert(self._spectators, userId)
	return true
end

function RunStateModel.RemovePlayer(self: RunStateModelImpl, userId: number): (boolean, boolean)
	local wasParticipant = false
	local wasSpectator = false

	local participantIndex = indexOf(self._participants, userId)
	if participantIndex ~= nil then
		table.remove(self._participants, participantIndex)
		wasParticipant = true
	end

	local spectatorIndex = indexOf(self._spectators, userId)
	if spectatorIndex ~= nil then
		table.remove(self._spectators, spectatorIndex)
		wasSpectator = true
	end

	self._playerCheckpoints[userId] = nil

	if self._activeEncounter ~= nil then
		local activeIds = self._activeEncounter.activePlayerIds
		local encounterIndex = indexOf(activeIds, userId)
		if encounterIndex ~= nil then
			table.remove(activeIds, encounterIndex)
		end
	end

	return wasParticipant, wasSpectator
end

function RunStateModel.PromoteSpectators(self: RunStateModelImpl): { number }
	local promoted: { number } = {}
	local initialCheckpoint = getInitialCheckpoint(self._config, self._chapterId)

	while #self._participants < self._config.maxPartySize and #self._spectators > 0 do
		local userId = table.remove(self._spectators, 1)
		if userId ~= nil and indexOf(self._participants, userId) == nil then
			table.insert(self._participants, userId)
			if self._playerCheckpoints[userId] == nil then
				self._playerCheckpoints[userId] = initialCheckpoint
			end
			table.insert(promoted, userId)
		end
	end

	return promoted
end

function RunStateModel.IsActiveParticipant(self: RunStateModelImpl, userId: number): boolean
	return indexOf(self._participants, userId) ~= nil
end

function RunStateModel.IsSpectator(self: RunStateModelImpl, userId: number): boolean
	return indexOf(self._spectators, userId) ~= nil
end

function RunStateModel.GetActiveParticipants(self: RunStateModelImpl): { number }
	return copyArray(self._participants)
end

function RunStateModel.GetSpectators(self: RunStateModelImpl): { number }
	return copyArray(self._spectators)
end

function RunStateModel.GetHighestPartyCheckpoint(self: RunStateModelImpl): string
	return self._highestPartyCheckpoint
end

function RunStateModel.SetPlayerCheckpoint(
	self: RunStateModelImpl,
	userId: number,
	checkpointId: string
): (boolean, boolean)
	local ranks = self._config.checkpointRankByChapter[self._chapterId]
	if ranks == nil then
		return false, false
	end

	local newRank = ranks[checkpointId]
	if newRank == nil then
		return false, false
	end

	local existingCheckpoint = self._playerCheckpoints[userId]
	local currentRank = if existingCheckpoint ~= nil then (ranks[existingCheckpoint] or 0) else 0
	if newRank <= currentRank then
		return false, false
	end

	self._playerCheckpoints[userId] = checkpointId

	local highestRank = ranks[self._highestPartyCheckpoint] or 0
	local updatedPartyBest = false
	if newRank > highestRank then
		self._highestPartyCheckpoint = checkpointId
		updatedPartyBest = true
	end

	return true, updatedPartyBest
end

function RunStateModel.GetPlayerCheckpoint(self: RunStateModelImpl, userId: number): string
	local existing = self._playerCheckpoints[userId]
	if existing ~= nil then
		return existing
	end
	return getInitialCheckpoint(self._config, self._chapterId)
end

function RunStateModel.UnlockGate(
	self: RunStateModelImpl,
	gateId: string,
	_actorUserId: number?
): boolean
	if self._phase ~= "Active" then
		return false
	end
	if self._openedGates[gateId] == true then
		return false
	end
	self._openedGates[gateId] = true
	return true
end

function RunStateModel.IsGateOpened(self: RunStateModelImpl, gateId: string): boolean
	return self._openedGates[gateId] == true
end

function RunStateModel.SetPartyFlag(
	self: RunStateModelImpl,
	flagId: string,
	_actorUserId: number?
): boolean
	if self._phase ~= "Active" then
		return false
	end
	if self._partyFlags[flagId] == true then
		return false
	end
	self._partyFlags[flagId] = true
	return true
end

function RunStateModel.GetPartyFlag(self: RunStateModelImpl, flagId: string): boolean
	return self._partyFlags[flagId] == true
end

function RunStateModel.SetObjective(self: RunStateModelImpl, objectiveId: string): boolean
	if self._currentObjectiveId == objectiveId then
		return false
	end
	self._currentObjectiveId = objectiveId
	return true
end

function RunStateModel.GetObjective(self: RunStateModelImpl): string
	return self._currentObjectiveId
end

function RunStateModel.UpdateEncounter(self: RunStateModelImpl, snapshot: EncounterSnapshot)
	self._activeEncounter = copyEncounter(snapshot)
end

function RunStateModel.ResetEncounter(self: RunStateModelImpl, encounterId: string?)
	if encounterId == nil then
		self._activeEncounter = nil
		return
	end

	if self._activeEncounter ~= nil and self._activeEncounter.encounterId == encounterId then
		self._activeEncounter = {
			encounterId = encounterId,
			state = "Idle",
			hits = 0,
			hitsRequired = self._activeEncounter.hitsRequired,
			activePlayerIds = {},
		}
	end
end

function RunStateModel.CompleteChapter(self: RunStateModelImpl): (boolean, number)
	if self._phase ~= "Active" then
		local existingClearTime = 0
		if self._endTime ~= nil then
			existingClearTime = math.max(0, self._endTime - self._startTime)
		end
		return false, existingClearTime
	end

	local now = self._nowFn()
	self._phase = "Completed"
	self._endTime = now
	local clearTime = math.max(0, now - self._startTime)
	return true, clearTime
end

function RunStateModel.RestartRun(
	self: RunStateModelImpl,
	chapterId: string?,
	existingPlayers: { number }?
): number
	local nextChapter = chapterId or self._chapterId
	local initialCheckpoint = getInitialCheckpoint(self._config, nextChapter)
	local initialObjective = getDefaultObjective(self._config, nextChapter)

	self._runId += 1
	self._chapterId = nextChapter
	self._phase = "Active"
	self._startTime = self._nowFn()
	self._endTime = nil
	self._openedGates = {}
	self._partyFlags = {}
	self._playerCheckpoints = {}
	self._highestPartyCheckpoint = initialCheckpoint
	self._currentObjectiveId = initialObjective
	self._activeEncounter = nil

	if existingPlayers ~= nil then
		self._participants = {}
		self._spectators = {}
		local seen: { [number]: boolean } = {}
		for _, userId in existingPlayers do
			if not seen[userId] then
				seen[userId] = true
				if #self._participants < self._config.maxPartySize then
					table.insert(self._participants, userId)
					self._playerCheckpoints[userId] = initialCheckpoint
				else
					table.insert(self._spectators, userId)
				end
			end
		end
	else
		for _, userId in self._participants do
			self._playerCheckpoints[userId] = initialCheckpoint
		end
		self:PromoteSpectators()
	end

	return self._runId
end

return RunStateModel
