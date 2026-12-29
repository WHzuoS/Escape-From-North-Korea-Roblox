--!strict

local Workspace = game:GetService("Workspace")

local VillageFoliageBuilder = require(script.Parent:WaitForChild("VillageFoliageBuilder"))
local VillagePalette = require(script.Parent:WaitForChild("VillagePalette"))
local VillageRiverBuilder = require(script.Parent:WaitForChild("VillageRiverBuilder"))

local C = VillagePalette.Colors
local O = VillagePalette.O

local VillageGrassBuilder = {}

type AABB2D = { minX: number, maxX: number, minZ: number, maxZ: number }
type OBB2D = { cx: number, cz: number, halfW: number, halfL: number, yawDeg: number }
type Segment2D = {
	ax: number,
	az: number,
	bx: number,
	bz: number,
	halfW: number,
	isBridge: boolean?,
}
type Circle2D = { x: number, z: number, r: number }

type GroundSample = {
	y: number,
	normal: Vector3,
	color: Color3,
	onSlope: boolean,
}

-- Hybrid smooth Terrain grass (Decoration = true) + lightweight 3-blade WedgePart edge tufts.
local VOXEL_SIZE = 4
local SURFACE_SINK = 0.14
local TERRAIN_CENTER_CLEARANCE = 2.8
local TERRAIN_CORNER_CLEARANCE = 0.8
local MAX_TOTAL_PATCHES = 320
local MIN_EDGE_CLEARANCE = 0.55
local MIN_TUFT_W = 0.55
local BASE_TUFT_RADIUS = 0.95
local EDGE_FIT_RATIO = 0.96

-- Tight structural footprints so grass hugs naturally right up to walls, roads, and stairs without clipping through them.
local EXCLUDED_AABBS: { AABB2D } = {
	-- HeroFarmhouse plinth (entry stoop & ramp listed separately so front lawn stays lush)
	{ minX = -52.8, maxX = -27.2, minZ = 12.2, maxZ = 31.8 },
	{ minX = -27.5, maxX = -21.0, minZ = 14.6, maxZ = 22.2 },
	-- UpperCourtyardPlaza
	{ minX = -12.0, maxX = 16.0, minZ = -50.0, maxZ = -26.0 },
	-- Three stone stairways (aligned flush with terrace edges)
	{ minX = 57.5, maxX = 66.5, minZ = 55.6, maxZ = 64.2 }, -- Stair_MeadowToMidRight
	{ minX = 8.6, maxX = 16.4, minZ = 7.5, maxZ = 16.5 }, -- Stair_ShrineToEastMain
	{ minX = 51.0, maxX = 60.0, minZ = 18.6, maxZ = 26.9 }, -- Stair_MidRightToEastWall
	-- Footbridge, irrigation ditch, spillway, dock
	{ minX = 58.6, maxX = 65.4, minZ = 63.4, maxZ = 91.2 }, -- VillageEastFootbridge
	{ minX = 6.5, maxX = 98.2, minZ = 56.8, maxZ = 59.8 }, -- IrrigationDitchBed
	{ minX = 23.6, maxX = 28.4, minZ = 58.6, maxZ = 69.5 }, -- IrrigationSpillway
	{ minX = -18.6, maxX = -9.4, minZ = 61.6, maxZ = 73.2 }, -- VillageRiverDock
	-- Landmarks & props
	{ minX = -21.2, maxX = -10.8, minZ = -6.2, maxZ = 6.2 }, -- VillageScrapShed
	{ minX = 1.6, maxX = 8.4, minZ = 10.8, maxZ = 22.6 }, -- Shrine & SupplyCart
	{ minX = -24.0, maxX = -13.0, minZ = 14.0, maxZ = 16.0 }, -- VillageNoticeboard
	{ minX = -10.2, maxX = -3.8, minZ = -43.2, maxZ = -36.8 }, -- VillageWell
	{ minX = 9.8, maxX = 15.6, minZ = -45.0, maxZ = -36.2 }, -- LoudspeakerPole + Rack + AntennaCrate
	{ minX = -3.0, maxX = 11.0, minZ = -70.0, maxZ = -66.0 }, -- CurfewBarrier_North
	{ minX = -1.6, maxX = 2.6, minZ = 35.8, maxZ = 44.2 }, -- Culvert
	-- Stone retaining walls (narrow strip so grass hugs right up against both sides)
	{ minX = -58.2, maxX = -21.8, minZ = 43.6, maxZ = 45.4 }, -- Wall_HeroGarden
	{ minX = 7.8, maxX = 57.6, minZ = 55.2, maxZ = 57.2 }, -- Wall_MidRightTerrace_L
	{ minX = 66.4, maxX = 98.2, minZ = 55.2, maxZ = 57.2 }, -- Wall_MidRightTerrace_R
	{ minX = 15.8, maxX = 51.2, minZ = 18.2, maxZ = 20.2 }, -- Wall_EastUpper_L
	{ minX = 59.8, maxX = 104.2, minZ = 18.2, maxZ = 20.2 }, -- Wall_EastUpper_R
}

