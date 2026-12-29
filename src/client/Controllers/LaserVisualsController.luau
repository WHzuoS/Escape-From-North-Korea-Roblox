--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local CueController = require(script.Parent:WaitForChild("CueController"))

type EmitterCapVisual = {
	housing: Part,
	ring: Part,
	billboard: BillboardGui,
	iconLabel: TextLabel,
	iconStroke: UIStroke,
}

type LaserVisualEntry = {
	pairId: string,
	order: number,
	startPos: Vector3,
	endPos: Vector3,
	midPos: Vector3,
	visualDirty: boolean,
	state: Types.LaserState,
	stateChangedAt: number,
	warningSeconds: number,
	container: Model,
	startCap: EmitterCapVisual,
	endCap: EmitterCapVisual,
	dashParts: { Part },
	activeOuter: Part,
	activeCore: Part,
	pulseRing: Part,
}

local FOLDER_NAME = "ClientLaserVisuals"
local WARNING_CUE_DEBOUNCE_SECONDS = 0.75
local POSITION_EPSILON = 0.05
local LASER_ANIM_MAX_DIST_SQ = 160 * 160

-- Visual dimensions designed to stay unmistakable even in grayscale or muted audio.
local DASH_LENGTH = 0.75
local DASH_GAP = 0.65
local DASH_DIAMETER = 0.13
local ACTIVE_OUTER_BASE = 0.64
local ACTIVE_CORE_BASE = 0.25
local PULSE_RING_DIAMETER = 0.96
local PULSE_RING_LENGTH = 0.35

local SAFE_COLOR = Color3.fromRGB(108, 138, 162)
local SAFE_HOUSING_COLOR = Color3.fromRGB(48, 56, 66)
local WARNING_COLOR = Color3.fromRGB(255, 194, 56)
local WARNING_DASH_HOT = Color3.fromRGB(255, 240, 175)
local ACTIVE_OUTER_COLOR = Color3.fromRGB(255, 42, 42)
local ACTIVE_CORE_COLOR = Color3.fromRGB(255, 248, 248)
local ICON_DARK_OUTLINE = Color3.fromRGB(18, 20, 24)

local LaserVisualsController = {
	Priority = 41,
}

local initialized = false
local started = false
local visualsFolder: Folder? = nil
local entriesByPairId: { [string]: LaserVisualEntry } = {}
local remoteConnection: RBXScriptConnection? = nil
local renderConnection: RBXScriptConnection? = nil
local lastWarningCueAt = -math.huge

local function ensureFolder(): Folder
	if visualsFolder ~= nil and visualsFolder.Parent == Workspace then
		return visualsFolder
	end

	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		visualsFolder = existing
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace
	visualsFolder = folder
	return folder
end

local function makeNonCollidingPart(name: string, parent: Instance): Part
	local part = Instance.new("Part")
	part.Name = name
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

local function makeCylinderCFrame(center: Vector3, unitDir: Vector3): CFrame
	local up = if math.abs(unitDir.Y) > 0.99 then Vector3.xAxis else Vector3.yAxis
	-- Cylinder length runs along local +X; lookAt aligns -Z along unitDir, then +90° Y maps +X to -Z.
	return CFrame.lookAt(center, center + unitDir, up) * CFrame.Angles(0, math.pi / 2, 0)
end

local function getBeamBasis(startPos: Vector3, endPos: Vector3): (Vector3, number)
	local delta = endPos - startPos
	local length = delta.Magnitude
	if length <= 1e-4 then
		return Vector3.xAxis, 0
	end
	return delta / length, length
end

