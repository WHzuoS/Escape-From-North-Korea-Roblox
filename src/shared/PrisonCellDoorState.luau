--!strict

export type DoorState = "Locked" | "Unlocked" | "Opening" | "Open" | "Closing"

export type DetailLevel = "Full" | "Standard"

export type SoundEvent =
	"Lock"
	| "Unlock"
	| "SlideOpen"
	| "SlideClose"
	| "CloseSlam"
	| "LockedRattle"
	| "ObstructionReverse"

export type DoorConfig = {
	doorId: string?,
	cellNumber: string?,
	locked: boolean?,
	openDuration: number?,
	closeDuration: number?,
	slideDistance: number?,
	slideDirection: number?,
	debounceSeconds: number?,
	requiredFlag: string?,
	requiredKeyAttribute: string?,
	autoCloseDelay: number?,
	obstructionCheckEnabled: boolean?,
	promptDistance: number?,
	promptHoldDuration: number?,
	gateId: string?,
	nextObjectiveId: string?,
	lockedHint: string?,
	soundLockId: string?,
	soundUnlockId: string?,
	soundSlideId: string?,
	soundCloseSlamId: string?,
	soundLockedRattleId: string?,
	soundVolume: number?,
}

export type ResolvedDoorConfig = {
	doorId: string,
	cellNumber: string,
	locked: boolean,
	openDuration: number,
	closeDuration: number,
	slideDistance: number,
	slideDirection: number,
	debounceSeconds: number,
	requiredFlag: string,
	requiredKeyAttribute: string,
	autoCloseDelay: number,
	obstructionCheckEnabled: boolean,
	promptDistance: number,
	promptHoldDuration: number,
	gateId: string,
	nextObjectiveId: string,
	lockedHint: string,
	soundLockId: string,
	soundUnlockId: string,
	soundSlideId: string,
	soundCloseSlamId: string,
	soundLockedRattleId: string,
	soundVolume: number,
}

export type StateTransition = {
	changed: boolean,
	previousState: DoorState,
	newState: DoorState,
	targetProgress: number?,
	duration: number?,
	soundEvent: SoundEvent?,
	reason: string?,
}

export type InteractResult = {
	accepted: boolean,
	unlocked: boolean,
	previousState: DoorState,
	newState: DoorState,
	targetProgress: number?,
	duration: number?,
	soundEvents: { SoundEvent },
	reason: string?,
}

export type DoorStateMachineImpl = {
	GetState: (self: DoorStateMachineImpl) -> DoorState,
	GetProgress: (self: DoorStateMachineImpl) -> number,
	SetProgress: (self: DoorStateMachineImpl, progress: number) -> (),
	IsLocked: (self: DoorStateMachineImpl) -> boolean,
	IsOpen: (self: DoorStateMachineImpl) -> boolean,
	IsMoving: (self: DoorStateMachineImpl) -> boolean,
	GetConfig: (self: DoorStateMachineImpl) -> ResolvedDoorConfig,
	CanInteract: (self: DoorStateMachineImpl, now: number?) -> (boolean, string?),
	RequestInteract: (
		self: DoorStateMachineImpl,
		hasAccess: boolean?,
		now: number?
	) -> InteractResult,
	Unlock: (self: DoorStateMachineImpl) -> StateTransition,
	Lock: (self: DoorStateMachineImpl) -> StateTransition,
	RequestOpen: (self: DoorStateMachineImpl) -> StateTransition,
	RequestClose: (self: DoorStateMachineImpl) -> StateTransition,
	NotifyMotionCompleted: (self: DoorStateMachineImpl) -> StateTransition,
	NotifyObstructionDetected: (
		self: DoorStateMachineImpl,
		currentProgress: number?
	) -> StateTransition,
	Reset: (self: DoorStateMachineImpl) -> (),
}

local States = table.freeze({
	Locked = "Locked" :: DoorState,
	Unlocked = "Unlocked" :: DoorState,
	Opening = "Opening" :: DoorState,
	Open = "Open" :: DoorState,
	Closing = "Closing" :: DoorState,
})

local DetailLevels = table.freeze({
	Full = "Full" :: DetailLevel,
	Standard = "Standard" :: DetailLevel,
})