local RETAINING_WALLS: { AABB2D } = {
	{ minX = -58.2, maxX = -21.8, minZ = 43.6, maxZ = 45.4 }, -- Wall_HeroGarden
	{ minX = 7.8, maxX = 57.6, minZ = 55.2, maxZ = 57.2 }, -- Wall_MidRightTerrace_L
	{ minX = 66.4, maxX = 98.2, minZ = 55.2, maxZ = 57.2 }, -- Wall_MidRightTerrace_R
	{ minX = 15.8, maxX = 51.2, minZ = 18.2, maxZ = 20.2 }, -- Wall_EastUpper_L
	{ minX = 59.8, maxX = 104.2, minZ = 18.2, maxZ = 20.2 }, -- Wall_EastUpper_R
}

local STAIRWAYS: { AABB2D } = {
	{ minX = 57.5, maxX = 66.5, minZ = 55.6, maxZ = 64.2 }, -- Stair_MeadowToMidRight
	{ minX = 8.6, maxX = 16.4, minZ = 7.5, maxZ = 16.5 }, -- Stair_ShrineToEastMain
	{ minX = 51.0, maxX = 60.0, minZ = 18.6, maxZ = 26.9 }, -- Stair_MidRightToEastWall
}

local HERO_FARMHOUSE_AABB: AABB2D = { minX = -52.8, maxX = -27.2, minZ = 12.2, maxZ = 31.8 }

local EXCLUDED_OBBS: { OBB2D } = {
	-- Neighboring farmhouses (plinths, porches, clutter)
	{ cx = -78, cz = 24, halfW = 11.0, halfL = 8.4, yawDeg = 8 }, -- WestEdgeFarmhouse
	{ cx = -44, cz = -14, halfW = 11.0, halfL = 8.4, yawDeg = -6 }, -- WestMidFarmhouse
	{ cx = -78, cz = -16, halfW = 10.5, halfL = 8.0, yawDeg = 10 }, -- WestFarFarmhouse
	{ cx = -26, cz = -35.8, halfW = 11.0, halfL = 10.6, yawDeg = 4 }, -- NorthWestFarmhouse
	{ cx = 44, cz = 4.3, halfW = 13.0, halfL = 10.8, yawDeg = 0 }, -- EastMainFarmhouse
	{ cx = 78, cz = 4, halfW = 11.4, halfL = 8.4, yawDeg = -4 }, -- EastNeighborFarmhouse
	{ cx = 62, cz = -26, halfW = 11.4, halfL = 8.4, yawDeg = -8 }, -- EastUpperFarmhouse
	{ cx = 28, cz = -31.8, halfW = 11.0, halfL = 10.6, yawDeg = -5 }, -- NorthEastFarmhouse
	-- SW Curfew barrier
	{ cx = -57.5, cz = 91.8, halfW = 7.4, halfL = 2.6, yawDeg = -153.4 }, -- CurfewBarrier_SW
}

