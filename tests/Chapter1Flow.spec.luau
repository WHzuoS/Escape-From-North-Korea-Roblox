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

local function assertMapEmpty(map: { [any]: any }, label: string)
	local key = next(map)
	assert(key == nil, `{label}: expected empty table, found key "{tostring(key)}"`)
end

local function advanceRatCycle(
	model: RunStateModel.RunStateModelImpl,
	advance: (delta: number) -> (),
	hitNumber: number,
	actorId: number,
	partyIds: { number }
)
	local hitsRequired = ChapterConfig.RatHitsRequired

	model:UpdateEncounter({
		encounterId = "RatBoss",
		state = "TelegraphCharge",
		hits = hitNumber - 1,
		hitsRequired = hitsRequired,
		activePlayerIds = partyIds,
	})
	advance(ChapterConfig.RatTelegraphSeconds)

	model:UpdateEncounter({
		encounterId = "RatBoss",
		state = "LungeCharge",
		hits = hitNumber - 1,
		hitsRequired = hitsRequired,
		activePlayerIds = partyIds,
	})
	advance(ChapterConfig.RatLungeSeconds)

	model:UpdateEncounter({
		encounterId = "RatBoss",
		state = "Recovery",
		hits = hitNumber - 1,
		hitsRequired = hitsRequired,
		activePlayerIds = partyIds,
	})
	advance(1.5)

	model:UpdateEncounter({
		encounterId = "RatBoss",
		state = "StunnedOnGrate",
		hits = hitNumber,
		hitsRequired = hitsRequired,
		activePlayerIds = partyIds,
	})
	advance(ChapterConfig.RatStunnedOnGrateSeconds)

	if hitNumber >= hitsRequired then
		assert(model:SetPartyFlag(ChapterConfig.Flags.RatDefeated, actorId), "RatDefeated flag")
		assert(model:UnlockGate(ChapterConfig.Gates.RatExitGate, actorId), "RatExitGate unlock")
		model:UpdateEncounter({
			encounterId = "RatBoss",
			state = "Defeated",
			hits = hitsRequired,
			hitsRequired = hitsRequired,
			activePlayerIds = partyIds,
		})
	end
end

