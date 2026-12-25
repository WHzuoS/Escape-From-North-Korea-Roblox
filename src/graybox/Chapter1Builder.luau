--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent:WaitForChild("GrayboxPrimitives"))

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
		color = Color3.fromRGB(240, 244, 225),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Brightness = 1.4
	light.Range = range or 32
	light.Color = Color3.fromRGB(245, 242, 230)
	light.Parent = fixture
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
			minusZ = { width = 10, height = 11, offset = 0 },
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
		color = Color3.fromRGB(220, 222, 224),
		material = Enum.Material.SmoothPlastic,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ToiletTank",
		position = Vector3.new(-7.6, 2.5, -10),
		size = Vector3.new(1.1, 2.2, 2.6),
		color = Color3.fromRGB(220, 222, 224),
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
		color = Color3.fromRGB(175, 235, 255),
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

	-- Locked cell door (PartyGate)
	local cellDoor = GrayboxPrimitives.MakeDoor(
		room,
		"CellDoor",
		CFrame.new(0, 5.5, -16.5),
		Vector3.new(10, 11, 0.8),
		ChapterConfig.Gates.CellDoor,
		Color3.fromRGB(84, 92, 102),
		CHAPTER_NAME
	)
	addDoorSurfaceLabel(cellDoor, "CELL DOOR", Color3.fromRGB(235, 180, 50), true)
	table.insert(trackedGates, cellDoor)

	GrayboxPrimitives.MakeSign(
		room,
		"CELL DOOR — NEED SHARP TOOL",
		facePlusZ(Vector3.new(0, 12.2, -15.8)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(38, 30, 26),
		Color3.fromRGB(255, 205, 85)
	)

	addCeilingLight(room, Vector3.new(0, 13.7, -6))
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
		}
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

	-- Alternating low cover crates (leave wide central sightline)
	local cratePositions = {
		Vector3.new(-5.5, 2, -32),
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

	addCeilingLight(room, Vector3.new(0, 13.7, -34))
	addCeilingLight(room, Vector3.new(0, 13.7, -58))
	addCeilingLight(room, Vector3.new(0, 13.7, -76))
end

local function buildLaserRoom(parent: Instance)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"LaserRoom",
		Vector3.new(0, 7, -120),
		Vector3.new(16, 14, 68),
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
		position = Vector3.new(0, 0.04, -99),
		size = Vector3.new(16, 0.08, 1.0),
		color = Color3.fromRGB(235, 185, 45),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		castShadow = false,
		parent = room,
	})

	GrayboxPrimitives.MakeSign(
		room,
		"LASER ROOM — TIME YOUR CROSSING",
		facePlusZ(Vector3.new(0, 12.0, -99)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(52, 22, 24),
		Color3.fromRGB(255, 110, 100)
	)

	-- Four LaserEmitter mount pairs along left/right walls at jumpable heights
	local laserConfigs = {
		{ order = 1, z = -106, y = 2.5 },
		{ order = 2, z = -117, y = 2.8 },
		{ order = 3, z = -128, y = 2.5 },
		{ order = 4, z = -139, y = 3.2 },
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
		GrayboxPrimitives.MakePart({
			name = `{pairId}_StartLens`,
			position = Vector3.new(-6.75, cfg.y, cfg.z),
			size = Vector3.new(0.2, 0.6, 0.6),
			color = Color3.fromRGB(255, 65, 65),
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = room,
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
		GrayboxPrimitives.MakePart({
			name = `{pairId}_EndLens`,
			position = Vector3.new(6.75, cfg.y, cfg.z),
			size = Vector3.new(0.2, 0.6, 0.6),
			color = Color3.fromRGB(255, 65, 65),
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
	end

	addCeilingLight(room, Vector3.new(0, 13.7, -94))
	addCeilingLight(room, Vector3.new(0, 13.7, -122))
	addCeilingLight(room, Vector3.new(0, 13.7, -148))
end

local function buildMaintenanceRoom(parent: Instance)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"MaintenanceRoom",
		Vector3.new(0, 7, -166),
		Vector3.new(22, 14, 22),
		Color3.fromRGB(102, 100, 92),
		Color3.fromRGB(78, 76, 70),
		{
			plusZ = { width = 10, height = 11, offset = 0 },
			minusZ = { fullOpen = true },
		}
	)

	-- Shovel prop leaning against -X wall
	local shovelHandle = GrayboxPrimitives.MakePart({
		name = "MaintenanceShovel",
		cframe = CFrame.new(-9.6, 2.8, -166) * CFrame.Angles(0, 0, math.rad(-14)),
		size = Vector3.new(0.45, 5.2, 0.45),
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
		cframe = CFrame.new(-9.05, 0.75, -166) * CFrame.Angles(0, 0, math.rad(-14)),
		size = Vector3.new(0.25, 1.8, 1.4),
		color = Color3.fromRGB(190, 200, 212),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = room,
	})
	table.insert(trackedPickups, shovelBlade)

	GrayboxPrimitives.MakeSign(
		room,
		"SHOVEL",
		CFrame.lookAt(Vector3.new(-10.7, 6.2, -166), Vector3.new(-9.7, 6.2, -166)),
		Vector3.new(4.8, 1.2, 0.25),
		Color3.fromRGB(40, 36, 28),
		Color3.fromRGB(255, 220, 95)
	)

	-- Maintenance radio crate prop (homage to Bao's radio beat)
	GrayboxPrimitives.MakePart({
		name = "RadioCrate",
		position = Vector3.new(-8.2, 1.3, -160),
		size = Vector3.new(3.2, 2.6, 3.2),
		color = Color3.fromRGB(110, 84, 56),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "BaoRadioProp",
		position = Vector3.new(-8.2, 3.1, -160),
		size = Vector3.new(1.6, 1.0, 0.9),
		color = Color3.fromRGB(44, 54, 48),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "BaoRadioLight",
		position = Vector3.new(-7.7, 3.15, -159.52),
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
		position = Vector3.new(8.5, 1.8, -162),
		size = Vector3.new(3.6, 3.6, 4),
		color = Color3.fromRGB(108, 92, 66),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "StorageCrate_2",
		position = Vector3.new(8.5, 1.8, -170),
		size = Vector3.new(3.6, 3.6, 4),
		color = Color3.fromRGB(96, 86, 68),
		material = Enum.Material.Metal,
		parent = room,
	})

	GrayboxPrimitives.MakeSign(
		room,
		"SEWER GRATE — NEED SHOVEL",
		facePlusZ(Vector3.new(0, 12.2, -176.8)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(46, 38, 22),
		Color3.fromRGB(255, 198, 70)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"MaintenanceRoom",
		CHAPTER_NAME,
		CFrame.new(0, 5, -166),
		Vector3.new(20, 10, 20)
	)

	addCeilingLight(room, Vector3.new(0, 13.7, -166))
end

local function buildSewerTunnel(parent: Instance)
	-- Upper shell from Y=0 to Y=18, floor omitted so we can build the sunken sewage basin
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"SewerTunnel",
		Vector3.new(0, 9, -237),
		Vector3.new(26, 18, 118),
		Color3.fromRGB(72, 82, 74),
		Color3.fromRGB(58, 66, 60),
		{
			omitFloor = true,
			plusZ = { width = 10, height = 11, offset = 0 },
			minusZ = { fullOpen = true },
		}
	)

	-- Solid exit grate (PartyGate) mounted inside Sewer Tunnel's +Z doorway
	local sewerGrate = GrayboxPrimitives.MakeDoor(
		room,
		"SewerGrate",
		CFrame.new(0, 5.5, -177.5),
		Vector3.new(10, 11, 0.8),
		ChapterConfig.Gates.SewerGrate,
		Color3.fromRGB(108, 88, 64),
		CHAPTER_NAME
	)
	addDoorSurfaceLabel(sewerGrate, "EXIT GRATE", Color3.fromRGB(235, 165, 45), true)
	table.insert(trackedGates, sewerGrate)

	-- Solid start ledge (Z: -188 to -177, top Y=0 down to basin bottom Y=-7)
	GrayboxPrimitives.MakePart({
		name = "SewerStartLedge",
		position = Vector3.new(0, -3.5, -182.5),
		size = Vector3.new(28, 7, 11),
		color = Color3.fromRGB(74, 80, 72),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Solid pre-rat landing (Z: -296 to -281, top Y=0 down to basin bottom Y=-7)
	GrayboxPrimitives.MakePart({
		name = "PreRatLanding",
		position = Vector3.new(0, -3.5, -288.5),
		size = Vector3.new(28, 7, 15),
		color = Color3.fromRGB(74, 80, 72),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Basin solid bottom floor (top Y=-7)
	GrayboxPrimitives.MakePart({
		name = "SewerBasinFloor",
		position = Vector3.new(0, -7.5, -234.5),
		size = Vector3.new(28, 1, 93),
		color = Color3.fromRGB(40, 48, 38),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Lower basin side walls (-X and +X from Y=-7 to Y=0)
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "BasinWall_MinusX" else "BasinWall_PlusX",
			position = Vector3.new(xSign * 13.5, -3.5, -234.5),
			size = Vector3.new(1, 7, 93),
			color = Color3.fromRGB(62, 70, 62),
			material = Enum.Material.Concrete,
			parent = room,
		})
	end

	-- Toxic sewage hazard volume spanning basin (Z: -281 to -188, Y: -7 to -2.5)
	local sewage = GrayboxPrimitives.MakePart({
		name = "SewageHazardVolume",
		position = Vector3.new(0, -4.75, -234.5),
		size = Vector3.new(26, 4.5, 93),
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
			size = Vector3.new(118, 2.2, 2.2),
			cframe = CFrame.new(xSign * 11.8, 10, -237) * CFrame.Angles(0, math.pi / 2, 0),
			shape = Enum.PartType.Cylinder,
			color = Color3.fromRGB(76, 86, 78),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = room,
		})
	end

	-- Section 1 Debris Platforms (gaps 4-5 studs, well within comfortable jump range)
	local section1Platforms = {
		{ order = 1, pos = Vector3.new(-3.5, -0.6, -196), size = Vector3.new(7, 1.2, 6) },
		{ order = 2, pos = Vector3.new(3.5, -0.6, -206), size = Vector3.new(7, 1.2, 6) },
		{ order = 3, pos = Vector3.new(-3.0, -0.4, -216), size = Vector3.new(7, 1.2, 6) },
		{ order = 4, pos = Vector3.new(3.0, -0.6, -226), size = Vector3.new(7, 1.2, 6) },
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

	-- Mid-sewer safe rest island between sections 1 and 2
	GrayboxPrimitives.MakePart({
		name = "SewerRestIsland",
		position = Vector3.new(0, -0.6, -236),
		size = Vector3.new(16, 1.2, 6),
		color = Color3.fromRGB(108, 114, 104),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Section 2 Debris Platforms (includes one moving raft in the middle)
	local section2Platforms = {
		{
			order = 1,
			pos = Vector3.new(-4.0, -0.6, -246),
			size = Vector3.new(6.5, 1.2, 5.5),
			moving = false,
		},
		{
			order = 2,
			pos = Vector3.new(0.0, -0.6, -255),
			size = Vector3.new(7.5, 1.2, 6),
			moving = true,
		},
		{
			order = 3,
			pos = Vector3.new(4.0, -0.6, -264),
			size = Vector3.new(6.5, 1.2, 5.5),
			moving = false,
		},
		{
			order = 4,
			pos = Vector3.new(0.0, -0.6, -273),
			size = Vector3.new(7.5, 1.2, 6),
			moving = false,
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
		end
		GrayboxPrimitives.TagInstance(platform, Tags.Names.DebrisPlatform, attrs)
	end

	-- Pre-rat checkpoint
	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"PreRat",
		CHAPTER_NAME,
		Vector3.new(0, 0.1, -289),
		Vector3.new(8, 0.2, 6)
	)

	GrayboxPrimitives.MakeSign(
		room,
		"TOXIC SEWAGE — HOP THE DEBRIS",
		facePlusZ(Vector3.new(0, 12.2, -188)),
		Vector3.new(13, 1.8, 0.3),
		Color3.fromRGB(24, 48, 24),
		Color3.fromRGB(140, 255, 110)
	)

	GrayboxPrimitives.MakeSign(
		room,
		"GIANT RAT LAIR AHEAD",
		facePlusZ(Vector3.new(0, 12.6, -295.6)),
		Vector3.new(11, 1.8, 0.3),
		Color3.fromRGB(54, 24, 24),
		Color3.fromRGB(255, 130, 110)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"SewerDrop",
		CHAPTER_NAME,
		CFrame.new(0, 5, -183),
		Vector3.new(24, 10, 10)
	)

	addCeilingLight(room, Vector3.new(0, 17.7, -188), Vector3.new(8, 0.3, 1.6), 40)
	addCeilingLight(room, Vector3.new(0, 17.7, -216), Vector3.new(8, 0.3, 1.6), 40)
	addCeilingLight(room, Vector3.new(0, 17.7, -246), Vector3.new(8, 0.3, 1.6), 40)
	addCeilingLight(room, Vector3.new(0, 17.7, -276), Vector3.new(8, 0.3, 1.6), 40)
end

local function buildBigKimPlushie(parent: Instance, basePosition: Vector3)
	local model = Instance.new("Model")
	model.Name = "BigKimPlushie"
	model.Parent = parent

	-- Facing toward rat spawn at (0, 0, -329)
	local facing = CFrame.lookAt(basePosition, Vector3.new(0, basePosition.Y, -329))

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
	local arena = GrayboxPrimitives.MakeRoom(
		parent,
		"RatArena",
		Vector3.new(0, 9, -317),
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
		position = Vector3.new(0, 9, -317),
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
		position = Vector3.new(0, 0.08, -317),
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
		position = Vector3.new(0, 0.06, -311.7),
		size = Vector3.new(13.2, 0.12, 0.6),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Back",
		position = Vector3.new(0, 0.06, -322.3),
		size = Vector3.new(13.2, 0.12, 0.6),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Left",
		position = Vector3.new(-6.3, 0.06, -317),
		size = Vector3.new(0.6, 0.12, 10),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Right",
		position = Vector3.new(6.3, 0.06, -317),
		size = Vector3.new(0.6, 0.12, 10),
		color = Color3.fromRGB(235, 185, 45),
		canCollide = false,
		parent = arena,
	})

	-- Visual rat spawn pad marker at north/back center
	GrayboxPrimitives.MakePart({
		name = "RatSpawnMarker",
		position = Vector3.new(0, 0.04, -329),
		size = Vector3.new(6, 0.08, 6),
		color = Color3.fromRGB(165, 58, 52),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.35,
		canCollide = false,
		castShadow = false,
		parent = arena,
	})

	-- PlushieStation right in player entry sightline facing BOTH rat spawn and LooseGrate
	local pedestalPos = Vector3.new(5, 1.6, -309)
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

	buildBigKimPlushie(arena, Vector3.new(pedestalPos.X, 3.2, pedestalPos.Z))

	GrayboxPrimitives.MakeSign(
		arena,
		"BIG KIM PLUSHIE",
		facePlusZ(Vector3.new(pedestalPos.X, 7.6, pedestalPos.Z)),
		Vector3.new(6.8, 1.3, 0.25),
		Color3.fromRGB(58, 42, 18),
		Color3.fromRGB(255, 228, 96)
	)

	-- Gated sewer exit (PartyGate) + 3 dark-to-bright progress lights
	local ratExitGate = GrayboxPrimitives.MakeDoor(
		arena,
		"RatExitGate",
		CFrame.new(0, 5.5, -337.5),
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
		position = Vector3.new(0, 12.6, -336.9),
		size = Vector3.new(9.8, 2.4, 0.3),
		color = Color3.fromRGB(28, 30, 34),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = arena,
	})
	for i, xPos in { -3.2, 0, 3.2 } do
		local stageLight = GrayboxPrimitives.MakePart({
			name = `StageLight{i}`,
			position = Vector3.new(xPos, 12.6, -336.65),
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
		facePlusZ(Vector3.new(0, 15.2, -336.7)),
		Vector3.new(10, 1.6, 0.3),
		Color3.fromRGB(26, 36, 30),
		Color3.fromRGB(165, 245, 165)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		arena,
		"RatArenaEntry",
		CHAPTER_NAME,
		CFrame.new(0, 5, -304),
		Vector3.new(26, 10, 12)
	)

	addCeilingLight(arena, Vector3.new(-10, 17.7, -310), Vector3.new(8, 0.3, 1.6), 44)
	addCeilingLight(arena, Vector3.new(10, 17.7, -310), Vector3.new(8, 0.3, 1.6), 44)
	addCeilingLight(arena, Vector3.new(0, 17.7, -327), Vector3.new(10, 0.3, 1.8), 48)

	-- Short Exit Tunnel beyond RatExitGate
	local exitTunnel = GrayboxPrimitives.MakeRoom(
		parent,
		"ExitTunnel",
		Vector3.new(0, 7, -349),
		Vector3.new(14, 14, 22),
		Color3.fromRGB(88, 108, 92),
		Color3.fromRGB(72, 86, 74),
		{
			plusZ = { fullOpen = true },
		}
	)

	local sewerExit = GrayboxPrimitives.MakePart({
		name = "SewerExit",
		position = Vector3.new(0, 5, -354),
		size = Vector3.new(12, 10, 6),
		color = Color3.fromRGB(68, 235, 125),
		material = Enum.Material.Neon,
		transparency = 0.7,
		canCollide = false,
		castShadow = false,
		parent = exitTunnel,
	})
	GrayboxPrimitives.TagInstance(sewerExit, Tags.Names.SewerExit, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	GrayboxPrimitives.MakeSign(
		exitTunnel,
		"EXIT",
		facePlusZ(Vector3.new(0, 8, -359.4)),
		Vector3.new(8, 3.2, 0.3),
		Color3.fromRGB(22, 120, 56),
		Color3.fromRGB(245, 255, 245)
	)

	addCeilingLight(exitTunnel, Vector3.new(0, 13.7, -348))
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