local EXCLUDED_SEGMENTS: { Segment2D } = {
	-- HeroApproachApron
	{ ax = -23.0, az = 19.0, bx = -11.8, bz = 20.2, halfW = 2.7 },
	-- VillageRiverBridge
	{ ax = -53.5, az = 84.5, bx = -43.5, bz = 64.5, halfW = 6.2, isBridge = true },
	-- CurvingMacadamRoad southApproach
	{ ax = -60.0, az = 96.5, bx = -53.5, bz = 84.5, halfW = 6.4 },
	-- CurvingMacadamRoad northWaypoints (road half-width + curb)
	{ ax = -43.5, az = 64.5, bx = -42.0, bz = 62.5, halfW = 6.2 },
	{ ax = -42.0, az = 62.5, bx = -28.0, bz = 48.0, halfW = 6.1 },
	{ ax = -28.0, az = 48.0, bx = -14.0, bz = 34.0, halfW = 5.9 },
	{ ax = -14.0, az = 34.0, bx = -6.0, bz = 20.0, halfW = 5.6 },
	{ ax = -6.0, az = 20.0, bx = -2.0, bz = 6.0, halfW = 5.4 },
	{ ax = -2.0, az = 6.0, bx = 1.0, bz = -10.0, halfW = 5.2 },
	{ ax = 1.0, az = -10.0, bx = 3.0, bz = -28.0, halfW = 5.1 },
	{ ax = 3.0, az = -28.0, bx = 4.0, bz = -52.0, halfW = 5.1 },
	{ ax = 4.0, az = -52.0, bx = 4.0, bz = -70.0, halfW = 5.1 },
}

local EXCLUDED_CIRCLES: { Circle2D } = {
	{ x = 24.0, z = 21.0, r = 2.4 }, -- StrawSheaf
	{ x = 43.0, z = 25.0, r = 1.5 }, -- Postbox
}

local function distPointToSegment2D(
	px: number,
	pz: number,
	ax: number,
	az: number,
	bx: number,
	bz: number
): number
	local abx = bx - ax
	local abz = bz - az
	local lenSq = abx * abx + abz * abz
	if lenSq <= 1e-6 then
		local dx = px - ax
		local dz = pz - az
		return math.sqrt(dx * dx + dz * dz)
	end
	local t = math.clamp(((px - ax) * abx + (pz - az) * abz) / lenSq, 0, 1)
	local cx = ax + t * abx
	local cz = az + t * abz
	local dx = px - cx
	local dz = pz - cz
	return math.sqrt(dx * dx + dz * dz)
end

-- Exact 2D signed distance to an AABB (positive outside, negative inside).
local function signedDistAABB2D(px: number, pz: number, box: AABB2D): number
	local cx = (box.minX + box.maxX) * 0.5
	local cz = (box.minZ + box.maxZ) * 0.5
	local halfX = (box.maxX - box.minX) * 0.5
	local halfZ = (box.maxZ - box.minZ) * 0.5
	local dx = math.abs(px - cx) - halfX
	local dz = math.abs(pz - cz) - halfZ
	local outX = math.max(dx, 0)
	local outZ = math.max(dz, 0)
	local outside = math.sqrt(outX * outX + outZ * outZ)
	local inside = math.min(math.max(dx, dz), 0)
	return outside + inside
end

-- Exact 2D signed distance to an oriented box (positive outside, negative inside).
local function signedDistOBB2D(px: number, pz: number, obb: OBB2D): number
	local rad = math.rad(obb.yawDeg)
	local cosY = math.cos(rad)
	local sinY = math.sin(rad)
	local rx = px - obb.cx
	local rz = pz - obb.cz
	local localX = rx * cosY - rz * sinY
	local localZ = rx * sinY + rz * cosY
	local dx = math.abs(localX) - obb.halfW
	local dz = math.abs(localZ) - obb.halfL
	local outX = math.max(dx, 0)
	local outZ = math.max(dz, 0)
	local outside = math.sqrt(outX * outX + outZ * outZ)
	local inside = math.min(math.max(dx, dz), 0)
	return outside + inside
end

local function signedDistSegment2D(px: number, pz: number, seg: Segment2D): number
	return distPointToSegment2D(px, pz, seg.ax, seg.az, seg.bx, seg.bz) - seg.halfW
end

local function signedDistCircle2D(px: number, pz: number, circ: Circle2D): number
	local dx = px - circ.x
	local dz = pz - circ.z
	return math.sqrt(dx * dx + dz * dz) - circ.r
end

local function signedDistRiver(px: number, pz: number): number
	local riverCenterZ = VillageRiverBuilder.GetCenterZ(px)
	local riverHalfW = VillageRiverBuilder.GetWaterHalfWidth(px)
	local bankLipOffset = riverHalfW - 1.4 + 5.6
	return math.abs(pz - riverCenterZ) - bankLipOffset
