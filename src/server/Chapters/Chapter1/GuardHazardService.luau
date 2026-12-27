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
	state: Types.GuardState,
	position: Vector3,
	targetUserId: number?,
	telegraphSeconds: number?,
}

local GuardHazardService = {
	Priority = 40,
}

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local GUARD_MODEL_NAME = "CorridorGuard"
local ROOT_HEIGHT = 3.0
local WALL_PADDING = 1.5
local CAPTURE_DISTANCE = 3.5
local CAPTURE_MAX_VERTICAL_DIFF = 6.0
local CAPTURE_DEBOUNCE_SECONDS = ChapterConfig.RespawnFreezeSeconds
	+ ChapterConfig.RespawnInvulnerabilitySeconds
local WAYPOINT_REACH_EPSILON = 0.5
local PATROL_TURN_PAUSE_SECONDS = 0.5
local TURN_LERP_SPEED = 10.0
local RETURN_SPEED_MULTIPLIER = 1.15
local STRIDE_FREQUENCY = 8.0
local STRIDE_ANGLE_RAD = math.rad(28)
local CONE_THICKNESS = 0.06
local CONE_EDGE_THICKNESS = 0.22
local CONE_CHEVRON_THICKNESS = 0.34
local CONE_SLICE_COUNT = 14
local CONE_WALL_INSET = 0.15
local GUARD_OBSTACLE_RADIUS = 1.85
local DETOUR_MARGIN = 2.25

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

local corridorBoundsPart: BasePart? = nil
local corridorMinX = -8
local corridorMaxX = 8
local corridorMinZ = -85
local corridorMaxZ = -17
local corridorCenterX = 0
local corridorObstacles: { GuardNavigation.ObstacleBox } = {}
local floorY = 0
local patrolWaypoints: { Vector3 } = {}

local guardModel: Model? = nil
local guardRoot: BasePart? = nil
local alertBillboard: BillboardGui? = nil
local alertStateLabel: TextLabel? = nil
local alertExclamationLabel: TextLabel? = nil
local alertBadgeFrame: Frame? = nil
local spotLight: SpotLight? = nil
local flashlightLens: BasePart? = nil
local coneMainParts: { BasePart } = {}
local coneEdgeParts: { BasePart } = {}
local coneChevronParts: { BasePart } = {}
local conePulseParts: { BasePart } = {}
local coneSliceParts: { WedgePart } = {}
local coneEdgeLeftPart: BasePart? = nil
local coneEdgeRightPart: BasePart? = nil
local coneEdgeFrontParts: { BasePart } = {}
local coneChevronLeftPart: BasePart? = nil
local coneChevronRightPart: BasePart? = nil
local partOffsets: { PartOffset } = {}

local guardState: Types.GuardState = "Patrol"
local guardPos = Vector3.zero
local guardForward = Vector3.new(0, 0, -1)
local currentWaypointIndex = 1
local patrolDirection = 1
local turnPauseTimer = 0
local alertTimer = 0
local stridePhase = 0
local isMoving = false
local currentTarget: Player? = nil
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