local function createEmitterCap(
	namePrefix: string,
	pos: Vector3,
	dir: Vector3,
	parent: Instance
): EmitterCapVisual
	local housing = makeNonCollidingPart(`{namePrefix}_Housing`, parent)
	housing.Shape = Enum.PartType.Cylinder
	housing.Size = Vector3.new(0.28, 1.15, 1.15)
	housing.Color = SAFE_HOUSING_COLOR
	housing.Material = Enum.Material.Metal
	housing.CFrame = makeCylinderCFrame(pos, dir)

	local ring = makeNonCollidingPart(`{namePrefix}_Ring`, parent)
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.34, 0.86, 0.86)
	ring.Color = SAFE_COLOR
	ring.Material = Enum.Material.SmoothPlastic
	ring.CFrame = makeCylinderCFrame(pos, dir)

	local billboard = Instance.new("BillboardGui")
	billboard.Name = `{namePrefix}_CueIcon`
	billboard.Adornee = housing
	billboard.Size = UDim2.fromScale(1.35, 1.35)
	billboard.StudsOffsetWorldSpace = Vector3.new(0, 1.05, 0)
	billboard.MaxDistance = 90
	billboard.LightInfluence = 0
	billboard.AlwaysOnTop = false
	billboard.Enabled = false
	billboard.Parent = housing

	local iconLabel = Instance.new("TextLabel")
	iconLabel.Name = "Glyph"
	iconLabel.Size = UDim2.fromScale(1, 1)
	iconLabel.BackgroundTransparency = 1
	iconLabel.Text = "○"
	iconLabel.TextColor3 = SAFE_COLOR
	iconLabel.TextTransparency = 0.25
	iconLabel.Font = Enum.Font.GothamBlack
	iconLabel.TextScaled = true
	iconLabel.Parent = billboard

	local iconStroke = Instance.new("UIStroke")
	iconStroke.Color = ICON_DARK_OUTLINE
	iconStroke.Thickness = 2
	iconStroke.Transparency = 0.25
	iconStroke.Parent = iconLabel

	return {
		housing = housing,
		ring = ring,
		billboard = billboard,
		iconLabel = iconLabel,
		iconStroke = iconStroke,
	}
end

local function createDashParts(startPos: Vector3, endPos: Vector3, parent: Instance): { Part }
	local dir, length = getBeamBasis(startPos, endPos)
	local dashes: { Part } = {}
	local step = DASH_LENGTH + DASH_GAP
	local cursor = DASH_GAP * 0.5
	local index = 0

	while cursor < length - 0.1 do
		local segLength = math.min(DASH_LENGTH, length - cursor)
		if segLength < 0.2 then
			break
		end
		index += 1
		local center = startPos + dir * (cursor + segLength * 0.5)
		local dash = makeNonCollidingPart(`WarningDash_{index}`, parent)
		dash.Shape = Enum.PartType.Cylinder
		dash.Size = Vector3.new(segLength, DASH_DIAMETER, DASH_DIAMETER)
		dash.Color = WARNING_COLOR
		dash.Material = Enum.Material.Neon
		dash.Transparency = 1
		dash.CFrame = makeCylinderCFrame(center, dir)
		table.insert(dashes, dash)
		cursor += step
	end

	return dashes
end

local function createEntry(
	pairId: string,
	order: number,
	startPos: Vector3,
	endPos: Vector3,
	warningSeconds: number
): LaserVisualEntry
	local folder = ensureFolder()
	local container = Instance.new("Model")
	container.Name = pairId
	container.Parent = folder

	local dir, length = getBeamBasis(startPos, endPos)
	local mid = (startPos + endPos) * 0.5
	local beamCFrame = makeCylinderCFrame(mid, dir)

	local startCap = createEmitterCap(`{pairId}_Start`, startPos, dir, container)
	local endCap = createEmitterCap(`{pairId}_End`, endPos, -dir, container)
	local dashParts = createDashParts(startPos, endPos, container)

	local activeOuter = makeNonCollidingPart(`{pairId}_ActiveOuter`, container)
	activeOuter.Shape = Enum.PartType.Cylinder
	activeOuter.Size = Vector3.new(length, ACTIVE_OUTER_BASE, ACTIVE_OUTER_BASE)
	activeOuter.Color = ACTIVE_OUTER_COLOR
	activeOuter.Material = Enum.Material.Neon
	activeOuter.Transparency = 1
	activeOuter.CFrame = beamCFrame

	local activeCore = makeNonCollidingPart(`{pairId}_ActiveCore`, container)
	activeCore.Shape = Enum.PartType.Cylinder
	activeCore.Size = Vector3.new(length, ACTIVE_CORE_BASE, ACTIVE_CORE_BASE)
	activeCore.Color = ACTIVE_CORE_COLOR
	activeCore.Material = Enum.Material.Neon
	activeCore.Transparency = 1
	activeCore.CFrame = beamCFrame

	local pulseRing = makeNonCollidingPart(`{pairId}_PulseRing`, container)
	pulseRing.Shape = Enum.PartType.Cylinder
	pulseRing.Size = Vector3.new(PULSE_RING_LENGTH, PULSE_RING_DIAMETER, PULSE_RING_DIAMETER)
	pulseRing.Color = ACTIVE_CORE_COLOR
	pulseRing.Material = Enum.Material.Neon
	pulseRing.Transparency = 1
	pulseRing.CFrame = beamCFrame

	local entry: LaserVisualEntry = {
		pairId = pairId,
		order = order,
		startPos = startPos,
		endPos = endPos,
		midPos = mid,
		visualDirty = true,
		state = "Safe",
		stateChangedAt = os.clock(),
		warningSeconds = warningSeconds,
		container = container,
		startCap = startCap,
		endCap = endCap,
		dashParts = dashParts,
		activeOuter = activeOuter,
		activeCore = activeCore,
		pulseRing = pulseRing,
	}
	entriesByPairId[pairId] = entry
	return entry
