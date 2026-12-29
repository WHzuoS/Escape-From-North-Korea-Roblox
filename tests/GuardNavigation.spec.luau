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

	["IsWithinVerticalBand isolates Floor 1 and Floor 2 players strictly"] = function()
		local f1Min, f1Max = 0, 18
		local f2Min, f2Max = 22, 40

		-- Player walking on Floor 1 is inside F1, outside F2
		assert(
			GuardNavigation.IsWithinVerticalBand(3.0, f1Min, f1Max, 0.5) == true,
			"Floor 1 player must be inside Floor 1 band"
		)
		assert(
			GuardNavigation.IsWithinVerticalBand(3.0, f2Min, f2Max, 0.5) == false,
			"Floor 1 player must not bleed into Floor 2 band"
		)

		-- Player walking overhead on Floor 2 is inside F2, outside F1
		assert(
			GuardNavigation.IsWithinVerticalBand(25.0, f2Min, f2Max, 0.5) == true,
			"Floor 2 player must be inside Floor 2 band"
		)
		assert(
			GuardNavigation.IsWithinVerticalBand(25.0, f1Min, f1Max, 0.5) == false,
			"Floor 2 player must not bleed into Floor 1 band"
		)

		-- Player in underground sewer is outside both prison floors
		assert(
			GuardNavigation.IsWithinVerticalBand(-57.0, f1Min, f1Max, 0.5) == false,
			"Sewer player must be outside Floor 1 band"
		)
	end,

	["FilterObstaclesByVerticalBand keeps only obstacles overlapping the guard Y-band"] = function()
		local allObstacles: { GuardNavigation.VerticalObstacleBox } = {
			{ minX = -2, maxX = 2, minZ = -2, maxZ = 2, minY = 0, maxY = 4 }, -- F1 crate
			{ minX = 10, maxX = 14, minZ = -2, maxZ = 2, minY = 0, maxY = 24 }, -- full pillar
			{ minX = -8, maxX = -4, minZ = 6, maxZ = 10, minY = 22, maxY = 26 }, -- F2 desk
		}

		local f1 = GuardNavigation.FilterObstaclesByVerticalBand(allObstacles, 0, 18)
		assert(#f1 == 2, `Expected 2 Floor 1 obstacles (crate + pillar), got {#f1}`)
		assert(f1[1].minX == -2 and f1[2].minX == 10, "Floor 1 obstacles mismatch")

		local f2 = GuardNavigation.FilterObstaclesByVerticalBand(allObstacles, 22, 40)
		assert(#f2 == 2, `Expected 2 Floor 2 obstacles (pillar + desk), got {#f2}`)
		assert(f2[1].minX == 10 and f2[2].minX == -8, "Floor 2 obstacles mismatch")
	end,

	["multi-obstacle detouring routes cleanly around staggered pillars and tables"] = function()
		local hallObstacles: { GuardNavigation.ObstacleBox } = {
			makeCrateBox(-8, -32, 4, 4),
			makeCrateBox(2, -46, 5, 5),
			makeCrateBox(-6, -60, 4, 4),
		}
		local x, z = -8, -24
		local goalX, goalZ = -8, -68
		local reached = false
		for _ = 1, 260 do
			local dGoal = math.sqrt((goalX - x) ^ 2 + (goalZ - z) ^ 2)
			if dGoal <= 1.0 then
				reached = true
				break
			end
			local sx, sz = GuardNavigation.ComputeSteeredTarget(
				x,
				z,
				goalX,
				goalZ,
				0,
				-18,
				18,
				-80,
				-18,
				hallObstacles,
				GUARD_RADIUS,
				DETOUR_MARGIN
			)
			local dx, dz = sx - x, sz - z
			local d = math.sqrt(dx * dx + dz * dz)
			if d > 1e-4 then
				local step = math.min(d, 17 * 0.05)
				x += (dx / d) * step
				z += (dz / d) * step
			end
			x, z = GuardNavigation.ResolveObstacleCollisions(
				x,
				z,
				-18,
				18,
				-80,
				-18,
				hallObstacles,
				GUARD_RADIUS
			)
			for _, box in hallObstacles do
				assert(
					not (
							x > box.minX - GUARD_RADIUS + 0.05
							and x < box.maxX + GUARD_RADIUS - 0.05
							and z > box.minZ - GUARD_RADIUS + 0.05
							and z < box.maxZ + GUARD_RADIUS - 0.05
						),
					`Guard intersected hall obstacle at ({x}, {z})`
				)
			end
		end
		assert(reached, `Expected guard to detour around 3 hall obstacles, ended at ({x}, {z})`)
	end,

	["AdvancePatrolWaypoint supports Loop wrapping and PingPong bouncing"] = function()
		-- Loop mode wraps cleanly 1 -> 2 -> 3 -> 4 -> 1 with no pause
		local idx, dir, shouldPause = 1, 1, false
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(idx, dir, 4, "Loop")
		assert(idx == 2 and dir == 1 and not shouldPause, "Loop 1->2 mismatch")
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(idx, dir, 4, "Loop")
		assert(idx == 3 and dir == 1 and not shouldPause, "Loop 2->3 mismatch")
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(idx, dir, 4, "Loop")
		assert(idx == 4 and dir == 1 and not shouldPause, "Loop 3->4 mismatch")
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(idx, dir, 4, "Loop")
		assert(idx == 1 and dir == 1 and not shouldPause, "Loop 4->1 wrap mismatch")

		-- PingPong mode reverses at endpoints and pauses
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(3, 1, 3, "PingPong")
		assert(idx == 2 and dir == -1 and shouldPause, "PingPong upper bounce mismatch")
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(1, -1, 3, "PingPong")
		assert(idx == 2 and dir == 1 and shouldPause, "PingPong lower bounce mismatch")
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(1, 1, 3, "PingPong")
		assert(idx == 2 and dir == 1 and not shouldPause, "PingPong middle step mismatch")

		-- Single waypoint stays put
		idx, dir, shouldPause = GuardNavigation.AdvancePatrolWaypoint(1, 1, 1, "Loop")
		assert(idx == 1 and not shouldPause, "Single waypoint must stay at 1")
	end,

	["StepHeadingYaw handles exact 180 degree reversals without stalling"] = function()
		local cardinals = {
			{ name = "+X -> -X", cx = 1, cz = 0, dx = -1, dz = 0 },
			{ name = "-X -> +X", cx = -1, cz = 0, dx = 1, dz = 0 },
			{ name = "+Z -> -Z", cx = 0, cz = 1, dx = 0, dz = -1 },
			{ name = "-Z -> +Z", cx = 0, cz = -1, dx = 0, dz = 1 },
		}

		for _, case in cardinals do
			local x, z = case.cx, case.cz
			local firstX, firstZ = GuardNavigation.StepHeadingYaw(x, z, case.dx, case.dz, 0.15)
			local firstDot = firstX * case.cx + firstZ * case.cz
			assert(
				firstDot < 0.95,
				`{case.name}: first step stalled near initial heading (dot={firstDot})`
			)

			x, z = firstX, firstZ
			for _ = 2, 35 do
				x, z = GuardNavigation.StepHeadingYaw(x, z, case.dx, case.dz, 0.15)
			end
			local finalDot = x * case.dx + z * case.dz
			assert(
				finalDot > 0.99,
				`{case.name}: failed to converge to desired heading (dot={finalDot})`
			)
		end
	end,

	["StepHeadingYaw takes shortest arc for 90 degree left and right turns"] = function()
		-- Facing -Z (0, -1), turning right toward +X (1, 0): halfway step should have x > 0 and z < 0.
		local rx, rz = GuardNavigation.StepHeadingYaw(0, -1, 1, 0, 0.5)
		assert(
			rx > 0.6 and rz < -0.6,
			`Expected shortest-arc right turn into (+X, -Z) quadrant, got ({rx}, {rz})`
		)

		-- Facing -Z (0, -1), turning left toward -X (-1, 0): halfway step should have x < 0 and z < 0.
		local lx, lz = GuardNavigation.StepHeadingYaw(0, -1, -1, 0, 0.5)
		assert(
			lx < -0.6 and lz < -0.6,
			`Expected shortest-arc left turn into (-X, -Z) quadrant, got ({lx}, {lz})`
		)
	end,

	["Guard1 routes around CoverCrate_1 from (-17.75, -1.75) to opposite side (-25.24, -4.53) without stalling"] = function()
		local g1MinX, g1MaxX = -44.5, 48.5
		local g1MinZ, g1MaxZ = -20.5, 6.5
		local g1CenterX = 2
		local g1Obstacles: { GuardNavigation.ObstacleBox } = {
			makeCrateBox(-22, -6, 4, 4),
		}
		local x, z = -17.75, -1.75
		local goalX, goalZ = -25.24, -4.53
		local reached = false
		for step = 1, 120 do
			local dGoal = math.sqrt((goalX - x) ^ 2 + (goalZ - z) ^ 2)
			if dGoal <= 2.5 then
				reached = true
				break
			end
			local sx, sz = GuardNavigation.ComputeSteeredTarget(
				x,
				z,
				goalX,
				goalZ,
				g1CenterX,
				g1MinX,
				g1MaxX,
				g1MinZ,
				g1MaxZ,
				g1Obstacles,
				GUARD_RADIUS,
				DETOUR_MARGIN
			)
			local dx, dz = sx - x, sz - z
			local d = math.sqrt(dx * dx + dz * dz)
			assert(d > 0.05, `Guard1 stalled at step {step} pos=({x}, {z}) -> steer=({sx}, {sz})`)
			local move = math.min(d, 17 * 0.05)
			x += (dx / d) * move
			z += (dz / d) * move
			x, z = GuardNavigation.ResolveObstacleCollisions(
				x,
				z,
				g1MinX,
				g1MaxX,
				g1MinZ,
				g1MaxZ,
				g1Obstacles,
				GUARD_RADIUS
			)
			local box = g1Obstacles[1]
			assert(
				not (
						x > box.minX - GUARD_RADIUS + 0.05
						and x < box.maxX + GUARD_RADIUS - 0.05
						and z > box.minZ - GUARD_RADIUS + 0.05
						and z < box.maxZ + GUARD_RADIUS - 0.05
					),
				`Guard1 intersected CoverCrate_1 at ({x}, {z})`
			)
		end
		assert(
			reached,
			`Expected Guard1 to reach within 2.5 studs of ({goalX}, {goalZ}), ended at ({x}, {z})`
		)
	end,
}