local Attributes = table.freeze({
	DoorId = "DoorId",
	CellNumber = "CellNumber",
	State = "State",
	Locked = "Locked",
	OpenDuration = "OpenDuration",
	CloseDuration = "CloseDuration",
	SlideDistance = "SlideDistance",
	SlideDirection = "SlideDirection",
	DebounceSeconds = "DebounceSeconds",
	RequiredFlag = "RequiredFlag",
	RequiredKeyAttribute = "RequiredKeyAttribute",
	AutoCloseDelay = "AutoCloseDelay",
	ObstructionCheckEnabled = "ObstructionCheckEnabled",
	PromptDistance = "PromptDistance",
	PromptHoldDuration = "PromptHoldDuration",
	GateId = "GateId",
	NextObjectiveId = "NextObjectiveId",
	LockedHint = "LockedHint",
	SoundLockId = "SoundLockId",
	SoundUnlockId = "SoundUnlockId",
	SoundSlideId = "SoundSlideId",
	SoundCloseSlamId = "SoundCloseSlamId",
	SoundLockedRattleId = "SoundLockedRattleId",
	SoundVolume = "SoundVolume",
	DetailLevel = "DetailLevel",
})

local Defaults = table.freeze({
	DoorId = "",
	CellNumber = "01",
	Locked = true,
	OpenDuration = 1.35,
	CloseDuration = 1.25,
	SlideDistance = 5.10,
	SlideDirection = 1,
	DebounceSeconds = 0.45,
	RequiredFlag = "",
	RequiredKeyAttribute = "",
	AutoCloseDelay = 0,
	ObstructionCheckEnabled = true,
	PromptDistance = 8.5,
	PromptHoldDuration = 0,
	GateId = "",
	NextObjectiveId = "",
	LockedHint = "Cell door is locked.",
	SoundLockId = "rbxassetid://9120104391",
	SoundUnlockId = "rbxassetid://9120098454",
	SoundSlideId = "rbxassetid://9119207765",
	SoundCloseSlamId = "rbxassetid://9116701972",
	SoundLockedRattleId = "rbxassetid://9125690985",
	SoundVolume = 0.7,
})

local PrisonCellDoorState = {
	States = States,
	DetailLevels = DetailLevels,
	Attributes = Attributes,
	Defaults = Defaults,
}

local function clamp01(value: number): number
	if value < 0 then
		return 0
	end
	if value > 1 then
		return 1
	end
	return value
end

function PrisonCellDoorState.NormalizeDetailLevel(level: string?): DetailLevel
	if level == DetailLevels.Standard then
		return DetailLevels.Standard
	end
	return DetailLevels.Full
end

function PrisonCellDoorState.NormalizeDirection(dir: number?): number
	if dir ~= nil and dir < 0 then
		return -1
	end
	return 1
end

function PrisonCellDoorState.ComputeProportionalDuration(
	fullDuration: number,
	currentProgress: number,
	targetProgress: number
): number
	local delta = math.abs(clamp01(targetProgress) - clamp01(currentProgress))
	return math.max(0.05, math.max(0.05, fullDuration) * delta)
end

function PrisonCellDoorState.ComputeSlideOffset(
	slideDirection: number,
	slideDistance: number,
	progress: number
): number
	local dir = PrisonCellDoorState.NormalizeDirection(slideDirection)
	return dir * slideDistance * clamp01(progress)
end

function PrisonCellDoorState.ComputeLeafCFrame(
	closedPivot: CFrame,
	slideDirection: number,
	slideDistance: number,
	progress: number,
	makeCFrame: ((x: number, y: number, z: number) -> CFrame)?
): CFrame
	local offset = PrisonCellDoorState.ComputeSlideOffset(slideDirection, slideDistance, progress)
	local ctor = makeCFrame or CFrame.new
	return closedPivot * ctor(offset, 0, 0)
end