local function makeGuardWedge(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	transparency: number
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.Color = color
	wedge.Material = material
	wedge.Transparency = transparency
	wedge.Anchored = true
	wedge.CanCollide = false
	wedge.CanTouch = false
	wedge.CanQuery = false
	wedge.CastShadow = false
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Parent = parent
	return wedge
end

local function registerOffset(part: BasePart, offset: CFrame, kind: string?)
	table.insert(partOffsets, {
		part = part,
		offset = offset,
		kind = kind,
	})
end

local function makeFlatBarOffset(startPos: Vector3, endPos: Vector3): (CFrame, number)
	local mid = (startPos + endPos) * 0.5
	local diff = endPos - startPos
	local len = diff.Magnitude
	local dir = diff / math.max(len, 1e-4)
	-- Align local -Z axis with dir and local +Y with world up so bar lies flat on floor.
	return CFrame.lookAt(mid, mid + dir, Vector3.new(0, 1, 0)), len
end

local function refreshLevelReferences(): boolean
	corridorBoundsPart = nil
	table.clear(corridorObstacles)
	table.clear(patrolWaypoints)

	for _, inst in CollectionService:GetTagged(Tags.Names.GuardCorridorBounds) do
		if inst:IsA("BasePart") then
			local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
			if chapterAttr == nil or chapterAttr == CHAPTER_NAME then
				corridorBoundsPart = inst
				break
			end
		end
	end

	local bounds = corridorBoundsPart
	if bounds == nil then
		return false
	end

	floorY = bounds.Position.Y - bounds.Size.Y * 0.5
	corridorMinX = bounds.Position.X - bounds.Size.X * 0.5
	corridorMaxX = bounds.Position.X + bounds.Size.X * 0.5
	corridorMinZ = bounds.Position.Z - bounds.Size.Z * 0.5
	corridorMaxZ = bounds.Position.Z + bounds.Size.Z * 0.5
	corridorCenterX = bounds.Position.X

	local corridorParent = bounds.Parent
	if corridorParent ~= nil then
		for _, child in corridorParent:GetChildren() do
			if
				child:IsA("BasePart")
				and child.CanCollide
				and string.sub(child.Name, 1, 11) == "CoverCrate_"
			then
				local half = child.Size * 0.5
				table.insert(corridorObstacles, {
					minX = child.Position.X - half.X,
					maxX = child.Position.X + half.X,
					minZ = child.Position.Z - half.Z,
					maxZ = child.Position.Z + half.Z,
				})
			end
		end
	end

	type NodeEntry = {
		order: number,
		pos: Vector3,
	}
	local nodes: { NodeEntry } = {}

	for _, inst in CollectionService:GetTagged(Tags.Names.GuardPatrolNode) do
		local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= nil and chapterAttr ~= CHAPTER_NAME then
			continue
		end
		local orderAttr = inst:GetAttribute(Tags.Attributes.Order)
		local order = if type(orderAttr) == "number" then orderAttr else math.huge
		local pos: Vector3? = nil
		if inst:IsA("BasePart") then
			pos = inst.Position
		elseif inst:IsA("Model") then
			pos = inst:GetPivot().Position
		end
		if pos ~= nil then
			table.insert(nodes, {
				order = order,
				pos = Vector3.new(pos.X, floorY + ROOT_HEIGHT, pos.Z),
			})
		end
	end

	table.sort(nodes, function(a: NodeEntry, b: NodeEntry): boolean
		return a.order < b.order
	end)

	for _, entry in nodes do
		table.insert(patrolWaypoints, entry.pos)
	end

	return #patrolWaypoints > 0
end

local function applyServerVisualState(state: Types.GuardState)
	local color = STATE_COLORS[state] or STATE_COLORS.Patrol
	local showAlert = (state == "Alert" or state == "Chase")

	if guardModel ~= nil then
		guardModel:SetAttribute("GuardState", state)
	end

	if alertBillboard ~= nil then
		alertBillboard.Enabled = showAlert
	end
	if alertStateLabel ~= nil then
		alertStateLabel.Text = if state == "Chase" then "CHASE" else "ALERT"
	end
	if alertExclamationLabel ~= nil then
		alertExclamationLabel.Text = if state == "Chase" then "!!" else "!"
	end
	if alertBadgeFrame ~= nil then
		alertBadgeFrame.BackgroundColor3 = if state == "Chase"
			then Color3.fromRGB(239, 68, 68)
			else Color3.fromRGB(251, 191, 36)
	end

	if flashlightLens ~= nil then
		flashlightLens.Color = color
	end
	if spotLight ~= nil then
		spotLight.Color = color
		spotLight.Brightness = if state == "Chase" then 5.5 elseif state == "Alert" then 6.0 else 2.6
	end

	local mainTrans = if state == "Chase"
		then 0.56
		elseif state == "Alert" then 0.5
		elseif state == "Return" then 0.82
		else 0.78
	for _, part in coneMainParts do
		part.Color = color
		part.Transparency = mainTrans
	end

	local edgeTrans = if state == "Chase"
		then 0.12
		elseif state == "Alert" then 0.25
		elseif state == "Return" then 0.65
		else 0.55
	for _, part in coneEdgeParts do
		part.Color = color
		part.Transparency = edgeTrans
	end

	local chevronTrans = if state == "Chase"
		then 0.1
		elseif state == "Alert" then 0.35
		elseif state == "Return" then 0.95
		else 0.88
	for _, part in coneChevronParts do
		part.Color = if state == "Chase" then Color3.fromRGB(255, 255, 255) else color
		part.Transparency = chevronTrans
	end

	local pulseTrans = if state == "Alert" then 0.6 elseif state == "Chase" then 0.7 else 1
	for _, part in conePulseParts do
		part.Color = color
		part.Transparency = pulseTrans
	end
end

local function buildExcludeList(): { Instance }
	local excludes: { Instance } = {}
	if guardModel ~= nil then
		table.insert(excludes, guardModel)
	end
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(excludes, player.Character)
		end
	end
	return excludes
end

local function updateVisionConeGeometry()
	if #coneSliceParts == 0 then
		return
	end

	local range = ChapterConfig.GuardVisionRange
	local halfAngleRad = math.rad(ChapterConfig.GuardVisionHalfAngleDegrees)
	local sliceStepRad = (2 * halfAngleRad) / CONE_SLICE_COUNT

	local forward = flatUnit(guardForward, Vector3.new(0, 0, -1))
	local right = flatUnit(forward:Cross(Vector3.yAxis), Vector3.new(1, 0, 0))
	local tipPos = Vector3.new(guardPos.X, floorY + 0.08, guardPos.Z)
	local edgeY = floorY + 0.12
	local edgeOrigin = Vector3.new(guardPos.X, edgeY, guardPos.Z)
	local rayOrigin = Vector3.new(guardPos.X, floorY + 1.8, guardPos.Z)

	raycastParams.FilterDescendantsInstances = buildExcludeList()

	local rayDirs: { Vector3 } = table.create(CONE_SLICE_COUNT + 1)
	local rayDists: { number } = table.create(CONE_SLICE_COUNT + 1)

	for k = 0, CONE_SLICE_COUNT do
		local angle = -halfAngleRad + k * sliceStepRad
		local dir = flatUnit(forward * math.cos(angle) + right * math.sin(angle), forward)
		local dist = GuardNavigation.RayDistanceToInteriorBounds(
			rayOrigin.X,
			rayOrigin.Z,
			dir.X,
			dir.Z,
			range,
			corridorMinX,
			corridorMaxX,
			corridorMinZ,
			corridorMaxZ
		)

		for _, box in corridorObstacles do
			local dBox = GuardNavigation.RayDistanceToAABB(
				rayOrigin.X,
				rayOrigin.Z,
				dir.X,
				dir.Z,
				dist,
				box.minX,
				box.maxX,
				box.minZ,
				box.maxZ
			)
			if dBox < dist then
				dist = dBox
			end
		end

		if dist > 0.05 then
			local hit = Workspace:Raycast(rayOrigin, dir * dist, raycastParams)
			if hit ~= nil and hit.Distance < dist then
				dist = hit.Distance
			end
		end

		local trimmed = math.max(0.15, dist - CONE_WALL_INSET)
		rayDirs[k + 1] = dir
		rayDists[k + 1] = trimmed
	end

	for i = 1, CONE_SLICE_COUNT do
		local slice = coneSliceParts[i]
		local u = rayDirs[i]
		local v = flatUnit(u:Cross(Vector3.yAxis), right)
		local d = math.max(0.15, math.min(rayDists[i], rayDists[i + 1] * math.cos(sliceStepRad)))
		local w = math.max(0.05, d * math.tan(sliceStepRad))
		local center = tipPos + u * (d * 0.5) + v * (w * 0.5)
		slice.Size = Vector3.new(CONE_THICKNESS, w, d)
		slice.CFrame = CFrame.fromMatrix(center, Vector3.yAxis, v, u)
	end

	local leftTip = edgeOrigin + rayDirs[1] * rayDists[1]
	local rightTip = edgeOrigin + rayDirs[CONE_SLICE_COUNT + 1] * rayDists[CONE_SLICE_COUNT + 1]

	if coneEdgeLeftPart ~= nil then
		local cf, len = makeFlatBarOffset(edgeOrigin, leftTip)
		coneEdgeLeftPart.Size = Vector3.new(CONE_EDGE_THICKNESS, 0.07, math.max(0.05, len))
		coneEdgeLeftPart.CFrame = cf
	end
	if coneEdgeRightPart ~= nil then
		local cf, len = makeFlatBarOffset(edgeOrigin, rightTip)
		coneEdgeRightPart.Size = Vector3.new(CONE_EDGE_THICKNESS, 0.07, math.max(0.05, len))
		coneEdgeRightPart.CFrame = cf
	end

	for i = 1, CONE_SLICE_COUNT do
		local frontEdge = coneEdgeFrontParts[i]
		if frontEdge ~= nil then
			local p0 = edgeOrigin + rayDirs[i] * rayDists[i]
			local p1 = edgeOrigin + rayDirs[i + 1] * rayDists[i + 1]
			local cf, len = makeFlatBarOffset(p0, p1)
			frontEdge.Size = Vector3.new(CONE_EDGE_THICKNESS, 0.07, math.max(0.05, len))
			frontEdge.CFrame = cf
		end
	end

	if coneChevronLeftPart ~= nil and coneChevronRightPart ~= nil then
		local midIdx = math.floor(CONE_SLICE_COUNT * 0.5) + 1
		local dCenter = rayDists[midIdx]
		if dCenter < 4.5 then
			local hiddenCF = CFrame.new(edgeOrigin)
			coneChevronLeftPart.Size = Vector3.new(0.05, 0.05, 0.05)
			coneChevronLeftPart.CFrame = hiddenCF
			coneChevronRightPart.Size = Vector3.new(0.05, 0.05, 0.05)
			coneChevronRightPart.CFrame = hiddenCF
		else
			local chevY = floorY + 0.14
			local apexDist = math.min(range * 0.56, dCenter - 1.2)
			local baseDist = math.max(1.2, apexDist - math.min(range * 0.2, dCenter * 0.28))
			local wingHalf = math.min(3.6, dCenter * 0.25)
			local chevApex = Vector3.new(guardPos.X, chevY, guardPos.Z) + forward * apexDist
			local chevBase = Vector3.new(guardPos.X, chevY, guardPos.Z) + forward * baseDist
			local chevLeft = chevBase - right * wingHalf
			local chevRight = chevBase + right * wingHalf

			local lCF, lLen = makeFlatBarOffset(chevLeft, chevApex)
			coneChevronLeftPart.Size =
				Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, math.max(0.05, lLen))
			coneChevronLeftPart.CFrame = lCF

			local rCF, rLen = makeFlatBarOffset(chevRight, chevApex)
			coneChevronRightPart.Size =
				Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, math.max(0.05, rLen))
			coneChevronRightPart.CFrame = rCF
		end
	end
