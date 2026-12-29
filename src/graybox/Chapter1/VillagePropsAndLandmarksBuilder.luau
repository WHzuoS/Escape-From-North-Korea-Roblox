--!strict

local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local VillageFoliageBuilder = require(script.Parent:WaitForChild("VillageFoliageBuilder"))
local VillageMaterials = require(script.Parent:WaitForChild("VillageMaterials"))
local VillagePalette = require(script.Parent:WaitForChild("VillagePalette"))

local C = VillagePalette.Colors
local v = VillagePalette.v
local makeWedge = VillagePalette.makeWedge

local VillagePropsAndLandmarksBuilder = {}

local function buildFenceSegment(
	parent: Instance,
	name: string,
	p1: Vector3,
	p2: Vector3,
	seed: number
)
	local rng = Random.new(seed)
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local delta = p2 - p1
	local len = delta.Magnitude
	if len < 0.5 then
		return
	end
	local mid = (p1 + p2) * 0.5
	local lookCF = CFrame.lookAt(v(mid.X, mid.Y, mid.Z), v(p2.X, p2.Y, p2.Z))

	for _, railY in { 1.25, 2.45 } do
		local sagPitch = math.rad(rng:NextNumber(-2.6, 2.6))
		GrayboxPrimitives.MakePart({
			name = `{name}_Rail_{railY}`,
			cframe = lookCF
				* CFrame.new(0, railY + rng:NextNumber(-0.1, 0.08), 0)
				* CFrame.Angles(sagPitch, 0, 0),
			size = Vector3.new(0.24, 0.28, len),
			color = if railY > 2 then C.TIMBER_WEATHERED_GREY else C.TIMBER_LIGHT,
			material = Enum.Material.Wood,
			materialVariant = woodVar,
			parent = parent,
		})
	end

	local postCount = math.max(2, math.floor(len / 9) + 1)
	for i = 0, postCount - 1 do
		local pos = p1:Lerp(p2, i / (postCount - 1))
		local leanX = math.rad(rng:NextNumber(-5.2, 5.2))
		local leanZ = math.rad(rng:NextNumber(-5.2, 5.2))
		GrayboxPrimitives.MakePart({
			name = `{name}_Post_{i}`,
			cframe = CFrame.new(v(pos.X, pos.Y + 1.65, pos.Z)) * CFrame.Angles(leanX, 0, leanZ),
			size = Vector3.new(0.42, 3.3, 0.42),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			materialVariant = woodVar,
			parent = parent,
		})
		if i % 2 == 1 then
			VillageFoliageBuilder.BuildGrassTuft(parent, `{name}_Tuft_{i}`, pos, 0.72, seed + i * 7)
		end
	end
end

