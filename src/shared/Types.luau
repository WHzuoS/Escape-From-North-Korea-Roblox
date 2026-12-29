--!strict

export type ChapterId = "Chapter1" | "Mansion"

export type RunPhase = "Active" | "Completed" | "Resetting"

export type CheckpointId =
	"Opening"
	| "Cell"
	| "ControlRoom"
	| "SecurityOffice"
	| "SewerEntry"
	| "SewerMid"
	| "PreRat"
	| "MansionStart"
	| "MansionGallery"
	| "MansionBedroom"
	| "MansionCourtyard"

export type GateId =
	"CellDoor"
	| "SewerGrate"
	| "GarageDoor"
	| "DigShaft"
	| "RatExitGate"
	| "MansionHallwayDoor"
	| "MansionGarageDoor"

export type PartyFlagId =
	"HasComputerMonitor"
	| "HasComputerKeyboard"
	| "HasComputerTower"
	| "HasComputerAntenna"
	| "ComputerAssembled"
	| "OpeningMessageSent"
	| "HasShard"
	| "HasShovel"
	| "LaserOverridePressed"
	| "RatDefeated"
	| "MansionKeycardStolen"
	| "BaoRadioPlayed"

export type FailureReason =
	"CaughtByGuard"
	| "CaughtBySoldiers"
	| "HitByLaser"
	| "FellInSewage"
	| "FellInPit"
	| "HitBySweeper"
	| "HitByRat"
	| "MansionDebris"
	| "MansionTimeout"

export type EncounterState =
	"Idle"
	| "TelegraphCharge"
	| "LungeCharge"
	| "Recovery"
	| "StunnedOnGrate"
	| "Defeated"

export type GuardState = "Patrol" | "Alert" | "Chase" | "Return"

export type LaserState = "Safe" | "Warning" | "Active"

export type InputTypeLabel = "Touch" | "Desktop" | "Gamepad" | "Unknown"

export type CuePayload = {
	id: string,
	title: string?,
	message: string?,
	icon: string?,
	shape: string?,
	colorHex: string?,
	duration: number?,
	soundId: string?,
	speaker: string?,
}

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
	playerCheckpoints: { [number]: CheckpointId },
	highestPartyCheckpoint: CheckpointId,
	currentObjectiveId: string,
	activeEncounter: EncounterSnapshot?,
}

export type PartyStatePayload = {
	runId: number,
	chapterId: ChapterId,
	phase: RunPhase,
	participants: { number },
	spectators: { number },
	isLocalSpectator: boolean?,
	maxPartySize: number,
}

export type MansionTimerPayload = {
	active: boolean,
	remaining: number,
	total: number,
}

export type ObjectivePayload = {
	objectiveId: string,
	text: string,
	chapterId: ChapterId,
}

export type CheckpointPayload = {
	checkpointId: CheckpointId,
	userId: number,
	isPartyBest: boolean,
}

export type FailurePayload = {
	reason: FailureReason,
	title: string,
	detail: string,
	icon: string,
	restoreSeconds: number,
}

export type ChapterCompletedPayload = {
	chapterId: ChapterId,
	clearTime: number,
	runId: number,
}

export type TelemetrySummary = {
	runId: number,
	chapterId: ChapterId,
	partySize: number,
	inputTypes: { [number]: InputTypeLabel },
	timeToCell: number?,
	timeToGuardCorridor: number?,
	deathsByReason: { [string]: number },
	respawnDurations: { number },
	timeToFirstPlushieSqueak: number?,
	totalClearTime: number?,
	lastCheckpointReached: CheckpointId,
}

return table.freeze({})
