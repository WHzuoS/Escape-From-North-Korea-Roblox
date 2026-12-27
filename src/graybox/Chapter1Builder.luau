--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))
local Strings = require(Shared:WaitForChild("Strings"))
local GrayboxPrimitives = require(script.Parent:WaitForChild("GrayboxPrimitives"))
local PrisonCellDoorBuilder = require(script.Parent:WaitForChild("PrisonCellDoorBuilder"))

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local DIM_LIGHT_COLOR = Color3.fromRGB(45, 50, 55)

local Chapter1Builder = {}

local currentFolder: Folder? = nil
local trackedGates: { Part } = {}
local trackedPickups: { BasePart } = {}
local trackedStageLights: { Part } = {}

local function facePlusZ(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
end

local function addCeilingLight(parent: Instance, pos: Vector3, size: Vector3?, range: number?)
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
	light.Brightness = 1.0
	light.Range = range or 32
	light.Color = Color3.fromRGB(245, 242, 230)
	light.Parent = fixture
end

local function addOverheadSignRig(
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

local function addDoorSurfaceLabel(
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

local function buildOpeningRoom(parent: Instance)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"OpeningRoom",
		Vector3.new(0, 7, 15),
		Vector3.new(20, 14, 20),
		Color3.fromRGB(122, 120, 112),
		Color3.fromRGB(96, 86, 74),
		{
			minusZ = { width = 10, height = 11, offset = 0 },
		}
	)

	-- Closed non-party door separating Opening from the Prison Cell
	local arrestDoor = GrayboxPrimitives.MakePart({
		name = "OpeningArrestDoor",
		position = Vector3.new(0, 5.5, 4.5),
		size = Vector3.new(10, 11, 0.8),
		color = Color3.fromRGB(68, 72, 78),
		material = Enum.Material.Metal,
		parent = room,
	})
	addDoorSurfaceLabel(arrestDoor, "LOCKED", Color3.fromRGB(190, 75, 65), false)

	GrayboxPrimitives.MakeSpawnPad(
		room,
		CHAPTER_NAME,
		Vector3.new(0, 0.15, 21),
		Vector3.new(6, 0.3, 6)
	)

	-- Makeshift computer desk directly in front of the player spawn
	local deskTop = GrayboxPrimitives.MakePart({
		name = "ComputerDeskTop",
		position = Vector3.new(0, 2.8, 10),
		size = Vector3.new(7, 0.4, 3.2),
		color = Color3.fromRGB(108, 78, 52),
		material = Enum.Material.Wood,
		parent = room,
	})
	for _, xOffset in { -3, 3 } do
		GrayboxPrimitives.MakePart({
			name = "DeskLeg",
			position = Vector3.new(xOffset, 1.3, 10),
			size = Vector3.new(0.4, 2.6, 2.8),
			color = Color3.fromRGB(78, 56, 38),
			material = Enum.Material.Wood,
			parent = room,
		})
	end

	local computer = GrayboxPrimitives.MakePart({
		name = "OpeningComputer",
		position = Vector3.new(0, 4.2, 9.6),
		size = Vector3.new(3.2, 2.2, 0.5),
		color = Color3.fromRGB(45, 52, 62),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(computer, Tags.Names.Interactable, {
		[Tags.Attributes.Id] = Tags.InteractableIds.OpeningComputer,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	local screen = GrayboxPrimitives.MakePart({
		name = "ComputerScreen",
		position = Vector3.new(0, 4.2, 9.88),
		size = Vector3.new(2.7, 1.7, 0.08),
		color = Color3.fromRGB(70, 200, 245),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	local screenLight = Instance.new("PointLight")
	screenLight.Brightness = 1.1
	screenLight.Range = 12
	screenLight.Color = Color3.fromRGB(90, 210, 255)
	screenLight.Parent = screen

	-- Keyboard prop
	GrayboxPrimitives.MakePart({
		name = "Keyboard",
		position = Vector3.new(0, 3.12, 10.6),
		size = Vector3.new(2.2, 0.24, 0.9),
		color = Color3.fromRGB(58, 62, 68),
		material = Enum.Material.SmoothPlastic,
		parent = room,
	})

	-- Chair pushed slightly aside so player can walk right up to desk
	GrayboxPrimitives.MakePart({
		name = "ChairSeat",
		position = Vector3.new(2.2, 1.6, 12.8),
		size = Vector3.new(2, 0.4, 2),
		color = Color3.fromRGB(140, 62, 54),
		material = Enum.Material.Fabric,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ChairBase",
		position = Vector3.new(2.2, 0.8, 12.8),
		size = Vector3.new(0.6, 1.6, 0.6),
		color = Color3.fromRGB(52, 54, 58),
		material = Enum.Material.Metal,
		parent = room,
	})

	-- Decorative bed prop against +X wall
	GrayboxPrimitives.MakePart({
		name = "BedFrame",
		position = Vector3.new(7.4, 0.9, 18),
		size = Vector3.new(4.2, 1.8, 7.6),
		color = Color3.fromRGB(95, 72, 52),
		material = Enum.Material.Wood,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "BedBlanket",
		position = Vector3.new(7.4, 2.0, 18),
		size = Vector3.new(4.0, 0.4, 7.2),
		color = Color3.fromRGB(74, 102, 134),
		material = Enum.Material.Fabric,
		parent = room,
	})

	deskTop.CastShadow = true

	GrayboxPrimitives.MakeSign(
		room,
		"MESSAGE BIG BAO",
		facePlusZ(Vector3.new(0, 12.2, 5.2)),
		Vector3.new(10, 1.8, 0.3),
		Color3.fromRGB(24, 34, 48),
		Color3.fromRGB(115, 225, 255)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"OpeningIntro",
		CHAPTER_NAME,
		CFrame.new(0, 5, 16),
		Vector3.new(18, 10, 16)
	)

	addCeilingLight(room, Vector3.new(0, 13.7, 15))
end

local function buildPrisonCell(parent: Instance)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"PrisonCell",
		Vector3.new(0, 7, -6),
		Vector3.new(18, 14, 20),
		Color3.fromRGB(98, 102, 108),
		Color3.fromRGB(74, 78, 82),
		{
			plusZ = { fullOpen = true },
			minusZ = { width = 5.0, height = 9.0, offset = 0 },
		}
	)

	GrayboxPrimitives.MakeCheckpointPad(room, "Cell", CHAPTER_NAME, Vector3.new(0, 0.1, -1))

	-- Bunk bed along +X wall
	GrayboxPrimitives.MakePart({
		name = "CellBunkFrame",
		position = Vector3.new(6.8, 1.0, -6),
		size = Vector3.new(3.6, 2.0, 8),
		color = Color3.fromRGB(72, 76, 82),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "CellMattress",
		position = Vector3.new(6.8, 2.2, -6),
		size = Vector3.new(3.4, 0.4, 7.6),
		color = Color3.fromRGB(130, 128, 118),
		material = Enum.Material.Fabric,
		parent = room,
	})

	-- Toilet prop along -X wall with gleaming Metal Shard
	GrayboxPrimitives.MakePart({
		name = "ToiletBase",
		position = Vector3.new(-6.6, 0.9, -10),
		size = Vector3.new(2.6, 1.8, 2.8),
		color = Color3.fromRGB(192, 196, 200),
		material = Enum.Material.SmoothPlastic,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ToiletTank",
		position = Vector3.new(-7.6, 2.5, -10),
		size = Vector3.new(1.1, 2.2, 2.6),
		color = Color3.fromRGB(192, 196, 200),
		material = Enum.Material.SmoothPlastic,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ToiletWater",
		position = Vector3.new(-6.2, 1.75, -10),
		size = Vector3.new(1.6, 0.15, 1.8),
		color = Color3.fromRGB(115, 165, 185),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = room,
	})

	local shard = GrayboxPrimitives.MakePart({
		name = "ToiletShard",
		cframe = CFrame.new(-6.0, 2.25, -9.8) * CFrame.Angles(0, math.rad(25), math.rad(18)),
		size = Vector3.new(0.45, 0.25, 1.6),
		color = Color3.fromRGB(95, 215, 245),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(shard, Tags.Names.Interactable, {
		[Tags.Attributes.Id] = Tags.InteractableIds.ToiletShard,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	table.insert(trackedPickups, shard)

	GrayboxPrimitives.MakeSign(
		room,
		"CHECK TOILET",
		CFrame.lookAt(Vector3.new(-8.7, 5.2, -10), Vector3.new(-7.7, 5.2, -10)),
		Vector3.new(5.5, 1.2, 0.25),
		Color3.fromRGB(36, 40, 48),
		Color3.fromRGB(175, 235, 255)
	)

	-- Locked sliding steel prison cell door (Cell 01, requires Metal Shard)
	-- Managed & reset independently by PrisonCellDoorService (not legacy trackedGates).
	PrisonCellDoorBuilder.Build({
		parent = room,
		name = "PrisonCellDoor_01",
		cframe = CFrame.new(0, 0, -16.5),
		doorId = ChapterConfig.Gates.CellDoor,
		cellNumber = "01",
		locked = true,
		slideDirection = 1,
		slideDistance = 5.10,
		openDuration = 1.35,
		closeDuration = 1.25,
		debounceSeconds = 0.45,
		requiredFlag = ChapterConfig.Flags.HasShard,
		gateId = ChapterConfig.Gates.CellDoor,
		nextObjectiveId = "GetPastGuard",
		lockedHint = Strings.Hints.NeedSharpTool,
		chapter = CHAPTER_NAME,
	})

	GrayboxPrimitives.MakeSign(
		room,
		"CELL 01 — NEED SHARP TOOL",
		facePlusZ(Vector3.new(0, 11.4, -15.8)),
		Vector3.new(10, 1.4, 0.3),
		Color3.fromRGB(38, 30, 26),
		Color3.fromRGB(255, 205, 85)
	)

	addCeilingLight(room, Vector3.new(0, 13.7, -6))
	addCeilingLight(room, Vector3.new(0, 13.7, -12.5), Vector3.new(4.5, 0.25, 1.0), 22)
end

local function buildFlankingDetentionCell(
	parent: Instance,
	cellNumber: string,
	center: Vector3,
	openSide: "minusX" | "plusX",
	doorCFrame: CFrame,
	doorId: string,
	slideDirection: number,
	locked: boolean,
	lockedHint: string
)
	local cell = GrayboxPrimitives.MakeRoom(
		parent,
		`DetentionCell_{cellNumber}`,
		center,
		Vector3.new(10, 14, 12),
		Color3.fromRGB(88, 90, 92),
		Color3.fromRGB(68, 70, 72),
		{
			minusX = if openSide == "minusX" then { fullOpen = true } else nil,
			plusX = if openSide == "plusX" then { fullOpen = true } else nil,
		}
	)

	local backX = if openSide == "plusX" then center.X - 3.2 else center.X + 3.2
	GrayboxPrimitives.MakePart({
		name = `BunkFrame_{cellNumber}`,
		position = Vector3.new(backX, 0.9, center.Z),
		size = Vector3.new(2.8, 1.8, 6.2),
		color = Color3.fromRGB(58, 62, 64),
		material = Enum.Material.Metal,
		parent = cell,
	})
	GrayboxPrimitives.MakePart({
		name = `BunkPad_{cellNumber}`,
		position = Vector3.new(backX, 1.95, center.Z),
		size = Vector3.new(2.6, 0.3, 5.8),
		color = Color3.fromRGB(96, 94, 84),
		material = Enum.Material.Fabric,
		parent = cell,
	})
	addCeilingLight(
		cell,
		Vector3.new(center.X, center.Y + 6.7, center.Z),
		Vector3.new(3, 0.25, 0.9),
		20
	)

	PrisonCellDoorBuilder.Build({
		parent = cell,
		name = `PrisonCellDoor_{cellNumber}`,
		cframe = doorCFrame,
		doorId = doorId,
		cellNumber = cellNumber,
		locked = locked,
		slideDirection = slideDirection,
		slideDistance = 5.10,
		openDuration = 1.35,
		closeDuration = 1.25,
		debounceSeconds = 0.45,
		requiredFlag = "",
		lockedHint = lockedHint,
		chapter = CHAPTER_NAME,
	})
end

local function buildGuardCorridor(parent: Instance)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"GuardCorridor",
		Vector3.new(0, 7, -51),
		Vector3.new(16, 14, 68),
		Color3.fromRGB(92, 96, 104),
		Color3.fromRGB(68, 72, 78),
		{
			plusZ = { fullOpen = true },
			minusZ = { width = 10, height = 11, offset = 0 },
			minusX = { width = 5.0, height = 9.0, offset = 27.0 },
			plusX = { width = 5.0, height = 9.0, offset = 27.0 },
		}
	)

	-- Two independent flanking cells (Cell 02 unlocked, Cell 03 locked) along the corridor
	buildFlankingDetentionCell(
		room,
		"02",
		Vector3.new(-14, 7, -24.0),
		"plusX",
		CFrame.new(-8.5, 0, -24.0) * CFrame.Angles(0, -math.rad(90), 0),
		"CellDoor_02",
		-1,
		false,
		"Cell 02 is locked."
	)
	buildFlankingDetentionCell(
		room,
		"03",
		Vector3.new(14, 7, -24.0),
		"minusX",
		CFrame.new(8.5, 0, -24.0) * CFrame.Angles(0, math.rad(90), 0),
		"CellDoor_03",
		1,
		true,
		"Cell 03 is sealed tight."
	)

	local bounds = GrayboxPrimitives.MakePart({
		name = "GuardCorridorBounds",
		position = Vector3.new(0, 7, -51),
		size = Vector3.new(16, 14, 68),
		color = Color3.fromRGB(255, 180, 80),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(bounds, Tags.Names.GuardCorridorBounds, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Guard patrol waypoints along clear corridor sightline
	local patrolPositions = {
		Vector3.new(0, 3, -27),
		Vector3.new(-3, 3, -44),
		Vector3.new(3, 3, -62),
		Vector3.new(0, 3, -76),
	}
	for order, pos in patrolPositions do
		local node = GrayboxPrimitives.MakePart({
			name = `GuardPatrolNode_{order}`,
			position = pos,
			size = Vector3.new(1.5, 1.5, 1.5),
			shape = Enum.PartType.Ball,
			color = Color3.fromRGB(255, 165, 60),
			transparency = 1,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(node, Tags.Names.GuardPatrolNode, {
			[Tags.Attributes.Order] = order,
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		})
	end

	-- Alternating low cover crates (leave wide central sightline and clear Cell 02 slide path)
	local cratePositions = {
		Vector3.new(-5.5, 2, -34.5),
		Vector3.new(5.5, 2, -46),
		Vector3.new(-5.5, 2, -60),
		Vector3.new(5.5, 2, -72),
	}
	for index, pos in cratePositions do
		GrayboxPrimitives.MakePart({
			name = `CoverCrate_{index}`,
			position = pos,
			size = Vector3.new(3.5, 4, 4),
			color = Color3.fromRGB(124, 92, 58),
			material = Enum.Material.WoodPlanks,
			parent = room,
		})
	end

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"GuardCorridor",
		CHAPTER_NAME,
		CFrame.new(0, 5, -24),
		Vector3.new(14, 10, 12)
	)

	GrayboxPrimitives.MakeSign(
		room,
		"LASER ROOM AHEAD",
		facePlusZ(Vector3.new(0, 12.2, -84.8)),
		Vector3.new(10, 1.8, 0.3),
		Color3.fromRGB(48, 26, 26),
		Color3.fromRGB(255, 120, 110)
	)

	addCeilingLight(room, Vector3.new(0, 13.7, -24.0))
	addCeilingLight(room, Vector3.new(0, 13.7, -34))
	addCeilingLight(room, Vector3.new(0, 13.7, -58))
	addCeilingLight(room, Vector3.new(0, 13.7, -76))
end

local function makeMovingPlatform(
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
	gui.Parent = platform

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromOffset(size.X * 18, size.Z * 16)
	label.Rotation = 90
	label.BackgroundTransparency = 1
	label.Text = if axis == "Y" then "▲\u{00A0}LIFT\u{00A0}▼" else "◄\u{00A0}\u{00A0}►"
	label.TextColor3 = Color3.fromRGB(255, 245, 210)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = gui

	return platform
end

local function makeSweepingHazard(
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

local function buildLaserRoom(parent: Instance)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"LaserRoom",
		Vector3.new(0, 7, -126),
		Vector3.new(16, 14, 80),
		Color3.fromRGB(76, 80, 90),
		Color3.fromRGB(58, 62, 70),
		{
			plusZ = { fullOpen = true },
			minusZ = { fullOpen = true },
		}
	)

	-- Pre-laser safe alcove checkpoint
	GrayboxPrimitives.MakeCheckpointPad(room, "PreLaser", CHAPTER_NAME, Vector3.new(0, 0.1, -92))

	-- Hazard threshold floor stripe separating safe alcove from laser hallway
	GrayboxPrimitives.MakePart({
		name = "LaserHazardLine",
		position = Vector3.new(0, 0.04, -98),
		size = Vector3.new(16, 0.08, 1.0),
		color = Color3.fromRGB(235, 185, 45),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		castShadow = false,
		parent = room,
	})

	-- Mid-room safe breather stripe between Laser3 and Laser4
	GrayboxPrimitives.MakePart({
		name = "LaserMidSafeZone",
		position = Vector3.new(0, 0.04, -132),
		size = Vector3.new(14, 0.08, 5.0),
		color = Color3.fromRGB(52, 168, 118),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.35,
		canCollide = false,
		castShadow = false,
		parent = room,
	})

	local laserSignPos = Vector3.new(0, 12.0, -98)
	local laserSignSize = Vector3.new(12, 1.8, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"LASER ROOM — TIME YOUR CROSSING",
		facePlusZ(laserSignPos),
		laserSignSize,
		Color3.fromRGB(52, 22, 24),
		Color3.fromRGB(255, 110, 100)
	)
	addOverheadSignRig(room, "LaserRoomSignRig", laserSignPos, laserSignSize, 0, 16, 14)

	-- Six staggered LaserEmitter mount pairs along left/right walls at jumpable heights
	local laserConfigs = {
		{ order = 1, z = -104, y = 2.5 },
		{ order = 2, z = -114, y = 2.8 },
		{ order = 3, z = -124, y = 2.5 },
		{ order = 4, z = -140, y = 3.0 },
		{ order = 5, z = -150, y = 2.5 },
		{ order = 6, z = -160, y = 3.2 },
	}
	for _, cfg in laserConfigs do
		local pairId = `Laser{cfg.order}`
		local startMount = GrayboxPrimitives.MakePart({
			name = `{pairId}_Start`,
			position = Vector3.new(-7.4, cfg.y, cfg.z),
			size = Vector3.new(1.2, 1.6, 1.6),
			color = Color3.fromRGB(48, 52, 58),
			material = Enum.Material.Metal,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(startMount, Tags.Names.LaserEmitter, {
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.PairId] = pairId,
			[Tags.Attributes.Role] = "Start",
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		})

		local endMount = GrayboxPrimitives.MakePart({
			name = `{pairId}_End`,
			position = Vector3.new(7.4, cfg.y, cfg.z),
			size = Vector3.new(1.2, 1.6, 1.6),
			color = Color3.fromRGB(48, 52, 58),
			material = Enum.Material.Metal,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(endMount, Tags.Names.LaserEmitter, {
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.PairId] = pairId,
			[Tags.Attributes.Role] = "End",
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		})
	end

	GrayboxPrimitives.MakeSign(
		room,
		"SECURITY CATWALK AHEAD",
		facePlusZ(Vector3.new(0, 12.2, -165.6)),
		Vector3.new(11, 1.8, 0.3),
		Color3.fromRGB(26, 36, 54),
		Color3.fromRGB(120, 210, 255)
	)

	addCeilingLight(room, Vector3.new(0, 13.7, -96))
	addCeilingLight(room, Vector3.new(0, 13.7, -126))
	addCeilingLight(room, Vector3.new(0, 13.7, -156))
end

local function buildSecurityCatwalk(parent: Instance)
	-- Interior X: [-13, 13], Y: [0, 18], Z: [-263, -167] (96 studs long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"SecurityCatwalk",
		Vector3.new(0, 9, -215),
		Vector3.new(26, 18, 96),
		Color3.fromRGB(68, 74, 86),
		Color3.fromRGB(54, 58, 68),
		{
			omitFloor = true,
			plusZ = { width = 10, height = 11, offset = 0 },
			minusZ = { width = 10, height = 11, offset = 0 },
		}
	)

	-- Entry ledge (Z: -177 to -166, top Y=0; inset X to avoid coplanar overlap with pit walls)
	GrayboxPrimitives.MakePart({
		name = "CatwalkStartLedge",
		position = Vector3.new(0, -6, -171.5),
		size = Vector3.new(26, 12, 11),
		color = Color3.fromRGB(78, 82, 92),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Exit ledge (Z: -263 to -253, top Y=0; inset X to avoid coplanar overlap with pit walls)
	GrayboxPrimitives.MakePart({
		name = "CatwalkEndLedge",
		position = Vector3.new(0, -6, -258),
		size = Vector3.new(26, 12, 10),
		color = Color3.fromRGB(78, 82, 92),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Pit bottom floor & side pit walls (Y=-12 to Y=0)
	GrayboxPrimitives.MakePart({
		name = "CatwalkPitFloor",
		position = Vector3.new(0, -12.5, -215),
		size = Vector3.new(28, 1, 96),
		color = Color3.fromRGB(34, 30, 36),
		material = Enum.Material.Concrete,
		parent = room,
	})
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "CatwalkPitWall_MinusX" else "CatwalkPitWall_PlusX",
			position = Vector3.new(xSign * 13.5, -6, -215),
			size = Vector3.new(1, 12, 96),
			color = Color3.fromRGB(52, 56, 66),
			material = Enum.Material.Concrete,
			parent = room,
		})
	end

	-- Pit hazard volume deep in chasm
	local pitHazard = GrayboxPrimitives.MakePart({
		name = "CatwalkPitHazard",
		position = Vector3.new(0, -8.8, -215),
		size = Vector3.new(26, 4.5, 76),
		color = Color3.fromRGB(220, 48, 48),
		material = Enum.Material.Neon,
		transparency = 0.4,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(pitHazard, Tags.Names.HazardVolume, {
		[Tags.Attributes.Kind] = Tags.HazardKinds.Pit,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Checkpoint at start of Security Catwalk
	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"PreCatwalk",
		CHAPTER_NAME,
		Vector3.new(0, 0.1, -172),
		Vector3.new(8, 0.2, 6)
	)

	-- Stage A: Static entry beam + 2 opposing sliding catwalk platforms
	GrayboxPrimitives.MakePart({
		name = "CatwalkBeam_1",
		position = Vector3.new(0, -0.5, -184),
		size = Vector3.new(8.5, 1.0, 6.0),
		color = Color3.fromRGB(122, 130, 144),
		material = Enum.Material.DiamondPlate,
		parent = room,
	})
	makeMovingPlatform(
		room,
		"CatwalkSlider_1",
		Vector3.new(0, -0.5, -194),
		Vector3.new(7.5, 1.2, 6.5),
		Color3.fromRGB(56, 138, 212),
		"X",
		5.5,
		1.25,
		0
	)
	makeMovingPlatform(
		room,
		"CatwalkSlider_2",
		Vector3.new(0, -0.5, -204),
		Vector3.new(7.5, 1.2, 6.5),
		Color3.fromRGB(56, 138, 212),
		"X",
		5.5,
		1.25,
		math.pi
	)

	-- Stage B: Central island with a spinning low security sweeper beam to jump over
	GrayboxPrimitives.MakePart({
		name = "CatwalkSweeperIsland",
		position = Vector3.new(0, -0.5, -218),
		size = Vector3.new(18, 1.2, 16),
		color = Color3.fromRGB(98, 104, 118),
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "SweeperHub",
		position = Vector3.new(0, 0.9, -218),
		size = Vector3.new(2.2, 1.8, 2.2),
		color = Color3.fromRGB(48, 52, 60),
		material = Enum.Material.Metal,
		parent = room,
	})
	makeSweepingHazard(
		room,
		"CatwalkSpinSweeper",
		Vector3.new(0, 1.35, -218),
		Vector3.new(16, 0.75, 0.75),
		"Spin",
		"Y",
		0,
		1.5,
		0
	)

	-- Stage C: Zig-zag stepping pads crossed by a sliding low barrier beam
	GrayboxPrimitives.MakePart({
		name = "CatwalkPad_1",
		position = Vector3.new(-3.5, -0.5, -233),
		size = Vector3.new(7.5, 1.2, 6.0),
		color = Color3.fromRGB(122, 130, 144),
		material = Enum.Material.DiamondPlate,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "CatwalkPad_2",
		position = Vector3.new(3.5, -0.5, -241),
		size = Vector3.new(7.5, 1.2, 6.0),
		color = Color3.fromRGB(122, 130, 144),
		material = Enum.Material.DiamondPlate,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "CatwalkPad_3",
		position = Vector3.new(0, -0.5, -248.5),
		size = Vector3.new(8.5, 1.2, 5.5),
		color = Color3.fromRGB(122, 130, 144),
		material = Enum.Material.DiamondPlate,
		parent = room,
	})
	makeSweepingHazard(
		room,
		"CatwalkSlideSweeper",
		Vector3.new(0, 1.5, -240),
		Vector3.new(18, 0.75, 0.75),
		"Slide",
		"Z",
		7.5,
		1.55,
		0
	)

	local catwalkSignPos = Vector3.new(0, 12.6, -177)
	local catwalkSignSize = Vector3.new(14, 1.8, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"SECURITY CATWALK — JUMP THE SWEEPERS!",
		facePlusZ(catwalkSignPos),
		catwalkSignSize,
		Color3.fromRGB(28, 36, 56),
		Color3.fromRGB(140, 225, 255)
	)
	addOverheadSignRig(room, "CatwalkSignRig", catwalkSignPos, catwalkSignSize, 0, 26, 18)
	GrayboxPrimitives.MakeSign(
		room,
		"MAINTENANCE ROOM AHEAD",
		facePlusZ(Vector3.new(0, 12.4, -262.6)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(46, 38, 22),
		Color3.fromRGB(255, 208, 86)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"SecurityCatwalk",
		CHAPTER_NAME,
		CFrame.new(0, 5, -172),
		Vector3.new(22, 10, 10)
	)

	addCeilingLight(room, Vector3.new(0, 17.7, -182), Vector3.new(8, 0.3, 1.6), 40)
	addCeilingLight(room, Vector3.new(0, 17.7, -218), Vector3.new(8, 0.3, 1.6), 44)
	addCeilingLight(room, Vector3.new(0, 17.7, -252), Vector3.new(8, 0.3, 1.6), 40)
end

local function buildMaintenanceRoom(parent: Instance)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"MaintenanceRoom",
		Vector3.new(0, 7, -275),
		Vector3.new(22, 14, 22),
		Color3.fromRGB(102, 100, 92),
		Color3.fromRGB(78, 76, 70),
		{
			plusZ = { fullOpen = true },
			minusZ = { fullOpen = true },
		}
	)

	-- Shovel prop leaning against -X wall
	local handleCFrame = CFrame.new(-10.2, 3.35, -275) * CFrame.Angles(0, 0, math.rad(14))
	local shovelHandle = GrayboxPrimitives.MakePart({
		name = "MaintenanceShovel",
		cframe = handleCFrame,
		size = Vector3.new(0.45, 4.6, 0.45),
		color = Color3.fromRGB(160, 114, 62),
		material = Enum.Material.Wood,
		canCollide = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(shovelHandle, Tags.Names.Interactable, {
		[Tags.Attributes.Id] = Tags.InteractableIds.MaintenanceShovel,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	table.insert(trackedPickups, shovelHandle)

	local shovelBlade = GrayboxPrimitives.MakePart({
		name = "MaintenanceShovelBlade",
		cframe = handleCFrame * CFrame.new(0, -2.55, 0),
		size = Vector3.new(0.22, 1.6, 1.4),
		color = Color3.fromRGB(190, 200, 212),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = room,
	})
	table.insert(trackedPickups, shovelBlade)

	GrayboxPrimitives.MakeSign(
		room,
		"SHOVEL",
		CFrame.lookAt(Vector3.new(-10.7, 6.2, -275), Vector3.new(-9.7, 6.2, -275)),
		Vector3.new(4.8, 1.2, 0.25),
		Color3.fromRGB(40, 36, 28),
		Color3.fromRGB(255, 220, 95)
	)

	-- Maintenance radio crate prop (homage to Bao's radio beat)
	GrayboxPrimitives.MakePart({
		name = "RadioCrate",
		position = Vector3.new(-8.2, 1.3, -269),
		size = Vector3.new(3.2, 2.6, 3.2),
		color = Color3.fromRGB(110, 84, 56),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "BaoRadioProp",
		position = Vector3.new(-8.2, 3.1, -269),
		size = Vector3.new(1.6, 1.0, 0.9),
		color = Color3.fromRGB(44, 54, 48),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "BaoRadioLight",
		position = Vector3.new(-7.7, 3.15, -268.52),
		size = Vector3.new(0.25, 0.25, 0.08),
		color = Color3.fromRGB(90, 255, 130),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = room,
	})

	-- Storage crates along +X wall
	GrayboxPrimitives.MakePart({
		name = "StorageCrate_1",
		position = Vector3.new(8.5, 1.8, -271),
		size = Vector3.new(3.6, 3.6, 4),
		color = Color3.fromRGB(108, 92, 66),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "StorageCrate_2",
		position = Vector3.new(8.5, 1.8, -279),
		size = Vector3.new(3.6, 3.6, 4),
		color = Color3.fromRGB(96, 86, 68),
		material = Enum.Material.Metal,
		parent = room,
	})

	GrayboxPrimitives.MakeSign(
		room,
		"SEWER GRATE — NEED SHOVEL",
		facePlusZ(Vector3.new(0, 12.2, -285.8)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(46, 38, 22),
		Color3.fromRGB(255, 198, 70)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"MaintenanceRoom",
		CHAPTER_NAME,
		CFrame.new(0, 5, -275),
		Vector3.new(20, 10, 20)
	)

	addCeilingLight(room, Vector3.new(0, 13.7, -275))
end

local function buildSewerTunnel(parent: Instance)
	-- Expanded 3-section sewer tunnel: Z [-511, -287] (224 studs long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"SewerTunnel",
		Vector3.new(0, 9, -399),
		Vector3.new(26, 18, 224),
		Color3.fromRGB(72, 82, 74),
		Color3.fromRGB(58, 66, 60),
		{
			omitFloor = true,
			plusZ = { width = 10, height = 11, offset = 0 },
			minusZ = { fullOpen = true },
		}
	)

	-- Solid exit grate (PartyGate) mounted inside Maintenance -> Sewer doorway
	local sewerGrate = GrayboxPrimitives.MakeDoor(
		room,
		"SewerGrate",
		CFrame.new(0, 5.5, -286.5),
		Vector3.new(10, 11, 0.8),
		ChapterConfig.Gates.SewerGrate,
		Color3.fromRGB(108, 88, 64),
		CHAPTER_NAME
	)
	addDoorSurfaceLabel(sewerGrate, "EXIT GRATE", Color3.fromRGB(235, 165, 45), true)
	table.insert(trackedGates, sewerGrate)

	-- Solid start ledge (Z: -298 to -286, top Y=0 down to basin bottom Y=-7)
	GrayboxPrimitives.MakePart({
		name = "SewerStartLedge",
		position = Vector3.new(0, -3.5, -292),
		size = Vector3.new(28, 7, 12),
		color = Color3.fromRGB(74, 80, 72),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Solid pre-rat landing (Z: -511 to -496, top Y=0 down to basin bottom Y=-7)
	GrayboxPrimitives.MakePart({
		name = "PreRatLanding",
		position = Vector3.new(0, -3.5, -503.5),
		size = Vector3.new(28, 7, 15),
		color = Color3.fromRGB(74, 80, 72),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Basin solid bottom floor (top Y=-7)
	GrayboxPrimitives.MakePart({
		name = "SewerBasinFloor",
		position = Vector3.new(0, -7.5, -397),
		size = Vector3.new(28, 1, 198),
		color = Color3.fromRGB(40, 48, 38),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Lower basin side walls (-X and +X from Y=-7 to Y=0)
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "BasinWall_MinusX" else "BasinWall_PlusX",
			position = Vector3.new(xSign * 13.5, -3.5, -397),
			size = Vector3.new(1, 7, 198),
			color = Color3.fromRGB(62, 70, 62),
			material = Enum.Material.Concrete,
			parent = room,
		})
	end

	-- Toxic sewage hazard volume spanning entire basin (Z: -496 to -298, Y: -7 to -2.5)
	local sewage = GrayboxPrimitives.MakePart({
		name = "SewageHazardVolume",
		position = Vector3.new(0, -4.75, -397),
		size = Vector3.new(26, 4.5, 198),
		color = Color3.fromRGB(76, 196, 58),
		material = Enum.Material.Neon,
		transparency = 0.25,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(sewage, Tags.Names.HazardVolume, {
		[Tags.Attributes.Kind] = Tags.HazardKinds.Sewage,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Decorative overhead side sewer pipes
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "SewerPipe_Left" else "SewerPipe_Right",
			size = Vector3.new(224, 2.2, 2.2),
			cframe = CFrame.new(xSign * 11.8, 10, -399) * CFrame.Angles(0, math.pi / 2, 0),
			shape = Enum.PartType.Cylinder,
			color = Color3.fromRGB(76, 86, 78),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = room,
		})
	end

	-- Section 1 Debris Platforms (5 zig-zag static rafts, gaps 3-5 studs)
	local section1Platforms = {
		{ order = 1, pos = Vector3.new(-3.5, -0.6, -306), size = Vector3.new(7, 1.2, 6) },
		{ order = 2, pos = Vector3.new(3.5, -0.6, -316), size = Vector3.new(7, 1.2, 6) },
		{ order = 3, pos = Vector3.new(-3.0, -0.4, -326), size = Vector3.new(7, 1.2, 6) },
		{ order = 4, pos = Vector3.new(3.0, -0.6, -336), size = Vector3.new(7, 1.2, 6) },
		{ order = 5, pos = Vector3.new(0.0, -0.6, -345), size = Vector3.new(7.5, 1.2, 6) },
	}
	for _, cfg in section1Platforms do
		local platform = GrayboxPrimitives.MakePart({
			name = `Debris_S1_{cfg.order}`,
			position = cfg.pos,
			size = cfg.size,
			color = Color3.fromRGB(122, 108, 86),
			material = Enum.Material.WoodPlanks,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(platform, Tags.Names.DebrisPlatform, {
			[Tags.Attributes.Section] = 1,
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		})
	end

	-- Mid-sewer safe checkpoint island between Sections 1 and 2 (Z: -364 to -352)
	GrayboxPrimitives.MakePart({
		name = "SewerRestIsland",
		position = Vector3.new(0, -0.6, -358),
		size = Vector3.new(18, 1.2, 12),
		color = Color3.fromRGB(108, 114, 104),
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"SewerMid",
		CHAPTER_NAME,
		Vector3.new(0, 0.1, -358),
		Vector3.new(8, 0.2, 6)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"SewerMidpoint",
		CHAPTER_NAME,
		CFrame.new(0, 5, -358),
		Vector3.new(18, 10, 12)
	)

	-- Section 2 Debris Platforms: 3 staggered sinking rafts flanked by solid pads
	local section2Platforms = {
		{
			order = 1,
			pos = Vector3.new(-4.0, -0.6, -372),
			size = Vector3.new(7.0, 1.2, 6.0),
			moving = false,
			phase = 0,
		},
		{
			order = 2,
			pos = Vector3.new(0.0, -0.6, -382),
			size = Vector3.new(7.5, 1.2, 6.0),
			moving = true,
			phase = 0,
		},
		{
			order = 3,
			pos = Vector3.new(4.0, -0.6, -392),
			size = Vector3.new(7.5, 1.2, 6.0),
			moving = true,
			phase = 2.3,
		},
		{
			order = 4,
			pos = Vector3.new(0.0, -0.6, -402),
			size = Vector3.new(7.5, 1.2, 6.0),
			moving = true,
			phase = 4.6,
		},
		{
			order = 5,
			pos = Vector3.new(-3.0, -0.6, -412),
			size = Vector3.new(7.0, 1.2, 6.0),
			moving = false,
			phase = 0,
		},
	}
	for _, cfg in section2Platforms do
		local platform = GrayboxPrimitives.MakePart({
			name = `Debris_S2_{cfg.order}`,
			position = cfg.pos,
			size = cfg.size,
			color = if cfg.moving
				then Color3.fromRGB(205, 128, 52)
				else Color3.fromRGB(122, 108, 86),
			material = Enum.Material.WoodPlanks,
			parent = room,
		})
		local attrs: { [string]: any } = {
			[Tags.Attributes.Section] = 2,
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		}
		if cfg.moving then
			attrs[Tags.Attributes.Moving] = true
			attrs[Tags.Attributes.Phase] = cfg.phase
		end
		GrayboxPrimitives.TagInstance(platform, Tags.Names.DebrisPlatform, attrs)
	end

	-- Second Sewer Rest Island with a spinning turbine hazard (Z: -432 to -420)
	GrayboxPrimitives.MakePart({
		name = "SewerTurbineIsland",
		position = Vector3.new(0, -0.6, -426),
		size = Vector3.new(18, 1.2, 12),
		color = Color3.fromRGB(102, 110, 102),
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "SewerTurbineHub",
		position = Vector3.new(0, 0.85, -426),
		size = Vector3.new(2.2, 1.7, 2.2),
		color = Color3.fromRGB(58, 64, 58),
		material = Enum.Material.Metal,
		parent = room,
	})
	makeSweepingHazard(
		room,
		"SewerTurbineSweeper",
		Vector3.new(0, 1.35, -426),
		Vector3.new(17, 0.75, 0.75),
		"Spin",
		"Y",
		0,
		1.55,
		0
	)

	-- Section 3: Moving Sewer Barges + Final Sprint Rafts (Z: -432 to -496)
	GrayboxPrimitives.MakePart({
		name = "SewerBargeDock_1",
		position = Vector3.new(0, -0.6, -440),
		size = Vector3.new(8.0, 1.2, 6.0),
		color = Color3.fromRGB(116, 108, 92),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	makeMovingPlatform(
		room,
		"SewerBarge_1",
		Vector3.new(0, -0.6, -450),
		Vector3.new(8.0, 1.2, 6.5),
		Color3.fromRGB(196, 122, 46),
		"X",
		5.5,
		1.3,
		0
	)
	GrayboxPrimitives.MakePart({
		name = "SewerBargeDock_2",
		position = Vector3.new(0, -0.6, -460),
		size = Vector3.new(8.5, 1.2, 6.0),
		color = Color3.fromRGB(116, 108, 92),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	makeMovingPlatform(
		room,
		"SewerBarge_2",
		Vector3.new(0, -0.6, -470),
		Vector3.new(8.0, 1.2, 6.5),
		Color3.fromRGB(196, 122, 46),
		"X",
		5.5,
		1.4,
		math.pi
	)

	local section3Platforms = {
		{
			order = 1,
			pos = Vector3.new(0.0, -0.6, -480),
			size = Vector3.new(7.5, 1.2, 6.0),
			moving = true,
			phase = 1.4,
		},
		{
			order = 2,
			pos = Vector3.new(0.0, -0.6, -489),
			size = Vector3.new(8.0, 1.2, 6.0),
			moving = false,
			phase = 0,
		},
	}
	for _, cfg in section3Platforms do
		local platform = GrayboxPrimitives.MakePart({
			name = `Debris_S3_{cfg.order}`,
			position = cfg.pos,
			size = cfg.size,
			color = if cfg.moving
				then Color3.fromRGB(205, 128, 52)
				else Color3.fromRGB(122, 108, 86),
			material = Enum.Material.WoodPlanks,
			parent = room,
		})
		local attrs: { [string]: any } = {
			[Tags.Attributes.Section] = 3,
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		}
		if cfg.moving then
			attrs[Tags.Attributes.Moving] = true
			attrs[Tags.Attributes.Phase] = cfg.phase
		end
		GrayboxPrimitives.TagInstance(platform, Tags.Names.DebrisPlatform, attrs)
	end

	-- Pre-rat checkpoint
	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"PreRat",
		CHAPTER_NAME,
		Vector3.new(0, 0.1, -504),
		Vector3.new(8, 0.2, 6)
	)

	local sewerSignPos = Vector3.new(0, 12.2, -298)
	local sewerSignSize = Vector3.new(13, 1.8, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"TOXIC SEWAGE — HOP THE DEBRIS",
		facePlusZ(sewerSignPos),
		sewerSignSize,
		Color3.fromRGB(24, 48, 24),
		Color3.fromRGB(140, 255, 110)
	)
	addOverheadSignRig(room, "SewerSignRig", sewerSignPos, sewerSignSize, 0, 26, 18)

	GrayboxPrimitives.MakeSign(
		room,
		"GIANT RAT LAIR AHEAD",
		facePlusZ(Vector3.new(0, 12.6, -510.6)),
		Vector3.new(11, 1.8, 0.3),
		Color3.fromRGB(54, 24, 24),
		Color3.fromRGB(255, 130, 110)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"SewerDrop",
		CHAPTER_NAME,
		CFrame.new(0, 5, -293),
		Vector3.new(24, 10, 10)
	)

	for _, lightZ in { -298, -330, -362, -396, -430, -464, -498 } do
		addCeilingLight(room, Vector3.new(0, 17.7, lightZ), Vector3.new(8, 0.3, 1.6), 44)
	end
end

local function buildBigKimPlushie(parent: Instance, basePosition: Vector3, lookAtZ: number)
	local model = Instance.new("Model")
	model.Name = "BigKimPlushie"
	model.Parent = parent

	-- Facing toward rat spawn
	local facing = CFrame.lookAt(basePosition, Vector3.new(0, basePosition.Y, lookAtZ))

	-- Suit torso
	GrayboxPrimitives.MakePart({
		name = "PlushieTorso",
		cframe = facing * CFrame.new(0, 0.85, 0),
		size = Vector3.new(1.5, 1.7, 1.1),
		color = Color3.fromRGB(36, 40, 48),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
	-- Red/gold royal tie
	GrayboxPrimitives.MakePart({
		name = "PlushieTie",
		cframe = facing * CFrame.new(0, 0.9, -0.58),
		size = Vector3.new(0.32, 1.1, 0.08),
		color = Color3.fromRGB(220, 48, 48),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
	-- Head
	GrayboxPrimitives.MakePart({
		name = "PlushieHead",
		cframe = facing * CFrame.new(0, 2.2, 0),
		size = Vector3.new(1.3, 1.2, 1.2),
		color = Color3.fromRGB(242, 206, 172),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
	-- Iconic boxy hair block
	GrayboxPrimitives.MakePart({
		name = "PlushieHair",
		cframe = facing * CFrame.new(0, 2.95, 0.02),
		size = Vector3.new(1.36, 0.45, 1.28),
		color = Color3.fromRGB(28, 28, 32),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
	-- Stubby arms
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "PlushieArmL" else "PlushieArmR",
			cframe = facing * CFrame.new(xSign * 1.0, 1.05, 0),
			size = Vector3.new(0.55, 1.0, 0.65),
			color = Color3.fromRGB(36, 40, 48),
			material = Enum.Material.Fabric,
			canCollide = false,
			parent = model,
		})
	end
end

local function buildRatArenaAndExit(parent: Instance)
	local arenaCenterZ = -532
	local ratSpawnZ = arenaCenterZ - 12 -- -544
	local arena = GrayboxPrimitives.MakeRoom(
		parent,
		"RatArena",
		Vector3.new(0, 9, arenaCenterZ),
		Vector3.new(46, 18, 40),
		Color3.fromRGB(78, 84, 78),
		Color3.fromRGB(64, 68, 66),
		{
			plusZ = { width = 12, height = 11, offset = 0 },
			minusZ = { width = 10, height = 11, offset = 0 },
		}
	)

	-- RatArena invisible bounds volume
	local arenaBounds = GrayboxPrimitives.MakePart({
		name = "RatArenaBounds",
		position = Vector3.new(0, 9, arenaCenterZ),
		size = Vector3.new(46, 18, 40),
		color = Color3.fromRGB(255, 100, 100),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = arena,
	})
	GrayboxPrimitives.TagInstance(arenaBounds, Tags.Names.RatArena, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- LooseGrate floor zone in center of arena
	local looseGrate = GrayboxPrimitives.MakePart({
		name = "LooseGrate",
		position = Vector3.new(0, 0.08, arenaCenterZ),
		size = Vector3.new(12, 0.16, 10),
		color = Color3.fromRGB(52, 56, 60),
		material = Enum.Material.DiamondPlate,
		canCollide = true,
		parent = arena,
	})
	GrayboxPrimitives.TagInstance(looseGrate, Tags.Names.LooseGrate, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Hatched grate markings on top surface
	local grateGui = Instance.new("SurfaceGui")
	grateGui.Name = "GrateSurface"
	grateGui.Face = Enum.NormalId.Top
	grateGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	grateGui.PixelsPerStud = 20
	grateGui.Parent = looseGrate
	for i = 1, 6 do
		local bar = Instance.new("Frame")
		bar.Size = UDim2.fromScale(0.06, 1)
		bar.Position = UDim2.fromScale((i - 0.5) / 6 - 0.03, 0)
		bar.BackgroundColor3 = Color3.fromRGB(20, 22, 24)
		bar.BorderSizePixel = 0
		bar.Parent = grateGui
	end
	for j = 1, 4 do
		local cross = Instance.new("Frame")
		cross.Size = UDim2.fromScale(1, 0.07)
		cross.Position = UDim2.fromScale(0, (j - 0.5) / 4 - 0.035)
		cross.BackgroundColor3 = Color3.fromRGB(26, 28, 30)
		cross.BorderSizePixel = 0
		cross.Parent = grateGui
	end

	-- High-contrast caution border frame around LooseGrate
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Front",
		position = Vector3.new(0, 0.06, arenaCenterZ + 5.3),
		size = Vector3.new(13.2, 0.12, 0.6),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Back",
		position = Vector3.new(0, 0.06, arenaCenterZ - 5.3),
		size = Vector3.new(13.2, 0.12, 0.6),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Left",
		position = Vector3.new(-6.3, 0.06, arenaCenterZ),
		size = Vector3.new(0.6, 0.12, 10),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Right",
		position = Vector3.new(6.3, 0.06, arenaCenterZ),
		size = Vector3.new(0.6, 0.12, 10),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})

	-- Visual rat spawn pad marker at north/back center
	GrayboxPrimitives.MakePart({
		name = "RatSpawnMarker",
		position = Vector3.new(0, 0.04, ratSpawnZ),
		size = Vector3.new(6, 0.08, 6),
		color = Color3.fromRGB(165, 58, 52),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.35,
		canCollide = false,
		castShadow = false,
		parent = arena,
	})

	-- PlushieStation right in player entry sightline facing BOTH rat spawn and LooseGrate
	local pedestalPos = Vector3.new(5, 1.6, arenaCenterZ + 8)
	local plushieStation = GrayboxPrimitives.MakePart({
		name = "PlushieStation",
		position = pedestalPos,
		size = Vector3.new(2.8, 3.2, 2.8),
		color = Color3.fromRGB(220, 178, 62),
		material = Enum.Material.SmoothPlastic,
		parent = arena,
	})
	GrayboxPrimitives.TagInstance(plushieStation, Tags.Names.PlushieStation, {
		[Tags.Attributes.Id] = Tags.InteractableIds.PlushieStation,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	local stationLight = Instance.new("PointLight")
	stationLight.Brightness = 1.6
	stationLight.Range = 16
	stationLight.Color = Color3.fromRGB(255, 224, 120)
	stationLight.Parent = plushieStation

	buildBigKimPlushie(arena, Vector3.new(pedestalPos.X, 3.2, pedestalPos.Z), ratSpawnZ)

	GrayboxPrimitives.MakeSign(
		arena,
		"BIG KIM PLUSHIE",
		facePlusZ(Vector3.new(pedestalPos.X, 2.1, pedestalPos.Z + 1.48)),
		Vector3.new(2.6, 1.1, 0.16),
		Color3.fromRGB(58, 42, 18),
		Color3.fromRGB(255, 228, 96)
	)

	-- Gated sewer exit (PartyGate) + 3 dark-to-bright progress lights
	local ratExitGate = GrayboxPrimitives.MakeDoor(
		arena,
		"RatExitGate",
		CFrame.new(0, 5.5, arenaCenterZ - 20.5),
		Vector3.new(10, 11, 1.0),
		ChapterConfig.Gates.RatExitGate,
		Color3.fromRGB(72, 76, 86),
		CHAPTER_NAME
	)
	addDoorSurfaceLabel(ratExitGate, "LOCKED EXIT", Color3.fromRGB(220, 82, 70), false)
	table.insert(trackedGates, ratExitGate)

	-- Backing panel for progress indicator lights
	GrayboxPrimitives.MakePart({
		name = "StageLightPanel",
		position = Vector3.new(0, 12.6, arenaCenterZ - 19.9),
		size = Vector3.new(9.8, 2.4, 0.3),
		color = Color3.fromRGB(28, 30, 34),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = arena,
	})
	for i, xPos in { -3.2, 0, 3.2 } do
		local stageLight = GrayboxPrimitives.MakePart({
			name = `StageLight{i}`,
			position = Vector3.new(xPos, 12.6, arenaCenterZ - 19.65),
			size = Vector3.new(2.2, 1.4, 0.5),
			color = DIM_LIGHT_COLOR,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = arena,
		})
		table.insert(trackedStageLights, stageLight)
	end

	GrayboxPrimitives.MakeSign(
		arena,
		"EXIT GATE — 3 HITS",
		facePlusZ(Vector3.new(0, 15.2, arenaCenterZ - 19.7)),
		Vector3.new(10, 1.6, 0.3),
		Color3.fromRGB(26, 36, 30),
		Color3.fromRGB(165, 245, 165)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		arena,
		"RatArenaEntry",
		CHAPTER_NAME,
		CFrame.new(0, 5, arenaCenterZ + 13),
		Vector3.new(26, 10, 12)
	)

	addCeilingLight(arena, Vector3.new(-10, 17.7, arenaCenterZ + 7), Vector3.new(8, 0.3, 1.6), 44)
	addCeilingLight(arena, Vector3.new(10, 17.7, arenaCenterZ + 7), Vector3.new(8, 0.3, 1.6), 44)
	addCeilingLight(arena, Vector3.new(0, 17.7, arenaCenterZ - 10), Vector3.new(10, 0.3, 1.8), 48)

	-- Expanded Escape Shaft Climb beyond RatExitGate (Z: -635 to -553, height 28)
	local exitShaft = GrayboxPrimitives.MakeRoom(
		parent,
		"EscapeShaft",
		Vector3.new(0, 14, -594),
		Vector3.new(20, 28, 82),
		Color3.fromRGB(84, 102, 88),
		Color3.fromRGB(68, 80, 72),
		{
			plusZ = { fullOpen = true },
		}
	)

	-- Seal upper sky gap above RatArena ceiling (Y: 19..29) at Z = -552.5
	GrayboxPrimitives.MakePart({
		name = "Wall_PlusZ_UpperBulkhead",
		position = Vector3.new(0, 24, -552.5),
		size = Vector3.new(22, 10, 1),
		color = Color3.fromRGB(84, 102, 88),
		material = Enum.Material.Concrete,
		parent = exitShaft,
	})

	GrayboxPrimitives.MakeNarrativeZone(
		exitShaft,
		"EscapeShaft",
		CHAPTER_NAME,
		CFrame.new(0, 5, -560),
		Vector3.new(18, 10, 10)
	)

	local supportMetalColor = Color3.fromRGB(54, 62, 58)

	-- Ascending stepped maintenance climb from Y=0 up to the lift with steel supports
	local climbSteps = {
		{ x = -4.0, y = 1.5, z = -566, w = 7.5, l = 6.0, wallSign = -1 },
		{ x = 4.0, y = 3.5, z = -576, w = 7.5, l = 6.0, wallSign = 1 },
		{ x = -4.0, y = 5.5, z = -586, w = 7.5, l = 6.0, wallSign = -1 },
		{ x = 0.0, y = 7.5, z = -596, w = 8.5, l = 6.0, wallSign = 0 },
	}
	for i, step in climbSteps do
		GrayboxPrimitives.MakePart({
			name = `EscapeStep_{i}`,
			position = Vector3.new(step.x, step.y, step.z),
			size = Vector3.new(step.w, 1.0, step.l),
			color = Color3.fromRGB(118, 134, 122),
			material = Enum.Material.DiamondPlate,
			parent = exitShaft,
		})

		local legHeight = step.y - 0.5
		if step.wallSign ~= 0 then
			for _, xSign in { -1, 1 } do
				GrayboxPrimitives.MakePart({
					name = `EscapeStep_{i}_Support_{if xSign < 0 then "L" else "R"}`,
					position = Vector3.new(
						step.x + xSign * (step.w * 0.34),
						legHeight * 0.5,
						step.z
					),
					size = Vector3.new(0.6, legHeight, 0.6),
					color = supportMetalColor,
					material = Enum.Material.Metal,
					canCollide = false,
					parent = exitShaft,
				})
			end
			local bracketX = step.wallSign * 8.875
			for _, zSign in { -1, 1 } do
				GrayboxPrimitives.MakePart({
					name = `EscapeStep_{i}_WallBracket_{if zSign < 0 then "B" else "F"}`,
					position = Vector3.new(bracketX, step.y - 0.25, step.z + zSign * 2.0),
					size = Vector3.new(2.25, 0.5, 0.7),
					color = supportMetalColor,
					material = Enum.Material.Metal,
					canCollide = false,
					parent = exitShaft,
				})
			end
		else
			for _, xSign in { -1, 1 } do
				for _, zSign in { -1, 1 } do
					GrayboxPrimitives.MakePart({
						name = `EscapeStep_{i}_Leg_{if xSign < 0 then "L" else "R"}_{if zSign
								< 0
							then "B"
							else "F"}`,
						position = Vector3.new(
							step.x + xSign * 3.5,
							legHeight * 0.5,
							step.z + zSign * 2.3
						),
						size = Vector3.new(0.6, legHeight, 0.6),
						color = supportMetalColor,
						material = Enum.Material.Metal,
						canCollide = false,
						parent = exitShaft,
					})
				end
			end
			for _, zSign in { -1, 1 } do
				GrayboxPrimitives.MakePart({
					name = `EscapeStep_{i}_TieBeam_{if zSign < 0 then "B" else "F"}`,
					position = Vector3.new(step.x, 3.5, step.z + zSign * 2.3),
					size = Vector3.new(7.0, 0.45, 0.45),
					color = supportMetalColor,
					material = Enum.Material.Metal,
					canCollide = false,
					parent = exitShaft,
				})
			end
		end
	end

	-- Vertical guide rails & wall tie-bars for EscapeShaftLift
	local liftRailColor = Color3.fromRGB(52, 60, 56)
	for _, xSign in { -1, 1 } do
		local sideLabel = if xSign < 0 then "Left" else "Right"
		GrayboxPrimitives.MakePart({
			name = `EscapeLiftRail_{sideLabel}`,
			position = Vector3.new(xSign * 4.55, 14, -607),
			size = Vector3.new(0.6, 28, 0.7),
			color = liftRailColor,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = exitShaft,
		})
		for _, tieY in { 6, 14, 22 } do
			GrayboxPrimitives.MakePart({
				name = `EscapeLiftTieBar_{sideLabel}_{tieY}`,
				position = Vector3.new(xSign * 7.425, tieY, -607),
				size = Vector3.new(5.15, 0.45, 0.5),
				color = liftRailColor,
				material = Enum.Material.Metal,
				canCollide = false,
				parent = exitShaft,
			})
		end
	end

	-- Vertical maintenance lift riding from Y=7.5 up to Y=14.5
	makeMovingPlatform(
		exitShaft,
		"EscapeShaftLift",
		Vector3.new(0, 11.0, -607),
		Vector3.new(8.5, 1.2, 7.0),
		Color3.fromRGB(58, 178, 112),
		"Y",
		3.5,
		1.35,
		0
	)

	-- Elevated surface exit catwalk widened to span full 20-stud shaft width (Z: -635 to -613, Y=14)
	GrayboxPrimitives.MakePart({
		name = "SurfaceExitCatwalk",
		position = Vector3.new(0, 14.0, -624),
		size = Vector3.new(20, 1.2, 22),
		color = Color3.fromRGB(108, 128, 112),
		material = Enum.Material.Concrete,
		parent = exitShaft,
	})
	for i, beamZ in { -614.5, -624, -633.5 } do
		GrayboxPrimitives.MakePart({
			name = `SurfaceCatwalkBeam_{i}`,
			position = Vector3.new(0, 13.0, beamZ),
			size = Vector3.new(20, 0.8, 0.7),
			color = supportMetalColor,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = exitShaft,
		})
	end
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `SurfaceCatwalkColumn_{if xSign < 0 then "L" else "R"}`,
			position = Vector3.new(xSign * 9.2, 6.7, -614.5),
			size = Vector3.new(0.8, 13.4, 0.8),
			color = supportMetalColor,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = exitShaft,
		})
	end

	local sewerExit = GrayboxPrimitives.MakePart({
		name = "SewerExit",
		position = Vector3.new(0, 19.2, -629),
		size = Vector3.new(14, 10, 6),
		color = Color3.fromRGB(68, 235, 125),
		material = Enum.Material.Neon,
		transparency = 0.7,
		canCollide = false,
		castShadow = false,
		parent = exitShaft,
	})
	GrayboxPrimitives.TagInstance(sewerExit, Tags.Names.SewerExit, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	local climbSignPos = Vector3.new(0, 15.8, -562)
	local climbSignSize = Vector3.new(12, 2.0, 0.3)
	GrayboxPrimitives.MakeSign(
		exitShaft,
		"CLIMB TO THE SURFACE!",
		facePlusZ(climbSignPos),
		climbSignSize,
		Color3.fromRGB(22, 92, 48),
		Color3.fromRGB(235, 255, 235)
	)
	addOverheadSignRig(exitShaft, "ClimbSignRig", climbSignPos, climbSignSize, 0, 20, 28)
	GrayboxPrimitives.MakeSign(
		exitShaft,
		"SURFACE EXIT",
		facePlusZ(Vector3.new(0, 22.0, -634.4)),
		Vector3.new(11, 3.2, 0.3),
		Color3.fromRGB(22, 120, 56),
		Color3.fromRGB(245, 255, 245)
	)

	addCeilingLight(exitShaft, Vector3.new(0, 27.6, -568), Vector3.new(8, 0.3, 1.6), 44)
	addCeilingLight(exitShaft, Vector3.new(0, 27.6, -598), Vector3.new(8, 0.3, 1.6), 44)
	addCeilingLight(exitShaft, Vector3.new(0, 27.6, -626), Vector3.new(8, 0.3, 1.6), 44)
end

function Chapter1Builder.Build(parent: Instance?): Folder
	local targetParent: Instance = parent or Workspace
	local existing = targetParent:FindFirstChild(CHAPTER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	trackedGates = {}
	trackedPickups = {}
	trackedStageLights = {}

	local folder = Instance.new("Folder")
	folder.Name = CHAPTER_NAME
	folder.Parent = targetParent
	currentFolder = folder

	buildOpeningRoom(folder)
	buildPrisonCell(folder)
	buildGuardCorridor(folder)
	buildLaserRoom(folder)
	buildSecurityCatwalk(folder)
	buildMaintenanceRoom(folder)
	buildSewerTunnel(folder)
	buildRatArenaAndExit(folder)

	Chapter1Builder.ResetVisuals()

	return folder
end

function Chapter1Builder.ResetVisuals()
	-- Restore tracked PartyGate parts (fallback to CollectionService lookup if needed)
	local gatesToReset: { Instance } = {}
	if #trackedGates > 0 then
		for _, gate in trackedGates do
			table.insert(gatesToReset, gate)
		end
	else
		for _, gate in CollectionService:GetTagged(Tags.Names.PartyGate) do
			if gate:GetAttribute(Tags.Attributes.Chapter) == CHAPTER_NAME then
				table.insert(gatesToReset, gate)
			end
		end
	end

	for _, gate in gatesToReset do
		if gate:IsA("BasePart") then
			local closedCFrame = gate:GetAttribute("ClosedCFrame")
			if typeof(closedCFrame) == "CFrame" then
				gate.CFrame = closedCFrame
			end
			local closedTransparency = gate:GetAttribute("ClosedTransparency")
			if type(closedTransparency) == "number" then
				gate.Transparency = closedTransparency
			else
				gate.Transparency = 0
			end
			gate.CanCollide = true
		end
	end

	-- Restore ToiletShard and MaintenanceShovel visibility
	for _, pickup in trackedPickups do
		if pickup.Parent ~= nil then
			pickup.Transparency = 0
		end
	end
	if #trackedPickups == 0 then
		for _, inst in CollectionService:GetTagged(Tags.Names.Interactable) do
			local id = inst:GetAttribute(Tags.Attributes.Id)
			if
				(
					id == Tags.InteractableIds.ToiletShard
					or id == Tags.InteractableIds.MaintenanceShovel
				) and inst:IsA("BasePart")
			then
				inst.Transparency = 0
			end
		end
	end

	-- Reset StageLight1..3 on RatExitGate to dim
	if #trackedStageLights > 0 then
		for _, lightPart in trackedStageLights do
			if lightPart.Parent ~= nil then
				lightPart.Color = DIM_LIGHT_COLOR
				lightPart.Material = Enum.Material.SmoothPlastic
			end
		end
	elseif currentFolder ~= nil then
		for i = 1, 3 do
			local lightInst = currentFolder:FindFirstChild(`StageLight{i}`, true)
			if lightInst ~= nil and lightInst:IsA("BasePart") then
				lightInst.Color = DIM_LIGHT_COLOR
				lightInst.Material = Enum.Material.SmoothPlastic
			end
		end
	end
end

function Chapter1Builder.GetFolder(): Folder?
	if currentFolder ~= nil and currentFolder.Parent ~= nil then
		return currentFolder
	end
	local existing = Workspace:FindFirstChild(CHAPTER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		currentFolder = existing
		return existing
	end
	return nil
end

return Chapter1Builder