end

local function updateGuardTransforms()
	local root = guardRoot
	if root == nil then
		return
	end

	local rootCF = CFrame.lookAt(guardPos, guardPos + guardForward, Vector3.new(0, 1, 0))
	root.CFrame = rootCF

	local swing = if isMoving then math.sin(stridePhase) * STRIDE_ANGLE_RAD else 0
	for _, entry in partOffsets do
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

	updateVisionConeGeometry()
end

local function buildAlertBillboard(head: BasePart): BillboardGui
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

	alertBadgeFrame = badge
	alertExclamationLabel = exclaim
	alertStateLabel = stateLabel

	return billboard
end

local function buildVisionCone(model: Model)
	local coneModel = Instance.new("Model")
	coneModel.Name = "VisionCone"
	coneModel.Parent = model

	for i = 1, CONE_SLICE_COUNT do
		local slice = makeGuardWedge(
			`ConeSlice_{i}`,
			Vector3.new(CONE_THICKNESS, 1, 1),
			STATE_COLORS.Patrol,
			Enum.Material.Neon,
			coneModel,
			0.78
		)
		table.insert(coneSliceParts, slice)
		table.insert(coneMainParts, slice)
	end

	local leftEdge = makeGuardPart(
		"ConeEdgeLeft",
		Vector3.new(CONE_EDGE_THICKNESS, 0.07, 1),
		STATE_COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		Enum.PartType.Block,
		0.55,
		false
	)
	coneEdgeLeftPart = leftEdge
	table.insert(coneEdgeParts, leftEdge)

	local rightEdge = makeGuardPart(
		"ConeEdgeRight",
		Vector3.new(CONE_EDGE_THICKNESS, 0.07, 1),
		STATE_COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		Enum.PartType.Block,
		0.55,
		false
	)
	coneEdgeRightPart = rightEdge
	table.insert(coneEdgeParts, rightEdge)

	for i = 1, CONE_SLICE_COUNT do
		local frontEdge = makeGuardPart(
			`ConeEdgeFront_{i}`,
			Vector3.new(CONE_EDGE_THICKNESS, 0.07, 1),
			STATE_COLORS.Patrol,
			Enum.Material.Neon,
			coneModel,
			Enum.PartType.Block,
			0.55,
			false
		)
		table.insert(coneEdgeFrontParts, frontEdge)
		table.insert(coneEdgeParts, frontEdge)
	end

	local chevLeft = makeGuardPart(
		"ConeChevronLeft",
		Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, 1),
		STATE_COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		Enum.PartType.Block,
		0.88,
		false
	)
	coneChevronLeftPart = chevLeft
	table.insert(coneChevronParts, chevLeft)

	local chevRight = makeGuardPart(
		"ConeChevronRight",
		Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, 1),
		STATE_COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		Enum.PartType.Block,
		0.88,
		false
	)
	coneChevronRightPart = chevRight
	table.insert(coneChevronParts, chevRight)