end

local function minRoadDistance(x: number, z: number): number
	local best = 999
	for _, seg in EXCLUDED_SEGMENTS do
		local d = signedDistSegment2D(x, z, seg)
		if d < best then
			best = d
		end
	end
	return best
end

-- Exact minimum signed distance from (x, z) to any excluded structure, road, wall, or river bank lip.
local function clearanceToExclusion(x: number, z: number): number
	local best = signedDistRiver(x, z)
	for _, box in EXCLUDED_AABBS do
		local d = signedDistAABB2D(x, z, box)
		if d < best then
			best = d
		end
	end
	for _, obb in EXCLUDED_OBBS do
		local d = signedDistOBB2D(x, z, obb)
		if d < best then
			best = d
		end
	end
	for _, seg in EXCLUDED_SEGMENTS do
		local d = signedDistSegment2D(x, z, seg)
		if d < best then
			best = d
		end
	end
	for _, circ in EXCLUDED_CIRCLES do
		local d = signedDistCircle2D(x, z, circ)
		if d < best then
			best = d
		end
	end
	return best
end

-- Exact analytic terrain surface sampler matching every terrace and grass ramp in VillageTerrainAndRoadsBuilder.
-- Returns highest green surface (y, surfaceNormal, terraceBaseColor, onSlope) at local (x, z).
local function sampleGreenTerrain(x: number, z: number): GroundSample
	local bestY = 0.0
	local bestNormal = Vector3.yAxis
	local bestColor = if z >= 56 and x >= -20 and x <= 105 then C.GRASS_BRIGHT else C.GRASS_PRIMARY
	local bestOnSlope = false

	local function testBox(
		minX: number,
		maxX: number,
		minZ: number,
		maxZ: number,
		topY: number,
		col: Color3
	)
		if x >= minX and x <= maxX and z >= minZ and z <= maxZ and topY >= bestY then
			bestY = topY
			bestNormal = Vector3.yAxis
			bestColor = col
			bestOnSlope = false
		end
	end

	-- Axis-aligned ramp along Z: rises from lowZ (lowY) to highZ (highY)
	local function testRampZ(
		minX: number,
		maxX: number,
		lowZ: number,
		highZ: number,
		lowY: number,
		highY: number,
		col: Color3
	)
		local zMin = math.min(lowZ, highZ)
		local zMax = math.max(lowZ, highZ)
		if x >= minX and x <= maxX and z >= zMin and z <= zMax then
			local t = math.clamp((z - lowZ) / (highZ - lowZ), 0, 1)
			local y = lowY + (highY - lowY) * t
			if y > bestY + 0.01 then
				local dz = highZ - lowZ
				local dy = highY - lowY
				local n = Vector3.new(0, math.abs(dz), -dy * math.sign(dz)).Unit
				bestY = y
				bestNormal = n
				bestColor = col
				bestOnSlope = true
			end
		end
	end

	-- Axis-aligned ramp along X: rises from lowX (lowY) to highX (highY)
	local function testRampX(
		lowX: number,
		highX: number,
		minZ: number,
		maxZ: number,
		lowY: number,
		highY: number,
		col: Color3
	)
		local xMin = math.min(lowX, highX)
		local xMax = math.max(lowX, highX)
		if x >= xMin and x <= xMax and z >= minZ and z <= maxZ then
			local t = math.clamp((x - lowX) / (highX - lowX), 0, 1)
			local y = lowY + (highY - lowY) * t
			if y > bestY + 0.01 then
				local dx = highX - lowX
				local dy = highY - lowY
				local n = Vector3.new(-dy * math.sign(dx), math.abs(dx), 0).Unit
				bestY = y
				bestNormal = n
				bestColor = col
				bestOnSlope = true
			end
		end
	end

	-- Flat terraces
	testBox(-115, -20, 8, 44, 1.6, C.GRASS_PRIMARY) -- Terrace_HeroWest
	testBox(-30, -10, -8, 15.6, 2.6, C.GRASS_ALT) -- Terrace_ScrapShed
	testBox(-1, 16.5, 8, 24, 3.0, C.GRASS_ALT) -- Terrace_ShrinePad
	testBox(0, 115, 19, 56, 2.8, C.GRASS_BRIGHT) -- Terrace_MidRight
	testBox(14, 34, 19, 26, 3.8, C.GRASS_BRIGHT) -- Terrace_StrawBerm
	testBox(-115, -12, -26, -8, 4.2, C.GRASS_PRIMARY) -- Terrace_WestMid
	testBox(-115, -30, -8, 8, 4.2, C.GRASS_PRIMARY) -- Terrace_WestMid_Far
	testBox(16, 120, -36, 19, 5.2, C.GRASS_ALT) -- Terrace_EastUpper
	testBox(-115, 115, -62, -26, 6.2, C.GRASS_PRIMARY) -- Terrace_UpperHamlet
	testBox(-50, 50, -84, -60, 7.5, C.GRASS_ALT) -- Terrace_NorthGate

	-- Sloped grass ramps & embankments
	testRampZ(-113, -23, 56, 44, 0.0, 1.6, C.GRASS_PRIMARY) -- Ramp_HeroWest_South
	testRampX(-15, -20, 20, 44, 0.0, 1.6, C.GRASS_PRIMARY) -- Ramp_HeroWest_East
	testRampZ(-22, -13, 16.8, 15.6, 1.6, 2.6, C.GRASS_PRIMARY) -- Ramp_HeroToShed
	testRampX(-6, -10, -7, 15, 1.6, 2.6, C.GRASS_ALT) -- Ramp_ScrapShed_East
	testRampX(-34, -30, -7, 15, 1.6, 2.6, C.GRASS_ALT) -- Ramp_ScrapShed_West
	testRampZ(-1, 13, 28, 24, 2.8, 3.0, C.GRASS_ALT) -- Ramp_ShrinePad_South
	testRampX(-10, 0, 24, 56, 0.0, 2.8, C.GRASS_BRIGHT) -- Embankment_MidRight_W
	testRampZ(14, 34, 30, 26, 2.8, 3.8, C.GRASS_BRIGHT) -- Ramp_StrawBerm_S
	testRampZ(-27, -13, -6, -16, 2.6, 4.2, C.GRASS_ALT) -- Ramp_ShedToWestMid
	testRampX(-5, -12, -26, -8, 2.6, 4.2, C.GRASS_PRIMARY) -- Ramp_WestMid_East
	testRampX(8, 16, -28, 8, 3.0, 5.2, C.GRASS_ALT) -- Ramp_EastUpper_West
	testRampZ(-64, -40, -18, -26, 4.2, 6.2, C.GRASS_PRIMARY) -- Ramp_WestToUpper
	testRampZ(33, 55, -18, -26, 5.2, 6.2, C.GRASS_ALT) -- Ramp_EastToUpper
	testRampZ(-7, 15, -52, -60, 6.2, 7.5, C.GRASS_ALT) -- Ramp_UpperToNorthGate

	return {
		y = bestY,
		normal = bestNormal,
		color = bestColor,
		onSlope = bestOnSlope,
	}