local function resolveConfig(config: DoorConfig?): ResolvedDoorConfig
	local src = config or {}
	return table.freeze({
		doorId = if type(src.doorId) == "string" then src.doorId else Defaults.DoorId,
		cellNumber = if type(src.cellNumber) == "string" and src.cellNumber ~= ""
			then src.cellNumber
			else Defaults.CellNumber,
		locked = if type(src.locked) == "boolean" then src.locked else Defaults.Locked,
		openDuration = if type(src.openDuration) == "number" and src.openDuration > 0
			then src.openDuration
			else Defaults.OpenDuration,
		closeDuration = if type(src.closeDuration) == "number" and src.closeDuration > 0
			then src.closeDuration
			else Defaults.CloseDuration,
		slideDistance = if type(src.slideDistance) == "number" and src.slideDistance > 0
			then src.slideDistance
			else Defaults.SlideDistance,
		slideDirection = PrisonCellDoorState.NormalizeDirection(src.slideDirection),
		debounceSeconds = if type(src.debounceSeconds) == "number"
				and src.debounceSeconds >= 0
			then src.debounceSeconds
			else Defaults.DebounceSeconds,
		requiredFlag = if type(src.requiredFlag) == "string"
			then src.requiredFlag
			else Defaults.RequiredFlag,
		requiredKeyAttribute = if type(src.requiredKeyAttribute) == "string"
			then src.requiredKeyAttribute
			else Defaults.RequiredKeyAttribute,
		autoCloseDelay = if type(src.autoCloseDelay) == "number"
				and src.autoCloseDelay >= 0
			then src.autoCloseDelay
			else Defaults.AutoCloseDelay,
		obstructionCheckEnabled = if type(src.obstructionCheckEnabled) == "boolean"
			then src.obstructionCheckEnabled
			else Defaults.ObstructionCheckEnabled,
		promptDistance = if type(src.promptDistance) == "number"
				and src.promptDistance > 0
			then src.promptDistance
			else Defaults.PromptDistance,
		promptHoldDuration = if type(src.promptHoldDuration) == "number"
				and src.promptHoldDuration >= 0
			then src.promptHoldDuration
			else Defaults.PromptHoldDuration,
		gateId = if type(src.gateId) == "string" then src.gateId else Defaults.GateId,
		nextObjectiveId = if type(src.nextObjectiveId) == "string"
			then src.nextObjectiveId
			else Defaults.NextObjectiveId,
		lockedHint = if type(src.lockedHint) == "string" and src.lockedHint ~= ""
			then src.lockedHint
			else Defaults.LockedHint,
		soundLockId = if type(src.soundLockId) == "string"
			then src.soundLockId
			else Defaults.SoundLockId,
		soundUnlockId = if type(src.soundUnlockId) == "string"
			then src.soundUnlockId
			else Defaults.SoundUnlockId,
		soundSlideId = if type(src.soundSlideId) == "string"
			then src.soundSlideId
			else Defaults.SoundSlideId,
		soundCloseSlamId = if type(src.soundCloseSlamId) == "string"
			then src.soundCloseSlamId
			else Defaults.SoundCloseSlamId,
		soundLockedRattleId = if type(src.soundLockedRattleId) == "string"
			then src.soundLockedRattleId
			else Defaults.SoundLockedRattleId,
		soundVolume = if type(src.soundVolume) == "number"
			then clamp01(src.soundVolume)
			else Defaults.SoundVolume,
	})
end

