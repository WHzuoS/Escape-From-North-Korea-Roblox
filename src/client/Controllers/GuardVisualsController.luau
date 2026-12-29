--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local GuardNavigation = require(Shared:WaitForChild("GuardNavigation"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local CueController = require(script.Parent:WaitForChild("CueController"))

type GuardPayload = {
	guardId: string?,
	state: Types.GuardState,
	position: Vector3?,
	targetUserId: number?,
	telegraphSeconds: number?,
}

type GuardRefs = {
	model: Model,
	rootPart: BasePart?,
	billboard: BillboardGui?,
	pulseScale: UIScale?,
	badgeFrame: Frame?,
	badgeStroke: UIStroke?,
	exclamationLabel: TextLabel?,
	pillStroke: UIStroke?,
	stateLabel: TextLabel?,
	spotLight: SpotLight?,
	flashlightLens: BasePart?,
}

type GuardConeRefs = {
	model: Model,
	mainParts: { BasePart },
	edgeParts: { BasePart },
	chevronParts: { BasePart },
	pulseParts: { BasePart },
	sliceInnerParts: { WedgePart },
	sliceOuterParts: { WedgePart },
	edgeLeftPart: BasePart,
	edgeRightPart: BasePart,
	edgeFrontParts: { BasePart },
	chevronLeftPart: BasePart,
	chevronRightPart: BasePart,
}

type GuardVisualEntry = {
	guardId: string,
	refs: GuardRefs,
	cone: GuardConeRefs,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	minY: number,
	maxY: number,
	floorY: number,
	obstacles: { GuardNavigation.ObstacleBox },
	hasBounds: boolean,
	coneVisible: boolean,
	coneDirty: boolean,
	lastRootPos: Vector3,
	lastRootLook: Vector3,
	state: Types.GuardState,
	stateEnteredAt: number,
	activeTweens: { Tween },
	destroyingConn: RBXScriptConnection?,
}

local GuardVisualsController = {
	Priority = 40,
}

local DEFAULT_GUARD_ID = "CorridorGuard"
local CONES_FOLDER_NAME = "ClientGuardVisionCones"
local LASER_VISUALS_FOLDER_NAME = "ClientLaserVisuals"
local CONE_MAX_HORIZ_DIST = 150
local CONE_MAX_VERT_DIST = 65
local CONE_THICKNESS = 0.05
local CONE_EDGE_THICKNESS = 0.22
local CONE_CHEVRON_THICKNESS = 0.34
local CONE_SLICE_COUNT = 18
local CONE_WALL_INSET = 0.15
local PARKED_WEDGE_CFRAME = CFrame.new(0, -5000, 0)
local PARKED_WEDGE_SIZE = Vector3.new(0.05, 0.05, 0.05)

local COLORS = {
	Patrol = Color3.fromRGB(255, 224, 130),
	Alert = Color3.fromRGB(255, 175, 20),
	AlertAccent = Color3.fromRGB(255, 245, 190),
	Chase = Color3.fromRGB(240, 56, 56),
	ChaseAccent = Color3.fromRGB(255, 255, 255),
	Return = Color3.fromRGB(215, 195, 145),
}

local initialized = false
local started = false

local remoteConn: RBXScriptConnection? = nil
local renderConn: RBXScriptConnection? = nil
local tagAddedConn: RBXScriptConnection? = nil
local tagRemovedConn: RBXScriptConnection? = nil
local childAddedConn: RBXScriptConnection? = nil

local conesFolder: Folder? = nil
local guardsById: { [string]: GuardVisualEntry } = {}
local entriesByModel: { [Model]: GuardVisualEntry } = {}
local pendingStateById: { [string]: Types.GuardState } = {}

local coneRaycastParams = RaycastParams.new()
coneRaycastParams.FilterType = Enum.RaycastFilterType.Exclude
coneRaycastParams.RespectCanCollide = true

local function ensureConesFolder(): Folder
	if conesFolder ~= nil and conesFolder.Parent == Workspace then
		return conesFolder
	end
	local existing = Workspace:FindFirstChild(CONES_FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		conesFolder = existing
		return existing
	end
	if existing ~= nil then
		existing:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = CONES_FOLDER_NAME
	folder.Parent = Workspace
	conesFolder = folder
	return folder
end

local function flatUnit(v: Vector3, fallback: Vector3): Vector3
	local h = Vector3.new(v.X, 0, v.Z)
	local mag = h.Magnitude
	if mag < 1e-4 then
		return fallback
	end
	return h / mag
end

local function makeFlatBarOffset(startPos: Vector3, endPos: Vector3): (CFrame, number)
	local mid = (startPos + endPos) * 0.5
	local diff = endPos - startPos
	local len = diff.Magnitude
	local dir = diff / math.max(len, 1e-4)
	return CFrame.lookAt(mid, mid + dir, Vector3.yAxis), len
end

local function placeHorizontalRightTriangle(
	wedge: WedgePart,
	rightCorner: Vector3,
	legZEnd: Vector3,
	legYEnd: Vector3,
	thickness: number
)
	local legZVec = rightCorner - legZEnd
	local legYVec = legYEnd - rightCorner
	local sz = legZVec.Magnitude
	local sy = legYVec.Magnitude
	if sz < 0.05 or sy < 0.05 then
		wedge.Size = PARKED_WEDGE_SIZE
		wedge.CFrame = PARKED_WEDGE_CFRAME
		return
	end
	local zAxis = legZVec / sz
	local yAxis = legYVec / sy
	local xAxis = yAxis:Cross(zAxis)
	local center = (legZEnd + legYEnd) * 0.5
	wedge.Size = Vector3.new(thickness, sy, sz)
	wedge.CFrame = CFrame.fromMatrix(center, xAxis, yAxis, zAxis)
end

local function makeConePart(
	name: string,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	parent: Instance,
	transparency: number
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = transparency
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

local function makeConeWedge(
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

local function buildClientVisionCone(guardId: string): GuardConeRefs
	local coneModel = Instance.new("Model")
	coneModel.Name = `VisionCone_{guardId}`

	local mainParts: { BasePart } = {}
	local edgeParts: { BasePart } = {}
	local chevronParts: { BasePart } = {}
	local pulseParts: { BasePart } = {}
	local sliceInnerParts: { WedgePart } = {}
	local sliceOuterParts: { WedgePart } = {}
	local edgeFrontParts: { BasePart } = {}

	for i = 1, CONE_SLICE_COUNT do
		local sliceInner = makeConeWedge(
			`ConeSlice_{i}_A`,
			Vector3.new(CONE_THICKNESS, 1, 1),
			COLORS.Patrol,
			Enum.Material.SmoothPlastic,
			coneModel,
			0.72
		)
		local sliceOuter = makeConeWedge(
			`ConeSlice_{i}_B`,
			Vector3.new(CONE_THICKNESS, 1, 1),
			COLORS.Patrol,
			Enum.Material.SmoothPlastic,
			coneModel,
			0.72
		)
		sliceInner.CFrame = PARKED_WEDGE_CFRAME
		sliceOuter.CFrame = PARKED_WEDGE_CFRAME
		table.insert(sliceInnerParts, sliceInner)
		table.insert(sliceOuterParts, sliceOuter)
		table.insert(mainParts, sliceInner)
		table.insert(mainParts, sliceOuter)
	end

	local leftEdge = makeConePart(
		"ConeEdgeLeft",
		Vector3.new(CONE_EDGE_THICKNESS, 0.07, 1),
		COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		0.55
	)
	leftEdge.CFrame = PARKED_WEDGE_CFRAME
	table.insert(edgeParts, leftEdge)

	local rightEdge = makeConePart(
		"ConeEdgeRight",
		Vector3.new(CONE_EDGE_THICKNESS, 0.07, 1),
		COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		0.55
	)
	rightEdge.CFrame = PARKED_WEDGE_CFRAME
	table.insert(edgeParts, rightEdge)

	for i = 1, CONE_SLICE_COUNT do
		local frontEdge = makeConePart(
			`ConeEdgeFront_{i}`,
			Vector3.new(CONE_EDGE_THICKNESS, 0.07, 1),
			COLORS.Patrol,
			Enum.Material.Neon,
			coneModel,
			0.55
		)
		frontEdge.CFrame = PARKED_WEDGE_CFRAME
		table.insert(edgeFrontParts, frontEdge)
		table.insert(edgeParts, frontEdge)
	end

	local chevLeft = makeConePart(
		"ConeChevronLeft",
		Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, 1),
		COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		0.88
	)
	chevLeft.CFrame = PARKED_WEDGE_CFRAME
	table.insert(chevronParts, chevLeft)

	local chevRight = makeConePart(
		"ConeChevronRight",
		Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, 1),
		COLORS.Patrol,
		Enum.Material.Neon,
		coneModel,
		0.88
	)
	chevRight.CFrame = PARKED_WEDGE_CFRAME
	table.insert(chevronParts, chevRight)

	return {
		model = coneModel,
		mainParts = mainParts,
		edgeParts = edgeParts,
		chevronParts = chevronParts,
		pulseParts = pulseParts,
		sliceInnerParts = sliceInnerParts,
		sliceOuterParts = sliceOuterParts,
		edgeLeftPart = leftEdge,
		edgeRightPart = rightEdge,
		edgeFrontParts = edgeFrontParts,
		chevronLeftPart = chevLeft,
		chevronRightPart = chevRight,
	}
end

local function findGuardBoundsPart(guardId: string): BasePart?
	for _, inst in CollectionService:GetTagged(Tags.Names.GuardCorridorBounds) do
		if not inst:IsA("BasePart") then
			continue
		end
		local attr = inst:GetAttribute(Tags.Attributes.GuardId)
		local resolved = if type(attr) == "string" and attr ~= "" then attr else DEFAULT_GUARD_ID
		if resolved == guardId then
			return inst
		end
	end
	return nil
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

local function collectObstaclesForGuard(
	boundsPart: BasePart?,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	minY: number,
	maxY: number
): { GuardNavigation.ObstacleBox }
	local combined: { GuardNavigation.VerticalObstacleBox } = {}
	local seenParts: { [Instance]: boolean } = {}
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

	local rawList: { GuardNavigation.VerticalObstacleBox } = {}
	for _, inst in CollectionService:GetTagged(Tags.Names.GuardObstacle) do
		local chapterAttr = inst:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= nil and chapterAttr ~= ChapterConfig.Chapters.Chapter1 then
			continue
		end
		if inst:IsA("BasePart") then
			addObstacleFromPart(inst, seenParts, rawList)
		elseif inst:IsA("Model") then
			for _, desc in inst:GetDescendants() do
				if desc:IsA("BasePart") then
					addObstacleFromPart(desc, seenParts, rawList)
				end
			end
		end
	end
	for _, box in rawList do
		pushIfOverlaps(box)
	end

	if boundsPart ~= nil and boundsPart.Parent ~= nil then
		for _, child in boundsPart.Parent:GetChildren() do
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

local function refreshEntryBounds(entry: GuardVisualEntry)
	local model = entry.refs.model
	local minXAttr = model:GetAttribute("GuardMinX")
	local maxXAttr = model:GetAttribute("GuardMaxX")
	local minZAttr = model:GetAttribute("GuardMinZ")
	local maxZAttr = model:GetAttribute("GuardMaxZ")
	local minYAttr = model:GetAttribute("GuardMinY")
	local maxYAttr = model:GetAttribute("GuardMaxY")
	local floorYAttr = model:GetAttribute("GuardFloorY")

	local boundsPart = findGuardBoundsPart(entry.guardId)
	if
		type(minXAttr) == "number"
		and type(maxXAttr) == "number"
		and type(minZAttr) == "number"
		and type(maxZAttr) == "number"
		and type(minYAttr) == "number"
		and type(maxYAttr) == "number"
		and type(floorYAttr) == "number"
	then
		entry.minX = minXAttr
		entry.maxX = maxXAttr
		entry.minZ = minZAttr
		entry.maxZ = maxZAttr
		entry.minY = minYAttr
		entry.maxY = maxYAttr
		entry.floorY = floorYAttr
		entry.hasBounds = true
	elseif boundsPart ~= nil then
		entry.minX = boundsPart.Position.X - boundsPart.Size.X * 0.5
		entry.maxX = boundsPart.Position.X + boundsPart.Size.X * 0.5
		entry.minZ = boundsPart.Position.Z - boundsPart.Size.Z * 0.5
		entry.maxZ = boundsPart.Position.Z + boundsPart.Size.Z * 0.5
		entry.floorY = boundsPart.Position.Y - boundsPart.Size.Y * 0.5
		entry.minY = entry.floorY
		entry.maxY = boundsPart.Position.Y + boundsPart.Size.Y * 0.5
		entry.hasBounds = true
	else
		return
	end

	entry.obstacles = collectObstaclesForGuard(
		boundsPart,
		entry.minX,
		entry.maxX,
		entry.minZ,
		entry.maxZ,
		entry.minY,
		entry.maxY
	)
end

local function buildConeExcludeList(): { Instance }
	local excludes: { Instance } = {}
	for _, entry in guardsById do
		if entry.refs.model.Parent ~= nil then
			table.insert(excludes, entry.refs.model)
		end
	end
	if conesFolder ~= nil then
		table.insert(excludes, conesFolder)
	end
	local laserFolder = Workspace:FindFirstChild(LASER_VISUALS_FOLDER_NAME)
	if laserFolder ~= nil then
		table.insert(excludes, laserFolder)
	end
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			table.insert(excludes, player.Character)
		end
	end
	return excludes
end

local function updateClientVisionCone(entry: GuardVisualEntry, rootPos: Vector3, rootLook: Vector3)
	local cone = entry.cone
	local range = ChapterConfig.GuardVisionRange
	local halfAngleRad = math.rad(ChapterConfig.GuardVisionHalfAngleDegrees)
	local sliceStepRad = (2 * halfAngleRad) / CONE_SLICE_COUNT

	local forward = flatUnit(rootLook, Vector3.new(0, 0, -1))
	local right = flatUnit(forward:Cross(Vector3.yAxis), Vector3.new(1, 0, 0))
	local floorY = if entry.hasBounds then entry.floorY else rootPos.Y - 3.0
	local tipPos = Vector3.new(rootPos.X, floorY + 0.03, rootPos.Z)
	local edgeY = floorY + 0.12
	local edgeOrigin = Vector3.new(rootPos.X, edgeY, rootPos.Z)
	local rayOrigin = Vector3.new(rootPos.X, floorY + 1.8, rootPos.Z)

	coneRaycastParams.FilterDescendantsInstances = buildConeExcludeList()

	local rayDirs: { Vector3 } = table.create(CONE_SLICE_COUNT + 1)
	local rayDists: { number } = table.create(CONE_SLICE_COUNT + 1)

	for k = 0, CONE_SLICE_COUNT do
		local angle = -halfAngleRad + k * sliceStepRad
		local dir = flatUnit(forward * math.cos(angle) + right * math.sin(angle), forward)
		local dist = range

		if entry.hasBounds then
			dist = GuardNavigation.RayDistanceToInteriorBounds(
				rayOrigin.X,
				rayOrigin.Z,
				dir.X,
				dir.Z,
				range,
				entry.minX,
				entry.maxX,
				entry.minZ,
				entry.maxZ
			)
			for _, box in entry.obstacles do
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
		end

		if dist > 0.05 then
			local hit = Workspace:Raycast(rayOrigin, dir * dist, coneRaycastParams)
			if hit ~= nil and hit.Distance < dist then
				dist = hit.Distance
			end
		end

		rayDirs[k + 1] = dir
		rayDists[k + 1] = math.max(0.15, dist - CONE_WALL_INSET)
	end

	local cosStep = math.cos(sliceStepRad)
	for i = 1, CONE_SLICE_COUNT do
		local innerWedge = cone.sliceInnerParts[i]
		local outerWedge = cone.sliceOuterParts[i]
		local d0 = rayDists[i]
		local d1 = rayDists[i + 1]
		local dir0 = rayDirs[i]
		local dir1 = rayDirs[i + 1]
		local p0 = tipPos + dir0 * d0
		local p1 = tipPos + dir1 * d1

		if d0 <= d1 then
			local foot = tipPos + dir1 * (d0 * cosStep)
			placeHorizontalRightTriangle(innerWedge, foot, tipPos, p0, CONE_THICKNESS)
			placeHorizontalRightTriangle(outerWedge, foot, p1, p0, CONE_THICKNESS)
		else
			local foot = tipPos + dir0 * (d1 * cosStep)
			placeHorizontalRightTriangle(innerWedge, foot, tipPos, p1, CONE_THICKNESS)
			placeHorizontalRightTriangle(outerWedge, foot, p0, p1, CONE_THICKNESS)
		end
	end

	local leftTip = edgeOrigin + rayDirs[1] * rayDists[1]
	local rightTip = edgeOrigin + rayDirs[CONE_SLICE_COUNT + 1] * rayDists[CONE_SLICE_COUNT + 1]
	local leftCF, leftLen = makeFlatBarOffset(edgeOrigin, leftTip)
	cone.edgeLeftPart.Size = Vector3.new(CONE_EDGE_THICKNESS, 0.07, math.max(0.05, leftLen))
	cone.edgeLeftPart.CFrame = leftCF
	local rightCF, rightLen = makeFlatBarOffset(edgeOrigin, rightTip)
	cone.edgeRightPart.Size = Vector3.new(CONE_EDGE_THICKNESS, 0.07, math.max(0.05, rightLen))
	cone.edgeRightPart.CFrame = rightCF

	for i = 1, CONE_SLICE_COUNT do
		local frontEdge = cone.edgeFrontParts[i]
		local p0 = edgeOrigin + rayDirs[i] * rayDists[i]
		local p1 = edgeOrigin + rayDirs[i + 1] * rayDists[i + 1]
		local cf, len = makeFlatBarOffset(p0, p1)
		frontEdge.Size = Vector3.new(CONE_EDGE_THICKNESS, 0.07, math.max(0.05, len))
		frontEdge.CFrame = cf
	end

	local midIdx = math.floor(CONE_SLICE_COUNT * 0.5) + 1
	local dCenter = rayDists[midIdx]
	if dCenter < 4.5 then
		cone.chevronLeftPart.Size = PARKED_WEDGE_SIZE
		cone.chevronLeftPart.CFrame = PARKED_WEDGE_CFRAME
		cone.chevronRightPart.Size = PARKED_WEDGE_SIZE
		cone.chevronRightPart.CFrame = PARKED_WEDGE_CFRAME
	else
		local chevY = floorY + 0.14
		local apexDist = math.min(range * 0.56, dCenter - 1.2)
		local baseDist = math.max(1.2, apexDist - math.min(range * 0.2, dCenter * 0.28))
		local wingHalf = math.min(3.6, dCenter * 0.25)
		local chevApex = Vector3.new(rootPos.X, chevY, rootPos.Z) + forward * apexDist
		local chevBase = Vector3.new(rootPos.X, chevY, rootPos.Z) + forward * baseDist
		local chevLeft = chevBase - right * wingHalf
		local chevRight = chevBase + right * wingHalf

		local halfAngle = math.atan2(wingHalf, math.max(0.1, apexDist - baseDist))
		local trim = (CONE_CHEVRON_THICKNESS * 0.5) / math.max(0.25, math.tan(halfAngle))
		local lVec = chevApex - chevLeft
		local rVec = chevApex - chevRight
		local lDir = lVec / math.max(lVec.Magnitude, 1e-4)
		local rDir = rVec / math.max(rVec.Magnitude, 1e-4)
		local lEnd = chevApex - lDir * math.min(trim, lVec.Magnitude * 0.35)
		local rEnd = chevApex - rDir * math.min(trim, rVec.Magnitude * 0.35)

		local lCF, lLen = makeFlatBarOffset(chevLeft, lEnd)
		cone.chevronLeftPart.Size = Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, math.max(0.05, lLen))
		cone.chevronLeftPart.CFrame = lCF

		local rCF, rLen = makeFlatBarOffset(chevRight, rEnd)
		cone.chevronRightPart.Size = Vector3.new(CONE_CHEVRON_THICKNESS, 0.09, math.max(0.05, rLen))
		cone.chevronRightPart.CFrame = rCF
	end
end

local function isValidGuardState(value: any): boolean
	return value == "Patrol" or value == "Alert" or value == "Chase" or value == "Return"
end

local function resolveGuardId(model: Model): string
	local attr = model:GetAttribute(Tags.Attributes.GuardId)
	if type(attr) == "string" and attr ~= "" then
		return attr
	end
	return DEFAULT_GUARD_ID
end

local function cancelEntryTweens(entry: GuardVisualEntry)
	for _, tween in entry.activeTweens do
		tween:Cancel()
	end
	table.clear(entry.activeTweens)
end

local function trackTween(entry: GuardVisualEntry, tween: Tween): Tween
	table.insert(entry.activeTweens, tween)
	return tween
end

local function unbindGuardEntry(entry: GuardVisualEntry)
	if entry.destroyingConn ~= nil then
		entry.destroyingConn:Disconnect()
		entry.destroyingConn = nil
	end
	cancelEntryTweens(entry)
	entry.cone.model:Destroy()
	if guardsById[entry.guardId] == entry then
		guardsById[entry.guardId] = nil
	end
	entriesByModel[entry.refs.model] = nil
end

local function setPartsStyle(parts: { BasePart }, color: Color3, transparency: number)
	for _, part in parts do
		part.Color = color
		part.Transparency = transparency
	end
end

local function applyStateVisuals(entry: GuardVisualEntry, state: Types.GuardState, playCue: boolean)
	entry.state = state
	entry.stateEnteredAt = os.clock()
	cancelEntryTweens(entry)

	if playCue and state == "Alert" then
		CueController.PlayCue("GuardAlert")
	end

	local refs = entry.refs
	if refs.model.Parent == nil then
		return
	end

	if state == "Alert" then
		if refs.billboard ~= nil then
			refs.billboard.Enabled = true
		end
		if refs.badgeFrame ~= nil then
			refs.badgeFrame.BackgroundColor3 = COLORS.Alert
		end
		if refs.badgeStroke ~= nil then
			refs.badgeStroke.Color = Color3.fromRGB(20, 22, 28)
		end
		if refs.exclamationLabel ~= nil then
			refs.exclamationLabel.Text = "!"
			refs.exclamationLabel.TextColor3 = Color3.fromRGB(20, 22, 28)
		end
		if refs.pillStroke ~= nil then
			refs.pillStroke.Color = COLORS.Alert
		end
		if refs.stateLabel ~= nil then
			refs.stateLabel.Text = "ALERT"
		end
		if refs.pulseScale ~= nil then
			refs.pulseScale.Scale = 1.45
			trackTween(
				entry,
				TweenService:Create(
					refs.pulseScale,
					TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = 1.05 }
				)
			):Play()
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Alert
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Alert
			refs.spotLight.Brightness = 6.2
		end

		setPartsStyle(entry.cone.mainParts, COLORS.Alert, 0.52)
		setPartsStyle(entry.cone.edgeParts, COLORS.AlertAccent, 0.15)
		setPartsStyle(entry.cone.chevronParts, COLORS.AlertAccent, 0.25)
		setPartsStyle(entry.cone.pulseParts, COLORS.Alert, 0.52)
	elseif state == "Chase" then
		if refs.billboard ~= nil then
			refs.billboard.Enabled = true
		end
		if refs.badgeFrame ~= nil then
			refs.badgeFrame.BackgroundColor3 = COLORS.Chase
		end
		if refs.badgeStroke ~= nil then
			refs.badgeStroke.Color = COLORS.ChaseAccent
		end
		if refs.exclamationLabel ~= nil then
			refs.exclamationLabel.Text = "!!"
			refs.exclamationLabel.TextColor3 = COLORS.ChaseAccent
		end
		if refs.pillStroke ~= nil then
			refs.pillStroke.Color = COLORS.Chase
		end
		if refs.stateLabel ~= nil then
			refs.stateLabel.Text = "CHASE"
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Chase
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Chase
			refs.spotLight.Brightness = 5.8
		end

		setPartsStyle(entry.cone.mainParts, COLORS.Chase, 0.54)
		setPartsStyle(entry.cone.edgeParts, COLORS.ChaseAccent, 0.06)
		setPartsStyle(entry.cone.chevronParts, COLORS.ChaseAccent, 0.04)
		setPartsStyle(entry.cone.pulseParts, COLORS.Chase, 0.62)
	elseif state == "Return" then
		if refs.billboard ~= nil then
			refs.billboard.Enabled = false
		end
		if refs.pulseScale ~= nil then
			refs.pulseScale.Scale = 1
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Return
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Return
			refs.spotLight.Brightness = 2.2
		end

		setPartsStyle(entry.cone.mainParts, COLORS.Return, 0.80)
		setPartsStyle(entry.cone.edgeParts, COLORS.Return, 0.65)
		setPartsStyle(entry.cone.chevronParts, COLORS.Return, 1)
		setPartsStyle(entry.cone.pulseParts, COLORS.Return, 1)
	else
		-- Patrol
		if refs.billboard ~= nil then
			refs.billboard.Enabled = false
		end
		if refs.pulseScale ~= nil then
			refs.pulseScale.Scale = 1
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Patrol
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Patrol
			refs.spotLight.Brightness = 2.6
		end

		setPartsStyle(entry.cone.mainParts, COLORS.Patrol, 0.72)
		setPartsStyle(entry.cone.edgeParts, COLORS.Patrol, 0.55)
		setPartsStyle(entry.cone.chevronParts, COLORS.Patrol, 0.88)
		setPartsStyle(entry.cone.pulseParts, COLORS.Patrol, 1)
	end
end

local function buildGuardRefs(model: Model): GuardRefs
	local head = model:FindFirstChild("Head")
	local billboard: BillboardGui? = nil
	local pulseScale: UIScale? = nil
	local badgeFrame: Frame? = nil
	local badgeStroke: UIStroke? = nil
	local exclamationLabel: TextLabel? = nil
	local pillStroke: UIStroke? = nil
	local stateLabel: TextLabel? = nil

	if head ~= nil then
		local foundGui = head:FindFirstChild("AlertBillboard")
		if foundGui ~= nil and foundGui:IsA("BillboardGui") then
			billboard = foundGui
			local container = foundGui:FindFirstChild("Container")
			if container ~= nil then
				local foundScale = container:FindFirstChild("PulseScale")
				if foundScale ~= nil and foundScale:IsA("UIScale") then
					pulseScale = foundScale
				end
				local foundBadge = container:FindFirstChild("BadgeFrame")
				if foundBadge ~= nil and foundBadge:IsA("Frame") then
					badgeFrame = foundBadge
					local foundBadgeStroke = foundBadge:FindFirstChild("BadgeStroke")
					if foundBadgeStroke ~= nil and foundBadgeStroke:IsA("UIStroke") then
						badgeStroke = foundBadgeStroke
					end
				end
				local foundExclaim = container:FindFirstChild("ExclamationLabel")
				if foundExclaim ~= nil and foundExclaim:IsA("TextLabel") then
					exclamationLabel = foundExclaim
				end
				local foundPill = container:FindFirstChild("StatePill")
				if foundPill ~= nil then
					local foundPillStroke = foundPill:FindFirstChild("PillStroke")
					if foundPillStroke ~= nil and foundPillStroke:IsA("UIStroke") then
						pillStroke = foundPillStroke
					end
					local foundStateLabel = foundPill:FindFirstChild("StateLabel")
					if foundStateLabel ~= nil and foundStateLabel:IsA("TextLabel") then
						stateLabel = foundStateLabel
					end
				end
			end
		end
	end

	local flashlightLensInst = model:FindFirstChild("FlashlightLens")
	local flashlightLens = if flashlightLensInst ~= nil and flashlightLensInst:IsA("BasePart")
		then flashlightLensInst
		else nil
	local spotLight: SpotLight? = nil
	if flashlightLens ~= nil then
		local foundLight = flashlightLens:FindFirstChild("GuardSpotLight")
		if foundLight ~= nil and foundLight:IsA("SpotLight") then
			spotLight = foundLight
		end
	end

	local rootInst = model:FindFirstChild("HumanoidRootPart")
	local rootPart = if rootInst ~= nil and rootInst:IsA("BasePart")
		then rootInst
		else model.PrimaryPart

	return {
		model = model,
		rootPart = rootPart,
		billboard = billboard,
		pulseScale = pulseScale,
		badgeFrame = badgeFrame,
		badgeStroke = badgeStroke,
		exclamationLabel = exclamationLabel,
		pillStroke = pillStroke,
		stateLabel = stateLabel,
		spotLight = spotLight,
		flashlightLens = flashlightLens,
	}
end

local function bindGuardModel(model: Model): GuardVisualEntry
	local existingEntry = entriesByModel[model]
	if existingEntry ~= nil then
		return existingEntry
	end

	local guardId = resolveGuardId(model)
	local previous = guardsById[guardId]
	if previous ~= nil and previous.refs.model ~= model then
		unbindGuardEntry(previous)
	end

	local entry: GuardVisualEntry = {
		guardId = guardId,
		refs = buildGuardRefs(model),
		cone = buildClientVisionCone(guardId),
		minX = 0,
		maxX = 0,
		minZ = 0,
		maxZ = 0,
		minY = 0,
		maxY = 0,
		floorY = 0,
		obstacles = {},
		hasBounds = false,
		coneVisible = false,
		coneDirty = true,
		lastRootPos = Vector3.new(0, -1e6, 0),
		lastRootLook = Vector3.new(0, 0, -1),
		state = "Patrol",
		stateEnteredAt = os.clock(),
		activeTweens = {},
		destroyingConn = nil,
	}

	refreshEntryBounds(entry)

	entry.destroyingConn = model.Destroying:Connect(function()
		unbindGuardEntry(entry)
	end)

	guardsById[guardId] = entry
	entriesByModel[model] = entry

	local initialState: Types.GuardState = "Patrol"
	local pending = pendingStateById[guardId]
	if pending ~= nil then
		initialState = pending
		pendingStateById[guardId] = nil
	else
		local attr = model:GetAttribute("GuardState")
		if isValidGuardState(attr) then
			initialState = attr :: Types.GuardState
		end
	end
	applyStateVisuals(entry, initialState, false)

	return entry
end

local function bindGuardInstance(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	-- Defer one frame so replicated descendants (Head, VisionCone, SpotLight) are attached.
	task.defer(function()
		if inst.Parent ~= nil and inst:IsA("Model") then
			bindGuardModel(inst)
		end
	end)
end

local function unbindGuardInstance(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local entry = entriesByModel[inst]
	if entry ~= nil then
		unbindGuardEntry(entry)
	end
end

local function getViewerPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		return camera.CFrame.Position
	end
	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil and localPlayer.Character ~= nil then
		local root = localPlayer.Character:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			return root.Position
		end
	end
	return nil
end

local function onRenderStepped(_dt: number)
	local viewerPos = getViewerPosition()
	local now = os.clock()
	for _, entry in guardsById do
		local refs = entry.refs
		if refs.model.Parent == nil then
			continue
		end

		local rootPart = refs.rootPart
		if rootPart == nil or rootPart.Parent == nil then
			local found = refs.model:FindFirstChild("HumanoidRootPart")
			if found ~= nil and found:IsA("BasePart") then
				rootPart = found
				refs.rootPart = found
			end
		end
		if rootPart == nil then
			continue
		end

		local rootPos = rootPart.Position
		if viewerPos ~= nil then
			local dx = viewerPos.X - rootPos.X
			local dz = viewerPos.Z - rootPos.Z
			local dy = math.abs(viewerPos.Y - rootPos.Y)
			if
				(dx * dx + dz * dz) > (CONE_MAX_HORIZ_DIST * CONE_MAX_HORIZ_DIST)
				or dy > CONE_MAX_VERT_DIST
			then
				if entry.coneVisible then
					entry.cone.model.Parent = nil
					entry.coneVisible = false
				end
				continue
			end
		end

		if not entry.coneVisible then
			entry.cone.model.Parent = ensureConesFolder()
			entry.coneVisible = true
			entry.coneDirty = true
			if not entry.hasBounds then
				refreshEntryBounds(entry)
			end
		end

		local rootLook = rootPart.CFrame.LookVector
		if
			entry.coneDirty
			or (rootPos - entry.lastRootPos).Magnitude > 0.02
			or rootLook:Dot(entry.lastRootLook) < 0.9999
		then
			entry.lastRootPos = rootPos
			entry.lastRootLook = rootLook
			entry.coneDirty = false
			updateClientVisionCone(entry, rootPos, rootLook)
		end

		local state = entry.state
		if state ~= "Alert" and state ~= "Chase" then
			continue
		end

		local elapsed = now - entry.stateEnteredAt
		if state == "Alert" then
			local wave = 0.5 + 0.5 * math.sin(elapsed * 22)
			if refs.pulseScale ~= nil and elapsed >= 0.22 then
				refs.pulseScale.Scale = 1.0 + wave * 0.28
			end
			if refs.badgeFrame ~= nil then
				refs.badgeFrame.BackgroundColor3 =
					COLORS.Alert:Lerp(COLORS.AlertAccent, wave * 0.45)
			end
			setPartsStyle(entry.cone.mainParts, COLORS.Alert, 0.40 + (1 - wave) * 0.22)
			setPartsStyle(entry.cone.pulseParts, COLORS.Alert, 0.42 + (1 - wave) * 0.42)
			setPartsStyle(entry.cone.edgeParts, COLORS.AlertAccent, 0.08 + (1 - wave) * 0.28)
			setPartsStyle(entry.cone.chevronParts, COLORS.AlertAccent, 0.15 + (1 - wave) * 0.35)
			if refs.spotLight ~= nil then
				refs.spotLight.Brightness = 4.6 + wave * 2.8
			end
		elseif state == "Chase" then
			local wave = 0.5 + 0.5 * math.sin(elapsed * 16)
			if refs.pulseScale ~= nil then
				refs.pulseScale.Scale = 1.02 + wave * 0.22
			end
			setPartsStyle(entry.cone.mainParts, COLORS.Chase, 0.46 + (1 - wave) * 0.18)
			setPartsStyle(entry.cone.pulseParts, COLORS.Chase, 0.54 + (1 - wave) * 0.32)
			setPartsStyle(entry.cone.edgeParts, COLORS.ChaseAccent, 0.04 + (1 - wave) * 0.26)
			setPartsStyle(entry.cone.chevronParts, COLORS.ChaseAccent, 0.02 + (1 - wave) * 0.32)
			if refs.spotLight ~= nil then
				refs.spotLight.Brightness = 4.4 + wave * 2.2
			end
		end
	end
end

local function onGuardStateChanged(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local typed = payload :: GuardPayload
	if not isValidGuardState(typed.state) then
		return
	end

	local guardId = if type(typed.guardId) == "string" and typed.guardId ~= ""
		then typed.guardId
		else DEFAULT_GUARD_ID

	local entry = guardsById[guardId]
	if entry == nil or entry.refs.model.Parent == nil then
		pendingStateById[guardId] = typed.state
		if guardId == DEFAULT_GUARD_ID then
			local fallback = Workspace:FindFirstChild(DEFAULT_GUARD_ID)
			if fallback ~= nil and fallback:IsA("Model") then
				entry = bindGuardModel(fallback)
			end
		end
	end

	if entry ~= nil then
		applyStateVisuals(entry, typed.state, true)
	end
end

function GuardVisualsController.Init()
	if initialized then
		return
	end
	initialized = true
end

function GuardVisualsController.Start()
	if not initialized then
		GuardVisualsController.Init()
	end
	if started then
		return
	end
	started = true

	for _, inst in CollectionService:GetTagged(Tags.Names.GuardActor) do
		if inst:IsA("Model") then
			bindGuardModel(inst)
		end
	end

	local legacyGuard = Workspace:FindFirstChild(DEFAULT_GUARD_ID)
	if legacyGuard ~= nil and legacyGuard:IsA("Model") then
		bindGuardModel(legacyGuard)
	end

	if tagAddedConn == nil then
		tagAddedConn = CollectionService:GetInstanceAddedSignal(Tags.Names.GuardActor)
			:Connect(bindGuardInstance)
	end
	if tagRemovedConn == nil then
		tagRemovedConn = CollectionService:GetInstanceRemovedSignal(Tags.Names.GuardActor)
			:Connect(unbindGuardInstance)
	end
	if childAddedConn == nil then
		childAddedConn = Workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == DEFAULT_GUARD_ID and child:IsA("Model") then
				bindGuardInstance(child)
			end
		end)
	end

	if remoteConn == nil then
		remoteConn = Remotes.GetEvent(Remotes.Names.GuardStateChanged).OnClientEvent
			:Connect(onGuardStateChanged)
	end

	if renderConn == nil then
		renderConn = RunService.RenderStepped:Connect(onRenderStepped)
	end
end

return GuardVisualsController
