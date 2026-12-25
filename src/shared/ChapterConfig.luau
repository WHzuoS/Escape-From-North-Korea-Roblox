--!strict

local Chapter1CheckpointOrder: { string } = table.freeze({
	"Opening",
	"Cell",
	"PreLaser",
	"PreRat",
})

local MansionCheckpointOrder: { string } = table.freeze({
	"MansionStart",
})

local ChapterConfig = {
	DefaultChapter = "Chapter1",

	Chapters = table.freeze({
		Chapter1 = "Chapter1",
		Mansion = "Mansion",
	}),

	MaxPartySize = 5,

	OpeningTargetSeconds = 20,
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

	MansionCountdownSeconds = 35,
	MansionDebrisTelegraphSeconds = 1.2,
	MansionDebrisWaveIntervalSeconds = 1.6,

	Chapter1CheckpointOrder = Chapter1CheckpointOrder,
	MansionCheckpointOrder = MansionCheckpointOrder,

	CheckpointRank = table.freeze({
		Chapter1 = table.freeze({
			Opening = 1,
			Cell = 2,
			PreLaser = 3,
			PreRat = 4,
		}),
		Mansion = table.freeze({
			MansionStart = 1,
		}),
	}),

	Gates = table.freeze({
		CellDoor = "CellDoor",
		SewerGrate = "SewerGrate",
		RatExitGate = "RatExitGate",
		MansionHallwayDoor = "MansionHallwayDoor",
		MansionGarageDoor = "MansionGarageDoor",
	}),

	Flags = table.freeze({
		OpeningMessageSent = "OpeningMessageSent",
		HasShard = "HasShard",
		HasShovel = "HasShovel",
		RatDefeated = "RatDefeated",
		MansionKeycardStolen = "MansionKeycardStolen",
		BaoRadioPlayed = "BaoRadioPlayed",
	}),

	DefaultObjectiveByChapter = table.freeze({
		Chapter1 = "SendBaoMessage",
		Mansion = "StealUnderwear",
	}),
}

return table.freeze(ChapterConfig)
