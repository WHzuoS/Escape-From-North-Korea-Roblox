--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local KayabukiHouseBuilder = require(script.Parent:WaitForChild("KayabukiHouseBuilder"))
local VillageGrassBuilder = require(script.Parent:WaitForChild("VillageGrassBuilder"))
local VillageMaterials = require(script.Parent:WaitForChild("VillageMaterials"))
local VillagePalette = require(script.Parent:WaitForChild("VillagePalette"))
local VillagePropsAndLandmarksBuilder =
	require(script.Parent:WaitForChild("VillagePropsAndLandmarksBuilder"))
local VillageRiverBuilder = require(script.Parent:WaitForChild("VillageRiverBuilder"))
local VillageTerrainAndRoadsBuilder =
	require(script.Parent:WaitForChild("VillageTerrainAndRoadsBuilder"))

local C = VillagePalette.Colors
local CHAPTER_NAME = VillagePalette.CHAPTER_NAME
local v = VillagePalette.v

local OpeningVillageBuilder = {}

local function addPickupGlow(target: Model, primary: BasePart)
	local light = Instance.new("PointLight")
	light.Name = "PickupGlow"
	light.Color = C.PICKUP_ACCENT
	light.Brightness = 1.25
	light.Range = 12
	light.Parent = primary

	local highlight = Instance.new("Highlight")
	highlight.Name = "PickupHighlight"
	highlight.FillColor = C.PICKUP_ACCENT
	highlight.FillTransparency = 0.78
	highlight.OutlineColor = Color3.fromRGB(165, 240, 255)
	highlight.OutlineTransparency = 0.15
	highlight.DepthMode = Enum.HighlightDepthMode.Occluded
	highlight.Adornee = target
	highlight.Parent = target
end

local function buildWorldPickupMonitor(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "WorldPiece_Monitor"
	model.Parent = parent

	-- Seated flush on ShedMonitorCrate (top Y = 4.35; stand bottom = pos.Y - 1.475)
	local pos = v(-16.0, 5.825, 0.0)
	local bezel = GrayboxPrimitives.MakePart({
		name = "MonitorBezel",
		cframe = CFrame.new(pos) * CFrame.Angles(0, math.rad(90), 0),
		size = Vector3.new(3.0, 2.05, 0.6),
		color = Color3.fromRGB(52, 58, 66),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "MonitorScreen",
		cframe = CFrame.new(pos + Vector3.new(0.31, 0, 0)) * CFrame.Angles(0, math.rad(90), 0),
		size = Vector3.new(2.55, 1.6, 0.08),
		color = Color3.fromRGB(78, 178, 210),
		material = Enum.Material.Neon,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "MonitorStand",
		position = pos + Vector3.new(0, -1.2, 0),
		size = Vector3.new(0.85, 0.55, 0.85),
		color = Color3.fromRGB(48, 52, 58),
		material = Enum.Material.Metal,
		parent = model,
	})
	model.PrimaryPart = bezel
	addPickupGlow(model, bezel)
	GrayboxPrimitives.TagInstance(model, Tags.Names.ComputerPiece, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Monitor",
	})
end

local function buildWorldPickupKeyboard(parent: Instance, benchTopCF: CFrame)
	local model = Instance.new("Model")
	model.Name = "WorldPiece_Keyboard"
	model.Parent = parent

	-- Seated flush on EastMainFarmhouse engawa porch bench
	local worldCF = benchTopCF * CFrame.new(0, 0.14, 0)
	local body = GrayboxPrimitives.MakePart({
		name = "KeyboardBody",
		cframe = worldCF,
		size = Vector3.new(2.4, 0.28, 0.95),
		color = Color3.fromRGB(64, 68, 74),
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "KeyboardKeys",
		cframe = worldCF * CFrame.new(0, 0.16, 0),
		size = Vector3.new(2.1, 0.08, 0.72),
		color = Color3.fromRGB(140, 224, 248),
		material = Enum.Material.Neon,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		parent = model,
	})
	model.PrimaryPart = body
	addPickupGlow(model, body)
	GrayboxPrimitives.TagInstance(model, Tags.Names.ComputerPiece, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Keyboard",
	})
end

