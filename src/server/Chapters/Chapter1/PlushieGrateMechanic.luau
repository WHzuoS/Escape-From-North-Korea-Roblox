--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

local RatBossService = require(script.Parent:WaitForChild("RatBossService"))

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
	cframe: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number,
}

type SavedLightState = {
	light: PointLight,
	brightness: number,
	color: Color3,
	range: number,
}

type StationEntry = {
	instance: Instance,
	promptHost: BasePart?,
	prompt: ProximityPrompt,
	promptConnection: RBXScriptConnection,
	stationPart: SavedPartState?,
	plushieParts: { SavedPartState },
	plushiePartSet: { [BasePart]: boolean },
	plushieBaseY: number,
	lights: { SavedLightState },
	bounceToken: number,
	activeTweens: { Tween },
}

type GrateEntry = {
	part: BasePart,
	saved: SavedPartState,
	effectToken: number,
	activeTweens: { Tween },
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
				warn(`[PlushieGrateMechanic] Signal listener error: {tostring(err)}`)
			end
		end
	end

	return signal :: Signal<T...>
end

local CHAPTER_ID = ChapterConfig.Chapters.Chapter1
local PROMPT_NAME = "PlushieSqueakPrompt"
local PROMPT_MAX_DISTANCE = 12
local PLUSHIE_MODEL_NAME = "BigKimPlushie"

local COLOR_LURE_PRIMARY = Color3.fromRGB(244, 114, 182)
local COLOR_LURE_ACCENT = Color3.fromRGB(250, 204, 21)
local COLOR_MISS_RING = Color3.fromRGB(251, 191, 36)
local COLOR_GRATE_SLAM = Color3.fromRGB(250, 204, 21)
local COLOR_GRATE_DEFEAT = Color3.fromRGB(52, 211, 153)

local SOUND_RING_START_DIAMETER = 2.0
local SOUND_RING_LURE_END_DIAMETER = 26.0
local SOUND_RING_MISS_END_DIAMETER = 12.0
local SOUND_RING_DURATION = 0.62
local LURE_WAVE_TRAVEL_SECONDS = 0.28
local GRATE_IMPACT_RING_DURATION = 0.55

local OnPlushieSqueak: Signal<number, boolean, string> = createSignal()

local PlushieGrateMechanic = {
	Priority = 35,
	OnPlushieSqueak = OnPlushieSqueak,
}

local initialized = false
local started = false

local stationEntries: { [Instance]: StationEntry } = {}
local grateEntries: { [BasePart]: GrateEntry } = {}
local activeVfxInstances: { [Instance]: boolean } = {}
local activeVfxTweens: { Tween } = {}
local vfxGeneration = 0

local cooldownUntil = -math.huge
local squeakInFlight = false
local handlingSqueak = false
local defeatAnnounced = false
local lastAppliedGateStage = 0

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

local function snapshotPart(part: BasePart): SavedPartState
	return {
		part = part,
		cframe = part.CFrame,
		size = part.Size,
		color = part.Color,
		material = part.Material,
		transparency = part.Transparency,
	}
end

local function restorePart(saved: SavedPartState)
	if saved.part.Parent == nil then
		return
	end
	saved.part.CFrame = saved.cframe
	saved.part.Size = saved.size
	saved.part.Color = saved.color
	saved.part.Material = saved.material
	saved.part.Transparency = saved.transparency
end

local function restoreLight(saved: SavedLightState)
	if saved.light.Parent == nil then
		return
	end
	saved.light.Brightness = saved.brightness
	saved.light.Color = saved.color
	saved.light.Range = saved.range
end

local function cancelTweenList(tweens: { Tween })
	for _, tween in tweens do
		tween:Cancel()
	end
	table.clear(tweens)
end

local function trackVfxInstance(instance: Instance)
	activeVfxInstances[instance] = true
end

local function destroyVfxInstance(instance: Instance)
	activeVfxInstances[instance] = nil
	if instance.Parent ~= nil then
		instance:Destroy()
	end
end

local function cleanupAllVfx()
	vfxGeneration += 1
	cancelTweenList(activeVfxTweens)
	for inst in table.clone(activeVfxInstances) do
		destroyVfxInstance(inst)
	end
end

local function getVfxParent(originInst: Instance?): Instance
	if originInst ~= nil and originInst.Parent ~= nil then
		return originInst.Parent
	end
	return Workspace
end

local function getPromptHost(instance: Instance): BasePart?
	if instance:IsA("BasePart") then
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

local function ensurePrompt(host: BasePart): ProximityPrompt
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

	prompt.ActionText = Strings.Prompts.PlushieStation.actionText
	prompt.ObjectText = Strings.Prompts.PlushieStation.objectText
	prompt.MaxActivationDistance = PROMPT_MAX_DISTANCE
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.Enabled = true

	return prompt
end

local function collectPlushieVisuals(entry: StationEntry)
	local root = entry.instance

	local function addPlushiePart(part: BasePart)
		if entry.stationPart ~= nil and part == entry.stationPart.part then
			return
		end
		if entry.plushiePartSet[part] then
			return
		end
		entry.plushiePartSet[part] = true
		table.insert(entry.plushieParts, snapshotPart(part))
	end

	for _, desc in root:GetDescendants() do
		if desc:IsA("BasePart") then
			addPlushiePart(desc)
		elseif desc:IsA("PointLight") then
			local alreadyTracked = false
			for _, savedLight in entry.lights do
				if savedLight.light == desc then
					alreadyTracked = true
					break
				end
			end
			if not alreadyTracked then
				table.insert(entry.lights, {
					light = desc,
					brightness = desc.Brightness,
					color = desc.Color,
					range = desc.Range,
				})
			end
		end
	end

	-- Chapter1Builder places BigKimPlushie as a sibling Model next to PlushieStation.
	local parent = root.Parent
	if parent ~= nil then
		local siblingModel = parent:FindFirstChild(PLUSHIE_MODEL_NAME)
		if siblingModel ~= nil then
			for _, desc in siblingModel:GetDescendants() do
				if desc:IsA("BasePart") then
					addPlushiePart(desc)
				end
			end
		end
	end

	local minY = math.huge
	for _, saved in entry.plushieParts do
		local bottomY = saved.cframe.Position.Y - saved.size.Y * 0.5
		if bottomY < minY then
			minY = bottomY
		end
	end
	if minY < math.huge then
		entry.plushieBaseY = minY
	elseif entry.stationPart ~= nil then
		entry.plushieBaseY = entry.stationPart.cframe.Position.Y + entry.stationPart.size.Y * 0.5
	end
end

local function setAllPromptsEnabled(enabled: boolean)
	for _, entry in stationEntries do
		if entry.prompt.Parent ~= nil then
			entry.prompt.Enabled = enabled
		end
	end
end

local function findTargetGratePosition(): Vector3?
	for gratePart in grateEntries do
		if gratePart.Parent ~= nil then
			return gratePart.Position
		end
	end

	for _, inst in CollectionService:GetTagged(Tags.Names.LooseGrate) do
		if inst:IsA("BasePart") and matchesChapter1(inst) then
			return inst.Position
		end
	end

	for _, inst in CollectionService:GetTagged(Tags.Names.RatArena) do
		if inst:IsA("BasePart") and matchesChapter1(inst) then
			return Vector3.new(
				inst.Position.X,
				inst.Position.Y - inst.Size.Y * 0.5,
				inst.Position.Z
			)
		end
	end

	return nil
end

local function getPlushieOriginPosition(entry: StationEntry): Vector3
	if #entry.plushieParts > 0 then
		local sum = Vector3.zero
		local count = 0
		for _, saved in entry.plushieParts do
			if saved.part.Parent ~= nil then
				sum += saved.cframe.Position
				count += 1
			end
		end
		if count > 0 then
			return sum / count
		end
	end
	if entry.stationPart ~= nil then
		return entry.stationPart.cframe.Position + Vector3.new(0, 2.2, 0)
	end
	if entry.promptHost ~= nil then
		return entry.promptHost.Position + Vector3.new(0, 2.2, 0)
	end
	return Vector3.zero
end

local function computeScaledPartTransform(
	saved: SavedPartState,
	anchorY: number,
	scaleXZ: number,
	scaleY: number,
	liftY: number
): (CFrame, Vector3)
	local relY = saved.cframe.Position.Y - anchorY
	local newY = anchorY + relY * scaleY + liftY
	local pos = Vector3.new(saved.cframe.Position.X, newY, saved.cframe.Position.Z)
	local rotation = saved.cframe.Rotation
	local newSize =
		Vector3.new(saved.size.X * scaleXZ, saved.size.Y * scaleY, saved.size.Z * scaleXZ)
	return CFrame.new(pos) * rotation, newSize
end

local function resetStationVisuals(entry: StationEntry)
	entry.bounceToken += 1
	cancelTweenList(entry.activeTweens)
	if entry.stationPart ~= nil then
		restorePart(entry.stationPart)
	end
	for _, saved in entry.plushieParts do
		restorePart(saved)
	end
	for _, savedLight in entry.lights do
		restoreLight(savedLight)
	end
end

local function playPlushieBounce(entry: StationEntry, didLure: boolean)
	if #entry.plushieParts == 0 then
		collectPlushieVisuals(entry)
	end

	resetStationVisuals(entry)
	local myToken = entry.bounceToken

	local lightAccent = if didLure then COLOR_LURE_PRIMARY else COLOR_MISS_RING
	local peakBrightness = if didLure then 4.2 else 2.8
	local peakRange = if didLure then 24 else 18

	for _, savedLight in entry.lights do
		if savedLight.light.Parent ~= nil then
			local pulseUp = TweenService:Create(
				savedLight.light,
				TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
				{
					Brightness = peakBrightness,
					Color = lightAccent,
					Range = peakRange,
				}
			)
			table.insert(entry.activeTweens, pulseUp)
			pulseUp:Play()
		end
	end

	local anchorY = entry.plushieBaseY
	local squeezeXZ = if didLure then 1.24 else 1.14
	local squeezeY = if didLure then 0.76 else 0.86
	local hopXZ = if didLure then 0.90 else 0.95
	local hopY = if didLure then 1.18 else 1.09
	local hopLift = if didLure then 1.5 else 0.65

	-- Stage 1: snappy squash down (like squeaking a plush toy!).
	local squashInfo = TweenInfo.new(0.08, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, saved in entry.plushieParts do
		if saved.part.Parent ~= nil then
			local cf, sz = computeScaledPartTransform(saved, anchorY, squeezeXZ, squeezeY, -0.06)
			local t = TweenService:Create(saved.part, squashInfo, { CFrame = cf, Size = sz })
			table.insert(entry.activeTweens, t)
			t:Play()
		end
	end

	-- Stage 2: elastic hop upward.
	task.delay(0.08, function()
		if entry.bounceToken ~= myToken then
			return
		end
		local hopInfo = TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		for _, saved in entry.plushieParts do
			if saved.part.Parent ~= nil then
				local cf, sz = computeScaledPartTransform(saved, anchorY, hopXZ, hopY, hopLift)
				local t = TweenService:Create(saved.part, hopInfo, { CFrame = cf, Size = sz })
				table.insert(entry.activeTweens, t)
				t:Play()
			end
		end
	end)

	-- Stage 3: bounce cleanly back to exact original transforms & lighting.
	task.delay(0.26, function()
		if entry.bounceToken ~= myToken then
			return
		end
		local settleInfo = TweenInfo.new(0.28, Enum.EasingStyle.Bounce, Enum.EasingDirection.Out)
		for _, saved in entry.plushieParts do
			if saved.part.Parent ~= nil then
				local t = TweenService:Create(saved.part, settleInfo, {
					CFrame = saved.cframe,
					Size = saved.size,
				})
				table.insert(entry.activeTweens, t)
				t:Play()
			end
		end
		for _, savedLight in entry.lights do
			if savedLight.light.Parent ~= nil then
				local restoreT = TweenService:Create(
					savedLight.light,
					TweenInfo.new(0.32, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
					{
						Brightness = savedLight.brightness,
						Color = savedLight.color,
						Range = savedLight.range,
					}
				)
				table.insert(entry.activeTweens, restoreT)
				restoreT:Play()
			end
		end
	end)
end

local function spawnExpandingRing(
	parent: Instance,
	center: Vector3,
	color: Color3,
	startDiameter: number,
	endDiameter: number,
	duration: number,
	generation: number
)
	-- Solid soft-alpha neon cylinder for angled/side camera visibility.
	local disc = Instance.new("Part")
	disc.Name = "PlushieSoundDisc"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanTouch = false
	disc.CanQuery = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = color
	disc.Transparency = 0.52
	disc.Size = Vector3.new(0.14, startDiameter, startDiameter)
	disc.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	disc.Parent = parent
	trackVfxInstance(disc)

	-- Crisp hollow ring on top surface for high-contrast readability even on mute/grayscale.
	local ringHost = Instance.new("Part")
	ringHost.Name = "PlushieSoundRing"
	ringHost.Anchored = true
	ringHost.CanCollide = false
	ringHost.CanTouch = false
	ringHost.CanQuery = false
	ringHost.CastShadow = false
	ringHost.Transparency = 1
	ringHost.Size = Vector3.new(startDiameter, 0.08, startDiameter)
	ringHost.CFrame = CFrame.new(center)
	ringHost.Parent = parent
	trackVfxInstance(ringHost)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "RingGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(256, 256)
	gui.LightInfluence = 0
	gui.MaxDistance = 120
	gui.Parent = ringHost

	local circle = Instance.new("Frame")
	circle.Name = "Circle"
	circle.AnchorPoint = Vector2.new(0.5, 0.5)
	circle.Position = UDim2.fromScale(0.5, 0.5)
	circle.Size = UDim2.fromScale(0.9, 0.9)
	circle.BackgroundTransparency = 1
	circle.BorderSizePixel = 0
	circle.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = circle

	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 18
	stroke.Transparency = 0.05
	stroke.Parent = circle

	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local discTween = TweenService:Create(disc, info, {
		Size = Vector3.new(0.08, endDiameter, endDiameter),
		Transparency = 1,
	})
	local hostTween = TweenService:Create(ringHost, info, {
		Size = Vector3.new(endDiameter, 0.08, endDiameter),
	})
	local strokeTween = TweenService:Create(stroke, info, {
		Transparency = 1,
	})

	table.insert(activeVfxTweens, discTween)
	table.insert(activeVfxTweens, hostTween)
	table.insert(activeVfxTweens, strokeTween)

	discTween:Play()
	hostTween:Play()
	strokeTween:Play()

	task.delay(duration + 0.05, function()
		if vfxGeneration == generation then
			destroyVfxInstance(disc)
			destroyVfxInstance(ringHost)
		end
	end)
end

local function spawnDirectionalLureWave(
	parent: Instance,
	origin: Vector3,
	target: Vector3,
	isDefeat: boolean,
	generation: number
)
	local waveColor = if isDefeat then COLOR_GRATE_DEFEAT else COLOR_LURE_ACCENT
	local wave = Instance.new("Part")
	wave.Name = "PlushieLureWave"
	wave.Shape = Enum.PartType.Ball
	wave.Anchored = true
	wave.CanCollide = false
	wave.CanTouch = false
	wave.CanQuery = false
	wave.CastShadow = false
	wave.Material = Enum.Material.Neon
	wave.Color = waveColor
	wave.Transparency = 0.15
	wave.Size = Vector3.new(1.6, 1.6, 1.6)
	wave.CFrame = CFrame.new(origin)
	wave.Parent = parent
	trackVfxInstance(wave)

	local glow = Instance.new("PointLight")
	glow.Brightness = 3.0
	glow.Range = 14
	glow.Color = waveColor
	glow.Parent = wave

	local impactCenter = Vector3.new(target.X, target.Y + 0.45, target.Z)
	local travelTween = TweenService:Create(
		wave,
		TweenInfo.new(LURE_WAVE_TRAVEL_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
		{
			CFrame = CFrame.new(impactCenter),
			Size = Vector3.new(2.8, 2.8, 2.8),
			Transparency = 0.4,
		}
	)
	table.insert(activeVfxTweens, travelTween)
	travelTween:Play()

	task.delay(LURE_WAVE_TRAVEL_SECONDS, function()
		if vfxGeneration ~= generation then
			return
		end
		destroyVfxInstance(wave)
		spawnExpandingRing(
			parent,
			impactCenter,
			if isDefeat then COLOR_GRATE_DEFEAT else COLOR_GRATE_SLAM,
			3.0,
			if isDefeat then 26.0 else 18.0,
			GRATE_IMPACT_RING_DURATION,
			generation
		)
	end)
end

local function playSqueakSoundRingVfx(entry: StationEntry, didLure: boolean, isDefeat: boolean)
	local parent = getVfxParent(entry.instance)
	local origin = getPlushieOriginPosition(entry)
	local generation = vfxGeneration

	local primaryColor = if didLure
		then (if isDefeat then COLOR_GRATE_DEFEAT else COLOR_LURE_PRIMARY)
		else COLOR_MISS_RING
	local endDiameter = if didLure
		then SOUND_RING_LURE_END_DIAMETER
		else SOUND_RING_MISS_END_DIAMETER

	spawnExpandingRing(
		parent,
		origin,
		primaryColor,
		SOUND_RING_START_DIAMETER,
		endDiameter,
		SOUND_RING_DURATION,
		generation
	)

	if didLure then
		-- Second trailing ring for unmistakable visual punch on muted devices.
		task.delay(0.11, function()
			if vfxGeneration ~= generation then
				return
			end
			spawnExpandingRing(
				parent,
				origin,
				COLOR_LURE_ACCENT,
				SOUND_RING_START_DIAMETER,
				endDiameter * 0.85,
				SOUND_RING_DURATION * 0.9,
				generation
			)
		end)

		local targetPos = findTargetGratePosition()
		if targetPos ~= nil then
			spawnDirectionalLureWave(parent, origin, targetPos, isDefeat, generation)
		end
	end
end

local function resetGrateVisuals(entry: GrateEntry)
	entry.effectToken += 1
	cancelTweenList(entry.activeTweens)
	restorePart(entry.saved)
end

local function flashAndShakeLooseGrates(isDefeat: boolean)
	local flashColor = if isDefeat then COLOR_GRATE_DEFEAT else COLOR_GRATE_SLAM
	local shakeOffsets: { Vector3 } = {
		Vector3.new(0.22, 0.04, 0.14),
		Vector3.new(-0.20, -0.02, -0.16),
		Vector3.new(0.16, 0.03, -0.12),
		Vector3.new(-0.12, 0, 0.10),
		Vector3.new(0.06, 0, -0.05),
	}
	local stepDuration = if isDefeat then 0.075 else 0.06

	for gratePart, entry in grateEntries do
		if gratePart.Parent == nil then
			continue
		end

		resetGrateVisuals(entry)
		local myToken = entry.effectToken
		local saved = entry.saved

		task.spawn(function()
			gratePart.Material = Enum.Material.Neon
			gratePart.Color = flashColor

			for _, offset in shakeOffsets do
				if entry.effectToken ~= myToken or gratePart.Parent == nil then
					return
				end
				gratePart.CFrame = saved.cframe + offset
				task.wait(stepDuration)
			end

			if entry.effectToken ~= myToken or gratePart.Parent == nil then
				return
			end

			gratePart.CFrame = saved.cframe
			local restoreTween = TweenService:Create(
				gratePart,
				TweenInfo.new(
					if isDefeat then 0.45 else 0.30,
					Enum.EasingStyle.Quad,
					Enum.EasingDirection.Out
				),
				{
					Color = saved.color,
				}
			)
			table.insert(entry.activeTweens, restoreTween)
			restoreTween.Completed:Connect(function()
				if entry.effectToken == myToken and gratePart.Parent ~= nil then
					gratePart.Material = saved.material
					gratePart.CFrame = saved.cframe
					gratePart.Size = saved.size
				end
			end)
			restoreTween:Play()
		end)
	end
end

local function syncExitGateStage(hits: number)
	local required = RatBossService.GetHitsRequired()
	local clamped = math.clamp(math.floor(hits), 0, required)
	if lastAppliedGateStage ~= clamped then
		lastAppliedGateStage = clamped
		RatBossService.SetRatExitGateStage(clamped)
	end
end

local function ensureDefeatCompletion(actorUserId: number?)
	setAllPromptsEnabled(false)
	RunStateService.UnlockGate(ChapterConfig.Gates.RatExitGate, actorUserId)
	RunStateService.SetObjective("ReachSewerExit")
	syncExitGateStage(RatBossService.GetHitsRequired())

	if defeatAnnounced then
		return
	end
	defeatAnnounced = true

	local defeatCue: Types.CuePayload = {
		id = "GrateOpen",
		speaker = Strings.Characters.System,
		title = "EXIT UNLOCKED!",
		message = Strings.Narrative.RatDefeated,
		icon = "square",
		shape = "square",
		colorHex = "#34D399",
		duration = 3.2,
	}
	RunStateService.SendNarrativeCue(defeatCue)
end

local function resetMechanicState(resetGateStage: boolean)
	cooldownUntil = -math.huge
	squeakInFlight = false
	handlingSqueak = false
	defeatAnnounced = false
	lastAppliedGateStage = 0

	cleanupAllVfx()

	for _, entry in stationEntries do
		resetStationVisuals(entry)
	end
	for _, entry in grateEntries do
		resetGrateVisuals(entry)
	end

	setAllPromptsEnabled(true)

	if resetGateStage then
		RatBossService.SetRatExitGateStage(0)
	end
end

local function handlePlushieTriggered(entry: StationEntry, player: Player)
	if not canPlayerInteract(player) then
		return
	end

	local now = os.clock()
	if squeakInFlight or now < cooldownUntil then
		return
	end

	squeakInFlight = true
	cooldownUntil = now + ChapterConfig.PlushieCooldownSeconds
	handlingSqueak = true

	local didLure = false
	local reason = "Inactive"

	local ok, err = pcall(function()
		didLure, reason = RatBossService.TryLureToLooseGrate(player)
	end)

	handlingSqueak = false
	squeakInFlight = false

	if not ok then
		warn(`[PlushieGrateMechanic] TryLureToLooseGrate failed: {tostring(err)}`)
		return
	end

	local hits = RatBossService.GetHits()
	local required = RatBossService.GetHitsRequired()
	local isDefeat = didLure and hits >= required

	playPlushieBounce(entry, didLure)
	playSqueakSoundRingVfx(entry, didLure, isDefeat)
	OnPlushieSqueak:Fire(player.UserId, didLure, reason)

	if didLure then
		local squeakCue: Types.CuePayload = {
			id = "PlushieSqueak",
			speaker = Strings.Characters.System,
			title = Strings.Prompts.PlushieStation.objectText,
			message = `Squeak! Rat lured onto the loose grate! ({hits}/{required})`,
			icon = "plushie",
			shape = "star",
			colorHex = "#F472B6",
			duration = 1.4,
		}
		RunStateService.SendNarrativeCue(squeakCue)

		flashAndShakeLooseGrates(isDefeat)
		syncExitGateStage(hits)

		if isDefeat then
			ensureDefeatCompletion(player.UserId)
		end
	elseif reason == "NotRecovering" then
		local hintCue: Types.CuePayload = {
			id = "Hint",
			speaker = Strings.Characters.System,
			title = Strings.Prompts.PlushieStation.objectText,
			message = Strings.Hints.WaitForRatTired,
			icon = "warning",
			shape = "triangle",
			colorHex = "#FBBF24",
			duration = 1.8,
		}
		RunStateService.SendNarrativeCue(hintCue, player)
	elseif reason == "Defeated" then
		setAllPromptsEnabled(false)
	end
end

local function bindPlushieStation(instance: Instance)
	if stationEntries[instance] ~= nil then
		return
	end
	if not matchesChapter1(instance) then
		return
	end

	local host = getPromptHost(instance)
	if host == nil then
		return
	end

	local prompt = ensurePrompt(host)
	local entry: StationEntry = {
		instance = instance,
		promptHost = host,
		prompt = prompt,
		promptConnection = nil :: any,
		stationPart = if instance:IsA("BasePart") then snapshotPart(instance) else nil,
		plushieParts = {},
		plushiePartSet = {},
		plushieBaseY = host.Position.Y + host.Size.Y * 0.5,
		lights = {},
		bounceToken = 0,
		activeTweens = {},
	}
	collectPlushieVisuals(entry)

	entry.promptConnection = prompt.Triggered:Connect(function(player: Player)
		handlePlushieTriggered(entry, player)
	end)

	stationEntries[instance] = entry

	if
		RatBossService.GetState() == "Defeated"
		or RatBossService.GetHits() >= RatBossService.GetHitsRequired()
	then
		prompt.Enabled = false
	end
end

local function unbindPlushieStation(instance: Instance)
	local entry = stationEntries[instance]
	if entry == nil then
		return
	end
	resetStationVisuals(entry)
	if entry.promptConnection ~= nil then
		entry.promptConnection:Disconnect()
	end
	stationEntries[instance] = nil
end

local function bindLooseGrate(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	if grateEntries[instance] ~= nil then
		return
	end
	if not matchesChapter1(instance) then
		return
	end

	grateEntries[instance] = {
		part = instance,
		saved = snapshotPart(instance),
		effectToken = 0,
		activeTweens = {},
	}
end

local function unbindLooseGrate(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local entry = grateEntries[instance]
	if entry == nil then
		return
	end
	resetGrateVisuals(entry)
	grateEntries[instance] = nil
end

function PlushieGrateMechanic.Init()
	if initialized then
		return
	end
	initialized = true
end

function PlushieGrateMechanic.Start()
	if not initialized then
		PlushieGrateMechanic.Init()
	end
	if started then
		return
	end
	started = true

	for _, inst in CollectionService:GetTagged(Tags.Names.LooseGrate) do
		bindLooseGrate(inst)
	end
	for _, inst in CollectionService:GetTagged(Tags.Names.PlushieStation) do
		bindPlushieStation(inst)
	end

	CollectionService:GetInstanceAddedSignal(Tags.Names.LooseGrate):Connect(bindLooseGrate)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.LooseGrate):Connect(unbindLooseGrate)
	CollectionService:GetInstanceAddedSignal(Tags.Names.PlushieStation):Connect(bindPlushieStation)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.PlushieStation)
		:Connect(unbindPlushieStation)

	RatBossService.OnBossDamaged:Connect(
		function(hits: number, hitsRequired: number, actorUserId: number?)
			-- RatBossService updates the gate stage right before firing OnBossDamaged.
			lastAppliedGateStage = math.clamp(math.floor(hits), 0, hitsRequired)
			if handlingSqueak then
				return
			end
			local isDefeat = hits >= hitsRequired
			flashAndShakeLooseGrates(isDefeat)
			if isDefeat then
				ensureDefeatCompletion(actorUserId)
			end
		end
	)

	RatBossService.OnBossDefeated:Connect(function(actorUserId: number?)
		ensureDefeatCompletion(actorUserId)
	end)

	RatBossService.OnArenaWipe:Connect(function()
		resetMechanicState(true)
	end)

	RunStateService.OnRunReset:Connect(function(_runId: number, _chapterId: Types.ChapterId)
		resetMechanicState(true)
	end)
end

return PlushieGrateMechanic
