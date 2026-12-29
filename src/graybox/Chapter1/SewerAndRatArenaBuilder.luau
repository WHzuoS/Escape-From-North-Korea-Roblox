--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))

local CHAPTER_NAME = Chapter1Layout.ChapterName
local CX = Chapter1Layout.SEWER_CENTER_X -- 116
local SY = Chapter1Layout.SEWER_Y -- -60
local DIM_LIGHT_COLOR = Color3.fromRGB(45, 50, 55)

local SewerAndRatArenaBuilder = {}

local function buildBigKimPlushie(parent: Instance, basePosition: Vector3, lookAtZ: number)
	local model = Instance.new("Model")
	model.Name = "BigKimPlushie"
	model.Parent = parent

	local facing = CFrame.lookAt(basePosition, Vector3.new(basePosition.X, basePosition.Y, lookAtZ))

	GrayboxPrimitives.MakePart({
		name = "PlushieTorso",
		cframe = facing * CFrame.new(0, 0.85, 0),
		size = Vector3.new(1.5, 1.7, 1.1),
		color = Color3.fromRGB(36, 40, 48),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "PlushieTie",
		cframe = facing * CFrame.new(0, 0.9, -0.58),
		size = Vector3.new(0.32, 1.1, 0.08),
		color = Color3.fromRGB(220, 48, 48),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "PlushieHead",
		cframe = facing * CFrame.new(0, 2.2, 0),
		size = Vector3.new(1.3, 1.2, 1.2),
		color = Color3.fromRGB(242, 206, 172),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "PlushieEyeL" else "PlushieEyeR",
			cframe = facing * CFrame.new(xSign * 0.28, 2.28, -0.61),
			size = Vector3.new(0.18, 0.18, 0.06),
			color = Color3.fromRGB(24, 24, 28),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = model,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "PlushieHair",
		cframe = facing * CFrame.new(0, 2.95, 0.02),
		size = Vector3.new(1.36, 0.45, 1.28),
		color = Color3.fromRGB(28, 28, 32),
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = model,
	})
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

local function buildBarrelClusterDecor(parent: BasePart)
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `BarrelFloat_{xSign}`,
			cframe = CFrame.new(parent.Position + Vector3.new(xSign * 1.9, -1.15, 0))
				* CFrame.Angles(0, math.rad(90), 0),
			size = Vector3.new(5.2, 1.7, 1.7),
			shape = Enum.PartType.Cylinder,
			color = Color3.fromRGB(64, 96, 68),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = parent,
		})
	end
end

