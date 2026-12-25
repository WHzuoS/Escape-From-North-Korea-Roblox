--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local RunStateService = require(script.Parent:WaitForChild("RunStateService"))
local RespawnService = require(script.Parent:WaitForChild("RespawnService"))

type RunMetrics = {
	runId: number,
	chapterId: Types.ChapterId,
	startTime: number,
	partySize: number,
	inputTypes: { [number]: Types.InputTypeLabel },
	timeToCell: number?,
	timeToGuardCorridor: number?,
	deathsByReason: { [string]: number },
	respawnDurations: { number },
	timeToFirstPlushieSqueak: number?,
	totalClearTime: number?,
	lastCheckpointReached: Types.CheckpointId,
}

local MAX_HISTORY_ENTRIES = 20

local VALID_INPUT_TYPES: { [string]: Types.InputTypeLabel } = {
	Touch = "Touch",
	Desktop = "Desktop",
	Gamepad = "Gamepad",
	Unknown = "Unknown",
}

local PlaytestTelemetryService = {
	Priority = 50,
}

local initialized = false
local started = false

local knownInputTypesByUserId: { [number]: Types.InputTypeLabel } = {}
local summaryHistory: { Types.TelemetrySummary } = {}
local lastSummary: Types.TelemetrySummary? = nil

local currentMetrics: RunMetrics? = nil
local currentRunLogged = false
local currentRunHasActivity = false

local plushieConnected = false

local function getInitialCheckpoint(chapterId: Types.ChapterId): Types.CheckpointId
	if chapterId == ChapterConfig.Chapters.Mansion then
		return ChapterConfig.MansionCheckpointOrder[1] :: Types.CheckpointId
	end
	return ChapterConfig.Chapter1CheckpointOrder[1] :: Types.CheckpointId
end

local function normalizeInputType(raw: any): Types.InputTypeLabel
	if type(raw) == "string" then
		local mapped = VALID_INPUT_TYPES[raw]
		if mapped ~= nil then
			return mapped
		end
	end
	return "Unknown"
end

local function snapshotCurrentInputTypes(): { [number]: Types.InputTypeLabel }
	local copy: { [number]: Types.InputTypeLabel } = {}
	for _, player in Players:GetPlayers() do
		local label = knownInputTypesByUserId[player.UserId]
		if label ~= nil then
			copy[player.UserId] = label
		end
	end
	return copy
end

local function createFreshMetrics(
	runId: number,
	chapterId: Types.ChapterId,
	startTime: number
): RunMetrics
	local activeCount = #RunStateService.GetActiveParticipants()
	return {
		runId = runId,
		chapterId = chapterId,
		startTime = startTime,
		partySize = activeCount,
		inputTypes = snapshotCurrentInputTypes(),
		timeToCell = nil,
		timeToGuardCorridor = nil,
		deathsByReason = {},
		respawnDurations = {},
		timeToFirstPlushieSqueak = nil,
		totalClearTime = nil,
		lastCheckpointReached = getInitialCheckpoint(chapterId),
	}
end

local function ensureMetrics(): RunMetrics
	if currentMetrics == nil then
		currentMetrics = createFreshMetrics(
			RunStateService.GetRunId(),
			RunStateService.GetChapterId(),
			RunStateService.GetStartTime()
		)
		currentRunLogged = false
		currentRunHasActivity = currentMetrics.partySize > 0
	end
	return currentMetrics :: RunMetrics
end

local function elapsedSinceRunStart(metrics: RunMetrics): number
	return math.max(0, os.clock() - metrics.startTime)
end

local function getCheckpointRank(chapterId: Types.ChapterId, checkpointId: string): number
	local chapterRanks = ChapterConfig.CheckpointRank[chapterId]
	if chapterRanks == nil then
		return 0
	end
	return chapterRanks[checkpointId] or 0
end

local function cloneSummary(metrics: RunMetrics): Types.TelemetrySummary
	return {
		runId = metrics.runId,
		chapterId = metrics.chapterId,
		partySize = metrics.partySize,
		inputTypes = table.clone(metrics.inputTypes),
		timeToCell = metrics.timeToCell,
		timeToGuardCorridor = metrics.timeToGuardCorridor,
		deathsByReason = table.clone(metrics.deathsByReason),
		respawnDurations = table.clone(metrics.respawnDurations),
		timeToFirstPlushieSqueak = metrics.timeToFirstPlushieSqueak,
		totalClearTime = metrics.totalClearTime,
		lastCheckpointReached = metrics.lastCheckpointReached,
	}
end

local function cacheSummary(summary: Types.TelemetrySummary)
	lastSummary = summary
	table.insert(summaryHistory, summary)
	if #summaryHistory > MAX_HISTORY_ENTRIES then
		table.remove(summaryHistory, 1)
	end
end

local function formatSeconds(seconds: number?): string
	if seconds == nil then
		return "n/a"
	end
	return string.format("%.2fs", seconds)
end

