--!strict

local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local VillageFoliageBuilder = require(script.Parent:WaitForChild("VillageFoliageBuilder"))
local VillageMaterials = require(script.Parent:WaitForChild("VillageMaterials"))
local VillagePalette = require(script.Parent:WaitForChild("VillagePalette"))

local C = VillagePalette.Colors
local v = VillagePalette.v
local makeWedge = VillagePalette.makeWedge

local VillageTerrainAndRoadsBuilder = {}

-- Builds a thick grass terrace box whose top sits strictly at topY and base extends down to bottomY.
local function makeTerrace(
	parent: Instance,
	name: string,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	topY: number,
	bottomY: number,
	color: Color3,
	material: Enum.Material?
)
	local h = topY - bottomY
	GrayboxPrimitives.MakePart({
		name = name,
		position = v((minX + maxX) * 0.5, bottomY + h * 0.5, (minZ + maxZ) * 0.5),
		size = Vector3.new(maxX - minX, h, maxZ - minZ),
		color = color,
		material = material or Enum.Material.Grass,
		parent = parent,
	})
end

-- Builds a dry-stacked ishigaki stone retaining wall with staggered stone course reliefs.
local function buildIshigakiWall(
	parent: Instance,
	namePrefix: string,
	startPos: Vector3,
	endPos: Vector3,
	height: number,
	thickness: number
)
	local delta = endPos - startPos
	local len = delta.Magnitude
	if len < 0.5 then
		return
	end
	local mid = (startPos + endPos) * 0.5
	local lookCF = CFrame.lookAt(
		v(mid.X, mid.Y + height * 0.5, mid.Z),
		v(endPos.X, mid.Y + height * 0.5, endPos.Z)
	)
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")

	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Core`,
		cframe = lookCF,
		size = Vector3.new(thickness, height, len),
		color = C.STONE_MID,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = parent,
	})
	-- Coping capstone strip along top edge
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Cap`,
		cframe = lookCF * CFrame.new(0, height * 0.5 + 0.12, 0),
		size = Vector3.new(thickness + 0.25, 0.28, len + 0.2),
		color = C.STONE_LIGHT,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		canCollide = false,
		parent = parent,
	})
	-- Subtle staggered stone relief blocks for dry-stacked texture (lean count)
	local stoneStep = 5.5
	local count = math.floor(len / stoneStep)
	for i = 1, count do
		local t = (i - 0.5) / count
		local zOff = (t - 0.5) * len
		local yOff = if i % 2 == 0 then -height * 0.18 else height * 0.14
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_Course_{i}`,
			cframe = lookCF * CFrame.new(0, yOff, zOff),
			size = Vector3.new(thickness + 0.22, height * 0.36, stoneStep * 0.72),
			color = if i % 3 == 0 then C.STONE_DARK else C.STONE_LIGHT,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			canCollide = false,
			parent = parent,
		})
	end

	-- Mossy stone patches & base weed tufts grounding the retaining wall
	for m = 1, 2 do
		local frac = if m == 1 then 0.28 else 0.72
		local zOff = (frac - 0.5) * len
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_Moss_{m}`,
			cframe = lookCF * CFrame.new(0, -height * 0.28, zOff),
			size = Vector3.new(thickness + 0.28, height * 0.38, 3.8),
			color = if m == 1 then C.MOSS_DARK else C.THATCH_MOSS,
			material = Enum.Material.LeafyGrass,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = parent,
		})
		if not string.find(namePrefix, "Wall_MidRightTerrace", 1, true) then
			local tuftWorld = (lookCF * CFrame.new(thickness * 0.5 + 0.55, -height * 0.5, zOff)).Position
			VillageFoliageBuilder.BuildGrassTuft(
				parent,
				`{namePrefix}_Tuft_{m}`,
				tuftWorld - v(0, 0, 0),
				0.85,
				math.floor(len * 7) + m * 13
			)
		end
	end
end

-- Builds a wide stone stairway with a single smooth invisible WedgePart ramp collider so avatars never snag.
local function buildStoneStairway(
	parent: Instance,
	name: string,
	startPos: Vector3,
	endPos: Vector3,
	width: number
)
	local stair = Instance.new("Model")
	stair.Name = name
	stair.Parent = parent

	local horiz = Vector3.new(endPos.X - startPos.X, 0, endPos.Z - startPos.Z)
	local run = horiz.Magnitude
	local rise = endPos.Y - startPos.Y
	local mid = (startPos + endPos) * 0.5
	-- WedgePart low edge is at local -Z, high face at local +Z -> lookAt startPos places +Z at endPos
	local baseCF = CFrame.lookAt(v(mid.X, mid.Y, mid.Z), v(startPos.X, mid.Y, startPos.Z))

	local collider = makeWedge(
		stair,
		`{name}_RampCollider`,
		baseCF,
		Vector3.new(width, rise, run),
		C.STONE_MID,
		Enum.Material.Cobblestone,
		true
	)
	collider.Transparency = 1
	collider.CastShadow = false

	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")

	-- Solid stone body tucked slightly underneath
	makeWedge(
		stair,
		`{name}_Body`,
		baseCF * CFrame.new(0, -0.15, 0),
		Vector3.new(width - 0.1, math.max(0.2, rise - 0.25), run),
		C.STONE_DARK,
		Enum.Material.Cobblestone,
		false,
		stoneVar
	)

	-- Visual stone steps (non-colliding)
	local stepCount = math.max(5, math.floor(rise / 0.35))
	local stepDepth = run / stepCount
	local stepH = rise / stepCount
	for i = 1, stepCount do
		local frac = (i - 0.5) / stepCount
		local localZ = (frac - 0.5) * run
		local localY = (frac - 0.5) * rise
		GrayboxPrimitives.MakePart({
			name = `Step_{i}`,
			cframe = baseCF * CFrame.new(0, localY, localZ),
			size = Vector3.new(width, stepH + 0.08, stepDepth + 0.14),
			color = if i % 2 == 0 then C.STONE_LIGHT else C.STONE_MID,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			canCollide = false,
			parent = stair,
		})
	end

	-- Sloped dry-stone cheek walls following the stair incline cleanly
	for _, xSide in { -1, 1 } do
		makeWedge(
			stair,
			`CheekSlope_{xSide}`,
			baseCF * CFrame.new(xSide * (width * 0.5 + 0.45), 0.12, 0),
			Vector3.new(0.9, rise + 0.45, run + 0.4),
			C.STONE_MID,
			Enum.Material.Cobblestone,
			true,
			stoneVar
		)
		GrayboxPrimitives.MakePart({
			name = `CheekBase_{xSide}`,
			cframe = baseCF * CFrame.new(xSide * (width * 0.5 + 0.45), -rise * 0.5 - 0.15, 0),
			size = Vector3.new(0.92, 0.5, run + 0.4),
			color = C.STONE_DARK,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			parent = stair,
		})
	end
