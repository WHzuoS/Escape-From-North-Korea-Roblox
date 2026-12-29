--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RespawnService = require(Services:WaitForChild("RespawnService"))
local RunStateService = require(Services:WaitForChild("RunStateService"))

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
}

type PartOffset = {
	part: BasePart,
	offset: CFrame,
	kind: string?, -- "pawFL" | "pawFR" | "pawRL" | "pawRR" | "tail1" | "tail2" | "tail3" | "eye" | "earL" | "earR" | "body"
}

type GateDoorLabelRef = {
	stripe: Frame,
	label: TextLabel,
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
				warn(`[RatBossService] Signal listener error: {tostring(err)}`)
			end
		end
	end

	return signal :: Signal<T...>
end

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local ENCOUNTER_ID = "RatBoss"
local BOSS_MODEL_NAME = "GiantRatBoss"
local LANE_MODEL_NAME = "RatChargeLane"
local ROOT_HEIGHT = 2.6
local ARENA_WALL_PADDING = 4.5
local ARENA_ENTRY_MARGIN = 0.75
local ARENA_EXIT_MARGIN = 1.0
local ARENA_ENTRY_GRACE_SECONDS = 2.0
local MIN_LUNGE_DISTANCE = 12.0
local MAX_LUNGE_DISTANCE = 28.0
local TELEGRAPH_TRACK_FRACTION = 0.4
local CAPTURE_DISTANCE = 4.5
local CAPTURE_MAX_VERTICAL_DIFF = 6.0
local CAPTURE_DEBOUNCE_SECONDS = ChapterConfig.RespawnFreezeSeconds
	+ ChapterConfig.RespawnInvulnerabilitySeconds
local GATE_TWEEN_SECONDS = 0.45
local STUN_DASH_SECONDS = 0.32
local DEFEAT_SINK_SECONDS = 0.85
local DEFEAT_SINK_DEPTH = 6.5

local DEFAULT_ARENA_CENTER = Vector3.new(0, 9, -532)
local DEFAULT_ARENA_SIZE = Vector3.new(46, 18, 40)
local DEFAULT_SPAWN_POS = Vector3.new(0, ROOT_HEIGHT, -544)
local DEFAULT_GRATE_POS = Vector3.new(0, ROOT_HEIGHT, -532)

local DIM_LIGHT_COLOR = Color3.fromRGB(45, 50, 55)
local LIT_LIGHT_COLOR = Color3.fromRGB(52, 211, 153)
local DOOR_LOCKED_STRIPE = Color3.fromRGB(220, 82, 70)
local DOOR_OPEN_STRIPE = Color3.fromRGB(52, 211, 153)

local FUR_COLOR = Color3.fromRGB(92, 82, 78)
local BELLY_COLOR = Color3.fromRGB(134, 122, 114)
local SNOUT_COLOR = Color3.fromRGB(112, 98, 92)
local PINK_COLOR = Color3.fromRGB(224, 134, 146)
local PAW_COLOR = Color3.fromRGB(186, 130, 128)
local WHISKER_COLOR = Color3.fromRGB(235, 232, 224)

local EYE_COLORS: { [string]: Color3 } = {
	Idle = Color3.fromRGB(255, 196, 66),
	TelegraphCharge = Color3.fromRGB(255, 52, 52),
	LungeCharge = Color3.fromRGB(255, 240, 240),
	Recovery = Color3.fromRGB(250, 204, 21),
	StunnedOnGrate = Color3.fromRGB(250, 204, 21),
	Defeated = Color3.fromRGB(96, 102, 112),
}

local OnBossDamaged: Signal<number, number, number?> = createSignal()
local OnBossDefeated: Signal<number?> = createSignal()
local OnArenaWipe: Signal<()> = createSignal()

local RatBossService = {
	Priority = 30,

	OnBossDamaged = OnBossDamaged,
	OnBossDefeated = OnBossDefeated,
	OnArenaWipe = OnArenaWipe,
}

local initialized = false
local started = false

local heartbeatConn: RBXScriptConnection? = nil
local runResetConn: RunStateService.Connection? = nil
local playerRemovingConn: RBXScriptConnection? = nil

-- Arena & geometry references
local arenaContainer: Instance? = nil
local arenaBoundsPart: BasePart? = nil
local looseGratePart: BasePart? = nil
local ratExitGatePart: BasePart? = nil
local gateClosedCFrame: CFrame? = nil
local gateClosedTransparency = 0
local gateLabelRefs: { GateDoorLabelRef } = {}
local stageLightParts: { BasePart } = {}
local activeGateTween: Tween? = nil
local gateTweenToken = 0

local arenaCenter = DEFAULT_ARENA_CENTER
local arenaHalfSize = DEFAULT_ARENA_SIZE * 0.5
local floorY = 0
local spawnPos = DEFAULT_SPAWN_POS
local gratePos = DEFAULT_GRATE_POS

-- Boss rig references
local bossModel: Model? = nil
local bossRoot: BasePart? = nil
local partOffsets: { PartOffset } = {}
local eyeParts: { BasePart } = {}
local statusBillboard: BillboardGui? = nil
local statusIconLabel: TextLabel? = nil
local statusTextLabel: TextLabel? = nil
local statusPillStroke: UIStroke? = nil
local statusBadgeFrame: Frame? = nil
local statusPulseScale: UIScale? = nil

-- Charge lane marker references
local laneModel: Model? = nil
local laneFillPart: BasePart? = nil
local laneEdgeLeft: BasePart? = nil
local laneEdgeRight: BasePart? = nil
local laneChevronParts: { { left: BasePart, right: BasePart } } = {}

-- Encounter state machine
local bossState: Types.EncounterState = "Idle"
local bossHits = 0
local hitsRequired = ChapterConfig.RatHitsRequired
local stateTimer = 0
local totalTime = 0

local bossPos = DEFAULT_SPAWN_POS
local bossForward = Vector3.new(0, 0, 1)
local lungeStartPos = DEFAULT_SPAWN_POS
local lungeEndPos = DEFAULT_GRATE_POS
local stunStartPos = DEFAULT_GRATE_POS
local defeatElapsed = 0
local defeatAnimDone = false
local pendingDefeat = false
local pendingDefeatActorUserId: number? = nil
local entryGraceActive = false
local entryGraceRemaining = 0

local activeArenaPlayers: { [number]: boolean } = {}
local lastBroadcastedPlayerIdsKey = ""
local captureDebounceUntil: { [number]: number } = {}

local function flatVector(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatUnit(v: Vector3, fallback: Vector3): Vector3
	local h = flatVector(v)
	local mag = h.Magnitude
	if mag < 1e-4 then
		return fallback
	end
	return h / mag
end

local function clampToArena(pos: Vector3, padding: number): Vector3
	local minX = arenaCenter.X - math.max(1, arenaHalfSize.X - padding)
	local maxX = arenaCenter.X + math.max(1, arenaHalfSize.X - padding)
	local minZ = arenaCenter.Z - math.max(1, arenaHalfSize.Z - padding)
	local maxZ = arenaCenter.Z + math.max(1, arenaHalfSize.Z - padding)
	return Vector3.new(
		math.clamp(pos.X, minX, maxX),
		floorY + ROOT_HEIGHT,
		math.clamp(pos.Z, minZ, maxZ)
	)
end

local function isPositionInArena(pos: Vector3, margin: number): boolean
	local dx = math.abs(pos.X - arenaCenter.X)
	local dz = math.abs(pos.Z - arenaCenter.Z)
	local dy = pos.Y - floorY
	return dx <= (arenaHalfSize.X + margin)
		and dz <= (arenaHalfSize.Z + margin)
		and dy >= -2
		and dy <= (arenaHalfSize.Y * 2 + 2)
end

local function makeRigPart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	shape: Enum.PartType?,
	transparency: number?,
	castShadow: boolean?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Shape = shape or Enum.PartType.Block
	part.Transparency = transparency or 0
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = if castShadow ~= nil then castShadow else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function registerOffset(part: BasePart, offset: CFrame, kind: string?)
	table.insert(partOffsets, {
		part = part,
		offset = offset,
		kind = kind,
	})
end

local function getSortedActivePlayerIds(): { number }
	local ids: { number } = {}
	for userId in activeArenaPlayers do
		table.insert(ids, userId)
	end
	table.sort(ids)
	return ids
end

local function serializeIdsKey(ids: { number }): string
	local parts: { string } = {}
	for _, id in ids do
		table.insert(parts, tostring(id))
	end
	return table.concat(parts, ",")
end

local function syncEncounterSnapshot()
	local ids = getSortedActivePlayerIds()
	lastBroadcastedPlayerIdsKey = serializeIdsKey(ids)

	if bossModel ~= nil then
		bossModel:SetAttribute("BossState", bossState)
		bossModel:SetAttribute("BossHits", bossHits)
		bossModel:SetAttribute("BossHitsRequired", hitsRequired)
	end

	RunStateService.UpdateEncounter({
		encounterId = ENCOUNTER_ID,
		state = bossState,
		hits = bossHits,
		hitsRequired = hitsRequired,
		activePlayerIds = ids,
	})
end

local function refreshLevelReferences(): boolean
	arenaBoundsPart = nil
	arenaContainer = nil
	looseGratePart = nil
	ratExitGatePart = nil
	gateClosedCFrame = nil
	gateClosedTransparency = 0
	table.clear(gateLabelRefs)
	table.clear(stageLightParts)

	for _, inst in CollectionService:GetTagged(Tags.Names.RatArena) do
		if inst:IsA("BasePart") then
			local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
			if chapterAttr == nil or chapterAttr == CHAPTER_NAME then
				arenaBoundsPart = inst
				arenaContainer = inst.Parent
				break
			end
		end
	end

	local bounds = arenaBoundsPart
	if bounds == nil then
		return false
	end

	arenaCenter = bounds.Position
	arenaHalfSize = bounds.Size * 0.5
	floorY = bounds.Position.Y - bounds.Size.Y * 0.5

	for _, inst in CollectionService:GetTagged(Tags.Names.LooseGrate) do
		if inst:IsA("BasePart") then
			local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
			if chapterAttr == nil or chapterAttr == CHAPTER_NAME then
				looseGratePart = inst
				break
			end
		end
	end

	if looseGratePart ~= nil then
		gratePos =
			Vector3.new(looseGratePart.Position.X, floorY + ROOT_HEIGHT, looseGratePart.Position.Z)
	else
		gratePos = Vector3.new(arenaCenter.X, floorY + ROOT_HEIGHT, arenaCenter.Z)
	end

	-- Prefer RatSpawnMarker inside arena if present; otherwise place near north/back side.
	local foundSpawnMarker: BasePart? = nil
	if arenaContainer ~= nil then
		local marker = arenaContainer:FindFirstChild("RatSpawnMarker", true)
		if marker ~= nil and marker:IsA("BasePart") then
			foundSpawnMarker = marker
		end
	end
	if foundSpawnMarker ~= nil then
		spawnPos = Vector3.new(
			foundSpawnMarker.Position.X,
			floorY + ROOT_HEIGHT,
			foundSpawnMarker.Position.Z
		)
	else
		spawnPos =
			Vector3.new(arenaCenter.X, floorY + ROOT_HEIGHT, arenaCenter.Z - arenaHalfSize.Z + 8)
	end

	for _, inst in CollectionService:GetTagged(Tags.Names.PartyGate) do
		if
			inst:IsA("BasePart")
			and inst:GetAttribute(Tags.Attributes.Id) == ChapterConfig.Gates.RatExitGate
		then
			local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
			if chapterAttr == nil or chapterAttr == CHAPTER_NAME then
				ratExitGatePart = inst
				local savedCF = inst:GetAttribute("ClosedCFrame")
				gateClosedCFrame = if typeof(savedCF) == "CFrame" then savedCF else inst.CFrame
				local savedTrans = inst:GetAttribute("ClosedTransparency")
				gateClosedTransparency = if type(savedTrans) == "number" then savedTrans else 0
				for _, child in inst:GetChildren() do
					if child:IsA("SurfaceGui") then
						local label = child:FindFirstChildWhichIsA("TextLabel", true)
						local stripe = if label ~= nil
								and label.Parent ~= nil
								and label.Parent:IsA("Frame")
							then label.Parent
							else nil
						if label ~= nil and stripe ~= nil then
							table.insert(gateLabelRefs, {
								stripe = stripe,
								label = label,
							})
						end
					end
				end
				break
			end
		end
	end

	if arenaContainer ~= nil then
		for i = 1, 3 do
			local lightInst = arenaContainer:FindFirstChild(`StageLight{i}`, true)
			if lightInst ~= nil and lightInst:IsA("BasePart") then
				table.insert(stageLightParts, lightInst)
			end
		end
	end

	return true
end

local function cancelGateTween()
	gateTweenToken += 1
	if activeGateTween ~= nil then
		activeGateTween:Cancel()
		activeGateTween = nil
	end
end

local function setGateLabels(isOpen: boolean)
	local text = if isOpen then "EXIT OPEN" else "LOCKED EXIT"
	local color = if isOpen then DOOR_OPEN_STRIPE else DOOR_LOCKED_STRIPE
	for _, ref in gateLabelRefs do
		if ref.label.Parent ~= nil then
			ref.label.Text = text
		end
		if ref.stripe.Parent ~= nil then
			ref.stripe.BackgroundColor3 = color
		end
	end
end

function RatBossService.SetRatExitGateStage(hits: number)
	local clamped = math.clamp(math.floor(hits), 0, hitsRequired)

	for i, lightPart in stageLightParts do
		if lightPart.Parent ~= nil then
			if i <= clamped then
				lightPart.Color = LIT_LIGHT_COLOR
				lightPart.Material = Enum.Material.Neon
			else
				lightPart.Color = DIM_LIGHT_COLOR
				lightPart.Material = Enum.Material.SmoothPlastic
			end
		end
	end

	local gate = ratExitGatePart
	local closedCF = gateClosedCFrame
	if gate == nil or gate.Parent == nil or closedCF == nil then
		return
	end

	cancelGateTween()
	local myToken = gateTweenToken

	local isOpen = clamped >= hitsRequired
	local liftStuds: number
	if clamped <= 0 then
		liftStuds = 0
	elseif isOpen then
		liftStuds = gate.Size.Y * 0.9
	else
		-- Progressively tease the exit cracking open without allowing early slip-through.
		local stepFraction = clamped / math.max(1, hitsRequired)
		liftStuds = gate.Size.Y * 0.42 * stepFraction
	end

	local targetCF = closedCF + Vector3.new(0, liftStuds, 0)
	local targetTransparency = if isOpen then 0.25 else gateClosedTransparency

	setGateLabels(isOpen)

	if clamped <= 0 then
		gate.CFrame = closedCF
		gate.CanCollide = true
		gate.Transparency = gateClosedTransparency
		return
	end

	gate.CanCollide = not isOpen
	local tween = TweenService:Create(
		gate,
		TweenInfo.new(GATE_TWEEN_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{
			CFrame = targetCF,
			Transparency = targetTransparency,
		}
	)
	activeGateTween = tween
	tween.Completed:Connect(function()
		if gateTweenToken == myToken then
			activeGateTween = nil
		end
	end)
	tween:Play()
end

local function buildStatusBillboard(adornee: BasePart): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "StatusBillboard"
	billboard.Adornee = adornee
	billboard.AlwaysOnTop = true
	billboard.Enabled = false
	billboard.Size = UDim2.fromScale(7.5, 3.2)
	billboard.StudsOffset = Vector3.new(0, 4.2, 0)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 140

	local container = Instance.new("Frame")
	container.Name = "Container"
	container.Size = UDim2.fromScale(1, 1)
	container.BackgroundTransparency = 1
	container.Parent = billboard

	local scale = Instance.new("UIScale")
	scale.Name = "PulseScale"
	scale.Scale = 1
	scale.Parent = container

	local badge = Instance.new("Frame")
	badge.Name = "BadgeFrame"
	badge.AnchorPoint = Vector2.new(0.5, 0)
	badge.Position = UDim2.fromScale(0.5, 0.04)
	badge.Size = UDim2.fromScale(0.5, 0.5)
	badge.BackgroundColor3 = Color3.fromRGB(248, 113, 113)
	badge.BorderSizePixel = 0
	badge.Parent = container

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.45, 0)
	badgeCorner.Parent = badge

	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Color = Color3.fromRGB(16, 18, 24)
	badgeStroke.Thickness = 3
	badgeStroke.Parent = badge

	local iconLabel = Instance.new("TextLabel")
	iconLabel.Name = "IconLabel"
	iconLabel.Size = UDim2.fromScale(1, 1)
	iconLabel.BackgroundTransparency = 1
	iconLabel.Text = "▲"
	iconLabel.TextColor3 = Color3.fromRGB(16, 18, 24)
	iconLabel.Font = Enum.Font.GothamBlack
	iconLabel.TextScaled = true
	iconLabel.Parent = badge

	local pill = Instance.new("Frame")
	pill.Name = "StatePill"
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.fromScale(0.5, 0.98)
	pill.Size = UDim2.fromScale(0.96, 0.36)
	pill.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	pill.BackgroundTransparency = 0.08
	pill.BorderSizePixel = 0
	pill.Parent = container

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(0.4, 0)
	pillCorner.Parent = pill

	local pillStroke = Instance.new("UIStroke")
	pillStroke.Name = "PillStroke"
	pillStroke.Color = Color3.fromRGB(248, 113, 113)
	pillStroke.Thickness = 2.5
	pillStroke.Parent = pill

	local textLabel = Instance.new("TextLabel")
	textLabel.Name = "StateText"
	textLabel.Size = UDim2.fromScale(0.94, 0.86)
	textLabel.AnchorPoint = Vector2.new(0.5, 0.5)
	textLabel.Position = UDim2.fromScale(0.5, 0.5)
	textLabel.BackgroundTransparency = 1
	textLabel.Text = "CHARGE!"
	textLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	textLabel.Font = Enum.Font.GothamBlack
	textLabel.TextScaled = true
	textLabel.Parent = pill

	billboard.Parent = adornee

	statusBillboard = billboard
	statusIconLabel = iconLabel
	statusTextLabel = textLabel
	statusPillStroke = pillStroke
	statusBadgeFrame = badge
	statusPulseScale = scale

	return billboard
end

local function clearChargeLane()
	if laneModel ~= nil then
		laneModel:Destroy()
		laneModel = nil
	end
	laneFillPart = nil
	laneEdgeLeft = nil
	laneEdgeRight = nil
	table.clear(laneChevronParts)
end

local function buildChargeLane(parent: Instance)
	clearChargeLane()

	local model = Instance.new("Model")
	model.Name = LANE_MODEL_NAME
	model.Parent = parent
	laneModel = model

	local initCF = CFrame.new(arenaCenter.X, floorY + 0.22, arenaCenter.Z)

	local fill = makeRigPart(
		"LaneFill",
		Vector3.new(6.8, 0.08, 10),
		Color3.fromRGB(248, 72, 72),
		Enum.Material.Neon,
		model,
		Enum.PartType.Block,
		1,
		false
	)
	fill.CFrame = initCF
	model.PrimaryPart = fill
	laneFillPart = fill

	local edgeLeft = makeRigPart(
		"LaneEdgeLeft",
		Vector3.new(0.35, 0.12, 10),
		Color3.fromRGB(255, 245, 245),
		Enum.Material.Neon,
		model,
		Enum.PartType.Block,
		1,
		false
	)
	edgeLeft.CFrame = initCF
	laneEdgeLeft = edgeLeft

	local edgeRight = makeRigPart(
		"LaneEdgeRight",
		Vector3.new(0.35, 0.12, 10),
		Color3.fromRGB(255, 245, 245),
		Enum.Material.Neon,
		model,
		Enum.PartType.Block,
		1,
		false
	)
	edgeRight.CFrame = initCF
	laneEdgeRight = edgeRight

	for i = 1, 3 do
		local leftBar = makeRigPart(
			`LaneChevronL_{i}`,
			Vector3.new(0.5, 0.14, 3.0),
			Color3.fromRGB(255, 255, 255),
			Enum.Material.Neon,
			model,
			Enum.PartType.Block,
			1,
			false
		)
		leftBar.CFrame = initCF
		local rightBar = makeRigPart(
			`LaneChevronR_{i}`,
			Vector3.new(0.5, 0.14, 3.0),
			Color3.fromRGB(255, 255, 255),
			Enum.Material.Neon,
			model,
			Enum.PartType.Block,
			1,
			false
		)
		rightBar.CFrame = initCF
		table.insert(laneChevronParts, {
			left = leftBar,
			right = rightBar,
		})
	end
end

local function setChargeLaneVisible(visible: boolean, isLunging: boolean)
	local fill = laneFillPart
	local edgeL = laneEdgeLeft
	local edgeR = laneEdgeRight
	if fill == nil or edgeL == nil or edgeR == nil then
		return
	end

	if not visible then
		fill.Transparency = 1
		edgeL.Transparency = 1
		edgeR.Transparency = 1
		for _, chev in laneChevronParts do
			chev.left.Transparency = 1
			chev.right.Transparency = 1
		end
		return
	end

	local startFlat = Vector3.new(lungeStartPos.X, floorY + 0.22, lungeStartPos.Z)
	local endFlat = Vector3.new(lungeEndPos.X, floorY + 0.22, lungeEndPos.Z)
	local delta = endFlat - startFlat
	local length = math.max(1, delta.Magnitude)
	local dir = delta / length
	local mid = (startFlat + endFlat) * 0.5
	local laneCF = CFrame.lookAt(mid, mid + dir, Vector3.yAxis)
	local laneWidth = 6.8

	local pulse = 0.5 + 0.5 * math.sin(totalTime * (if isLunging then 24 else 14))

	fill.Size = Vector3.new(laneWidth, 0.08, length)
	fill.CFrame = laneCF
	fill.Color = if isLunging
		then Color3.fromRGB(255, 48, 48)
		else Color3.fromRGB(248, 113, 113):Lerp(Color3.fromRGB(255, 220, 120), pulse * 0.4)
	fill.Transparency = if isLunging then 0.58 else 0.72 - pulse * 0.16

	edgeL.Size = Vector3.new(0.4, 0.12, length)
	edgeL.CFrame = laneCF * CFrame.new(-laneWidth * 0.5, 0.02, 0)
	edgeL.Transparency = if isLunging then 0.12 else 0.16 + (1 - pulse) * 0.2

	edgeR.Size = Vector3.new(0.4, 0.12, length)
	edgeR.CFrame = laneCF * CFrame.new(laneWidth * 0.5, 0.02, 0)
	edgeR.Transparency = if isLunging then 0.12 else 0.16 + (1 - pulse) * 0.2

	local chevCount = #laneChevronParts
	local chevHalf = 1.65
	local chevAngle = math.rad(38)
	for i, chev in laneChevronParts do
		-- March chevrons forward along the lane so direction is unmistakable in grayscale.
		local baseFrac = (i - 0.5) / chevCount
		local marchOffset = ((totalTime * (if isLunging then 1.6 else 0.9) + baseFrac) % 1)
		local zOffset = length * 0.5 - marchOffset * length
		local apex = laneCF * CFrame.new(0, 0.05, zOffset - 1.0)
		local leftWing = apex
			* CFrame.new(-chevHalf * 0.65, 0, 1.05)
			* CFrame.Angles(0, -chevAngle, 0)
		local rightWing = apex
			* CFrame.new(chevHalf * 0.65, 0, 1.05)
			* CFrame.Angles(0, chevAngle, 0)

		chev.left.CFrame = leftWing
		chev.right.CFrame = rightWing
		local alpha = if isLunging then 0.08 else 0.1 + (1 - pulse) * 0.25
		chev.left.Transparency = alpha
		chev.right.Transparency = alpha
	end
end

local function applyBossStateVisuals()
	local eyeColor = EYE_COLORS[bossState] or EYE_COLORS.Idle
	for _, eye in eyeParts do
		if eye.Parent ~= nil then
			eye.Color = eyeColor
			eye.Material = if bossState == "Defeated"
				then Enum.Material.SmoothPlastic
				else Enum.Material.Neon
		end
	end

	if statusBillboard == nil then
		return
	end

	if bossState == "TelegraphCharge" then
		statusBillboard.Enabled = true
		if statusBadgeFrame ~= nil then
			statusBadgeFrame.BackgroundColor3 = Color3.fromRGB(248, 113, 113)
		end
		if statusPillStroke ~= nil then
			statusPillStroke.Color = Color3.fromRGB(248, 113, 113)
		end
		if statusIconLabel ~= nil then
			statusIconLabel.Text = "▲"
		end
		if statusTextLabel ~= nil then
			statusTextLabel.Text = "CHARGE!"
		end
	elseif bossState == "LungeCharge" then
		statusBillboard.Enabled = true
		if statusBadgeFrame ~= nil then
			statusBadgeFrame.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		end
		if statusPillStroke ~= nil then
			statusPillStroke.Color = Color3.fromRGB(239, 68, 68)
		end
		if statusIconLabel ~= nil then
			statusIconLabel.Text = "▲▲"
		end
		if statusTextLabel ~= nil then
			statusTextLabel.Text = "DODGE!"
		end
	elseif bossState == "Recovery" then
		statusBillboard.Enabled = true
		if statusBadgeFrame ~= nil then
			statusBadgeFrame.BackgroundColor3 = Color3.fromRGB(250, 204, 21)
		end
		if statusPillStroke ~= nil then
			statusPillStroke.Color = Color3.fromRGB(250, 204, 21)
		end
		if statusIconLabel ~= nil then
			statusIconLabel.Text = "★ ✦ ★"
		end
		if statusTextLabel ~= nil then
			statusTextLabel.Text = "DIZZY — PLUSHIE!"
		end
	elseif bossState == "StunnedOnGrate" then
		statusBillboard.Enabled = true
		if statusBadgeFrame ~= nil then
			statusBadgeFrame.BackgroundColor3 = Color3.fromRGB(52, 211, 153)
		end
		if statusPillStroke ~= nil then
			statusPillStroke.Color = Color3.fromRGB(52, 211, 153)
		end
		if statusIconLabel ~= nil then
			statusIconLabel.Text = "✦ ★ ✦"
		end
		if statusTextLabel ~= nil then
			statusTextLabel.Text = `STUNNED {bossHits}/{hitsRequired}`
		end
	else
		statusBillboard.Enabled = false
	end
end

local function clearBossModel()
	if bossModel ~= nil then
		bossModel:Destroy()
		bossModel = nil
	end
	if arenaContainer ~= nil then
		local stale = arenaContainer:FindFirstChild(BOSS_MODEL_NAME)
		if stale ~= nil then
			stale:Destroy()
		end
	end
	local staleWorkspace = Workspace:FindFirstChild(BOSS_MODEL_NAME)
	if staleWorkspace ~= nil then
		staleWorkspace:Destroy()
	end
	clearChargeLane()
	bossRoot = nil
	statusBillboard = nil
	statusIconLabel = nil
	statusTextLabel = nil
	statusPillStroke = nil
	statusBadgeFrame = nil
	statusPulseScale = nil
	table.clear(partOffsets)
	table.clear(eyeParts)
end

local function spawnBossRig()
	clearBossModel()

	local parent: Instance = arenaContainer or Workspace
	local model = Instance.new("Model")
	model.Name = BOSS_MODEL_NAME
	model:SetAttribute("BossState", bossState)
	model:SetAttribute("BossHits", bossHits)
	model:SetAttribute("BossHitsRequired", hitsRequired)

	local root = makeRigPart(
		"HumanoidRootPart",
		Vector3.new(3.8, 3.0, 5.2),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Block,
		1,
		false
	)
	model.PrimaryPart = root

	-- Chunky cartoon rat torso + haunches + lighter belly
	local body = makeRigPart(
		"Body",
		Vector3.new(4.2, 3.4, 5.4),
		FUR_COLOR,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Ball
	)
	registerOffset(body, CFrame.new(0, 0.15, 0.2), "body")

	local rearBody = makeRigPart(
		"RearBody",
		Vector3.new(4.8, 3.7, 3.8),
		FUR_COLOR,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Ball
	)
	registerOffset(rearBody, CFrame.new(0, 0.05, 1.5), "body")

	local belly = makeRigPart(
		"Belly",
		Vector3.new(3.1, 1.8, 4.0),
		BELLY_COLOR,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Ball
	)
	registerOffset(belly, CFrame.new(0, -0.75, 0.3), "body")

	-- Snout, head, nose, and whiskers (pointing forward along local -Z)
	local head = makeRigPart(
		"Head",
		Vector3.new(3.2, 2.5, 3.0),
		FUR_COLOR,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Ball
	)
	registerOffset(head, CFrame.new(0, 0.85, -2.1), nil)

	local snout = makeRigPart(
		"Snout",
		Vector3.new(1.85, 1.35, 2.5),
		SNOUT_COLOR,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Block
	)
	registerOffset(snout, CFrame.new(0, 0.55, -3.65), nil)

	local nose = makeRigPart(
		"Nose",
		Vector3.new(0.85, 0.7, 0.65),
		PINK_COLOR,
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Ball
	)
	registerOffset(nose, CFrame.new(0, 0.65, -4.95), nil)

	-- Glowing menacing eyes + angled brows
	for _, xSign in { -1, 1 } do
		local sideName = if xSign < 0 then "L" else "R"
		local eye = makeRigPart(
			`Eye{sideName}`,
			Vector3.new(0.62, 0.62, 0.42),
			EYE_COLORS.Idle,
			Enum.Material.Neon,
			model,
			Enum.PartType.Ball,
			0,
			false
		)
		registerOffset(eye, CFrame.new(xSign * 0.92, 1.25, -3.32), "eye")
		table.insert(eyeParts, eye)

		local brow = makeRigPart(
			`Brow{sideName}`,
			Vector3.new(0.85, 0.22, 0.22),
			Color3.fromRGB(36, 32, 30),
			Enum.Material.SmoothPlastic,
			model,
			Enum.PartType.Block
		)
		registerOffset(
			brow,
			CFrame.new(xSign * 0.92, 1.66, -3.35) * CFrame.Angles(0, 0, math.rad(-xSign * 22)),
			nil
		)

		-- Whiskers
		for wIndex, pitchDeg in { -10, 8 } do
			local whisker = makeRigPart(
				`Whisker{sideName}_{wIndex}`,
				Vector3.new(1.8, 0.1, 0.1),
				WHISKER_COLOR,
				Enum.Material.SmoothPlastic,
				model,
				Enum.PartType.Block,
				0,
				false
			)
			registerOffset(
				whisker,
				CFrame.new(xSign * 1.45, 0.55 + (wIndex - 1.5) * 0.22, -4.2)
					* CFrame.Angles(0, math.rad(-xSign * 14), math.rad(xSign * pitchDeg)),
				nil
			)
		end

		-- Big rounded ears with pink inner cups
		local earKind = if xSign < 0 then "earL" else "earR"
		local ear = makeRigPart(
			`Ear{sideName}`,
			Vector3.new(0.45, 1.8, 1.8),
			FUR_COLOR,
			Enum.Material.SmoothPlastic,
			model,
			Enum.PartType.Cylinder
		)
		registerOffset(
			ear,
			CFrame.new(xSign * 1.38, 2.28, -1.65)
				* CFrame.Angles(0, math.rad(90), math.rad(xSign * 14)),
			earKind
		)
		local innerEar = makeRigPart(
			`InnerEar{sideName}`,
			Vector3.new(0.5, 1.25, 1.25),
			PINK_COLOR,
			Enum.Material.SmoothPlastic,
			model,
			Enum.PartType.Cylinder
		)
		registerOffset(
			innerEar,
			CFrame.new(xSign * 1.38, 2.28, -1.72)
				* CFrame.Angles(0, math.rad(90), math.rad(xSign * 14)),
			earKind
		)
	end

	-- Chunky paws (animated during charge/scrape)
	local pawFL = makeRigPart(
		"PawFL",
		Vector3.new(1.2, 0.9, 1.55),
		PAW_COLOR,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(pawFL, CFrame.new(-1.5, -1.9, -1.6), "pawFL")

	local pawFR = makeRigPart(
		"PawFR",
		Vector3.new(1.2, 0.9, 1.55),
		PAW_COLOR,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(pawFR, CFrame.new(1.5, -1.9, -1.6), "pawFR")

	local pawRL = makeRigPart(
		"PawRL",
		Vector3.new(1.4, 1.0, 1.9),
		PAW_COLOR,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(pawRL, CFrame.new(-1.65, -1.85, 1.9), "pawRL")

	local pawRR = makeRigPart(
		"PawRR",
		Vector3.new(1.4, 1.0, 1.9),
		PAW_COLOR,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(pawRR, CFrame.new(1.65, -1.85, 1.9), "pawRR")

	-- Multi-segment twitchy pink tail
	local tail1 = makeRigPart(
		"TailSeg1",
		Vector3.new(0.85, 0.85, 2.5),
		PINK_COLOR,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(tail1, CFrame.new(0, -0.45, 3.8), "tail1")

	local tail2 = makeRigPart(
		"TailSeg2",
		Vector3.new(0.62, 0.62, 2.3),
		PINK_COLOR,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(tail2, CFrame.new(0, -0.75, 5.7), "tail2")

	local tail3 = makeRigPart(
		"TailSeg3",
		Vector3.new(0.42, 0.42, 2.0),
		PINK_COLOR,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(tail3, CFrame.new(0, -0.95, 7.5), "tail3")

	buildStatusBillboard(head)

	model.Parent = parent
	bossModel = model
	bossRoot = root

	buildChargeLane(parent)
	applyBossStateVisuals()
end

local function updateBossTransform()
	local root = bossRoot
	if root == nil or root.Parent == nil then
		return
	end

	local bobY = 0
	local pitch = 0
	local roll = 0
	local yawWobble = 0
	local tailFreq = 3.5
	local tailAmp = math.rad(14)
	local sinkY = 0
	local transparency = 0

	if bossState == "Idle" then
		bobY = math.sin(totalTime * 2.4) * 0.14
		tailFreq = 3.0
		tailAmp = math.rad(12)
	elseif bossState == "TelegraphCharge" then
		local dur = math.max(0.1, ChapterConfig.RatTelegraphSeconds)
		local p = math.clamp(1 - stateTimer / dur, 0, 1)
		-- Rear back & quiver excitedly before charging!
		bobY = 0.35 + math.abs(math.sin(totalTime * 18)) * 0.22
		pitch = math.rad(12 + p * 8)
		roll = math.sin(totalTime * 30) * math.rad(4)
		tailFreq = 16.0
		tailAmp = math.rad(24)
	elseif bossState == "LungeCharge" then
		bobY = math.abs(math.sin(totalTime * 22)) * 0.45
		pitch = math.rad(-10)
		tailFreq = 22.0
		tailAmp = math.rad(18)
	elseif bossState == "Recovery" then
		-- Panting, dazed side-to-side wobble
		bobY = -0.35 + math.sin(totalTime * 7.5) * 0.18
		pitch = math.rad(-4 + math.sin(totalTime * 7.5) * 4)
		yawWobble = math.sin(totalTime * 5.2) * math.rad(14)
		roll = math.sin(totalTime * 6.5) * math.rad(8)
		tailFreq = 2.0
		tailAmp = math.rad(6)
	elseif bossState == "StunnedOnGrate" then
		local dur = math.max(0.1, ChapterConfig.RatStunnedOnGrateSeconds)
		local elapsed = dur - stateTimer
		if elapsed < STUN_DASH_SECONDS then
			bobY = math.sin((elapsed / STUN_DASH_SECONDS) * math.pi) * 2.0
			pitch = math.rad(-8)
		else
			-- Comic slam bounce on the grate!
			local bounceT = math.max(0, elapsed - STUN_DASH_SECONDS)
			bobY = -0.6 + math.abs(math.sin(bounceT * 11)) * math.exp(-bounceT * 2.6) * 1.4
			roll = math.sin(bounceT * 14) * math.rad(10)
		end
		tailFreq = 12.0
		tailAmp = math.rad(16)
	elseif bossState == "Defeated" then
		local p = math.clamp(defeatElapsed / DEFEAT_SINK_SECONDS, 0, 1)
		sinkY = -p * DEFEAT_SINK_DEPTH
		pitch = math.rad(-25 * p)
		roll = math.rad(180 * p)
		transparency = p
		tailFreq = 0.5
		tailAmp = math.rad(3)
	end

	local drawPos = bossPos + Vector3.new(0, bobY + sinkY, 0)
	local baseCF = CFrame.lookAt(drawPos, drawPos + bossForward, Vector3.yAxis)
		* CFrame.Angles(pitch, yawWobble, roll)
	root.CFrame = baseCF

	local tailSwing = math.sin(totalTime * tailFreq) * tailAmp
	local pawScrape = if bossState == "TelegraphCharge"
		then math.sin(totalTime * 20) * 0.65
		elseif bossState == "LungeCharge" then math.sin(totalTime * 26) * 0.8
		else 0

	for _, entry in partOffsets do
		local part = entry.part
		if part.Parent == nil then
			continue
		end

		local cf: CFrame
		if entry.kind == "pawFL" then
			cf = baseCF * entry.offset * CFrame.new(0, math.max(0, pawScrape) * 0.35, pawScrape)
		elseif entry.kind == "pawFR" then
			cf = baseCF * entry.offset * CFrame.new(0, math.max(0, -pawScrape) * 0.35, -pawScrape)
		elseif entry.kind == "pawRL" then
			cf = baseCF * entry.offset * CFrame.new(0, 0, -pawScrape * 0.7)
		elseif entry.kind == "pawRR" then
			cf = baseCF * entry.offset * CFrame.new(0, 0, pawScrape * 0.7)
		elseif entry.kind == "tail1" then
			cf = baseCF * CFrame.Angles(0, tailSwing * 0.6, 0) * entry.offset
		elseif entry.kind == "tail2" then
			cf = baseCF * CFrame.Angles(0, tailSwing * 1.1, 0) * entry.offset
		elseif entry.kind == "tail3" then
			cf = baseCF * CFrame.Angles(0, tailSwing * 1.65, 0) * entry.offset
		else
			cf = baseCF * entry.offset
		end

		part.CFrame = cf
		if bossState == "Defeated" then
			part.Transparency = transparency
		else
			part.Transparency = 0
		end
	end

	-- Pulse billboard scale for unmistakable state readability
	if statusPulseScale ~= nil and statusBillboard ~= nil and statusBillboard.Enabled then
		if bossState == "TelegraphCharge" then
			statusPulseScale.Scale = 1.0 + 0.16 * (0.5 + 0.5 * math.sin(totalTime * 18))
		elseif bossState == "Recovery" then
			statusPulseScale.Scale = 1.0 + 0.12 * (0.5 + 0.5 * math.sin(totalTime * 8))
		elseif bossState == "StunnedOnGrate" then
			statusPulseScale.Scale = 1.0 + 0.18 * (0.5 + 0.5 * math.sin(totalTime * 14))
		else
			statusPulseScale.Scale = 1
		end
	end
end

local function isAliveActivePlayerInArena(player: Player, margin: number): (boolean, Vector3?)
	if not RunStateService.IsActiveParticipant(player.UserId) then
		return false, nil
	end
	if RunStateService.IsSpectator(player.UserId) then
		return false, nil
	end
	if RespawnService.IsPlayerRespawning(player.UserId) then
		return false, nil
	end
	local character = player.Character
	if character == nil or character.Parent == nil then
		return false, nil
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return false, nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart == nil or not rootPart:IsA("BasePart") then
		return false, nil
	end
	if not isPositionInArena(rootPart.Position, margin) then
		return false, nil
	end
	return true, rootPart.Position
end

local function findNearestArenaTarget(): (Player?, Vector3?)
	local nearestPlayer: Player? = nil
	local nearestPos: Vector3? = nil
	local bestDistSq = math.huge

	for userId in activeArenaPlayers do
		local player = Players:GetPlayerByUserId(userId)
		if player == nil then
			continue
		end
		local inArena, pos = isAliveActivePlayerInArena(player, ARENA_EXIT_MARGIN)
		if not inArena or pos == nil then
			continue
		end
		local delta = flatVector(pos - bossPos)
		local distSq = delta.X * delta.X + delta.Z * delta.Z
		if distSq < bestDistSq then
			bestDistSq = distSq
			nearestPlayer = player
			nearestPos = pos
		end
	end

	return nearestPlayer, nearestPos
end

local function computeLungePath(targetPos: Vector3?)
	lungeStartPos = clampToArena(bossPos, ARENA_WALL_PADDING)
	local fallbackDir = flatUnit(gratePos - lungeStartPos, Vector3.new(0, 0, 1))
	local aimDir = if targetPos ~= nil
		then flatUnit(targetPos - lungeStartPos, fallbackDir)
		else fallbackDir

	local rawDist = if targetPos ~= nil
		then flatVector(targetPos - lungeStartPos).Magnitude + 6.0
		else 22.0
	local lungeDist = math.clamp(rawDist, MIN_LUNGE_DISTANCE, MAX_LUNGE_DISTANCE)
	local candidateEnd = clampToArena(lungeStartPos + aimDir * lungeDist, ARENA_WALL_PADDING)

	-- Ensure the rat always makes a readable dash even when cornered near a wall.
	if flatVector(candidateEnd - lungeStartPos).Magnitude < 6.0 then
		local centerDir = flatUnit(gratePos - lungeStartPos, Vector3.new(0, 0, 1))
		candidateEnd = clampToArena(lungeStartPos + centerDir * 18.0, ARENA_WALL_PADDING)
	end

	lungeEndPos = candidateEnd
	bossForward = flatUnit(lungeEndPos - lungeStartPos, bossForward)
end

local function enterState(nextState: Types.EncounterState, duration: number)
	bossState = nextState
	stateTimer = duration
	applyBossStateVisuals()
	syncEncounterSnapshot()
end

local function enterTelegraphCharge()
	local _, targetPos = findNearestArenaTarget()
	computeLungePath(targetPos)
	setChargeLaneVisible(true, false)
	enterState("TelegraphCharge", ChapterConfig.RatTelegraphSeconds)
end

local function enterDefeated(actorUserId: number?)
	pendingDefeat = false
	pendingDefeatActorUserId = nil
	defeatElapsed = 0
	defeatAnimDone = false
	setChargeLaneVisible(false, false)

	RunStateService.SetPartyFlag(ChapterConfig.Flags.RatDefeated, actorUserId)
	RunStateService.UnlockGate(ChapterConfig.Gates.RatExitGate, actorUserId)
	RatBossService.SetRatExitGateStage(hitsRequired)

	if
		RunStateService.GetChapterId() == CHAPTER_NAME
		and RunStateService.GetPhase() == "Active"
	then
		local currentObjective = RunStateService.GetObjective()
		if currentObjective == "DefeatRat" or currentObjective == "CrossSewer" then
			RunStateService.SetObjective("ReachSewerExit")
		end
	end

	enterState("Defeated", 0)
	OnBossDefeated:Fire(actorUserId)
end

local function resetBossInternal(fireWipeSignal: boolean)
	pendingDefeat = false
	pendingDefeatActorUserId = nil
	entryGraceActive = false
	entryGraceRemaining = 0
	bossState = "Idle"
	bossHits = 0
	hitsRequired = ChapterConfig.RatHitsRequired
	stateTimer = 0
	defeatElapsed = 0
	defeatAnimDone = false
	bossPos = spawnPos
	bossForward = flatUnit(gratePos - spawnPos, Vector3.new(0, 0, 1))
	lungeStartPos = spawnPos
	lungeEndPos = gratePos
	stunStartPos = spawnPos

	table.clear(activeArenaPlayers)
	table.clear(captureDebounceUntil)
	lastBroadcastedPlayerIdsKey = ""

	setChargeLaneVisible(false, false)
	applyBossStateVisuals()
	updateBossTransform()
	RatBossService.SetRatExitGateStage(0)
	RunStateService.ResetEncounter(ENCOUNTER_ID)

	if bossModel ~= nil then
		bossModel:SetAttribute("BossState", bossState)
		bossModel:SetAttribute("BossHits", bossHits)
		bossModel:SetAttribute("BossHitsRequired", hitsRequired)
	end

	if fireWipeSignal then
		OnArenaWipe:Fire()
	end
end

function RatBossService.ForceReset()
	resetBossInternal(false)
end

function RatBossService.TriggerWipeReset()
	resetBossInternal(true)
end

function RatBossService.GetState(): Types.EncounterState
	return bossState
end

function RatBossService.GetHits(): number
	return bossHits
end

function RatBossService.GetHitsRequired(): number
	return hitsRequired
end

function RatBossService.GetActiveArenaPlayerIds(): { number }
	return getSortedActivePlayerIds()
end

function RatBossService.TryLureToLooseGrate(actorPlayer: Player?): (boolean, string)
	if bossState == "Defeated" then
		return false, "Defeated"
	end
	if RunStateService.GetChapterId() ~= CHAPTER_NAME or RunStateService.GetPhase() ~= "Active" then
		return false, "Inactive"
	end
	if bossState ~= "Recovery" then
		return false, "NotRecovering"
	end

	local actorUserId: number? = if actorPlayer ~= nil then actorPlayer.UserId else nil
	bossHits = math.min(hitsRequired, bossHits + 1)
	stunStartPos = bossPos
	bossForward = flatUnit(gratePos - bossPos, bossForward)
	setChargeLaneVisible(false, false)

	RatBossService.SetRatExitGateStage(bossHits)

	if bossHits >= hitsRequired then
		pendingDefeat = true
		pendingDefeatActorUserId = actorUserId
	end

	enterState("StunnedOnGrate", ChapterConfig.RatStunnedOnGrateSeconds)
	OnBossDamaged:Fire(bossHits, hitsRequired, actorUserId)

	return true, "Hit"
end

local function refreshActiveArenaPlayers(entryMargin: number): (number, boolean)
	local changed = false
	local count = 0
	local now = os.clock()

	for userId in table.clone(activeArenaPlayers) do
		local player = Players:GetPlayerByUserId(userId)
		if player == nil then
			activeArenaPlayers[userId] = nil
			changed = true
			continue
		end
		local inArena = isAliveActivePlayerInArena(player, ARENA_EXIT_MARGIN)
		if not inArena then
			activeArenaPlayers[userId] = nil
			changed = true
		else
			count += 1
		end
	end

	for _, player in Players:GetPlayers() do
		local userId = player.UserId
		if activeArenaPlayers[userId] then
			continue
		end
		local debounceUntil = captureDebounceUntil[userId]
		if debounceUntil ~= nil and now < debounceUntil then
			continue
		end
		local inArena = isAliveActivePlayerInArena(player, entryMargin)
		if inArena then
			activeArenaPlayers[userId] = true
			count += 1
			changed = true
		end
	end

	return count, changed
end

local function checkLungeCaptures(): boolean
	local now = os.clock()
	local didWipe = false

	for _, player in Players:GetPlayers() do
		local userId = player.UserId
		if not activeArenaPlayers[userId] then
			continue
		end
		local debounceUntil = captureDebounceUntil[userId]
		if debounceUntil ~= nil and now < debounceUntil then
			continue
		end
		if
			RespawnService.IsPlayerRespawning(userId)
			or RespawnService.IsPlayerInvulnerable(userId)
		then
			continue
		end

		local inArena, playerPos = isAliveActivePlayerInArena(player, ARENA_EXIT_MARGIN)
		if not inArena or playerPos == nil then
			continue
		end

		local horizDist = flatVector(playerPos - bossPos).Magnitude
		local vertDiff = math.abs(playerPos.Y - bossPos.Y)
		if horizDist <= CAPTURE_DISTANCE and vertDiff <= CAPTURE_MAX_VERTICAL_DIFF then
			captureDebounceUntil[userId] = now + CAPTURE_DEBOUNCE_SECONDS
			activeArenaPlayers[userId] = nil
			RunStateService.RespawnPlayerAtCheckpoint(player, "HitByRat")

			if not pendingDefeat and next(activeArenaPlayers) == nil then
				RatBossService.TriggerWipeReset()
				didWipe = true
				break
			else
				syncEncounterSnapshot()
			end
		end
	end

	return didWipe
end

local function hasPlayerNearArena(maxHorizDist: number, maxVertDist: number): boolean
	local maxHorizSq = maxHorizDist * maxHorizDist
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character == nil then
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			continue
		end
		local dx = math.max(0, math.abs(root.Position.X - arenaCenter.X) - arenaHalfSize.X)
		local dz = math.max(0, math.abs(root.Position.Z - arenaCenter.Z) - arenaHalfSize.Z)
		local dy = math.max(0, math.abs(root.Position.Y - arenaCenter.Y) - arenaHalfSize.Y)
		if (dx * dx + dz * dz) <= maxHorizSq and dy <= maxVertDist then
			return true
		end
	end
	return false
end

local function onHeartbeat(dt: number)
	totalTime += dt

	if bossRoot == nil or bossRoot.Parent == nil then
		return
	end

	if bossState == "Defeated" then
		if defeatAnimDone then
			return
		end
		defeatElapsed = math.min(DEFEAT_SINK_SECONDS, defeatElapsed + dt)
		updateBossTransform()
		if defeatElapsed >= DEFEAT_SINK_SECONDS then
			defeatAnimDone = true
		end
		return
	end

	if RunStateService.GetChapterId() ~= CHAPTER_NAME or RunStateService.GetPhase() ~= "Active" then
		if bossState ~= "Idle" then
			RatBossService.ForceReset()
		end
		return
	end

	local activeCount, playersChanged = refreshActiveArenaPlayers(
		if bossState == "Idle" then -ARENA_ENTRY_MARGIN else ARENA_EXIT_MARGIN
	)

	if bossState == "Idle" then
		if activeCount > 0 then
			if not entryGraceActive then
				entryGraceActive = true
				entryGraceRemaining = ARENA_ENTRY_GRACE_SECONDS
			end
			local _, targetPos = findNearestArenaTarget()
			if targetPos ~= nil then
				local desired = flatUnit(targetPos - bossPos, bossForward)
				bossForward =
					flatUnit(bossForward:Lerp(desired, math.clamp(dt * 6.0, 0, 1)), desired)
			end
			entryGraceRemaining -= dt
			if entryGraceRemaining <= 0 then
				entryGraceActive = false
				enterTelegraphCharge()
			end
			updateBossTransform()
		else
			entryGraceActive = false
			entryGraceRemaining = 0
			if hasPlayerNearArena(120, 60) then
				updateBossTransform()
			end
		end
		return
	end

	-- Active encounter: handle arena-scoped full wipe cleanly (unless winning 3rd slam is finishing).
	if activeCount == 0 and not pendingDefeat then
		RatBossService.TriggerWipeReset()
		return
	end

	if playersChanged then
		local currentKey = serializeIdsKey(getSortedActivePlayerIds())
		if currentKey ~= lastBroadcastedPlayerIdsKey then
			syncEncounterSnapshot()
		end
	end

	stateTimer = math.max(0, stateTimer - dt)

	if bossState == "TelegraphCharge" then
		local totalDur = math.max(0.1, ChapterConfig.RatTelegraphSeconds)
		local elapsed = totalDur - stateTimer
		if elapsed <= totalDur * TELEGRAPH_TRACK_FRACTION then
			local _, targetPos = findNearestArenaTarget()
			computeLungePath(targetPos)
		end
		setChargeLaneVisible(true, false)
		if stateTimer <= 0 then
			lungeStartPos = bossPos
			setChargeLaneVisible(true, true)
			enterState("LungeCharge", ChapterConfig.RatLungeSeconds)
		end
	elseif bossState == "LungeCharge" then
		local totalDur = math.max(0.1, ChapterConfig.RatLungeSeconds)
		local progress = math.clamp(1 - stateTimer / totalDur, 0, 1)
		-- Snappy ease-out lunge so the charge feels punchy and readable.
		local eased = 1 - (1 - progress) * (1 - progress)
		bossPos = lungeStartPos:Lerp(lungeEndPos, eased)
		setChargeLaneVisible(true, true)

		if checkLungeCaptures() then
			return
		end

		if stateTimer <= 0 then
			bossPos = lungeEndPos
			setChargeLaneVisible(false, false)
			enterState("Recovery", ChapterConfig.RatRecoverySeconds)
		end
	elseif bossState == "Recovery" then
		setChargeLaneVisible(false, false)
		if stateTimer <= 0 then
			enterTelegraphCharge()
		end
	elseif bossState == "StunnedOnGrate" then
		local totalDur = math.max(0.1, ChapterConfig.RatStunnedOnGrateSeconds)
		local elapsed = totalDur - stateTimer
		if elapsed < STUN_DASH_SECONDS then
			local dashP = math.clamp(elapsed / STUN_DASH_SECONDS, 0, 1)
			bossPos = stunStartPos:Lerp(gratePos, dashP)
		else
			bossPos = gratePos
		end

		if stateTimer <= 0 then
			if pendingDefeat or bossHits >= hitsRequired then
				enterDefeated(pendingDefeatActorUserId)
			else
				enterTelegraphCharge()
			end
		end
	end

	updateBossTransform()
end

local function onPlayerRemoving(player: Player)
	local userId = player.UserId
	captureDebounceUntil[userId] = nil
	if activeArenaPlayers[userId] then
		activeArenaPlayers[userId] = nil
		if bossState ~= "Idle" and bossState ~= "Defeated" and not pendingDefeat then
			if next(activeArenaPlayers) == nil then
				RatBossService.TriggerWipeReset()
			else
				syncEncounterSnapshot()
			end
		end
	end
end

function RatBossService.Init()
	if initialized then
		return
	end
	initialized = true
	-- Disable Milestone 1 fallback prompt/touch on RatExitGate before CheckpointAndExitService.Start().
	RunStateService.SetBossOwnsRatGate(true)
end

function RatBossService.Start()
	if not initialized then
		RatBossService.Init()
	end
	if started then
		return
	end
	started = true

	if not refreshLevelReferences() then
		warn("[RatBossService] Missing RatArena tagged bounds; boss rig not spawned.")
	else
		spawnBossRig()
		resetBossInternal(false)
	end

	if runResetConn == nil then
		runResetConn = RunStateService.OnRunReset:Connect(
			function(_runId: number, _chapterId: Types.ChapterId)
				if bossModel == nil or bossModel.Parent == nil then
					if refreshLevelReferences() then
						spawnBossRig()
					end
				end
				RatBossService.ForceReset()
			end
		)
	end

	if playerRemovingConn == nil then
		playerRemovingConn = Players.PlayerRemoving:Connect(onPlayerRemoving)
	end

	if heartbeatConn == nil then
		heartbeatConn = RunService.Heartbeat:Connect(onHeartbeat)
	end
end

return RatBossService
