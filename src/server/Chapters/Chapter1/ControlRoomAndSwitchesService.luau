--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))
local LaserHazardService = require(script.Parent:WaitForChild("LaserHazardService"))

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local SECURITY_THRESHOLD_GROUP = "SecurityThreshold"
local UPPER_CONTROL_GROUP = "UpperControlApproach"
local SHUTTER_TWEEN_SECONDS = 1.0
local TRAP_DEBOUNCE_SECONDS = 1.5
local PROMPT_NAME = "SecuritySwitchPrompt"

local INDICATOR_LOCKED_COLOR = Color3.fromRGB(239, 68, 68)
local INDICATOR_ACTIVE_COLOR = Color3.fromRGB(52, 211, 153)
local BARRIER_SIGN_LOCKED_BG = Color3.fromRGB(54, 22, 22)
local BARRIER_SIGN_LOCKED_TEXT = Color3.fromRGB(255, 118, 108)
local BARRIER_SIGN_OPEN_BG = Color3.fromRGB(22, 54, 34)
local BARRIER_SIGN_OPEN_TEXT = Color3.fromRGB(110, 255, 165)

type SwitchEntry = {
	instance: Instance,
	kind: string,
	prompt: ProximityPrompt,
	conn: RBXScriptConnection,
	indicator: BasePart?,
	used: boolean,
}

type SlatEntry = {
	part: BasePart,
	closedCFrame: CFrame,
}

local ControlRoomAndSwitchesService = {
	Priority = 33,
}

local started = false
local switches: { [Instance]: SwitchEntry } = {}
local trapConnections: { [Instance]: RBXScriptConnection } = {}
local garageSlats: { SlatEntry } = {}
local activeTweens: { Tween } = {}
local trapDebounceUntil: { [number]: number } = {}
local connections: { any } = {}
local garageOpened = false