end

-- Smoothly sloped grass wedge ramp connecting lowEdgePos (bottom center) up to highEdgePos (top center).
local function buildGrassRamp(
	parent: Instance,
	name: string,
	lowEdgePos: Vector3,
	highEdgePos: Vector3,
	width: number,
	color: Color3?
)
	local horiz = Vector3.new(highEdgePos.X - lowEdgePos.X, 0, highEdgePos.Z - lowEdgePos.Z)
	local run = horiz.Magnitude
	local rise = highEdgePos.Y - lowEdgePos.Y
	local mid = (lowEdgePos + highEdgePos) * 0.5
	local baseCF = CFrame.lookAt(v(mid.X, mid.Y, mid.Z), v(lowEdgePos.X, mid.Y, lowEdgePos.Z))
	makeWedge(
		parent,
		name,
		baseCF,
		Vector3.new(width, rise, run),
		color or C.GRASS_PRIMARY,
		Enum.Material.Grass,
		true
	)
end

-- Builds a sweeping segmented macadam road whose top surface passes exactly through each waypoint.
-- Splits cleanly at VillageRiverBridge (south abutment at (-53.5, 0.15, 84.5), north abutment at (-43.5, 0.45, 64.5)).
local function buildRoadChain(
	parent: Instance,
	waypoints: { { pos: Vector3, w: number } },
	indexOffset: number,
	roadVar: string?,
	stoneVar: string?
)
	local thickness = 1.6
	for i = 1, #waypoints - 1 do
		local segIdx = i + indexOffset
		local a = waypoints[i]
		local b = waypoints[i + 1]
		local mid = (a.pos + b.pos) * 0.5
		local segLen = (b.pos - a.pos).Magnitude
		local width = (a.w + b.w) * 0.5
		local stagger = if segIdx % 2 == 0 then -0.015 else 0
		local lookCF = CFrame.lookAt(v(mid.X, mid.Y, mid.Z), v(b.pos.X, b.pos.Y, b.pos.Z))

		local isLastInChain = (i == #waypoints - 1)
		local segOverlap = if isLastInChain then 0.5 else 2.2
		GrayboxPrimitives.MakePart({
			name = `RoadSeg_{segIdx}`,
			cframe = lookCF * CFrame.new(0, -thickness * 0.5 + stagger, 0),
			size = Vector3.new(width, thickness, segLen + segOverlap),
			color = C.ROAD_MACADAM,
			material = Enum.Material.Asphalt,
			materialVariant = roadVar,
			parent = parent,
		})

		-- Subtle tire-track ruts along wheel lanes
		if segIdx % 2 == 1 then
			for _, side in { -1, 1 } do
				GrayboxPrimitives.MakePart({
					name = `TireTrack_{segIdx}_{side}`,
					cframe = lookCF * CFrame.new(side * (width * 0.22), 0.02 + stagger, 0),
					size = Vector3.new(1.35, 0.03, segLen * 0.85),
					color = C.ROAD_TIRE_TRACK,
					material = Enum.Material.Asphalt,
					transparency = 0.52,
					canCollide = false,
					canQuery = false,
					canTouch = false,
					castShadow = false,
					parent = parent,
				})
			end
		end

		-- Subtle low mossy stone curb shoulders + patchy dirt verges along both edges
		for _, side in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `RoadCurb_{segIdx}_{side}`,
				cframe = lookCF * CFrame.new(side * (width * 0.5 + 0.35), 0.04 + stagger, 0),
				size = Vector3.new(0.7, 0.16, segLen),
				color = C.ROAD_CURB,
				material = Enum.Material.Cobblestone,
				materialVariant = stoneVar,
				canCollide = false,
				parent = parent,
			})
			if (segIdx + side) % 3 == 0 then
				GrayboxPrimitives.MakePart({
					name = `RoadVerge_{segIdx}_{side}`,
					cframe = lookCF * CFrame.new(side * (width * 0.5 + 1.05), 0.03 + stagger, 0),
					size = Vector3.new(1.4, 0.08, segLen * 0.65),
					color = C.ROAD_VERGE_DIRT,
					material = Enum.Material.Ground,
					canCollide = false,
					canQuery = false,
					canTouch = false,
					castShadow = false,
					parent = parent,
				})
			end
		end

		-- Shallow damp road patches on segments 2, 4, and 7 (layered cylinders instead of flat blue squares)
		if segIdx == 2 or segIdx == 4 or segIdx == 7 then
			local px = if segIdx == 4 then -1.2 else 1.4
			local pDiam = if segIdx == 2 then 4.2 else 3.4
			GrayboxPrimitives.MakePart({
				name = `PuddleBorder_{segIdx}`,
				cframe = lookCF
					* CFrame.new(px, 0.014 + stagger, 0)
					* CFrame.Angles(0, 0, math.rad(90)),
				size = Vector3.new(0.03, pDiam + 0.9, pDiam + 1.5),
				shape = Enum.PartType.Cylinder,
				color = C.GRIME_STAIN,
				material = Enum.Material.Asphalt,
				transparency = 0.62,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = parent,
			})
			local puddle = GrayboxPrimitives.MakePart({
				name = `RoadPuddle_{segIdx}`,
				cframe = lookCF
					* CFrame.new(px, 0.028 + stagger, 0)
					* CFrame.Angles(0, 0, math.rad(90)),
				size = Vector3.new(0.03, pDiam, pDiam + 0.6),
				shape = Enum.PartType.Cylinder,
				color = Color3.fromRGB(68, 74, 76),
				material = Enum.Material.SmoothPlastic,
				transparency = 0.52,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = parent,
			})
			puddle.Reflectance = 0.12
		end
	end
end

