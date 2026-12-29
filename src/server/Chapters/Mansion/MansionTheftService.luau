--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local Services = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
}

type SavedPartState = {
	part: BasePart,
	transparency: number,
	canCollide: boolean,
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

type SavedGatePartState = {
	part: BasePart,
	closedCFrame: CFrame,
	closedTransparency: number,
	closedCanCollide: boolean,
}

type PedestalEntry = {
	instance: Instance,
	prompt: ProximityPrompt,
	promptConnection: RBXScriptConnection,
	trophyParts: { SavedPartState },
	trophyPartSet: { [BasePart]: boolean },
	trophyGuis: { SavedGuiState },
	trophyGuiSet: { [LayerCollector]: boolean },
	trophyDecals: { SavedDecalState },
	trophyDecalSet: { [Decal]: boolean },
	trophyLights: { SavedLightState },
	trophyLightSet: { [Light]: boolean },
	hidden: boolean,
}

type HallwayDoorEntry = {
	instance: Instance,
	parts: { SavedGatePartState },
	guis: { SavedGuiState },
	activeTweens: { Tween },
	tweenToken: number,
	opened: boolean,
}

type CarriedVisualEntry = {
	model: Model,
	characterRemovingConn: RBXScriptConnection,
}

local function createSignal<T...>(): Signal<T...>
	local listeners: { (T...) -> () } = {}

	local signal = {} :: any

	function signal.Connect(_self: any, fn: (T...) -> ()): Connection
		table.insert(listeners, fn)
		local connection: Connection = {
			Connected = true,
			Disconnect = function(self: Connection)
				if not self.Connected then
					return
				end
				self.Connected = false
				local idx = table.find(listeners, fn)
				if idx ~= nil then
					table.remove(listeners, idx)
				end
			end,
		}
		return connection
	end

	function signal.Fire(_self: any, ...: T...)
		local snapshot = table.clone(listeners)
		for _, fn in snapshot do
			local ok, err = pcall(fn, ...)
			if not ok then
				warn(`[MansionTheftService] Signal listener error: {tostring(err)}`)
			end
		end
	end

	return signal :: Signal<T...>
end

local CHAPTER_ID = ChapterConfig.Chapters.Mansion
local HALLWAY_GATE_ID = ChapterConfig.Gates.MansionHallwayDoor
local THEFT_FLAG_ID = ChapterConfig.Flags.MansionKeycardStolen
local NEXT_OBJECTIVE_ID = "GetToGarage"

local PROMPT_NAME = "MansionTheftPrompt"
local PROMPT_MAX_DISTANCE = 12
local DOOR_OPEN_SECONDS = 0.45
local DOOR_OPEN_LIFT_RATIO = 0.9
local CARRIED_MODEL_NAME = "CarriedRoyalUnderwear"
local TROPHY_MODEL_NAME = "RoyalUnderwearTrophy"
local KEYCARD_PART_NAME = "KeycardProp"

local OnTheftTriggered: Signal<number> = createSignal()

local MansionTheftService = {
	Priority = 30,
	OnTheftTriggered = OnTheftTriggered,
}

local initialized = false
local started = false
local theftTriggered = false

local pedestalEntries: { [Instance]: PedestalEntry } = {}
local hallwayDoorEntries: { [Instance]: HallwayDoorEntry } = {}
local carriedVisuals: { [number]: CarriedVisualEntry } = {}

local function matchesMansionChapter(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_ID
end

local function isMansionActive(): boolean
	return RunStateService.GetChapterId() == CHAPTER_ID
end

local function canPlayerInteract(player: Player): boolean
	if not isMansionActive() then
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

local function ensurePrompt(host: Instance): ProximityPrompt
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

	prompt.ActionText = Strings.Prompts.MansionPedestal.actionText
	prompt.ObjectText = Strings.Prompts.MansionPedestal.objectText
	prompt.MaxActivationDistance = PROMPT_MAX_DISTANCE
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E

	return prompt
end

local function setPromptsEnabled(enabled: boolean)
	for _, entry in pedestalEntries do
		if entry.prompt.Parent ~= nil then
			entry.prompt.Enabled = enabled
		end
	end
end

local function addTrophyNode(entry: PedestalEntry, node: Instance)
	if node:IsA("BasePart") then
		if not entry.trophyPartSet[node] then
			entry.trophyPartSet[node] = true
			table.insert(entry.trophyParts, {
				part = node,
				transparency = node.Transparency,
				canCollide = node.CanCollide,
			})
		end
	elseif node:IsA("LayerCollector") then
		if not entry.trophyGuiSet[node] then
			entry.trophyGuiSet[node] = true
			table.insert(entry.trophyGuis, {
				gui = node,
				enabled = node.Enabled,
			})
		end
	elseif node:IsA("Decal") then
		if not entry.trophyDecalSet[node] then
			entry.trophyDecalSet[node] = true
			table.insert(entry.trophyDecals, {
				decal = node,
				transparency = node.Transparency,
			})
		end
	elseif node:IsA("Light") then
		if not entry.trophyLightSet[node] then
			entry.trophyLightSet[node] = true
			table.insert(entry.trophyLights, {
				light = node,
				enabled = node.Enabled,
			})
		end
	end
end

local function collectTrophySubtree(entry: PedestalEntry, root: Instance)
	addTrophyNode(entry, root)
	for _, desc in root:GetDescendants() do
		addTrophyNode(entry, desc)
	end
end

local function collectTrophyVisuals(entry: PedestalEntry)
	local searchRoots: { Instance } = { entry.instance }
	local parent = entry.instance.Parent
	if parent ~= nil and parent ~= game and parent ~= workspace then
		table.insert(searchRoots, parent)
	end

	for _, searchRoot in searchRoots do
		for _, desc in searchRoot:GetDescendants() do
			if desc.Name == TROPHY_MODEL_NAME or desc.Name == KEYCARD_PART_NAME then
				collectTrophySubtree(entry, desc)
			end
		end
	end
end

local function hideTrophyForEntry(entry: PedestalEntry)
	if entry.hidden then
		return
	end
	entry.hidden = true

	-- Re-scan once in case trophy props were added after initial bind.
	collectTrophyVisuals(entry)

	for _, saved in entry.trophyParts do
		if saved.part.Parent ~= nil then
			saved.part.Transparency = 1
			saved.part.CanCollide = false
		end
	end
	for _, saved in entry.trophyGuis do
		if saved.gui.Parent ~= nil then
			saved.gui.Enabled = false
		end
	end
	for _, saved in entry.trophyDecals do
		if saved.decal.Parent ~= nil then
			saved.decal.Transparency = 1
		end
	end
	for _, saved in entry.trophyLights do
		if saved.light.Parent ~= nil then
			saved.light.Enabled = false
		end
	end
end

local function hideAllTrophies()
	for _, entry in pedestalEntries do
		hideTrophyForEntry(entry)
	end
end

local function restoreTrophyForEntry(entry: PedestalEntry)
	entry.hidden = false

	for _, saved in entry.trophyParts do
		if saved.part.Parent ~= nil then
			saved.part.Transparency = saved.transparency
			saved.part.CanCollide = saved.canCollide
		end
	end
	for _, saved in entry.trophyGuis do
		if saved.gui.Parent ~= nil then
			saved.gui.Enabled = saved.enabled
		end
	end
	for _, saved in entry.trophyDecals do
		if saved.decal.Parent ~= nil then
			saved.decal.Transparency = saved.transparency
		end
	end
	for _, saved in entry.trophyLights do
		if saved.light.Parent ~= nil then
			saved.light.Enabled = saved.enabled
		end
	end
end

local function clearCarriedVisual(userId: number)
	local existing = carriedVisuals[userId]
	if existing == nil then
		return
	end
	carriedVisuals[userId] = nil

	if existing.characterRemovingConn.Connected then
		existing.characterRemovingConn:Disconnect()
	end
	if existing.model.Parent ~= nil then
		existing.model:Destroy()
	end
end

local function clearAllCarriedVisuals()
	local userIds: { number } = {}
	for userId in carriedVisuals do
		table.insert(userIds, userId)
	end
	for _, userId in userIds do
		clearCarriedVisual(userId)
	end
end

local function makeWeldedPart(
	parent: Instance,
	anchor: BasePart,
	name: string,
	relativeCFrame: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = anchor.CFrame * relativeCFrame
	part.Color = color
	part.Material = material
	part.Anchored = false
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = anchor
	weld.Part1 = part
	weld.Parent = part

	return part
end

local function addKeycardBadgeGui(keycard: BasePart, face: Enum.NormalId)
	local gui = Instance.new("SurfaceGui")
	gui.Name = `CarriedKeycardGui_{face.Name}`
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Brightness = 0.85
	gui.MaxDistance = 80
	gui.Parent = keycard

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(42, 196, 224)
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local stripe = Instance.new("Frame")
	stripe.Size = UDim2.fromScale(1, 0.24)
	stripe.Position = UDim2.fromScale(0, 0.08)
	stripe.BackgroundColor3 = Color3.fromRGB(16, 44, 68)
	stripe.BorderSizePixel = 0
	stripe.Parent = bg

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(0.92, 0.56)
	label.Position = UDim2.fromScale(0.04, 0.36)
	label.BackgroundTransparency = 1
	label.Text = "KEY"
	label.TextColor3 = Color3.fromRGB(10, 26, 42)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = bg
end

local function attachCarriedVisual(player: Player)
	clearCarriedVisual(player.UserId)

	local character = player.Character
	if character == nil then
		return
	end

	local head = character:FindFirstChild("Head")
	local root = character:FindFirstChild("HumanoidRootPart")
	local anchor: BasePart?
	local baseOffset: Vector3
	if head ~= nil and head:IsA("BasePart") then
		anchor = head
		baseOffset = Vector3.new(0, 2.35, 0)
	elseif root ~= nil and root:IsA("BasePart") then
		anchor = root
		baseOffset = Vector3.new(0, 4.4, 0)
	else
		return
	end
	assert(anchor ~= nil, "Anchor part must exist")

	local stale = character:FindFirstChild(CARRIED_MODEL_NAME)
	if stale ~= nil then
		stale:Destroy()
	end

	local model = Instance.new("Model")
	model.Name = CARRIED_MODEL_NAME
	model:SetAttribute("IsCarriedTheftVisual", true)
	model.Parent = character

	local goldColor = Color3.fromRGB(255, 208, 48)
	local fabricWhite = Color3.fromRGB(248, 244, 232)
	local royalRed = Color3.fromRGB(190, 28, 38)
	local silverClip = Color3.fromRGB(220, 228, 236)

	local waistband = makeWeldedPart(
		model,
		anchor,
		"Waistband",
		CFrame.new(baseOffset + Vector3.new(0, 0.36, 0)),
		Vector3.new(1.85, 0.32, 0.36),
		goldColor,
		Enum.Material.Metal
	)
	model.PrimaryPart = waistband

	makeWeldedPart(
		model,
		anchor,
		"GarmentUpper",
		CFrame.new(baseOffset + Vector3.new(0, 0.02, 0)),
		Vector3.new(1.75, 0.4, 0.32),
		fabricWhite,
		Enum.Material.Fabric
	)
	makeWeldedPart(
		model,
		anchor,
		"GarmentLower",
		CFrame.new(baseOffset + Vector3.new(0, -0.32, 0)),
		Vector3.new(0.84, 0.36, 0.32),
		fabricWhite,
		Enum.Material.Fabric
	)
	makeWeldedPart(
		model,
		anchor,
		"LeftLegTrim",
		CFrame.new(baseOffset + Vector3.new(-0.62, -0.28, 0)) * CFrame.Angles(0, 0, math.rad(-42)),
		Vector3.new(0.7, 0.14, 0.36),
		goldColor,
		Enum.Material.Metal
	)
	makeWeldedPart(
		model,
		anchor,
		"RightLegTrim",
		CFrame.new(baseOffset + Vector3.new(0.62, -0.28, 0)) * CFrame.Angles(0, 0, math.rad(42)),
		Vector3.new(0.7, 0.14, 0.36),
		goldColor,
		Enum.Material.Metal
	)
	makeWeldedPart(
		model,
		anchor,
		"RoyalCrest",
		CFrame.new(baseOffset + Vector3.new(0, 0.02, -0.18)),
		Vector3.new(0.42, 0.28, 0.08),
		royalRed,
		Enum.Material.Neon
	)

	-- Clipped cyan garage keycard badge visible from both front and back.
	local keycard = makeWeldedPart(
		model,
		anchor,
		"KeycardBadge",
		CFrame.new(baseOffset + Vector3.new(0.72, 0.28, 0.26)) * CFrame.Angles(0, 0, math.rad(-14)),
		Vector3.new(0.95, 0.6, 0.12),
		Color3.fromRGB(32, 178, 208),
		Enum.Material.SmoothPlastic
	)
	makeWeldedPart(
		model,
		anchor,
		"KeycardClip",
		CFrame.new(baseOffset + Vector3.new(0.56, 0.46, 0.2)),
		Vector3.new(0.2, 0.24, 0.16),
		silverClip,
		Enum.Material.Metal
	)

	addKeycardBadgeGui(keycard, Enum.NormalId.Front)
	addKeycardBadgeGui(keycard, Enum.NormalId.Back)

	local keyLight = Instance.new("PointLight")
	keyLight.Color = Color3.fromRGB(70, 235, 255)
	keyLight.Brightness = 0.6
	keyLight.Range = 10
	keyLight.Parent = keycard

	local charRemovingConn = player.CharacterRemoving:Connect(function()
		clearCarriedVisual(player.UserId)
	end)

	carriedVisuals[player.UserId] = {
		model = model,
		characterRemovingConn = charRemovingConn,
	}
end

local function cancelGateTweens(entry: HallwayDoorEntry)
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

local function openHallwayDoorEntry(entry: HallwayDoorEntry, instant: boolean?)
	if entry.opened then
		return
	end
	entry.opened = true

	cancelGateTweens(entry)
	local myToken = entry.tweenToken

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

local function openAllHallwayDoors(instant: boolean?)
	for _, entry in hallwayDoorEntries do
		openHallwayDoorEntry(entry, instant)
	end
end

local function closeHallwayDoorEntry(entry: HallwayDoorEntry)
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
end

local function handlePedestalTriggered(player: Player)
	if not canPlayerInteract(player) then
		return
	end
	if not RunStateService.SetPartyFlag(THEFT_FLAG_ID, player.UserId) then
		return
	end
	if theftTriggered then
		return
	end
	theftTriggered = true

	setPromptsEnabled(false)
	hideAllTrophies()
	attachCarriedVisual(player)

	local cue: Types.CuePayload = {
		id = "MansionAlarm",
		speaker = Strings.Characters.System,
		title = "ALARM!",
		message = `{Strings.Narrative.MansionTheftAlert} {Strings.Narrative.MansionAlarm}`,
		icon = "alarm",
		shape = "triangle",
		colorHex = "#EF4444",
		duration = 4.5,
	}
	RunStateService.SendNarrativeCue(cue)

	RunStateService.SetObjective(NEXT_OBJECTIVE_ID)

	RunStateService.UnlockGate(HALLWAY_GATE_ID, player.UserId)
	openAllHallwayDoors(false)

	OnTheftTriggered:Fire(player.UserId)
end

local function bindPedestal(instance: Instance)
	if pedestalEntries[instance] ~= nil then
		return
	end
	if not matchesMansionChapter(instance) then
		return
	end

	local host = getPromptParent(instance)
	if host == nil then
		return
	end

	local prompt = ensurePrompt(host)
	local promptConnection = prompt.Triggered:Connect(handlePedestalTriggered)

	local entry: PedestalEntry = {
		instance = instance,
		prompt = prompt,
		promptConnection = promptConnection,
		trophyParts = {},
		trophyPartSet = {},
		trophyGuis = {},
		trophyGuiSet = {},
		trophyDecals = {},
		trophyDecalSet = {},
		trophyLights = {},
		trophyLightSet = {},
		hidden = false,
	}
	collectTrophyVisuals(entry)
	pedestalEntries[instance] = entry

	local alreadyStolen = theftTriggered or RunStateService.GetPartyFlag(THEFT_FLAG_ID)
	prompt.Enabled = isMansionActive() and not alreadyStolen
	if alreadyStolen then
		hideTrophyForEntry(entry)
	end
end

local function unbindPedestal(instance: Instance)
	local entry = pedestalEntries[instance]
	if entry == nil then
		return
	end
	entry.promptConnection:Disconnect()
	pedestalEntries[instance] = nil
end

local function bindHallwayDoor(instance: Instance)
	if hallwayDoorEntries[instance] ~= nil then
		return
	end
	if not matchesMansionChapter(instance) then
		return
	end
	if instance:GetAttribute(Tags.Attributes.Id) ~= HALLWAY_GATE_ID then
		return
	end

	local parts, guis = collectGateVisuals(instance)
	local entry: HallwayDoorEntry = {
		instance = instance,
		parts = parts,
		guis = guis,
		activeTweens = {},
		tweenToken = 0,
		opened = false,
	}
	hallwayDoorEntries[instance] = entry

	if RunStateService.IsGateOpened(HALLWAY_GATE_ID) then
		openHallwayDoorEntry(entry, true)
	end
end

local function unbindHallwayDoor(instance: Instance)
	local entry = hallwayDoorEntries[instance]
	if entry == nil then
		return
	end
	cancelGateTweens(entry)
	hallwayDoorEntries[instance] = nil
end

local function handleRunReset(_runId: number, chapterId: Types.ChapterId)
	theftTriggered = false
	clearAllCarriedVisuals()

	for _, entry in pedestalEntries do
		restoreTrophyForEntry(entry)
	end
	for _, entry in hallwayDoorEntries do
		closeHallwayDoorEntry(entry)
	end

	setPromptsEnabled(chapterId == CHAPTER_ID)
end

function MansionTheftService.Init()
	if initialized then
		return
	end
	initialized = true
end

function MansionTheftService.Start()
	if not initialized then
		MansionTheftService.Init()
	end
	if started then
		return
	end
	started = true

	theftTriggered = RunStateService.GetPartyFlag(THEFT_FLAG_ID)

	for _, instance in CollectionService:GetTagged(Tags.Names.MansionPedestal) do
		bindPedestal(instance)
	end
	for _, instance in CollectionService:GetTagged(Tags.Names.PartyGate) do
		bindHallwayDoor(instance)
	end

	CollectionService:GetInstanceAddedSignal(Tags.Names.MansionPedestal):Connect(bindPedestal)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.MansionPedestal):Connect(unbindPedestal)
	CollectionService:GetInstanceAddedSignal(Tags.Names.PartyGate):Connect(bindHallwayDoor)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.PartyGate):Connect(unbindHallwayDoor)

	RunStateService.OnGateOpened:Connect(function(gateId: string, _actorUserId: number?)
		if gateId == HALLWAY_GATE_ID then
			openAllHallwayDoors(false)
		end
	end)
	RunStateService.OnRunReset:Connect(handleRunReset)
	Players.PlayerRemoving:Connect(function(player: Player)
		clearCarriedVisual(player.UserId)
	end)
end

function MansionTheftService.IsTheftTriggered(): boolean
	return theftTriggered
end

return MansionTheftService
