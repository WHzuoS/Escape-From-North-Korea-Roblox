--!strict

local ChapterConfig = require("../src/shared/ChapterConfig")
local RunStateModel = require("../src/server/Services/RunStateModel")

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

return {
	["initializes with defaults matching ChapterConfig and returns defensive state snapshots"] = function()
		local nowFn = createFakeClock(100)
		local model = RunStateModel.new(nil, nowFn)
		local state = model:GetState()

		assert(state.runId == 1, "Expected initial runId = 1")
		assert(state.chapterId == "Chapter1", "Expected initial chapterId = Chapter1")
		assert(state.phase == "Active", "Expected initial phase = Active")
		assert(state.startTime == 100, "Expected startTime from injected clock")
		assert(state.endTime == nil, "Expected endTime = nil")
		assert(#state.participants == 0, "Expected no participants initially")
		assert(#state.spectators == 0, "Expected no spectators initially")
		assert(state.highestPartyCheckpoint == "Opening", "Expected Opening checkpoint")
		assert(
			state.currentObjectiveId == "CollectComputerParts",
			"Expected CollectComputerParts objective"
		)
		assert(state.activeEncounter == nil, "Expected nil activeEncounter")

		-- Mutate snapshot and verify internal state is untouched.
		table.insert(state.participants, 999)
		state.openedGates["CellDoor"] = true
		state.partyFlags["HasShard"] = true
		state.playerCheckpoints[999] = "PreRat"

		local fresh = model:GetState()
		assert(#fresh.participants == 0, "Internal participants mutated via snapshot")
		assert(not fresh.openedGates["CellDoor"], "Internal openedGates mutated via snapshot")
		assert(not fresh.partyFlags["HasShard"], "Internal partyFlags mutated via snapshot")
		assert(
			fresh.playerCheckpoints[999] == nil,
			"Internal playerCheckpoints mutated via snapshot"
		)
	end,

	["UnlockGate and SetPartyFlag are strictly idempotent and blocked outside Active phase"] = function()
		local nowFn, advance = createFakeClock(10)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		-- Simulated simultaneous calls by two players.
		local gateFirst = model:UnlockGate(ChapterConfig.Gates.CellDoor, 1)
		local gateSecond = model:UnlockGate(ChapterConfig.Gates.CellDoor, 2)
		local gateThird = model:UnlockGate(ChapterConfig.Gates.CellDoor, 1)
		assert(gateFirst == true, "First UnlockGate must return true")
		assert(gateSecond == false, "Duplicate UnlockGate must return false")
		assert(gateThird == false, "Repeated UnlockGate must return false")
		assert(model:IsGateOpened(ChapterConfig.Gates.CellDoor) == true, "Gate must remain open")
		assert(
			model:IsGateOpened(ChapterConfig.Gates.SewerGrate) == false,
			"Unopened gate must be false"
		)

		local flagFirst = model:SetPartyFlag(ChapterConfig.Flags.HasShard, 1)
		local flagSecond = model:SetPartyFlag(ChapterConfig.Flags.HasShard, 2)
		assert(flagFirst == true, "First SetPartyFlag must return true")
		assert(flagSecond == false, "Duplicate SetPartyFlag must return false")
		assert(model:GetPartyFlag(ChapterConfig.Flags.HasShard) == true, "Flag must remain set")
		assert(
			model:GetPartyFlag(ChapterConfig.Flags.HasShovel) == false,
			"Unset flag must be false"
		)

		advance(42)
		local completed = model:CompleteChapter()
		assert(completed == true, "CompleteChapter must succeed once")

		assert(
			model:UnlockGate(ChapterConfig.Gates.SewerGrate, 1) == false,
			"UnlockGate must fail when phase ~= Active"
		)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasShovel, 1) == false,
			"SetPartyFlag must fail when phase ~= Active"
		)
		assert(model:IsGateOpened(ChapterConfig.Gates.SewerGrate) == false, "Gate must stay closed")
		assert(model:GetPartyFlag(ChapterConfig.Flags.HasShovel) == false, "Flag must stay unset")
	end,

	["checkpoints progress monotonically per player and track highestPartyCheckpoint"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		model:AddParticipant(101)
		model:AddParticipant(102)

		assert(model:GetPlayerCheckpoint(101) == "Opening", "New participant starts at Opening")
		assert(model:GetPlayerCheckpoint(999) == "Opening", "Unknown player defaults to Opening")
		assert(model:GetHighestPartyCheckpoint() == "Opening", "Initial party best is Opening")

		-- Setting same or invalid checkpoint is rejected.
		local updated, partyBest = model:SetPlayerCheckpoint(101, "Opening")
		assert(updated == false and partyBest == false, "Re-setting Opening must be a no-op")

		updated, partyBest = model:SetPlayerCheckpoint(101, "MansionStart")
		assert(
			updated == false and partyBest == false,
			"Checkpoint from other chapter must be rejected"
		)

		updated, partyBest = model:SetPlayerCheckpoint(101, "BogusCheckpoint")
		assert(updated == false and partyBest == false, "Unknown checkpoint must be rejected")

		-- Player 101 advances ahead to ControlRoom.
		updated, partyBest = model:SetPlayerCheckpoint(101, "ControlRoom")
		assert(updated == true and partyBest == true, "Player 101 should set new party best")
		assert(model:GetPlayerCheckpoint(101) == "ControlRoom", "Player 101 checkpoint updated")
		assert(model:GetPlayerCheckpoint(102) == "Opening", "Player 102 remains independent")
		assert(
			model:GetHighestPartyCheckpoint() == "ControlRoom",
			"Party best should be ControlRoom"
		)

		-- Player 101 cannot regress to Cell.
		updated, partyBest = model:SetPlayerCheckpoint(101, "Cell")
		assert(updated == false and partyBest == false, "Checkpoint must never regress")
		assert(
			model:GetPlayerCheckpoint(101) == "ControlRoom",
			"Player 101 must stay at ControlRoom"
		)

		-- Player 102 advances to Cell (does not beat party best).
		updated, partyBest = model:SetPlayerCheckpoint(102, "Cell")
		assert(
			updated == true and partyBest == false,
			"Player 102 advances without beating party best"
		)
		assert(model:GetPlayerCheckpoint(102) == "Cell", "Player 102 should be at Cell")
		assert(model:GetHighestPartyCheckpoint() == "ControlRoom", "Party best remains ControlRoom")

		-- Player 102 advances to PreRat (beats party best).
		updated, partyBest = model:SetPlayerCheckpoint(102, "PreRat")
		assert(updated == true and partyBest == true, "Player 102 sets new party best PreRat")
		assert(model:GetHighestPartyCheckpoint() == "PreRat", "Party best should be PreRat")
	end,

	["enforces max party size 5, late joiners as spectators, removal, and promotion"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		for userId = 1, 5 do
			assert(model:AddParticipant(userId) == true, `Player {userId} should join party`)
			assert(model:IsActiveParticipant(userId) == true, `Player {userId} should be active`)
			assert(model:IsSpectator(userId) == false, `Player {userId} should not be spectator`)
		end

		-- Duplicate add is idempotent.
		assert(model:AddParticipant(1) == false, "Duplicate AddParticipant must return false")
		assert(model:AddSpectator(1) == false, "Active participant cannot also be spectator")

		-- 6th player cannot join active party, joins spectators instead.
		assert(model:AddParticipant(6) == false, "Party must cap at MaxPartySize = 5")
		assert(model:AddSpectator(6) == true, "Player 6 should become spectator")
		assert(model:AddSpectator(6) == false, "Duplicate AddSpectator must return false")
		assert(model:AddSpectator(7) == true, "Player 7 should become spectator")
		assert(model:IsSpectator(6) == true, "Player 6 should be flagged as spectator")

		assertArrayEquals(model:GetActiveParticipants(), { 1, 2, 3, 4, 5 }, "Active participants")
		assertArrayEquals(model:GetSpectators(), { 6, 7 }, "Spectators")

		-- Copies are returned.
		local participantsCopy = model:GetActiveParticipants()
		participantsCopy[1] = 999
		assert(model:GetActiveParticipants()[1] == 1, "GetActiveParticipants must return a copy")

		local spectatorsCopy = model:GetSpectators()
		spectatorsCopy[1] = 999
		assert(model:GetSpectators()[1] == 6, "GetSpectators must return a copy")

		-- Remove player 2 and verify checkpoint cleanup.
		model:SetPlayerCheckpoint(2, "Cell")
		local wasParticipant, wasSpectator = model:RemovePlayer(2)
		assert(wasParticipant == true and wasSpectator == false, "Player 2 was participant")
		assert(model:IsActiveParticipant(2) == false, "Player 2 removed")
		assert(model:GetPlayerCheckpoint(2) == "Opening", "Removed player checkpoint cleared")

		-- Promote moves oldest spectator (6) into open slot.
		local promoted = model:PromoteSpectators()
		assertArrayEquals(promoted, { 6 }, "Promoted list")
		assert(model:IsActiveParticipant(6) == true, "Player 6 promoted")
		assert(model:IsSpectator(6) == false, "Player 6 no longer spectator")
		assert(model:IsSpectator(7) == true, "Player 7 remains spectator")
		assert(model:GetPlayerCheckpoint(6) == "Opening", "Promoted player gets initial checkpoint")

		-- Removing spectator 7.
		wasParticipant, wasSpectator = model:RemovePlayer(7)
		assert(wasParticipant == false and wasSpectator == true, "Player 7 was spectator")

		-- Removing absent player.
		wasParticipant, wasSpectator = model:RemovePlayer(404)
		assert(
			wasParticipant == false and wasSpectator == false,
			"Absent player removal returns false, false"
		)

		-- AddSpectator -> AddParticipant when room exists removes from spectators.
		model:RemovePlayer(1)
		assert(model:AddSpectator(8) == true, "Player 8 added as spectator")
		assert(model:AddParticipant(8) == true, "Player 8 moves from spectator to participant")
		assert(model:IsSpectator(8) == false, "Player 8 no longer in spectators")
		assert(model:IsActiveParticipant(8) == true, "Player 8 in participants")
	end,

	["manages encounter updates, resets, and participant removal cleanly"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		local sourceActiveIds = { 10, 20, 30 }
		model:UpdateEncounter({
			encounterId = "RatBoss",
			state = "LungeCharge",
			hits = 2,
			hitsRequired = 3,
			activePlayerIds = sourceActiveIds,
		})

		-- Mutate caller table to ensure defensive copy.
		table.insert(sourceActiveIds, 99)

		local snapshot = model:GetState().activeEncounter
		assert(snapshot ~= nil, "Encounter snapshot must exist")
		assert(snapshot.encounterId == "RatBoss", "Encounter id mismatch")
		assert(snapshot.state == "LungeCharge", "Encounter state mismatch")
		assert(snapshot.hits == 2, "Encounter hits mismatch")
		assert(snapshot.hitsRequired == 3, "Encounter hitsRequired mismatch")
		assertArrayEquals(snapshot.activePlayerIds, { 10, 20, 30 }, "Encounter activePlayerIds")

		-- Removing player 20 drops them from activePlayerIds.
		model:RemovePlayer(20)
		snapshot = model:GetState().activeEncounter
		assert(snapshot ~= nil, "Encounter should still exist")
		assertArrayEquals(snapshot.activePlayerIds, { 10, 30 }, "Player 20 removed from encounter")

		-- Resetting a different encounterId does nothing.
		model:ResetEncounter("OtherEncounter")
		snapshot = model:GetState().activeEncounter
		assert(snapshot ~= nil and snapshot.hits == 2, "Mismatched ResetEncounter must be a no-op")

		-- Resetting matching encounterId resets to Idle with 0 hits.
		model:ResetEncounter("RatBoss")
		snapshot = model:GetState().activeEncounter
		assert(snapshot ~= nil, "Encounter remains present on matching reset")
		assert(snapshot.state == "Idle", "Reset encounter must be Idle")
		assert(snapshot.hits == 0, "Reset encounter must have 0 hits")
		assert(snapshot.hitsRequired == 3, "Reset encounter keeps hitsRequired")
		assert(#snapshot.activePlayerIds == 0, "Reset encounter clears activePlayerIds")

		-- Resetting with nil clears activeEncounter entirely.
		model:ResetEncounter(nil)
		assert(model:GetState().activeEncounter == nil, "ResetEncounter(nil) must clear encounter")
	end,

	["CompleteChapter is idempotent and calculates clear time using injected clock"] = function()
		local nowFn, advance = createFakeClock(50)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		advance(123.5)
		local didComplete, clearTime = model:CompleteChapter()
		assert(didComplete == true, "First CompleteChapter must return true")
		assert(clearTime == 123.5, `Expected clearTime 123.5, got {clearTime}`)

		local state = model:GetState()
		assert(state.phase == "Completed", "Phase must be Completed")
		assert(state.endTime == 173.5, "endTime must equal 173.5")

		advance(50)
		local didCompleteAgain, clearTimeAgain = model:CompleteChapter()
		assert(didCompleteAgain == false, "Second CompleteChapter must return false")
		assert(clearTimeAgain == 123.5, "Second CompleteChapter must keep original clear time")
		assert(model:GetState().endTime == 173.5, "endTime must not change on duplicate completion")
	end,

	["RestartRun increments runId, wipes stale state, promotes spectators, and switches chapters"] = function()
		local nowFn, advance = createFakeClock(10)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		for userId = 1, 5 do
			model:AddParticipant(userId)
		end
		model:AddSpectator(6)
		model:RemovePlayer(1)

		model:UnlockGate(ChapterConfig.Gates.CellDoor, 2)
		model:SetPartyFlag(ChapterConfig.Flags.HasShard, 2)
		model:SetPlayerCheckpoint(2, "PreRat")
		assert(model:SetObjective("DefeatRat") == true, "SetObjective should return true on change")
		assert(
			model:SetObjective("DefeatRat") == false,
			"SetObjective should return false when unchanged"
		)
		assert(model:GetObjective() == "DefeatRat", "GetObjective mismatch")
		model:UpdateEncounter({
			encounterId = "RatBoss",
			state = "Recovery",
			hits = 2,
			hitsRequired = 3,
			activePlayerIds = { 2, 3 },
		})

		advance(200)
		model:CompleteChapter()

		-- Restart same chapter without existingPlayers: keeps remaining + promotes spectator 6.
		advance(5)
		local nextRunId = model:RestartRun(nil, nil)
		assert(nextRunId == 2, "runId must increment to 2")

		local state = model:GetState()
		assert(state.runId == 2, "state.runId mismatch")
		assert(state.chapterId == "Chapter1", "Chapter stays Chapter1")
		assert(state.phase == "Active", "Phase reset to Active")
		assert(state.startTime == 215, "startTime reset to clock")
		assert(state.endTime == nil, "endTime cleared")
		assert(model:IsGateOpened(ChapterConfig.Gates.CellDoor) == false, "Gates cleared")
		assert(model:GetPartyFlag(ChapterConfig.Flags.HasShard) == false, "Flags cleared")
		assert(model:GetPlayerCheckpoint(2) == "Opening", "Player checkpoint reset")
		assert(model:GetHighestPartyCheckpoint() == "Opening", "Party best reset")
		assert(
			model:GetObjective() == "CollectComputerParts",
			"Objective reset to Chapter1 default"
		)
		assert(state.activeEncounter == nil, "Encounter cleared")
		assertArrayEquals(state.participants, { 2, 3, 4, 5, 6 }, "Spectator 6 promoted on restart")
		assert(#state.spectators == 0, "No spectators remaining")

		-- Switch to Mansion with explicit existingPlayers (including duplicate and overflow).
		advance(30)
		local mansionRunId = model:RestartRun("Mansion", { 10, 10, 11, 12, 13, 14, 15 })
		assert(mansionRunId == 3, "runId must increment to 3")

		local mansionState = model:GetState()
		assert(mansionState.chapterId == "Mansion", "Switched to Mansion")
		assert(mansionState.phase == "Active", "Phase Active in Mansion")
		assert(mansionState.startTime == 245, "startTime updated")
		assert(mansionState.highestPartyCheckpoint == "MansionStart", "Mansion checkpoint reset")
		assert(mansionState.currentObjectiveId == "StealUnderwear", "Mansion objective reset")
		assert(model:GetPlayerCheckpoint(10) == "MansionStart", "Player 10 at MansionStart")
		assertArrayEquals(
			mansionState.participants,
			{ 10, 11, 12, 13, 14 },
			"Deduplicated and capped"
		)
		assertArrayEquals(mansionState.spectators, { 15 }, "Overflow placed in spectators")

		-- Reject Chapter1 checkpoint while in Mansion.
		local updated, partyBest = model:SetPlayerCheckpoint(10, "PreRat")
		assert(updated == false and partyBest == false, "Chapter1 checkpoint invalid in Mansion")

		-- Switch back to Chapter1 cleanly.
		local ch1RunId = model:RestartRun("Chapter1", nil)
		assert(ch1RunId == 4, "runId must increment to 4")
		assert(model:GetState().chapterId == "Chapter1", "Switched back to Chapter1")
		assert(model:GetHighestPartyCheckpoint() == "Opening", "Reset to Opening")
		assert(model:GetObjective() == "CollectComputerParts", "Reset to CollectComputerParts")
	end,
}
