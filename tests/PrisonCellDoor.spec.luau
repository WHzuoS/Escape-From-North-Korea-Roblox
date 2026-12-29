--!strict

local roblox = require("@lune/roblox")
local PrisonCellDoorState = require("../src/shared/PrisonCellDoorState")

local CFrameCtor = roblox.CFrame
local Vector3Ctor = roblox.Vector3

local function createClock(initial: number): (() -> number, (delta: number) -> ())
	local now = initial
	return function(): number
		return now
	end, function(delta: number)
		now += delta
	end
end

local function assertApprox(actual: number, expected: number, eps: number, label: string)
	assert(
		math.abs(actual - expected) <= eps,
		`{label}: expected {expected}, got {actual} (eps {eps})`
	)
end

local function assertVec3Approx(actual: Vector3, expected: Vector3, eps: number, label: string)
	assertApprox(actual.X, expected.X, eps, `{label}.X`)
	assertApprox(actual.Y, expected.Y, eps, `{label}.Y`)
	assertApprox(actual.Z, expected.Z, eps, `{label}.Z`)
end

return {
	["exports frozen States, Attributes, and Defaults tables"] = function()
		assert(table.isfrozen(PrisonCellDoorState), "PrisonCellDoorState must be frozen")
		assert(table.isfrozen(PrisonCellDoorState.States), "States must be frozen")
		assert(table.isfrozen(PrisonCellDoorState.Attributes), "Attributes must be frozen")
		assert(table.isfrozen(PrisonCellDoorState.Defaults), "Defaults must be frozen")
		assert(PrisonCellDoorState.States.Locked == "Locked", "Locked state mismatch")
		assert(PrisonCellDoorState.States.Unlocked == "Unlocked", "Unlocked state mismatch")
		assert(PrisonCellDoorState.States.Opening == "Opening", "Opening state mismatch")
		assert(PrisonCellDoorState.States.Open == "Open", "Open state mismatch")
		assert(PrisonCellDoorState.States.Closing == "Closing", "Closing state mismatch")
	end,

	["enforces full Locked -> Unlocked -> Opening -> Open -> Closing -> Locked lifecycle"] = function()
		local nowFn, advance = createClock(10.0)
		local door = PrisonCellDoorState.new({
			doorId = "Cell01",
			cellNumber = "01",
			locked = true,
			openDuration = 1.4,
			closeDuration = 1.2,
			debounceSeconds = 0.4,
		}, nowFn)

		assert(door:GetState() == "Locked", "Expected initial Locked state")
		assert(door:IsLocked(), "Expected IsLocked() == true")
		assert(not door:IsOpen(), "Expected IsOpen() == false")
		assert(not door:IsMoving(), "Expected IsMoving() == false")

		-- Unauthorized interaction is rejected and rattles the lock
		local rejected = door:RequestInteract(false)
		assert(not rejected.accepted, "Unauthorized interact on Locked door must be rejected")
		assert(rejected.reason == "Locked", "Expected reason 'Locked'")
		assert(door:GetState() == "Locked", "State must remain Locked after rejection")
		assert(
			#rejected.soundEvents == 1 and rejected.soundEvents[1] == "LockedRattle",
			"Expected LockedRattle sound event"
		)

		-- Explicit unlock transitions to Unlocked without opening
		local unlockTx = door:Unlock()
		assert(unlockTx.changed and unlockTx.newState == "Unlocked", "Expected Unlocked")
		assert(unlockTx.soundEvent == "Unlock", "Expected Unlock sound event")
		assert(not door:IsLocked(), "Expected IsLocked() == false")

		-- Advance past debounce, interact to start Opening
		advance(0.5)
		local openRes = door:RequestInteract(false)
		assert(openRes.accepted and openRes.newState == "Opening", "Expected Opening")
		assert(openRes.targetProgress == 1, "Expected targetProgress == 1")
		assertApprox(openRes.duration :: number, 1.4, 1e-4, "Open duration")
		assert(door:IsMoving(), "Expected IsMoving() == true")

		-- Motion completes -> Open
		local openedTx = door:NotifyMotionCompleted()
		assert(openedTx.changed and openedTx.newState == "Open", "Expected Open")
		assert(door:IsOpen(), "Expected IsOpen() == true")
		assertApprox(door:GetProgress(), 1, 1e-4, "Open progress")

		-- Cannot lock while open
		local badLock = door:Lock()
		assert(not badLock.changed and badLock.reason == "DoorNotClosed", "Lock must fail open")

		-- Advance past debounce, interact to start Closing
		advance(0.5)
		local closeRes = door:RequestInteract(false)
		assert(closeRes.accepted and closeRes.newState == "Closing", "Expected Closing")
		assert(closeRes.targetProgress == 0, "Expected targetProgress == 0")
		assertApprox(closeRes.duration :: number, 1.2, 1e-4, "Close duration")

		-- Closing completes -> Unlocked with CloseSlam SFX
		local closedTx = door:NotifyMotionCompleted()
		assert(closedTx.changed and closedTx.newState == "Unlocked", "Expected Unlocked")
		assert(closedTx.soundEvent == "CloseSlam", "Expected CloseSlam sound event")
		assertApprox(door:GetProgress(), 0, 1e-4, "Closed progress")

		-- Lock while closed succeeds
		local lockTx = door:Lock()
		assert(lockTx.changed and lockTx.newState == "Locked", "Expected Locked")
		assert(lockTx.soundEvent == "Lock", "Expected Lock sound event")
	end,

	["authorized interact while Locked unlocks and immediately begins Opening"] = function()
		local nowFn = createClock(5.0)
		local door = PrisonCellDoorState.new({
			locked = true,
			openDuration = 1.5,
			debounceSeconds = 0.3,
		}, nowFn)

		local res = door:RequestInteract(true)
		assert(res.accepted, "Authorized interact must be accepted")
		assert(res.unlocked, "Expected unlocked == true")
		assert(res.previousState == "Locked", "Expected previousState == Locked")
		assert(res.newState == "Opening", "Expected immediate transition to Opening")
		assert(#res.soundEvents == 2, "Expected Unlock + SlideOpen sound events")
		assert(res.soundEvents[1] == "Unlock", "First sound must be Unlock")
		assert(res.soundEvents[2] == "SlideOpen", "Second sound must be SlideOpen")
	end,

	["anti-spam debounce and busy guards prevent overlapping interactions"] = function()
		local nowFn, advance = createClock(1.0)
		local door = PrisonCellDoorState.new({
			locked = false,
			openDuration = 1.0,
			debounceSeconds = 0.5,
		}, nowFn)

		local first = door:RequestInteract(false)
		assert(first.accepted and first.newState == "Opening", "First interact should open")

		-- Immediate spam rejected by debounce
		advance(0.1)
		local spam = door:RequestInteract(false)
		assert(not spam.accepted and spam.reason == "Debounced", "Rapid spam must debounce")

		-- After debounce window, still Opening -> rejected as Busy
		advance(0.6)
		local busy = door:RequestInteract(false)
		assert(not busy.accepted and busy.reason == "Busy", "Moving door must reject as Busy")

		-- After motion completes -> accepted to close
		door:NotifyMotionCompleted()
		advance(0.1)
		local closeRes = door:RequestInteract(false)
		assert(closeRes.accepted and closeRes.newState == "Closing", "Should close once Open")
	end,

	["player obstruction during Closing reverses smoothly with proportional duration"] = function()
		local nowFn, advance = createClock(0)
		local door = PrisonCellDoorState.new({
			locked = false,
			openDuration = 2.0,
			closeDuration = 1.0,
			debounceSeconds = 0.2,
		}, nowFn)

		-- Obstruction ignored when not Closing
		local ignored = door:NotifyObstructionDetected(0.5)
		assert(
			not ignored.changed and ignored.reason == "NotClosing",
			"Must ignore when not closing"
		)

		door:RequestInteract(false)
		door:NotifyMotionCompleted()
		advance(0.5)
		local closeRes = door:RequestInteract(false)
		assert(closeRes.newState == "Closing", "Expected Closing")

		-- Player steps in doorway at 45% open
		local rev = door:NotifyObstructionDetected(0.45)
		assert(rev.changed, "Obstruction must reverse closing door")
		assert(rev.newState == "Opening", "Expected reversal to Opening")
		assert(rev.targetProgress == 1, "Expected targetProgress == 1")
		assert(rev.soundEvent == "ObstructionReverse", "Expected ObstructionReverse event")
		assertApprox(rev.duration :: number, 1.1, 1e-4, "Proportional reversal duration")
	end,

	["ComputeLeafCFrame uses pure relative CFrames for arbitrary positions and rotations"] = function()
		local closedPos = Vector3Ctor.new(123, 45, -67)
		local slideDist = 5.1

		-- Slide offset clamping & direction normalization
		assertApprox(
			PrisonCellDoorState.ComputeSlideOffset(1, slideDist, 0.5),
			2.55,
			1e-4,
			"Positive half offset"
		)
		assertApprox(
			PrisonCellDoorState.ComputeSlideOffset(-1, slideDist, 1.5),
			-slideDist,
			1e-4,
			"Negative clamped offset"
		)

		-- Unrotated door, +X slide
		local base0 = CFrameCtor.new(closedPos)
		assertVec3Approx(
			PrisonCellDoorState.ComputeLeafCFrame(base0, 1, slideDist, 0, CFrameCtor.new).Position,
			closedPos,
			1e-4,
			"Unrotated closed"
		)
		assertVec3Approx(
			PrisonCellDoorState.ComputeLeafCFrame(base0, 1, slideDist, 0.5, CFrameCtor.new).Position,
			closedPos + Vector3Ctor.new(2.55, 0, 0),
			1e-4,
			"Unrotated half"
		)
		assertVec3Approx(
			PrisonCellDoorState.ComputeLeafCFrame(base0, 1, slideDist, 1.5, CFrameCtor.new).Position,
			closedPos + Vector3Ctor.new(slideDist, 0, 0),
			1e-4,
			"Clamped open"
		)

		-- Negative slide direction
		assertVec3Approx(
			PrisonCellDoorState.ComputeLeafCFrame(base0, -1, slideDist, 1, CFrameCtor.new).Position,
			closedPos + Vector3Ctor.new(-slideDist, 0, 0),
			1e-4,
			"Negative slide direction"
		)

		-- Rotated 90 degrees around Y (local +X maps to world -Z)
		local base90 = CFrameCtor.new(closedPos) * CFrameCtor.Angles(0, math.rad(90), 0)
		local expectedOpen90 = base90 * CFrameCtor.new(slideDist, 0, 0)
		assertVec3Approx(
			PrisonCellDoorState.ComputeLeafCFrame(base90, 1, slideDist, 1, CFrameCtor.new).Position,
			expectedOpen90.Position,
			1e-4,
			"Rotated 90 deg slide"
		)

		-- Rotated -90 degrees around Y with slideDirection = -1 (local -X maps to world -Z)
		local baseNeg90 = CFrameCtor.new(-8.5, 4.5, -23.5) * CFrameCtor.Angles(0, -math.rad(90), 0)
		local openNeg90 =
			PrisonCellDoorState.ComputeLeafCFrame(baseNeg90, -1, slideDist, 1, CFrameCtor.new)
		assertVec3Approx(
			openNeg90.Position,
			Vector3Ctor.new(-8.5, 4.5, -23.5 - slideDist),
			1e-4,
			"Rotated -90 deg negative slide"
		)
	end,

	["multiple doors operate completely independently and Reset restores initial lock"] = function()
		local nowFn, advance = createClock(0)
		local d1 =
			PrisonCellDoorState.new({ doorId = "D1", locked = true, debounceSeconds = 0.2 }, nowFn)
		local d2 =
			PrisonCellDoorState.new({ doorId = "D2", locked = false, debounceSeconds = 0.2 }, nowFn)
		local d3 =
			PrisonCellDoorState.new({ doorId = "D3", locked = true, debounceSeconds = 0.2 }, nowFn)

		d2:RequestInteract(false)
		d2:NotifyMotionCompleted()
		assert(d2:GetState() == "Open", "D2 must be Open")
		assert(d1:GetState() == "Locked", "D1 must stay Locked")
		assert(d3:GetState() == "Locked", "D3 must stay Locked")

		advance(0.5)
		d1:RequestInteract(true)
		d1:NotifyMotionCompleted()
		assert(d1:GetState() == "Open", "D1 must now be Open")
		assert(d3:GetState() == "Locked", "D3 must still be Locked")

		d1:Reset()
		d2:Reset()
		assert(d1:GetState() == "Locked", "D1 must reset to Locked")
		assert(d2:GetState() == "Unlocked", "D2 must reset to Unlocked")
		assertApprox(d1:GetProgress(), 0, 1e-4, "D1 progress reset")
		assertApprox(d2:GetProgress(), 0, 1e-4, "D2 progress reset")
	end,

	["exports frozen DetailLevels and normalizes invalid detail levels to Full"] = function()
		assert(table.isfrozen(PrisonCellDoorState.DetailLevels), "DetailLevels must be frozen")
		assert(PrisonCellDoorState.DetailLevels.Full == "Full", "Full detail level mismatch")
		assert(
			PrisonCellDoorState.DetailLevels.Standard == "Standard",
			"Standard detail level mismatch"
		)
		assert(
			PrisonCellDoorState.Attributes.DetailLevel == "DetailLevel",
			"DetailLevel attribute name mismatch"
		)
		assert(
			PrisonCellDoorState.NormalizeDetailLevel("Standard") == "Standard",
			"Standard must normalize to Standard"
		)
		assert(
			PrisonCellDoorState.NormalizeDetailLevel("Full") == "Full",
			"Full must normalize to Full"
		)
		assert(PrisonCellDoorState.NormalizeDetailLevel(nil) == "Full", "nil must default to Full")
		assert(
			PrisonCellDoorState.NormalizeDetailLevel("Unknown") == "Full",
			"unknown string must default to Full"
		)
	end,
}
