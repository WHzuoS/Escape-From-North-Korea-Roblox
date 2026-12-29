--!strict

local ChapterConfig = require("../src/shared/ChapterConfig")
local GuardNavigation = require("../src/shared/GuardNavigation")
local RunStateModel = require("../src/server/Services/RunStateModel")

type EncounterState = RunStateModel.EncounterState

local function createFakeClock(initial: number): (() -> number, (delta: number) -> ())
	local now = initial
	local function getNow(): number
		return now
	end
	local function advance(delta: number)
		now += delta
	end
	return getNow, advance
end

local function assertArrayEquals(actual: { number }, expected: { number }, label: string)
	assert(#actual == #expected, `{label}: expected length {#expected}, got {#actual}`)
	for i, value in expected do
		assert(actual[i] == value, `{label}[{i}]: expected {value}, got {tostring(actual[i])}`)
	end
end

local function getCheckpointRank(chapterId: string, checkpointId: string): number
	local chapterRanks = ChapterConfig.CheckpointRank[chapterId]
	if chapterRanks == nil then
		return 0
	end
	return chapterRanks[checkpointId] or 0
end

-- Pure-Luau mirror of CoopRecoveryService's checkpoint catch-up policy.
local function resolveCatchUpCheckpoint(
	model: RunStateModel.RunStateModelImpl,
	userId: number
): (string, boolean)
	local state = model:GetState()
	local ownCheckpoint = model:GetPlayerCheckpoint(userId)
	local partyBest = model:GetHighestPartyCheckpoint()
	local ownRank = getCheckpointRank(state.chapterId, ownCheckpoint)
	local partyRank = getCheckpointRank(state.chapterId, partyBest)
	if partyRank > ownRank then
		local updated = model:SetPlayerCheckpoint(userId, partyBest)
		return partyBest, updated
	end
	return ownCheckpoint, false
end

-- Pure-Luau mirror of RatBossService + CoopRecoveryService encounter invariants.
local function shouldTriggerBossWipe(
	state: EncounterState,
	remainingParticipants: number,
	remainingArenaPlayers: number
): boolean
	if state == "Idle" or state == "Defeated" then
		return false
	end
	return remainingParticipants <= 0 or remainingArenaPlayers <= 0
end

local function removeId(list: { number }, target: number): boolean
	local idx = table.find(list, target)
	if idx ~= nil then
		table.remove(list, idx)
		return true
	end
	return false
end

local function createBossSimulator(model: RunStateModel.RunStateModelImpl)
	local sim = {}

	function sim.StartEncounter(playerIds: { number })
		model:UpdateEncounter({
			encounterId = "RatBoss",
			state = "TelegraphCharge",
			hits = 0,
			hitsRequired = ChapterConfig.RatHitsRequired,
			activePlayerIds = table.clone(playerIds),
		})
	end

	function sim.EnterRecovery()
		local current = model:GetState().activeEncounter
		assert(current ~= nil, "Expected active encounter")
		current.state = "Recovery"
		model:UpdateEncounter(current)
	end

	function sim.TryLure(actorUserId: number): boolean
		local current = model:GetState().activeEncounter
		if current == nil or current.state ~= "Recovery" then
			return false
		end
		current.hits = math.min(current.hitsRequired, current.hits + 1)
		current.state = "StunnedOnGrate"
		model:UpdateEncounter(current)
		if current.hits >= current.hitsRequired then
			current.state = "Defeated"
			model:UpdateEncounter(current)
			model:SetPartyFlag(ChapterConfig.Flags.RatDefeated, actorUserId)
			model:UnlockGate(ChapterConfig.Gates.RatExitGate, actorUserId)
			model:SetObjective("ReachSewerExit")
		end
		return true
	end

	function sim.HitPlayer(userId: number): boolean
		local current = model:GetState().activeEncounter
		if current == nil or current.state == "Idle" or current.state == "Defeated" then
			return false
		end
		local removed = removeId(current.activePlayerIds, userId)
		if not removed then
			return false
		end
		model:UpdateEncounter(current)

		local activeParticipants = #model:GetActiveParticipants()
		if shouldTriggerBossWipe(current.state, activeParticipants, #current.activePlayerIds) then
			model:ResetEncounter("RatBoss")
			return true
		end
		return false
	end

	return sim
end

return {
	["5 players simultaneously grabbing flags and unlocking gates succeed exactly once each"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)
		local players = { 101, 102, 103, 104, 105 }
		for _, userId in players do
			assert(model:AddParticipant(userId) == true, `Expected player {userId} to join`)
		end

		local interactions: { { kind: string, id: string } } = {
			{ kind = "flag", id = ChapterConfig.Flags.HasComputerMonitor },
			{ kind = "flag", id = ChapterConfig.Flags.HasComputerKeyboard },
			{ kind = "flag", id = ChapterConfig.Flags.HasComputerTower },
			{ kind = "flag", id = ChapterConfig.Flags.HasComputerAntenna },
			{ kind = "flag", id = ChapterConfig.Flags.ComputerAssembled },
			{ kind = "flag", id = ChapterConfig.Flags.OpeningMessageSent },
			{ kind = "flag", id = ChapterConfig.Flags.HasShard },
			{ kind = "gate", id = ChapterConfig.Gates.CellDoor },
			{ kind = "flag", id = ChapterConfig.Flags.LaserOverridePressed },
			{ kind = "gate", id = ChapterConfig.Gates.GarageDoor },
			{ kind = "flag", id = ChapterConfig.Flags.HasShovel },
			{ kind = "gate", id = ChapterConfig.Gates.DigShaft },
			{ kind = "gate", id = ChapterConfig.Gates.SewerGrate },
			{ kind = "flag", id = ChapterConfig.Flags.MansionKeycardStolen },
		}

		for _, action in interactions do
			local successCount = 0
			local failureCount = 0
			for _, userId in players do
				local ok = if action.kind == "flag"
					then model:SetPartyFlag(action.id, userId)
					else model:UnlockGate(action.id, userId)
				if ok then
					successCount += 1
				else
					failureCount += 1
				end
			end

			assert(
				successCount == 1,
				`{action.kind}:{action.id} expected exactly 1 success, got {successCount}`
			)
			assert(
				failureCount == 4,
				`{action.kind}:{action.id} expected exactly 4 rejections, got {failureCount}`
			)

			if action.kind == "flag" then
				assert(
					model:GetPartyFlag(action.id) == true,
					`Flag {action.id} must remain true after concurrent calls`
				)
			else
				assert(
					model:IsGateOpened(action.id) == true,
					`Gate {action.id} must remain open after concurrent calls`
				)
			end
		end
	end,

	["individual respawn during active RatBoss keeps encounter live and preserves hits"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)
		local boss = createBossSimulator(model)

		for _, userId in { 1, 2, 3 } do
			model:AddParticipant(userId)
			model:SetPlayerCheckpoint(userId, "PreRat")
		end

		boss.StartEncounter({ 1, 2, 3 })
		boss.EnterRecovery()

		-- Simultaneous plushie squeak burst during Recovery: only 1 succeeds.
		local lureResults = {
			boss.TryLure(1),
			boss.TryLure(2),
			boss.TryLure(3),
		}
		local lureWins = 0
		for _, didWin in lureResults do
			if didWin then
				lureWins += 1
			end
		end
		assert(lureWins == 1, `Expected 1 lure hit per Recovery window, got {lureWins}`)

		-- Player 2 gets hit and respawns at PreRat while 1 and 3 remain in arena.
		local didWipe = boss.HitPlayer(2)
		assert(didWipe == false, "Individual hit with 2 players remaining must not wipe boss")

		local encounter = model:GetState().activeEncounter
		assert(encounter ~= nil, "Encounter must remain active")
		assert(encounter.state == "StunnedOnGrate", "Encounter state must stay live")
		assert(encounter.hits == 1, `Expected hits = 1 preserved, got {encounter.hits}`)
		assertArrayEquals(encounter.activePlayerIds, { 1, 3 }, "Remaining arena players")

		local respawnCheckpoint = resolveCatchUpCheckpoint(model, 2)
		assert(respawnCheckpoint == "PreRat", "Hit player respawns at PreRat")

		-- Remaining players finish hits 2 and 3 cleanly.
		boss.EnterRecovery()
		assert(boss.TryLure(1) == true, "Hit 2 should succeed")
		boss.EnterRecovery()
		assert(boss.TryLure(3) == true, "Hit 3 should defeat rat")

		local finished = model:GetState().activeEncounter
		assert(finished ~= nil and finished.state == "Defeated", "Boss should be Defeated")
		assert(model:GetPartyFlag(ChapterConfig.Flags.RatDefeated) == true, "RatDefeated set")
		assert(model:IsGateOpened(ChapterConfig.Gates.RatExitGate) == true, "RatExitGate opened")
	end,

	["full party wipe during boss cleanly resets encounter state and hits for retry"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)
		local boss = createBossSimulator(model)

		for _, userId in { 10, 20, 30 } do
			model:AddParticipant(userId)
			model:SetPlayerCheckpoint(userId, "PreRat")
		end

		boss.StartEncounter({ 10, 20, 30 })
		boss.EnterRecovery()
		assert(boss.TryLure(10) == true, "Land hit 1 before wipe")
		boss.EnterRecovery()
		assert(boss.TryLure(20) == true, "Land hit 2 before wipe")

		-- Sequential/simultaneous hits knock out all 3 players.
		assert(boss.HitPlayer(10) == false, "1st hit leaves 2 players")
		assert(boss.HitPlayer(20) == false, "2nd hit leaves 1 player")
		assert(boss.HitPlayer(30) == true, "3rd hit wipes party and resets encounter")

		local wiped = model:GetState().activeEncounter
		assert(
			wiped ~= nil,
			"Encounter snapshot should remain with Idle state after ResetEncounter"
		)
		assert(wiped.encounterId == "RatBoss", "EncounterId preserved")
		assert(wiped.state == "Idle", `Expected Idle after wipe, got {wiped.state}`)
		assert(wiped.hits == 0, `Expected hits reset to 0 after wipe, got {wiped.hits}`)
		assert(wiped.hitsRequired == ChapterConfig.RatHitsRequired, "hitsRequired preserved")
		assert(#wiped.activePlayerIds == 0, "Expected 0 activePlayerIds after wipe")
		assert(
			model:IsGateOpened(ChapterConfig.Gates.RatExitGate) == false,
			"RatExitGate must stay locked after wipe"
		)
		assert(
			model:GetPartyFlag(ChapterConfig.Flags.RatDefeated) == false,
			"RatDefeated must stay false after wipe"
		)

		-- Party retries cleanly without getting stuck.
		boss.StartEncounter({ 10, 20, 30 })
		for hit = 1, ChapterConfig.RatHitsRequired do
			boss.EnterRecovery()
			assert(boss.TryLure(10) == true, `Retry hit {hit} should succeed`)
		end
		assert(model:GetPartyFlag(ChapterConfig.Flags.RatDefeated) == true, "Retry defeats rat")
		assert(model:IsGateOpened(ChapterConfig.Gates.RatExitGate) == true, "Retry opens exit gate")
	end,

	["mid-run player departure preserves flags and opened gates so remaining players finish"] = function()
		local nowFn, advance = createFakeClock(50)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		model:AddParticipant(1)
		model:AddParticipant(2)
		model:AddParticipant(3)

		-- Player 1 picks up key items and unlocks gates, then disconnects immediately.
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.OpeningMessageSent, 1) == true,
			"OpeningMessageSent should succeed"
		)
		model:SetPlayerCheckpoint(1, "Cell")
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasShard, 1) == true,
			"HasShard pickup should succeed"
		)
		assert(
			model:UnlockGate(ChapterConfig.Gates.CellDoor, 1) == true,
			"CellDoor unlock should succeed"
		)
		model:SetPlayerCheckpoint(1, "ControlRoom")
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasShovel, 1) == true,
			"HasShovel pickup should succeed"
		)
		assert(
			model:UnlockGate(ChapterConfig.Gates.SewerGrate, 1) == true,
			"SewerGrate unlock should succeed"
		)
		model:SetPlayerCheckpoint(1, "PreRat")

		local wasParticipant, wasSpectator = model:RemovePlayer(1)
		assert(wasParticipant == true and wasSpectator == false, "Player 1 removed as participant")
		assert(model:IsActiveParticipant(1) == false, "Player 1 no longer active")
		assertArrayEquals(model:GetActiveParticipants(), { 2, 3 }, "Remaining participants")

		-- Progression state must stay completely intact.
		assert(model:GetPartyFlag(ChapterConfig.Flags.HasShard) == true, "HasShard preserved")
		assert(model:GetPartyFlag(ChapterConfig.Flags.HasShovel) == true, "HasShovel preserved")
		assert(model:IsGateOpened(ChapterConfig.Gates.CellDoor) == true, "CellDoor stays open")
		assert(model:IsGateOpened(ChapterConfig.Gates.SewerGrate) == true, "SewerGrate stays open")
		assert(
			model:GetHighestPartyCheckpoint() == "PreRat",
			"Party best checkpoint preserved after carrier disconnect"
		)

		-- Remaining players catch up, defeat rat, and finish Chapter 1.
		local cp2, updated2 = resolveCatchUpCheckpoint(model, 2)
		assert(cp2 == "PreRat" and updated2 == true, "Player 2 catches up to PreRat")
		local boss = createBossSimulator(model)
		boss.StartEncounter({ 2, 3 })
		for _ = 1, ChapterConfig.RatHitsRequired do
			boss.EnterRecovery()
			assert(boss.TryLure(2) == true, "Remaining player should land lure hit")
		end

		advance(125)
		local completed, clearTime = model:CompleteChapter()
		assert(completed == true, "Remaining players must complete Chapter 1 cleanly")
		assert(clearTime == 125, `Expected clearTime = 125, got {clearTime}`)
		assert(model:GetState().phase == "Completed", "Phase should be Completed")
	end,

	["checkpoint catch-up is monotonic and 6th late joiner promotes cleanly on RestartRun"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		for userId = 1, 5 do
			assert(model:AddParticipant(userId) == true, `Player {userId} should join`)
		end
		-- 6th player joins mid-run as spectator.
		assert(model:AddParticipant(6) == false, "6th player cannot bypass MaxPartySize")
		assert(model:AddSpectator(6) == true, "6th player joins as spectator")
		assert(model:IsSpectator(6) == true, "Player 6 must be spectator")

		-- Party advances to PreRat while player 3 stays back at Cell.
		model:SetPlayerCheckpoint(3, "Cell")
		local _, becameBest = model:SetPlayerCheckpoint(1, "PreRat")
		assert(becameBest == true, "Player 1 sets party best to PreRat")

		-- Slower player catches up monotonically without regressing party best.
		local resolved3, caughtUp3 = resolveCatchUpCheckpoint(model, 3)
		assert(resolved3 == "PreRat" and caughtUp3 == true, "Player 3 should advance to PreRat")
		assert(model:GetPlayerCheckpoint(3) == "PreRat", "Player 3 checkpoint updated")
		assert(model:GetHighestPartyCheckpoint() == "PreRat", "Party best unchanged")

		-- Calling catch-up again when already at party best is a strict no-op.
		local resolvedAgain, caughtUpAgain = resolveCatchUpCheckpoint(model, 3)
		assert(
			resolvedAgain == "PreRat" and caughtUpAgain == false,
			"Repeated catch-up at party best must be a no-op"
		)

		-- Attempting to regress player 3 back to Cell fails.
		local regressed, regressedBest = model:SetPlayerCheckpoint(3, "Cell")
		assert(regressed == false and regressedBest == false, "Cannot regress checkpoint")

		-- Player 2 drops out, opening a slot; RestartRun promotes spectator 6 cleanly.
		model:RemovePlayer(2)
		local newRunId = model:RestartRun(ChapterConfig.Chapters.Chapter1)
		assert(newRunId == 2, "RestartRun increments runId")
		assert(model:IsActiveParticipant(6) == true, "Spectator 6 promoted on RestartRun")
		assert(model:IsSpectator(6) == false, "Player 6 no longer spectator")
		assertArrayEquals(model:GetActiveParticipants(), { 1, 3, 4, 5, 6 }, "Promoted party lineup")
		assert(#model:GetSpectators() == 0, "No waiting spectators remain")
		assert(model:GetHighestPartyCheckpoint() == "Opening", "Checkpoint resets on RestartRun")
	end,

	["zero-participant full disconnect resets encounter and leaves next run clean"] = function()
		local nowFn, advance = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)
		local boss = createBossSimulator(model)

		for userId = 1, 5 do
			model:AddParticipant(userId)
		end

		model:SetPartyFlag(ChapterConfig.Flags.HasShard, 1)
		model:UnlockGate(ChapterConfig.Gates.CellDoor, 1)
		model:SetPartyFlag(ChapterConfig.Flags.HasShovel, 2)
		model:UnlockGate(ChapterConfig.Gates.SewerGrate, 2)
		model:SetPlayerCheckpoint(3, "PreRat")
		boss.StartEncounter({ 1, 2, 3, 4, 5 })
		boss.EnterRecovery()
		boss.TryLure(3)

		-- All 5 players disconnect one by one mid-boss.
		for userId = 1, 5 do
			local wasParticipant = model:RemovePlayer(userId)
			assert(wasParticipant == true, `Player {userId} was participant`)
			local enc = model:GetState().activeEncounter
			assert(enc ~= nil, "Encounter snapshot still inspectable while disconnecting")
			local remainingCount = #model:GetActiveParticipants()
			if shouldTriggerBossWipe(enc.state, remainingCount, #enc.activePlayerIds) then
				model:ResetEncounter("RatBoss")
			end
		end

		assert(#model:GetActiveParticipants() == 0, "0 active participants remain")
		assert(#model:GetSpectators() == 0, "0 spectators remain")

		local afterAllLeave = model:GetState().activeEncounter
		assert(afterAllLeave ~= nil and afterAllLeave.state == "Idle", "Boss reset to Idle")
		assert(afterAllLeave.hits == 0, "Boss hits reset to 0")
		assert(#afterAllLeave.activePlayerIds == 0, "Boss arena empty")

		-- Fresh party restarts the server cleanly.
		advance(30)
		local nextRunId = model:RestartRun(ChapterConfig.Chapters.Chapter1, { 201, 202 })
		assert(nextRunId == 2, "RestartRun increments runId after empty server")
		local fresh = model:GetState()
		assert(fresh.phase == "Active", "Fresh run is Active")
		assert(fresh.highestPartyCheckpoint == "Opening", "Fresh checkpoint is Opening")
		assert(fresh.activeEncounter == nil, "Fresh encounter is nil")
		assert(next(fresh.partyFlags) == nil, "Fresh partyFlags empty")
		assert(next(fresh.openedGates) == nil, "Fresh openedGates empty")
		assertArrayEquals(fresh.participants, { 201, 202 }, "Fresh participants joined")
		assert(fresh.currentObjectiveId == "CollectComputerParts", "Fresh objective restored")
	end,

	["vertical stealth isolates Floor 1 guard from Floor 2 teammate while catching Floor 1 player"] = function()
		local f1MinY, f1MaxY = 0, 18
		local f2MinY, f2MaxY = 22, 40

		local floor1PlayerY = 3.0
		local floor2PlayerY = 25.0

		assert(
			GuardNavigation.IsWithinVerticalBand(floor1PlayerY, f1MinY, f1MaxY, 0.5) == true,
			"Floor 1 player must be detectable by Floor 1 guard"
		)
		assert(
			GuardNavigation.IsWithinVerticalBand(floor2PlayerY, f1MinY, f1MaxY, 0.5) == false,
			"Floor 2 player directly overhead must NOT be detectable by Floor 1 guard"
		)
		assert(
			GuardNavigation.IsWithinVerticalBand(floor2PlayerY, f2MinY, f2MaxY, 0.5) == true,
			"Floor 2 player must be detectable by Floor 2 guard"
		)
		assert(
			GuardNavigation.IsWithinVerticalBand(floor1PlayerY, f2MinY, f2MaxY, 0.5) == false,
			"Floor 1 player directly underneath must NOT be detectable by Floor 2 guard"
		)
	end,

	["late joiner catches up monotonically through ControlRoom, SecurityOffice, and SewerEntry"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)
		model:AddParticipant(1)
		model:AddParticipant(2)

		for _, cp in { "ControlRoom", "SecurityOffice", "SewerEntry" } do
			model:SetPlayerCheckpoint(1, cp)
			local resolved, updated = resolveCatchUpCheckpoint(model, 2)
			assert(resolved == cp and updated == true, `Expected player 2 catch-up to {cp}`)
			assert(model:GetPlayerCheckpoint(2) == cp, `Player 2 checkpoint must be {cp}`)
		end
	end,
}