local function buildCurvingRoad(parent: Instance)
	local road = Instance.new("Model")
	road.Name = "CurvingMacadamRoad"
	road.Parent = parent

	local roadVar = VillageMaterials.GetVariantName("RoadCracked")
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")

	local southApproach = {
		{ pos = Vector3.new(-60.0, 0.0, 96.5), w = 11.5 },
		{ pos = Vector3.new(-53.5, 0.15, 84.5), w = 11.4 },
	}
	local northWaypoints = {
		{ pos = Vector3.new(-43.5, 0.45, 64.5), w = 11.2 },
		{ pos = Vector3.new(-42, 0.5, 62.5), w = 11.2 },
		{ pos = Vector3.new(-28, 1.1, 48), w = 10.8 },
		{ pos = Vector3.new(-14, 1.8, 34), w = 10.2 },
		{ pos = Vector3.new(-6, 2.6, 20), w = 9.8 },
		{ pos = Vector3.new(-2, 3.5, 6), w = 9.4 },
		{ pos = Vector3.new(1, 4.6, -10), w = 9.2 },
		{ pos = Vector3.new(3, 6.32, -28), w = 9.0 },
		{ pos = Vector3.new(4, 6.42, -52), w = 9.0 },
		{ pos = Vector3.new(4, 7.62, -60), w = 9.0 },
		{ pos = Vector3.new(4, 7.62, -70), w = 9.0 },
	}

	buildRoadChain(road, southApproach, 0, roadVar, stoneVar)
	buildRoadChain(road, northWaypoints, 1, roadVar, stoneVar)

	-- Cobblestone apron connecting HeroFarmhouse East doorway ramp flush to the west edge of the road
	local apronStart = Vector3.new(-23.0, 1.66, 19.0)
	local apronEnd = Vector3.new(-11.8, 2.52, 20.2)
	local apronMid = (apronStart + apronEnd) * 0.5
	local apronLen = (apronEnd - apronStart).Magnitude
	local apronCF =
		CFrame.lookAt(v(apronMid.X, apronMid.Y, apronMid.Z), v(apronEnd.X, apronEnd.Y, apronEnd.Z))
	GrayboxPrimitives.MakePart({
		name = "HeroApproachApron",
		cframe = apronCF * CFrame.new(0, -0.5, 0),
		size = Vector3.new(5.2, 1.0, apronLen),
		color = C.STONE_LIGHT,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = road,
	})

	-- Upper Courtyard cobblestone plaza (centered around Well & Loudspeaker Pole; top Y = 6.26)
	GrayboxPrimitives.MakePart({
		name = "UpperCourtyardPlaza",
		position = v(2, 6.20, -38),
		size = Vector3.new(28, 0.12, 24),
		color = C.STONE_LIGHT,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		canCollide = false,
		parent = road,
	})
end

-- Builds the foreground concrete/stone drainage culvert beside the road bend and wildflower clusters.
local function buildCulvertAndWildflowers(parent: Instance)
	local detail = Instance.new("Model")
	detail.Name = "CulvertAndWildflowers"
	detail.Parent = parent

	-- Drainage culvert recessed cleanly into the Terrace_MidRight West embankment
	local culvX, culvZ = 0.6, 40.0
	local culvCF = CFrame.new(v(culvX, 1.2, culvZ)) * CFrame.Angles(0, math.rad(-90), 0)
	-- Headwall slab
	GrayboxPrimitives.MakePart({
		name = "CulvertHeadwall",
		cframe = culvCF * CFrame.new(0, 0, -0.2),
		size = Vector3.new(7.5, 2.4, 1.2),
		color = C.CULVERT_CONCRETE,
		material = Enum.Material.Concrete,
		parent = detail,
	})
	-- Top coping lip
	GrayboxPrimitives.MakePart({
		name = "CulvertCoping",
		cframe = culvCF * CFrame.new(0, 1.28, 0.0),
		size = Vector3.new(8.2, 0.3, 1.5),
		color = C.STONE_LIGHT,
		material = Enum.Material.Concrete,
		canCollide = false,
		parent = detail,
	})
	-- Recessed dark culvert mouth
	GrayboxPrimitives.MakePart({
		name = "CulvertOpening",
		cframe = culvCF * CFrame.new(0, -0.35, 0.42),
		size = Vector3.new(4.8, 1.6, 0.4),
		color = Color3.fromRGB(34, 34, 32),
		material = Enum.Material.Slate,
		canCollide = false,
		parent = detail,
	})
	-- Compact trapezoidal wing walls tucked into the embankment slope
	for _, xSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `CulvertWing_{xSide}`,
			cframe = culvCF
				* CFrame.new(xSide * 3.7, -0.15, 0.9)
				* CFrame.Angles(0, xSide * math.rad(-18), 0),
			size = Vector3.new(0.85, 2.1, 2.2),
			color = C.CULVERT_CONCRETE,
			material = Enum.Material.Concrete,
			parent = detail,
		})
	end
	-- Shallow stone culvert trough floor + mossy scum & grime streaks
	GrayboxPrimitives.MakePart({
		name = "CulvertTrough",
		cframe = culvCF * CFrame.new(0, -1.05, 1.25),
		size = Vector3.new(5.6, 0.3, 2.8),
		color = C.STONE_DARK,
		material = Enum.Material.Cobblestone,
		materialVariant = VillageMaterials.GetVariantName("StoneMossy"),
		canCollide = false,
		parent = detail,
	})
	GrayboxPrimitives.MakePart({
		name = "CulvertMossScum",
		cframe = culvCF * CFrame.new(0.3, -0.88, 1.2),
		size = Vector3.new(3.6, 0.06, 2.0),
		color = C.MOSS_DARK,
		material = Enum.Material.LeafyGrass,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = detail,
	})
	for _, xSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `CulvertGrime_{xSide}`,
			cframe = culvCF * CFrame.new(xSide * 2.8, 0.0, 0.44),
			size = Vector3.new(0.7, 2.2, 0.05),
			color = C.GRIME_STAIN,
			material = Enum.Material.Slate,
			transparency = 0.42,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = detail,
		})
		local wtPos = (culvCF * CFrame.new(xSide * 4.2, -1.0, 1.6)).Position
		VillageFoliageBuilder.BuildGrassTuft(
			detail,
			`CulvertTuft_{xSide}`,
			wtPos - v(0, 0, 0),
			0.9,
			400 + xSide * 5
		)
	end

	-- Roadside wildflower clumps nestled naturally in the grass off the asphalt curb
	local clumpSpecs = {
		{ x = -22.5, y = 0.0, z = 54.5, w = 2.4 },
		{ x = -18.5, y = 0.0, z = 50.5, w = 2.1 },
		{ x = -14.5, y = 0.0, z = 46.0, w = 2.5 },
		{ x = -11.5, y = 0.0, z = 41.5, w = 2.2 },
		{ x = -34.0, y = 1.6, z = 36.5, w = 2.2 },
		{ x = -28.0, y = 1.6, z = 34.0, w = 2.0 },
		{ x = -46.5, y = 1.6, z = 34.0, w = 2.0 },
		{ x = 22.0, y = 2.8, z = 38.0, w = 2.4 },
	}
	for i, c in clumpSpecs do
		VillageFoliageBuilder.BuildWildflowerClump(
			detail,
			`WildflowerClump_{i}`,
			Vector3.new(c.x, c.y, c.z),
			c.w,
			500 + i * 17
		)
	end
