--!strict

local Tags = {
	Names = table.freeze({
		SpawnPoint = "SpawnPoint",
		Checkpoint = "Checkpoint",
		Interactable = "Interactable",
		PartyGate = "PartyGate",
		HazardVolume = "HazardVolume",
		GuardPatrolNode = "GuardPatrolNode",
		GuardCorridorBounds = "GuardCorridorBounds",
		LaserEmitter = "LaserEmitter",
		DebrisPlatform = "DebrisPlatform",
		RatArena = "RatArena",
		PlushieStation = "PlushieStation",
		LooseGrate = "LooseGrate",
		SewerExit = "SewerExit",
		NarrativeZone = "NarrativeZone",
		MansionPedestal = "MansionPedestal",
		CollapseZone = "CollapseZone",
		MansionGarageExit = "MansionGarageExit",
		MansionGarageDoor = "MansionGarageDoor",
		MansionGetawayCar = "MansionGetawayCar",
		MovingPlatform = "MovingPlatform",
		SweepingHazard = "SweepingHazard",
		PrisonCellDoor = "PrisonCellDoor",
	}),

	Attributes = table.freeze({
		Id = "Id",
		Chapter = "Chapter",
		Order = "Order",
		Kind = "Kind",
		Section = "Section",
		Wave = "Wave",
		BeatId = "BeatId",
		PairId = "PairId",
		Role = "Role",
		Moving = "Moving",
		Axis = "Axis",
		Distance = "Distance",
		Speed = "Speed",
		Phase = "Phase",
		Mode = "Mode",
		FailureReason = "FailureReason",
	}),

	InteractableIds = table.freeze({
		OpeningComputer = "OpeningComputer",
		ToiletShard = "ToiletShard",
		MaintenanceShovel = "MaintenanceShovel",
		MansionPedestal = "MansionPedestal",
		PlushieStation = "PlushieStation",
	}),

	HazardKinds = table.freeze({
		Sewage = "Sewage",
		Pit = "Pit",
	}),
}

return table.freeze(Tags)
