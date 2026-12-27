--!strict

local GuardNavigation = require("../src/shared/GuardNavigation")

local MIN_X = -6.5
local MAX_X = 6.5
local MIN_Z = -83.5
local MAX_Z = -18.5
local CORRIDOR_CENTER_X = 0
local GUARD_RADIUS = 1.85
local DETOUR_MARGIN = 2.25

local function makeCrateBox(
	cx: number,
	cz: number,
	w: number,
	l: number
): GuardNavigation.ObstacleBox
	return {
		minX = cx - w * 0.5,
		maxX = cx + w * 0.5,
		minZ = cz - l * 0.5,
		maxZ = cz + l * 0.5,
	}
end

local CRATES: { GuardNavigation.ObstacleBox } = {
	makeCrateBox(-5.5, -34.5, 3.5, 4.0),
	makeCrateBox(5.5, -46.0, 3.5, 4.0),
	makeCrateBox(-5.5, -60.0, 3.5, 4.0),
	makeCrateBox(5.5, -72.0, 3.5, 4.0),
}

local function isInsideAnyCrate(x: number, z: number, radius: number): boolean
	for _, box in CRATES do
		if
			x > box.minX - radius + 0.05
			and x < box.maxX + radius - 0.05
			and z > box.minZ - radius + 0.05
			and z < box.maxZ + radius - 0.05
		then
			return true
		end
	end
	return false
end

local function simulateWalk(
	startX: number,
	startZ: number,
	goalX: number,
	goalZ: number,
	speed: number,
	dt: number,
	maxSteps: number
): (boolean, number, number)
	local x, z = startX, startZ
	for _ = 1, maxSteps do
		local distToGoal = math.sqrt((goalX - x) ^ 2 + (goalZ - z) ^ 2)
		if distToGoal <= 0.75 then
			return true, x, z
		end

		local sx, sz = GuardNavigation.ComputeSteeredTarget(
			x,
			z,
			goalX,
			goalZ,
			CORRIDOR_CENTER_X,
			MIN_X,
			MAX_X,
			MIN_Z,
			MAX_Z,
			CRATES,
			GUARD_RADIUS,
			DETOUR_MARGIN
		)

		local dx = sx - x
		local dz = sz - z
		local d = math.sqrt(dx * dx + dz * dz)
		if d > 1e-4 then
			local step = math.min(d, speed * dt)
			x += (dx / d) * step
			z += (dz / d) * step
		end

		x, z = GuardNavigation.ResolveObstacleCollisions(
			x,
			z,
			MIN_X,
			MAX_X,
			MIN_Z,
			MAX_Z,
			CRATES,
			GUARD_RADIUS
		)

		assert(not isInsideAnyCrate(x, z, GUARD_RADIUS), `Guard intersected crate at ({x}, {z})`)
	end
	return false, x, z
end

return {
	["module is frozen"] = function()
		assert(table.isfrozen(GuardNavigation), "GuardNavigation must be frozen")
	end,

	["chase routes cleanly around CoverCrate_1 without intersecting"] = function()
		local reached, fx, fz = simulateWalk(0, -27, -5.5, -39, 17, 0.05, 160)
		assert(reached, `Expected guard to reach player behind CoverCrate_1, ended at ({fx}, {fz})`)
	end,

	["return routes cleanly around CoverCrate_1 back to patrol waypoint"] = function()
		local reached, fx, fz = simulateWalk(-5.5, -39, 0, -27, 11.5, 0.05, 180)
		assert(
			reached,
			`Expected guard to return cleanly around CoverCrate_1, ended at ({fx}, {fz})`
		)
	end,

	["ResolveObstacleCollisions pushes toward open corridor lane away from wall"] = function()
		-- Near CoverCrate_1 (-7.25..-3.75, -36.5..-32.5); pushing left would hit MIN_X (-6.5)
		local rx, rz = GuardNavigation.ResolveObstacleCollisions(
			-5.6,
			-34.5,
			MIN_X,
			MAX_X,
			MIN_Z,
			MAX_Z,
			CRATES,
			GUARD_RADIUS
		)
		assert(
			not isInsideAnyCrate(rx, rz, GUARD_RADIUS),
			`Expected resolved position ({rx}, {rz}) outside CoverCrate_1`
		)
		assert(
			rx >= CRATES[1].maxX + GUARD_RADIUS - 0.01
				or rz <= CRATES[1].minZ - GUARD_RADIUS + 0.01
				or rz >= CRATES[1].maxZ + GUARD_RADIUS - 0.01,
			"Expected push away from wall"
		)
	end,

	["RayDistanceToInteriorBounds trims rays at corridor walls"] = function()
		local dPlusX =
			GuardNavigation.RayDistanceToInteriorBounds(0, -30, 1, 0, 28, -8, 8, -85, -17)
		assert(math.abs(dPlusX - 8) < 1e-4, `Expected +X wall hit at 8, got {dPlusX}`)

		local dMinusX =
			GuardNavigation.RayDistanceToInteriorBounds(-2, -30, -1, 0, 28, -8, 8, -85, -17)
		assert(math.abs(dMinusX - 6) < 1e-4, `Expected -X wall hit at 6, got {dMinusX}`)

		local dMinusZ =
			GuardNavigation.RayDistanceToInteriorBounds(0, -70, 0, -1, 28, -8, 8, -85, -17)
		assert(math.abs(dMinusZ - 15) < 1e-4, `Expected -Z wall hit at 15, got {dMinusZ}`)
	end,

	["RayDistanceToAABB trims vision rays at crate faces"] = function()
		local c = CRATES[1]
		local dHit =
			GuardNavigation.RayDistanceToAABB(-5.5, -27, 0, -1, 28, c.minX, c.maxX, c.minZ, c.maxZ)
		local expected = -27 - c.maxZ
		assert(math.abs(dHit - expected) < 1e-4, `Expected crate hit at {expected}, got {dHit}`)

		local dMiss =
			GuardNavigation.RayDistanceToAABB(0, -27, 0, -1, 28, c.minX, c.maxX, c.minZ, c.maxZ)
		assert(math.abs(dMiss - 28) < 1e-4, `Expected unblocked ray distance 28, got {dMiss}`)
	end,
}
