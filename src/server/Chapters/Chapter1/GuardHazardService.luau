--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local GuardNavigation = require(Shared:WaitForChild("GuardNavigation"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

type PartOffset = {
	part: BasePart,
	offset: CFrame,
	kind: string?, -- "leftLeg" | "rightLeg" | "leftArm" | nil
}

type GuardPayload = {
	guardId: string,
	state: Types.GuardState,
	position: Vector3,
	targetUserId: number?,
	telegraphSeconds: number?,
}

type GuardInstance = {
	guardId: string,
	modelName: string,
	patrolMode: GuardNavigation.PatrolMode,
	boundsPart: BasePart,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	minY: number,
	maxY: number,
	centerX: number,
	floorY: number,
	obstacles: { GuardNavigation.ObstacleBox },
	waypoints: { Vector3 },

	model: Model?,
	root: BasePart?,
	alertBillboard: BillboardGui?,
	alertStateLabel: TextLabel?,
	alertExclamationLabel: TextLabel?,
	alertBadgeFrame: Frame?,
	spotLight: SpotLight?,
	flashlightLens: BasePart?,
	partOffsets: { PartOffset },

	state: Types.GuardState,
	pos: Vector3,
	forward: Vector3,
	currentWaypointIndex: number,
	patrolDirection: number,
	turnPauseTimer: number,
	alertTimer: number,
	stridePhase: number,
	isMoving: boolean,
	currentTarget: Player?,
	chaseLostLosTimer: number,
	stallTimer: number,
	lastProgressPos: Vector3,
}

local GuardHazardService = {
	Priority = 40,
}

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local DEFAULT_GUARD_ID = "CorridorGuard"
local ROOT_HEIGHT = 3.0
local WALL_PADDING = 1.5
local CAPTURE_DISTANCE = 3.5
local CAPTURE_MAX_VERTICAL_DIFF = 6.0
local VISION_MAX_VERTICAL_DIFF = 7.0
local BOUNDS_VERTICAL_TOLERANCE = 0.5
local CAPTURE_DEBOUNCE_SECONDS = ChapterConfig.RespawnFreezeSeconds
	+ ChapterConfig.RespawnInvulnerabilitySeconds
local WAYPOINT_REACH_EPSILON = 0.5
local PATROL_TURN_PAUSE_SECONDS = 0.5
local TURN_LERP_SPEED = 10.0
local RETURN_SPEED_MULTIPLIER = 1.15
local STRIDE_FREQUENCY = 8.0
local STRIDE_ANGLE_RAD = math.rad(28)
local GUARD_ACTIVE_HORIZ_DIST = 150
local GUARD_ACTIVE_VERT_DIST = 65
local GUARD_OBSTACLE_RADIUS = 1.85
local DETOUR_MARGIN = 2.25
local CHASE_LOST_LOS_TIMEOUT = 4.0
local CHASE_STALL_TIMEOUT = 1.5
local RETURN_STALL_TIMEOUT = 2.5
local STALL_MIN_PROGRESS = 0.5

local STATE_COLORS = {
	Patrol = Color3.fromRGB(255, 224, 130),
	Alert = Color3.fromRGB(255, 175, 20),
	Chase = Color3.fromRGB(240, 60, 60),
	Return = Color3.fromRGB(215, 195, 145),
}

local started = false
local heartbeatConn: RBXScriptConnection? = nil
local runResetConn: RunStateService.Connection? = nil
local playerRemovingConn: RBXScriptConnection? = nil

local guardsById: { [string]: GuardInstance } = {}
local guardOrder: { GuardInstance } = {}
local captureDebounceUntil: { [number]: number } = {}

local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.RespectCanCollide = true

local function horizontalVector(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function flatUnit(v: Vector3, fallback: Vector3): Vector3
	local h = horizontalVector(v)
	local mag = h.Magnitude
	if mag < 1e-4 then
		return fallback
	end
	return h / mag
end

local function resolveGuardId(inst: Instance): string
	local attr = inst:GetAttribute(Tags.Attributes.GuardId)
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	return DEFAULT_GUARD_ID
end

local function resolvePatrolMode(inst: Instance): GuardNavigation.PatrolMode
	local modeAttr = inst:GetAttribute(Tags.Attributes.Mode)
	if modeAttr == "Loop" then
		return "Loop"
	end
	return "PingPong"
end

local function resolveModelName(guardId: string): string
	if guardId == DEFAULT_GUARD_ID then
		return DEFAULT_GUARD_ID
	end
	return `PrisonGuard_{guardId}`
end

local function makeGuardPart(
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

local function registerOffset(guard: GuardInstance, part: BasePart, offset: CFrame, kind: string?)
	table.insert(guard.partOffsets, {
		part = part,
		offset = offset,
		kind = kind,
	})
end

local function clearGuardModel(guard: GuardInstance)
	if guard.model ~= nil then
		guard.model:Destroy()
		guard.model = nil
	end
	local stale = Workspace:FindFirstChild(guard.modelName)
	if stale ~= nil then
		stale:Destroy()
	end
	guard.root = nil
	guard.alertBillboard = nil
	guard.alertStateLabel = nil
	guard.alertExclamationLabel = nil
	guard.alertBadgeFrame = nil
	guard.spotLight = nil
	guard.flashlightLens = nil
	table.clear(guard.partOffsets)
end

local function clearAllGuards()
	for _, guard in guardOrder do
		clearGuardModel(guard)
	end
	table.clear(guardsById)
	table.clear(guardOrder)
end

local function addObstacleFromPart(
	part: BasePart,
	seen: { [Instance]: boolean },
	out: { GuardNavigation.VerticalObstacleBox }
)
	if seen[part] or not part.CanCollide then
		return
	end
	seen[part] = true
	local half = part.Size * 0.5
	table.insert(out, {
		minX = part.Position.X - half.X,
		maxX = part.Position.X + half.X,
		minZ = part.Position.Z - half.Z,
		maxZ = part.Position.Z + half.Z,
		minY = part.Position.Y - half.Y,
		maxY = part.Position.Y + half.Y,
	})
end

local function collectGlobalObstacles(): { GuardNavigation.VerticalObstacleBox }
	local list: { GuardNavigation.VerticalObstacleBox } = {}
	local seen: { [Instance]: boolean } = {}

	for _, inst in CollectionService:GetTagged(Tags.Names.GuardObstacle) do
		local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= nil and chapterAttr ~= CHAPTER_NAME then
			continue
		end
		if inst:IsA("BasePart") then
			addObstacleFromPart(inst, seen, list)
		elseif inst:IsA("Model") then
			for _, desc in inst:GetDescendants() do
				if desc:IsA("BasePart") then
					addObstacleFromPart(desc, seen, list)
				end
			end
		end
	end

	return list
end

local function collectObstaclesForGuard(
	bounds: BasePart,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	minY: number,
	maxY: number,
	globalObstacles: { GuardNavigation.VerticalObstacleBox }
): { GuardNavigation.ObstacleBox }
	local combined: { GuardNavigation.VerticalObstacleBox } = {}
	local seenBoxes: { [string]: boolean } = {}

	local function pushIfOverlaps(box: GuardNavigation.VerticalObstacleBox)
		if box.maxX < minX or box.minX > maxX or box.maxZ < minZ or box.minZ > maxZ then
			return
		end
		local key = string.format(
			"%.2f,%.2f,%.2f,%.2f,%.2f,%.2f",
			box.minX,
			box.maxX,
			box.minZ,
			box.maxZ,
			box.minY,
			box.maxY
		)
		if seenBoxes[key] then
			return
		end
		seenBoxes[key] = true
		table.insert(combined, box)
	end

	for _, box in globalObstacles do
		pushIfOverlaps(box)
	end

	-- Legacy CoverCrate_* compatibility inside bounds.Parent
	local corridorParent = bounds.Parent
	if corridorParent ~= nil then
		for _, child in corridorParent:GetChildren() do
			if
				child:IsA("BasePart")
				and child.CanCollide
				and string.sub(child.Name, 1, 11) == "CoverCrate_"
			then
				local half = child.Size * 0.5
				pushIfOverlaps({
					minX = child.Position.X - half.X,
					maxX = child.Position.X + half.X,
					minZ = child.Position.Z - half.Z,
					maxZ = child.Position.Z + half.Z,
					minY = child.Position.Y - half.Y,
					maxY = child.Position.Y + half.Y,
				})
			end
		end
	end

	return GuardNavigation.FilterObstaclesByVerticalBand(combined, minY, maxY)
end

local function refreshLevelReferences(): boolean
	clearAllGuards()

	local boundsById: { [string]: BasePart } = {}
	local orderedIds: { string } = {}
	for _, inst in CollectionService:GetTagged(Tags.Names.GuardCorridorBounds) do
		if not inst:IsA("BasePart") then
			continue
		end
		local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= nil and chapterAttr ~= CHAPTER_NAME then
			continue
		end
		local guardId = resolveGuardId(inst)
		if boundsById[guardId] == nil then
			boundsById[guardId] = inst
			table.insert(orderedIds, guardId)
		end
	end

	if #orderedIds == 0 then
		return false
	end

	table.sort(orderedIds)

	type NodeEntry = {
		order: number,
		pos: Vector3,
	}
	local nodesById: { [string]: { NodeEntry } } = {}
	for _, inst in CollectionService:GetTagged(Tags.Names.GuardPatrolNode) do
		local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= nil and chapterAttr ~= CHAPTER_NAME then
			continue
		end
		local guardId = resolveGuardId(inst)
		local orderAttr = inst:GetAttribute(Tags.Attributes.Order)
		local order = if type(orderAttr) == "number" then orderAttr else math.huge
		local pos: Vector3? = nil
		if inst:IsA("BasePart") then
			pos = inst.Position
		elseif inst:IsA("Model") then
			pos = inst:GetPivot().Position
		end
		if pos ~= nil then
			local list = nodesById[guardId]
			if list == nil then
				list = {}
				nodesById[guardId] = list
			end
			table.insert(list, {
				order = order,
				pos = pos,
			})
		end
	end

	local globalObstacles = collectGlobalObstacles()

	for _, guardId in orderedIds do
		local bounds = boundsById[guardId]
		local rawNodes = nodesById[guardId]
		if rawNodes == nil or #rawNodes == 0 then
			continue
		end

		table.sort(rawNodes, function(a: NodeEntry, b: NodeEntry): boolean
			return a.order < b.order
		end)

		local floorY = bounds.Position.Y - bounds.Size.Y * 0.5
		local minY = floorY
		local maxY = bounds.Position.Y + bounds.Size.Y * 0.5
		local minX = bounds.Position.X - bounds.Size.X * 0.5
		local maxX = bounds.Position.X + bounds.Size.X * 0.5
		local minZ = bounds.Position.Z - bounds.Size.Z * 0.5
		local maxZ = bounds.Position.Z + bounds.Size.Z * 0.5

		local waypoints: { Vector3 } = {}
		for _, entry in rawNodes do
			table.insert(waypoints, Vector3.new(entry.pos.X, floorY + ROOT_HEIGHT, entry.pos.Z))
		end

		local obstacles =
			collectObstaclesForGuard(bounds, minX, maxX, minZ, maxZ, minY, maxY, globalObstacles)

		local startPos = waypoints[1]
		local startForward = if #waypoints >= 2
			then flatUnit(waypoints[2] - waypoints[1], Vector3.new(0, 0, -1))
			else Vector3.new(0, 0, -1)

		local guard: GuardInstance = {
			guardId = guardId,
			modelName = resolveModelName(guardId),
			patrolMode = resolvePatrolMode(bounds),
			boundsPart = bounds,
			minX = minX,
			maxX = maxX,
			minZ = minZ,
			maxZ = maxZ,
			minY = minY,
			maxY = maxY,
			centerX = bounds.Position.X,
			floorY = floorY,
			obstacles = obstacles,
			waypoints = waypoints,

			model = nil,
			root = nil,
			alertBillboard = nil,
			alertStateLabel = nil,
			alertExclamationLabel = nil,
			alertBadgeFrame = nil,
			spotLight = nil,
			flashlightLens = nil,
			partOffsets = {},

			state = "Patrol",
			pos = startPos,
			forward = startForward,
			currentWaypointIndex = 1,
			patrolDirection = 1,
			turnPauseTimer = 0,
			alertTimer = 0,
			stridePhase = 0,
			isMoving = false,
			currentTarget = nil,
			chaseLostLosTimer = 0,
			stallTimer = 0,
			lastProgressPos = startPos,
		}

		guardsById[guardId] = guard
		table.insert(guardOrder, guard)
	end

	return #guardOrder > 0
end

local function applyServerVisualState(guard: GuardInstance, state: Types.GuardState)
	local color = STATE_COLORS[state] or STATE_COLORS.Patrol
	local showAlert = (state == "Alert" or state == "Chase")

	if guard.model ~= nil then
		guard.model:SetAttribute("GuardState", state)
	end

	if guard.alertBillboard ~= nil then
		guard.alertBillboard.Enabled = showAlert
	end
	if guard.alertStateLabel ~= nil then
		guard.alertStateLabel.Text = if state == "Chase" then "CHASE" else "ALERT"
	end
	if guard.alertExclamationLabel ~= nil then
		guard.alertExclamationLabel.Text = if state == "Chase" then "!!" else "!"
	end
	if guard.alertBadgeFrame ~= nil then
		guard.alertBadgeFrame.BackgroundColor3 = if state == "Chase"
			then Color3.fromRGB(239, 68, 68)
			else Color3.fromRGB(251, 191, 36)
	end

	if guard.flashlightLens ~= nil then
		guard.flashlightLens.Color = color
	end
	if guard.spotLight ~= nil then
		guard.spotLight.Color = color
		guard.spotLight.Brightness = if state == "Chase"
			then 5.5
			elseif state == "Alert" then 6.0
			else 2.6
	end
end

local function buildExcludeList(): { Instance }
	local excludes: { Instance } = {}
	for _, guard in guardOrder do
		if guard.model ~= nil then
			table.insert(excludes, guard.model)
		end
	end
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(excludes, player.Character)
		end
	end
	return excludes
end

local function collectPlayerPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character == nil then
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			table.insert(positions, root.Position)
		end
	end
	return positions
end

local function hasPlayerNearGuard(guard: GuardInstance, playerPositions: { Vector3 }): boolean
	for _, pos in playerPositions do
		local dx = math.max(0, guard.minX - pos.X, pos.X - guard.maxX)
		local dz = math.max(0, guard.minZ - pos.Z, pos.Z - guard.maxZ)
		local dy = math.max(0, guard.minY - pos.Y, pos.Y - guard.maxY)
		if
			(dx * dx + dz * dz) <= (GUARD_ACTIVE_HORIZ_DIST * GUARD_ACTIVE_HORIZ_DIST)
			and dy <= GUARD_ACTIVE_VERT_DIST
		then
			return true
		end
	end
	return false
end

local function updateGuardTransforms(guard: GuardInstance)
	local root = guard.root
	if root == nil then
		return
	end

	local rootCF = CFrame.lookAt(guard.pos, guard.pos + guard.forward, Vector3.new(0, 1, 0))
	root.CFrame = rootCF

	local swing = if guard.isMoving then math.sin(guard.stridePhase) * STRIDE_ANGLE_RAD else 0
	for _, entry in guard.partOffsets do
		local cf: CFrame
		if entry.kind == "leftLeg" then
			cf = rootCF
				* CFrame.new(-0.5, -1.2, 0)
				* CFrame.Angles(swing, 0, 0)
				* CFrame.new(0, -0.9, 0)
		elseif entry.kind == "rightLeg" then
			cf = rootCF
				* CFrame.new(0.5, -1.2, 0)
				* CFrame.Angles(-swing, 0, 0)
				* CFrame.new(0, -0.9, 0)
		elseif entry.kind == "leftArm" then
			cf = rootCF
				* CFrame.new(-1.4, 0.85, 0)
				* CFrame.Angles(-swing * 0.75, 0, 0)
				* CFrame.new(0, -0.85, 0)
		else
			cf = rootCF * entry.offset
		end
		entry.part.CFrame = cf
	end
end

local function buildAlertBillboard(guard: GuardInstance, head: BasePart): BillboardGui
	local billboard = Instance.new("BillboardGui")
	billboard.Name = "AlertBillboard"
	billboard.Adornee = head
	billboard.AlwaysOnTop = true
	billboard.Enabled = false
	billboard.Size = UDim2.fromScale(3.4, 3.8)
	billboard.StudsOffset = Vector3.new(0, 2.9, 0)
	billboard.LightInfluence = 0
	billboard.MaxDistance = 120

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
	badge.AnchorPoint = Vector2.new(0.5, 0.5)
	badge.Position = UDim2.fromScale(0.5, 0.42)
	badge.Size = UDim2.fromScale(0.56, 0.5)
	badge.Rotation = 45
	badge.BackgroundColor3 = Color3.fromRGB(251, 191, 36)
	badge.BorderSizePixel = 0
	badge.Parent = container

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.14, 0)
	badgeCorner.Parent = badge

	local badgeStroke = Instance.new("UIStroke")
	badgeStroke.Name = "BadgeStroke"
	badgeStroke.Color = Color3.fromRGB(20, 22, 28)
	badgeStroke.Thickness = 3
	badgeStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	badgeStroke.Parent = badge

	local exclaim = Instance.new("TextLabel")
	exclaim.Name = "ExclamationLabel"
	exclaim.AnchorPoint = Vector2.new(0.5, 0.5)
	exclaim.Position = UDim2.fromScale(0.5, 0.42)
	exclaim.Size = UDim2.fromScale(0.65, 0.58)
	exclaim.BackgroundTransparency = 1
	exclaim.Text = "!"
	exclaim.TextColor3 = Color3.fromRGB(20, 22, 28)
	exclaim.Font = Enum.Font.GothamBlack
	exclaim.TextScaled = true
	exclaim.ZIndex = 3
	exclaim.Parent = container

	local pill = Instance.new("Frame")
	pill.Name = "StatePill"
	pill.AnchorPoint = Vector2.new(0.5, 1)
	pill.Position = UDim2.fromScale(0.5, 0.98)
	pill.Size = UDim2.fromScale(0.86, 0.24)
	pill.BackgroundColor3 = Color3.fromRGB(16, 20, 28)
	pill.BackgroundTransparency = 0.1
	pill.BorderSizePixel = 0
	pill.ZIndex = 4
	pill.Parent = container

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(0.4, 0)
	pillCorner.Parent = pill

	local pillStroke = Instance.new("UIStroke")
	pillStroke.Name = "PillStroke"
	pillStroke.Color = Color3.fromRGB(251, 191, 36)
	pillStroke.Thickness = 2
	pillStroke.Parent = pill

	local stateLabel = Instance.new("TextLabel")
	stateLabel.Name = "StateLabel"
	stateLabel.Size = UDim2.fromScale(1, 1)
	stateLabel.BackgroundTransparency = 1
	stateLabel.Text = "ALERT"
	stateLabel.TextColor3 = Color3.fromRGB(255, 255, 255)
	stateLabel.Font = Enum.Font.GothamBlack
	stateLabel.TextScaled = true
	stateLabel.ZIndex = 5
	stateLabel.Parent = pill

	billboard.Parent = head

	guard.alertBadgeFrame = badge
	guard.alertExclamationLabel = exclaim
	guard.alertStateLabel = stateLabel

	return billboard
end

local function spawnGuard(guard: GuardInstance)
	clearGuardModel(guard)

	local model = Instance.new("Model")
	model.Name = guard.modelName
	model:SetAttribute("GuardState", guard.state)
	model:SetAttribute(Tags.Attributes.GuardId, guard.guardId)
	model:SetAttribute(Tags.Attributes.Chapter, CHAPTER_NAME)
	model:SetAttribute("GuardMinX", guard.minX)
	model:SetAttribute("GuardMaxX", guard.maxX)
	model:SetAttribute("GuardMinZ", guard.minZ)
	model:SetAttribute("GuardMaxZ", guard.maxZ)
	model:SetAttribute("GuardMinY", guard.minY)
	model:SetAttribute("GuardMaxY", guard.maxY)
	model:SetAttribute("GuardFloorY", guard.floorY)

	local root = makeGuardPart(
		"HumanoidRootPart",
		Vector3.new(2, 2, 1),
		Color3.new(1, 1, 1),
		Enum.Material.SmoothPlastic,
		model,
		Enum.PartType.Block,
		1,
		false
	)
	model.PrimaryPart = root

	local uniformColor = Color3.fromRGB(48, 58, 48)
	local trimColor = Color3.fromRGB(168, 54, 48)
	local gearColor = Color3.fromRGB(32, 36, 40)
	local skinColor = Color3.fromRGB(224, 186, 152)
	local brassColor = Color3.fromRGB(218, 178, 72)

	local leftLeg =
		makeGuardPart("LeftLeg", Vector3.new(0.8, 1.8, 0.9), gearColor, Enum.Material.Fabric, model)
	registerOffset(guard, leftLeg, CFrame.new(-0.5, -2.1, 0), "leftLeg")

	local rightLeg = makeGuardPart(
		"RightLeg",
		Vector3.new(0.8, 1.8, 0.9),
		gearColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(guard, rightLeg, CFrame.new(0.5, -2.1, 0), "rightLeg")

	local torso = makeGuardPart(
		"Torso",
		Vector3.new(2.1, 2.2, 1.1),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(guard, torso, CFrame.new(0, -0.1, 0), nil)

	local belt = makeGuardPart(
		"Belt",
		Vector3.new(2.2, 0.3, 1.2),
		gearColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(guard, belt, CFrame.new(0, -0.95, 0), nil)

	local badge = makeGuardPart(
		"ChestBadge",
		Vector3.new(0.42, 0.42, 0.12),
		brassColor,
		Enum.Material.Metal,
		model
	)
	registerOffset(guard, badge, CFrame.new(0.55, 0.4, -0.56), nil)

	local leftArm = makeGuardPart(
		"LeftArm",
		Vector3.new(0.7, 1.8, 0.7),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(guard, leftArm, CFrame.new(-1.4, 0, 0), "leftArm")

	local rightArm = makeGuardPart(
		"RightArm",
		Vector3.new(0.7, 0.7, 1.7),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(guard, rightArm, CFrame.new(1.4, 0.35, -0.65), nil)

	local flashlightBody = makeGuardPart(
		"FlashlightBody",
		Vector3.new(1.1, 0.42, 0.42),
		gearColor,
		Enum.Material.Metal,
		model,
		Enum.PartType.Cylinder
	)
	registerOffset(
		guard,
		flashlightBody,
		CFrame.new(1.4, 0.35, -1.65) * CFrame.Angles(0, math.rad(90), 0),
		nil
	)

	local lens = makeGuardPart(
		"FlashlightLens",
		Vector3.new(0.5, 0.5, 0.14),
		STATE_COLORS.Patrol,
		Enum.Material.Neon,
		model,
		Enum.PartType.Block,
		0,
		false
	)
	registerOffset(guard, lens, CFrame.new(1.4, 0.35, -2.24), nil)
	guard.flashlightLens = lens

	local light = Instance.new("SpotLight")
	light.Name = "GuardSpotLight"
	light.Face = Enum.NormalId.Front
	light.Range = ChapterConfig.GuardVisionRange
	light.Angle = math.min(120, ChapterConfig.GuardVisionHalfAngleDegrees * 2)
	light.Brightness = 2.6
	light.Color = STATE_COLORS.Patrol
	light.Shadows = true
	light.Parent = lens
	guard.spotLight = light

	local head = makeGuardPart(
		"Head",
		Vector3.new(1.4, 1.4, 1.4),
		skinColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(guard, head, CFrame.new(0, 1.75, 0), nil)

	local sunglasses = makeGuardPart(
		"VisorEyes",
		Vector3.new(1.15, 0.28, 0.14),
		gearColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(guard, sunglasses, CFrame.new(0, 1.85, -0.68), nil)

	local cap = makeGuardPart(
		"Cap",
		Vector3.new(1.56, 0.55, 1.62),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(guard, cap, CFrame.new(0, 2.58, 0.05), nil)

	local capBand = makeGuardPart(
		"CapBand",
		Vector3.new(1.6, 0.18, 1.66),
		trimColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(guard, capBand, CFrame.new(0, 2.38, 0.05), nil)

	local capVisor = makeGuardPart(
		"CapVisor",
		Vector3.new(1.46, 0.14, 0.78),
		gearColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(guard, capVisor, CFrame.new(0, 2.32, -0.96), nil)

	guard.alertBillboard = buildAlertBillboard(guard, head)

	CollectionService:AddTag(model, Tags.Names.GuardActor)
	model.Parent = Workspace
	guard.model = model
	guard.root = root

	updateGuardTransforms(guard)
	applyServerVisualState(guard, guard.state)
end

local function broadcastGuardState(
	guard: GuardInstance,
	targetUserId: number?,
	telegraphSeconds: number?
)
	local payload: GuardPayload = {
		guardId = guard.guardId,
		state = guard.state,
		position = guard.pos,
		targetUserId = targetUserId,
		telegraphSeconds = telegraphSeconds,
	}
	Remotes.GetEvent(Remotes.Names.GuardStateChanged):FireAllClients(payload)
end

local function setGuardState(
	guard: GuardInstance,
	nextState: Types.GuardState,
	targetUserId: number?,
	telegraphSeconds: number?
)
	guard.state = nextState
	guard.chaseLostLosTimer = 0
	guard.stallTimer = 0
	guard.lastProgressPos = guard.pos
	applyServerVisualState(guard, nextState)
	broadcastGuardState(guard, targetUserId, telegraphSeconds)
end

local function isPointInsideBounds(guard: GuardInstance, pos: Vector3, padding: number): boolean
	if
		not GuardNavigation.IsWithinVerticalBand(
			pos.Y,
			guard.minY,
			guard.maxY,
			BOUNDS_VERTICAL_TOLERANCE
		)
	then
		return false
	end
	local bounds = guard.boundsPart
	if bounds == nil or bounds.Parent == nil then
		return false
	end
	local localPos = bounds.CFrame:PointToObjectSpace(pos)
	local half = bounds.Size * 0.5
	return math.abs(localPos.X) <= (half.X - padding) and math.abs(localPos.Z) <= (half.Z - padding)
end

local function clampPositionToBounds(guard: GuardInstance, pos: Vector3): Vector3
	local bounds = guard.boundsPart
	if bounds == nil or bounds.Parent == nil then
		return pos
	end
	local localPos = bounds.CFrame:PointToObjectSpace(pos)
	local half = bounds.Size * 0.5
	local maxX = math.max(0, half.X - WALL_PADDING)
	local maxZ = math.max(0, half.Z - WALL_PADDING)
	local clampedLocal = Vector3.new(
		math.clamp(localPos.X, -maxX, maxX),
		localPos.Y,
		math.clamp(localPos.Z, -maxZ, maxZ)
	)
	local worldClamped = bounds.CFrame:PointToWorldSpace(clampedLocal)
	return Vector3.new(worldClamped.X, guard.floorY + ROOT_HEIGHT, worldClamped.Z)
end

local function getAlivePlayerRoot(player: Player): BasePart?
	if player.Parent ~= Players then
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
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return nil
	end
	return root
end

local function isPlayerDebounced(player: Player, now: number): boolean
	local untilTime = captureDebounceUntil[player.UserId]
	return untilTime ~= nil and now < untilTime
end

local function isValidChaseTarget(
	guard: GuardInstance,
	player: Player?,
	now: number
): (boolean, BasePart?)
	if player == nil then
		return false, nil
	end
	if not RunStateService.IsActiveParticipant(player.UserId) then
		return false, nil
	end
	if RunStateService.IsSpectator(player.UserId) then
		return false, nil
	end
	if isPlayerDebounced(player, now) then
		return false, nil
	end
	local root = getAlivePlayerRoot(player)
	if root == nil then
		return false, nil
	end
	if not isPointInsideBounds(guard, root.Position, 0) then
		return false, nil
	end
	return true, root
end

local function hasLineOfSight(
	guard: GuardInstance,
	targetPos: Vector3,
	excludes: { Instance }
): boolean
	local origin = Vector3.new(guard.pos.X, guard.floorY + 2.5, guard.pos.Z)
	local aimY = math.clamp(targetPos.Y, guard.floorY + 1.0, guard.floorY + 2.8)
	local goal = Vector3.new(targetPos.X, aimY, targetPos.Z)
	local direction = goal - origin
	if direction.Magnitude < 0.1 then
		return true
	end

	raycastParams.FilterDescendantsInstances = excludes
	local result = Workspace:Raycast(origin, direction, raycastParams)
	return result == nil
end

local function findVisibleTarget(guard: GuardInstance, now: number): Player?
	local visionRange = ChapterConfig.GuardVisionRange
	local cosHalfAngle = math.cos(math.rad(ChapterConfig.GuardVisionHalfAngleDegrees))
	local excludes = buildExcludeList()

	local bestPlayer: Player? = nil
	local bestDist = math.huge

	for _, player in RunStateService.GetActivePlayers() do
		local ok, root = isValidChaseTarget(guard, player, now)
		if not ok or root == nil then
			continue
		end

		if math.abs(root.Position.Y - guard.pos.Y) > VISION_MAX_VERTICAL_DIFF then
			continue
		end

		local toTarget = horizontalVector(root.Position - guard.pos)
		local dist = toTarget.Magnitude
		if dist > visionRange or dist >= bestDist then
			continue
		end

		if dist > 0.25 then
			local dir = toTarget / dist
			if guard.forward:Dot(dir) < cosHalfAngle then
				continue
			end
		end

		if hasLineOfSight(guard, root.Position, excludes) then
			bestDist = dist
			bestPlayer = player
		end
	end

	return bestPlayer
end

local function findClosestTargetInBounds(guard: GuardInstance, now: number): Player?
	local bestPlayer: Player? = nil
	local bestDist = math.huge

	for _, player in RunStateService.GetActivePlayers() do
		local ok, root = isValidChaseTarget(guard, player, now)
		if not ok or root == nil then
			continue
		end
		if math.abs(root.Position.Y - guard.pos.Y) > VISION_MAX_VERTICAL_DIFF then
			continue
		end
		local dist = horizontalVector(root.Position - guard.pos).Magnitude
		if dist < bestDist then
			bestDist = dist
			bestPlayer = player
		end
	end

	return bestPlayer
end

local function findNearestWaypointIndex(guard: GuardInstance): number
	local bestIdx = 1
	local bestDist = math.huge
	for i, wp in guard.waypoints do
		local d = horizontalVector(wp - guard.pos).Magnitude
		if d < bestDist then
			bestDist = d
			bestIdx = i
		end
	end
	return bestIdx
end

local function turnToward(guard: GuardInstance, direction: Vector3, dt: number)
	local desired = flatUnit(direction, guard.forward)
	local alpha = math.clamp(dt * TURN_LERP_SPEED, 0, 1)
	local nx, nz = GuardNavigation.StepHeadingYaw(
		guard.forward.X,
		guard.forward.Z,
		desired.X,
		desired.Z,
		alpha
	)
	guard.forward = flatUnit(Vector3.new(nx, 0, nz), desired)
end

local function moveToward(
	guard: GuardInstance,
	targetPos: Vector3,
	speed: number,
	dt: number,
	clampBounds: boolean
): number
	local flatDiff = horizontalVector(targetPos - guard.pos)
	local dist = flatDiff.Magnitude
	if dist < 1e-3 then
		return 0
	end

	local steerTarget = targetPos
	local navMinX = guard.minX + WALL_PADDING
	local navMaxX = guard.maxX - WALL_PADDING
	local navMinZ = guard.minZ + WALL_PADDING
	local navMaxZ = guard.maxZ - WALL_PADDING

	if clampBounds and #guard.obstacles > 0 then
		local sx, sz = GuardNavigation.ComputeSteeredTarget(
			guard.pos.X,
			guard.pos.Z,
			targetPos.X,
			targetPos.Z,
			guard.centerX,
			navMinX,
			navMaxX,
			navMinZ,
			navMaxZ,
			guard.obstacles,
			GUARD_OBSTACLE_RADIUS,
			DETOUR_MARGIN
		)
		steerTarget = Vector3.new(sx, guard.floorY + ROOT_HEIGHT, sz)
	end

	local steerDiff = horizontalVector(steerTarget - guard.pos)
	local steerDist = steerDiff.Magnitude
	if steerDist < 1e-3 then
		return horizontalVector(targetPos - guard.pos).Magnitude
	end

	local step = math.min(steerDist, speed * dt)
	local dir = steerDiff / steerDist
	local nextPos = Vector3.new(
		guard.pos.X + dir.X * step,
		guard.floorY + ROOT_HEIGHT,
		guard.pos.Z + dir.Z * step
	)
	if clampBounds then
		nextPos = clampPositionToBounds(guard, nextPos)
		if #guard.obstacles > 0 then
			local rx, rz = GuardNavigation.ResolveObstacleCollisions(
				nextPos.X,
				nextPos.Z,
				navMinX,
				navMaxX,
				navMinZ,
				navMaxZ,
				guard.obstacles,
				GUARD_OBSTACLE_RADIUS
			)
			nextPos = Vector3.new(rx, guard.floorY + ROOT_HEIGHT, rz)
		end
	end

	local actualMove = horizontalVector(nextPos - guard.pos).Magnitude
	guard.pos = nextPos
	turnToward(guard, dir, dt)
	if actualMove > 1e-4 then
		guard.isMoving = true
		guard.stridePhase += dt * STRIDE_FREQUENCY * (speed / math.max(
			ChapterConfig.GuardPatrolSpeed,
			1
		))
	end
	return horizontalVector(targetPos - guard.pos).Magnitude
end

local function advancePatrolWaypoint(guard: GuardInstance)
	local nextIdx, nextDir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(
		guard.currentWaypointIndex,
		guard.patrolDirection,
		#guard.waypoints,
		guard.patrolMode
	)
	guard.currentWaypointIndex = nextIdx
	guard.patrolDirection = nextDir
	if shouldPause then
		guard.turnPauseTimer = PATROL_TURN_PAUSE_SECONDS
	end
end

local function beginReturn(guard: GuardInstance)
	guard.currentTarget = nil
	guard.alertTimer = 0
	guard.chaseLostLosTimer = 0
	guard.stallTimer = 0
	guard.lastProgressPos = guard.pos
	guard.currentWaypointIndex = findNearestWaypointIndex(guard)
	setGuardState(guard, "Return", nil, 0)
end

local function resetSingleGuard(guard: GuardInstance, broadcast: boolean)
	guard.currentTarget = nil
	guard.alertTimer = 0
	guard.turnPauseTimer = 0
	guard.stridePhase = 0
	guard.isMoving = false
	guard.currentWaypointIndex = 1
	guard.patrolDirection = 1
	guard.state = "Patrol"
	guard.chaseLostLosTimer = 0
	guard.stallTimer = 0

	guard.pos = guard.waypoints[1]
	guard.lastProgressPos = guard.pos
	if #guard.waypoints >= 2 then
		guard.forward = flatUnit(guard.waypoints[2] - guard.waypoints[1], Vector3.new(0, 0, -1))
	else
		guard.forward = Vector3.new(0, 0, -1)
	end

	if guard.model == nil or guard.model.Parent == nil then
		spawnGuard(guard)
	else
		updateGuardTransforms(guard)
		applyServerVisualState(guard, "Patrol")
	end

	if broadcast then
		broadcastGuardState(guard, nil, 0)
	end
end

local function resetAllGuards(broadcast: boolean, rediscover: boolean?)
	table.clear(captureDebounceUntil)
	if rediscover or #guardOrder == 0 then
		if not refreshLevelReferences() then
			warn("[GuardHazardService] Missing GuardCorridorBounds or GuardPatrolNode waypoints.")
			return
		end
	end

	for _, guard in guardOrder do
		if guard.boundsPart.Parent == nil then
			if not refreshLevelReferences() then
				return
			end
			break
		end
	end

	for _, guard in guardOrder do
		resetSingleGuard(guard, broadcast)
	end
end

local function tryCapturePlayers(guard: GuardInstance, now: number): Player?
	for _, player in RunStateService.GetActivePlayers() do
		local ok, root = isValidChaseTarget(guard, player, now)
		if not ok or root == nil then
			continue
		end
		local hDist = horizontalVector(root.Position - guard.pos).Magnitude
		local vDist = math.abs(root.Position.Y - guard.pos.Y)
		if hDist <= CAPTURE_DISTANCE and vDist <= CAPTURE_MAX_VERTICAL_DIFF then
			captureDebounceUntil[player.UserId] = now + CAPTURE_DEBOUNCE_SECONDS
			RunStateService.RespawnPlayerAtCheckpoint(player, "CaughtByGuard")
			return player
		end
	end
	return nil
end

local function stepGuard(guard: GuardInstance, clampedDt: number, now: number)
	guard.isMoving = false

	if guard.state == "Patrol" then
		local detected = findVisibleTarget(guard, now)
		if detected ~= nil then
			guard.currentTarget = detected
			guard.alertTimer = ChapterConfig.GuardTelegraphSeconds
			setGuardState(guard, "Alert", detected.UserId, ChapterConfig.GuardTelegraphSeconds)
		elseif guard.turnPauseTimer > 0 then
			guard.turnPauseTimer -= clampedDt
			local wp = guard.waypoints[guard.currentWaypointIndex]
			if wp ~= nil then
				turnToward(guard, wp - guard.pos, clampedDt)
			end
		else
			local wp = guard.waypoints[guard.currentWaypointIndex]
			if wp ~= nil then
				local remaining =
					moveToward(guard, wp, ChapterConfig.GuardPatrolSpeed, clampedDt, true)
				if remaining <= WAYPOINT_REACH_EPSILON then
					advancePatrolWaypoint(guard)
				end
			end
		end
	elseif guard.state == "Alert" then
		guard.alertTimer -= clampedDt
		local ok, targetRoot = isValidChaseTarget(guard, guard.currentTarget, now)
		if ok and targetRoot ~= nil then
			turnToward(guard, targetRoot.Position - guard.pos, clampedDt)
		end

		if guard.alertTimer <= 0 then
			if ok and guard.currentTarget ~= nil then
				setGuardState(guard, "Chase", guard.currentTarget.UserId, 0)
			else
				local fallback = findClosestTargetInBounds(guard, now)
				if fallback ~= nil then
					guard.currentTarget = fallback
					setGuardState(guard, "Chase", fallback.UserId, 0)
				else
					beginReturn(guard)
				end
			end
		end
	elseif guard.state == "Chase" then
		local ok, targetRoot = isValidChaseTarget(guard, guard.currentTarget, now)
		if not ok or targetRoot == nil then
			local nextTarget = findClosestTargetInBounds(guard, now)
			if nextTarget ~= nil then
				guard.currentTarget = nextTarget
				setGuardState(guard, "Chase", nextTarget.UserId, 0)
				ok, targetRoot = isValidChaseTarget(guard, guard.currentTarget, now)
			else
				beginReturn(guard)
				updateGuardTransforms(guard)
				return
			end
		end

		if ok and targetRoot ~= nil then
			local clampedGoal = clampPositionToBounds(guard, targetRoot.Position)
			moveToward(guard, clampedGoal, ChapterConfig.GuardChaseSpeed, clampedDt, true)

			if hasLineOfSight(guard, targetRoot.Position, buildExcludeList()) then
				guard.chaseLostLosTimer = 0
			else
				guard.chaseLostLosTimer += clampedDt
				if guard.chaseLostLosTimer >= CHASE_LOST_LOS_TIMEOUT then
					beginReturn(guard)
					updateGuardTransforms(guard)
					return
				end
			end

			if
				horizontalVector(guard.pos - guard.lastProgressPos).Magnitude >= STALL_MIN_PROGRESS
			then
				guard.lastProgressPos = guard.pos
				guard.stallTimer = 0
			else
				guard.stallTimer += clampedDt
				if guard.stallTimer >= CHASE_STALL_TIMEOUT then
					beginReturn(guard)
					updateGuardTransforms(guard)
					return
				end
			end

			local captured = tryCapturePlayers(guard, now)
			if captured ~= nil then
				local remainingTarget = findClosestTargetInBounds(guard, now)
				if remainingTarget ~= nil then
					guard.currentTarget = remainingTarget
					setGuardState(guard, "Chase", remainingTarget.UserId, 0)
				else
					beginReturn(guard)
				end
			end
		end
	elseif guard.state == "Return" then
		local detected = findVisibleTarget(guard, now)
		if detected ~= nil then
			guard.currentTarget = detected
			guard.alertTimer = ChapterConfig.GuardTelegraphSeconds
			setGuardState(guard, "Alert", detected.UserId, ChapterConfig.GuardTelegraphSeconds)
		else
			local wp = guard.waypoints[guard.currentWaypointIndex]
			if wp == nil then
				guard.currentWaypointIndex = 1
				setGuardState(guard, "Patrol", nil, 0)
			else
				local remaining = moveToward(
					guard,
					wp,
					ChapterConfig.GuardPatrolSpeed * RETURN_SPEED_MULTIPLIER,
					clampedDt,
					true
				)
				if
					horizontalVector(guard.pos - guard.lastProgressPos).Magnitude
					>= STALL_MIN_PROGRESS
				then
					guard.lastProgressPos = guard.pos
					guard.stallTimer = 0
				else
					guard.stallTimer += clampedDt
					if guard.stallTimer >= RETURN_STALL_TIMEOUT then
						advancePatrolWaypoint(guard)
						setGuardState(guard, "Patrol", nil, 0)
						updateGuardTransforms(guard)
						return
					end
				end
				if remaining <= WAYPOINT_REACH_EPSILON then
					setGuardState(guard, "Patrol", nil, 0)
				end
			end
		end
	end

	updateGuardTransforms(guard)
end

local function onHeartbeat(dt: number)
	if RunStateService.GetChapterId() ~= CHAPTER_NAME or RunStateService.GetPhase() ~= "Active" then
		for _, guard in guardOrder do
			if guard.state ~= "Patrol" then
				resetSingleGuard(guard, true)
			end
		end
		return
	end

	if #guardOrder == 0 then
		if refreshLevelReferences() then
			resetAllGuards(true, false)
		end
		return
	end

	local needsRediscover = false
	for _, guard in guardOrder do
		if guard.boundsPart.Parent == nil or guard.model == nil or guard.model.Parent == nil then
			needsRediscover = true
			break
		end
	end
	if needsRediscover then
		if refreshLevelReferences() then
			resetAllGuards(true, false)
		end
		return
	end

	local clampedDt = math.min(dt, 0.1)
	local now = os.clock()
	local playerPositions = collectPlayerPositions()
	for _, guard in guardOrder do
		if guard.state == "Patrol" and not hasPlayerNearGuard(guard, playerPositions) then
			continue
		end
		stepGuard(guard, clampedDt, now)
	end
end

function GuardHazardService.GetGuardIds(): { string }
	local ids: { string } = {}
	for _, guard in guardOrder do
		table.insert(ids, guard.guardId)
	end
	return ids
end

function GuardHazardService.Init()
	-- Nothing required before LevelsLoaded; bindings & NPC spawns happen in Start().
end

function GuardHazardService.Start()
	if started then
		return
	end
	started = true

	if refreshLevelReferences() then
		resetAllGuards(true, false)
	else
		warn(
			"[GuardHazardService] GuardCorridorBounds or GuardPatrolNode not found at Start; will retry on Heartbeat."
		)
	end

	if runResetConn == nil then
		runResetConn = RunStateService.OnRunReset:Connect(
			function(_runId: number, _chapterId: Types.ChapterId)
				resetAllGuards(true, true)
			end
		)
	end

	if playerRemovingConn == nil then
		playerRemovingConn = Players.PlayerRemoving:Connect(function(player: Player)
			captureDebounceUntil[player.UserId] = nil
			for _, guard in guardOrder do
				if guard.currentTarget == player then
					guard.currentTarget = nil
				end
			end
		end)
	end

	if heartbeatConn == nil then
		heartbeatConn = RunService.Heartbeat:Connect(onHeartbeat)
	end
end

return GuardHazardService