end

-- Builds the dense vertical cedar trunk curtain behind the rooftops and towering forested mountainside.
local function buildMountainBackdrop(parent: Instance)
	local backdrop = Instance.new("Model")
	backdrop.Name = "MountainBackdrop"
	backdrop.Parent = parent

	local nearTreeline = Instance.new("Model")
	nearTreeline.Name = "NearTreeline"
	nearTreeline.Parent = backdrop

	local forestLOD = Instance.new("Model")
	forestLOD.Name = "MountainForestLOD"
	pcall(function()
		forestLOD.LevelOfDetail = Enum.ModelLevelOfDetail.SLIM
	end)
	forestLOD.Parent = backdrop

	-- 1. Towering multi-ridge mountain slopes wrapping North, West, and East (Y = 8 -> 145)
	-- WedgePart high face is local +Z -> yaw 180 places high peak at -Z (North backdrop)
	local ridgeSpecs = {
		-- Main North Mountain Wall (3 wide overlapping layers)
		{ x = -140, y = 64, z = -168, w = 210, h = 128, l = 158, yaw = 176, color = C.CEDAR_GREEN },
		{ x = -20, y = 72, z = -172, w = 220, h = 144, l = 166, yaw = 180, color = C.CEDAR_GREEN },
		{ x = 115, y = 68, z = -166, w = 220, h = 136, l = 162, yaw = 184, color = C.PINE_GREEN },
		-- Upper secondary mottled autumn/evergreen crest patches
		{
			x = -80,
			y = 78,
			z = -176,
			w = 130,
			h = 132,
			l = 124,
			yaw = 172,
			color = C.AUTUMN_RUSSET,
		},
		{ x = 42, y = 76, z = -178, w = 140, h = 136, l = 126, yaw = 188, color = C.AUTUMN_OCHRE },
		{ x = -15, y = 84, z = -205, w = 310, h = 148, l = 118, yaw = 180, color = C.PINE_GREEN },
		-- Lower North foothill skirt meeting cedar line
		{ x = -90, y = 26, z = -115, w = 195, h = 52, l = 84, yaw = 180, color = C.PINE_GREEN },
		{ x = 80, y = 28, z = -115, w = 205, h = 56, l = 84, yaw = 180, color = C.CEDAR_GREEN },
		-- NW and NE corner wedges sealing seams between North and flank ridges
		{
			x = -175,
			y = 58,
			z = -132,
			w = 160,
			h = 120,
			l = 150,
			yaw = -135,
			color = C.CEDAR_GREEN,
		},
		{ x = 175, y = 58, z = -132, w = 160, h = 120, l = 150, yaw = 135, color = C.PINE_GREEN },
		-- West flank ridges (high peak toward -X -> yaw -90)
		{ x = -178, y = 40, z = -56, w = 150, h = 80, l = 120, yaw = -90, color = C.CEDAR_GREEN },
		{ x = -182, y = 44, z = 44, w = 150, h = 88, l = 122, yaw = -88, color = C.PINE_GREEN },
		{ x = -168, y = 42, z = -6, w = 116, h = 76, l = 104, yaw = -94, color = C.AUTUMN_RUSSET },
		-- East flank ridges (high peak toward +X -> yaw +90)
		{ x = 180, y = 42, z = -54, w = 152, h = 84, l = 122, yaw = 90, color = C.CEDAR_GREEN },
		{ x = 182, y = 46, z = 46, w = 152, h = 92, l = 122, yaw = 92, color = C.PINE_GREEN },
		{ x = 166, y = 40, z = 2, w = 116, h = 74, l = 100, yaw = 86, color = C.AUTUMN_OCHRE },
		-- SW and SE corner wedges grounding flank-to-horizon transitions
		{ x = -175, y = 34, z = 128, w = 160, h = 68, l = 130, yaw = -45, color = C.PINE_GREEN },
		{ x = 175, y = 34, z = 128, w = 160, h = 68, l = 130, yaw = 45, color = C.CEDAR_GREEN },
		-- Subtle distant South horizon hills far behind camera so spinning 360 stays grounded
		{ x = -95, y = 24, z = 162, w = 210, h = 48, l = 88, yaw = 6, color = C.PINE_GREEN },
		{ x = 95, y = 26, z = 162, w = 210, h = 52, l = 88, yaw = -6, color = C.CEDAR_GREEN },
	}
	for i, r in ridgeSpecs do
		makeWedge(
			backdrop,
			`MountainRidge_{i}`,
			CFrame.new(v(r.x, r.y - 2, r.z)) * CFrame.Angles(0, math.rad(r.yaw), 0),
			Vector3.new(r.w, r.h, r.l),
			r.color,
			Enum.Material.Grass,
			false
		)
	end

	-- Continuous recessed rear curtain behind North mountain wedges to seal any remaining sky seam
	GrayboxPrimitives.MakePart({
		name = "MountainBackdropCurtain_North",
		position = v(0, 72.5, -238),
		size = Vector3.new(520, 145, 16),
		color = C.CEDAR_SHADOW,
		material = Enum.Material.Grass,
		canCollide = false,
		castShadow = false,
		parent = backdrop,
	})

	-- Exact ground & slope elevation sampler across ValleyFloor_North, outer terraces, ramp, and MountainRidge_* wedges
	local outerTerraces = {
		{ minX = -115, maxX = -20, minZ = 8, maxZ = 44, topY = 1.6 }, -- Terrace_HeroWest
		{ minX = -115, maxX = -12, minZ = -26, maxZ = -8, topY = 4.2 }, -- Terrace_WestMid
		{ minX = -115, maxX = -30, minZ = -8, maxZ = 8, topY = 4.2 }, -- Terrace_WestMid_Far
		{ minX = 0, maxX = 115, minZ = 19, maxZ = 56, topY = 2.8 }, -- Terrace_MidRight
		{ minX = 16, maxX = 120, minZ = -36, maxZ = 19, topY = 5.2 }, -- Terrace_EastUpper
		{ minX = -115, maxX = 115, minZ = -62, maxZ = -26, topY = 6.2 }, -- Terrace_UpperHamlet
		{ minX = -50, maxX = 50, minZ = -84, maxZ = -60, topY = 7.5 }, -- Terrace_NorthGate
	}

	local function sampleBackdropGroundY(x: number, z: number): number
		local bestY = 0.0
		for _, t in outerTerraces do
			if x >= t.minX and x <= t.maxX and z >= t.minZ and z <= t.maxZ then
				bestY = math.max(bestY, t.topY)
			end
		end
		-- Ramp_HeroWest_South
		if x >= -113 and x <= -23 and z >= 44 and z <= 56 then
			local rampY = 1.6 * math.clamp((56 - z) / 12, 0, 1)
			bestY = math.max(bestY, rampY)
		end
		-- MountainRidge_* wedges (inverse Y rotation into wedge local space)
		for _, r in ridgeSpecs do
			local rad = math.rad(r.yaw)
			local cosY = math.cos(rad)
			local sinY = math.sin(rad)
			local dx = x - r.x
			local dz = z - r.z
			local lx = cosY * dx - sinY * dz
			local lz = sinY * dx + cosY * dz
			if math.abs(lx) <= r.w * 0.5 and math.abs(lz) <= r.l * 0.5 then
				local t = (lz + r.l * 0.5) / r.l
				local surfaceY = (r.y - 2) - r.h * 0.5 + t * r.h
				bestY = math.max(bestY, surfaceY)
			end
		end
		return bestY
	end

	local function sampleSeatedGroundY(x: number, z: number, footRadius: number): number
		local y = sampleBackdropGroundY(x, z)
		y = math.min(y, sampleBackdropGroundY(x + footRadius, z))
		y = math.min(y, sampleBackdropGroundY(x - footRadius, z))
		y = math.min(y, sampleBackdropGroundY(x, z + footRadius))
		y = math.min(y, sampleBackdropGroundY(x, z - footRadius))
		return y
	end

	local function nudgeClearOfTallCliffs(x: number, z: number): (number, number)
		-- Terrace_NorthGate side cliffs (X = +/-50, z in [-85.2, -58.8])
		if z >= -85.2 and z <= -58.8 and math.abs(math.abs(x) - 50) < 1.4 then
			x = math.sign(x) * (if math.abs(x) < 50 then 48.5 else 51.5)
		end
		-- Terrace_UpperHamlet north cliff (Z = -62, |x| in [48.5, 116.5])
		if math.abs(x) >= 48.5 and math.abs(x) <= 116.5 and math.abs(z + 62) < 1.4 then
			z = if z < -62 then -63.5 else -60.5
		end
		-- Terrace_EastUpper east cliff (X = +120, z in [-37.2, 20.2])
		if z >= -37.2 and z <= 20.2 and math.abs(x - 120) < 1.4 then
			x = if x < 120 then 118.5 else 121.5
		end
		-- Outer X = +/-115 terrace edges (z in [-63.2, 57.2])
		if z >= -63.2 and z <= 57.2 and math.abs(math.abs(x) - 115) < 1.4 then
			x = math.sign(x) * (if math.abs(x) < 115 then 113.5 else 116.5)
		end
		return x, z
	end

	local rng = Random.new(8421)
	local treeIdx = 0

	local function placeBackdropTree(
		targetParent: Instance,
		name: string,
		x: number,
		z: number,
		scale: number,
		sinkDepth: number,
		isDistant: boolean,
		castShadow: boolean,
		footRadius: number,
		nudgeCliffs: boolean
	)
		treeIdx += 1
		if nudgeCliffs then
			x, z = nudgeClearOfTallCliffs(x, z)
		end
		local baseY = sampleSeatedGroundY(x, z, footRadius)
		VillageFoliageBuilder.BuildRealisticBackgroundTree(
			targetParent,
			name,
			Vector3.new(x, baseY, z),
			{
				scale = scale,
				seed = 800 + treeIdx * 19,
				castShadow = castShadow,
				isDistant = isDistant,
				sinkDepth = sinkDepth,
				variantIndex = treeIdx,
				fallbackStyle = "cedar",
			}
		)
	end

	-- 2. North Curtain (X in [-140, +140]): 3 staggered rows sealing rooftops and North curfew gate
	-- Row 1 (NearTreeline, castShadow = true, skips |X - 4| < 10.5)
	local northRow1Count = 33
	for i = 0, northRow1Count - 1 do
		local frac = i / (northRow1Count - 1)
		local cx = -138 + frac * 276 + rng:NextNumber(-1.6, 1.6)
		local cz = -70.0 + rng:NextNumber(-1.4, 1.3)
		if math.abs(cx - 4) < 10.5 then
			continue
		end
		local isFill = i % 4 == 2
		local scale = if isFill then rng:NextNumber(0.64, 0.78) else rng:NextNumber(0.88, 1.18)
		local sink = if isFill then 1.7 else 2.0
		placeBackdropTree(
			nearTreeline,
			`NorthRow1Tree_{i}`,
			cx,
			cz,
			scale,
			sink,
			false,
			true,
			0.75,
			true
		)
	end

	-- Row 2 (MountainForestLOD, half-step staggered, skips |X - 4| < 9.5)
	local northRow2Count = 31
	for i = 0, northRow2Count - 1 do
		local frac = i / (northRow2Count - 1)
		local cx = -139.5 + frac * 279 + rng:NextNumber(-1.8, 1.8)
		local cz = -79.0 + rng:NextNumber(-1.5, 1.5)
		if math.abs(cx - 4) < 9.5 then
			continue
		end
		local isFill = i % 4 == 0
		local scale = if isFill then rng:NextNumber(0.66, 0.78) else rng:NextNumber(1.05, 1.35)
		local sink = if isFill then 1.8 else 2.2
		placeBackdropTree(
			forestLOD,
			`NorthRow2Tree_{i}`,
			cx,
			cz,
			scale,
			sink,
			true,
			false,
			0.75,
			true
		)
	end

	-- Row 3 / Gate Seal (MountainForestLOD, continuous across X = 4)
	local northRow3Count = 29
	for i = 0, northRow3Count - 1 do
		local frac = i / (northRow3Count - 1)
		local cx = -140 + frac * 280 + rng:NextNumber(-1.8, 1.8)
		local cz = -88.5 + rng:NextNumber(-1.6, 1.5)
		local scale = rng:NextNumber(1.15, 1.42)
		placeBackdropTree(
			forestLOD,
			`NorthRow3Tree_{i}`,
			cx,
			cz,
			scale,
			2.4,
			true,
			false,
			0.75,
			true
		)
	end

	-- Dedicated eye-level gate-seal conifers behind road end (Z = -70)
	for i, baseX in { 0.5, 7.5 } do
		local gx = baseX + rng:NextNumber(-0.8, 0.8)
		local gz = -84.8 + rng:NextNumber(-0.8, 0.8)
		local scale = rng:NextNumber(0.68, 0.76)
		placeBackdropTree(
			forestLOD,
			`NorthGateSealFill_{i}`,
			gx,
			gz,
			scale,
			1.8,
			true,
			false,
			0.75,
			true
		)
	end

	-- 3. West & East Flanks North of River (|X| >= 108.5 > 105.5, Z in [-64, +58.5])
	for _, side in { -1, 1 } do
		local sideTag = if side < 0 then "West" else "East"
		-- Row 1 (NearTreeline, castShadow = true)
		local flankRow1Count = 15
		for i = 0, flankRow1Count - 1 do
			local frac = i / (flankRow1Count - 1)
			local fx = side * (110.0 + rng:NextNumber(-1.5, 1.5))
			local fz = math.clamp(-64.0 + frac * 121.5 + rng:NextNumber(-1.5, 1.5), -65.0, 58.5)
			local isFill = if side < 0 then i % 4 == 2 else i % 4 == 1
			local scale = if isFill then rng:NextNumber(0.64, 0.78) else rng:NextNumber(0.88, 1.18)
			local sink = if isFill then 1.7 else 2.0
			placeBackdropTree(
				nearTreeline,
				`{sideTag}Row1Tree_{i}`,
				fx,
				fz,
				scale,
				sink,
				false,
				true,
				0.75,
				true
			)
		end

		-- Row 2 (MountainForestLOD, half-step staggered; East clears Terrace_EastUpper X = 120 cliff)
		local flankRow2Count = 14
		local baseAbsX = if side < 0 then 120.5 else 122.2
		for i = 0, flankRow2Count - 1 do
			local frac = i / (flankRow2Count - 1)
			local fx = side * (baseAbsX + rng:NextNumber(-1.4, 1.4))
			local fz = math.clamp(-60.0 + frac * 117.5 + rng:NextNumber(-1.6, 1.6), -61.5, 58.5)
			local isFill = i % 4 == 0
			local scale = if isFill then rng:NextNumber(0.66, 0.78) else rng:NextNumber(1.05, 1.35)
			local sink = if isFill then 1.9 else 2.4
			placeBackdropTree(
				forestLOD,
				`{sideTag}Row2Tree_{i}`,
				fx,
				fz,
				scale,
				sink,
				true,
				false,
				0.75,
				true
			)
		end
	end

	-- 4. NW & NE Corner Seals bridging North curtain and West/East flanks
	local cornerSpecs = {
		{ absX = 116.5, z = -65.0, sMin = 0.72, sMax = 0.84, sink = 1.9 },
		{ absX = 125.0, z = -62.0, sMin = 1.08, sMax = 1.24, sink = 2.2 },
		{ absX = 134.0, z = -60.0, sMin = 1.16, sMax = 1.32, sink = 2.4 },
		{ absX = 128.0, z = -73.0, sMin = 1.14, sMax = 1.30, sink = 2.4 },
		{ absX = 142.0, z = -66.0, sMin = 1.22, sMax = 1.38, sink = 2.6 },
		{ absX = 136.0, z = -83.0, sMin = 1.24, sMax = 1.40, sink = 2.6 },
		{ absX = 145.0, z = -78.0, sMin = 1.28, sMax = 1.42, sink = 2.8 },
	}
	for _, side in { -1, 1 } do
		local cornerTag = if side < 0 then "NW" else "NE"
		for i, c in cornerSpecs do
			local cx = side * c.absX + rng:NextNumber(-1.3, 1.3)
			local cz = c.z + rng:NextNumber(-1.3, 1.3)
			local scale = rng:NextNumber(c.sMin, c.sMax)
			placeBackdropTree(
				forestLOD,
				`{cornerTag}CornerTree_{i}`,
				cx,
				cz,
				scale,
				c.sink,
				true,
				false,
				0.75,
				true
			)
		end
	end

	-- 5. Upper North mountain slope conifers (SLIM LOD, CastShadow = false) seated via exact wedge sampler
	local northSlopeRows = {
		{ z = -102, xMin = -168, xMax = 168, cols = 19, sMin = 1.35, sMax = 1.52, sink = 2.6 },
		{ z = -121, xMin = -166, xMax = 166, cols = 18, sMin = 1.46, sMax = 1.65, sink = 3.0 },
		{ z = -141, xMin = -156, xMax = 156, cols = 16, sMin = 1.58, sMax = 1.78, sink = 3.4 },
		{ z = -160, xMin = -146, xMax = 146, cols = 15, sMin = 1.70, sMax = 1.90, sink = 3.8 },
	}
	for rIdx, rowSpec in northSlopeRows do
		local rowOffset = if rIdx % 2 == 0 then 5.0 else -5.0
		for col = 0, rowSpec.cols - 1 do
			local frac = if rowSpec.cols > 1 then col / (rowSpec.cols - 1) else 0.5
			local xPos = rowSpec.xMin
				+ frac * (rowSpec.xMax - rowSpec.xMin)
				+ rowOffset
				+ rng:NextNumber(-2.2, 2.2)
			local zPos = rowSpec.z + rng:NextNumber(-2.2, 2.2)
			local scale = rng:NextNumber(rowSpec.sMin, rowSpec.sMax)
			placeBackdropTree(
				forestLOD,
				`NorthSlopeTree_{rIdx}_{col}`,
				xPos,
				zPos,
				scale,
				rowSpec.sink,
				true,
				false,
				1.0,
				false
			)
		end
	end

	-- 6. West & East outer flank ridge conifers (2 staggered rows per side, Z in [-58, +58])
	local outerRidgeRows = {
		{
			absX = 138,
			zMin = -56,
			zMax = 56,
			count = 8,
			sMin = 1.32,
			sMax = 1.55,
			sink = 3.0,
			jitter = 2.0,
		},
		{
			absX = 156,
			zMin = -48,
			zMax = 48,
			count = 6,
			sMin = 1.50,
			sMax = 1.78,
			sink = 3.6,
			jitter = 2.2,
		},
	}
	for _, side in { -1, 1 } do
		local sideTag = if side < 0 then "West" else "East"
		for rIdx, rowSpec in outerRidgeRows do
			for col = 0, rowSpec.count - 1 do
				local frac = if rowSpec.count > 1 then col / (rowSpec.count - 1) else 0.5
				local xPos = side * (rowSpec.absX + rng:NextNumber(-rowSpec.jitter, rowSpec.jitter))
				local zPos = math.clamp(
					rowSpec.zMin
						+ frac * (rowSpec.zMax - rowSpec.zMin)
						+ rng:NextNumber(-rowSpec.jitter, rowSpec.jitter),
					-58.0,
					58.0
				)
				local scale = rng:NextNumber(rowSpec.sMin, rowSpec.sMax)
				placeBackdropTree(
					forestLOD,
					`{sideTag}OuterRidgeTree_{rIdx}_{col}`,
					xPos,
					zPos,
					scale,
					rowSpec.sink,
					true,
					false,
					1.0,
					false
				)
			end
		end
	end

	-- 7. Preserved far-SW & far-SE flank trees south of river (exact original positions & params)
	local preservedSouthFlankSpecs = {
		{ idx = 9, x = -114, z = 92, inner = true, s = 1.12 },
		{ idx = 10, x = -142, z = 90, inner = false, s = 1.36 },
		{ idx = 19, x = 114, z = 94, inner = true, s = 1.10 },
		{ idx = 20, x = 140, z = 92, inner = false, s = 1.35 },
	}
	for _, f in preservedSouthFlankSpecs do
		local flankSlopeY = if f.x < 0
			then math.max(0.0, (-118 - f.x) / 120 * 80 - 2)
			else math.max(0.0, (f.x - 118) / 122 * 84 - 2)
		if f.z < -26 then
			flankSlopeY = math.max(flankSlopeY, 6.0)
		elseif f.z < 19 then
			flankSlopeY = math.max(flankSlopeY, if f.x < 0 then 4.0 else 5.0)
		elseif f.z < 56 then
			flankSlopeY = math.max(flankSlopeY, if f.x < 0 then 1.5 else 2.6)
		end
		VillageFoliageBuilder.BuildRealisticBackgroundTree(
			if f.inner then nearTreeline else forestLOD,
			`FlankTree_{f.idx}`,
			Vector3.new(
				f.x,
				if f.inner then flankSlopeY else math.max(-1.0, flankSlopeY - 2.5),
				f.z
			),
			{
				scale = f.s,
				seed = 1500 + f.idx * 31,
				castShadow = f.inner,
				isDistant = not f.inner,
				sinkDepth = if f.inner then 2.2 else 4.5,
				variantIndex = f.idx,
				fallbackStyle = "cedar",
			}
		)
	end
