--!strict

local Types = require("../src/shared/Types")
local Tags = require("../src/shared/Tags")
local Remotes = require("../src/shared/Remotes")
local ChapterConfig = require("../src/shared/ChapterConfig")
local Strings = require("../src/shared/Strings")

local function assertUniqueNonEmptyStrings(
	tbl: { [string]: string },
	expectedKeys: { string },
	label: string
)
	local seenValues: { [string]: string } = {}
	for _, key in expectedKeys do
		local value = tbl[key]
		assert(type(value) == "string" and value ~= "", `{label}.{key} must be a non-empty string`)
		assert(
			seenValues[value] == nil,
			`Duplicate value "{value}" in {label} ({seenValues[value]} and {key})`
		)
		seenValues[value] = key
	end

	local count = 0
	for _ in tbl do
		count += 1
	end
	assert(count == #expectedKeys, `{label} expected {#expectedKeys} entries, got {count}`)
end

return {
	["all shared modules load cleanly under Lune and are frozen"] = function()
		assert(type(Types) == "table", "Types module must return a table")
		assert(table.isfrozen(Types), "Types table must be frozen")
		assert(table.isfrozen(Tags), "Tags table must be frozen")
		assert(table.isfrozen(Tags.Names), "Tags.Names must be frozen")
		assert(table.isfrozen(Tags.Attributes), "Tags.Attributes must be frozen")
		assert(table.isfrozen(Remotes), "Remotes table must be frozen")
		assert(table.isfrozen(Remotes.Names), "Remotes.Names must be frozen")
		assert(table.isfrozen(ChapterConfig), "ChapterConfig table must be frozen")
		assert(table.isfrozen(Strings), "Strings table must be frozen")
	end,

	["Tags defines all unique CollectionService tags, attributes, and helper ids"] = function()
		local expectedTags = {
			"SpawnPoint",
			"Checkpoint",
			"Interactable",
			"PartyGate",
			"HazardVolume",
			"GuardPatrolNode",
			"GuardCorridorBounds",
			"GuardActor",
			"GuardObstacle",
			"SecuritySwitch",
			"GarageTrapZone",
			"DigShaftLayer",
			"LaserEmitter",
			"DebrisPlatform",
			"RatArena",
			"PlushieStation",
			"LooseGrate",
			"SewerExit",
			"NarrativeZone",
			"MansionPedestal",
			"CollapseZone",
			"MansionGarageExit",
			"MansionGarageDoor",
			"MansionGetawayCar",
			"MovingPlatform",
			"SweepingHazard",
			"PrisonCellDoor",
			"ComputerPiece",
			"ComputerDeskSlot",
		}
		assertUniqueNonEmptyStrings(Tags.Names, expectedTags, "Tags.Names")

		local expectedAttributes = {
			"Id",
			"Chapter",
			"Order",
			"Kind",
			"Section",
			"Wave",
			"BeatId",
			"PairId",
			"Role",
			"Moving",
			"Axis",
			"Distance",
			"Speed",
			"Phase",
			"Mode",
			"FailureReason",
			"GuardId",
			"GroupId",
			"LayerIndex",
			"SwitchKind",
			"PieceId",
		}
		assertUniqueNonEmptyStrings(Tags.Attributes, expectedAttributes, "Tags.Attributes")

		local expectedInteractableIds = {
			"OpeningComputer",
			"ToiletShard",
			"MaintenanceShovel",
			"MansionPedestal",
			"PlushieStation",
		}
		assertUniqueNonEmptyStrings(
			Tags.InteractableIds,
			expectedInteractableIds,
			"Tags.InteractableIds"
		)

		assert(Tags.HazardKinds.Sewage == "Sewage", "Tags.HazardKinds.Sewage must be 'Sewage'")
		assert(Tags.HazardKinds.Pit == "Pit", "Tags.HazardKinds.Pit must be 'Pit'")
	end,

	["Remotes defines all 16 unique RemoteEvent names"] = function()
		assert(Remotes.FolderName == "Remotes", "Remotes.FolderName must be 'Remotes'")

		local expectedRemotes = {
			"ObjectiveChanged",
			"CheckpointReached",
			"FailureFeedback",
			"NarrativeCue",
			"EncounterStateChanged",
			"ChapterCompleted",
			"RequestRestartRun",
			"RequestSwitchChapter",
			"PartyStateChanged",
			"MansionTimerChanged",
			"GuardStateChanged",
			"LaserStateChanged",
			"OpeningSequenceEvent",
			"GarageEscapeEvent",
			"ReportInputType",
			"RequestCatchUpTeleport",
		}
		assertUniqueNonEmptyStrings(Remotes.Names, expectedRemotes, "Remotes.Names")

		local allNames = Remotes.GetAllEventNames()
		assert(#allNames == 16, `Expected 16 remote names, got {#allNames}`)

		local seen: { [string]: boolean } = {}
		for _, name in allNames do
			assert(type(name) == "string" and name ~= "", "Remote name must be non-empty")
			assert(not seen[name], `Duplicate remote name returned: {name}`)
			seen[name] = true
		end
		for _, expected in expectedRemotes do
			assert(seen[expected], `Missing expected remote name in GetAllEventNames(): {expected}`)
		end
	end,

	["ChapterConfig satisfies game plan invariants and checkpoint monotonicity"] = function()
		assert(ChapterConfig.DefaultChapter == "Chapter1", "DefaultChapter must be Chapter1")
		assert(ChapterConfig.Chapters.Chapter1 == "Chapter1", "Chapters.Chapter1 mismatch")
		assert(ChapterConfig.Chapters.Mansion == "Mansion", "Chapters.Mansion mismatch")
		assert(ChapterConfig.MaxPartySize == 5, "MaxPartySize must be 5")
		assert(ChapterConfig.ComputerPiecesRequired == 4, "ComputerPiecesRequired must be 4")
		assert(ChapterConfig.OpeningTargetSeconds == 90, "OpeningTargetSeconds must be 90")
		assert(
			ChapterConfig.MaxRespawnRestoreSeconds <= 3.0
				and ChapterConfig.MaxRespawnRestoreSeconds > 0,
			"MaxRespawnRestoreSeconds must be in (0, 3.0]"
		)
		assert(ChapterConfig.RatHitsRequired == 3, "RatHitsRequired must be 3")

		assert(ChapterConfig.OpeningMessageBeatSeconds > 0, "OpeningMessageBeatSeconds must be > 0")
		assert(ChapterConfig.OpeningBlackoutSeconds > 0, "OpeningBlackoutSeconds must be > 0")
		assert(ChapterConfig.RespawnFreezeSeconds > 0, "RespawnFreezeSeconds must be > 0")
		assert(
			ChapterConfig.RespawnInvulnerabilitySeconds > 0,
			"RespawnInvulnerabilitySeconds must be > 0"
		)
		assert(
			ChapterConfig.GuardChaseSpeed > ChapterConfig.GuardPatrolSpeed,
			"Guard chase must exceed patrol"
		)
		assert(ChapterConfig.DigShaftLayers == 5, "DigShaftLayers must be 5")
		assert(ChapterConfig.MansionCountdownSeconds > 0, "MansionCountdownSeconds must be > 0")

		local function verifyCheckpointOrder(
			chapterId: string,
			order: { string },
			ranks: { [string]: number }
		)
			assert(#order > 0, `{chapterId} checkpoint order must be non-empty`)
			for index, checkpointId in order do
				local rank = ranks[checkpointId]
				assert(
					rank == index,
					`{chapterId} checkpoint {checkpointId} expected rank {index}, got {tostring(
						rank
					)}`
				)
			end
		end

		verifyCheckpointOrder(
			"Chapter1",
			ChapterConfig.Chapter1CheckpointOrder,
			ChapterConfig.CheckpointRank.Chapter1
		)
		verifyCheckpointOrder(
			"Mansion",
			ChapterConfig.MansionCheckpointOrder,
			ChapterConfig.CheckpointRank.Mansion
		)

		assertUniqueNonEmptyStrings(ChapterConfig.Gates, {
			"CellDoor",
			"SewerGrate",
			"GarageDoor",
			"DigShaft",
			"RatExitGate",
			"MansionHallwayDoor",
			"MansionGarageDoor",
		}, "ChapterConfig.Gates")
		assertUniqueNonEmptyStrings(ChapterConfig.Flags, {
			"HasComputerMonitor",
			"HasComputerKeyboard",
			"HasComputerTower",
			"HasComputerAntenna",
			"ComputerAssembled",
			"OpeningMessageSent",
			"HasShard",
			"HasShovel",
			"LaserOverridePressed",
			"RatDefeated",
			"MansionKeycardStolen",
			"BaoRadioPlayed",
		}, "ChapterConfig.Flags")
		assert(
			ChapterConfig.DefaultObjectiveByChapter.Chapter1 == "CollectComputerParts",
			"Default Chapter1 objective mismatch"
		)
		assert(
			ChapterConfig.DefaultObjectiveByChapter.Mansion == "StealUnderwear",
			"Default Mansion objective mismatch"
		)
	end,

	["Strings covers all FailureReasons, objectives, prompts, hints, narrative, and UI"] = function()
		local expectedFailures = {
			"CaughtByGuard",
			"CaughtBySoldiers",
			"HitByLaser",
			"FellInSewage",
			"FellInPit",
			"HitBySweeper",
			"HitByRat",
			"MansionDebris",
			"MansionTimeout",
		}
		for _, reason in expectedFailures do
			local entry = Strings.Failures[reason]
			assert(type(entry) == "table", `Strings.Failures.{reason} must be a table`)
			assert(
				type(entry.title) == "string" and entry.title ~= "",
				`Missing title for {reason}`
			)
			assert(
				type(entry.detail) == "string" and entry.detail ~= "",
				`Missing detail for {reason}`
			)
			assert(type(entry.icon) == "string" and entry.icon ~= "", `Missing icon for {reason}`)
		end

		for chapterId, defaultObjectiveId in ChapterConfig.DefaultObjectiveByChapter do
			local text = Strings.Objectives[defaultObjectiveId]
			assert(
				type(text) == "string" and text ~= "",
				`Missing objective string for {chapterId} default objective {defaultObjectiveId}`
			)
			assert(Strings.GetObjective(defaultObjectiveId) == text, "GetObjective mismatch")
		end

		assert(
			Strings.GetObjective("NonExistentObjective") == "NonExistentObjective",
			"GetObjective must fall back to the objectiveId"
		)

		local expectedPrompts = {
			"ComputerPiece",
			"AssembleComputer",
			"OpeningComputer",
			"ToiletShard",
			"CellDoor",
			"MaintenanceShovel",
			"SewerGrate",
			"ControlRoomSwitch",
			"GarageSwitch",
			"DigDirtLayer",
			"PlushieStation",
			"MansionPedestal",
			"MansionGarageExit",
		}
		for _, promptId in expectedPrompts do
			local prompt = Strings.Prompts[promptId]
			assert(type(prompt) == "table", `Missing prompt entry for {promptId}`)
			assert(
				type(prompt.actionText) == "string" and prompt.actionText ~= "",
				`Missing actionText for {promptId}`
			)
			assert(
				type(prompt.objectText) == "string" and prompt.objectText ~= "",
				`Missing objectText for {promptId}`
			)
		end

		for _, objId in
			{
				"CollectComputerParts",
				"CollectComputerParts_1",
				"CollectComputerParts_2",
				"CollectComputerParts_3",
				"BuildComputer",
				"SendBaoMessage",
			}
		do
			assert(
				type(Strings.Objectives[objId]) == "string" and Strings.Objectives[objId] ~= "",
				`Missing objective string for {objId}`
			)
		end
		for _, pieceId in { "Monitor", "Keyboard", "Tower", "Antenna" } do
			assert(
				type(Strings.ComputerPieces[pieceId]) == "string"
					and Strings.ComputerPieces[pieceId] ~= "",
				`Missing computer piece label for {pieceId}`
			)
		end
		assert(
			type(Strings.Hints.NeedComputerParts) == "string"
				and Strings.Hints.NeedComputerParts ~= "",
			"Missing Hints.NeedComputerParts"
		)

		assert(
			type(Strings.Narrative.BaoMaintenanceRadio) == "string"
				and Strings.Narrative.BaoMaintenanceRadio ~= "",
			"Missing BaoMaintenanceRadio"
		)
		assert(type(Strings.UI.Replay) == "string" and Strings.UI.Replay ~= "", "Missing UI.Replay")
		assert(
			type(Strings.Hints.WaitForRatTired) == "string" and Strings.Hints.WaitForRatTired ~= "",
			"Missing Hints.WaitForRatTired"
		)
		assert(
			type(Strings.Characters.BigBao) == "string" and Strings.Characters.BigBao ~= "",
			"Missing Characters.BigBao"
		)
		assert(
			type(Strings.Chapters.Chapter1) == "string" and Strings.Chapters.Chapter1 ~= "",
			"Missing Chapters.Chapter1"
		)
		assert(
			type(Strings.Chapters.Mansion) == "string" and Strings.Chapters.Mansion ~= "",
			"Missing Chapters.Mansion"
		)
	end,
}
