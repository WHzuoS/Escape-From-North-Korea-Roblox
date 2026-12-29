--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local ComputerAssemblyState = require(Shared:WaitForChild("ComputerAssemblyState"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local RunStateService = require(ServerRoot:WaitForChild("Services"):WaitForChild("RunStateService"))

local OpeningController = {
	Priority = 30,
}

local WORKBENCH_PROMPT_NAME = "OpeningComputerPrompt"
local PIECE_PROMPT_NAME = "ComputerPiecePrompt"
local MESSAGE_BEAT_DELAY_SECONDS = 1.2
local CELL_CHECKPOINT_ID = "Cell"
local INITIAL_OBJECTIVE_ID = "CollectComputerParts"
local BUILD_OBJECTIVE_ID = "BuildComputer"
local SEND_OBJECTIVE_ID = "SendBaoMessage"
local POST_ARREST_OBJECTIVE_ID = "FindTool"
local TELEPORT_HEIGHT_OFFSET = 3.2

local GHOST_COLOR = Color3.fromRGB(90, 220, 255)
local GHOST_TRANSPARENCY = 0.78
local POWER_SCREEN_COLOR = Color3.fromRGB(70, 200, 245)
local POWER_LED_COLOR = Color3.fromRGB(90, 255, 165)

local PIECE_FLAG_MAP: { [string]: string } = {
	Monitor = ChapterConfig.Flags.HasComputerMonitor,
	Keyboard = ChapterConfig.Flags.HasComputerKeyboard,
	Tower = ChapterConfig.Flags.HasComputerTower,
	Antenna = ChapterConfig.Flags.HasComputerAntenna,
}

-- Staggered offsets keep all 5 active participants spaced inside the 6x6 Cell checkpoint pad.
local CELL_FAN_OUT_OFFSETS: { Vector3 } = {
	Vector3.new(0, 0, 0),
	Vector3.new(-2.1, 0, -1.6),
	Vector3.new(2.1, 0, -1.6),
	Vector3.new(-2.1, 0, 1.6),
	Vector3.new(2.1, 0, 1.6),
}

type SavedPartState = {
	part: BasePart,
	transparency: number,
	canCollide: boolean,
}

type PickupRecord = {
	instance: Instance,
	pieceId: string,
	prompt: ProximityPrompt,
	connection: RBXScriptConnection,
	parts: { SavedPartState },
	lights: { Light },
	highlights: { Highlight },
}

type DeskPartRecord = {
	part: BasePart,
	solidColor: Color3,
	solidMaterial: Enum.Material,
	solidTransparency: number,
	solidCanCollide: boolean,
	isPowerScreen: boolean,
	isPowerLed: boolean,
	lights: { PointLight },
}

type DeskSlotRecord = {
	instance: Instance,
	pieceId: string,
	parts: { DeskPartRecord },
}

local assemblyState = ComputerAssemblyState.new()

local workbenchPrompts: { [Instance]: ProximityPrompt } = {}
local workbenchConnections: { [Instance]: RBXScriptConnection } = {}
local pickupRecords: { [Instance]: PickupRecord } = {}
local deskSlotRecords: { [Instance]: DeskSlotRecord } = {}
local lifecycleConnections: { RBXScriptConnection } = {}
local resetConnection: RunStateService.Connection? = nil

local openingEvent: RemoteEvent? = nil
local sequenceToken = 0
local initialized = false
local started = false

local function isChapter1Active(): boolean
	return RunStateService.GetChapterId() == ChapterConfig.Chapters.Chapter1
end

local function matchesChapter1(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == ChapterConfig.Chapters.Chapter1
end

local function isOpeningComputer(instance: Instance): boolean
	if not CollectionService:HasTag(instance, Tags.Names.Interactable) then
		return false
	end
	if instance:GetAttribute(Tags.Attributes.Id) ~= Tags.InteractableIds.OpeningComputer then
		return false
	end
	return matchesChapter1(instance)
end

local function getPromptParent(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
		return instance
	elseif instance:IsA("Model") then
		if instance.PrimaryPart ~= nil then
			return instance.PrimaryPart
		end
		return instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function getPieceDisplayName(pieceId: string): string
	local mapped = Strings.ComputerPieces[pieceId]
	if type(mapped) == "string" and mapped ~= "" then
		return mapped
	end
	return pieceId
end

local function resolveMaterial(rawName: any, fallback: Enum.Material): Enum.Material
	if type(rawName) ~= "string" or rawName == "" then
		return fallback
	end
	local ok, mat = pcall(function()
		return (Enum.Material :: any)[rawName]
	end)
	if ok and typeof(mat) == "EnumItem" then
		return mat :: Enum.Material
	end
	return fallback
end

local function getObjectiveForCount(collectedCount: number, totalCount: number): string
	if collectedCount <= 0 then
		return INITIAL_OBJECTIVE_ID
	elseif collectedCount >= totalCount then
		return BUILD_OBJECTIVE_ID
	end
	return `CollectComputerParts_{collectedCount}`
end

local function applyDeskSlotVisual(record: DeskSlotRecord, isCollected: boolean, isPowered: boolean)
	for _, entry in record.parts do
		local part = entry.part
		if part.Parent == nil then
			continue
		end

		if not isCollected then
			part.Color = GHOST_COLOR
			part.Material = Enum.Material.Neon
			part.Transparency = GHOST_TRANSPARENCY
			part.CanCollide = false
			for _, light in entry.lights do
				if light.Parent ~= nil then
					light.Enabled = false
				end
			end
		elseif isPowered and entry.isPowerScreen then
			part.Color = POWER_SCREEN_COLOR
			part.Material = Enum.Material.Neon
			part.Transparency = entry.solidTransparency
			part.CanCollide = entry.solidCanCollide
			for _, light in entry.lights do
				if light.Parent ~= nil then
					light.Enabled = true
				end
			end
		elseif isPowered and entry.isPowerLed then
			part.Color = POWER_LED_COLOR
			part.Material = Enum.Material.Neon
			part.Transparency = entry.solidTransparency
			part.CanCollide = entry.solidCanCollide
			for _, light in entry.lights do
				if light.Parent ~= nil then
					light.Enabled = true
				end
			end
		else
			part.Color = entry.solidColor
			part.Material = entry.solidMaterial
			part.Transparency = entry.solidTransparency
			part.CanCollide = entry.solidCanCollide
			for _, light in entry.lights do
				if light.Parent ~= nil then
					light.Enabled = false
				end
			end
		end
	end
end

local function refreshAllDeskSlots()
	local isAssembled = assemblyState:IsAssembled()
	for _, record in deskSlotRecords do
		local hasPiece = assemblyState:HasPiece(record.pieceId)
		applyDeskSlotVisual(record, hasPiece, isAssembled)
	end
end

local function setPickupVisualVisible(record: PickupRecord, visible: boolean)
	for _, saved in record.parts do
		if saved.part.Parent ~= nil then
			saved.part.Transparency = if visible then saved.transparency else 1
			saved.part.CanCollide = if visible then saved.canCollide else false
		end
	end
	for _, light in record.lights do
		if light.Parent ~= nil then
			light.Enabled = visible
		end
	end
	for _, highlight in record.highlights do
		if highlight.Parent ~= nil then
			highlight.Enabled = visible
		end
	end
	if record.prompt.Parent ~= nil then
		record.prompt.Enabled = visible
	end
end

local function refreshAllPickups()
	local active = isChapter1Active()
		and not RunStateService.GetPartyFlag(ChapterConfig.Flags.OpeningMessageSent)
	for _, record in pickupRecords do
		local shouldShow = active
			and not assemblyState:HasPiece(record.pieceId)
			and not assemblyState:IsAssembled()
		setPickupVisualVisible(record, shouldShow)
	end
end

local function syncWorkbenchPrompts()
	local active = isChapter1Active()
		and not RunStateService.GetPartyFlag(ChapterConfig.Flags.OpeningMessageSent)
		and not assemblyState:IsMessageSent()

	local actionText: string
	local objectText: string
	if assemblyState:IsAssembled() then
		actionText = Strings.Prompts.OpeningComputer.actionText
		objectText = Strings.Prompts.OpeningComputer.objectText
	elseif assemblyState:IsReadyToAssemble() then
		actionText = Strings.Prompts.AssembleComputer.actionText
		objectText = Strings.Prompts.AssembleComputer.objectText
	else
		local collected = assemblyState:GetCollectedCount()
		local total = assemblyState:GetTotalCount()
		actionText = `Inspect ({collected}/{total} Parts)`
		objectText = Strings.Prompts.AssembleComputer.objectText
	end

	for _, prompt in workbenchPrompts do
		if prompt.Parent ~= nil then
			prompt.ActionText = actionText
			prompt.ObjectText = objectText
			prompt.Enabled = active
		end
	end
end

local function setWorkbenchPromptsEnabled(enabled: boolean)
	for _, prompt in workbenchPrompts do
		if prompt.Parent ~= nil then
			prompt.Enabled = enabled
		end
	end
end

local function findCellCheckpointCFrame(): CFrame?
	local fallback: CFrame? = nil

	for _, instance in CollectionService:GetTagged(Tags.Names.Checkpoint) do
		if instance:GetAttribute(Tags.Attributes.Id) ~= CELL_CHECKPOINT_ID then
			continue
		end
		local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= nil and chapterAttr ~= ChapterConfig.Chapters.Chapter1 then
			continue
		end

		local cf: CFrame? = nil
		if instance:IsA("BasePart") then
			cf = instance.CFrame + Vector3.new(0, instance.Size.Y * 0.5, 0)
		elseif instance:IsA("Model") then
			cf = instance:GetPivot()
		end

		if cf ~= nil then
			if chapterAttr == ChapterConfig.Chapters.Chapter1 then
				return cf
			end
			if fallback == nil then
				fallback = cf
			end
		end
	end

	return fallback
end

local function getFanOutOffset(slotIndex: number): Vector3
	local count = #CELL_FAN_OUT_OFFSETS
	local base = CELL_FAN_OUT_OFFSETS[((slotIndex - 1) % count) + 1]
	local ring = math.floor((slotIndex - 1) / count)
	if ring == 0 then
		return base
	end
	return base + Vector3.new(0, 0, ring * 0.8)
end

local function teleportParticipantsToCell()
	local baseCFrame = findCellCheckpointCFrame()
	if baseCFrame == nil then
		warn("[OpeningController] Missing Checkpoint tagged instance with Id == 'Cell'")
	end

	local participants = RunStateService.GetActiveParticipants()
	for index, userId in participants do
		if baseCFrame ~= nil then
			local player = Players:GetPlayerByUserId(userId)
			local character = if player ~= nil then player.Character else nil
			if character ~= nil then
				local offset = getFanOutOffset(index)
				local targetPos = baseCFrame.Position
					+ offset
					+ Vector3.new(0, TELEPORT_HEIGHT_OFFSET, 0)
				local targetCFrame = CFrame.lookAt(targetPos, targetPos + Vector3.new(0, 0, -1))

				character:PivotTo(targetCFrame)

				local rootPart = character:FindFirstChild("HumanoidRootPart")
				if rootPart ~= nil and rootPart:IsA("BasePart") then
					rootPart.AssemblyLinearVelocity = Vector3.zero
					rootPart.AssemblyAngularVelocity = Vector3.zero
				end
			end
		end

		RunStateService.SetPlayerCheckpoint(userId, CELL_CHECKPOINT_ID, true)
	end

	RunStateService.SetObjective(POST_ARREST_OBJECTIVE_ID)
end

local function fireOpeningEvent(payload: { [string]: any })
	local remote = openingEvent
	if remote == nil then
		remote = Remotes.GetEvent(Remotes.Names.OpeningSequenceEvent)
		openingEvent = remote
	end
	remote:FireAllClients(payload)
end

local function isSequenceCurrent(token: number): boolean
	return token == sequenceToken and isChapter1Active() and RunStateService.GetPhase() == "Active"
end

local function handlePieceCollected(pieceId: string, player: Player, pickupPart: BasePart?)
	if not isChapter1Active() or RunStateService.GetPhase() ~= "Active" then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end
	if pickupPart ~= nil then
		local character = player.Character
		local hrp = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
		if hrp == nil or not hrp:IsA("BasePart") then
			return
		end
		local delta = hrp.Position - pickupPart.Position
		local horizDist = Vector2.new(delta.X, delta.Z).Magnitude
		if math.abs(delta.Y) > 4.5 or horizDist > 11.0 then
			return
		end
	end

	local result = assemblyState:TryCollectPiece(pieceId)
	if not result.accepted then
		return
	end

	local flagId = PIECE_FLAG_MAP[pieceId]
	if flagId ~= nil then
		RunStateService.SetPartyFlag(flagId, player.UserId)
	end

	refreshAllPickups()
	refreshAllDeskSlots()
	syncWorkbenchPrompts()

	local displayName = getPieceDisplayName(pieceId)
	local nextObjective = getObjectiveForCount(result.collectedCount, result.totalCount)
	RunStateService.SetObjective(nextObjective)

	local message = if result.readyToAssemble
		then `Found {displayName}! ({result.collectedCount}/{result.totalCount}) {Strings.Narrative.ComputerPartsComplete}`
		else `Found {displayName}! ({result.collectedCount}/{result.totalCount})`

	RunStateService.SendNarrativeCue({
		id = "ItemPickup",
		title = `{result.collectedCount}/{result.totalCount} PARTS`,
		speaker = Strings.Characters.System,
		message = message,
		icon = "diamond",
		shape = "diamond",
		colorHex = "#38BDF8",
		duration = if result.readyToAssemble then 4.2 else 2.8,
	})
end

local function handleWorkbenchTriggered(player: Player)
	if not isChapter1Active() or RunStateService.GetPhase() ~= "Active" then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end

	-- Step 1: Not all pieces collected yet -> private missing-parts hint
	if not assemblyState:IsAssembled() and not assemblyState:IsReadyToAssemble() then
		local missingIds = assemblyState:GetMissingPieceIds()
		local missingNames: { string } = {}
		for _, id in missingIds do
			table.insert(missingNames, getPieceDisplayName(id))
		end
		local listText = table.concat(missingNames, ", ")
		RunStateService.SendNarrativeCue({
			id = "Narrative",
			title = `{assemblyState:GetCollectedCount()}/{assemblyState:GetTotalCount()} PARTS`,
			speaker = Strings.Characters.System,
			message = `Need {#missingIds} more part(s): {listText}.`,
			icon = "warning",
			shape = "triangle",
			colorHex = "#FACC15",
			duration = 3.5,
		}, player)
		return
	end

	-- Step 2: All 4 pieces collected -> Assemble & power on the computer
	if assemblyState:IsReadyToAssemble() then
		local assembleResult = assemblyState:TryAssemble()
		if not assembleResult.accepted then
			return
		end

		RunStateService.SetPartyFlag(ChapterConfig.Flags.ComputerAssembled, player.UserId)
		refreshAllDeskSlots()
		syncWorkbenchPrompts()
		RunStateService.SetObjective(SEND_OBJECTIVE_ID)

		fireOpeningEvent({
			stage = "Assembled",
			actorUserId = player.UserId,
		})

		RunStateService.SendNarrativeCue({
			id = "ComputerAssemble",
			title = "COMPUTER BUILT",
			speaker = Strings.Characters.System,
			message = Strings.Narrative.ComputerAssembled,
			icon = "star",
			shape = "star",
			colorHex = "#38BDF8",
			duration = 3.2,
		})
		return
	end

	-- Step 3: Assembled -> Text Big Bao & trigger raid/arrest blackout into Prison Cell 01
	local sendResult = assemblyState:TrySendMessage()
	if not sendResult.accepted then
		return
	end
	if not RunStateService.SetPartyFlag(ChapterConfig.Flags.OpeningMessageSent, player.UserId) then
		return
	end

	setWorkbenchPromptsEnabled(false)
	local token = sequenceToken

	fireOpeningEvent({
		stage = "MessageSent",
		actorUserId = player.UserId,
	})

	RunStateService.SendNarrativeCue({
		id = "ComputerSend",
		speaker = Strings.Characters.System,
		message = Strings.Narrative.OpeningDistressMessage,
		duration = 2.0,
		icon = "chat",
	})

	task.spawn(function()
		task.wait(MESSAGE_BEAT_DELAY_SECONDS)
		if not isSequenceCurrent(token) then
			return
		end

		RunStateService.SendNarrativeCue({
			id = "OpeningBaoReply",
			speaker = Strings.Characters.BigBao,
			message = Strings.Narrative.OpeningBaoReply,
			duration = ChapterConfig.OpeningMessageBeatSeconds,
			icon = "radio",
		})

		task.wait(ChapterConfig.OpeningMessageBeatSeconds)
		if not isSequenceCurrent(token) then
			return
		end

		fireOpeningEvent({
			stage = "ArrestBlackout",
			duration = ChapterConfig.OpeningBlackoutSeconds,
		})

		RunStateService.SendNarrativeCue({
			id = "OpeningArrest",
			speaker = Strings.Characters.System,
			message = Strings.Narrative.OpeningArrest,
			duration = ChapterConfig.OpeningBlackoutSeconds + 1.5,
			icon = "alert",
		})

		local halfBlackout = ChapterConfig.OpeningBlackoutSeconds * 0.5
		task.wait(halfBlackout)
		if not isSequenceCurrent(token) then
			return
		end

		teleportParticipantsToCell()

		task.wait(ChapterConfig.OpeningBlackoutSeconds - halfBlackout)
		if not isSequenceCurrent(token) then
			return
		end

		fireOpeningEvent({
			stage = "ArrestComplete",
		})
	end)
end

local function attachWorkbenchPrompt(instance: Instance)
	if not isOpeningComputer(instance) or workbenchPrompts[instance] ~= nil then
		return
	end

	local parentPart = getPromptParent(instance)
	if parentPart == nil then
		return
	end

	local existing = parentPart:FindFirstChild(WORKBENCH_PROMPT_NAME)
	local prompt: ProximityPrompt
	if existing ~= nil and existing:IsA("ProximityPrompt") then
		prompt = existing
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = WORKBENCH_PROMPT_NAME
		prompt.Parent = parentPart
	end

	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false

	workbenchPrompts[instance] = prompt
	workbenchConnections[instance] = prompt.Triggered:Connect(handleWorkbenchTriggered)
	syncWorkbenchPrompts()
end

local function detachWorkbenchPrompt(instance: Instance)
	local connection = workbenchConnections[instance]
	if connection ~= nil then
		connection:Disconnect()
		workbenchConnections[instance] = nil
	end
	workbenchPrompts[instance] = nil
end

local function attachPickup(instance: Instance)
	if pickupRecords[instance] ~= nil or not matchesChapter1(instance) then
		return
	end
	local pieceId = instance:GetAttribute(Tags.Attributes.PieceId)
	if type(pieceId) ~= "string" or pieceId == "" then
		return
	end
	local parentPart = getPromptParent(instance)
	if parentPart == nil then
		return
	end

	local parts: { SavedPartState } = {}
	local lights: { Light } = {}
	local highlights: { Highlight } = {}

	local function collectVisual(desc: Instance)
		if desc:IsA("BasePart") then
			table.insert(parts, {
				part = desc,
				transparency = desc.Transparency,
				canCollide = desc.CanCollide,
			})
		elseif desc:IsA("Light") then
			table.insert(lights, desc)
		elseif desc:IsA("Highlight") then
			table.insert(highlights, desc)
		end
	end

	collectVisual(instance)
	for _, desc in instance:GetDescendants() do
		collectVisual(desc)
	end

	local existing = parentPart:FindFirstChild(PIECE_PROMPT_NAME)
	local prompt: ProximityPrompt
	if existing ~= nil and existing:IsA("ProximityPrompt") then
		prompt = existing
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = PIECE_PROMPT_NAME
		prompt.Parent = parentPart
	end

	prompt.ActionText = Strings.Prompts.ComputerPiece.actionText
	prompt.ObjectText = getPieceDisplayName(pieceId)
	prompt.MaxActivationDistance = 8.5
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false

	local conn = prompt.Triggered:Connect(function(player: Player)
		handlePieceCollected(pieceId, player, parentPart)
	end)

	local record: PickupRecord = {
		instance = instance,
		pieceId = pieceId,
		prompt = prompt,
		connection = conn,
		parts = parts,
		lights = lights,
		highlights = highlights,
	}
	pickupRecords[instance] = record

	local shouldShow = isChapter1Active()
		and not RunStateService.GetPartyFlag(ChapterConfig.Flags.OpeningMessageSent)
		and not assemblyState:HasPiece(pieceId)
		and not assemblyState:IsAssembled()
	setPickupVisualVisible(record, shouldShow)
end

local function detachPickup(instance: Instance)
	local record = pickupRecords[instance]
	if record == nil then
		return
	end
	record.connection:Disconnect()
	pickupRecords[instance] = nil
end

local function attachDeskSlot(instance: Instance)
	if deskSlotRecords[instance] ~= nil or not matchesChapter1(instance) then
		return
	end
	local pieceId = instance:GetAttribute(Tags.Attributes.PieceId)
	if type(pieceId) ~= "string" or pieceId == "" then
		return
	end

	local parts: { DeskPartRecord } = {}
	local function registerPart(desc: Instance)
		if not desc:IsA("BasePart") then
			return
		end
		local solidColorAttr = desc:GetAttribute("SolidColor")
		local solidTransAttr = desc:GetAttribute("SolidTransparency")
		local solidCollideAttr = desc:GetAttribute("SolidCanCollide")
		local lights: { PointLight } = {}
		for _, child in desc:GetChildren() do
			if child:IsA("PointLight") then
				table.insert(lights, child)
			end
		end
		table.insert(parts, {
			part = desc,
			solidColor = if typeof(solidColorAttr) == "Color3" then solidColorAttr else desc.Color,
			solidMaterial = resolveMaterial(desc:GetAttribute("SolidMaterial"), desc.Material),
			solidTransparency = if type(solidTransAttr) == "number" then solidTransAttr else 0,
			solidCanCollide = if type(solidCollideAttr) == "boolean"
				then solidCollideAttr
				else true,
			isPowerScreen = desc:GetAttribute("IsPowerScreen") == true,
			isPowerLed = desc:GetAttribute("IsPowerLed") == true,
			lights = lights,
		})
	end

	registerPart(instance)
	for _, desc in instance:GetDescendants() do
		registerPart(desc)
	end

	local record: DeskSlotRecord = {
		instance = instance,
		pieceId = pieceId,
		parts = parts,
	}
	deskSlotRecords[instance] = record
	applyDeskSlotVisual(record, assemblyState:HasPiece(pieceId), assemblyState:IsAssembled())
end

local function detachDeskSlot(instance: Instance)
	deskSlotRecords[instance] = nil
end

local function syncStateFromFlags()
	assemblyState:Reset()
	for pieceId, flagId in PIECE_FLAG_MAP do
		if RunStateService.GetPartyFlag(flagId) then
			assemblyState:TryCollectPiece(pieceId)
		end
	end
	if RunStateService.GetPartyFlag(ChapterConfig.Flags.ComputerAssembled) then
		assemblyState:TryAssemble()
	end
	if RunStateService.GetPartyFlag(ChapterConfig.Flags.OpeningMessageSent) then
		assemblyState:TrySendMessage()
	end
end

local function onRunReset(_runId: number, chapterId: Types.ChapterId)
	sequenceToken += 1
	assemblyState:Reset()

	refreshAllPickups()
	refreshAllDeskSlots()
	syncWorkbenchPrompts()

	if chapterId == ChapterConfig.Chapters.Chapter1 then
		RunStateService.SetObjective(INITIAL_OBJECTIVE_ID)
	end

	fireOpeningEvent({
		stage = "Reset",
	})
end

function OpeningController.Init()
	if initialized then
		return
	end
	initialized = true
	openingEvent = Remotes.GetEvent(Remotes.Names.OpeningSequenceEvent)
end

function OpeningController.Start()
	if not initialized then
		OpeningController.Init()
	end
	if started then
		return
	end
	started = true

	syncStateFromFlags()

	for _, instance in CollectionService:GetTagged(Tags.Names.Interactable) do
		attachWorkbenchPrompt(instance)
	end
	for _, instance in CollectionService:GetTagged(Tags.Names.ComputerPiece) do
		attachPickup(instance)
	end
	for _, instance in CollectionService:GetTagged(Tags.Names.ComputerDeskSlot) do
		attachDeskSlot(instance)
	end

	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.Interactable)
			:Connect(attachWorkbenchPrompt)
	)
	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.Interactable)
			:Connect(detachWorkbenchPrompt)
	)
	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.ComputerPiece):Connect(attachPickup)
	)
	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.ComputerPiece):Connect(detachPickup)
	)
	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.ComputerDeskSlot)
			:Connect(attachDeskSlot)
	)
	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.ComputerDeskSlot)
			:Connect(detachDeskSlot)
	)

	resetConnection = RunStateService.OnRunReset:Connect(onRunReset)

	refreshAllPickups()
	refreshAllDeskSlots()
	syncWorkbenchPrompts()

	if isChapter1Active() and not assemblyState:IsMessageSent() then
		if assemblyState:IsAssembled() then
			RunStateService.SetObjective(SEND_OBJECTIVE_ID)
		else
			RunStateService.SetObjective(
				getObjectiveForCount(
					assemblyState:GetCollectedCount(),
					assemblyState:GetTotalCount()
				)
			)
		end
	end
end

function OpeningController.Destroy()
	sequenceToken += 1
	for _, connection in lifecycleConnections do
		connection:Disconnect()
	end
	table.clear(lifecycleConnections)

	if resetConnection ~= nil then
		resetConnection:Disconnect()
		resetConnection = nil
	end

	for instance, connection in workbenchConnections do
		connection:Disconnect()
		workbenchConnections[instance] = nil
	end
	table.clear(workbenchPrompts)

	for instance, record in pickupRecords do
		record.connection:Disconnect()
		pickupRecords[instance] = nil
	end
	table.clear(deskSlotRecords)

	started = false
end

return OpeningController
