--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local PrisonCellDoorService = require(Services:WaitForChild("PrisonCellDoorService"))
local RunStateService = require(Services:WaitForChild("RunStateService"))

type SavedPartState = {
	part: BasePart,
	transparency: number,
	canCollide: boolean,
}

type SavedGatePartState = {
	part: BasePart,
	closedCFrame: CFrame,
	closedTransparency: number,
	closedCanCollide: boolean,
}

type SavedGuiState = {
	gui: LayerCollector,
	enabled: boolean,
}

type SavedDecalState = {
	decal: Decal,
	transparency: number,
}

type SavedLightState = {
	light: Light,
	enabled: boolean,
}

type ItemConfig = {
	itemId: string,
	flagId: Types.PartyFlagId,
	nextObjectiveId: string,
	promptStrings: { actionText: string, objectText: string },
	promptDistance: number?,
}

type GateConfig = {
	gateId: Types.GateId,
	requiredFlagId: Types.PartyFlagId,
	hintMessage: string,
	openedMessage: string,
	nextObjectiveId: string,
	promptStrings: { actionText: string, objectText: string },
}

type ItemEntry = {
	instance: Instance,
	config: ItemConfig,
	prompt: ProximityPrompt,
	promptConnection: RBXScriptConnection,
	parts: { SavedPartState },
	partSet: { [BasePart]: boolean },
	guis: { SavedGuiState },
	decals: { SavedDecalState },
	lights: { SavedLightState },
	collected: boolean,
}

type GateEntry = {
	instance: Instance,
	config: GateConfig,
	prompt: ProximityPrompt,
	promptConnection: RBXScriptConnection,
	parts: { SavedGatePartState },
	guis: { SavedGuiState },
	activeTweens: { Tween },
	tweenToken: number,
	opened: boolean,
}

local CHAPTER_ID = ChapterConfig.Chapters.Chapter1
local PROMPT_NAME = "ProgressionPrompt"
local PROMPT_MAX_DISTANCE = 12
local DOOR_OPEN_SECONDS = 0.45
local DOOR_OPEN_LIFT_RATIO = 0.9

local ITEM_CONFIGS: { [string]: ItemConfig } = {
	[Tags.InteractableIds.ToiletShard] = {
		itemId = Tags.InteractableIds.ToiletShard,
		flagId = ChapterConfig.Flags.HasShard :: Types.PartyFlagId,
		nextObjectiveId = "OpenCellDoor",
		promptStrings = Strings.Prompts.ToiletShard,
		promptDistance = 6.5,
	},
	[Tags.InteractableIds.MaintenanceShovel] = {
		itemId = Tags.InteractableIds.MaintenanceShovel,
		flagId = ChapterConfig.Flags.HasShovel :: Types.PartyFlagId,
		nextObjectiveId = "DigShaft",
		promptStrings = Strings.Prompts.MaintenanceShovel,
	},
}

local ITEM_ID_BY_FLAG: { [string]: string } = {
	[ChapterConfig.Flags.HasShard] = Tags.InteractableIds.ToiletShard,
	[ChapterConfig.Flags.HasShovel] = Tags.InteractableIds.MaintenanceShovel,
}

local GATE_CONFIGS: { [string]: GateConfig } = {
	[ChapterConfig.Gates.CellDoor] = {
		gateId = ChapterConfig.Gates.CellDoor :: Types.GateId,
		requiredFlagId = ChapterConfig.Flags.HasShard :: Types.PartyFlagId,
		hintMessage = Strings.Hints.NeedSharpTool,
		openedMessage = "Cell door unlocked! Watch out for the guard.",
		nextObjectiveId = "GetPastGuard",
		promptStrings = Strings.Prompts.CellDoor,
	},
	[ChapterConfig.Gates.SewerGrate] = {
		gateId = ChapterConfig.Gates.SewerGrate :: Types.GateId,
		requiredFlagId = ChapterConfig.Flags.HasShovel :: Types.PartyFlagId,
		hintMessage = Strings.Hints.NeedShovel,
		openedMessage = "Exit grate cleared! Into the sewers!",
		nextObjectiveId = "CrossSewer",
		promptStrings = Strings.Prompts.SewerGrate,
	},
}

local PrisonProgressionService = {
	Priority = 32,
}