-- Renders a subtle sagging catenary cable using Cylinder segments oriented along X.
local function buildSaggingCable(
	parent: Instance,
	namePrefix: string,
	startLocal: Vector3,
	endLocal: Vector3,
	sag: number,
	segments: number
)
	local pts: { Vector3 } = {}
	for i = 0, segments do
		local t = i / segments
		local basePt = startLocal:Lerp(endLocal, t)
		local drop = 4 * sag * t * (1 - t)
		table.insert(pts, v(basePt.X, basePt.Y - drop, basePt.Z))
	end
	for i = 1, segments do
		local a = pts[i]
		local b = pts[i + 1]
		local len = (b - a).Magnitude
		local mid = (a + b) * 0.5
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_{i}`,
			cframe = CFrame.lookAt(mid, b) * CFrame.Angles(0, math.rad(90), 0),
			size = Vector3.new(len + 0.08, 0.12, 0.12),
			shape = Enum.PartType.Cylinder,
			color = C.CABLE_DARK,
			material = Enum.Material.Metal,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = parent,
		})
	end
end

local function buildRoadsideShrineAndBlossomTree(parent: Instance)
	local focal = Instance.new("Model")
	focal.Name = "ShrineAndBlossomFocal"
	focal.Parent = parent

	-- 1. Roadside Timber Shrine / Hydrant Pavilion at (4.5, 3.0, 20.0)
	local sx, sy, sz = 4.5, 3.0, 20.0
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	GrayboxPrimitives.MakePart({
		name = "ShrinePlinth",
		position = v(sx, sy + 0.4, sz),
		size = Vector3.new(4.8, 0.8, 4.4),
		color = C.STONE_MID,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = focal,
	})
	for _, xSide in { -1, 1 } do
		for _, zSide in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `ShrinePost_{xSide}_{zSide}`,
				position = v(sx + xSide * 1.85, sy + 3.0, sz + zSide * 1.65),
				size = Vector3.new(0.38, 4.4, 0.38),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = focal,
			})
		end
	end
	GrayboxPrimitives.MakePart({
		name = "ShrineBackPanel",
		position = v(sx, sy + 2.8, sz - 1.65),
		size = Vector3.new(3.8, 4.0, 0.28),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = focal,
	})
	-- Hydrant / slightly weathered red shrine accent box inside pavilion
	GrayboxPrimitives.MakePart({
		name = "ShrineRedBox",
		position = v(sx, sy + 2.2, sz - 0.5),
		size = Vector3.new(1.5, 2.2, 1.3),
		color = Color3.fromRGB(152, 52, 46),
		material = Enum.Material.Metal,
		parent = focal,
	})
	GrayboxPrimitives.MakePart({
		name = "ShrineBoxChip",
		position = v(sx + 0.35, sy + 1.45, sz + 0.16),
		size = Vector3.new(0.55, 0.45, 0.04),
		color = C.GRIME_STAIN,
		material = Enum.Material.Slate,
		transparency = 0.35,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = focal,
	})
	-- Steep miniature slate roof with mossy edge strip
	for _, zSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `ShrineRoof_{zSide}`,
			cframe = CFrame.new(v(sx, sy + 5.75, sz + zSide * 1.15))
				* CFrame.Angles(zSide * math.rad(34), 0, 0),
			size = Vector3.new(5.8, 0.42, 3.2),
			color = C.IRON_DARK,
			material = Enum.Material.Slate,
			parent = focal,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "ShrineRoofMoss",
		cframe = CFrame.new(v(sx - 1.1, sy + 5.1, sz + 2.2)) * CFrame.Angles(math.rad(34), 0, 0),
		size = Vector3.new(2.6, 0.12, 0.9),
		color = C.MOSS_DARK,
		material = Enum.Material.LeafyGrass,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = focal,
	})
	VillageFoliageBuilder.BuildGrassTuft(
		focal,
		"ShrineTuft_1",
		Vector3.new(sx - 2.6, sy, sz + 2.3),
		0.8,
		701
	)
	VillageFoliageBuilder.BuildGrassTuft(
		focal,
		"ShrineTuft_2",
		Vector3.new(sx + 2.5, sy, sz + 2.2),
		0.75,
		702
	)
	GrayboxPrimitives.MakePart({
		name = "ShrineRidge",
		position = v(sx, sy + 6.65, sz),
		size = Vector3.new(6.0, 0.45, 0.75),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		canCollide = false,
		parent = focal,
	})
	local lantern = GrayboxPrimitives.MakePart({
		name = "ShrineLantern",
		position = v(sx, sy + 4.3, sz + 1.1),
		size = Vector3.new(0.55, 0.85, 0.55),
		color = Color3.fromRGB(255, 212, 138),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = focal,
	})
	local light = Instance.new("PointLight")
	light.Color = Color3.fromRGB(255, 206, 134)
	light.Brightness = 1.05
	light.Range = 18
	light.Parent = lantern

	-- 2. Organic Pink Blossoming Sakura / Plum Tree at (7.5, 3.0, 9.0) with falling petals
	VillageFoliageBuilder.BuildSakuraTree(focal, "SakuraFocalTree", Vector3.new(7.5, 3.0, 9.0), 303)

	-- 3. Supply Cart right beside the Shrine/Blossom Tree at (5.5, 3.0, 14.0) (holds Tower pickup)
	local cx, cy, cz = 5.5, 3.0, 14.0
	GrayboxPrimitives.MakePart({
		name = "SupplyCartBed",
		position = v(cx, cy + 1.35, cz),
		size = Vector3.new(4.2, 0.45, 5.6),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		parent = focal,
	})
	for _, xSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `SupplyCartWheel_{xSide}`,
			cframe = CFrame.new(v(cx + xSide * 2.25, cy + 1.05, cz))
				* CFrame.Angles(0, 0, math.rad(90)),
			size = Vector3.new(2.1, 0.35, 2.1),
			shape = Enum.PartType.Cylinder,
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			parent = focal,
		})
		GrayboxPrimitives.MakePart({
			name = `SupplyCartHandle_{xSide}`,
			position = v(cx + xSide * 1.4, cy + 1.35, cz + 3.8),
			size = Vector3.new(0.28, 0.28, 2.6),
			color = C.TIMBER_LIGHT,
			material = Enum.Material.Wood,
			canCollide = false,
			parent = focal,
		})
	end
end

local function buildScrapShed(parent: Instance)
	local shed = Instance.new("Model")
	shed.Name = "VillageScrapShed"
	shed.Parent = parent

	local sx, sy, sz = -16.0, 2.6, 0.0
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local rustVar = VillageMaterials.GetVariantName("RustTin")

	GrayboxPrimitives.MakePart({
		name = "ShedFloor",
		position = v(sx, sy + 0.15, sz),
		size = Vector3.new(9.5, 0.3, 11.5),
		color = C.STONE_DARK,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = shed,
	})
	-- Back wall (-X), open toward +X curving lane
	GrayboxPrimitives.MakePart({
		name = "ShedBackWall",
		position = v(sx - 4.45, sy + 3.8, sz),
		size = Vector3.new(0.6, 7.6, 11.5),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = shed,
	})
	for _, zSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `ShedSideWall_{zSide}`,
			position = v(sx, sy + 3.6, sz + zSide * 5.45),
			size = Vector3.new(9.5, 7.2, 0.6),
			color = C.TIMBER_MID,
			material = Enum.Material.WoodPlanks,
			materialVariant = woodVar,
			parent = shed,
		})
		-- Mismatched repair board on exterior side wall
		GrayboxPrimitives.MakePart({
			name = `ShedRepairBoard_{zSide}`,
			cframe = CFrame.new(v(sx + zSide * 1.4, sy + 2.8, sz + zSide * 5.8))
				* CFrame.Angles(0, 0, math.rad(zSide * 3)),
			size = Vector3.new(4.2, 0.6, 0.12),
			color = if zSide > 0 then C.TIMBER_REPAIR_LIGHT else C.TIMBER_WEATHERED_GREY,
			material = Enum.Material.WoodPlanks,
			materialVariant = woodVar,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = shed,
		})
	end
	-- Sloped weathered corroded-metal roof + overlapping repair sheets flush inside footprint
	local shedRoof = GrayboxPrimitives.MakePart({
		name = "ShedRoof",
		cframe = CFrame.new(v(sx + 0.2, sy + 7.65, sz)) * CFrame.Angles(0, 0, math.rad(-9)),
		size = Vector3.new(11.6, 0.42, 13.2),
		color = C.SHED_ROOF_RUST,
		material = Enum.Material.CorrodedMetal,
		materialVariant = rustVar,
		parent = shed,
	})
	for p = 1, 2 do
		local localX = if p == 1 then -2.0 else 2.2
		local localZ = if p == 1 then 2.4 else -2.6
		GrayboxPrimitives.MakePart({
			name = `ShedRoofPatch_{p}`,
			cframe = shedRoof.CFrame * CFrame.new(localX, 0.28, localZ),
			size = Vector3.new(3.6, 0.14, 4.0),
			color = if p == 1 then C.RUST_TIN_DARK else C.IRON_DARK,
			material = Enum.Material.CorrodedMetal,
			materialVariant = rustVar,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = shed,
		})
	end
	-- Leaning rusted scrap sheets tucked tightly against ShedBackWall
	for s = 1, 2 do
		GrayboxPrimitives.MakePart({
			name = `ShedScrapSheet_{s}`,
			cframe = CFrame.new(v(sx - 4.92, sy + 1.9, sz - 2.4 + s * 1.9))
				* CFrame.Angles(0, math.rad(if s == 1 then 4 else -6), math.rad(6)),
			size = Vector3.new(0.18, 3.8, 2.4),
			color = if s == 1 then C.RUST_TIN_DARK else C.IRON_DARK,
			material = Enum.Material.CorrodedMetal,
			materialVariant = rustVar,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = shed,
		})
	end
	-- Crate holding Cracked Monitor pickup (top Y = 2.6 + 1.75 = 4.35)
	GrayboxPrimitives.MakePart({
		name = "ShedMonitorCrate",
		position = v(sx, sy + 0.95, sz),
		size = Vector3.new(3.6, 1.6, 3.0),
		color = C.TIMBER_LIGHT,
		material = Enum.Material.WoodPlanks,
		parent = shed,
	})
	GrayboxPrimitives.MakePart({
		name = "ShedJunkCrate",
		position = v(sx - 2.4, sy + 1.25, sz + 3.2),
		size = Vector3.new(2.6, 2.2, 2.6),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		parent = shed,
	})
	local scrapSign = GrayboxPrimitives.MakeSign(
		shed,
		"SCRAP SHED",
		Chapter1Layout.FacePlusX(v(sx + 4.9, sy + 5.75, sz)),
		Vector3.new(6.0, 1.15, 0.25),
		Color3.fromRGB(48, 38, 28),
		Color3.fromRGB(238, 214, 152)
	)
	scrapSign.CanQuery = false
	scrapSign.CanTouch = false
end

local function buildVillageNoticeboard(parent: Instance)
	-- Hosts OP-2 and OP-3 posters on +Z face at Z = 15.20
	local board = Instance.new("Model")
	board.Name = "VillageNoticeboard"
	board.Parent = parent

	local bx, by, bz = -18.5, 2.6, 15.0
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local mossVar = VillageMaterials.GetVariantName("ThatchMossy")
	for _, xOff in { -5.0, 5.0 } do
		GrayboxPrimitives.MakePart({
			name = `NoticePost_{xOff}`,
			position = v(bx + xOff, by + 3.8, bz),
			size = Vector3.new(0.65, 7.6, 0.65),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			materialVariant = woodVar,
			parent = board,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "NoticePanel",
		position = v(bx, by + 4.5, bz),
		size = Vector3.new(10.0, 5.0, 0.4),
		color = C.TIMBER_LIGHT,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = board,
	})
	GrayboxPrimitives.MakePart({
		name = "NoticeCapRoof",
		position = v(bx, by + 7.45, bz),
		size = Vector3.new(11.4, 0.55, 2.0),
		color = C.THATCH_EAVE_DARK,
		material = Enum.Material.Grass,
		materialVariant = mossVar,
		parent = board,
	})
	GrayboxPrimitives.MakePart({
		name = "NoticeCapMoss",
		position = v(bx - 2.4, by + 7.77, bz + 0.1),
		size = Vector3.new(4.2, 0.1, 1.4),
		color = C.THATCH_MOSS,
		material = Enum.Material.LeafyGrass,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = board,
	})
end

local function buildStrawSheafAndPostbox(parent: Instance)
	local eastProps = Instance.new("Model")
	eastProps.Name = "EastTerraceProps"
	eastProps.Parent = parent

	-- Conical bound straw sheaf (wara-bochi) on grassy berm at (24.0, 3.8, 21.0)
	local wx, wy, wz = 24.0, 3.8, 21.0
	local bundleCount = 10
	for i = 0, bundleCount - 1 do
		local ang = (i / bundleCount) * math.pi * 2
		local bx = wx + math.cos(ang) * 1.45
		local bz = wz + math.sin(ang) * 1.45
		local cf = CFrame.lookAt(v(bx, wy + 2.8, bz), v(wx, wy + 5.8, wz))
			* CFrame.Angles(math.rad(-90), 0, 0)
		GrayboxPrimitives.MakePart({
			name = `StrawBundle_{i}`,
			cframe = cf,
			size = Vector3.new(1.05, 6.2, 0.95),
			color = if i % 2 == 0 then C.THATCH_MAIN else C.THATCH_LIGHT,
			material = Enum.Material.Grass,
			canCollide = false,
			parent = eastProps,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "StrawRopeTie",
		position = v(wx, wy + 4.9, wz),
		size = Vector3.new(1.85, 0.45, 1.85),
		shape = Enum.PartType.Cylinder,
		cframe = CFrame.new(v(wx, wy + 4.9, wz)) * CFrame.Angles(0, 0, math.rad(90)),
		color = C.THATCH_RIDGE,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = eastProps,
	})
	GrayboxPrimitives.MakePart({
		name = "StrawTopTuft",
		position = v(wx, wy + 6.0, wz),
		size = Vector3.new(1.5, 1.2, 1.5),
		color = C.THATCH_LIGHT,
		material = Enum.Material.Grass,
		canCollide = false,
		parent = eastProps,
	})

	-- Dark postbox / hydrant box on mid grass terrace at (43.0, 2.8, 25.0)
	local px, py, pz = 43.0, 2.8, 25.0
	GrayboxPrimitives.MakePart({
		name = "PostboxFooting",
		position = v(px, py + 0.3, pz),
		size = Vector3.new(2.2, 0.6, 2.2),
		color = C.STONE_MID,
		material = Enum.Material.Cobblestone,
		parent = eastProps,
	})
	GrayboxPrimitives.MakePart({
		name = "PostboxBody",
		position = v(px, py + 1.9, pz),
		size = Vector3.new(1.55, 2.8, 1.55),
		color = C.POSTBOX_DARK,
		material = Enum.Material.Metal,
		parent = eastProps,
	})
	GrayboxPrimitives.MakePart({
		name = "PostboxCap",
		position = v(px, py + 3.45, pz),
		size = Vector3.new(1.9, 0.35, 1.9),
		color = C.IRON_DARK,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = eastProps,
	})
	GrayboxPrimitives.MakePart({
		name = "PostboxEmblem",
		position = v(px, py + 2.35, pz + 0.8),
		size = Vector3.new(0.65, 0.45, 0.08),
		color = Color3.fromRGB(182, 46, 42),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = eastProps,
	})
end

local function buildUpperCourtyard(parent: Instance)
	local upper = Instance.new("Model")
	upper.Name = "UpperCourtyard"
	upper.Parent = parent

	-- 1. Upper Courtyard Stone Well at (-7.0, 6.26, -40.0) seated flush on plaza
	local wx, wy, wz = -7.0, 6.26, -40.0
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local mossVar = VillageMaterials.GetVariantName("ThatchMossy")
	local rustVar = VillageMaterials.GetVariantName("RustTin")
	GrayboxPrimitives.MakePart({
		name = "WellBase",
		position = v(wx, wy + 1.25, wz),
		size = Vector3.new(6.2, 2.5, 6.2),
		color = C.STONE_MID,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = upper,
	})
	GrayboxPrimitives.MakePart({
		name = "WellMossPatch",
		position = v(wx - 1.2, wy + 0.9, wz + 3.16),
		size = Vector3.new(2.8, 1.3, 0.14),
		color = C.MOSS_DARK,
		material = Enum.Material.LeafyGrass,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = upper,
	})
	VillageFoliageBuilder.BuildGrassTuft(
		upper,
		"WellTuft_1",
		Vector3.new(wx - 3.4, wy, wz + 3.2),
		0.85,
		721
	)
	VillageFoliageBuilder.BuildGrassTuft(
		upper,
		"WellTuft_2",
		Vector3.new(wx + 3.3, wy, wz - 2.9),
		0.8,
		722
	)
	GrayboxPrimitives.MakePart({
		name = "WellWater",
		position = v(wx, wy + 2.15, wz),
		size = Vector3.new(4.2, 0.8, 4.2),
		color = C.WATER_DITCH,
		material = Enum.Material.Glass,
		transparency = 0.25,
		canCollide = false,
		parent = upper,
	})
	for _, xSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `WellPost_{xSide}`,
			position = v(wx + xSide * 2.6, wy + 5.2, wz),
			size = Vector3.new(0.45, 5.6, 0.45),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			materialVariant = woodVar,
			parent = upper,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "WellCrank",
		position = v(wx, wy + 6.2, wz),
		size = Vector3.new(5.2, 0.28, 0.28),
		color = C.TIMBER_LIGHT,
		material = Enum.Material.Wood,
		canCollide = false,
		parent = upper,
	})
	-- Hanging rope & wooden bucket under well crank
	GrayboxPrimitives.MakePart({
		name = "WellRope",
		position = v(wx, wy + 4.9, wz),
		size = Vector3.new(0.14, 2.4, 0.14),
		color = C.TIMBER_POLE,
		material = Enum.Material.Fabric,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = upper,
	})
	GrayboxPrimitives.MakePart({
		name = "WellBucket",
		cframe = CFrame.new(v(wx, wy + 3.45, wz)) * CFrame.Angles(0, 0, math.rad(90)),
		size = Vector3.new(1.05, 1.0, 1.0),
		shape = Enum.PartType.Cylinder,
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = upper,
	})
	for _, zSide in { -1, 1 } do
		makeWedge(
			upper,
			`WellCanopy_{zSide}`,
			CFrame.new(v(wx, wy + 8.3, wz + zSide * 1.45))
				* CFrame.Angles(0, if zSide > 0 then 0 else math.pi, 0),
			Vector3.new(6.6, 1.8, 2.9),
			C.THATCH_DARK,
			Enum.Material.Grass,
			false,
			mossVar
		)
	end

	-- 2. Propaganda Loudspeaker Pole, sagging cable & Bamboo Drying Rack + AntennaCrate
	local px, py, pz = 11.0, 6.2, -40.0
	local pole = Instance.new("Model")
	pole.Name = "LoudspeakerPole"
	pole.Parent = upper
	GrayboxPrimitives.MakePart({
		name = "PolePost",
		position = v(px, py + 9.5, pz),
		size = Vector3.new(0.85, 19.0, 0.85),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		materialVariant = woodVar,
		parent = pole,
	})
	for _, dir in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `SpeakerHorn_{dir}`,
			cframe = CFrame.new(v(px + dir * 1.15, py + 17.6, pz))
				* CFrame.Angles(0, 0, math.rad(dir * 75)),
			size = Vector3.new(1.5, 2.1, 1.5),
			color = Color3.fromRGB(154, 158, 160),
			material = Enum.Material.CorrodedMetal,
			materialVariant = rustVar,
			parent = pole,
		})
	end
	-- Sagging frayed cable draping from loudspeaker pole cleanly to NorthEastFarmhouse gable eave
	buildSaggingCable(
		pole,
		"SpeakerCable",
		Vector3.new(px, py + 16.6, pz),
		Vector3.new(19.6, 12.6, -34.0),
		2.0,
		4
	)
	-- Bamboo drying rack at (13.0, 6.2, -44.0)
	for _, xSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `RackLeg_{xSide}`,
			position = v(13.0 + xSide * 2.2, py + 2.6, -44.0),
			size = Vector3.new(0.28, 5.2, 0.28),
			color = C.TIMBER_POLE,
			material = Enum.Material.Wood,
			parent = pole,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "RackBar",
		position = v(13.0, py + 4.9, -44.0),
		size = Vector3.new(5.0, 0.24, 0.24),
		color = C.TIMBER_POLE,
		material = Enum.Material.Wood,
		parent = pole,
	})
	-- Crate holding Wi-Fi Antenna pickup seated flush atop UpperCourtyardPlaza (top Y = 6.26 + 1.9 = 8.16), clear of RoadCurb
	GrayboxPrimitives.MakePart({
		name = "AntennaCrate",
		position = v(11.9, 6.26 + 0.95, -37.5),
		size = Vector3.new(2.4, 1.9, 2.4),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		parent = pole,
	})
end

local function buildCurfewBarrier(
	parent: Instance,
	name: string,
	localPos: Vector3,
	yawDegrees: number,
	signText: string
)
	local barrier = Instance.new("Model")
	barrier.Name = name
	barrier.Parent = parent

	local baseCF = CFrame.new(v(localPos.X, localPos.Y, localPos.Z))
		* CFrame.Angles(0, math.rad(yawDegrees), 0)

	for _, xSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `BarrierPost_{xSide}`,
			cframe = baseCF * CFrame.new(xSide * 6.5, 2.6, 0),
			size = Vector3.new(1.0, 5.2, 1.0),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			parent = barrier,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "BarrierSandbags",
		cframe = baseCF * CFrame.new(0, 1.05, -1.6),
		size = Vector3.new(12.8, 2.1, 2.0),
		color = Color3.fromRGB(132, 118, 86),
		material = Enum.Material.Sand,
		parent = barrier,
	})
	GrayboxPrimitives.MakePart({
		name = "BarrierBoom",
		cframe = baseCF * CFrame.new(0, 3.55, 0.3),
		size = Vector3.new(13.6, 0.72, 0.52),
		color = Color3.fromRGB(192, 46, 42),
		material = Enum.Material.SmoothPlastic,
		parent = barrier,
	})
	for _, sxOff in { -4.0, 0, 4.0 } do
		GrayboxPrimitives.MakePart({
			name = `BarrierStripe_{sxOff}`,
			cframe = baseCF * CFrame.new(sxOff, 3.55, 0.58),
			size = Vector3.new(1.7, 0.75, 0.12),
			color = Color3.fromRGB(240, 232, 210),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = barrier,
		})
	end
	local warnLamp = GrayboxPrimitives.MakePart({
		name = "BarrierWarningLamp",
		cframe = baseCF * CFrame.new(6.5, 5.6, 0),
		size = Vector3.new(0.85, 0.85, 0.85),
		color = Color3.fromRGB(255, 92, 64),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = barrier,
	})
	local warnLight = Instance.new("PointLight")
	warnLight.Color = Color3.fromRGB(255, 108, 72)
	warnLight.Brightness = 0.85
	warnLight.Range = 16
	warnLight.Parent = warnLamp
	GrayboxPrimitives.MakeSign(
		barrier,
		signText,
		baseCF * CFrame.new(0, 6.2, 0.2) * CFrame.Angles(0, math.pi, 0),
		Vector3.new(11.8, 1.9, 0.35),
		Color3.fromRGB(124, 28, 28),
		Color3.fromRGB(250, 232, 186)
	)
end

function VillagePropsAndLandmarksBuilder.Build(parent: Instance): Model
	local props = Instance.new("Model")
	props.Name = "VillagePropsAndLandmarks"
	props.Parent = parent

	buildRoadsideShrineAndBlossomTree(props)
	buildScrapShed(props)
	buildVillageNoticeboard(props)
	buildStrawSheafAndPostbox(props)
	buildUpperCourtyard(props)

	-- North & SW Curfew Roadblocks
	buildCurfewBarrier(
		props,
		"CurfewBarrier_North",
		Vector3.new(4.0, 7.5, -68.0),
		0,
		"CURFEW — STAY IN VILLAGE"
	)
	buildCurfewBarrier(
		props,
		"CurfewBarrier_SW",
		Vector3.new(-57.5, 0.0, 91.8),
		-153.4,
		"CURFEW — VILLAGE CHECKPOINT"
	)

	-- Realistic village pines & ornamental shrubs framing foreground and East cluster
	local foliage = Instance.new("Model")
	foliage.Name = "VillageSculptedFoliage"
	foliage.Parent = props

	local pineSpecs: { { pos: Vector3, s: number, style: "sculpted" | "realistic" } } = {
		{ pos = Vector3.new(-41, 1.6, 40.5), s = 0.50, style = "realistic" },
		{ pos = Vector3.new(-76, 0.0, 57.0), s = 0.62, style = "realistic" },
		{ pos = Vector3.new(32, 2.8, 44.0), s = 0.64, style = "realistic" },
		{ pos = Vector3.new(84, 2.8, 42.0), s = 0.68, style = "realistic" },
		{ pos = Vector3.new(22.5, 5.2, -12.5), s = 0.58, style = "realistic" },
		{ pos = Vector3.new(-61, 1.6, 41.0), s = 0.56, style = "realistic" },
		{ pos = Vector3.new(92, 5.2, -17.0), s = 0.66, style = "realistic" },
		{ pos = Vector3.new(-92, 4.2, 2.5), s = 0.60, style = "realistic" },
		{ pos = Vector3.new(-64, 6.2, -48.0), s = 0.64, style = "realistic" },
	}
	for i, spec in pineSpecs do
		if spec.style == "sculpted" then
			VillageFoliageBuilder.BuildSculptedPine(
				foliage,
				`VillagePine_{i}`,
				spec.pos,
				spec.s,
				600 + i * 23
			)
		else
			VillageFoliageBuilder.BuildRealisticBackgroundTree(
				foliage,
				`VillagePine_{i}`,
				spec.pos,
				{
					scale = spec.s,
					seed = 600 + i * 23,
					castShadow = true,
					isDistant = false,
					sinkDepth = 1.0,
					fallbackStyle = "pine",
				}
			)
		end
	end

	local shrubSpecs = {
		{ pos = Vector3.new(-49, 1.6, 33), s = 0.85 },
		{ pos = Vector3.new(-29, 1.6, 29), s = 0.72 },
		{ pos = Vector3.new(6.0, 2.8, 37), s = 0.95 },
		{ pos = Vector3.new(68, 2.8, 24), s = 1.1 },
		{ pos = Vector3.new(78, 2.8, 30), s = 1.0 },
		{ pos = Vector3.new(36, 5.2, 16), s = 0.85 },
		{ pos = Vector3.new(-24, 4.2, -2), s = 0.8 },
	}
	for i, spec in shrubSpecs do
		VillageFoliageBuilder.BuildShrub(
			foliage,
			`VillageShrub_{i}`,
			spec.pos,
			spec.s,
			700 + i * 17
		)
	end

	-- Rustic weathered split-rail wood fences along foreground & perimeter edges
	local fences = Instance.new("Model")
	fences.Name = "VillageFences"
	fences.Parent = props
	buildFenceSegment(
		fences,
		"Fence_SW_Edge",
		Vector3.new(-98, 0.0, 91),
		Vector3.new(-66, 0.0, 91),
		901
	)
	buildFenceSegment(
		fences,
		"Fence_SE_Edge_L",
		Vector3.new(8, 0.0, 92),
		Vector3.new(56, 0.0, 92),
		902
	)
	buildFenceSegment(
		fences,
		"Fence_SE_Edge_R",
		Vector3.new(68, 0.0, 92),
		Vector3.new(98, 0.0, 92),
		905
	)
	buildFenceSegment(
		fences,
		"Fence_West",
		Vector3.new(-100, 1.6, 44),
		Vector3.new(-100, 1.6, 8),
		903
	)
	buildFenceSegment(
		fences,
		"Fence_East",
		Vector3.new(102, 2.8, 56),
		Vector3.new(102, 2.8, 19),
		904
	)

	return props
end

return table.freeze(VillagePropsAndLandmarksBuilder)
