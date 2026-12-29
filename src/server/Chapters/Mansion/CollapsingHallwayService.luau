--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

local MansionTheftService = require(script.Parent:WaitForChild("MansionTheftService"))

type AnchorEntry = {
	instance: BasePart,
	wave: number,
	order: number,
	position: Vector3,
	floorY: number,
	footprintWidth: number,
	footprintLength: number,
}

type ActiveDrop = {
	model: Model,
	anchor: BasePart,
	tweens: { Tween },
}

local CHAPTER_ID = ChapterConfig.Chapters.Mansion
local MANSION_FOLDER_NAME = "MansionPrototype"
local RUNTIME_DEBRIS_FOLDER_NAME = "RuntimeCollapseDebris"

local BROADCAST_INTERVAL_SECONDS = 0.1
local FALL_DURATION_SECONDS = 0.22
local FALL_START_HEIGHT = 16.5
local CHUNK_HEIGHT = 3.2
local SETTLED_RUBBLE_HEIGHT = 1.15
local SETTLED_HOLD_SECONDS = 1.35
local SETTLED_FADE_SECONDS = 0.45
local IMPACT_RING_SECONDS = 0.35
local HIT_PLAYER_MARGIN = 0.8
local HIT_DEBOUNCE_SECONDS = 1.0
local HIT_VERTICAL_BELOW = 2.0
local HIT_VERTICAL_ABOVE = 4.5

local COLOR_TELEGRAPH_A = Color3.fromRGB(255, 59, 48)
local COLOR_TELEGRAPH_B = Color3.fromRGB(254, 240, 138)
local COLOR_TELEGRAPH_BG = Color3.fromRGB(26, 12, 12)
local COLOR_CONCRETE = Color3.fromRGB(128, 118, 108)
local COLOR_CONCRETE_DARK = Color3.fromRGB(82, 76, 70)
local COLOR_CONCRETE_DUST = Color3.fromRGB(220, 208, 192)

local CollapsingHallwayService = {
	Priority = 35,
}

local initialized = false
local started = false

local countdownActive = false
local timeoutResetInProgress = false
local totalSeconds = ChapterConfig.MansionCountdownSeconds
local remainingSeconds = ChapterConfig.MansionCountdownSeconds
local broadcastAccumulator = 0
local waveAccumulator = 0
local nextWaveCursor = 1
local waveToken = 0
local timeoutToken = 0
local dropIdCounter = 0

local anchors: { AnchorEntry } = {}
local anchorSet: { [Instance]: boolean } = {}
local sortedWaves: { number } = {}
local anchorsByWave: { [number]: { AnchorEntry } } = {}
local activeZones: { [BasePart]: boolean } = {}
local activeDrops: { [Model]: ActiveDrop } = {}
local lastHitTimeByUserId: { [number]: number } = {}

local runtimeDebrisFolder: Folder? = nil
local cachedMansionBuilder: { [string]: any }? = nil

local heartbeatConnection: RBXScriptConnection? = nil
local theftConnection: MansionTheftService.Connection? = nil
local runResetConnection: RunStateService.Connection? = nil
local zoneAddedConnection: RBXScriptConnection? = nil
local zoneRemovedConnection: RBXScriptConnection? = nil
local playerRemovingConnection: RBXScriptConnection? = nil