function PlaytestTelemetryService.FormatSummary(summary: Types.TelemetrySummary): string
	local totalDeaths = 0
	local deathParts: { string } = {}
	local reasons: { string } = {}
	for reason, count in summary.deathsByReason do
		totalDeaths += count
		table.insert(reasons, reason)
	end
	table.sort(reasons)
	for _, reason in reasons do
		table.insert(deathParts, `{reason}={summary.deathsByReason[reason]}`)
	end
	local deathsText = if #deathParts > 0 then table.concat(deathParts, ", ") else "none"

	local respawnStats = "n/a"
	if #summary.respawnDurations > 0 then
		local sum = 0
		local maxDur = 0
		for _, dur in summary.respawnDurations do
			sum += dur
			if dur > maxDur then
				maxDur = dur
			end
		end
		local avgDur = sum / #summary.respawnDurations
		local target = ChapterConfig.MaxRespawnRestoreSeconds
		local verdict = if maxDur <= target then "OK" else "EXCEEDED"
		respawnStats = string.format(
			"avg=%.2fs max=%.2fs (target <=%.1fs %s)",
			avgDur,
			maxDur,
			target,
			verdict
		)
	end

	local inputCounts: { [string]: number } = {
		Touch = 0,
		Desktop = 0,
		Gamepad = 0,
		Unknown = 0,
	}
	local reportedCount = 0
	for _, label in summary.inputTypes do
		local key = VALID_INPUT_TYPES[label] or "Unknown"
		inputCounts[key] += 1
		reportedCount += 1
	end
	local inputText = if reportedCount > 0
		then `Touch={inputCounts.Touch} Desktop={inputCounts.Desktop} Gamepad={inputCounts.Gamepad} Unknown={inputCounts.Unknown}`
		else "none reported"

	local clearStatus = if summary.totalClearTime ~= nil
		then formatSeconds(summary.totalClearTime)
		else "incomplete"

	local cellStatus = if summary.timeToCell ~= nil
		then string.format(
			"%.2fs (target <=%ds %s)",
			summary.timeToCell,
			ChapterConfig.OpeningTargetSeconds,
			if summary.timeToCell <= ChapterConfig.OpeningTargetSeconds then "OK" else "SLOW"
		)
		else "n/a"

	local lines = {
		`=== [PlaytestTelemetry] Run #{summary.runId} ({summary.chapterId}) ===`,
		`  Party & Input Mix : maxPartySize={summary.partySize} | {inputText}`,
		`  Start Clarity     : timeToCell={cellStatus} | timeToGuardCorridor={formatSeconds(
			summary.timeToGuardCorridor
		)}`,
		`  Respawn Fairness  : deaths={totalDeaths} ({deathsText}) | respawn={respawnStats}`,
		`  Rat Readability   : timeToFirstPlushieSqueak={formatSeconds(
			summary.timeToFirstPlushieSqueak
		)}`,
		`  Clear & Progress  : totalClearTime={clearStatus} | lastCheckpoint={summary.lastCheckpointReached}`,
	}
	return table.concat(lines, "\n")
end

local function logAndCacheCurrentRun(reasonTag: string)
	local metrics = ensureMetrics()
	local summary = cloneSummary(metrics)
	cacheSummary(summary)
	currentRunLogged = true
	print(`[PlaytestTelemetry] ({reasonTag})\n{PlaytestTelemetryService.FormatSummary(summary)}`)
end

local function connectPlushieSignal()
	if plushieConnected then
		return
	end

	local serverRoot = script.Parent.Parent
	local chaptersFolder = serverRoot:FindFirstChild("Chapters")
	local chapter1Folder = if chaptersFolder ~= nil
		then chaptersFolder:FindFirstChild("Chapter1")
		else nil
	local plushieModule = if chapter1Folder ~= nil
		then chapter1Folder:FindFirstChild("PlushieGrateMechanic")
		else nil

	if plushieModule == nil or not plushieModule:IsA("ModuleScript") then
		return
	end

	local ok, modOrErr = pcall(function()
		return (require :: any)(plushieModule)
	end)
	if not ok then
		warn(
			`[PlaytestTelemetryService] Failed to require PlushieGrateMechanic: {tostring(modOrErr)}`
		)
		return
	end

	if type(modOrErr) == "table" and modOrErr.OnPlushieSqueak ~= nil then
		plushieConnected = true
		modOrErr.OnPlushieSqueak:Connect(
			function(_actorUserId: number, _didLure: boolean, _resultReason: string)
				local metrics = ensureMetrics()
				currentRunHasActivity = true
				if metrics.timeToFirstPlushieSqueak == nil then
					metrics.timeToFirstPlushieSqueak = elapsedSinceRunStart(metrics)
				end
			end
		)
	end
end

function PlaytestTelemetryService.GetCurrentSummary(): Types.TelemetrySummary
	return cloneSummary(ensureMetrics())
end