end

local function pickOrganicColor(baseColor: Color3, x: number, z: number, rng: Random): Color3
	-- Low-frequency organic meadow drift so tone varies gently like real sunlit/shaded turf
	local drift = math.noise(x * 0.038 + 11.3, z * 0.038 - 7.1)
	local blendTarget: Color3
	if drift > 0.22 then
		blendTarget = C.GRASS_BRIGHT
	elseif drift < -0.22 then
		blendTarget = C.WEED_OLIVE
	elseif rng:NextNumber() < 0.35 then
		blendTarget = C.GRASS_ALT
	else
		blendTarget = baseColor
	end
	return baseColor:Lerp(blendTarget, rng:NextNumber(0.25, 0.65))
end

local function isPerimeterCoord(x: number, z: number): boolean
	return math.abs(x) > 78 or z < -50 or z > 88
end

local function obbLocalToWorld(obb: OBB2D, lx: number, lz: number): (number, number)
	local rad = math.rad(obb.yawDeg)
	local cosY = math.cos(rad)
	local sinY = math.sin(rad)
	local wx = obb.cx + lx * cosY + lz * sinY
	local wz = obb.cz - lx * sinY + lz * cosY
	return wx, wz
end

local function computeTerrainOccupancy(desiredY: number, vy0: number): (Enum.Material, number)
	if desiredY >= vy0 + VOXEL_SIZE then
		return Enum.Material.Grass, 1
	elseif desiredY <= vy0 then
		return Enum.Material.Air, 0
	end
	local d = desiredY - vy0
	local occ = if d <= 2 then d / (d + 2) else 2 / (6 - d)
	return Enum.Material.Grass, math.clamp(occ, 0.04, 0.99)
