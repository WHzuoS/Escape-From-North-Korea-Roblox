--!strict

local Chapter1CheckpointOrder: { string } = table.freeze({
	"Opening",
	"Cell",
	"ControlRoom",
	"SecurityOffice",
	"SewerEntry",
	"SewerMid",
	"PreRat",
})

local MansionCheckpointOrder: { string } = table.freeze({
	"MansionStart",
	"MansionGallery",
	"MansionBedroom",
	"MansionCourtyard",
})

local ChapterConfig = {
	DefaultChapter = "Chapter1",

	Chapters = table.freeze({
		Chapter1 = "Chapter1",
		Mansion = "Mansion",
	}),

	MaxPartySize = 5,

	ComputerPiecesRequired = 4,

	OpeningTargetSeconds = 90,
	OpeningMessageBeatSeconds = 3.5,
	OpeningBlackoutSeconds = 1.5,

	MaxRespawnRestoreSeconds = 3.0,
	RespawnFreezeSeconds = 0.7,
	RespawnInvulnerabilitySeconds = 1.2,

	RatHitsRequired = 3,
	RatTelegraphSeconds = 1.2,
	RatLungeSeconds = 0.9,
	RatRecoverySeconds = 4.5,
	RatStunnedOnGrateSeconds = 1.5,
	PlushieCooldownSeconds = 1.5,

	GuardTelegraphSeconds = 0.6,
	GuardPatrolSpeed = 10,
	GuardChaseSpeed = 17,
	GuardVisionRange = 28,
	GuardVisionHalfAngleDegrees = 35,

	LaserSafeSeconds = 2.2,
	LaserWarningSeconds = 0.9,
	LaserActiveSeconds = 1.6,

	DigShaftLayers = 5,

	MansionCountdownSeconds = 60,
	MansionDebrisTelegraphSeconds = 1.2,
	MansionDebrisWaveIntervalSeconds = 1.6,

	Chapter1CheckpointOrder = Chapter1CheckpointOrder,
	MansionCheckpointOrder = MansionCheckpointOrder,

	CheckpointRank = table.freeze({
		Chapter1 = table.freeze({
			Opening = 1,
			Cell = 2,
			ControlRoom = 3,
			SecurityOffice = 4,
			SewerEntry = 5,
			SewerMid = 6,
			PreRat = 7,
		}),
		Mansion = table.freeze({
			MansionStart = 1,
			MansionGallery = 2,
			MansionBedroom = 3,
			MansionCourtyard = 4,
		}),
	}),

	Gates = table.freeze({
		CellDoor = "CellDoor",
		SewerGrate = "SewerGrate",
		GarageDoor = "GarageDoor",
		DigShaft = "DigShaft",
		RatExitGate = "RatExitGate",
		MansionHallwayDoor = "MansionHallwayDoor",
		MansionGarageDoor = "MansionGarageDoor",
	}),

	Flags = table.freeze({
		HasComputerMonitor = "HasComputerMonitor",
		HasComputerKeyboard = "HasComputerKeyboard",
		HasComputerTower = "HasComputerTower",
		HasComputerAntenna = "HasComputerAntenna",
		ComputerAssembled = "ComputerAssembled",
		OpeningMessageSent = "OpeningMessageSent",
		HasShard = "HasShard",
		HasShovel = "HasShovel",
		LaserOverridePressed = "LaserOverridePressed",
		RatDefeated = "RatDefeated",
		MansionKeycardStolen = "MansionKeycardStolen",
		BaoRadioPlayed = "BaoRadioPlayed",
	}),

	DefaultObjectiveByChapter = table.freeze({
		Chapter1 = "CollectComputerParts",
		Mansion = "StealUnderwear",
	}),
}

return table.freeze(ChapterConfig)