local function buildWorldPickupTower(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "WorldPiece_Tower"
	model.Parent = parent

	-- Seated flush on SupplyCartBed beside Roadside Shrine (top Y = 4.575; half-height = 1.175)
	local pos = v(5.5, 5.75, 14.0)
	local casePart = GrayboxPrimitives.MakePart({
		name = "TowerCase",
		cframe = CFrame.new(pos) * CFrame.Angles(0, math.rad(22), 0),
		size = Vector3.new(1.35, 2.35, 2.2),
		color = Color3.fromRGB(56, 60, 68),
		material = Enum.Material.Metal,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "TowerStrip",
		cframe = casePart.CFrame * CFrame.new(0, 0.65, 1.12),
		size = Vector3.new(0.45, 0.22, 0.08),
		color = C.PICKUP_ACCENT,
		material = Enum.Material.Neon,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		parent = model,
	})
	model.PrimaryPart = casePart
	addPickupGlow(model, casePart)
	GrayboxPrimitives.TagInstance(model, Tags.Names.ComputerPiece, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Tower",
	})
end

local function buildWorldPickupAntenna(parent: Instance)
	local model = Instance.new("Model")
	model.Name = "WorldPiece_Antenna"
	model.Parent = parent

	-- Seated flush on AntennaCrate beside LoudspeakerPole (top Y = 8.16; half-height = 0.275), clear of RoadCurb
	local pos = v(11.9, 8.435, -37.5)
	local base = GrayboxPrimitives.MakePart({
		name = "AntennaBase",
		position = pos,
		size = Vector3.new(1.1, 0.55, 1.1),
		color = Color3.fromRGB(48, 54, 62),
		material = Enum.Material.Metal,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "AntennaMast",
		position = pos + Vector3.new(0, 1.45, 0),
		size = Vector3.new(0.22, 2.4, 0.22),
		color = Color3.fromRGB(178, 186, 196),
		material = Enum.Material.Metal,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "AntennaBeacon",
		position = pos + Vector3.new(0, 2.75, 0),
		size = Vector3.new(0.55, 0.55, 0.55),
		shape = Enum.PartType.Ball,
		color = C.PICKUP_ACCENT,
		material = Enum.Material.Neon,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		parent = model,
	})
	model.PrimaryPart = base
	addPickupGlow(model, base)
	GrayboxPrimitives.TagInstance(model, Tags.Names.ComputerPiece, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Antenna",
	})
end

local function buildBoundaryColliders(parent: Instance)
	local bounds = Instance.new("Model")
	bounds.Name = "BoundaryColliders"
	bounds.Parent = parent

	-- Encloses expanded 210 x 185 playable perimeter: X in [-105, +105], Z in [-76, +98]
	for _, wall in
		{
			{ name = "Bound_West", pos = v(-105.5, 20, 11), size = Vector3.new(1, 40, 176) },
			{ name = "Bound_East", pos = v(105.5, 20, 11), size = Vector3.new(1, 40, 176) },
			{ name = "Bound_North", pos = v(0, 20, -76.5), size = Vector3.new(212, 40, 1) },
			{ name = "Bound_South", pos = v(0, 20, 98.5), size = Vector3.new(212, 40, 1) },
		}
	do
		GrayboxPrimitives.MakePart({
			name = wall.name,
			position = wall.pos,
			size = wall.size,
			transparency = 1,
			canCollide = true,
			castShadow = false,
			parent = bounds,
		})
	end
end