end

local function writeTerrainGrassMeadow(): number
	pcall(function()
		Workspace.Terrain:SetMaterialColor(Enum.Material.Grass, C.GRASS_PRIMARY)
	end)

	local minWorld = Vector3.new(O.X - 112, O.Y - 8, O.Z - 80)
	local maxWorld = Vector3.new(O.X + 112, O.Y + 12, O.Z + 108)
	local region = Region3.new(minWorld, maxWorld):ExpandToGrid(VOXEL_SIZE)

	local minCorner = region.CFrame.Position - region.Size * 0.5
	local sizeX = math.round(region.Size.X / VOXEL_SIZE)
	local sizeY = math.round(region.Size.Y / VOXEL_SIZE)
	local sizeZ = math.round(region.Size.Z / VOXEL_SIZE)

	local materials = table.create(sizeX)
	local occupancies = table.create(sizeX)
	local writtenVoxels = 0

	for ix = 1, sizeX do
		local matY = table.create(sizeY)
		local occY = table.create(sizeY)
		materials[ix] = matY
		occupancies[ix] = occY
		for iy = 1, sizeY do
			local matZ = table.create(sizeZ, Enum.Material.Air)
			local occZ = table.create(sizeZ, 0)
			matY[iy] = matZ
			occY[iy] = occZ
		end
	end

	for ix = 1, sizeX do
		local lx = minCorner.X + (ix - 0.5) * VOXEL_SIZE - O.X
		for iz = 1, sizeZ do
			local lz = minCorner.Z + (iz - 0.5) * VOXEL_SIZE - O.Z
			if clearanceToExclusion(lx, lz) < TERRAIN_CENTER_CLEARANCE then
				continue
			end
			if
				clearanceToExclusion(lx - 1.6, lz - 1.6) < TERRAIN_CORNER_CLEARANCE
				or clearanceToExclusion(lx + 1.6, lz - 1.6) < TERRAIN_CORNER_CLEARANCE
				or clearanceToExclusion(lx - 1.6, lz + 1.6) < TERRAIN_CORNER_CLEARANCE
				or clearanceToExclusion(lx + 1.6, lz + 1.6) < TERRAIN_CORNER_CLEARANCE
			then
				continue
			end

			local sCenter = sampleGreenTerrain(lx, lz).y
			local sNW = sampleGreenTerrain(lx - 1.8, lz - 1.8).y
			local sNE = sampleGreenTerrain(lx + 1.8, lz - 1.8).y
			local sSW = sampleGreenTerrain(lx - 1.8, lz + 1.8).y
			local sSE = sampleGreenTerrain(lx + 1.8, lz + 1.8).y
			local minY = math.min(sCenter, sNW, sNE, sSW, sSE)
			local desiredY = minY - SURFACE_SINK

			for iy = 1, sizeY do
				local vy0 = minCorner.Y + (iy - 1) * VOXEL_SIZE - O.Y
				local mat, occ = computeTerrainOccupancy(desiredY, vy0)
				if mat ~= Enum.Material.Air then
					materials[ix][iy][iz] = mat
					occupancies[ix][iy][iz] = occ
					writtenVoxels += 1
				end
			end
		end
	end

	Workspace.Terrain:WriteVoxels(region, VOXEL_SIZE, materials, occupancies)
	return writtenVoxels
end