function SewerAndRatArenaBuilder.Build(
	parent: Instance,
	trackedGates: { Part },
	trackedStageLights: { Part }
): Folder
	local group = Instance.new("Folder")
	group.Name = "SewerAndRatArena"
	group.Parent = parent

	-- 1. 3-Zone Underground Sewer Tunnel (X [102..130], Z [-300..-110], Y [-60..-40])
	local room = GrayboxPrimitives.MakeRoom(
		group,
		"SewerTunnel",
		Vector3.new(CX, SY + 10, -205),
		Vector3.new(28, 20, 190),
		Color3.fromRGB(72, 82, 74),
		Color3.fromRGB(58, 66, 60),
		{
			omitFloor = true,
			omitCeiling = true,
			minusZ = { fullOpen = true }, -- joins RatArena north doorway
		}
	)

	-- Ceiling slabs leaving exact 12x12 cutout beneath DigShaft (X [110..122], Z [-126..-114])
	local ceilY = SY + 20.5
	local ceilColor = Color3.fromRGB(64, 70, 66)
	GrayboxPrimitives.MakePart({
		name = "Ceiling_Main",
		position = Vector3.new(CX, ceilY, -213),
		size = Vector3.new(30, 1, 174),
		color = ceilColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "Ceiling_SouthStrip",
		position = Vector3.new(CX, ceilY, -112),
		size = Vector3.new(30, 1, 4),
		color = ceilColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "Ceiling_WestStrip",
		position = Vector3.new(105.5, ceilY, -120),
		size = Vector3.new(9, 1, 12),
		color = ceilColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "Ceiling_EastStrip",
		position = Vector3.new(126.5, ceilY, -120),
		size = Vector3.new(9, 1, 12),
		color = ceilColor,
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- ObbyPart1: cushioned safe landing pad at bottom of Dig Shaft (Z [-130..-110])
	GrayboxPrimitives.MakePart({
		name = "ObbyPart1",
		position = Vector3.new(CX, SY - 3.5, -120),
		size = Vector3.new(28, 7, 20),
		color = Color3.fromRGB(78, 86, 76),
		material = Enum.Material.Concrete,
		parent = room,
	})
	-- Guardrails on side/back edges of landing so players never overshoot
	GrayboxPrimitives.MakePart({
		name = "LandingRail_Back",
		position = Vector3.new(CX, SY + 1.5, -110.5),
		size = Vector3.new(28, 3.0, 0.8),
		color = Color3.fromRGB(54, 62, 56),
		material = Enum.Material.Metal,
		parent = room,
	})
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `LandingRail_{xSign}`,
			position = Vector3.new(CX + xSign * 13.5, SY + 1.5, -120),
			size = Vector3.new(0.8, 3.0, 20),
			color = Color3.fromRGB(54, 62, 56),
			material = Enum.Material.Metal,
			parent = room,
		})
	end

	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"SewerEntry",
		CHAPTER_NAME,
		Vector3.new(CX, SY + 0.1, -124),
		Vector3.new(8, 0.2, 6)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"SewerDrop",
		CHAPTER_NAME,
		CFrame.new(CX, SY + 5, -124),
		Vector3.new(24, 10, 12)
	)

	-- Basin solid bottom floor + lower basin walls + toxic sewage hazard
	GrayboxPrimitives.MakePart({
		name = "SewerBasinFloor",
		position = Vector3.new(CX, SY - 7.5, -207),
		size = Vector3.new(30, 1, 154),
		color = Color3.fromRGB(40, 48, 38),
		material = Enum.Material.Concrete,
		parent = room,
	})
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "BasinWall_MinusX" else "BasinWall_PlusX",
			position = Vector3.new(CX + xSign * 14.5, SY - 3.5, -207),
			size = Vector3.new(1, 7, 154),
			color = Color3.fromRGB(62, 70, 62),
			material = Enum.Material.Concrete,
			parent = room,
		})
	end
	local sewage = GrayboxPrimitives.MakePart({
		name = "SewageHazardVolume",
		position = Vector3.new(CX, SY - 4.75, -207),
		size = Vector3.new(28, 4.5, 154),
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

	-- Zone 1: Floating Barrel Clusters over Toxic Sludge (Section = 1)
	local s1Configs = {
		{ order = 1, x = CX - 3.5, z = -138 },
		{ order = 2, x = CX + 3.5, z = -148 },
		{ order = 3, x = CX - 3.5, z = -158 },
		{ order = 4, x = CX + 3.5, z = -168 },
		{ order = 5, x = CX, z = -178 },
	}
	for _, cfg in s1Configs do
		local platform = GrayboxPrimitives.MakePart({
			name = `Debris_S1_{cfg.order}`,
			position = Vector3.new(cfg.x, SY - 0.6, cfg.z),
			size = Vector3.new(7.0, 1.2, 6.0),
			color = Color3.fromRGB(122, 108, 86),
			material = Enum.Material.WoodPlanks,
			parent = room,
		})
		buildBarrelClusterDecor(platform)
		GrayboxPrimitives.TagInstance(platform, Tags.Names.DebrisPlatform, {
			[Tags.Attributes.Section] = 1,
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		})
	end

	-- Platform11: Mid-sewer safe checkpoint island (SewerMid)
	GrayboxPrimitives.MakePart({
		name = "Platform11",
		position = Vector3.new(CX, SY - 0.6, -192),
		size = Vector3.new(22, 1.2, 12),
		color = Color3.fromRGB(108, 114, 104),
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"SewerMid",
		CHAPTER_NAME,
		Vector3.new(CX, SY + 0.1, -192),
		Vector3.new(8, 0.2, 6)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"SewerMidpoint",
		CHAPTER_NAME,
		CFrame.new(CX, SY + 5, -192),
		Vector3.new(22, 10, 12)
	)

	-- Zone 2: Fair Stepping Stones (>= 4.8 x 4.8 studs) & Sinking Rafts (Section = 2)
	local s2Configs = {
		{ order = 1, x = CX - 3.5, z = -206, w = 5.4, l = 5.2, moving = false, phase = 0 },
		{ order = 2, x = CX + 1.5, z = -216, w = 6.5, l = 5.6, moving = true, phase = 0 },
		{ order = 3, x = CX + 4.0, z = -226, w = 5.2, l = 5.0, moving = false, phase = 0 },
		{ order = 4, x = CX, z = -236, w = 6.5, l = 5.6, moving = true, phase = 2.3 },
		{ order = 5, x = CX - 3.5, z = -246, w = 6.5, l = 5.6, moving = true, phase = 4.6 },
		{ order = 6, x = CX, z = -256, w = 5.6, l = 5.2, moving = false, phase = 0 },
	}
	for _, cfg in s2Configs do
		local platform = GrayboxPrimitives.MakePart({
			name = `Debris_S2_{cfg.order}`,
			position = Vector3.new(cfg.x, SY - 0.6, cfg.z),
			size = Vector3.new(cfg.w, 1.2, cfg.l),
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

	-- Turbine island with spinning sweeper hazard
	GrayboxPrimitives.MakePart({
		name = "SewerTurbineIsland",
		position = Vector3.new(CX, SY - 0.6, -267),
		size = Vector3.new(20, 1.2, 12),
		color = Color3.fromRGB(102, 110, 102),
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "SewerTurbineHub",
		position = Vector3.new(CX, SY + 0.85, -267),
		size = Vector3.new(2.2, 1.7, 2.2),
		color = Color3.fromRGB(58, 64, 58),
		material = Enum.Material.Metal,
		parent = room,
	})
	Chapter1Layout.MakeSweepingHazard(
		room,
		"SewerTurbineSweeper",
		Vector3.new(CX, SY + 1.35, -267),
		Vector3.new(18, 0.75, 0.75),
		"Spin",
		"Y",
		0,
		1.55,
		0
	)

	-- Section 3 final bridge stone onto PreRatLanding
	local s3Bridge = GrayboxPrimitives.MakePart({
		name = "Debris_S3_1",
		position = Vector3.new(CX, SY - 0.6, -278),
		size = Vector3.new(8.0, 1.2, 6.0),
		color = Color3.fromRGB(122, 108, 86),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(s3Bridge, Tags.Names.DebrisPlatform, {
		[Tags.Attributes.Section] = 3,
		[Tags.Attributes.Order] = 1,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- PreRatLanding & PreRat checkpoint
	GrayboxPrimitives.MakePart({
		name = "PreRatLanding",
		position = Vector3.new(CX, SY - 3.5, -292),
		size = Vector3.new(30, 7, 16),
		color = Color3.fromRGB(74, 80, 72),
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"PreRat",
		CHAPTER_NAME,
		Vector3.new(CX, SY + 0.1, -293),
		Vector3.new(8, 0.2, 6)
	)

	local sewerSignPos = Vector3.new(CX, SY + 12.2, -130)
	local sewerSignSize = Vector3.new(14, 1.8, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"TOXIC SEWAGE — HOP THE BARRELS",
		Chapter1Layout.FacePlusZ(sewerSignPos),
		sewerSignSize,
		Color3.fromRGB(24, 48, 24),
		Color3.fromRGB(140, 255, 110)
	)
	Chapter1Layout.AddOverheadSignRig(
		room,
		"SewerSignRig",
		sewerSignPos,
		sewerSignSize,
		CX,
		28,
		SY + 20
	)

	GrayboxPrimitives.MakeSign(
		room,
		"GIANT RAT LAIR AHEAD",
		Chapter1Layout.FacePlusZ(Vector3.new(CX, SY + 12.6, -299.4)),
		Vector3.new(11, 1.8, 0.3),
		Color3.fromRGB(54, 24, 24),
		Color3.fromRGB(255, 130, 110)
	)

	for _, lz in { -130, -162, -194, -226, -258, -288 } do
		Chapter1Layout.AddCeilingLight(
			room,
			Vector3.new(CX, SY + 19.7, lz),
			Vector3.new(8, 0.3, 1.6),
			44
		)
	end

	-- SewerTunnel environmental dressing (non-colliding wall-mounted pipes, pilasters, grime, drains)
	local rustPipeColor = Color3.fromRGB(92, 64, 48)
	local darkBracketColor = Color3.fromRGB(48, 52, 54)
	local grimeColor = Color3.fromRGB(44, 52, 42)
	for _, xSide in { -1, 1 } do
		local pipeX = CX + xSide * 13.2
		for _, py in { SY + 12.5, SY + 15.5 } do
			GrayboxPrimitives.MakePart({
				name = `SewerPipe_{xSide}_{py}`,
				position = Vector3.new(pipeX, py, -205),
				size = Vector3.new(0.85, 0.85, 186),
				color = rustPipeColor,
				material = Enum.Material.CorrodedMetal,
				canCollide = false,
				castShadow = false,
				parent = room,
			})
		end
		-- Lower damp mossy waterline grime strip along walls
		GrayboxPrimitives.MakePart({
			name = `SewerGrime_{xSide}`,
			position = Vector3.new(CX + xSide * 13.9, SY + 0.8, -205),
			size = Vector3.new(0.14, 2.2, 186),
			color = grimeColor,
			material = Enum.Material.Slate,
			transparency = 0.25,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
		for _, pz in { -130, -160, -190, -220, -250, -280 } do
			GrayboxPrimitives.MakePart({
				name = `SewerPilaster_{xSide}_{math.abs(pz)}`,
				position = Vector3.new(CX + xSide * 13.45, SY + 10, pz),
				size = Vector3.new(1.1, 20, 1.8),
				color = Color3.fromRGB(58, 66, 60),
				material = Enum.Material.Concrete,
				canCollide = false,
				parent = room,
			})
			for _, py in { SY + 12.5, SY + 15.5 } do
				GrayboxPrimitives.MakePart({
					name = `PipeBracket_{xSide}_{math.abs(pz)}_{py}`,
					position = Vector3.new(pipeX, py, pz),
					size = Vector3.new(1.1, 1.1, 0.45),
					color = darkBracketColor,
					material = Enum.Material.Metal,
					canCollide = false,
					castShadow = false,
					parent = room,
				})
			end
		end
		-- Recessed wall drain grates
		for _, dz in { -145, -205, -265 } do
			GrayboxPrimitives.MakePart({
				name = `SewerDrainGrate_{xSide}_{math.abs(dz)}`,
				position = Vector3.new(CX + xSide * 13.85, SY + 4.0, dz),
				size = Vector3.new(0.22, 2.6, 3.6),
				color = Color3.fromRGB(36, 40, 42),
				material = Enum.Material.DiamondPlate,
				canCollide = false,
				castShadow = false,
				parent = room,
			})
		end
	end

	-- 2. Zone 3: Widened 42x42 Floor-Level Rat Boss Arena (Y = -60)
	local arenaCenterZ = -322
	local ratSpawnZ = arenaCenterZ - 12 -- -334
	local arena = GrayboxPrimitives.MakeRoom(
		group,
		"RatArena",
		Vector3.new(CX, SY + 10, arenaCenterZ),
		Vector3.new(42, 20, 42),
		Color3.fromRGB(78, 84, 78),
		Color3.fromRGB(64, 68, 66),
		{
			plusZ = { width = 12, height = 11, offset = 0 },
			minusZ = { width = 10, height = 11, offset = 0 },
		}
	)

	local arenaBounds = GrayboxPrimitives.MakePart({
		name = "RatArenaBounds",
		position = Vector3.new(CX, SY + 10, arenaCenterZ),
		size = Vector3.new(42, 20, 42),
		color = Color3.fromRGB(255, 100, 100),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = arena,
	})
	GrayboxPrimitives.TagInstance(arenaBounds, Tags.Names.RatArena, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	local looseGrate = GrayboxPrimitives.MakePart({
		name = "LooseGrate",
		position = Vector3.new(CX, SY + 0.08, arenaCenterZ),
		size = Vector3.new(12, 0.16, 10),
		color = Color3.fromRGB(52, 56, 60),
		material = Enum.Material.DiamondPlate,
		canCollide = true,
		parent = arena,
	})
	GrayboxPrimitives.TagInstance(looseGrate, Tags.Names.LooseGrate, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	local grateGui = Instance.new("SurfaceGui")
	grateGui.Name = "GrateSurface"
	grateGui.Face = Enum.NormalId.Top
	grateGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	grateGui.PixelsPerStud = 20
	grateGui.MaxDistance = 120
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

	-- Caution border frame around LooseGrate
	local trimColor = Color3.fromRGB(235, 185, 45)
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Front",
		position = Vector3.new(CX, SY + 0.06, arenaCenterZ + 5.3),
		size = Vector3.new(13.2, 0.12, 0.6),
		color = trimColor,
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Back",
		position = Vector3.new(CX, SY + 0.06, arenaCenterZ - 5.3),
		size = Vector3.new(13.2, 0.12, 0.6),
		color = trimColor,
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Left",
		position = Vector3.new(CX - 6.3, SY + 0.06, arenaCenterZ),
		size = Vector3.new(0.6, 0.12, 10),
		color = trimColor,
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "LooseGrateTrim_Right",
		position = Vector3.new(CX + 6.3, SY + 0.06, arenaCenterZ),
		size = Vector3.new(0.6, 0.12, 10),
		color = trimColor,
		canCollide = false,
		parent = arena,
	})

	GrayboxPrimitives.MakePart({
		name = "RatSpawnMarker",
		position = Vector3.new(CX, SY + 0.04, ratSpawnZ),
		size = Vector3.new(6, 0.08, 6),
		color = Color3.fromRGB(165, 58, 52),
		material = Enum.Material.SmoothPlastic,
		transparency = 0.35,
		canCollide = false,
		castShadow = false,
		parent = arena,
	})

	local pedestalPos = Vector3.new(CX + 13.5, SY + 1.6, arenaCenterZ + 7)
	local plushieStation = GrayboxPrimitives.MakePart({
		name = "PlushieStation",
		position = pedestalPos,
		size = Vector3.new(2.8, 3.2, 2.8),
		color = Color3.fromRGB(152, 124, 62),
		material = Enum.Material.Concrete,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "PlushieStationCap",
		position = Vector3.new(pedestalPos.X, SY + 3.12, pedestalPos.Z),
		size = Vector3.new(3.0, 0.18, 3.0),
		color = Color3.fromRGB(48, 52, 56),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.TagInstance(plushieStation, Tags.Names.PlushieStation, {
		[Tags.Attributes.Id] = Tags.InteractableIds.PlushieStation,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	local stationLight = Instance.new("PointLight")
	stationLight.Brightness = 0.30
	stationLight.Range = 12
	stationLight.Color = Color3.fromRGB(255, 224, 120)
	stationLight.Parent = plushieStation

	buildBigKimPlushie(
		arena,
		Vector3.new(pedestalPos.X, SY + 3.2, pedestalPos.Z),
		pedestalPos.Z + 10
	)

	GrayboxPrimitives.MakeSign(
		arena,
		"BIG KIM PLUSHIE",
		Chapter1Layout.FacePlusZ(Vector3.new(pedestalPos.X, SY + 2.1, pedestalPos.Z + 1.48)),
		Vector3.new(2.6, 1.1, 0.16),
		Color3.fromRGB(58, 42, 18),
		Color3.fromRGB(255, 228, 96)
	)

	-- RatExitGate (PartyGate) + StageLight1..3
	local ratExitGate = GrayboxPrimitives.MakeDoor(
		arena,
		"RatExitGate",
		CFrame.new(CX, SY + 5.5, arenaCenterZ - 21.5),
		Vector3.new(10, 11, 1.0),
		ChapterConfig.Gates.RatExitGate,
		Color3.fromRGB(72, 76, 86),
		CHAPTER_NAME
	)
	Chapter1Layout.AddDoorSurfaceLabel(
		ratExitGate,
		"LOCKED EXIT",
		Color3.fromRGB(220, 82, 70),
		false
	)
	table.insert(trackedGates, ratExitGate)

	GrayboxPrimitives.MakePart({
		name = "StageLightPanel",
		position = Vector3.new(CX, SY + 12.6, arenaCenterZ - 20.9),
		size = Vector3.new(9.8, 2.4, 0.3),
		color = Color3.fromRGB(28, 30, 34),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = arena,
	})
	for i, dx in { -3.2, 0, 3.2 } do
		local stageLight = GrayboxPrimitives.MakePart({
			name = `StageLight{i}`,
			position = Vector3.new(CX + dx, SY + 12.6, arenaCenterZ - 20.65),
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
		Chapter1Layout.FacePlusZ(Vector3.new(CX, SY + 15.2, arenaCenterZ - 20.7)),
		Vector3.new(10, 1.6, 0.3),
		Color3.fromRGB(26, 36, 30),
		Color3.fromRGB(165, 245, 165)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		arena,
		"RatArenaEntry",
		CHAPTER_NAME,
		CFrame.new(CX, SY + 5, arenaCenterZ + 14),
		Vector3.new(28, 10, 12)
	)

	Chapter1Layout.AddCeilingLight(
		arena,
		Vector3.new(CX - 10, SY + 19.7, arenaCenterZ + 8),
		Vector3.new(8, 0.3, 1.6),
		44
	)
	Chapter1Layout.AddCeilingLight(
		arena,
		Vector3.new(CX + 10, SY + 19.7, arenaCenterZ + 8),
		Vector3.new(8, 0.3, 1.6),
		44
	)
	Chapter1Layout.AddCeilingLight(
		arena,
		Vector3.new(CX, SY + 19.7, arenaCenterZ - 10),
		Vector3.new(10, 0.3, 1.8),
		48
	)

	-- RatArena environmental dressing (pilasters, ceiling trusses, wall pipes & valves, grime, corner props)
	for _, xSign in { -1, 1 } do
		for _, zSign in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `ArenaPilaster_{xSign}_{zSign}`,
				position = Vector3.new(CX + xSign * 20.3, SY + 10, arenaCenterZ + zSign * 20.3),
				size = Vector3.new(1.4, 20, 1.4),
				color = Color3.fromRGB(56, 62, 58),
				material = Enum.Material.Concrete,
				canCollide = false,
				parent = arena,
			})
		end
		-- High wall-mounted sewer pipes & red valve wheel
		GrayboxPrimitives.MakePart({
			name = `ArenaPipe_{xSign}`,
			position = Vector3.new(CX + xSign * 20.2, SY + 12.5, arenaCenterZ),
			size = Vector3.new(1.0, 1.0, 40),
			color = rustPipeColor,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			castShadow = false,
			parent = arena,
		})
		GrayboxPrimitives.MakePart({
			name = `ArenaValveWheel_{xSign}`,
			cframe = CFrame.new(CX + xSign * 19.6, SY + 10.5, arenaCenterZ - 4),
			size = Vector3.new(0.25, 2.0, 2.0),
			shape = Enum.PartType.Cylinder,
			color = Color3.fromRGB(168, 44, 40),
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = arena,
		})
		-- Damp lower wall grime strip
		GrayboxPrimitives.MakePart({
			name = `ArenaGrime_{xSign}`,
			position = Vector3.new(CX + xSign * 20.9, SY + 0.9, arenaCenterZ),
			size = Vector3.new(0.14, 2.0, 40),
			color = grimeColor,
			material = Enum.Material.Slate,
			transparency = 0.25,
			canCollide = false,
			castShadow = false,
			parent = arena,
		})
	end
	for _, tz in { arenaCenterZ - 12, arenaCenterZ, arenaCenterZ + 12 } do
		GrayboxPrimitives.MakePart({
			name = `ArenaCeilingTruss_{math.abs(tz)}`,
			position = Vector3.new(CX, SY + 18.8, tz),
			size = Vector3.new(41, 0.9, 1.1),
			color = darkBracketColor,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = arena,
		})
	end
	-- Decorative corner barrels/crates tucked tightly in NW/NE corners outside ARENA_WALL_PADDING
	GrayboxPrimitives.MakePart({
		name = "ArenaCornerCrate_NW",
		position = Vector3.new(CX - 18.8, SY + 1.1, arenaCenterZ - 18.8),
		size = Vector3.new(2.4, 2.2, 2.4),
		color = Color3.fromRGB(92, 72, 50),
		material = Enum.Material.WoodPlanks,
		canCollide = false,
		parent = arena,
	})
	GrayboxPrimitives.MakePart({
		name = "ArenaCornerBarrel_NE",
		cframe = CFrame.new(CX + 18.8, SY + 1.4, arenaCenterZ - 18.8)
			* CFrame.Angles(0, 0, math.rad(90)),
		size = Vector3.new(2.8, 2.0, 2.0),
		shape = Enum.PartType.Cylinder,
		color = Color3.fromRGB(68, 86, 66),
		material = Enum.Material.CorrodedMetal,
		canCollide = false,
		parent = arena,
	})

	-- 3. Escape Shaft Lift (Z [-425..-344], height 28; inset behind RatArena.Wall_MinusZ to prevent Z-fighting)
	local exitShaft = GrayboxPrimitives.MakeRoom(
		group,
		"EscapeShaft",
		Vector3.new(CX, SY + 14, -384.5),
		Vector3.new(20, 28, 81),
		Color3.fromRGB(84, 102, 88),
		Color3.fromRGB(68, 80, 72),
		{
			plusZ = { fullOpen = true },
		}
	)
	-- Upper bulkhead sealing step above RatArena ceiling (Y: -39..-31, flush with RatArena north wall)
	GrayboxPrimitives.MakePart({
		name = "Wall_PlusZ_UpperBulkhead",
		position = Vector3.new(CX, SY + 25.0, -343.5),
		size = Vector3.new(22, 8.0, 1.0),
		color = Color3.fromRGB(84, 102, 88),
		material = Enum.Material.Concrete,
		parent = exitShaft,
	})
	GrayboxPrimitives.MakeNarrativeZone(
		exitShaft,
		"EscapeShaft",
		CHAPTER_NAME,
		CFrame.new(CX, SY + 5, -350),
		Vector3.new(18, 10, 10)
	)

	local supportMetalColor = Color3.fromRGB(54, 62, 58)
	local climbSteps = {
		{ x = CX - 4.0, y = SY + 1.5, z = -356, w = 7.5, l = 6.0 },
		{ x = CX + 4.0, y = SY + 3.5, z = -366, w = 7.5, l = 6.0 },
		{ x = CX - 4.0, y = SY + 5.5, z = -376, w = 7.5, l = 6.0 },
		{ x = CX, y = SY + 7.5, z = -386, w = 8.5, l = 6.0 },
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
		-- Corner steel support legs & under-deck cross-brace so steps never float
		local legHeight = math.max(0.5, step.y - 0.5 - SY)
		local legMidY = SY + legHeight * 0.5
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				GrayboxPrimitives.MakePart({
					name = `EscapeStepLeg_{i}_{sx}_{sz}`,
					position = Vector3.new(
						step.x + sx * (step.w * 0.5 - 0.45),
						legMidY,
						step.z + sz * (step.l * 0.5 - 0.45)
					),
					size = Vector3.new(0.45, legHeight, 0.45),
					color = supportMetalColor,
					material = Enum.Material.Metal,
					canCollide = false,
					parent = exitShaft,
				})
			end
		end
		GrayboxPrimitives.MakePart({
			name = `EscapeStepBrace_{i}`,
			position = Vector3.new(step.x, step.y - 0.65, step.z),
			size = Vector3.new(step.w - 0.4, 0.3, 0.3),
			color = supportMetalColor,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = exitShaft,
		})
	end

	-- Vertical guide rails & moving lift
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `EscapeLiftRail_{if xSign < 0 then "Left" else "Right"}`,
			position = Vector3.new(CX + xSign * 4.55, SY + 14, -397),
			size = Vector3.new(0.6, 28, 0.7),
			color = supportMetalColor,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = exitShaft,
		})
	end
	Chapter1Layout.MakeMovingPlatform(
		exitShaft,
		"EscapeShaftLift",
		Vector3.new(CX, SY + 11.0, -397),
		Vector3.new(8.5, 1.2, 7.0),
		Color3.fromRGB(58, 178, 112),
		"Y",
		3.5,
		1.35,
		0
	)

	-- Elevated surface exit catwalk & SewerExit
	GrayboxPrimitives.MakePart({
		name = "SurfaceExitCatwalk",
		position = Vector3.new(CX, SY + 14.0, -414),
		size = Vector3.new(20, 1.2, 22),
		color = Color3.fromRGB(108, 128, 112),
		material = Enum.Material.Concrete,
		parent = exitShaft,
	})
	local sewerExit = GrayboxPrimitives.MakePart({
		name = "SewerExit",
		position = Vector3.new(CX, SY + 19.2, -419),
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

	local climbSignPos = Vector3.new(CX, SY + 15.8, -352)
	local climbSignSize = Vector3.new(12, 2.0, 0.3)
	GrayboxPrimitives.MakeSign(
		exitShaft,
		"CLIMB TO THE SURFACE!",
		Chapter1Layout.FacePlusZ(climbSignPos),
		climbSignSize,
		Color3.fromRGB(22, 92, 48),
		Color3.fromRGB(235, 255, 235)
	)
	Chapter1Layout.AddOverheadSignRig(
		exitShaft,
		"ClimbSignRig",
		climbSignPos,
		climbSignSize,
		CX,
		20,
		SY + 28
	)

	GrayboxPrimitives.MakeSign(
		exitShaft,
		"SURFACE EXIT",
		Chapter1Layout.FacePlusZ(Vector3.new(CX, SY + 22.0, -424.4)),
		Vector3.new(11, 3.2, 0.3),
		Color3.fromRGB(22, 120, 56),
		Color3.fromRGB(245, 255, 245)
	)

	Chapter1Layout.AddCeilingLight(
		exitShaft,
		Vector3.new(CX, SY + 27.6, -358),
		Vector3.new(8, 0.3, 1.6),
		44
	)
	Chapter1Layout.AddCeilingLight(
		exitShaft,
		Vector3.new(CX, SY + 27.6, -388),
		Vector3.new(8, 0.3, 1.6),
		44
	)
	Chapter1Layout.AddCeilingLight(
		exitShaft,
		Vector3.new(CX, SY + 27.6, -416),
		Vector3.new(8, 0.3, 1.6),
		44
	)

	-- EscapeShaft environmental dressing (vertical riser pipes, conduit crossbars, lower grime bands)
	for _, rx in { 106.7, 125.3 } do
		GrayboxPrimitives.MakePart({
			name = `ShaftRiserPipe_{math.floor(rx)}`,
			position = Vector3.new(rx, SY + 14, -380),
			size = Vector3.new(0.75, 28, 0.75),
			color = rustPipeColor,
			material = Enum.Material.CorrodedMetal,
			canCollide = false,
			castShadow = false,
			parent = exitShaft,
		})
		GrayboxPrimitives.MakePart({
			name = `ShaftGrime_{math.floor(rx)}`,
			position = Vector3.new(if rx < CX then 106.1 else 125.9, SY + 0.9, -384.5),
			size = Vector3.new(0.14, 2.0, 80),
			color = grimeColor,
			material = Enum.Material.Slate,
			transparency = 0.25,
			canCollide = false,
			castShadow = false,
			parent = exitShaft,
		})
	end
	for _, cz in { -356, -374, -392, -410 } do
		GrayboxPrimitives.MakePart({
			name = `ShaftConduit_{math.abs(cz)}`,
			position = Vector3.new(CX, SY + 26.8, cz),
			size = Vector3.new(19.6, 0.45, 0.45),
			color = darkBracketColor,
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = exitShaft,
		})
	end

	return group
end

return table.freeze(SewerAndRatArenaBuilder)
