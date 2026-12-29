--!strict

local Objectives: { [string]: string } = table.freeze({
	CollectComputerParts = "Find computer parts (0/4)",
	CollectComputerParts_1 = "Find computer parts (1/4)",
	CollectComputerParts_2 = "Find computer parts (2/4)",
	CollectComputerParts_3 = "Find computer parts (3/4)",
	BuildComputer = "Build the computer in your hut",
	SendBaoMessage = "Text Big Bao",
	FindTool = "Find a tool",
	OpenCellDoor = "Open the cell door",
	GetPastGuard = "Get past the guard",
	ReachControlRoom = "Reach the Floor 2 Control Room",
	DisableLaserGate = "Disable the security laser wall",
	EnterSecurityWing = "Enter the NE Security Wing",
	CrossLaserRoom = "Cross the laser room",
	CrossCatwalk = "Cross the security catwalk",
	FindShovel = "Find a shovel",
	DigShaft = "Dig down the maintenance shaft",
	DigExitGrate = "Dig through the exit grate",
	CrossSewer = "Cross the sewer",
	DefeatRat = "Lure the rat onto the grate",
	ReachSewerExit = "Climb the escape shaft to exit",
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

	ComputerPieces = table.freeze({
		Monitor = "Cracked Monitor",
		Keyboard = "Salvaged Keyboard",
		Tower = "Scrap Computer Tower",
		Antenna = "Contraband Wi-Fi Antenna",
	}),

	Narrative = table.freeze({
		OpeningIntro = "Curfew is on! Search the village for 4 computer parts, assemble them on your hut workbench, and text Big Bao.",
		ComputerPartsComplete = "All 4 parts found! Head back to your thatched hut workbench to assemble the computer.",
		ComputerAssembled = "The makeshift computer boots up with a hum! Text Big Bao before the curfew patrol hears!",
		OpeningDistressMessage = "Bao! Curfew guards are everywhere. Get me out of this village!",
		OpeningBaoReply = "Got your text! Stay low—wait, they traced your antenna! Guards at your hut door—",
		OpeningArrest = "Busted! Curfew guards raided your hut. Welcome to Big Kim's brick prison cell.",
		CellblockEntry = "Two stories of cellblocks ahead! Use crates, benches, and pillars to dodge the Floor 1 guards and reach a staircase.",
		GuardCorridor = "Wait for the guard to turn away, then sprint past when his spotlight blinks.",
		UpperWalkway = "You're on Floor 2! Watch the guards below from the catwalk and sneak past the upper guard to the Control Room.",
		ControlRoomReached = "Control Room! Hit the laser override console to shut down the NE security barrier.",
		GarageTrapGag = "Big Kim's entire garrison is parked behind that garage door! Try the Maintenance Room north of the Security Office instead.",
		DigShaftRoom = "Found the dirt dig shaft! Grab the shovel from the shelves and dig through all 5 layers to reach the sewers.",
		SecurityCatwalk = "Big Kim blew the security budget on moving catwalks and spinning lasers! Time your jumps and don't look down!",
		MaintenanceRoom = "Grab the shovel by the wall and pry open that sewer grate.",
		BaoMaintenanceRadio = "Static clears: \"It's Bao! Follow the sewer out to the Town square. Blend into the ceremony to reach Big Kim's mansion!\"",
		SewerDrop = "Toxic sewage below! Hop across the debris toward the rat tunnel.",
		SewerMidpoint = "Halfway through the sewers! Watch the flashing rafts—they sink fast—and hop over the spinning turbine ahead!",
		RatArenaEntry = "A giant sewer rat guards the gate! It gets tired after a charge—squeak the Big Kim plushie to lure it onto the loose grate.",
		RatDefeated = "The rat smashed right through! Climb the maintenance lift up to daylight!",
		EscapeShaft = "Ride the lift up the escape shaft and hit the surface exit!",
		MansionFoyer = "You're inside Big Kim's palace! Cross the chandelier chasm to reach the Portrait Gallery.",
		MansionGallery = "Security lasers and sweeping beams ahead! Weave through the Royal Portrait Gallery to reach the bedroom.",
		MansionTheftAlert = "You swiped Big Kim's royal underwear! Wait—the garage keycard is clipped right to the waistband!",
		MansionAlarm = "SECURITY ALERT: Royal Dignity Compromised! Get to the garage before the mansion collapses!",
		MansionCourtyard = "The floor gave way! Leap across the crumbling chasm and dodge the courtyard sweepers—the garage is right ahead!",
		GarageEscape = "Keycard accepted! Pile into Big Kim's getaway car and floor it!",
	}),

	Hints = table.freeze({
		NeedComputerParts = "Find all 4 computer parts around the village first.",
		NeedSharpTool = "Need something sharp to pick the lock.",
		NeedShovel = "Need a shovel to clear this grate.",
		WaitForRatTired = "Wait until it's tired!",
		NeedKeycard = "Grab Big Kim's keycard first!",
		RatGateLocked = "Lure the giant rat onto the loose grate!",
	}),

	Prompts = table.freeze({
		ComputerPiece = table.freeze({
			actionText = "Collect Part",
			objectText = "Computer Part",
		}),
		AssembleComputer = table.freeze({
			actionText = "Assemble Computer",
			objectText = "Makeshift Workbench",
		}),
		OpeningComputer = table.freeze({
			actionText = "Text Big Bao",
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
		ControlRoomSwitch = table.freeze({
			actionText = "Disable Lasers",
			objectText = "Laser Override Console",
		}),
		GarageSwitch = table.freeze({
			actionText = "Open Garage",
			objectText = "Garage Shutter Switch",
		}),
		DigDirtLayer = table.freeze({
			actionText = "Dig Layer",
			objectText = "Dirt Shaft Layer",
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
		CaughtBySoldiers = table.freeze({
			title = "BLOCKED BY GARRISON",
			detail = "Big Kim's soldiers have the garage locked down! Look for another way out through Maintenance.",
			icon = "soldiers",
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
		FellInPit = table.freeze({
			title = "FELL INTO CHASM",
			detail = "Watch your footing! Time the moving platforms.",
			icon = "pit",
		}),
		HitBySweeper = table.freeze({
			title = "HIT BY SWEEPER",
			detail = "Jump over spinning beams and dodge sliding barriers!",
			icon = "sweeper",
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
