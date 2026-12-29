--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local DigShaftState = require(Shared:WaitForChild("DigShaftState"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

type SavedPart = {
	part: BasePart,
	transparency: number,
	canCollide: boolean,
}

type LayerEntry = {
	layerIndex: number,
	instance: BasePart,
	prompt: ProximityPrompt,
	conn: RBXScriptConnection,
	parts: { SavedPart },
	activeTweens: { Tween },
}

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local PROMPT_NAME = "DigShaftPrompt"
local DIG_FADE_SECONDS = 0.35

local DigShaftService = {
	Priority = 34,
}

local started = false
local shaftState = DigShaftState.new(ChapterConfig.DigShaftLayers)
local layersByIndex: { [number]: LayerEntry } = {}
local layersByInstance: { [Instance]: LayerEntry } = {}
local connections: { any } = {}

local function matchesChapter1(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_NAME
end

local function syncLayerPrompts()
	local activeIdx = shaftState:GetActiveLayerIndex()
	for layerIndex, entry in layersByIndex do
		if entry.prompt.Parent ~= nil then
			entry.prompt.Enabled = (activeIdx ~= nil and layerIndex == activeIdx)
		end
	end
end

local function cancelLayerTweens(entry: LayerEntry)
	for _, tween in entry.activeTweens do
		tween:Cancel()
	end
	table.clear(entry.activeTweens)
end

local function clearLayerVisuals(entry: LayerEntry)
	cancelLayerTweens(entry)
	local tweenInfo =
		TweenInfo.new(DIG_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, saved in entry.parts do
		if saved.part.Parent ~= nil then
			saved.part.CanCollide = false
			local tween = TweenService:Create(saved.part, tweenInfo, { Transparency = 1 })
			table.insert(entry.activeTweens, tween)
			tween:Play()
		end
	end
end

local function restoreLayerVisuals(entry: LayerEntry)
	cancelLayerTweens(entry)
	for _, saved in entry.parts do
		if saved.part.Parent ~= nil then
			saved.part.Transparency = saved.transparency
			saved.part.CanCollide = saved.canCollide
		end
	end
end

local function handleDigTriggered(player: Player, entry: LayerEntry)
	if RunStateService.GetChapterId() ~= CHAPTER_NAME or RunStateService.GetPhase() ~= "Active" then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end

	local hasShovel = RunStateService.GetPartyFlag(ChapterConfig.Flags.HasShovel)
	local result = shaftState:TryDigLayer(entry.layerIndex, hasShovel)

	if not result.accepted then
		if result.reason == "NeedShovel" then
			RunStateService.SendNarrativeCue({
				id = "Hint",
				speaker = Strings.Characters.System,
				title = "Dirt Dig Shaft",
				message = Strings.Hints.NeedShovel,
				icon = "warning",
				shape = "triangle",
				colorHex = "#FBBF24",
				duration = 2.0,
			}, player)
		end
		return
	end

	clearLayerVisuals(entry)
	syncLayerPrompts()

	if result.completed then
		RunStateService.UnlockGate(ChapterConfig.Gates.DigShaft, player.UserId)
		RunStateService.SetObjective("CrossSewer")
		RunStateService.SendNarrativeCue({
			id = "DigProgress",
			speaker = Strings.Characters.BigBao,
			message = "Shaft cleared (5/5)! Drop down into the underground sewers!",
			icon = "star",
			shape = "diamond",
			colorHex = "#34D399",
			duration = 3.5,
		})
	else
		RunStateService.SendNarrativeCue({
			id = "DigProgress",
			speaker = Strings.Characters.System,
			title = "Dig Shaft",
			message = `Dug layer {result.clearedCount}/{result.totalLayers}! Keep digging!`,
			icon = "tool",
			shape = "square",
			colorHex = "#FACC15",
			duration = 2.0,
		})
	end
end

local function bindLayer(instance: Instance)
	if layersByInstance[instance] ~= nil or not matchesChapter1(instance) then
		return
	end
	if not instance:IsA("BasePart") then
		return
	end
	local indexAttr = instance:GetAttribute(Tags.Attributes.LayerIndex)
	if type(indexAttr) ~= "number" then
		return
	end
	local layerIndex = math.floor(indexAttr)

	local existing = instance:FindFirstChild(PROMPT_NAME)
	local prompt: ProximityPrompt
	if existing ~= nil and existing:IsA("ProximityPrompt") then
		prompt = existing
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = PROMPT_NAME
		prompt.Parent = instance
	end
	prompt.ActionText = Strings.Prompts.DigDirtLayer.actionText
	prompt.ObjectText = `Dirt Layer {layerIndex}/{shaftState:GetTotalLayers()}`
	prompt.MaxActivationDistance = 14
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E

	local parts: { SavedPart } = {
		{
			part = instance,
			transparency = instance.Transparency,
			canCollide = instance.CanCollide,
		},
	}
	for _, desc in instance:GetDescendants() do
		if desc:IsA("BasePart") then
			table.insert(parts, {
				part = desc,
				transparency = desc.Transparency,
				canCollide = desc.CanCollide,
			})
		end
	end

	local entry: LayerEntry = {
		layerIndex = layerIndex,
		instance = instance,
		prompt = prompt,
		conn = nil :: any,
		parts = parts,
		activeTweens = {},
	}
	entry.conn = prompt.Triggered:Connect(function(player: Player)
		handleDigTriggered(player, entry)
	end)

	layersByIndex[layerIndex] = entry
	layersByInstance[instance] = entry

	if shaftState:IsLayerCleared(layerIndex) then
		instance.CanCollide = false
		instance.Transparency = 1
		for _, saved in parts do
			saved.part.CanCollide = false
			saved.part.Transparency = 1
		end
	end

	syncLayerPrompts()
end

local function unbindLayer(instance: Instance)
	local entry = layersByInstance[instance]
	if entry == nil then
		return
	end
	cancelLayerTweens(entry)
	entry.conn:Disconnect()
	layersByInstance[instance] = nil
	if layersByIndex[entry.layerIndex] == entry then
		layersByIndex[entry.layerIndex] = nil
	end
end

local function onRunReset(_runId: number, _chapterId: Types.ChapterId)
	shaftState:Reset()
	for _, entry in layersByIndex do
		restoreLayerVisuals(entry)
	end
	syncLayerPrompts()
end

function DigShaftService.Init()
	-- Layer discovery runs in Start() after graybox builders finish.
end

function DigShaftService.Start()
	if started then
		return
	end
	started = true

	for _, inst in CollectionService:GetTagged(Tags.Names.DigShaftLayer) do
		bindLayer(inst)
	end
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.DigShaftLayer):Connect(bindLayer)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.DigShaftLayer):Connect(unbindLayer)
	)
	table.insert(connections, RunStateService.OnRunReset:Connect(onRunReset))
	syncLayerPrompts()
end

function DigShaftService.Stop()
	if not started then
		return
	end
	started = false
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for inst in table.clone(layersByInstance) do
		unbindLayer(inst)
	end
end

return DigShaftService