end

local function clearGuardModel()
	if guardModel ~= nil then
		guardModel:Destroy()
		guardModel = nil
	end
	local stale = Workspace:FindFirstChild(GUARD_MODEL_NAME)
	if stale ~= nil then
		stale:Destroy()
	end
	guardRoot = nil
	alertBillboard = nil
	alertStateLabel = nil
	alertExclamationLabel = nil
	alertBadgeFrame = nil
	spotLight = nil
	flashlightLens = nil
	table.clear(coneMainParts)
	table.clear(coneEdgeParts)
	table.clear(coneChevronParts)
	table.clear(conePulseParts)
	table.clear(coneSliceParts)
	coneEdgeLeftPart = nil
	coneEdgeRightPart = nil
	table.clear(coneEdgeFrontParts)
	coneChevronLeftPart = nil
	coneChevronRightPart = nil
	table.clear(partOffsets)
end

local function spawnGuard()
	clearGuardModel()

	local model = Instance.new("Model")
	model.Name = GUARD_MODEL_NAME
	model:SetAttribute("GuardState", guardState)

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

	-- Legs (animated hip stride)
	local leftLeg =
		makeGuardPart("LeftLeg", Vector3.new(0.8, 1.8, 0.9), gearColor, Enum.Material.Fabric, model)
	registerOffset(leftLeg, CFrame.new(-0.5, -2.1, 0), "leftLeg")

	local rightLeg = makeGuardPart(
		"RightLeg",
		Vector3.new(0.8, 1.8, 0.9),
		gearColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(rightLeg, CFrame.new(0.5, -2.1, 0), "rightLeg")

	-- Torso & uniform accents
	local torso = makeGuardPart(
		"Torso",
		Vector3.new(2.1, 2.2, 1.1),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(torso, CFrame.new(0, -0.1, 0), nil)

	local belt = makeGuardPart(
		"Belt",
		Vector3.new(2.2, 0.3, 1.2),
		gearColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(belt, CFrame.new(0, -0.95, 0), nil)

	local badge = makeGuardPart(
		"ChestBadge",
		Vector3.new(0.42, 0.42, 0.12),
		brassColor,
		Enum.Material.Metal,
		model
	)
	registerOffset(badge, CFrame.new(0.55, 0.4, -0.56), nil)

	-- Left arm (swinging)
	local leftArm = makeGuardPart(
		"LeftArm",
		Vector3.new(0.7, 1.8, 0.7),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(leftArm, CFrame.new(-1.4, 0, 0), "leftArm")

	-- Right arm raised forward holding flashlight
	local rightArm = makeGuardPart(
		"RightArm",
		Vector3.new(0.7, 0.7, 1.7),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(rightArm, CFrame.new(1.4, 0.35, -0.65), nil)

	-- Flashlight body + glowing lens + forward SpotLight
	local flashlightBody = makeGuardPart(
		"FlashlightBody",
		Vector3.new(1.1, 0.42, 0.42),
		gearColor,
		Enum.Material.Metal,
		model,
		Enum.PartType.Cylinder
	)
	registerOffset(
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
	registerOffset(lens, CFrame.new(1.4, 0.35, -2.24), nil)
	flashlightLens = lens

	local light = Instance.new("SpotLight")
	light.Name = "GuardSpotLight"
	light.Face = Enum.NormalId.Front
	light.Range = ChapterConfig.GuardVisionRange
	light.Angle = math.min(120, ChapterConfig.GuardVisionHalfAngleDegrees * 2)
	light.Brightness = 2.6
	light.Color = STATE_COLORS.Patrol
	light.Shadows = true
	light.Parent = lens
	spotLight = light

	-- Head & peaked cap with visor pointing forward (-Z)
	local head = makeGuardPart(
		"Head",
		Vector3.new(1.4, 1.4, 1.4),
		skinColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(head, CFrame.new(0, 1.75, 0), nil)

	local sunglasses = makeGuardPart(
		"VisorEyes",
		Vector3.new(1.15, 0.28, 0.14),
		gearColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(sunglasses, CFrame.new(0, 1.85, -0.68), nil)

	local cap = makeGuardPart(
		"Cap",
		Vector3.new(1.56, 0.55, 1.62),
		uniformColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(cap, CFrame.new(0, 2.58, 0.05), nil)

	local capBand = makeGuardPart(
		"CapBand",
		Vector3.new(1.6, 0.18, 1.66),
		trimColor,
		Enum.Material.Fabric,
		model
	)
	registerOffset(capBand, CFrame.new(0, 2.38, 0.05), nil)

	local capVisor = makeGuardPart(
		"CapVisor",
		Vector3.new(1.46, 0.14, 0.78),
		gearColor,
		Enum.Material.SmoothPlastic,
		model
	)
	registerOffset(capVisor, CFrame.new(0, 2.32, -0.96), nil)

	alertBillboard = buildAlertBillboard(head)
	buildVisionCone(model)

	model.Parent = Workspace
	guardModel = model
	guardRoot = root

	updateGuardTransforms()
	applyServerVisualState(guardState)
end

local function broadcastGuardState(targetUserId: number?, telegraphSeconds: number?)
	local payload: GuardPayload = {
		state = guardState,
		position = guardPos,
		targetUserId = targetUserId,
		telegraphSeconds = telegraphSeconds,
	}
	Remotes.GetEvent(Remotes.Names.GuardStateChanged):FireAllClients(payload)
end

local function setState(
	nextState: Types.GuardState,
	targetUserId: number?,
	telegraphSeconds: number?
)
	guardState = nextState
	applyServerVisualState(nextState)
	broadcastGuardState(targetUserId, telegraphSeconds)
end

local function isPointInsideBounds(pos: Vector3, padding: number): boolean
	local bounds = corridorBoundsPart
	if bounds == nil then
		return false
	end
	local localPos = bounds.CFrame:PointToObjectSpace(pos)
	local half = bounds.Size * 0.5
	return math.abs(localPos.X) <= (half.X - padding)
		and math.abs(localPos.Y) <= half.Y
		and math.abs(localPos.Z) <= (half.Z - padding)
end

local function clampPositionToBounds(pos: Vector3): Vector3
	local bounds = corridorBoundsPart
	if bounds == nil then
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
	return Vector3.new(worldClamped.X, floorY + ROOT_HEIGHT, worldClamped.Z)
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

local function isValidChaseTarget(player: Player?, now: number): (boolean, BasePart?)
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
	if not isPointInsideBounds(root.Position, 0) then
		return false, nil
	end
	return true, root
end

local function hasLineOfSight(targetPos: Vector3, excludes: { Instance }): boolean
	local origin = Vector3.new(guardPos.X, floorY + 2.5, guardPos.Z)
	-- Aim slightly below the 4-stud cover crate height so crouching/standing behind crates hides players.
	local aimY = math.clamp(targetPos.Y, floorY + 1.0, floorY + 2.8)
	local goal = Vector3.new(targetPos.X, aimY, targetPos.Z)
	local direction = goal - origin
	if direction.Magnitude < 0.1 then
		return true
	end

	raycastParams.FilterDescendantsInstances = excludes
	local result = Workspace:Raycast(origin, direction, raycastParams)
	return result == nil
end

local function findVisibleTarget(now: number): Player?
	local visionRange = ChapterConfig.GuardVisionRange
	local cosHalfAngle = math.cos(math.rad(ChapterConfig.GuardVisionHalfAngleDegrees))
	local excludes = buildExcludeList()

	local bestPlayer: Player? = nil
	local bestDist = math.huge

	for _, player in RunStateService.GetActivePlayers() do
		local ok, root = isValidChaseTarget(player, now)
		if not ok or root == nil then
			continue
		end

		local toTarget = horizontalVector(root.Position - guardPos)
		local dist = toTarget.Magnitude
		if dist > visionRange or dist >= bestDist then
			continue
		end

		if dist > 0.25 then
			local dir = toTarget / dist
			if guardForward:Dot(dir) < cosHalfAngle then
				continue
			end
		end

		if hasLineOfSight(root.Position, excludes) then
			bestDist = dist
			bestPlayer = player
		end
	end

	return bestPlayer
end

local function findClosestTargetInBounds(now: number): Player?
	local bestPlayer: Player? = nil
	local bestDist = math.huge

	for _, player in RunStateService.GetActivePlayers() do
		local ok, root = isValidChaseTarget(player, now)
		if not ok or root == nil then
			continue
		end
		local dist = horizontalVector(root.Position - guardPos).Magnitude
		if dist < bestDist then
			bestDist = dist
			bestPlayer = player
		end
	end

	return bestPlayer
end

local function findNearestWaypointIndex(): number
	local bestIdx = 1
	local bestDist = math.huge
	for i, wp in patrolWaypoints do
		local d = horizontalVector(wp - guardPos).Magnitude
		if d < bestDist then
			bestDist = d
			bestIdx = i
		end
	end
	return bestIdx
end

local function turnToward(direction: Vector3, dt: number)
	local desired = flatUnit(direction, guardForward)
	local alpha = math.clamp(dt * TURN_LERP_SPEED, 0, 1)
	guardForward = flatUnit(guardForward:Lerp(desired, alpha), desired)
end

local function moveToward(
	targetPos: Vector3,
	speed: number,
	dt: number,
	clampBounds: boolean
): number
	local flatDiff = horizontalVector(targetPos - guardPos)
	local dist = flatDiff.Magnitude
	if dist < 1e-3 then
		return 0
	end

	local steerTarget = targetPos
	local navMinX = corridorMinX + WALL_PADDING
	local navMaxX = corridorMaxX - WALL_PADDING
	local navMinZ = corridorMinZ + WALL_PADDING
	local navMaxZ = corridorMaxZ - WALL_PADDING

	if clampBounds and #corridorObstacles > 0 then
		local sx, sz = GuardNavigation.ComputeSteeredTarget(
			guardPos.X,
			guardPos.Z,
			targetPos.X,
			targetPos.Z,
			corridorCenterX,
			navMinX,
			navMaxX,
			navMinZ,
			navMaxZ,
			corridorObstacles,
			GUARD_OBSTACLE_RADIUS,
			DETOUR_MARGIN
		)
		steerTarget = Vector3.new(sx, floorY + ROOT_HEIGHT, sz)
	end

	local steerDiff = horizontalVector(steerTarget - guardPos)
	local steerDist = steerDiff.Magnitude
	if steerDist < 1e-3 then
		return horizontalVector(targetPos - guardPos).Magnitude
	end

	local step = math.min(steerDist, speed * dt)
	local dir = steerDiff / steerDist
	local nextPos =
		Vector3.new(guardPos.X + dir.X * step, floorY + ROOT_HEIGHT, guardPos.Z + dir.Z * step)
	if clampBounds then
		nextPos = clampPositionToBounds(nextPos)
		if #corridorObstacles > 0 then
			local rx, rz = GuardNavigation.ResolveObstacleCollisions(
				nextPos.X,
				nextPos.Z,
				navMinX,
				navMaxX,
				navMinZ,
				navMaxZ,
				corridorObstacles,
				GUARD_OBSTACLE_RADIUS
			)
			nextPos = Vector3.new(rx, floorY + ROOT_HEIGHT, rz)
		end
	end

	local actualMove = horizontalVector(nextPos - guardPos).Magnitude
	guardPos = nextPos
	turnToward(dir, dt)
	if actualMove > 1e-4 then
		isMoving = true
		stridePhase += dt * STRIDE_FREQUENCY * (speed / math.max(ChapterConfig.GuardPatrolSpeed, 1))
	end
	return horizontalVector(targetPos - guardPos).Magnitude
end

local function advancePatrolWaypoint()
	if #patrolWaypoints <= 1 then
		return
	end
	local nextIdx = currentWaypointIndex + patrolDirection
	if nextIdx > #patrolWaypoints then
		patrolDirection = -1
		currentWaypointIndex = #patrolWaypoints - 1
		turnPauseTimer = PATROL_TURN_PAUSE_SECONDS
	elseif nextIdx < 1 then
		patrolDirection = 1
		currentWaypointIndex = 2
		turnPauseTimer = PATROL_TURN_PAUSE_SECONDS
	else
		currentWaypointIndex = nextIdx
	end
end

local function beginReturn()
	currentTarget = nil
	alertTimer = 0
	currentWaypointIndex = findNearestWaypointIndex()
	setState("Return", nil, 0)
end

local function resetGuard(broadcast: boolean)
	table.clear(captureDebounceUntil)
	currentTarget = nil
	alertTimer = 0
	turnPauseTimer = 0
	stridePhase = 0
	isMoving = false
	currentWaypointIndex = 1
	patrolDirection = 1
	guardState = "Patrol"

	if corridorBoundsPart == nil or corridorBoundsPart.Parent == nil or #patrolWaypoints == 0 then
		if not refreshLevelReferences() then
			warn("[GuardHazardService] Missing GuardCorridorBounds or GuardPatrolNode waypoints.")
			return
		end
	end

	guardPos = patrolWaypoints[1]
	if #patrolWaypoints >= 2 then
		guardForward = flatUnit(patrolWaypoints[2] - patrolWaypoints[1], Vector3.new(0, 0, -1))
	else
		guardForward = Vector3.new(0, 0, -1)
	end

	if guardModel == nil or guardModel.Parent == nil then
		spawnGuard()
	else
		updateGuardTransforms()
		applyServerVisualState("Patrol")
	end

	if broadcast then
		broadcastGuardState(nil, 0)
	end
end

local function tryCapturePlayers(now: number): Player?
	for _, player in RunStateService.GetActivePlayers() do
		local ok, root = isValidChaseTarget(player, now)
		if not ok or root == nil then
			continue
		end
		local hDist = horizontalVector(root.Position - guardPos).Magnitude
		local vDist = math.abs(root.Position.Y - guardPos.Y)
		if hDist <= CAPTURE_DISTANCE and vDist <= CAPTURE_MAX_VERTICAL_DIFF then
			captureDebounceUntil[player.UserId] = now + CAPTURE_DEBOUNCE_SECONDS
			RunStateService.RespawnPlayerAtCheckpoint(player, "CaughtByGuard")
			return player
		end
	end
	return nil
end

local function onHeartbeat(dt: number)
	if RunStateService.GetChapterId() ~= CHAPTER_NAME or RunStateService.GetPhase() ~= "Active" then
		if guardState ~= "Patrol" then
			resetGuard(true)
		end
		return
	end

	if guardModel == nil or guardModel.Parent == nil or corridorBoundsPart == nil then
		if not refreshLevelReferences() then
			return
		end
		resetGuard(true)
		return
	end

	local clampedDt = math.min(dt, 0.1)
	local now = os.clock()
	isMoving = false

	if guardState == "Patrol" then
		local detected = findVisibleTarget(now)
		if detected ~= nil then
			currentTarget = detected
			alertTimer = ChapterConfig.GuardTelegraphSeconds
			setState("Alert", detected.UserId, ChapterConfig.GuardTelegraphSeconds)
		elseif turnPauseTimer > 0 then
			turnPauseTimer -= clampedDt
			local wp = patrolWaypoints[currentWaypointIndex]
			if wp ~= nil then
				turnToward(wp - guardPos, clampedDt)
			end
		else
			local wp = patrolWaypoints[currentWaypointIndex]
			if wp ~= nil then
				local remaining = moveToward(wp, ChapterConfig.GuardPatrolSpeed, clampedDt, true)
				if remaining <= WAYPOINT_REACH_EPSILON then
					advancePatrolWaypoint()
				end
			end
		end
	elseif guardState == "Alert" then
		alertTimer -= clampedDt
		local ok, targetRoot = isValidChaseTarget(currentTarget, now)
		if ok and targetRoot ~= nil then
			turnToward(targetRoot.Position - guardPos, clampedDt)
		end

		if alertTimer <= 0 then
			if ok and currentTarget ~= nil then
				setState("Chase", currentTarget.UserId, 0)
			else
				local fallback = findClosestTargetInBounds(now)
				if fallback ~= nil then
					currentTarget = fallback
					setState("Chase", fallback.UserId, 0)
				else
					beginReturn()
				end
			end
		end
	elseif guardState == "Chase" then
		local ok, targetRoot = isValidChaseTarget(currentTarget, now)
		if not ok or targetRoot == nil then
			local nextTarget = findClosestTargetInBounds(now)
			if nextTarget ~= nil then
				currentTarget = nextTarget
				setState("Chase", nextTarget.UserId, 0)
				ok, targetRoot = isValidChaseTarget(currentTarget, now)
			else
				beginReturn()
				updateGuardTransforms()
				return
			end
		end

		if ok and targetRoot ~= nil then
			local clampedGoal = clampPositionToBounds(targetRoot.Position)
			moveToward(clampedGoal, ChapterConfig.GuardChaseSpeed, clampedDt, true)

			local captured = tryCapturePlayers(now)
			if captured ~= nil then
				local remainingTarget = findClosestTargetInBounds(now)
				if remainingTarget ~= nil then
					currentTarget = remainingTarget
					setState("Chase", remainingTarget.UserId, 0)
				else
					beginReturn()
				end
			end
		end
	elseif guardState == "Return" then
		local detected = findVisibleTarget(now)
		if detected ~= nil then
			currentTarget = detected
			alertTimer = ChapterConfig.GuardTelegraphSeconds
			setState("Alert", detected.UserId, ChapterConfig.GuardTelegraphSeconds)
		else
			local wp = patrolWaypoints[currentWaypointIndex]
			if wp == nil then
				currentWaypointIndex = 1
				setState("Patrol", nil, 0)
			else
				local remaining = moveToward(
					wp,
					ChapterConfig.GuardPatrolSpeed * RETURN_SPEED_MULTIPLIER,
					clampedDt,
					true
				)
				if remaining <= WAYPOINT_REACH_EPSILON then
					setState("Patrol", nil, 0)
				end
			end
		end
	end

	updateGuardTransforms()
end

function GuardHazardService.Init()
	-- Nothing required before LevelsLoaded; bindings & NPC spawn happen in Start().
end

function GuardHazardService.Start()
	if started then
		return
	end
	started = true

	if refreshLevelReferences() then
		resetGuard(true)
	else
		warn(
			"[GuardHazardService] GuardCorridorBounds or GuardPatrolNode not found at Start; will retry on Heartbeat."
		)
	end

	if runResetConn == nil then
		runResetConn = RunStateService.OnRunReset:Connect(
			function(_runId: number, _chapterId: Types.ChapterId)
				resetGuard(true)
			end
		)
	end

	if playerRemovingConn == nil then
		playerRemovingConn = Players.PlayerRemoving:Connect(function(player: Player)
			captureDebounceUntil[player.UserId] = nil
			if currentTarget == player then
				currentTarget = nil
			end
		end)
	end

	if heartbeatConn == nil then
		heartbeatConn = RunService.Heartbeat:Connect(onHeartbeat)
	end
end

return GuardHazardService
