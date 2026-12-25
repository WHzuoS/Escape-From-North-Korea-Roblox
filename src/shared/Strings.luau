--!strict

local Objectives: { [string]: string } = table.freeze({
	SendBaoMessage = "Send Big Bao a message",
	FindTool = "Find a tool",
	OpenCellDoor = "Open the cell door",
	GetPastGuard = "Get past the guard",
	CrossLaserRoom = "Cross the laser room",
	FindShovel = "Find a shovel",
	DigExitGrate = "Dig through the exit grate",
	CrossSewer = "Cross the sewer",
	DefeatRat = "Lure the rat onto the grate",
	ReachSewerExit = "Reach the sewer exit",
	StealUnderwear = "Steal Big Kim's underwear",
	GetToGarage = "Get to the garage",
	EscapeComplete = "Escape complete!",
})

local Strings = {
	Characters = table.freeze({
		BigBao = "Big Bao",
		BigKim = "Big Kim",
		Guard = "Guard",
		System = "SYSTEM",
	}),

	Chapters = table.freeze({
		Chapter1 = "Chapter 1: Prison & Sewer Escape",
		Mansion = "Mansion Prototype: Royal Heist",
	}),

	Objectives = Objectives,

	Narrative = table.freeze({
		OpeningIntro = "Your contraband laptop flickers on. Time to message Big Bao before the guards notice.",
		OpeningDistressMessage = "Bao! They banned smiling on Tuesdays. Get me out of here!",
		OpeningBaoReply = "Got your signal! Break out through the sewers—I'll meet you outside! Wait... someone's knocking—",
		OpeningArrest = "Busted! Message intercepted. Welcome to Big Kim's five-star cell.",
		GuardCorridor = "Wait for the guard to turn away, then sprint past when his spotlight blinks.",
		MaintenanceRoom = "Grab the shovel by the wall and pry open that sewer grate.",
		BaoMaintenanceRadio = "Static clears: \"It's Bao! Follow the sewer out to the Town square. Blend into the ceremony to reach Big Kim's mansion!\"",
		SewerDrop = "Toxic sewage below! Hop across the debris toward the rat tunnel.",
		RatArenaEntry = "A giant sewer rat guards the gate! It gets tired after a charge—squeak the Big Kim plushie to lure it onto the loose grate.",
		RatDefeated = "The rat smashed right through! Exit gate unlocked—run for the surface!",
		MansionTheftAlert = "You swiped Big Kim's royal underwear! Wait—the garage keycard is clipped right to the waistband!",
		MansionAlarm = "SECURITY ALERT: Royal Dignity Compromised! Get to the garage before the mansion collapses!",
		GarageEscape = "Keycard accepted! Pile into Big Kim's getaway car and floor it!",
	}),

	Hints = table.freeze({
		NeedSharpTool = "Need something sharp to pick the lock.",
		NeedShovel = "Need a shovel to clear this grate.",
		WaitForRatTired = "Wait until it's tired!",
		NeedKeycard = "Grab Big Kim's keycard first!",
		RatGateLocked = "Lure the giant rat onto the loose grate!",
	}),

	Prompts = table.freeze({
		OpeningComputer = table.freeze({
			actionText = "Send Message",
			objectText = "Makeshift Computer",
		}),
		ToiletShard = table.freeze({
			actionText = "Take Shard",
			objectText = "Metal Shard",
		}),
		CellDoor = table.freeze({
			actionText = "Pick Lock",
			objectText = "Cell Door",
		}),
		MaintenanceShovel = table.freeze({
			actionText = "Take Shovel",
			objectText = "Maintenance Shovel",
		}),
		SewerGrate = table.freeze({
			actionText = "Dig Open",
			objectText = "Exit Grate",
		}),
		PlushieStation = table.freeze({
			actionText = "Squeak Plushie",
			objectText = "Big Kim Plushie",
		}),
		MansionPedestal = table.freeze({
			actionText = "Steal",
			objectText = "Royal Underwear",
		}),
		MansionGarageExit = table.freeze({
			actionText = "Escape",
			objectText = "Garage Door",
		}),
	}),

	Failures = table.freeze({
		CaughtByGuard = table.freeze({
			title = "CAUGHT BY GUARD",
			detail = "Spotted in the spotlight! Wait for the patrol turn before moving.",
			icon = "flashlight",
		}),
		HitByLaser = table.freeze({
			title = "HIT BY LASER",
			detail = "Tripped the security beam! Cross during the safe window.",
			icon = "laser",
		}),
		FellInSewage = table.freeze({
			title = "FELL IN SEWAGE",
			detail = "Splash! Stick to the floating debris.",
			icon = "hazard",
		}),
		HitByRat = table.freeze({
			title = "HIT BY GIANT RAT",
			detail = "Flattened by the charge! Dodge aside, then squeak the plushie.",
			icon = "rat",
		}),
		MansionDebris = table.freeze({
			title = "HIT BY DEBRIS",
			detail = "Watch the ground markers for falling chunks!",
			icon = "debris",
		}),
		MansionTimeout = table.freeze({
			title = "MANSION COLLAPSED",
			detail = "Out of time! Sprint straight to the garage after the theft.",
			icon = "timer",
		}),
	}),

	UI = table.freeze({
		Replay = "Replay",
		ClearTimeLabel = "Clear Time",
		ChapterCompleteTitle = "ESCAPED!",
		CheckpointReached = "Checkpoint Reached",
		SpectatorPill = "Spectating — joining next run",
		InteractButton = "USE",
		CatchUpButton = "Rejoin Party",
		SwitchToMansion = "Play Mansion Prototype",
		SwitchToChapter1 = "Play Chapter 1",
		MansionTimerLabel = "COLLAPSE",
	}),
}

function Strings.GetObjective(objectiveId: string): string
	local text = Objectives[objectiveId]
	if type(text) == "string" and text ~= "" then
		return text
	end
	return objectiveId
end

return table.freeze(Strings)