local function matchesChapter1(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_NAME
end

local function canPlayerInteract(player: Player): boolean
	if RunStateService.GetChapterId() ~= CHAPTER_NAME then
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

local function getAlivePlayerFromHit(hit: BasePart): Player?
	local parent = hit.Parent
	if parent == nil then
		return nil
	end
	local player = Players:GetPlayerFromCharacter(parent)
	if player == nil then
		local model = hit:FindFirstAncestorOfClass("Model")
		if model ~= nil then
			player = Players:GetPlayerFromCharacter(model)
		end
	end
	if player == nil then
		return nil
	end
	local character = player.Character
	if character == nil then
		return nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end
	return player
end

local function cancelShutterTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function collectGarageSlats()
	table.clear(garageSlats)
	local chapter1 = workspace:FindFirstChild(CHAPTER_NAME)
	if chapter1 == nil then
		return
	end
	for _, desc in chapter1:GetDescendants() do
		if desc:IsA("BasePart") and desc:GetAttribute("GarageShutterSlat") == true then
			local savedCF = desc:GetAttribute("ClosedCFrame")
			local closedCF = if typeof(savedCF) == "CFrame" then savedCF else desc.CFrame
			table.insert(garageSlats, {
				part = desc,
				closedCFrame = closedCF,
			})
		end
	end
end

local function updateSecurityBarrierSign(disabled: boolean)
	local chapter1 = workspace:FindFirstChild(CHAPTER_NAME)
	if chapter1 == nil then
		return
	end
	local sign = chapter1:FindFirstChild("SecurityBarrierSign", true)
	if sign == nil or not sign:IsA("BasePart") then
		return
	end
	sign.Color = if disabled then BARRIER_SIGN_OPEN_BG else BARRIER_SIGN_LOCKED_BG
	local signGui = sign:FindFirstChild("SignGui")
	local label = if signGui ~= nil then signGui:FindFirstChild("Label") else nil
	if label ~= nil and label:IsA("TextLabel") then
		label.Text = if disabled
			then "SECURITY BARRIER — DISABLED"
			else "SECURITY BARRIER — F2 OVERRIDE"
		label.TextColor3 = if disabled then BARRIER_SIGN_OPEN_TEXT else BARRIER_SIGN_LOCKED_TEXT
	end
end

local function openGarageShutter()
	if garageOpened then
		return
	end
	garageOpened = true

	if #garageSlats == 0 then
		collectGarageSlats()
	end

	cancelShutterTweens()
	local tweenInfo =
		TweenInfo.new(SHUTTER_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for arrayIdx, entry in garageSlats do
		if entry.part.Parent ~= nil then
			entry.part.CanCollide = false
			local idxAttr = entry.part:GetAttribute("SlatIndex")
			local slatIdx = if type(idxAttr) == "number" then idxAttr else arrayIdx
			local targetY = 13.2 + (slatIdx - 1) * 0.35
			local pos = entry.closedCFrame.Position
			local targetCF = CFrame.new(pos.X, targetY, pos.Z) * entry.closedCFrame.Rotation
			local tween = TweenService:Create(entry.part, tweenInfo, { CFrame = targetCF })
			table.insert(activeTweens, tween)
			tween:Play()
		end
	end
end

local function resetGarageShutter()
	cancelShutterTweens()
	garageOpened = false
	if #garageSlats == 0 then
		collectGarageSlats()
	end
	for _, entry in garageSlats do
		if entry.part.Parent ~= nil then
			entry.part.CFrame = entry.closedCFrame
			entry.part.CanCollide = true
		end
	end
end

local function setIndicatorColor(entry: SwitchEntry, color: Color3)
	if entry.indicator ~= nil and entry.indicator.Parent ~= nil then
		entry.indicator.Color = color
	end
end

local function handleSwitchTriggered(player: Player, entry: SwitchEntry)
	if not canPlayerInteract(player) then
		return
	end
	if entry.used then
		return
	end

	if entry.kind == "ControlRoomLaserOverride" then
		entry.used = true
		entry.prompt.Enabled = false
		setIndicatorColor(entry, INDICATOR_ACTIVE_COLOR)

		local didSet =
			RunStateService.SetPartyFlag(ChapterConfig.Flags.LaserOverridePressed, player.UserId)
		LaserHazardService.SetGroupDisabled(SECURITY_THRESHOLD_GROUP, true)
		LaserHazardService.SetGroupDisabled(UPPER_CONTROL_GROUP, true)
		updateSecurityBarrierSign(true)

		if didSet then
			RunStateService.SetObjective("EnterSecurityWing")
			RunStateService.SendNarrativeCue({
				id = "ControlRoom",
				speaker = Strings.Characters.BigBao,
				message = "Security laser wall disabled! Head back down to Floor 1 and enter the NE Security Wing!",
				icon = "star",
				shape = "diamond",
				colorHex = "#34D399",
				duration = 4.0,
			})
		end
	elseif entry.kind == "GarageDoorSwitch" then
		entry.used = true
		entry.prompt.Enabled = false
		setIndicatorColor(entry, INDICATOR_ACTIVE_COLOR)

		RunStateService.UnlockGate(ChapterConfig.Gates.GarageDoor, player.UserId)
		openGarageShutter()

		RunStateService.SendNarrativeCue({
			id = "GarageTrap",
			speaker = Strings.Characters.BigBao,
			message = "Wait... what's behind that garage door?!",
			icon = "warning",
			shape = "triangle",
			colorHex = "#FBBF24",
			duration = 3.0,
		})
	end
end

local function bindSwitch(instance: Instance)
	if switches[instance] ~= nil or not matchesChapter1(instance) then
		return
	end
	local kindAttr = instance:GetAttribute(Tags.Attributes.SwitchKind)
	if type(kindAttr) ~= "string" then
		return
	end
	local promptStrings = if kindAttr == "ControlRoomLaserOverride"
		then Strings.Prompts.ControlRoomSwitch
		elseif kindAttr == "GarageDoorSwitch" then Strings.Prompts.GarageSwitch
		else nil
	if promptStrings == nil then
		return
	end

	local host: Instance? = if instance:IsA("BasePart")
		then instance
		elseif instance:IsA("Model") then instance.PrimaryPart or instance:FindFirstChildWhichIsA(
			"BasePart",
			true
		)
		else nil
	if host == nil then
		return
	end

	local existingPrompt = host:FindFirstChild(PROMPT_NAME)
	local prompt: ProximityPrompt
	if existingPrompt ~= nil and existingPrompt:IsA("ProximityPrompt") then
		prompt = existingPrompt
	else
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = PROMPT_NAME
		prompt.Parent = host
	end
	prompt.ActionText = promptStrings.actionText
	prompt.ObjectText = promptStrings.objectText
	prompt.MaxActivationDistance = 12
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Enabled = true

	local indicatorInst = instance:FindFirstChild("SwitchIndicator", true)
	local indicator = if indicatorInst ~= nil and indicatorInst:IsA("BasePart")
		then indicatorInst
		else nil

	local entry: SwitchEntry = {
		instance = instance,
		kind = kindAttr,
		prompt = prompt,
		conn = nil :: any,
		indicator = indicator,
		used = false,
	}
	entry.conn = prompt.Triggered:Connect(function(player: Player)
		handleSwitchTriggered(player, entry)
	end)
	setIndicatorColor(entry, INDICATOR_LOCKED_COLOR)
	switches[instance] = entry

	if
		kindAttr == "ControlRoomLaserOverride"
		and RunStateService.GetPartyFlag(ChapterConfig.Flags.LaserOverridePressed)
	then
		entry.used = true
		entry.prompt.Enabled = false
		setIndicatorColor(entry, INDICATOR_ACTIVE_COLOR)
		LaserHazardService.SetGroupDisabled(SECURITY_THRESHOLD_GROUP, true)
		LaserHazardService.SetGroupDisabled(UPPER_CONTROL_GROUP, true)
		updateSecurityBarrierSign(true)
	end
end

local function unbindSwitch(instance: Instance)
	local entry = switches[instance]
	if entry == nil then
		return
	end
	entry.conn:Disconnect()
	switches[instance] = nil
end

local function handleGarageTrapTouched(hit: BasePart)
	if not garageOpened then
		return
	end
	if RunStateService.GetChapterId() ~= CHAPTER_NAME or RunStateService.GetPhase() ~= "Active" then
		return
	end
	local player = getAlivePlayerFromHit(hit)
	if player == nil or RunStateService.IsSpectator(player.UserId) then
		return
	end

	local now = os.clock()
	local cooldown = trapDebounceUntil[player.UserId]
	if cooldown ~= nil and now < cooldown then
		return
	end
	trapDebounceUntil[player.UserId] = now + TRAP_DEBOUNCE_SECONDS

	RunStateService.SendNarrativeCue({
		id = "GarageTrap",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.GarageTrapGag,
		icon = "warning",
		shape = "triangle",
		colorHex = "#F87171",
		duration = 4.5,
	}, player)
	RunStateService.RespawnPlayerAtCheckpoint(player, "CaughtBySoldiers")
end

local function bindTrapZone(instance: Instance)
	if trapConnections[instance] ~= nil or not matchesChapter1(instance) then
		return
	end
	if not instance:IsA("BasePart") then
		return
	end
	trapConnections[instance] = instance.Touched:Connect(handleGarageTrapTouched)
end

local function unbindTrapZone(instance: Instance)
	local conn = trapConnections[instance]
	if conn ~= nil then
		conn:Disconnect()
		trapConnections[instance] = nil
	end
end

local function onRunReset(_runId: number, _chapterId: Types.ChapterId)
	table.clear(trapDebounceUntil)
	resetGarageShutter()
	updateSecurityBarrierSign(false)
	for _, entry in switches do
		entry.used = false
		if entry.prompt.Parent ~= nil then
			entry.prompt.Enabled = true
		end
		setIndicatorColor(entry, INDICATOR_LOCKED_COLOR)
	end
end

function ControlRoomAndSwitchesService.Init()
	-- Bindings run in Start() after builders finish.
end

function ControlRoomAndSwitchesService.Start()
	if started then
		return
	end
	started = true

	collectGarageSlats()

	for _, inst in CollectionService:GetTagged(Tags.Names.SecuritySwitch) do
		bindSwitch(inst)
	end
	for _, inst in CollectionService:GetTagged(Tags.Names.GarageTrapZone) do
		bindTrapZone(inst)
	end

	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.SecuritySwitch):Connect(bindSwitch)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.SecuritySwitch):Connect(unbindSwitch)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.GarageTrapZone):Connect(bindTrapZone)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.GarageTrapZone)
			:Connect(unbindTrapZone)
	)
	table.insert(connections, RunStateService.OnRunReset:Connect(onRunReset))
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			trapDebounceUntil[player.UserId] = nil
		end)
	)
end

function ControlRoomAndSwitchesService.Stop()
	if not started then
		return
	end
	started = false
	cancelShutterTweens()
	for _, conn in connections do
		conn:Disconnect()
	end
	table.clear(connections)
	for inst in table.clone(switches) do
		unbindSwitch(inst)
	end
	for inst in table.clone(trapConnections) do
		unbindTrapZone(inst)
	end
	table.clear(trapDebounceUntil)
end

return ControlRoomAndSwitchesService