end

local function destroyEntry(pairId: string)
	local entry = entriesByPairId[pairId]
	if entry == nil then
		return
	end
	entry.container:Destroy()
	entriesByPairId[pairId] = nil
end

local function setCapVisual(
	cap: EmitterCapVisual,
	ringColor: Color3,
	ringMaterial: Enum.Material,
	ringSize: Vector3,
	iconText: string,
	iconColor: Color3,
	iconTransparency: number,
	iconVisible: boolean
)
	cap.ring.Color = ringColor
	cap.ring.Material = ringMaterial
	cap.ring.Size = ringSize
	cap.billboard.Enabled = iconVisible
	cap.iconLabel.Text = iconText
	cap.iconLabel.TextColor3 = iconColor
	cap.iconLabel.TextTransparency = iconTransparency
	cap.iconStroke.Transparency = iconTransparency
end

local function applySafeVisual(entry: LaserVisualEntry)
	for _, dash in entry.dashParts do
		dash.Transparency = 1
	end
	entry.activeOuter.Transparency = 1
	entry.activeCore.Transparency = 1
	entry.pulseRing.Transparency = 1

	local ringSize = Vector3.new(0.34, 0.84, 0.84)
	setCapVisual(
		entry.startCap,
		SAFE_COLOR,
		Enum.Material.SmoothPlastic,
		ringSize,
		"○",
		SAFE_COLOR,
		0.32,
		false
	)
	setCapVisual(
		entry.endCap,
		SAFE_COLOR,
		Enum.Material.SmoothPlastic,
		ringSize,
		"○",
		SAFE_COLOR,
		0.32,
		false
	)
end

local function applyWarningVisual(entry: LaserVisualEntry, now: number)
	entry.activeOuter.Transparency = 1
	entry.activeCore.Transparency = 1
	entry.pulseRing.Transparency = 1

	local elapsed = math.max(0, now - entry.stateChangedAt)
	local progress = math.clamp(elapsed / math.max(entry.warningSeconds, 0.1), 0, 1)
	-- Pulse speeds up as the beam charges toward activation.
	local freq = 10 + progress * 16
	local pulse = 0.5 + 0.5 * math.sin(elapsed * freq)

	local dashThickness = DASH_DIAMETER + pulse * 0.06
	local dashColor = WARNING_COLOR:Lerp(WARNING_DASH_HOT, pulse * 0.65)
	local dashTransparency = 0.45 - pulse * 0.35

	for index, dash in entry.dashParts do
		-- Subtle marching shimmer so dashed preview feels electric even in grayscale.
		local wave = 0.5 + 0.5 * math.sin(elapsed * 12 - index * 0.9)
		local segLength = dash.Size.X
		dash.Size = Vector3.new(segLength, dashThickness, dashThickness)
		dash.Color = dashColor
		dash.Transparency = math.clamp(dashTransparency + (1 - wave) * 0.18, 0.05, 0.72)
	end

	local ringDiameter = 0.86 + progress * 0.16 + pulse * 0.08
	local ringSize = Vector3.new(0.38, ringDiameter, ringDiameter)
	local iconColor = WARNING_COLOR:Lerp(WARNING_DASH_HOT, pulse * 0.5)
	setCapVisual(
		entry.startCap,
		iconColor,
		Enum.Material.Neon,
		ringSize,
		"▲",
		iconColor,
		0.05 + (1 - pulse) * 0.15,
		true
	)
	setCapVisual(
		entry.endCap,
		iconColor,
		Enum.Material.Neon,
		ringSize,
		"▲",
		iconColor,
		0.05 + (1 - pulse) * 0.15,
		true
	)
end