function OpeningVillageBuilder.Build(parent: Instance): Model
	VillageMaterials.Register()

	local village = Instance.new("Model")
	village.Name = "OpeningVillage"
	village.Parent = parent

	-- 1. Multi-tier terrain, curving macadam road, culvert, stairways & forested mountain backdrop
	VillageTerrainAndRoadsBuilder.Build(village)

	-- 1b. Flowing river channel, bridges, irrigation spillway, dock & riverfront dressing
	VillageRiverBuilder.Build(village)

	-- 2. Prominent foreground-left walkable HeroFarmhouse (spawn, workbench, OP-1)
	KayabukiHouseBuilder.BuildHeroFarmhouse(village, Vector3.new(-40, 1.6, 22))

	-- 3. Eight neighboring weathered Miyama-style kayabuki thatched farmhouses
	local neighborSpecs: { KayabukiHouseBuilder.NeighborHouseConfig } = {
		{
			name = "WestEdgeFarmhouse",
			localPos = Vector3.new(-78, 1.6, 24),
			yawDegrees = 8,
			width = 18,
			length = 14,
			thatchTone = C.THATCH_LIGHT,
			wearLevel = "heavy",
			seed = 201,
			roofPatchStyle = "tin",
		},
		{
			name = "WestMidFarmhouse",
			localPos = Vector3.new(-44, 4.2, -14),
			yawDegrees = -6,
			width = 18,
			length = 14,
			thatchTone = C.THATCH_MAIN,
			wearLevel = "moderate",
			seed = 202,
			roofPatchStyle = "none",
		},
		{
			name = "WestFarFarmhouse",
			localPos = Vector3.new(-78, 4.2, -16),
			yawDegrees = 10,
			width = 17,
			length = 13,
			thatchTone = C.THATCH_DARK,
			wearLevel = "dilapidated",
			seed = 203,
			roofPatchStyle = "tarp",
		},
		{
			name = "NorthWestFarmhouse",
			localPos = Vector3.new(-26, 6.2, -38),
			yawDegrees = 4,
			width = 18,
			length = 14,
			withPorch = true,
			thatchTone = C.THATCH_MAIN,
			wearLevel = "heavy",
			seed = 204,
			roofPatchStyle = "tin",
			addChimney = true,
		},
		{
			name = "EastMainFarmhouse",
			localPos = Vector3.new(44, 5.2, 2),
			yawDegrees = 0,
			width = 22,
			length = 15,
			withPorch = true,
			thatchTone = C.THATCH_MAIN,
			wearLevel = "moderate",
			seed = 205,
			roofPatchStyle = "none",
			addChimney = true,
		},
		{
			name = "EastNeighborFarmhouse",
			localPos = Vector3.new(78, 5.2, 4),
			yawDegrees = -4,
			width = 19,
			length = 14,
			thatchTone = C.THATCH_LIGHT,
			wearLevel = "heavy",
			seed = 206,
			roofPatchStyle = "tarp",
		},
		{
			name = "EastUpperFarmhouse",
			localPos = Vector3.new(62, 6.2, -26),
			yawDegrees = -8,
			width = 19,
			length = 14,
			thatchTone = C.THATCH_DARK,
			wearLevel = "dilapidated",
			seed = 207,
			roofPatchStyle = "tin",
		},
		{
			name = "NorthEastFarmhouse",
			localPos = Vector3.new(28, 6.2, -34),
			yawDegrees = -5,
			width = 18,
			length = 14,
			withPorch = true,
			thatchTone = C.THATCH_MAIN,
			wearLevel = "heavy",
			seed = 208,
			roofPatchStyle = "tin",
		},
	}

	local eastPorchBenchTopCF: CFrame? = nil
	for _, spec in neighborSpecs do
		local _, baseCF, porchBenchTopCF =
			KayabukiHouseBuilder.BuildNeighborFarmhouse(village, spec)
		if spec.name == "EastMainFarmhouse" then
			eastPorchBenchTopCF = porchBenchTopCF or (baseCF * CFrame.new(0, 2.2, 10.85))
		end
	end

	-- 4. Landmarks, shrine, pink blossom tree, scrap shed, noticeboard, well, loudspeaker & curfew gates
	VillagePropsAndLandmarksBuilder.Build(village)

	-- 4b. Deterministic Light Grass scatter across terraces, riverbank meadows & retaining wall edges
	VillageGrassBuilder.Build(village)

	-- 5. Four tagged ComputerPiece pickups
	buildWorldPickupMonitor(village)
	buildWorldPickupTower(village)
	buildWorldPickupKeyboard(village, eastPorchBenchTopCF or CFrame.new(v(44, 7.4, 12.85)))
	buildWorldPickupAntenna(village)

	-- 6. Invisible perimeter BoundaryColliders
	buildBoundaryColliders(village)

	return village
end

return table.freeze(OpeningVillageBuilder)