return {
	["completes full Chapter 1 M1-M3 route with exact clear time"] = function()
		local startTime = 100
		local nowFn, advance = createFakeClock(startTime)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		local p1 = 101
		local p2 = 102
		assert(model:AddParticipant(p1), "Expected p1 added")
		assert(model:AddParticipant(p2), "Expected p2 added")

		-- Opening village scavenge -> assemble -> text Big Bao
		assert(model:GetHighestPartyCheckpoint() == "Opening", "Should start at Opening")
		assert(
			model:GetObjective() == "CollectComputerParts",
			"Should start with CollectComputerParts"
		)
		advance(12.0)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerMonitor, p1),
			"Expected HasComputerMonitor flag set"
		)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerKeyboard, p2),
			"Expected HasComputerKeyboard flag set"
		)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerTower, p1),
			"Expected HasComputerTower flag set"
		)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerAntenna, p2),
			"Expected HasComputerAntenna flag set"
		)
		assert(model:SetObjective("BuildComputer"), "Expected objective BuildComputer")
		advance(5.0)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.ComputerAssembled, p1),
			"Expected ComputerAssembled flag set"
		)
		assert(model:SetObjective("SendBaoMessage"), "Expected objective SendBaoMessage")
		advance(5.5)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.OpeningMessageSent, p1),
			"Expected OpeningMessageSent flag set"
		)

		-- Cell -> shard -> door
		local updatedCell, cellBest = model:SetPlayerCheckpoint(p1, "Cell")
		assert(updatedCell and cellBest, "Expected Cell checkpoint and party best")
		assert(model:SetObjective("FindTool"), "Expected objective FindTool")
		advance(24.0)
		assert(model:SetPartyFlag(ChapterConfig.Flags.HasShard, p1), "Expected HasShard")
		assert(model:SetObjective("OpenCellDoor"), "Expected objective OpenCellDoor")
		advance(8.5)
		assert(model:UnlockGate(ChapterConfig.Gates.CellDoor, p2), "Expected CellDoor opened")
		assert(model:SetObjective("GetPastGuard"), "Expected objective GetPastGuard")

		-- Guard corridor -> Floor 2 ControlRoom -> LaserOverridePressed
		advance(52.0)
		local updatedControl, controlBest = model:SetPlayerCheckpoint(p1, "ControlRoom")
		assert(updatedControl and controlBest, "Expected ControlRoom checkpoint and party best")
		assert(model:SetObjective("DisableLaserGate"), "Expected objective DisableLaserGate")

		advance(18.0)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.LaserOverridePressed, p1),
			"Expected LaserOverridePressed flag set"
		)
		assert(model:SetObjective("EnterSecurityWing"), "Expected objective EnterSecurityWing")

		-- NE Security Wing -> Garage trap gag -> SecurityOffice checkpoint
		advance(48.0)
		local updatedOffice, officeBest = model:SetPlayerCheckpoint(p1, "SecurityOffice")
		assert(updatedOffice and officeBest, "Expected SecurityOffice checkpoint and party best")
		assert(model:SetObjective("FindShovel"), "Expected objective FindShovel")

		-- Maintenance shovel -> 5-layer cooperative DigShaft -> SewerEntry
		advance(42.0)
		assert(model:SetPartyFlag(ChapterConfig.Flags.HasShovel, p2), "Expected HasShovel")
		assert(model:SetObjective("DigShaft"), "Expected objective DigShaft")
		advance(38.0)
		assert(model:UnlockGate(ChapterConfig.Gates.DigShaft, p1), "Expected DigShaft unlocked")
		assert(model:SetObjective("CrossSewer"), "Expected objective CrossSewer")

		-- SewerEntry -> SewerMid -> PreRat
		advance(24.0)
		local updatedSewerEntry, sewerEntryBest = model:SetPlayerCheckpoint(p2, "SewerEntry")
		assert(updatedSewerEntry and sewerEntryBest, "Expected SewerEntry checkpoint and best")
		advance(65.0)
		local updatedSewerMid, sewerMidBest = model:SetPlayerCheckpoint(p1, "SewerMid")
		assert(updatedSewerMid and sewerMidBest, "Expected SewerMid checkpoint and party best")
		advance(72.0)
		local updatedRat, ratBest = model:SetPlayerCheckpoint(p2, "PreRat")
		assert(updatedRat and ratBest, "Expected PreRat checkpoint and party best")
		assert(model:SetObjective("DefeatRat"), "Expected objective DefeatRat")

		-- 3-hit giant rat encounter
		local partyIds = { p1, p2 }
		for hit = 1, ChapterConfig.RatHitsRequired do
			advanceRatCycle(model, advance, hit, if hit % 2 == 1 then p1 else p2, partyIds)
		end

		assert(model:GetPartyFlag(ChapterConfig.Flags.RatDefeated), "Expected RatDefeated flag")
		assert(model:IsGateOpened(ChapterConfig.Gates.RatExitGate), "Expected RatExitGate open")
		assert(model:SetObjective("ReachSewerExit"), "Expected objective ReachSewerExit")

		-- Maintenance radio + chapter completion
		advance(36.0)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.BaoRadioPlayed, p1),
			"Expected BaoRadioPlayed flag"
		)
		local expectedElapsed = nowFn() - startTime
		local completed, clearTime = model:CompleteChapter()
		assert(completed, "Expected first CompleteChapter to succeed")
		assert(
			math.abs(clearTime - expectedElapsed) < 1e-9,
			`Expected exact clearTime {expectedElapsed}, got {clearTime}`
		)
		assert(
			clearTime >= 420 and clearTime <= 600,
			`Expected expanded Chapter 1 pacing in 7-10 min (420-600s), got {clearTime}s`
		)
		assert(model:SetObjective("EscapeComplete"), "Expected objective EscapeComplete")

		-- Completing a second time is idempotent and preserves clear time
		advance(99.0)
		local secondCompleted, secondClearTime = model:CompleteChapter()
		assert(not secondCompleted, "Expected second CompleteChapter to return false")
		assert(
			math.abs(secondClearTime - expectedElapsed) < 1e-9,
			`Expected preserved clearTime {expectedElapsed}, got {secondClearTime}`
		)

		local state = model:GetState()
		assert(state.phase == "Completed", "Expected phase Completed")
		assert(state.endTime == startTime + expectedElapsed, "Expected exact endTime")
		assert(state.highestPartyCheckpoint == "PreRat", "Expected highestPartyCheckpoint PreRat")
		assert(
			state.activeEncounter ~= nil and state.activeEncounter.state == "Defeated",
			"Expected defeated rat encounter snapshot"
		)
	end,

	["enforces opening sequence reaches Cell within 90s target"] = function()
		local startTime = 500
		local nowFn, advance = createFakeClock(startTime)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		assert(ChapterConfig.OpeningTargetSeconds == 90, "Expected OpeningTargetSeconds == 90")
		assert(model:AddParticipant(201), "Expected participant added")

		-- Player scavenges 4 village pieces, assembles the computer, texts Bao, watches arrest cut.
		advance(48.0)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerMonitor, 201),
			"Expected HasComputerMonitor"
		)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerKeyboard, 201),
			"Expected HasComputerKeyboard"
		)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerTower, 201),
			"Expected HasComputerTower"
		)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.HasComputerAntenna, 201),
			"Expected HasComputerAntenna"
		)
		advance(10.0)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.ComputerAssembled, 201),
			"Expected ComputerAssembled"
		)
		advance(4.0)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.OpeningMessageSent, 201),
			"Expected OpeningMessageSent"
		)
		advance(ChapterConfig.OpeningMessageBeatSeconds + ChapterConfig.OpeningBlackoutSeconds)

		local updated, isBest = model:SetPlayerCheckpoint(201, "Cell")
		local timeToCell = nowFn() - startTime
		assert(updated and isBest, "Expected Cell reached as party best")
		assert(
			timeToCell <= ChapterConfig.OpeningTargetSeconds,
			`Expected timeToCell ({timeToCell}s) <= {ChapterConfig.OpeningTargetSeconds}s`
		)
		assert(model:GetHighestPartyCheckpoint() == "Cell", "Expected highest checkpoint Cell")
	end,

	["completes Mansion standalone prototype flow and resets cleanly"] = function()
		local nowFn, advance = createFakeClock(1000)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		local playerId = 301
		assert(model:AddParticipant(playerId), "Expected player added")

		local mansionRunId = model:RestartRun("Mansion")
		assert(mansionRunId == 2, "Expected runId 2 after switching to Mansion")
		assert(model:GetState().chapterId == "Mansion", "Expected chapterId Mansion")
		assert(model:GetHighestPartyCheckpoint() == "MansionStart", "Expected MansionStart")
		assert(model:GetObjective() == "StealUnderwear", "Expected StealUnderwear objective")

		-- Infiltrate Foyer -> Portrait Gallery -> Bedroom
		advance(24.0)
		local updatedGallery, galleryBest = model:SetPlayerCheckpoint(playerId, "MansionGallery")
		assert(updatedGallery and galleryBest, "Expected MansionGallery checkpoint")

		advance(22.0)
		local updatedBedroom, bedroomBest = model:SetPlayerCheckpoint(playerId, "MansionBedroom")
		assert(updatedBedroom and bedroomBest, "Expected MansionBedroom checkpoint")

		advance(6.5)
		assert(
			model:SetPartyFlag(ChapterConfig.Flags.MansionKeycardStolen, playerId),
			"Expected MansionKeycardStolen flag"
		)
		assert(
			model:UnlockGate(ChapterConfig.Gates.MansionHallwayDoor, playerId),
			"Expected MansionHallwayDoor unlocked"
		)
		assert(model:SetObjective("GetToGarage"), "Expected objective GetToGarage")

		-- Collapsing Hallway -> Crumbling Chasm Courtyard -> Garage
		advance(18.0)
		local updatedCourtyard, courtyardBest =
			model:SetPlayerCheckpoint(playerId, "MansionCourtyard")
		assert(updatedCourtyard and courtyardBest, "Expected MansionCourtyard checkpoint")

		advance(22.0)
		assert(
			model:UnlockGate(ChapterConfig.Gates.MansionGarageDoor, playerId),
			"Expected MansionGarageDoor unlocked"
		)

		local completed, clearTime = model:CompleteChapter()
		assert(completed, "Expected Mansion CompleteChapter to succeed")
		assert(math.abs(clearTime - 92.5) < 1e-9, `Expected clearTime 92.5, got {clearTime}`)

		-- Clean replay reset within Mansion
		advance(5.0)
		local replayRunId = model:RestartRun("Mansion")
		local resetState = model:GetState()
		assert(replayRunId == 3, "Expected runId 3 on Mansion replay")
		assert(resetState.chapterId == "Mansion", "Expected chapterId Mansion")
		assert(resetState.phase == "Active", "Expected phase Active")
		assert(resetState.endTime == nil, "Expected nil endTime")
		assert(resetState.highestPartyCheckpoint == "MansionStart", "Expected MansionStart")
		assert(resetState.currentObjectiveId == "StealUnderwear", "Expected StealUnderwear")
		assertMapEmpty(resetState.partyFlags, "Mansion replay partyFlags")
		assertMapEmpty(resetState.openedGates, "Mansion replay openedGates")
		assert(resetState.activeEncounter == nil, "Expected nil activeEncounter")
	end,

	["resets all Chapter 1 state cleanly on replay after completion"] = function()
		local nowFn, advance = createFakeClock(50)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		for id = 1, ChapterConfig.MaxPartySize do
			assert(model:AddParticipant(id), `Expected participant {id} added`)
		end
		assert(model:AddSpectator(6), "Expected late arrival added as spectator")

		model:SetPlayerCheckpoint(1, "PreRat")
		model:SetPartyFlag(ChapterConfig.Flags.HasComputerMonitor, 1)
		model:SetPartyFlag(ChapterConfig.Flags.HasComputerKeyboard, 2)
		model:SetPartyFlag(ChapterConfig.Flags.HasComputerTower, 3)
		model:SetPartyFlag(ChapterConfig.Flags.HasComputerAntenna, 4)
		model:SetPartyFlag(ChapterConfig.Flags.ComputerAssembled, 1)
		model:SetPartyFlag(ChapterConfig.Flags.OpeningMessageSent, 1)
		model:SetPartyFlag(ChapterConfig.Flags.HasShard, 2)
		model:SetPartyFlag(ChapterConfig.Flags.LaserOverridePressed, 3)
		model:SetPartyFlag(ChapterConfig.Flags.HasShovel, 3)
		model:SetPartyFlag(ChapterConfig.Flags.RatDefeated, 4)
		model:SetPartyFlag(ChapterConfig.Flags.BaoRadioPlayed, 5)
		model:UnlockGate(ChapterConfig.Gates.CellDoor, 1)
		model:UnlockGate(ChapterConfig.Gates.GarageDoor, 2)
		model:UnlockGate(ChapterConfig.Gates.DigShaft, 2)
		model:UnlockGate(ChapterConfig.Gates.SewerGrate, 2)
		model:UnlockGate(ChapterConfig.Gates.RatExitGate, 3)
		model:UpdateEncounter({
			encounterId = "RatBoss",
			state = "Defeated",
			hits = ChapterConfig.RatHitsRequired,
			hitsRequired = ChapterConfig.RatHitsRequired,
			activePlayerIds = { 1, 2, 3, 4, 5 },
		})
		model:SetObjective("EscapeComplete")
		advance(120)
		assert(model:CompleteChapter(), "Expected Chapter 1 completion")

		-- Simulate player 2 leaving before replay so spectator 6 promotes cleanly.
		local wasParticipant = model:RemovePlayer(2)
		assert(wasParticipant, "Expected player 2 removed as participant")

		local nextRunId = model:RestartRun("Chapter1")
		local state = model:GetState()
		assert(nextRunId == 2, "Expected incremented runId == 2")
		assert(state.chapterId == "Chapter1", "Expected chapterId Chapter1")
		assert(state.phase == "Active", "Expected phase Active")
		assert(state.endTime == nil, "Expected endTime nil")
		assert(state.highestPartyCheckpoint == "Opening", "Expected Opening checkpoint")
		assert(
			state.currentObjectiveId == "CollectComputerParts",
			"Expected CollectComputerParts objective"
		)
		assert(state.activeEncounter == nil, "Expected nil activeEncounter")
		assertMapEmpty(state.partyFlags, "Chapter1 replay partyFlags")
		assertMapEmpty(state.openedGates, "Chapter1 replay openedGates")

		assert(model:IsActiveParticipant(6), "Expected spectator 6 promoted on replay")
		assert(not model:IsSpectator(6), "Expected player 6 no longer spectator")
		for _, userId in state.participants do
			assert(
				model:GetPlayerCheckpoint(userId) == "Opening",
				`Expected player {userId} checkpoint reset to Opening`
			)
		end
	end,

	["switches between Chapter1 and Mansion with zero state leakage"] = function()
		local nowFn, advance = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)

		local p1 = 401
		assert(model:AddParticipant(p1), "Expected p1 added")

		-- Dirty Chapter 1 state
		model:SetPlayerCheckpoint(p1, "PreRat")
		model:SetPartyFlag(ChapterConfig.Flags.HasShard, p1)
		model:SetPartyFlag(ChapterConfig.Flags.HasShovel, p1)
		model:UnlockGate(ChapterConfig.Gates.CellDoor, p1)
		model:UnlockGate(ChapterConfig.Gates.SewerGrate, p1)
		model:UpdateEncounter({
			encounterId = "RatBoss",
			state = "Recovery",
			hits = 2,
			hitsRequired = ChapterConfig.RatHitsRequired,
			activePlayerIds = { p1 },
		})

		-- Switch to Mansion
		advance(15)
		model:RestartRun("Mansion")
		local mansionState = model:GetState()
		assert(mansionState.chapterId == "Mansion", "Expected Mansion")
		assert(mansionState.highestPartyCheckpoint == "MansionStart", "Expected MansionStart")
		assert(mansionState.currentObjectiveId == "StealUnderwear", "Expected StealUnderwear")
		assertMapEmpty(mansionState.partyFlags, "Mansion leaked Chapter1 flags")
		assertMapEmpty(mansionState.openedGates, "Mansion leaked Chapter1 gates")
		assert(mansionState.activeEncounter == nil, "Mansion leaked Chapter1 encounter")
		local rejectedCh1Checkpoint = model:SetPlayerCheckpoint(p1, "PreRat")
		assert(not rejectedCh1Checkpoint, "Chapter1 checkpoint must be rejected in Mansion")

		-- Dirty Mansion state
		model:SetPartyFlag(ChapterConfig.Flags.MansionKeycardStolen, p1)
		model:UnlockGate(ChapterConfig.Gates.MansionHallwayDoor, p1)
		model:UnlockGate(ChapterConfig.Gates.MansionGarageDoor, p1)
		model:SetObjective("GetToGarage")

		-- Switch back to Chapter 1
		advance(20)
		model:RestartRun("Chapter1")
		local ch1State = model:GetState()
		assert(ch1State.chapterId == "Chapter1", "Expected Chapter1")
		assert(ch1State.highestPartyCheckpoint == "Opening", "Expected Opening")
		assert(
			ch1State.currentObjectiveId == "CollectComputerParts",
			"Expected CollectComputerParts"
		)
		assertMapEmpty(ch1State.partyFlags, "Chapter1 leaked Mansion flags")
		assertMapEmpty(ch1State.openedGates, "Chapter1 leaked Mansion gates")
		assert(ch1State.activeEncounter == nil, "Chapter1 leaked encounter")
		local rejectedMansionCheckpoint = model:SetPlayerCheckpoint(p1, "MansionStart")
		assert(not rejectedMansionCheckpoint, "Mansion checkpoint must be rejected in Chapter1")
	end,

	["ensures 5-actor simultaneous grabs succeed exactly once per flag and gate"] = function()
		local nowFn = createFakeClock(0)
		local model = RunStateModel.new(ChapterConfig, nowFn)
		local actors = { 501, 502, 503, 504, 505 }
		for _, actorId in actors do
			assert(model:AddParticipant(actorId), `Expected actor {actorId} added`)
		end

		local flagTargets = {
			ChapterConfig.Flags.HasShard,
			ChapterConfig.Flags.HasShovel,
		}
		for _, flagId in flagTargets do
			local succeeded = 0
			for _, actorId in actors do
				if model:SetPartyFlag(flagId, actorId) then
					succeeded += 1
				end
			end
			assert(succeeded == 1, `Expected {flagId} succeededCount == 1, got {succeeded}`)
		end

		local gateTargets = {
			ChapterConfig.Gates.CellDoor,
			ChapterConfig.Gates.SewerGrate,
		}
		for _, gateId in gateTargets do
			local succeeded = 0
			for _, actorId in actors do
				if model:UnlockGate(gateId, actorId) then
					succeeded += 1
				end
			end
			assert(succeeded == 1, `Expected {gateId} succeededCount == 1, got {succeeded}`)
		end
	end,
}