function VillageGrassBuilder.Build(parent: Instance): Model
	local root = Instance.new("Model")
	root.Name = "VillageGrass"
	root.Parent = parent

	local innerFolder = Instance.new("Model")
	innerFolder.Name = "InnerVillageGrass"
	innerFolder.Parent = root

	local perimeterFolder = Instance.new("Model")
	perimeterFolder.Name = "PerimeterVillageGrass"
	pcall(function()
		perimeterFolder.LevelOfDetail = Enum.ModelLevelOfDetail.SLIM
	end)
	perimeterFolder.Parent = root

	-- Pass 1: Smooth Terrain grass meadow across open lawns (GPU-instanced Decoration blades).
	local terrainVoxelsWritten = writeTerrainGrassMeadow()

	-- Pass 2: Lightweight 3-blade WedgePart edge & accent tufts (<= 320 clusters total).
	local rng = Random.new(4207)
	local totalCount = 0

	local function hasClearHeightShelf(
		x: number,
		z: number,
		sample: GroundSample,
		widthScale: number
	): boolean
		if sample.onSlope then
			return true
		end
		local checkR = BASE_TUFT_RADIUS * widthScale * 0.55
		local minY = sample.y
		local maxY = sample.y
		for _, off in
			{ { checkR, checkR }, { -checkR, checkR }, { checkR, -checkR }, { -checkR, -checkR } }
		do
			local ny = sampleGreenTerrain(x + off[1], z + off[2]).y
			if ny < minY then
				minY = ny
			end
			if ny > maxY then
				maxY = ny
			end
		end
		return (maxY - minY) <= 1.25
	end

	local function computeHeightScale(x: number, z: number): number
		local heightWave = math.noise(x * 0.055 + 3.7, z * 0.055 + 9.2)
		local roadDist = minRoadDistance(x, z)
		local roadTrim = math.clamp((roadDist - 1.0) / 6.0, 0.78, 1.0)
		return math.clamp((1.02 + heightWave * 0.28) * roadTrim, 0.72, 1.35)
	end

	local function placeEdgeFitted(label: string, x: number, z: number, desiredW: number): boolean
		if totalCount >= MAX_TOTAL_PATCHES then
			return false
		end
		local clear = clearanceToExclusion(x, z)
		if clear < MIN_EDGE_CLEARANCE then
			return false
		end
		local fitW = math.min(desiredW, clear / (BASE_TUFT_RADIUS * EDGE_FIT_RATIO))
		if fitW < MIN_TUFT_W then
			return false
		end
		local sample = sampleGreenTerrain(x, z)
		if not hasClearHeightShelf(x, z, sample, fitW) then
			fitW = MIN_TUFT_W
		end

		totalCount += 1
		local targetParent = if isPerimeterCoord(x, z) then perimeterFolder else innerFolder
		local sink = if sample.onSlope then 0.20 else 0.14
		local color = pickOrganicColor(sample.color, x, z, rng)

		VillageFoliageBuilder.BuildRealisticGrassPatch(
			targetParent,
			`{label}_{totalCount}`,
			Vector3.new(x, sample.y, z),
			{
				widthScale = fitW,
				heightScale = computeHeightScale(x, z),
				sinkDepth = sink,
				slopeNormal = sample.normal,
				seed = 5000 + totalCount * 31,
				color = color,
			}
		)
		return true
	end

	-- Pass 2a: Road edges (single offset, sparse spacing).
	for _, seg in EXCLUDED_SEGMENTS do
		if seg.isBridge then
			continue
		end
		local dx = seg.bx - seg.ax
		local dz = seg.bz - seg.az
		local len = math.sqrt(dx * dx + dz * dz)
		if len > 0.1 then
			local nx = -dz / len
			local nz = dx / len
			local steps = math.max(2, math.ceil(len / 7.5))
			for i = 0, steps do
				local t = i / steps
				local cx = seg.ax + dx * t
				local cz = seg.az + dz * t
				for _, side in { -1, 1 } do
					local px = cx + nx * side * (seg.halfW + 1.6)
					local pz = cz + nz * side * (seg.halfW + 1.6)
					placeEdgeFitted("RoadEdge", px, pz, rng:NextNumber(0.85, 1.3))
				end
			end
		end
	end

	-- Pass 2b: North & South river bank tufts.
	local bankX = -106.0
	while bankX <= 106.0 and totalCount < MAX_TOTAL_PATCHES do
		local riverCenterZ = VillageRiverBuilder.GetCenterZ(bankX)
		local riverHalfW = VillageRiverBuilder.GetWaterHalfWidth(bankX)
		local northLipZ = riverCenterZ - (riverHalfW + 4.2)
		local southLipZ = riverCenterZ + (riverHalfW + 4.2)

		placeEdgeFitted(
			"NorthBankGrass",
			bankX + rng:NextNumber(-0.6, 0.6),
			northLipZ - 1.6,
			rng:NextNumber(0.9, 1.35)
		)
		placeEdgeFitted(
			"SouthBankGrass",
			bankX + rng:NextNumber(-0.6, 0.6),
			southLipZ + 1.6,
			rng:NextNumber(0.9, 1.35)
		)
		bankX += 7.5
	end

	-- Pass 2c: Retaining walls and stone stairways.
	for _, wall in RETAINING_WALLS do
		local wx = wall.minX
		while wx <= wall.maxX and totalCount < MAX_TOTAL_PATCHES do
			for _, pz in { wall.minZ - 1.4, wall.maxZ + 1.4 } do
				placeEdgeFitted("WallEdge", wx, pz, rng:NextNumber(0.8, 1.25))
			end
			wx += 6.5
		end
	end
	for _, stair in STAIRWAYS do
		local sz = stair.minZ
		while sz <= stair.maxZ and totalCount < MAX_TOTAL_PATCHES do
			for _, px in { stair.minX - 1.4, stair.maxX + 1.4 } do
				placeEdgeFitted("StairEdge", px, sz, rng:NextNumber(0.75, 1.15))
			end
			sz += 5.0
		end
	end

	-- Pass 2d: HeroFarmhouse & neighbor house plinth perimeters.
	local function hugAABB(box: AABB2D, label: string, pad: number, step: number)
		local hx = box.minX - pad
		while hx <= box.maxX + pad and totalCount < MAX_TOTAL_PATCHES do
			for _, pz in { box.minZ - pad, box.maxZ + pad } do
				placeEdgeFitted(label, hx, pz, rng:NextNumber(0.8, 1.25))
			end
			hx += step
		end
		local hz = box.minZ + step
		while hz < box.maxZ and totalCount < MAX_TOTAL_PATCHES do
			for _, px in { box.minX - pad, box.maxX + pad } do
				placeEdgeFitted(label, px, hz, rng:NextNumber(0.8, 1.25))
			end
			hz += step
		end
	end
	hugAABB(HERO_FARMHOUSE_AABB, "HeroPlinthEdge", 1.5, 7.0)

	for _, obb in EXCLUDED_OBBS do
		if obb.yawDeg < -90 then
			continue
		end
		local pad = 1.6
		local s = -(obb.halfW + pad)
		while s <= (obb.halfW + pad) and totalCount < MAX_TOTAL_PATCHES do
			for _, lz in { -(obb.halfL + pad), obb.halfL + pad } do
				local wx, wz = obbLocalToWorld(obb, s, lz)
				placeEdgeFitted("HouseEdge", wx, wz, rng:NextNumber(0.8, 1.25))
			end
			s += 7.0
		end
		local t = -obb.halfL + 7.0
		while t < obb.halfL and totalCount < MAX_TOTAL_PATCHES do
			for _, lx in { -(obb.halfW + pad), obb.halfW + pad } do
				local wx, wz = obbLocalToWorld(obb, lx, t)
				placeEdgeFitted("HouseEdge", wx, wz, rng:NextNumber(0.8, 1.25))
			end
			t += 7.0
		end
	end

	-- Pass 2e: Compact front yard tufts around HeroFarmhouse and ShrinePad.
	local frontYardSpots = {
		{ x = -22.2, z = 25.0 },
		{ x = -20.0, z = 27.5 },
		{ x = -18.2, z = 25.5 },
		{ x = -17.0, z = 29.0 },
		{ x = -21.5, z = 30.5 },
		{ x = -22.5, z = 34.0 },
		{ x = -19.0, z = 34.0 },
		{ x = -25.0, z = 34.5 },
		{ x = -29.0, z = 34.5 },
		{ x = -19.5, z = 16.4 },
		{ x = -15.5, z = 16.4 },
		{ x = 11.5, z = 19.5 },
		{ x = 11.5, z = 22.5 },
		{ x = 8.5, z = 23.5 },
	}
	for _, pt in frontYardSpots do
		placeEdgeFitted("FrontYardTuft", pt.x, pt.z, rng:NextNumber(0.85, 1.2))
	end

	root:SetAttribute("TotalGrassPatches", totalCount)
	root:SetAttribute("TerrainVoxelsWritten", terrainVoxelsWritten)
	root:SetAttribute("GrassMode", "TerrainHybrid")

	return root
end

return table.freeze(VillageGrassBuilder)