end

function VillageTerrainAndRoadsBuilder.Build(parent: Instance): Model
	local terrain = Instance.new("Model")
	terrain.Name = "VillageTerrainAndRoads"
	terrain.Parent = parent

	-- 1. Base valley decks split around the carved river channel (North Z <= +60, South Z >= +92)
	GrayboxPrimitives.MakePart({
		name = "ValleyFloor_North",
		position = v(0, -2.75, -90),
		size = Vector3.new(480, 5.5, 300),
		color = C.GRASS_PRIMARY,
		material = Enum.Material.Grass,
		parent = terrain,
	})
	GrayboxPrimitives.MakePart({
		name = "ValleyFloor_South",
		position = v(0, -2.75, 116),
		size = Vector3.new(480, 5.5, 48),
		color = C.GRASS_PRIMARY,
		material = Enum.Material.Grass,
		parent = terrain,
	})

	-- 2. Elevation tiers
	-- Hero Farmhouse West terrace (Y = 1.6)
	makeTerrace(terrain, "Terrace_HeroWest", -115, -20, 8, 44, 1.6, -0.5, C.GRASS_PRIMARY)
	buildGrassRamp(
		terrain,
		"Ramp_HeroWest_South",
		Vector3.new(-68, 0.0, 56),
		Vector3.new(-68, 1.6, 44),
		90,
		C.GRASS_PRIMARY
	)
	buildGrassRamp(
		terrain,
		"Ramp_HeroWest_East",
		Vector3.new(-15, 0.0, 32),
		Vector3.new(-20, 1.6, 32),
		24,
		C.GRASS_PRIMARY
	)
	buildIshigakiWall(
		terrain,
		"Wall_HeroGarden",
		Vector3.new(-58, 0.0, 44.5),
		Vector3.new(-22, 0.0, 44.5),
		1.75,
		1.4
	)

	-- Scrap Shed & Noticeboard terrace (Y = 2.6, kept clear of HeroApproachApron at Z >= 16.5)
	makeTerrace(terrain, "Terrace_ScrapShed", -30, -10, -8, 15.6, 2.6, -0.5, C.GRASS_ALT)
	buildGrassRamp(
		terrain,
		"Ramp_HeroToShed",
		Vector3.new(-17.5, 1.6, 16.8),
		Vector3.new(-17.5, 2.6, 15.6),
		9,
		C.GRASS_PRIMARY
	)
	buildGrassRamp(
		terrain,
		"Ramp_ScrapShed_East",
		Vector3.new(-6, 1.6, 4),
		Vector3.new(-10, 2.6, 4),
		22,
		C.GRASS_ALT
	)
	buildGrassRamp(
		terrain,
		"Ramp_ScrapShed_West",
		Vector3.new(-34, 1.6, 4),
		Vector3.new(-30, 2.6, 4),
		22,
		C.GRASS_ALT
	)

	-- Roadside Shrine / Blossom pad (Y = 3.0) bridging central road to East terrace
	makeTerrace(terrain, "Terrace_ShrinePad", -1, 16.5, 8, 24, 3.0, -0.5, C.GRASS_ALT)
	buildGrassRamp(
		terrain,
		"Ramp_ShrinePad_South",
		Vector3.new(6, 2.8, 28),
		Vector3.new(6, 3.0, 24),
		14,
		C.GRASS_ALT
	)

	-- Mid-Right Grass Terrace (Y = 2.8) + dry-stone ishigaki wall (split around Stair_MeadowToMidRight at X=57.5..66.5) + irrigation ditch
	makeTerrace(terrain, "Terrace_MidRight", 0, 115, 19, 56, 2.8, -0.5, C.GRASS_BRIGHT)
	buildIshigakiWall(
		terrain,
		"Wall_MidRightTerrace_L",
		Vector3.new(8, 0.0, 56.2),
		Vector3.new(57.5, 0.0, 56.2),
		2.9,
		1.6
	)
	buildIshigakiWall(
		terrain,
		"Wall_MidRightTerrace_R",
		Vector3.new(66.5, 0.0, 56.2),
		Vector3.new(98, 0.0, 56.2),
		2.9,
		1.6
	)
	-- Sloped grass embankment meeting the curving road along West side of Mid-Right terrace
	buildGrassRamp(
		terrain,
		"Embankment_MidRight_W",
		Vector3.new(-10, 0.0, 40),
		Vector3.new(0, 2.8, 40),
		32,
		C.GRASS_BRIGHT
	)
	-- Stone-lined irrigation ditch running along bottom of Mid-Right retaining wall
	GrayboxPrimitives.MakePart({
		name = "IrrigationDitchBed",
		position = v(53, 0.06, 58.2),
		size = Vector3.new(90, 0.14, 2.2),
		color = C.STONE_DARK,
		material = Enum.Material.Cobblestone,
		canCollide = false,
		parent = terrain,
	})
	GrayboxPrimitives.MakePart({
		name = "IrrigationWater",
		position = v(53, 0.16, 58.2),
		size = Vector3.new(88, 0.1, 1.5),
		color = C.WATER_DITCH,
		material = Enum.Material.Glass,
		transparency = 0.25,
		canCollide = false,
		castShadow = false,
		parent = terrain,
	})
	for m = 1, 2 do
		GrayboxPrimitives.MakePart({
			name = `IrrigationMoss_{m}`,
			position = v(if m == 1 then 34 else 72, 0.21, 58.2),
			size = Vector3.new(7.5, 0.04, 0.9),
			color = C.MOSS_DARK,
			material = Enum.Material.LeafyGrass,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = terrain,
		})
	end

	-- Grassy berm shelf for Conical Straw Sheaf (Y = 3.8)
	makeTerrace(terrain, "Terrace_StrawBerm", 14, 34, 19, 26, 3.8, 2.6, C.GRASS_BRIGHT)
	buildGrassRamp(
		terrain,
		"Ramp_StrawBerm_S",
		Vector3.new(24, 2.8, 30),
		Vector3.new(24, 3.8, 26),
		20,
		C.GRASS_BRIGHT
	)

	-- West-Mid terrace (Y = 4.2, kept strictly north of Z = -8 clear of ScrapShed) + far-west strip
	makeTerrace(terrain, "Terrace_WestMid", -115, -12, -26, -8, 4.2, -0.5, C.GRASS_PRIMARY)
	makeTerrace(terrain, "Terrace_WestMid_Far", -115, -30, -8, 8, 4.2, -0.5, C.GRASS_PRIMARY)
	buildGrassRamp(
		terrain,
		"Ramp_ShedToWestMid",
		Vector3.new(-20, 2.6, -6),
		Vector3.new(-20, 4.2, -16),
		14,
		C.GRASS_ALT
	)
	buildGrassRamp(
		terrain,
		"Ramp_WestMid_East",
		Vector3.new(-5, 2.6, -17),
		Vector3.new(-12, 4.2, -17),
		18,
		C.GRASS_PRIMARY
	)

	-- East Upper House Terrace (Y = 5.2) + continuous dry-stone garden wall with 9-stud stair gap at X=51..60
	makeTerrace(terrain, "Terrace_EastUpper", 16, 120, -36, 19, 5.2, -0.5, C.GRASS_ALT)
	buildGrassRamp(
		terrain,
		"Ramp_EastUpper_West",
		Vector3.new(8, 3.0, -10),
		Vector3.new(16, 5.2, -10),
		36,
		C.GRASS_ALT
	)
	buildIshigakiWall(
		terrain,
		"Wall_EastUpper_L",
		Vector3.new(16, 2.8, 19.2),
		Vector3.new(51, 2.8, 19.2),
		2.65,
		1.5
	)
	buildIshigakiWall(
		terrain,
		"Wall_EastUpper_R",
		Vector3.new(60, 2.8, 19.2),
		Vector3.new(104, 2.8, 19.2),
		2.65,
		1.5
	)

	-- Upper Hamlet Terrace (Y = 6.2) + smooth transition ramps
	makeTerrace(terrain, "Terrace_UpperHamlet", -115, 115, -62, -26, 6.2, -0.5, C.GRASS_PRIMARY)
	buildGrassRamp(
		terrain,
		"Ramp_WestToUpper",
		Vector3.new(-52, 4.2, -18),
		Vector3.new(-52, 6.2, -26),
		24,
		C.GRASS_PRIMARY
	)
	buildGrassRamp(
		terrain,
		"Ramp_EastToUpper",
		Vector3.new(44, 5.2, -18),
		Vector3.new(44, 6.2, -26),
		22,
		C.GRASS_ALT
	)

	-- North Curfew Gate Pad (Y = 7.5)
	makeTerrace(terrain, "Terrace_NorthGate", -50, 50, -84, -60, 7.5, -0.5, C.GRASS_ALT)
	buildGrassRamp(
		terrain,
		"Ramp_UpperToNorthGate",
		Vector3.new(4, 6.2, -52),
		Vector3.new(4, 7.5, -60),
		22,
		C.GRASS_ALT
	)

	-- 3. Wide stone stairways (zero snagging; top step lands flush at each upper terrace edge)
	buildStoneStairway(
		terrain,
		"Stair_MeadowToMidRight",
		Vector3.new(62, 0.0, 63.8),
		Vector3.new(62, 2.8, 56.0),
		7.0
	)
	buildStoneStairway(
		terrain,
		"Stair_ShrineToEastMain",
		Vector3.new(9.0, 3.0, 12),
		Vector3.new(16.0, 5.2, 12),
		7.0
	)
	buildStoneStairway(
		terrain,
		"Stair_MidRightToEastWall",
		Vector3.new(55.5, 2.8, 26.5),
		Vector3.new(55.5, 5.2, 19.0),
		7.0
	)

	-- 4. Sweeping curving macadam road, Hero apron & Upper courtyard
	buildCurvingRoad(terrain)

	-- 5. Foreground drainage culvert & roadside wildflowers
	buildCulvertAndWildflowers(terrain)

	-- 6. Dense cedar trunk curtain & towering forested mountainside
	buildMountainBackdrop(terrain)

	return terrain
end

return table.freeze(VillageTerrainAndRoadsBuilder)