local function matchesMansionChapter(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_ID
end

local function broadcastTimer(active: boolean, remaining: number, total: number)
	local payload: Types.MansionTimerPayload = {
		active = active,
		remaining = math.max(0, remaining),
		total = math.max(0, total),
	}
	Remotes.GetEvent(Remotes.Names.MansionTimerChanged):FireAllClients(payload)
end

local function tryGetMansionBuilder(): { [string]: any }?
	if cachedMansionBuilder ~= nil then
		return cachedMansionBuilder
	end
	local buildersFolder = ServerStorage:FindFirstChild("GrayboxBuilders")
	if buildersFolder == nil then
		return nil
	end
	local builderScript = buildersFolder:FindFirstChild("MansionBuilder")
	if builderScript == nil or not builderScript:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(require, builderScript)
	if ok and type(result) == "table" then
		cachedMansionBuilder = result
		return result
	end
	warn(`[CollapsingHallwayService] Failed to require MansionBuilder: {tostring(result)}`)
	return nil
end

local function getMansionFolder(): Folder?
	local existing = Workspace:FindFirstChild(MANSION_FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		return existing
	end
	return nil
end

local function getOrCreateRuntimeDebrisFolder(): Folder
	if runtimeDebrisFolder ~= nil and runtimeDebrisFolder.Parent ~= nil then
		return runtimeDebrisFolder
	end

	local parent: Instance = getMansionFolder() or Workspace
	local existing = parent:FindFirstChild(RUNTIME_DEBRIS_FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		existing:SetAttribute("IsRuntimeDebris", true)
		runtimeDebrisFolder = existing
		return existing
	end

	local folder = Instance.new("Folder")
	folder.Name = RUNTIME_DEBRIS_FOLDER_NAME
	folder:SetAttribute("IsRuntimeDebris", true)
	folder.Parent = parent
	runtimeDebrisFolder = folder
	return folder
end

local function cancelDropTweens(drop: ActiveDrop)
	for _, tween in drop.tweens do
		pcall(function()
			tween:Cancel()
		end)
	end
	table.clear(drop.tweens)
end

local function trackTween(drop: ActiveDrop, tween: Tween)
	table.insert(drop.tweens, tween)
end

local function clearRuntimeDebris()
	for model, drop in activeDrops do
		cancelDropTweens(drop)
		if model.Parent ~= nil then
			model:Destroy()
		end
	end
	table.clear(activeDrops)
	table.clear(activeZones)

	if runtimeDebrisFolder ~= nil and runtimeDebrisFolder.Parent ~= nil then
		runtimeDebrisFolder:Destroy()
	end
	runtimeDebrisFolder = nil

	local mansionFolder = getMansionFolder()
	if mansionFolder ~= nil then
		local stray = mansionFolder:FindFirstChild(RUNTIME_DEBRIS_FOLDER_NAME)
		if stray ~= nil then
			stray:Destroy()
		end
	end
end

local function registerAnchor(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	if anchorSet[instance] then
		return
	end
	if not matchesMansionChapter(instance) then
		return
	end

	local waveAttr = instance:GetAttribute(Tags.Attributes.Wave)
	local orderAttr = instance:GetAttribute(Tags.Attributes.Order)
	local wave = if type(waveAttr) == "number" then math.floor(waveAttr) else 1
	local order = if type(orderAttr) == "number" then math.floor(orderAttr) else 0

	-- Clamp footprint slightly inside the anchor so clearable side paths always remain
	-- open in the 18-stud hallway for both desktop and mobile touch players.
	local footprintWidth = math.clamp(instance.Size.X * 0.72, 4.8, 7.6)
	local footprintLength = math.clamp(instance.Size.Z * 0.76, 5.2, 8.0)
	local bottomY = instance.Position.Y - instance.Size.Y * 0.5
	local floorY = math.max(0.11, bottomY + 0.11)

	local entry: AnchorEntry = {
		instance = instance,
		wave = wave,
		order = order,
		position = instance.Position,
		floorY = floorY,
		footprintWidth = footprintWidth,
		footprintLength = footprintLength,
	}

	anchorSet[instance] = true
	table.insert(anchors, entry)
end

local function rebuildWaveBuckets()
	table.sort(anchors, function(a: AnchorEntry, b: AnchorEntry): boolean
		if a.wave ~= b.wave then
			return a.wave < b.wave
		end
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.instance.Name < b.instance.Name
	end)

	table.clear(sortedWaves)
	table.clear(anchorsByWave)

	for _, entry in anchors do
		local bucket = anchorsByWave[entry.wave]
		if bucket == nil then
			bucket = {}
			anchorsByWave[entry.wave] = bucket
			table.insert(sortedWaves, entry.wave)
		end
		table.insert(bucket, entry)
	end

	table.sort(sortedWaves)
	if #sortedWaves > 0 and nextWaveCursor > #sortedWaves then
		nextWaveCursor = 1
	end
end

local function refreshAllAnchors()
	table.clear(anchors)
	table.clear(anchorSet)
	for _, instance in CollectionService:GetTagged(Tags.Names.CollapseZone) do
		registerAnchor(instance)
	end
	rebuildWaveBuckets()
end

local function unregisterAnchor(instance: Instance)
	if not anchorSet[instance] then
		return
	end
	anchorSet[instance] = nil
	for i = #anchors, 1, -1 do
		if anchors[i].instance == instance then
			table.remove(anchors, i)
		end
	end
	if instance:IsA("BasePart") then
		activeZones[instance] = nil
	end
	rebuildWaveBuckets()
end

local function getCurrentWaveInterval(): number
	local baseInterval = ChapterConfig.MansionDebrisWaveIntervalSeconds
	if remainingSeconds <= 10 then
		return math.max(1.05, baseInterval * 0.72)
	elseif remainingSeconds <= 20 then
		return math.max(1.25, baseInterval * 0.85)
	end
	return baseInterval
end

local function createDecorPart(
	parent: Instance,
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

type TelegraphVisual = {
	pad: Part,
	outerStroke: UIStroke,
	innerRing: Frame,
	innerStroke: UIStroke,
	glyphLabel: TextLabel,
	crossA: Frame,
	crossB: Frame,
	rimPart: Part,
}

local function buildTelegraphVisual(parent: Instance, anchor: AnchorEntry): TelegraphVisual
	local centerPos = Vector3.new(anchor.position.X, anchor.floorY, anchor.position.Z)
	local padSize = Vector3.new(anchor.footprintWidth, 0.08, anchor.footprintLength)

	local pad = createDecorPart(
		parent,
		"TelegraphPad",
		padSize,
		CFrame.new(centerPos),
		COLOR_TELEGRAPH_BG,
		Enum.Material.SmoothPlastic,
		0.35
	)

	-- High-contrast thin rim border slightly wider than the pad for side-angle visibility.
	local rimPart = createDecorPart(
		parent,
		"TelegraphRim",
		Vector3.new(anchor.footprintWidth + 0.45, 0.06, anchor.footprintLength + 0.45),
		CFrame.new(centerPos - Vector3.new(0, 0.02, 0)),
		COLOR_TELEGRAPH_A,
		Enum.Material.Neon,
		0.15
	)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "TelegraphMarkerGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.AlwaysOnTop = false
	gui.MaxDistance = 120
	gui.Parent = pad

	local root = Instance.new("Frame")
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = COLOR_TELEGRAPH_BG
	root.BackgroundTransparency = 0.25
	root.BorderSizePixel = 0
	root.Parent = gui

	local outerRing = Instance.new("Frame")
	outerRing.Name = "OuterRing"
	outerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	outerRing.Position = UDim2.fromScale(0.5, 0.5)
	outerRing.Size = UDim2.fromScale(0.92, 0.92)
	outerRing.BackgroundTransparency = 1
	outerRing.BorderSizePixel = 0
	outerRing.Parent = root

	local outerCorner = Instance.new("UICorner")
	outerCorner.CornerRadius = UDim.new(0.5, 0)
	outerCorner.Parent = outerRing

	local outerStroke = Instance.new("UIStroke")
	outerStroke.Color = COLOR_TELEGRAPH_A
	outerStroke.Thickness = 12
	outerStroke.Transparency = 0.05
	outerStroke.Parent = outerRing

	-- Shrinking inner concentric ring showing exact moment of impact.
	local innerRing = Instance.new("Frame")
	innerRing.Name = "InnerRing"
	innerRing.AnchorPoint = Vector2.new(0.5, 0.5)
	innerRing.Position = UDim2.fromScale(0.5, 0.5)
	innerRing.Size = UDim2.fromScale(0.88, 0.88)
	innerRing.BackgroundColor3 = COLOR_TELEGRAPH_A
	innerRing.BackgroundTransparency = 0.72
	innerRing.BorderSizePixel = 0
	innerRing.Parent = root

	local innerCorner = Instance.new("UICorner")
	innerCorner.CornerRadius = UDim.new(0.5, 0)
	innerCorner.Parent = innerRing

	local innerStroke = Instance.new("UIStroke")
	innerStroke.Color = COLOR_TELEGRAPH_B
	innerStroke.Thickness = 8
	innerStroke.Transparency = 0.1
	innerStroke.Parent = innerRing

	-- Bold X-cross for unmistakable grayscale/colorblind readability.
	local crossA = Instance.new("Frame")
	crossA.Name = "CrossA"
	crossA.AnchorPoint = Vector2.new(0.5, 0.5)
	crossA.Position = UDim2.fromScale(0.5, 0.5)
	crossA.Size = UDim2.fromScale(0.68, 0.11)
	crossA.Rotation = 45
	crossA.BackgroundColor3 = COLOR_TELEGRAPH_B
	crossA.BorderSizePixel = 0
	crossA.Parent = root

	local crossB = Instance.new("Frame")
	crossB.Name = "CrossB"
	crossB.AnchorPoint = Vector2.new(0.5, 0.5)
	crossB.Position = UDim2.fromScale(0.5, 0.5)
	crossB.Size = UDim2.fromScale(0.68, 0.11)
	crossB.Rotation = -45
	crossB.BackgroundColor3 = COLOR_TELEGRAPH_B
	crossB.BorderSizePixel = 0
	crossB.Parent = root

	-- Bold downward triangle glyph in center.
	local glyphLabel = Instance.new("TextLabel")
	glyphLabel.Name = "WarningGlyph"
	glyphLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	glyphLabel.Position = UDim2.fromScale(0.5, 0.5)
	glyphLabel.Size = UDim2.fromScale(0.52, 0.52)
	glyphLabel.BackgroundTransparency = 1
	glyphLabel.Text = "▼"
	glyphLabel.TextColor3 = COLOR_TELEGRAPH_B
	glyphLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	glyphLabel.TextStrokeTransparency = 0.1
	glyphLabel.Font = Enum.Font.GothamBlack
	glyphLabel.TextScaled = true
	glyphLabel.Parent = root

	return {
		pad = pad,
		outerStroke = outerStroke,
		innerRing = innerRing,
		innerStroke = innerStroke,
		glyphLabel = glyphLabel,
		crossA = crossA,
		crossB = crossB,
		rimPart = rimPart,
	}
end

local function spawnImpactDustRing(drop: ActiveDrop, anchor: AnchorEntry)
	local ring = createDecorPart(
		drop.model,
		"ImpactDustRing",
		Vector3.new(anchor.footprintWidth * 0.9, 0.18, anchor.footprintLength * 0.9),
		CFrame.new(anchor.position.X, anchor.floorY + 0.08, anchor.position.Z),
		COLOR_CONCRETE_DUST,
		Enum.Material.Neon,
		0.25
	)

	local expandInfo =
		TweenInfo.new(IMPACT_RING_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local tween = TweenService:Create(ring, expandInfo, {
		Size = Vector3.new(anchor.footprintWidth * 1.45, 0.08, anchor.footprintLength * 1.45),
		Transparency = 1,
	})
	trackTween(drop, tween)
	tween:Play()
end

local function checkImpactHits(anchor: AnchorEntry)
	local now = os.clock()
	local halfW = anchor.footprintWidth * 0.5 + HIT_PLAYER_MARGIN
	local halfL = anchor.footprintLength * 0.5 + HIT_PLAYER_MARGIN
	local minY = anchor.floorY - HIT_VERTICAL_BELOW
	local maxY = anchor.floorY + CHUNK_HEIGHT + HIT_VERTICAL_ABOVE

	for _, player in RunStateService.GetActivePlayers() do
		if RunStateService.IsSpectator(player.UserId) then
			continue
		end

		local lastHit = lastHitTimeByUserId[player.UserId]
		if lastHit ~= nil and (now - lastHit) < HIT_DEBOUNCE_SECONDS then
			continue
		end

		local character = player.Character
		if character == nil then
			continue
		end

		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil and humanoid.Health <= 0 then
			continue
		end

		local root = character:FindFirstChild("HumanoidRootPart")
		local rootPart: BasePart? = if root ~= nil and root:IsA("BasePart")
			then root
			else character.PrimaryPart
		if rootPart == nil then
			continue
		end

		local pos = rootPart.Position
		if
			math.abs(pos.X - anchor.position.X) <= halfW
			and math.abs(pos.Z - anchor.position.Z) <= halfL
			and pos.Y >= minY
			and pos.Y <= maxY
		then
			lastHitTimeByUserId[player.UserId] = now
			RunStateService.RespawnPlayerAtCheckpoint(player, "MansionDebris")
		end
	end
end

local function cleanupDrop(drop: ActiveDrop)
	cancelDropTweens(drop)
	activeDrops[drop.model] = nil
	activeZones[drop.anchor] = nil
	if drop.model.Parent ~= nil then
		drop.model:Destroy()
	end
end

local function spawnDebrisDrop(anchor: AnchorEntry, myToken: number)
	if not countdownActive or waveToken ~= myToken then
		return
	end
	if anchor.instance.Parent == nil or activeZones[anchor.instance] then
		return
	end

	activeZones[anchor.instance] = true
	dropIdCounter += 1

	local folder = getOrCreateRuntimeDebrisFolder()
	local model = Instance.new("Model")
	model.Name = `DebrisDrop_{dropIdCounter}`
	model.Parent = folder

	local drop: ActiveDrop = {
		model = model,
		anchor = anchor.instance,
		tweens = {},
	}
	activeDrops[model] = drop

	task.spawn(function()
		local telegraphSeconds = math.max(0.4, ChapterConfig.MansionDebrisTelegraphSeconds)
		local fallDuration = math.min(FALL_DURATION_SECONDS, telegraphSeconds * 0.45)
		local warnWait = math.max(0.1, telegraphSeconds - fallDuration)

		local telegraph = buildTelegraphVisual(model, anchor)

		-- Animate inner concentric ring shrinking toward the center over the full telegraph window.
		local shrinkTween = TweenService:Create(
			telegraph.innerRing,
			TweenInfo.new(telegraphSeconds, Enum.EasingStyle.Linear, Enum.EasingDirection.Out),
			{
				Size = UDim2.fromScale(0.12, 0.12),
				BackgroundTransparency = 0.25,
			}
		)
		trackTween(drop, shrinkTween)
		shrinkTween:Play()

		local elapsed = 0
		local flashToggle = false
		local flashTimer = 0

		local function stepFlash(dt: number, totalDuration: number)
			elapsed += dt
			local progress = math.clamp(elapsed / totalDuration, 0, 1)
			local pulsePeriod = if progress > 0.65 then 0.08 else 0.16
			flashTimer += dt
			if flashTimer >= pulsePeriod then
				flashTimer -= pulsePeriod
				flashToggle = not flashToggle
				local primary = if flashToggle then COLOR_TELEGRAPH_B else COLOR_TELEGRAPH_A
				local secondary = if flashToggle then COLOR_TELEGRAPH_A else COLOR_TELEGRAPH_B
				if telegraph.rimPart.Parent ~= nil then
					telegraph.rimPart.Color = primary
				end
				if telegraph.outerStroke.Parent ~= nil then
					telegraph.outerStroke.Color = primary
				end
				if telegraph.innerStroke.Parent ~= nil then
					telegraph.innerStroke.Color = secondary
				end
				if telegraph.glyphLabel.Parent ~= nil then
					telegraph.glyphLabel.TextColor3 = primary
				end
				if telegraph.crossA.Parent ~= nil then
					telegraph.crossA.BackgroundColor3 = secondary
				end
				if telegraph.crossB.Parent ~= nil then
					telegraph.crossB.BackgroundColor3 = secondary
				end
			end
		end

		-- Phase 1: Pure ground warning telegraph.
		while elapsed < warnWait do
			if not countdownActive or waveToken ~= myToken or model.Parent == nil then
				cleanupDrop(drop)
				return
			end
			local dt = task.wait(0.05)
			stepFlash(dt, telegraphSeconds)
		end

		if not countdownActive or waveToken ~= myToken or model.Parent == nil then
			cleanupDrop(drop)
			return
		end

		-- Phase 2: Spawn chunky graybox ceiling block overhead and drop it rapidly.
		local chunkSize =
			Vector3.new(anchor.footprintWidth * 0.94, CHUNK_HEIGHT, anchor.footprintLength * 0.94)
		local yawJitter = math.rad((dropIdCounter * 17) % 14 - 7)
		local startCFrame = CFrame.new(
			anchor.position.X,
			anchor.floorY + FALL_START_HEIGHT,
			anchor.position.Z
		) * CFrame.Angles(0, yawJitter, 0)
		local impactCFrame = CFrame.new(
			anchor.position.X,
			anchor.floorY + CHUNK_HEIGHT * 0.5,
			anchor.position.Z
		) * CFrame.Angles(0, yawJitter, 0)

		local chunk = createDecorPart(
			model,
			"FallingChunk",
			chunkSize,
			startCFrame,
			COLOR_CONCRETE,
			Enum.Material.Concrete,
			0
		)
		chunk.CastShadow = true

		local fallTween = TweenService:Create(
			chunk,
			TweenInfo.new(fallDuration, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ CFrame = impactCFrame }
		)
		trackTween(drop, fallTween)
		fallTween:Play()

		local fallElapsed = 0
		while fallElapsed < fallDuration do
			if not countdownActive or waveToken ~= myToken or model.Parent == nil then
				cleanupDrop(drop)
				return
			end
			local dt = task.wait(0.04)
			fallElapsed += dt
			stepFlash(dt, telegraphSeconds)
		end

		if not countdownActive or waveToken ~= myToken or model.Parent == nil then
			cleanupDrop(drop)
			return
		end

		-- Phase 3: Impact — remove telegraph, show dust ring, check hits.
		if telegraph.pad.Parent ~= nil then
			telegraph.pad:Destroy()
		end
		if telegraph.rimPart.Parent ~= nil then
			telegraph.rimPart:Destroy()
		end

		activeZones[anchor.instance] = nil
		spawnImpactDustRing(drop, anchor)

		if
			RunStateService.GetChapterId() == CHAPTER_ID
			and RunStateService.GetPhase() == "Active"
		then
			checkImpactHits(anchor)
		end

		-- Phase 4: Settle as low non-blocking rubble so players never get trapped, then fade out.
		if chunk.Parent ~= nil then
			local rubbleSize = Vector3.new(
				anchor.footprintWidth * 0.86,
				SETTLED_RUBBLE_HEIGHT,
				anchor.footprintLength * 0.86
			)
			local rubbleCFrame = CFrame.new(
				anchor.position.X,
				anchor.floorY + SETTLED_RUBBLE_HEIGHT * 0.5 - 0.1,
				anchor.position.Z
			) * CFrame.Angles(math.rad(3), yawJitter, math.rad(-2))

			chunk.Color = COLOR_CONCRETE_DARK
			chunk.Size = rubbleSize
			chunk.CFrame = rubbleCFrame
			chunk.CanCollide = false
		end

		local settleDeadline = os.clock() + SETTLED_HOLD_SECONDS
		while os.clock() < settleDeadline do
			if not countdownActive or waveToken ~= myToken or model.Parent == nil then
				cleanupDrop(drop)
				return
			end
			task.wait(0.1)
		end

		if not countdownActive or waveToken ~= myToken or model.Parent == nil then
			cleanupDrop(drop)
			return
		end

		if chunk.Parent ~= nil then
			local fadeTween = TweenService:Create(
				chunk,
				TweenInfo.new(SETTLED_FADE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
				{ Transparency = 1 }
			)
			trackTween(drop, fadeTween)
			fadeTween:Play()
			task.wait(SETTLED_FADE_SECONDS)
		end

		cleanupDrop(drop)
	end)
end

local function spawnNextWave()
	if #sortedWaves == 0 then
		return
	end

	local waveNumber = sortedWaves[nextWaveCursor]
	nextWaveCursor = (nextWaveCursor % #sortedWaves) + 1

	local bucket = anchorsByWave[waveNumber]
	if bucket == nil then
		return
	end

	local myToken = waveToken
	for _, anchor in bucket do
		spawnDebrisDrop(anchor, myToken)
	end
end

local function stopCountdownInternal(broadcast: boolean, clearDebris: boolean)
	countdownActive = false
	waveToken += 1
	timeoutToken += 1
	timeoutResetInProgress = false
	broadcastAccumulator = 0
	waveAccumulator = 0

	if clearDebris then
		clearRuntimeDebris()
	end

	if broadcast then
		broadcastTimer(false, remainingSeconds, totalSeconds)
	end
end

local function handleTimeout()
	if timeoutResetInProgress then
		return
	end

	countdownActive = false
	waveToken += 1
	timeoutResetInProgress = true
	timeoutToken += 1
	local myTimeoutToken = timeoutToken
	remainingSeconds = 0

	-- Stop active waves and falling chunks cleanly before showing timeout feedback.
	clearRuntimeDebris()
	broadcastTimer(false, 0, totalSeconds)

	-- Fire MansionTimeout for all active participants in Mansion.
	if RunStateService.GetChapterId() == CHAPTER_ID and RunStateService.GetPhase() == "Active" then
		for _, player in RunStateService.GetActivePlayers() do
			if not RunStateService.IsSpectator(player.UserId) then
				RunStateService.RespawnPlayerAtCheckpoint(player, "MansionTimeout")
			end
		end
	end

	local freezeWait = math.max(0.1, ChapterConfig.RespawnFreezeSeconds)
	task.delay(freezeWait, function()
		if timeoutToken ~= myTimeoutToken then
			return
		end
		timeoutResetInProgress = false
		if RunStateService.GetChapterId() ~= CHAPTER_ID then
			return
		end
		CollapsingHallwayService.ResetHallway()
		RunStateService.RestartRun(CHAPTER_ID)
	end)
end

local function onHeartbeat(dt: number)
	if not countdownActive then
		return
	end

	if RunStateService.GetChapterId() ~= CHAPTER_ID or RunStateService.GetPhase() ~= "Active" then
		stopCountdownInternal(true, true)
		return
	end

	remainingSeconds = math.max(0, remainingSeconds - dt)
	if remainingSeconds <= 0 then
		handleTimeout()
		return
	end

	broadcastAccumulator += dt
	if broadcastAccumulator >= BROADCAST_INTERVAL_SECONDS then
		broadcastAccumulator = 0
		broadcastTimer(true, remainingSeconds, totalSeconds)
	end

	waveAccumulator += dt
	local interval = getCurrentWaveInterval()
	if waveAccumulator >= interval then
		waveAccumulator -= interval
		spawnNextWave()
	end
end

local function startCountdown()
	if countdownActive or timeoutResetInProgress then
		return
	end
	if RunStateService.GetChapterId() ~= CHAPTER_ID then
		return
	end
	if RunStateService.GetPhase() ~= "Active" then
		return
	end

	if #sortedWaves == 0 then
		refreshAllAnchors()
	end

	waveToken += 1
	timeoutToken += 1
	clearRuntimeDebris()
	table.clear(lastHitTimeByUserId)

	totalSeconds = ChapterConfig.MansionCountdownSeconds
	remainingSeconds = totalSeconds
	broadcastAccumulator = 0
	waveAccumulator = 0
	nextWaveCursor = 1
	countdownActive = true

	broadcastTimer(true, remainingSeconds, totalSeconds)
	spawnNextWave()
end

local function handleRunReset(_runId: number, _chapterId: Types.ChapterId)
	totalSeconds = ChapterConfig.MansionCountdownSeconds
	remainingSeconds = totalSeconds
	nextWaveCursor = 1
	table.clear(lastHitTimeByUserId)
	stopCountdownInternal(true, true)
end

function CollapsingHallwayService.Init()
	if initialized then
		return
	end
	initialized = true
end

function CollapsingHallwayService.Start()
	if not initialized then
		CollapsingHallwayService.Init()
	end
	if started then
		return
	end
	started = true

	refreshAllAnchors()

	if zoneAddedConnection == nil then
		zoneAddedConnection = CollectionService:GetInstanceAddedSignal(Tags.Names.CollapseZone)
			:Connect(function(instance: Instance)
				registerAnchor(instance)
				rebuildWaveBuckets()
			end)
	end
	if zoneRemovedConnection == nil then
		zoneRemovedConnection = CollectionService:GetInstanceRemovedSignal(Tags.Names.CollapseZone)
			:Connect(unregisterAnchor)
	end

	if theftConnection == nil then
		theftConnection = MansionTheftService.OnTheftTriggered:Connect(function(_userId: number)
			startCountdown()
		end)
	end

	if runResetConnection == nil then
		runResetConnection = RunStateService.OnRunReset:Connect(handleRunReset)
	end

	if heartbeatConnection == nil then
		heartbeatConnection = RunService.Heartbeat:Connect(onHeartbeat)
	end

	if playerRemovingConnection == nil then
		playerRemovingConnection = Players.PlayerRemoving:Connect(function(player: Player)
			lastHitTimeByUserId[player.UserId] = nil
		end)
	end
end

function CollapsingHallwayService.StopCountdown()
	stopCountdownInternal(true, true)
end

function CollapsingHallwayService.ResetHallway()
	totalSeconds = ChapterConfig.MansionCountdownSeconds
	remainingSeconds = totalSeconds
	nextWaveCursor = 1
	table.clear(lastHitTimeByUserId)

	stopCountdownInternal(false, true)

	local builder = tryGetMansionBuilder()
	if builder ~= nil and type(builder.ResetHallway) == "function" then
		local ok, err = pcall(builder.ResetHallway)
		if not ok then
			warn(`[CollapsingHallwayService] MansionBuilder.ResetHallway() failed: {tostring(err)}`)
		end
	end

	broadcastTimer(false, totalSeconds, totalSeconds)
end

function CollapsingHallwayService.IsCountdownActive(): boolean
	return countdownActive
end

function CollapsingHallwayService.GetRemainingSeconds(): number
	return remainingSeconds
end

return CollapsingHallwayService