local function applyActiveVisual(entry: LaserVisualEntry, now: number)
	for _, dash in entry.dashParts do
		dash.Transparency = 1
	end

	local elapsed = math.max(0, now - entry.stateChangedAt)
	local pulse = 0.5 + 0.5 * math.sin(elapsed * 24)
	local dir, length = getBeamBasis(entry.startPos, entry.endPos)
	local outerDiameter = ACTIVE_OUTER_BASE + pulse * 0.14
	local coreDiameter = ACTIVE_CORE_BASE + pulse * 0.06

	entry.activeOuter.Size = Vector3.new(length, outerDiameter, outerDiameter)
	entry.activeOuter.Transparency = 0.22 + (1 - pulse) * 0.12

	entry.activeCore.Size = Vector3.new(length, coreDiameter, coreDiameter)
	entry.activeCore.Transparency = 0

	if length > 0.5 then
		local travel = (elapsed * 1.9 + entry.order * 0.37) % 1
		local ringPos = entry.startPos + dir * (travel * length)
		entry.pulseRing.CFrame = makeCylinderCFrame(ringPos, dir)
		local ringSize = PULSE_RING_DIAMETER + pulse * 0.12
		entry.pulseRing.Size = Vector3.new(PULSE_RING_LENGTH, ringSize, ringSize)
		entry.pulseRing.Transparency = 0.3 + (1 - pulse) * 0.15
	else
		entry.pulseRing.Transparency = 1
	end

	local capDiameter = 0.94 + pulse * 0.12
	local capSize = Vector3.new(0.4, capDiameter, capDiameter)
	setCapVisual(
		entry.startCap,
		ACTIVE_OUTER_COLOR,
		Enum.Material.Neon,
		capSize,
		"●",
		ACTIVE_CORE_COLOR,
		0.05,
		false
	)
	setCapVisual(
		entry.endCap,
		ACTIVE_OUTER_COLOR,
		Enum.Material.Neon,
		capSize,
		"●",
		ACTIVE_CORE_COLOR,
		0.05,
		false
	)
end

local function isPointInsideBox(
	point: Vector3,
	cf: CFrame,
	size: Vector3,
	shrinkXZ: number
): boolean
	local localPos = cf:PointToObjectSpace(point)
	local half = size * 0.5
	return math.abs(localPos.X) <= math.max(0, half.X - shrinkXZ)
		and math.abs(localPos.Y) <= half.Y
		and math.abs(localPos.Z) <= math.max(0, half.Z - shrinkXZ)
end

local function isLocalPlayerInLaserZone(entry: LaserVisualEntry): boolean
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return false
	end
	local character = localPlayer.Character
	if character == nil then
		return false
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return false
	end
	local playerPos = root.Position
	local midPos = (entry.startPos + entry.endPos) * 0.5

	local checkedRooms: { [Model]: boolean } = {}
	local matchedRoom = false
	for _, inst in CollectionService:GetTagged(Tags.Names.LaserEmitter) do
		local roomModel = inst:FindFirstAncestorOfClass("Model")
		if roomModel == nil or checkedRooms[roomModel] then
			continue
		end
		checkedRooms[roomModel] = true
		local boxCF, boxSize = roomModel:GetBoundingBox()
		if isPointInsideBox(midPos, boxCF, boxSize, 0) then
			matchedRoom = true
			if isPointInsideBox(playerPos, boxCF, boxSize, 0.5) then
				return true
			end
		end
	end
	if matchedRoom then
		return false
	end

	-- Fallback when emitters are not grouped inside a room Model.
	local seg = entry.endPos - entry.startPos
	local lenSq = seg:Dot(seg)
	local t = if lenSq > 1e-4
		then math.clamp((playerPos - entry.startPos):Dot(seg) / lenSq, 0, 1)
		else 0
	local closest = entry.startPos + seg * t
	local dx = playerPos.X - closest.X
	local dz = playerPos.Z - closest.Z
	return math.sqrt(dx * dx + dz * dz) <= 15 and math.abs(playerPos.Y - closest.Y) <= 12
end

local function isValidLaserState(value: any): boolean
	return value == "Safe" or value == "Warning" or value == "Active"
end

