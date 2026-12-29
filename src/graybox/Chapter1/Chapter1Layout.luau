--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local VILLAGE_ORIGIN = Vector3.new(-600, 0, 220)

local Chapter1Layout = {
	ChapterName = CHAPTER_NAME,

	-- Isolated outdoor rural village origin (prison building completely out of sight)
	VILLAGE_ORIGIN = VILLAGE_ORIGIN,

	-- Shared poster anchors for the Hero Farmhouse & Village Noticeboard
	VILLAGE_POSTER_ANCHORS = table.freeze({
		OP1 = VILLAGE_ORIGIN + Vector3.new(-29.08, 7.36, 26.0),
		OP2 = VILLAGE_ORIGIN + Vector3.new(-20.9, 7.1, 15.28),
		OP3 = VILLAGE_ORIGIN + Vector3.new(-16.2, 7.1, 15.28),
	}),

	-- Weathered desaturated prison masonry (keeps crimson posters & red lasers high-contrast)
	PRISON_WALL_MATERIAL = Enum.Material.Brick,
	PRISON_WALL_MATERIAL_VARIANT = "",
	PRISON_BRICK_COLORS = table.freeze({
		MainHall = Color3.fromRGB(118, 92, 84),
		SpawnCell = Color3.fromRGB(108, 86, 80),
		AmbientCell = Color3.fromRGB(96, 78, 74),
		ControlRoom = Color3.fromRGB(102, 86, 82),
		LaserThreshold = Color3.fromRGB(92, 78, 76),
		SecurityOffice = Color3.fromRGB(112, 88, 82),
		RollUpGarage = Color3.fromRGB(104, 84, 76),
		GarageHeader = Color3.fromRGB(98, 80, 74),
		Maintenance = Color3.fromRGB(114, 92, 80),
	}),

	-- Normalized vertical bands
	FLOOR1_Y = 0,
	FLOOR1_CEIL_Y = 20,
	FLOOR2_Y = 22,
	FLOOR2_CEIL_Y = 42,
	SEWER_Y = -60,
	SEWER_CEIL_Y = -40,
	DIG_SHAFT_DEPTH = 40,
	DIG_SHAFT_LAYERS = ChapterConfig.DigShaftLayers,
	DIG_LAYER_SPACING = 8,

	-- Cellblock main hall interior bounds
	HALL_MIN_X = -50,
	HALL_MAX_X = 70,
	HALL_MIN_Z = -110,
	HALL_MAX_Z = 10,

	-- Floor 2 open atrium bounds (16-stud wide perimeter balconies)
	ATRIUM_MIN_X = -34,
	ATRIUM_MAX_X = 54,
	ATRIUM_MIN_Z = -94,
	ATRIUM_MAX_Z = -6,

	-- Cell bay standards (guaranteed >= 14 stud width and >= 5.5 stud slide pocket)
	CELL_BAY_WIDTH = 15,
	CELL_DEPTH = 14,
	CELL_HEIGHT = 14,
	DOOR_WIDTH = 5.0,
	DOOR_HEIGHT = 9.0,
	DOOR_LOCAL_X_OFFSET = -1.5,

	-- Bay centers along South wall (Z = +10.5) and West wall (X = -50.5)
	SOUTH_ROW_CENTERS_X = table.freeze({ -32.5, -17.5, -2.5, 12.5, 27.5, 42.5 }),
	WEST_ROW_CENTERS_Z = table.freeze({ -17.5, -32.5, -47.5, -62.5, -77.5, -92.5 }),

	-- Zone anchor bounds
	CONTROL_ROOM = table.freeze({
		minX = 10,
		maxX = 46,
		minZ = -137,
		maxZ = -111,
		floorY = 22,
		height = 18,
		doorX = 28,
		doorZ = -110.5,
	}),
	LASER_THRESHOLD = table.freeze({
		minX = 71,
		maxX = 95,
		minZ = -70,
		maxZ = -50,
		floorY = 0,
		height = 16,
		doorZ = -60,
	}),
	SECURITY_OFFICE = table.freeze({
		minX = 96,
		maxX = 136,
		minZ = -92,
		maxZ = -40,
		floorY = 0,
		height = 16,
	}),
	GARAGE = table.freeze({
		minX = 137,
		maxX = 185,
		minZ = -86,
		maxZ = -46,
		floorY = 0,
		height = 18,
		doorZ = -66,
	}),
	MAINTENANCE = table.freeze({
		minX = 96,
		maxX = 136,
		minZ = -132,
		maxZ = -93,
		floorY = 0,
		height = 16,
	}),
	DIG_SHAFT = table.freeze({
		centerX = 116,
		centerZ = -120,
		width = 12,
		length = 12,
		topY = 0,
		bottomY = -40,
	}),
	SEWER_CENTER_X = 116,
}