function PrisonCellDoorState.new(config: DoorConfig?, nowFn: (() -> number)?): DoorStateMachineImpl
	local resolved = resolveConfig(config)
	local clockFn: () -> number = nowFn or os.clock

	local state: DoorState = if resolved.locked then States.Locked else States.Unlocked
	local progress = 0
	local lastActionTime = -math.huge

	local machine = {} :: DoorStateMachineImpl

	function machine:GetState(): DoorState
		return state
	end

	function machine:GetProgress(): number
		return progress
	end

	function machine:SetProgress(nextProgress: number)
		progress = clamp01(nextProgress)
	end

	function machine:IsLocked(): boolean
		return state == States.Locked
	end

	function machine:IsOpen(): boolean
		return state == States.Open
	end

	function machine:IsMoving(): boolean
		return state == States.Opening or state == States.Closing
	end

	function machine:GetConfig(): ResolvedDoorConfig
		return resolved
	end

	function machine:CanInteract(now: number?): (boolean, string?)
		local currentTime = if now ~= nil then now else clockFn()
		if currentTime - lastActionTime < resolved.debounceSeconds then
			return false, "Debounced"
		end
		if state == States.Opening or state == States.Closing then
			return false, "Busy"
		end
		return true, nil
	end

	function machine:RequestInteract(hasAccess: boolean?, now: number?): InteractResult
		local currentTime = if now ~= nil then now else clockFn()
		local previous = state

		local allowed, rejectReason = self:CanInteract(currentTime)
		if not allowed then
			return {
				accepted = false,
				unlocked = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvents = {},
				reason = rejectReason,
			}
		end

		lastActionTime = currentTime

		if state == States.Locked then
			if hasAccess == true then
				state = States.Opening
				local duration = PrisonCellDoorState.ComputeProportionalDuration(
					resolved.openDuration,
					progress,
					1
				)
				return {
					accepted = true,
					unlocked = true,
					previousState = previous,
					newState = state,
					targetProgress = 1,
					duration = duration,
					soundEvents = { "Unlock" :: SoundEvent, "SlideOpen" :: SoundEvent },
					reason = nil,
				}
			end

			return {
				accepted = false,
				unlocked = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvents = { "LockedRattle" :: SoundEvent },
				reason = "Locked",
			}
		end

		if state == States.Unlocked then
			state = States.Opening
			local duration =
				PrisonCellDoorState.ComputeProportionalDuration(resolved.openDuration, progress, 1)
			return {
				accepted = true,
				unlocked = false,
				previousState = previous,
				newState = state,
				targetProgress = 1,
				duration = duration,
				soundEvents = { "SlideOpen" :: SoundEvent },
				reason = nil,
			}
		end

		if state == States.Open then
			state = States.Closing
			local duration =
				PrisonCellDoorState.ComputeProportionalDuration(resolved.closeDuration, progress, 0)
			return {
				accepted = true,
				unlocked = false,
				previousState = previous,
				newState = state,
				targetProgress = 0,
				duration = duration,
				soundEvents = { "SlideClose" :: SoundEvent },
				reason = nil,
			}
		end

		return {
			accepted = false,
			unlocked = false,
			previousState = previous,
			newState = state,
			targetProgress = nil,
			duration = nil,
			soundEvents = {},
			reason = "InvalidState",
		}
	end

	function machine:Unlock(): StateTransition
		local previous = state
		if state ~= States.Locked then
			return {
				changed = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = "NotLocked",
			}
		end
		state = States.Unlocked
		return {
			changed = true,
			previousState = previous,
			newState = state,
			targetProgress = nil,
			duration = nil,
			soundEvent = "Unlock",
			reason = nil,
		}
	end

	function machine:Lock(): StateTransition
		local previous = state
		if state ~= States.Unlocked then
			local reason = if state == States.Locked then "AlreadyLocked" else "DoorNotClosed"
			return {
				changed = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = reason,
			}
		end
		state = States.Locked
		progress = 0
		return {
			changed = true,
			previousState = previous,
			newState = state,
			targetProgress = nil,
			duration = nil,
			soundEvent = "Lock",
			reason = nil,
		}
	end

	function machine:RequestOpen(): StateTransition
		local previous = state
		if state == States.Locked then
			return {
				changed = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = "Locked",
			}
		end
		if state == States.Open or state == States.Opening then
			return {
				changed = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = "AlreadyOpen",
			}
		end

		state = States.Opening
		local duration =
			PrisonCellDoorState.ComputeProportionalDuration(resolved.openDuration, progress, 1)
		return {
			changed = true,
			previousState = previous,
			newState = state,
			targetProgress = 1,
			duration = duration,
			soundEvent = "SlideOpen",
			reason = nil,
		}
	end

	function machine:RequestClose(): StateTransition
		local previous = state
		if state == States.Locked then
			return {
				changed = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = "Locked",
			}
		end
		if state == States.Unlocked or state == States.Closing then
			return {
				changed = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = "AlreadyClosed",
			}
		end

		state = States.Closing
		local duration =
			PrisonCellDoorState.ComputeProportionalDuration(resolved.closeDuration, progress, 0)
		return {
			changed = true,
			previousState = previous,
			newState = state,
			targetProgress = 0,
			duration = duration,
			soundEvent = "SlideClose",
			reason = nil,
		}
	end

	function machine:NotifyMotionCompleted(): StateTransition
		local previous = state
		if state == States.Opening then
			progress = 1
			state = States.Open
			return {
				changed = true,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = nil,
			}
		end
		if state == States.Closing then
			progress = 0
			state = States.Unlocked
			return {
				changed = true,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = "CloseSlam",
				reason = nil,
			}
		end
		return {
			changed = false,
			previousState = previous,
			newState = state,
			targetProgress = nil,
			duration = nil,
			soundEvent = nil,
			reason = "NotMoving",
		}
	end

	function machine:NotifyObstructionDetected(currentProgress: number?): StateTransition
		local previous = state
		if state ~= States.Closing then
			return {
				changed = false,
				previousState = previous,
				newState = state,
				targetProgress = nil,
				duration = nil,
				soundEvent = nil,
				reason = "NotClosing",
			}
		end

		if currentProgress ~= nil then
			progress = clamp01(currentProgress)
		end

		state = States.Opening
		local duration =
			PrisonCellDoorState.ComputeProportionalDuration(resolved.openDuration, progress, 1)
		return {
			changed = true,
			previousState = previous,
			newState = state,
			targetProgress = 1,
			duration = duration,
			soundEvent = "ObstructionReverse",
			reason = "Obstructed",
		}
	end

	function machine:Reset()
		state = if resolved.locked then States.Locked else States.Unlocked
		progress = 0
		lastActionTime = -math.huge
	end

	return machine
end

return table.freeze(PrisonCellDoorState)