local started = false
local itemEntries: { [Instance]: ItemEntry } = {}
local gateEntries: { [Instance]: GateEntry } = {}
local connections: { any } = {}

local function matchesChapter1(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_ID
end

local function canPlayerInteract(player: Player): boolean
	if RunStateService.GetChapterId() ~= CHAPTER_ID then
		return false
	end
	if RunStateService.GetPhase() ~= "Active" then
		return false
	end
	if RunStateService.IsSpectator(player.UserId) then
		return false
	end
	return true
end

local function getPromptParent(instance: Instance): Instance?
	if instance:IsA("BasePart") or instance:IsA("Attachment") then
		return instance
	end
	if instance:IsA("Model") then
		if instance.PrimaryPart ~= nil then
			return instance.PrimaryPart
		end
		return instance:FindFirstChildWhichIsA("BasePart", true)
	end
	return nil
end

local function ensurePrompt(
	host: Instance,
	promptStrings: { actionText: string, objectText: string },
	promptDistance: number?
): ProximityPrompt
	local existing = host:FindFirstChild(PROMPT_NAME)
	local prompt: ProximityPrompt
	if existing ~= nil and existing:IsA("ProximityPrompt") then
		prompt = existing
	else
		local anyExisting = host:FindFirstChildWhichIsA("ProximityPrompt")
		if anyExisting ~= nil then
			prompt = anyExisting
		else
			prompt = Instance.new("ProximityPrompt")
			prompt.Name = PROMPT_NAME
			prompt.Parent = host
		end
	end

	prompt.ActionText = promptStrings.actionText
	prompt.ObjectText = promptStrings.objectText
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = promptDistance or PROMPT_MAX_DISTANCE
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Enabled = true

	return prompt
end

local function addItemVisualNode(
	node: Instance,
	parts: { SavedPartState },
	partSet: { [BasePart]: boolean },
	guis: { SavedGuiState },
	decals: { SavedDecalState },
	lights: { SavedLightState }
)
	if node:IsA("BasePart") then
		if not partSet[node] then
			partSet[node] = true
			table.insert(parts, {
				part = node,
				transparency = node.Transparency,
				canCollide = node.CanCollide,
			})
		end
	elseif node:IsA("LayerCollector") then
		table.insert(guis, {
			gui = node,
			enabled = node.Enabled,
		})
	elseif node:IsA("Decal") then
		table.insert(decals, {
			decal = node,
			transparency = node.Transparency,
		})
	elseif node:IsA("Light") then
		table.insert(lights, {
			light = node,
			enabled = node.Enabled,
		})
	end
end

local function collectItemVisuals(entry: ItemEntry)
	local root = entry.instance
	addItemVisualNode(root, entry.parts, entry.partSet, entry.guis, entry.decals, entry.lights)
	for _, desc in root:GetDescendants() do
		addItemVisualNode(desc, entry.parts, entry.partSet, entry.guis, entry.decals, entry.lights)
	end

	-- Chapter1Builder places multi-part tool visuals (e.g. MaintenanceShovelBlade)
	-- as siblings inside the room Model rather than children of the tagged part.
	local parent = root.Parent
	if parent ~= nil and parent ~= game and parent ~= workspace then
		local prefix = entry.config.itemId
		local prefixLen = #prefix
		for _, sibling in parent:GetChildren() do
			if
				sibling ~= root
				and sibling:IsA("BasePart")
				and string.sub(sibling.Name, 1, prefixLen) == prefix
			then
				addItemVisualNode(
					sibling,
					entry.parts,
					entry.partSet,
					entry.guis,
					entry.decals,
					entry.lights
				)
				for _, desc in sibling:GetDescendants() do
					addItemVisualNode(
						desc,
						entry.parts,
						entry.partSet,
						entry.guis,
						entry.decals,
						entry.lights
					)
				end
			end
		end
	end
end

local function applyItemCollectedToEntry(entry: ItemEntry)
	if entry.collected then
		return
	end
	entry.collected = true

	-- Re-scan once to catch any sibling visual part attached after initial bind.
	collectItemVisuals(entry)

	if entry.prompt.Parent ~= nil then
		entry.prompt.Enabled = false
	end

	for _, saved in entry.parts do
		if saved.part.Parent ~= nil then
			saved.part.Transparency = 1
			saved.part.CanCollide = false
		end
	end
	for _, saved in entry.guis do
		if saved.gui.Parent ~= nil then
			saved.gui.Enabled = false
		end
	end
	for _, saved in entry.decals do
		if saved.decal.Parent ~= nil then
			saved.decal.Transparency = 1
		end
	end
	for _, saved in entry.lights do
		if saved.light.Parent ~= nil then
			saved.light.Enabled = false
		end
	end
end

local function applyItemCollectedById(itemId: string)
	for _, entry in itemEntries do
		if entry.config.itemId == itemId then
			applyItemCollectedToEntry(entry)
		end
	end
end

local function resetItemEntry(entry: ItemEntry)
	entry.collected = false

	for _, saved in entry.parts do
		if saved.part.Parent ~= nil then
			saved.part.Transparency = saved.transparency
			saved.part.CanCollide = saved.canCollide
		end
	end
	for _, saved in entry.guis do
		if saved.gui.Parent ~= nil then
			saved.gui.Enabled = saved.enabled
		end
	end
	for _, saved in entry.decals do
		if saved.decal.Parent ~= nil then
			saved.decal.Transparency = saved.transparency
		end
	end
	for _, saved in entry.lights do
		if saved.light.Parent ~= nil then
			saved.light.Enabled = saved.enabled
		end
	end

	if entry.prompt.Parent ~= nil then
		entry.prompt.Enabled = true
	end
end

local function cancelGateTweens(entry: GateEntry)
	entry.tweenToken += 1
	for _, tween in entry.activeTweens do
		tween:Cancel()
	end
	table.clear(entry.activeTweens)
end

local function addGatePart(part: BasePart, parts: { SavedGatePartState })
	local closedCFrameAttr = part:GetAttribute("ClosedCFrame")
	local closedCFrame = if typeof(closedCFrameAttr) == "CFrame"
		then closedCFrameAttr
		else part.CFrame

	local closedTransparencyAttr = part:GetAttribute("ClosedTransparency")
	local closedTransparency = if type(closedTransparencyAttr) == "number"
		then closedTransparencyAttr
		else part.Transparency

	table.insert(parts, {
		part = part,
		closedCFrame = closedCFrame,
		closedTransparency = closedTransparency,
		closedCanCollide = true,
	})
end

local function collectGateVisuals(instance: Instance): ({ SavedGatePartState }, { SavedGuiState })
	local parts: { SavedGatePartState } = {}
	local guis: { SavedGuiState } = {}

	if instance:IsA("BasePart") then
		addGatePart(instance, parts)
	end
	for _, desc in instance:GetDescendants() do
		if desc:IsA("BasePart") then
			addGatePart(desc, parts)
		elseif desc:IsA("LayerCollector") then
			table.insert(guis, {
				gui = desc,
				enabled = desc.Enabled,
			})
		end
	end

	return parts, guis
end

local function applyGateOpenedToEntry(entry: GateEntry, instant: boolean?)
	if entry.opened then
		return
	end
	entry.opened = true

	cancelGateTweens(entry)
	local myToken = entry.tweenToken

	if entry.prompt.Parent ~= nil then
		entry.prompt.Enabled = false
	end

	for _, saved in entry.parts do
		if saved.part.Parent ~= nil then
			saved.part.CanCollide = false
		end
	end

	if instant then
		for _, saved in entry.parts do
			if saved.part.Parent ~= nil then
				local lift = saved.part.Size.Y * DOOR_OPEN_LIFT_RATIO
				saved.part.CFrame = saved.closedCFrame + Vector3.new(0, lift, 0)
				saved.part.Transparency = 1
			end
		end
		for _, saved in entry.guis do
			if saved.gui.Parent ~= nil then
				saved.gui.Enabled = false
			end
		end
		return
	end

	local tweenInfo =
		TweenInfo.new(DOOR_OPEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local remaining = 0
	for _, saved in entry.parts do
		if saved.part.Parent ~= nil then
			remaining += 1
			local lift = saved.part.Size.Y * DOOR_OPEN_LIFT_RATIO
			local openCFrame = saved.closedCFrame + Vector3.new(0, lift, 0)
			local tween = TweenService:Create(saved.part, tweenInfo, {
				CFrame = openCFrame,
				Transparency = 1,
			})
			table.insert(entry.activeTweens, tween)
			tween.Completed:Connect(function(playbackState: Enum.PlaybackState)
				if entry.tweenToken ~= myToken then
					return
				end
				if playbackState == Enum.PlaybackState.Completed then
					remaining -= 1
					if remaining <= 0 then
						table.clear(entry.activeTweens)
						for _, savedGui in entry.guis do
							if savedGui.gui.Parent ~= nil then
								savedGui.gui.Enabled = false
							end
						end
					end
				end
			end)
			tween:Play()
		end
	end

	if remaining == 0 then
		for _, savedGui in entry.guis do
			if savedGui.gui.Parent ~= nil then
				savedGui.gui.Enabled = false
			end
		end
	end
end

local function applyGateOpenedById(gateId: string, instant: boolean?)
	for _, entry in gateEntries do
		if entry.config.gateId == gateId then
			applyGateOpenedToEntry(entry, instant)
		end
	end
end

local function resetGateEntry(entry: GateEntry)
	cancelGateTweens(entry)
	entry.opened = false

	for _, saved in entry.parts do
		if saved.part.Parent ~= nil then
			saved.part.CFrame = saved.closedCFrame
			saved.part.Transparency = saved.closedTransparency
			saved.part.CanCollide = saved.closedCanCollide
		end
	end
	for _, saved in entry.guis do
		if saved.gui.Parent ~= nil then
			saved.gui.Enabled = saved.enabled
		end
	end

	if entry.prompt.Parent ~= nil then
		entry.prompt.Enabled = true
	end
end

local function handleItemTriggered(player: Player, config: ItemConfig)
	if not canPlayerInteract(player) then
		return
	end

	local didSet = RunStateService.SetPartyFlag(config.flagId, player.UserId)
	-- Ensure visuals stay synchronized even if the flag was already set.
	applyItemCollectedById(config.itemId)

	if not didSet then
		return
	end

	local cue: Types.CuePayload = {
		id = "ItemPickup",
		speaker = Strings.Characters.System,
		title = config.promptStrings.objectText,
		message = `Picked up {config.promptStrings.objectText}!`,
		icon = "diamond",
		shape = "diamond",
		colorHex = "#FACC15",
		duration = 2.0,
	}
	RunStateService.SendNarrativeCue(cue)
	RunStateService.SetObjective(config.nextObjectiveId)
end

local function handleGateTriggered(player: Player, config: GateConfig)
	if not canPlayerInteract(player) then
		return
	end

	if not RunStateService.GetPartyFlag(config.requiredFlagId) then
		local hintCue: Types.CuePayload = {
			id = "Hint",
			speaker = Strings.Characters.System,
			title = config.promptStrings.objectText,
			message = config.hintMessage,
			icon = "warning",
			shape = "triangle",
			colorHex = "#FBBF24",
			duration = 2.0,
		}
		RunStateService.SendNarrativeCue(hintCue, player)
		return
	end

	local didUnlock = RunStateService.UnlockGate(config.gateId, player.UserId)
	-- Ensure visuals stay synchronized even if the gate was already unlocked.
	applyGateOpenedById(config.gateId, false)

	if not didUnlock then
		return
	end

	local openCue: Types.CuePayload = {
		id = "GrateOpen",
		speaker = Strings.Characters.System,
		title = config.promptStrings.objectText,
		message = config.openedMessage,
		icon = "square",
		shape = "square",
		colorHex = "#60A5FA",
		duration = 2.0,
	}
	RunStateService.SendNarrativeCue(openCue)
	RunStateService.SetObjective(config.nextObjectiveId)
end

local function bindInteractable(instance: Instance)
	if itemEntries[instance] ~= nil then
		return
	end
	if not matchesChapter1(instance) then
		return
	end

	local idAttr = instance:GetAttribute(Tags.Attributes.Id)
	if type(idAttr) ~= "string" then
		return
	end

	local config = ITEM_CONFIGS[idAttr]
	if config == nil then
		return
	end

	local host = getPromptParent(instance)
	if host == nil then
		return
	end

	local prompt = ensurePrompt(host, config.promptStrings, config.promptDistance)
	local promptConnection = prompt.Triggered:Connect(function(player: Player)
		handleItemTriggered(player, config)
	end)

	local entry: ItemEntry = {
		instance = instance,
		config = config,
		prompt = prompt,
		promptConnection = promptConnection,
		parts = {},
		partSet = {},
		guis = {},
		decals = {},
		lights = {},
		collected = false,
	}
	collectItemVisuals(entry)
	itemEntries[instance] = entry

	if RunStateService.GetPartyFlag(config.flagId) then
		applyItemCollectedToEntry(entry)
	end
end

local function unbindInteractable(instance: Instance)
	local entry = itemEntries[instance]
	if entry == nil then
		return
	end
	entry.promptConnection:Disconnect()
	itemEntries[instance] = nil
end

local function bindGate(instance: Instance)
	if gateEntries[instance] ~= nil then
		return
	end
	if CollectionService:HasTag(instance, Tags.Names.PrisonCellDoor) then
		return
	end
	if not matchesChapter1(instance) then
		return
	end

	local idAttr = instance:GetAttribute(Tags.Attributes.Id)
	if type(idAttr) ~= "string" then
		return
	end

	local config = GATE_CONFIGS[idAttr]
	if config == nil then
		return
	end

	local host = getPromptParent(instance)
	if host == nil then
		return
	end

	local parts, guis = collectGateVisuals(instance)
	local prompt = ensurePrompt(host, config.promptStrings, config.promptDistance)
	local promptConnection = prompt.Triggered:Connect(function(player: Player)
		handleGateTriggered(player, config)
	end)

	local entry: GateEntry = {
		instance = instance,
		config = config,
		prompt = prompt,
		promptConnection = promptConnection,
		parts = parts,
		guis = guis,
		activeTweens = {},
		tweenToken = 0,
		opened = false,
	}
	gateEntries[instance] = entry

	if RunStateService.IsGateOpened(config.gateId) then
		applyGateOpenedToEntry(entry, true)
	end
end

local function unbindGate(instance: Instance)
	local entry = gateEntries[instance]
	if entry == nil then
		return
	end
	cancelGateTweens(entry)
	entry.promptConnection:Disconnect()
	gateEntries[instance] = nil
end

local function handleRunReset(_runId: number, _chapterId: Types.ChapterId)
	for _, entry in itemEntries do
		resetItemEntry(entry)
	end
	for _, entry in gateEntries do
		resetGateEntry(entry)
	end
end

function PrisonProgressionService.Init()
	-- Nothing heavy required before LevelsLoaded.
end

function PrisonProgressionService.Start()
	if started then
		return
	end
	started = true

	for _, instance in CollectionService:GetTagged(Tags.Names.Interactable) do
		bindInteractable(instance)
	end
	for _, instance in CollectionService:GetTagged(Tags.Names.PartyGate) do
		bindGate(instance)
	end

	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.Interactable):Connect(bindInteractable)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.Interactable)
			:Connect(unbindInteractable)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.PartyGate):Connect(bindGate)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.PartyGate):Connect(unbindGate)
	)

	table.insert(
		connections,
		RunStateService.OnFlagSet:Connect(function(flagId: string, _actorUserId: number?)
			local itemId = ITEM_ID_BY_FLAG[flagId]
			if itemId ~= nil then
				applyItemCollectedById(itemId)
			end
		end)
	)
	table.insert(
		connections,
		RunStateService.OnGateOpened:Connect(function(gateId: string, actorUserId: number?)
			if GATE_CONFIGS[gateId] ~= nil then
				applyGateOpenedById(gateId, false)
			end
			if gateId == ChapterConfig.Gates.CellDoor then
				PrisonCellDoorService.UnlockDoor(gateId, actorUserId)
				PrisonCellDoorService.OpenDoor(gateId, actorUserId)
			end
		end)
	)
	table.insert(connections, RunStateService.OnRunReset:Connect(handleRunReset))
end

function PrisonProgressionService.Stop()
	if not started then
		return
	end
	started = false

	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)

	for instance in table.clone(itemEntries) do
		unbindInteractable(instance)
	end
	for instance in table.clone(gateEntries) do
		unbindGate(instance)
	end
end

return PrisonProgressionService