function PlaytestTelemetryService.GetLastSummary(): Types.TelemetrySummary?
	if lastSummary == nil then
		return nil
	end
	return {
		runId = lastSummary.runId,
		chapterId = lastSummary.chapterId,
		partySize = lastSummary.partySize,
		inputTypes = table.clone(lastSummary.inputTypes),
		timeToCell = lastSummary.timeToCell,
		timeToGuardCorridor = lastSummary.timeToGuardCorridor,
		deathsByReason = table.clone(lastSummary.deathsByReason),
		respawnDurations = table.clone(lastSummary.respawnDurations),
		timeToFirstPlushieSqueak = lastSummary.timeToFirstPlushieSqueak,
		totalClearTime = lastSummary.totalClearTime,
		lastCheckpointReached = lastSummary.lastCheckpointReached,
	}
end

function PlaytestTelemetryService.Init()
	if initialized then
		return
	end
	initialized = true

	ensureMetrics()

	RunStateService.OnCheckpointReached:Connect(
		function(_userId: number, checkpointId: string, _isPartyBest: boolean)
			local metrics = ensureMetrics()
			currentRunHasActivity = true

			local currentRank = getCheckpointRank(metrics.chapterId, metrics.lastCheckpointReached)
			local newRank = getCheckpointRank(metrics.chapterId, checkpointId)
			if newRank > currentRank then
				metrics.lastCheckpointReached = checkpointId :: Types.CheckpointId
			end

			if checkpointId == "Cell" and metrics.timeToCell == nil then
				metrics.timeToCell = elapsedSinceRunStart(metrics)
			end
		end
	)

	RunStateService.OnGateOpened:Connect(function(gateId: string, _actorUserId: number?)
		local metrics = ensureMetrics()
		currentRunHasActivity = true

		if gateId == ChapterConfig.Gates.CellDoor and metrics.timeToGuardCorridor == nil then
			metrics.timeToGuardCorridor = elapsedSinceRunStart(metrics)
		end
	end)

	RunStateService.OnPartyChanged:Connect(
		function(participants: { number }, _spectators: { number })
			local metrics = ensureMetrics()
			if #participants > metrics.partySize then
				metrics.partySize = #participants
			end
			if #participants > 0 then
				currentRunHasActivity = true
			end
		end
	)

	RunStateService.OnChapterCompleted:Connect(
		function(_chapterId: Types.ChapterId, clearTime: number, _runId: number)
			local metrics = ensureMetrics()
			currentRunHasActivity = true
			metrics.totalClearTime = clearTime
			logAndCacheCurrentRun("ChapterCompleted")
		end
	)

	RunStateService.OnRunReset:Connect(function(newRunId: number, nextChapterId: Types.ChapterId)
		if currentMetrics ~= nil and not currentRunLogged and currentRunHasActivity then
			logAndCacheCurrentRun("RunAbandonedOnReset")
		end

		currentMetrics = createFreshMetrics(newRunId, nextChapterId, RunStateService.GetStartTime())
		currentRunLogged = false
		currentRunHasActivity = (currentMetrics :: RunMetrics).partySize > 0
	end)

	RespawnService.OnPlayerRespawned:Connect(
		function(
			userId: number,
			reason: Types.FailureReason,
			durationSeconds: number,
			_checkpointId: string
		)
			local metrics = ensureMetrics()
			currentRunHasActivity = true

			local reasonKey = tostring(reason)
			metrics.deathsByReason[reasonKey] = (metrics.deathsByReason[reasonKey] or 0) + 1
			table.insert(metrics.respawnDurations, durationSeconds)

			if durationSeconds > ChapterConfig.MaxRespawnRestoreSeconds then
				warn(
					string.format(
						"[PlaytestTelemetry] Respawn exceeded target for user %d (%s): %.2fs > %.1fs",
						userId,
						reasonKey,
						durationSeconds,
						ChapterConfig.MaxRespawnRestoreSeconds
					)
				)
			end
		end
	)

	Remotes.GetEvent(Remotes.Names.ReportInputType).OnServerEvent
		:Connect(function(player: Player, rawInputType: any)
			local label = normalizeInputType(rawInputType)
			knownInputTypesByUserId[player.UserId] = label
			local metrics = ensureMetrics()
			metrics.inputTypes[player.UserId] = label
		end)

	Players.PlayerRemoving:Connect(function(leavingPlayer: Player)
		local remainingPlayers = 0
		for _, player in Players:GetPlayers() do
			if player ~= leavingPlayer then
				remainingPlayers += 1
			end
		end

		if
			remainingPlayers == 0
			and currentMetrics ~= nil
			and not currentRunLogged
			and currentRunHasActivity
			and RunStateService.GetPhase() == "Active"
		then
			logAndCacheCurrentRun("LastPlayerLeft")
		end

		knownInputTypesByUserId[leavingPlayer.UserId] = nil
	end)
end

function PlaytestTelemetryService.Start()
	if not initialized then
		PlaytestTelemetryService.Init()
	end
	if started then
		return
	end
	started = true

	connectPlushieSignal()
end

return PlaytestTelemetryService
