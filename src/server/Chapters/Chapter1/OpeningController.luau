--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local RunStateService = require(ServerRoot:WaitForChild("Services"):WaitForChild("RunStateService"))

local OpeningController = {
	Priority = 30,
}

local PROMPT_NAME = "OpeningComputerPrompt"
local MESSAGE_BEAT_DELAY_SECONDS = 1.2
local CELL_CHECKPOINT_ID = "Cell"
local OPENING_OBJECTIVE_ID = "SendBaoMessage"
local POST_ARREST_OBJECTIVE_ID = "FindTool"
local TELEPORT_HEIGHT_OFFSET = 3.2

-- Staggered offsets keep all 5 active participants spaced inside the 6x6 Cell checkpoint pad.
local CELL_FAN_OUT_OFFSETS: { Vector3 } = {
	Vector3.new(0, 0, 0),
	Vector3.new(-2.1, 0, -1.6),
	Vector3.new(2.1, 0, -1.6),
	Vector3.new(-2.1, 0, 1.6),
	Vector3.new(2.1, 0, 1.6),
}

local attachedPrompts: { [Instance]: ProximityPrompt } = {}
local promptConnections: { [Instance]: RBXScriptConnection } = {}
local lifecycleConnections: { RBXScriptConnection } = {}
local resetConnection: RunStateService.Connection? = nil

local openingEvent: RemoteEvent? = nil
local sequenceToken = 0
local initialized = false
local started = false

local function isChapter1Active(): boolean
	return RunStateService.GetChapterId() == ChapterConfig.Chapters.Chapter1
end

local function isOpeningComputer(instance: Instance): boolean
	if not CollectionService:HasTag(instance, Tags.Names.Interactable) then
		return false
	end
	if instance:GetAttribute(Tags.Attributes.Id) ~= Tags.InteractableIds.OpeningComputer then
		return false
	end
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	if chapterAttr ~= nil and chapterAttr ~= ChapterConfig.Chapters.Chapter1 then
		return false
	end
	return true
end

local function getPromptParent(instance: Instance): Instance?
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

local function setPromptsEnabled(enabled: boolean)
	for _, prompt in attachedPrompts do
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

		RunStateService.SetPlayerCheckpoint(userId, CELL_CHECKPOINT_ID)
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

local function handlePromptTriggered(player: Player)
	if not isChapter1Active() then
		return
	end
	if RunStateService.GetPhase() ~= "Active" then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end
	if not RunStateService.SetPartyFlag(ChapterConfig.Flags.OpeningMessageSent, player.UserId) then
		return
	end

	setPromptsEnabled(false)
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

local function shouldPromptBeEnabled(): boolean
	return isChapter1Active()
		and not RunStateService.GetPartyFlag(ChapterConfig.Flags.OpeningMessageSent)
end

local function attachPrompt(instance: Instance)
	if not isOpeningComputer(instance) then
		return
	end
	if attachedPrompts[instance] ~= nil then
		return
	end

	local parentPart = getPromptParent(instance)
	if parentPart == nil then
		return
	end

	local existing = parentPart:FindFirstChild(PROMPT_NAME)
	local prompt: ProximityPrompt
	if existing ~= nil and existing:IsA("ProximityPrompt") then
		prompt = existing
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = PROMPT_NAME
		prompt.Parent = parentPart
	end

	prompt.ActionText = Strings.Prompts.OpeningComputer.actionText
	prompt.ObjectText = Strings.Prompts.OpeningComputer.objectText
	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Enabled = shouldPromptBeEnabled()

	attachedPrompts[instance] = prompt
	promptConnections[instance] = prompt.Triggered:Connect(handlePromptTriggered)
end

local function detachPrompt(instance: Instance)
	local connection = promptConnections[instance]
	if connection ~= nil then
		connection:Disconnect()
		promptConnections[instance] = nil
	end
	attachedPrompts[instance] = nil
end

local function onRunReset(_runId: number, chapterId: Types.ChapterId)
	sequenceToken += 1

	local isChapter1 = chapterId == ChapterConfig.Chapters.Chapter1
	setPromptsEnabled(isChapter1)

	if isChapter1 then
		RunStateService.SetObjective(OPENING_OBJECTIVE_ID)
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

	for _, instance in CollectionService:GetTagged(Tags.Names.Interactable) do
		attachPrompt(instance)
	end

	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.Interactable):Connect(attachPrompt)
	)
	table.insert(
		lifecycleConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.Interactable):Connect(detachPrompt)
	)

	resetConnection = RunStateService.OnRunReset:Connect(onRunReset)

	if isChapter1Active() then
		local sent = RunStateService.GetPartyFlag(ChapterConfig.Flags.OpeningMessageSent)
		setPromptsEnabled(not sent)
		if not sent then
			RunStateService.SetObjective(OPENING_OBJECTIVE_ID)
		end
	else
		setPromptsEnabled(false)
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

	for instance, connection in promptConnections do
		connection:Disconnect()
		promptConnections[instance] = nil
	end
	table.clear(attachedPrompts)
	started = false
end

return OpeningController