local function onLaserStateChanged(payload: any)
	if type(payload) ~= "table" then
		return
	end

	local pairId = payload.pairId
	local state = payload.state
	if type(pairId) ~= "string" or pairId == "" or not isValidLaserState(state) then
		return
	end

	local typedState = state :: Types.LaserState
	local startPos = payload.startPos
	local endPos = payload.endPos
	local warningSeconds = if type(payload.warningSeconds) == "number"
			and payload.warningSeconds > 0
		then payload.warningSeconds
		else ChapterConfig.LaserWarningSeconds
	local order = if type(payload.order) == "number" then payload.order else 1

	local entry = entriesByPairId[pairId]
	if typeof(startPos) == "Vector3" and typeof(endPos) == "Vector3" then
		if
			entry ~= nil
			and (
				(entry.startPos - startPos).Magnitude > POSITION_EPSILON
				or (entry.endPos - endPos).Magnitude > POSITION_EPSILON
			)
		then
			destroyEntry(pairId)
			entry = nil
		end
		if entry == nil then
			entry = createEntry(pairId, order, startPos, endPos, warningSeconds)
		end
	end

	if entry == nil then
		return
	end

	local now = os.clock()
	local previousState = entry.state
	entry.order = order
	entry.warningSeconds = warningSeconds
	entry.state = typedState
	entry.stateChangedAt = now
	entry.visualDirty = true

	local camera = Workspace.CurrentCamera
	local inRange = camera == nil
		or ((camera.CFrame.Position - entry.midPos):Dot(camera.CFrame.Position - entry.midPos))
			<= LASER_ANIM_MAX_DIST_SQ

	if typedState == "Safe" then
		applySafeVisual(entry)
		entry.visualDirty = false
	elseif typedState == "Warning" then
		if inRange then
			applyWarningVisual(entry, now)
			entry.visualDirty = false
		end
		-- Debounce audio/badge cue so synchronized pairs don't spam LaserWarning,
		-- and only trigger when the local player is actually near/inside the laser zone.
		if
			previousState ~= "Warning"
			and (now - lastWarningCueAt) >= WARNING_CUE_DEBOUNCE_SECONDS
			and isLocalPlayerInLaserZone(entry)
		then
			lastWarningCueAt = now
			CueController.PlayCue("LaserWarning")
		end
	elseif typedState == "Active" and inRange then
		applyActiveVisual(entry, now)
		entry.visualDirty = false
	end
end

local function onRenderStepped(_dt: number)
	if next(entriesByPairId) == nil then
		return
	end
	local camera = Workspace.CurrentCamera
	local camPos = if camera ~= nil then camera.CFrame.Position else nil
	local now = os.clock()
	for _, entry in entriesByPairId do
		if camPos ~= nil then
			local delta = camPos - entry.midPos
			if delta:Dot(delta) > LASER_ANIM_MAX_DIST_SQ then
				continue
			end
		end
		if entry.state == "Safe" then
			if entry.visualDirty then
				applySafeVisual(entry)
				entry.visualDirty = false
			end
		elseif entry.state == "Warning" then
			applyWarningVisual(entry, now)
			entry.visualDirty = false
		elseif entry.state == "Active" then
			applyActiveVisual(entry, now)
			entry.visualDirty = false
		end
	end
end

function LaserVisualsController.ResetVisuals()
	lastWarningCueAt = -math.huge
	for _, entry in entriesByPairId do
		entry.state = "Safe"
		entry.stateChangedAt = os.clock()
		entry.visualDirty = false
		applySafeVisual(entry)
	end
end

function LaserVisualsController.Init()
	if initialized then
		return
	end
	initialized = true
	ensureFolder()
end

function LaserVisualsController.Start()
	if not initialized then
		LaserVisualsController.Init()
	end
	if started then
		return
	end
	started = true

	local remote = Remotes.GetEvent(Remotes.Names.LaserStateChanged)
	remoteConnection = remote.OnClientEvent:Connect(onLaserStateChanged)
	renderConnection = RunService.RenderStepped:Connect(onRenderStepped)
end

function LaserVisualsController.Destroy()
	if remoteConnection ~= nil then
		remoteConnection:Disconnect()
		remoteConnection = nil
	end
	if renderConnection ~= nil then
		renderConnection:Disconnect()
		renderConnection = nil
	end

	for pairId in table.clone(entriesByPairId) do
		destroyEntry(pairId)
	end
	if visualsFolder ~= nil then
		visualsFolder:Destroy()
		visualsFolder = nil
	end

	lastWarningCueAt = -math.huge
	started = false
	initialized = false
end

return LaserVisualsController