function Chapter1Layout.FacePlusZ(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
end

function Chapter1Layout.FaceMinusZ(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
end

function Chapter1Layout.FacePlusX(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(1, 0, 0))
end

function Chapter1Layout.FaceMinusX(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(-1, 0, 0))
end

function Chapter1Layout.AddCeilingLight(
	parent: Instance,
	pos: Vector3,
	size: Vector3?,
	range: number?,
	brightness: number?
)
	local fixture = GrayboxPrimitives.MakePart({
		name = "CeilingLight",
		position = pos,
		size = size or Vector3.new(6, 0.3, 1.4),
		color = Color3.fromRGB(220, 224, 210),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Brightness = brightness or 1.0
	light.Range = range or 34
	light.Color = Color3.fromRGB(245, 242, 230)
	light.Parent = fixture
end

function Chapter1Layout.AddOverheadSignRig(
	parent: Instance,
	namePrefix: string,
	signPos: Vector3,
	signSize: Vector3,
	roomCenterX: number,
	roomWidth: number,
	ceilingY: number,
	beamColor: Color3?
)
	local color = beamColor or Color3.fromRGB(48, 54, 60)
	local topY = signPos.Y + signSize.Y * 0.5
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Crossbar`,
		position = Vector3.new(roomCenterX, topY + 0.25, signPos.Z - 0.25),
		size = Vector3.new(roomWidth, 0.5, 0.45),
		color = color,
		material = Enum.Material.Metal,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})

	local rodHeight = ceilingY - topY
	if rodHeight > 0.2 then
		for _, xSign in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Strut_{if xSign < 0 then "L" else "R"}`,
				position = Vector3.new(
					signPos.X + xSign * (signSize.X * 0.35),
					topY + rodHeight * 0.5,
					signPos.Z - 0.25
				),
				size = Vector3.new(0.28, rodHeight, 0.28),
				color = color,
				material = Enum.Material.Metal,
				canCollide = false,
				castShadow = false,
				parent = parent,
			})
		end
	end
end

function Chapter1Layout.AddDoorSurfaceLabel(
	door: Part,
	title: string,
	accentColor: Color3,
	showBars: boolean
)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = `DoorGui_{face.Name}`
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.MaxDistance = 120
		gui.Parent = door

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundTransparency = 1
		bg.Parent = gui

		if showBars then
			for i = 1, 5 do
				local bar = Instance.new("Frame")
				bar.Size = UDim2.fromScale(0.06, 1)
				bar.Position = UDim2.fromScale((i - 0.5) / 5 - 0.03, 0)
				bar.BackgroundColor3 = Color3.fromRGB(30, 34, 40)
				bar.BorderSizePixel = 0
				bar.Parent = bg
			end
		end

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.fromScale(1, 0.18)
		stripe.Position = UDim2.fromScale(0, 0.41)
		stripe.BackgroundColor3 = accentColor
		stripe.BorderSizePixel = 0
		stripe.Parent = bg

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = title
		label.TextColor3 = Color3.fromRGB(20, 20, 24)
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.Parent = stripe
	end
end

function Chapter1Layout.MakeMovingPlatform(
	parent: Instance,
	name: string,
	position: Vector3,
	size: Vector3,
	color: Color3,
	axis: string,
	distance: number,
	speed: number,
	phase: number
): Part
	local platform = GrayboxPrimitives.MakePart({
		name = name,
		position = position,
		size = size,
		color = color,
		material = Enum.Material.Metal,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(platform, Tags.Names.MovingPlatform, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.Axis] = axis,
		[Tags.Attributes.Distance] = distance,
		[Tags.Attributes.Speed] = speed,
		[Tags.Attributes.Phase] = phase,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "MovingArrowGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.MaxDistance = 120
	gui.Parent = platform

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromOffset(size.X * 18, size.Z * 16)
	label.Rotation = 90
	label.BackgroundTransparency = 1
	label.Text = if axis == "Y" then "▲\u{00A0}LIFT\u{00A0}▼" else "←\u{00A0}\u{00A0}→"
	label.TextColor3 = Color3.fromRGB(255, 245, 210)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = gui

	return platform
end

function Chapter1Layout.MakeSweepingHazard(
	parent: Instance,
	name: string,
	position: Vector3,
	size: Vector3,
	mode: string,
	axis: string,
	distance: number,
	speed: number,
	phase: number
): Part
	local beam = GrayboxPrimitives.MakePart({
		name = name,
		position = position,
		size = size,
		color = Color3.fromRGB(255, 76, 48),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(beam, Tags.Names.SweepingHazard, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.Mode] = mode,
		[Tags.Attributes.Axis] = axis,
		[Tags.Attributes.Distance] = distance,
		[Tags.Attributes.Speed] = speed,
		[Tags.Attributes.Phase] = phase,
		[Tags.Attributes.FailureReason] = "HitBySweeper",
	})
	return beam
end

function Chapter1Layout.MakeGuardZone(
	parent: Instance,
	guardId: string,
	center: Vector3,
	size: Vector3,
	mode: "PingPong" | "Loop",
	waypoints: { Vector3 }
)
	local bounds = GrayboxPrimitives.MakePart({
		name = `GuardBounds_{guardId}`,
		position = center,
		size = size,
		color = Color3.fromRGB(255, 180, 80),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(bounds, Tags.Names.GuardCorridorBounds, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.GuardId] = guardId,
		[Tags.Attributes.Mode] = mode,
	})

	for order, pos in waypoints do
		local node = GrayboxPrimitives.MakePart({
			name = `GuardNode_{guardId}_{order}`,
			position = pos,
			size = Vector3.new(1.5, 1.5, 1.5),
			shape = Enum.PartType.Ball,
			color = Color3.fromRGB(255, 165, 60),
			transparency = 1,
			canCollide = false,
			castShadow = false,
			parent = parent,
		})
		GrayboxPrimitives.TagInstance(node, Tags.Names.GuardPatrolNode, {
			[Tags.Attributes.Order] = order,
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
			[Tags.Attributes.GuardId] = guardId,
		})
	end
end

function Chapter1Layout.BuildStaircase(
	parent: Instance,
	name: string,
	centerX: number,
	width: number,
	startZ: number,
	endZ: number,
	bottomY: number,
	topY: number
): Model
	local stair = Instance.new("Model")
	stair.Name = name
	stair.Parent = parent

	local run = math.abs(endZ - startZ)
	local rise = topY - bottomY
	local midZ = (startZ + endZ) * 0.5
	local midY = (bottomY + topY) * 0.5
	local goesMinusZ = endZ < startZ

	-- Smooth invisible ramp collider so avatars never snag on individual steps.
	-- Roblox WedgePart is low at local -Z and high at local +Z.
	local wedgeRot = if goesMinusZ then CFrame.Angles(0, math.rad(180), 0) else CFrame.new()
	local ramp = Instance.new("WedgePart")
	ramp.Name = `{name}_RampCollider`
	ramp.Size = Vector3.new(width, rise, run)
	ramp.CFrame = CFrame.new(centerX, midY, midZ) * wedgeRot
	ramp.Transparency = 1
	ramp.Anchored = true
	ramp.CanCollide = true
	ramp.CastShadow = false
	ramp.Parent = stair

	-- Visual concrete steps (non-colliding)
	local stepCount = 22
	local stepDepth = run / stepCount
	local stepHeight = rise / stepCount
	local stepDir = if goesMinusZ then -1 else 1
	for i = 1, stepCount do
		local z = startZ + stepDir * (i - 0.5) * stepDepth
		local y = bottomY + (i - 0.5) * stepHeight
		GrayboxPrimitives.MakePart({
			name = `Step_{i}`,
			position = Vector3.new(centerX, y, z),
			size = Vector3.new(width, stepHeight, stepDepth + 0.08),
			color = if i % 2 == 0
				then Color3.fromRGB(110, 114, 120)
				else Color3.fromRGB(98, 102, 108),
			material = Enum.Material.Concrete,
			canCollide = false,
			parent = stair,
		})
	end

	-- Solid concrete body wedge sealing the stair underside cleanly down to bottomY
	local bodyWedge = Instance.new("WedgePart")
	bodyWedge.Name = `{name}_BodyWedge`
	bodyWedge.Size = Vector3.new(width - 0.08, rise - 0.2, run - 0.2)
	bodyWedge.CFrame = CFrame.new(centerX, midY - 0.1, midZ + stepDir * 0.1) * wedgeRot
	bodyWedge.Color = Color3.fromRGB(76, 80, 86)
	bodyWedge.Material = Enum.Material.Concrete
	bodyWedge.Anchored = true
	bodyWedge.CanCollide = false
	bodyWedge.Parent = stair

	-- Invisible under-stair solid cover block tagged as GuardObstacle for guard pathfinding
	local underCenterZ = midZ + stepDir * (run * 0.22)
	local underLen = run * 0.52
	local underHeight = rise * 0.48
	local underBlock = GrayboxPrimitives.MakePart({
		name = `{name}_UnderBlock`,
		position = Vector3.new(centerX, bottomY + underHeight * 0.5, underCenterZ),
		size = Vector3.new(width - 0.2, underHeight - 0.2, underLen - 0.2),
		color = Color3.fromRGB(72, 76, 82),
		material = Enum.Material.Concrete,
		transparency = 1,
		castShadow = false,
		parent = stair,
	})
	GrayboxPrimitives.TagInstance(underBlock, Tags.Names.GuardObstacle, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Sloped steel handrails on both sides, anchored cleanly at bottom and top newel posts
	local slopeLen = math.sqrt(run * run + rise * rise)
	local pitch = math.atan2(rise, run)
	for _, side in { -1, 1 } do
		local railX = centerX + side * (width * 0.5 - 0.25)
		local railCF = CFrame.new(railX, midY + 3.2, midZ)
			* CFrame.Angles(if goesMinusZ then pitch else -pitch, 0, 0)
		GrayboxPrimitives.MakePart({
			name = `{name}_Handrail_{side}`,
			cframe = railCF,
			size = Vector3.new(0.24, 0.24, slopeLen),
			color = Color3.fromRGB(48, 54, 60),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = stair,
		})
		for _, postFrac in { 0.0, 0.33, 0.67, 1.0 } do
			local pz = startZ + (endZ - startZ) * postFrac
			local py = bottomY + rise * postFrac
			GrayboxPrimitives.MakePart({
				name = `{name}_RailPost_{side}_{postFrac}`,
				position = Vector3.new(railX, py + 1.6, pz),
				size = Vector3.new(0.22, 3.2, 0.22),
				color = Color3.fromRGB(42, 46, 52),
				material = Enum.Material.Metal,
				canCollide = false,
				parent = stair,
			})
			if postFrac == 0.0 or postFrac == 1.0 then
				GrayboxPrimitives.MakePart({
					name = `{name}_NewelCap_{side}_{postFrac}`,
					position = Vector3.new(railX, py + 3.28, pz),
					size = Vector3.new(0.32, 0.16, 0.32),
					color = Color3.fromRGB(64, 70, 76),
					material = Enum.Material.Metal,
					canCollide = false,
					parent = stair,
				})
			end
		end
	end

	return stair
end

return table.freeze(Chapter1Layout)
