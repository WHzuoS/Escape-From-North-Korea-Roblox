--!strict

export type ObstacleBox = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

export type VerticalObstacleBox = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	minY: number,
	maxY: number,
}

export type PatrolMode = "PingPong" | "Loop"

local GuardNavigation = {}

local EPSILON = 1e-6

function GuardNavigation.IsWithinVerticalBand(
	y: number,
	minY: number,
	maxY: number,
	tolerance: number?
): boolean
	local tol = tolerance or 0
	return y >= (minY - tol) and y <= (maxY + tol)
end

function GuardNavigation.FilterObstaclesByVerticalBand(
	obstacles: { VerticalObstacleBox },
	minY: number,
	maxY: number
): { ObstacleBox }
	local filtered: { ObstacleBox } = {}
	for _, box in obstacles do
		if box.maxY >= minY and box.minY <= maxY then
			table.insert(filtered, {
				minX = box.minX,
				maxX = box.maxX,
				minZ = box.minZ,
				maxZ = box.maxZ,
			})
		end
	end
	return filtered
end

function GuardNavigation.AdvancePatrolWaypoint(
	currentIndex: number,
	direction: number,
	waypointCount: number,
	mode: PatrolMode?
): (number, number, boolean)
	if waypointCount <= 1 then
		return 1, direction, false
	end

	if mode == "Loop" then
		local clamped = math.clamp(currentIndex, 1, waypointCount)
		local nextIdx = (clamped % waypointCount) + 1
		return nextIdx, 1, false
	end

	local dir = if direction < 0 then -1 else 1
	local nextIdx = currentIndex + dir
	if nextIdx > waypointCount then
		return waypointCount - 1, -1, true
	elseif nextIdx < 1 then
		return 2, 1, true
	end
	return nextIdx, dir, false
end

function GuardNavigation.SegmentIntersectsAABB(
	ax: number,
	az: number,
	bx: number,
	bz: number,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number
): (boolean, number)
	local dx = bx - ax
	local dz = bz - az
	local tMin = 0
	local tMax = 1

	if math.abs(dx) < EPSILON then
		if ax < minX or ax > maxX then
			return false, 1
		end
	else
		local invD = 1 / dx
		local t1 = (minX - ax) * invD
		local t2 = (maxX - ax) * invD
		if t1 > t2 then
			t1, t2 = t2, t1
		end
		tMin = math.max(tMin, t1)
		tMax = math.min(tMax, t2)
		if tMin > tMax then
			return false, 1
		end
	end

	if math.abs(dz) < EPSILON then
		if az < minZ or az > maxZ then
			return false, 1
		end
	else
		local invD = 1 / dz
		local t1 = (minZ - az) * invD
		local t2 = (maxZ - az) * invD
		if t1 > t2 then
			t1, t2 = t2, t1
		end
		tMin = math.max(tMin, t1)
		tMax = math.min(tMax, t2)
		if tMin > tMax then
			return false, 1
		end
	end

	return true, tMin
end

function GuardNavigation.RayDistanceToAABB(
	ox: number,
	oz: number,
	dx: number,
	dz: number,
	maxDist: number,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number
): number
	if ox >= minX and ox <= maxX and oz >= minZ and oz <= maxZ then
		return 0
	end

	local tMin = 0
	local tMax = maxDist

	if math.abs(dx) < EPSILON then
		if ox < minX or ox > maxX then
			return maxDist
		end
	else
		local invD = 1 / dx
		local t1 = (minX - ox) * invD
		local t2 = (maxX - ox) * invD
		if t1 > t2 then
			t1, t2 = t2, t1
		end
		tMin = math.max(tMin, t1)
		tMax = math.min(tMax, t2)
		if tMin > tMax then
			return maxDist
		end
	end

	if math.abs(dz) < EPSILON then
		if oz < minZ or oz > maxZ then
			return maxDist
		end
	else
		local invD = 1 / dz
		local t1 = (minZ - oz) * invD
		local t2 = (maxZ - oz) * invD
		if t1 > t2 then
			t1, t2 = t2, t1
		end
		tMin = math.max(tMin, t1)
		tMax = math.min(tMax, t2)
		if tMin > tMax then
			return maxDist
		end
	end

	if tMin >= 0 and tMin <= maxDist then
		return tMin
	end
	return maxDist
end

function GuardNavigation.RayDistanceToInteriorBounds(
	ox: number,
	oz: number,
	dx: number,
	dz: number,
	maxDist: number,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number
): number
	local best = maxDist

	if dx > EPSILON then
		local t = (maxX - ox) / dx
		if t >= 0 and t < best then
			best = t
		end
	elseif dx < -EPSILON then
		local t = (minX - ox) / dx
		if t >= 0 and t < best then
			best = t
		end
	end

	if dz > EPSILON then
		local t = (maxZ - oz) / dz
		if t >= 0 and t < best then
			best = t
		end
	elseif dz < -EPSILON then
		local t = (minZ - oz) / dz
		if t >= 0 and t < best then
			best = t
		end
	end

	return math.max(0, best)
end

function GuardNavigation.ResolveObstacleCollisions(
	x: number,
	z: number,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	obstacles: { ObstacleBox },
	guardRadius: number
): (number, number)
	local rx = math.clamp(x, minX, maxX)
	local rz = math.clamp(z, minZ, maxZ)

	for _ = 1, 3 do
		local moved = false
		for _, box in obstacles do
			local bMinX = box.minX - guardRadius
			local bMaxX = box.maxX + guardRadius
			local bMinZ = box.minZ - guardRadius
			local bMaxZ = box.maxZ + guardRadius

			if rx > bMinX and rx < bMaxX and rz > bMinZ and rz < bMaxZ then
				local candidates: { { pen: number, nx: number, nz: number } } = {}

				if bMinX >= minX then
					table.insert(candidates, { pen = rx - bMinX, nx = bMinX, nz = rz })
				end
				if bMaxX <= maxX then
					table.insert(candidates, { pen = bMaxX - rx, nx = bMaxX, nz = rz })
				end
				if bMinZ >= minZ then
					table.insert(candidates, { pen = rz - bMinZ, nx = rx, nz = bMinZ })
				end
				if bMaxZ <= maxZ then
					table.insert(candidates, { pen = bMaxZ - rz, nx = rx, nz = bMaxZ })
				end

				if #candidates > 0 then
					local best = candidates[1]
					for i = 2, #candidates do
						if candidates[i].pen < best.pen then
							best = candidates[i]
						end
					end
					rx = math.clamp(best.nx, minX, maxX)
					rz = math.clamp(best.nz, minZ, maxZ)
					moved = true
				else
					-- Fallback: pick the minimum penetration even if clamped.
					local penLeft = rx - bMinX
					local penRight = bMaxX - rx
					local penBack = rz - bMinZ
					local penFront = bMaxZ - rz
					local minPen = math.min(penLeft, penRight, penBack, penFront)
					if minPen == penLeft then
						rx = math.clamp(bMinX, minX, maxX)
					elseif minPen == penRight then
						rx = math.clamp(bMaxX, minX, maxX)
					elseif minPen == penBack then
						rz = math.clamp(bMinZ, minZ, maxZ)
					else
						rz = math.clamp(bMaxZ, minZ, maxZ)
					end
					moved = true
				end
			end
		end
		if not moved then
			break
		end
	end

	return rx, rz
end

function GuardNavigation.ComputeSteeredTarget(
	fromX: number,
	fromZ: number,
	goalX: number,
	goalZ: number,
	corridorCenterX: number,
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
	obstacles: { ObstacleBox },
	guardRadius: number,
	detourMargin: number
): (number, number)
	local resolvedGoalX, resolvedGoalZ = GuardNavigation.ResolveObstacleCollisions(
		goalX,
		goalZ,
		minX,
		maxX,
		minZ,
		maxZ,
		obstacles,
		guardRadius
	)

	local blockingBox: ObstacleBox? = nil
	local bestT = math.huge

	for _, box in obstacles do
		local hit, tEntry = GuardNavigation.SegmentIntersectsAABB(
			fromX,
			fromZ,
			resolvedGoalX,
			resolvedGoalZ,
			box.minX - guardRadius,
			box.maxX + guardRadius,
			box.minZ - guardRadius,
			box.maxZ + guardRadius
		)
		if hit and tEntry < bestT then
			bestT = tEntry
			blockingBox = box
		end
	end

	if blockingBox == nil then
		return resolvedGoalX, resolvedGoalZ
	end

	-- 6-node shortest-path detour around blockingBox (start + up to 4 clear corners + goal)
	local shrinkR = math.max(0.05, guardRadius - 0.05)
	local blockMinX = blockingBox.minX - shrinkR
	local blockMaxX = blockingBox.maxX + shrinkR
	local blockMinZ = blockingBox.minZ - shrinkR
	local blockMaxZ = blockingBox.maxZ + shrinkR

	local function isPointBlocked(px: number, pz: number): boolean
		if px > blockMinX and px < blockMaxX and pz > blockMinZ and pz < blockMaxZ then
			return true
		end
		for _, box in obstacles do
			if box ~= blockingBox then
				if
					px > box.minX - shrinkR
					and px < box.maxX + shrinkR
					and pz > box.minZ - shrinkR
					and pz < box.maxZ + shrinkR
				then
					return true
				end
			end
		end
		return false
	end

	type Node = { x: number, z: number }
	local nodes: { Node } = {
		{ x = fromX, z = fromZ },
	}
	local rawCorners: { Node } = {
		{ x = blockingBox.minX - detourMargin, z = blockingBox.minZ - detourMargin },
		{ x = blockingBox.maxX + detourMargin, z = blockingBox.minZ - detourMargin },
		{ x = blockingBox.minX - detourMargin, z = blockingBox.maxZ + detourMargin },
		{ x = blockingBox.maxX + detourMargin, z = blockingBox.maxZ + detourMargin },
	}
	for _, corner in rawCorners do
		local cx = math.clamp(corner.x, minX, maxX)
		local cz = math.clamp(corner.z, minZ, maxZ)
		if not isPointBlocked(cx, cz) then
			table.insert(nodes, { x = cx, z = cz })
		end
	end
	local goalIdx = #nodes + 1
	table.insert(nodes, { x = resolvedGoalX, z = resolvedGoalZ })

	local nodeCount = #nodes
	local dist: { number } = table.create(nodeCount, math.huge)
	local prev: { number? } = table.create(nodeCount, nil)
	local visited: { boolean } = table.create(nodeCount, false)
	dist[1] = 0

	for _ = 1, nodeCount do
		local u: number? = nil
		local bestDist = math.huge
		for i = 1, nodeCount do
			if not visited[i] and dist[i] < bestDist then
				bestDist = dist[i]
				u = i
			end
		end
		if u == nil or u == goalIdx then
			break
		end
		visited[u] = true
		local nu = nodes[u]
		for v = 1, nodeCount do
			if not visited[v] then
				local nv = nodes[v]
				local blocked = GuardNavigation.SegmentIntersectsAABB(
					nu.x,
					nu.z,
					nv.x,
					nv.z,
					blockMinX,
					blockMaxX,
					blockMinZ,
					blockMaxZ
				)
				if not blocked then
					local dx = nv.x - nu.x
					local dz = nv.z - nu.z
					local w = math.sqrt(dx * dx + dz * dz)
					if dist[u] + w < dist[v] then
						dist[v] = dist[u] + w
						prev[v] = u
					end
				end
			end
		end
	end

	if dist[goalIdx] < math.huge then
		local chain: { number } = {}
		local cur: number? = goalIdx
		while cur ~= nil do
			table.insert(chain, cur)
			if cur == 1 then
				break
			end
			cur = prev[cur]
		end
		for i = #chain - 1, 1, -1 do
			local wp = nodes[chain[i]]
			local dx = wp.x - fromX
			local dz = wp.z - fromZ
			if dx * dx + dz * dz > 0.25 * 0.25 then
				return wp.x, wp.z
			end
		end
		return resolvedGoalX, resolvedGoalZ
	end

	-- Fallback heuristic if all 4 corners are pinned/blocked
	local boxCenterX = (blockingBox.minX + blockingBox.maxX) * 0.5
	local boxCenterZ = (blockingBox.minZ + blockingBox.maxZ) * 0.5

	local openOnPlusX = boxCenterX < corridorCenterX
	local openX = if openOnPlusX
		then blockingBox.maxX + detourMargin
		else blockingBox.minX - detourMargin
	openX = math.clamp(openX, minX, maxX)

	local goMinusZ = if resolvedGoalZ < boxCenterZ
		then true
		elseif resolvedGoalZ > boxCenterZ then false
		else fromZ >= boxCenterZ
	local nearZ = if goMinusZ
		then blockingBox.maxZ + detourMargin
		else blockingBox.minZ - detourMargin
	local farZ = if goMinusZ
		then blockingBox.minZ - detourMargin
		else blockingBox.maxZ + detourMargin
	nearZ = math.clamp(nearZ, minZ, maxZ)
	farZ = math.clamp(farZ, minZ, maxZ)

	local alreadyOnOpenSide = if openOnPlusX
		then fromX >= blockingBox.maxX + guardRadius - 0.1
		else fromX <= blockingBox.minX - guardRadius + 0.1
	local alreadyPassingSide = if goMinusZ then fromZ <= boxCenterZ else fromZ >= boxCenterZ

	if alreadyOnOpenSide or alreadyPassingSide then
		return openX, farZ
	end
	return openX, nearZ
end

function GuardNavigation.StepHeadingYaw(
	currentX: number,
	currentZ: number,
	desiredX: number,
	desiredZ: number,
	alpha: number
): (number, number)
	local desiredMag = math.sqrt(desiredX * desiredX + desiredZ * desiredZ)
	local currentMag = math.sqrt(currentX * currentX + currentZ * currentZ)

	if desiredMag < EPSILON then
		if currentMag < EPSILON then
			return 0, -1
		end
		return currentX / currentMag, currentZ / currentMag
	end
	if currentMag < EPSILON then
		return desiredX / desiredMag, desiredZ / desiredMag
	end

	local currentYaw = math.atan2(currentX, currentZ)
	local desiredYaw = math.atan2(desiredX, desiredZ)
	local twoPi = 2 * math.pi
	local delta = (desiredYaw - currentYaw + math.pi) % twoPi - math.pi

	-- Break exact or near-exact antiparallel ±π ties deterministically so guards never stall.
	if math.abs(math.abs(delta) - math.pi) <= 1e-4 then
		delta = math.pi
	end

	local nextYaw = currentYaw + delta * math.clamp(alpha, 0, 1)
	return math.sin(nextYaw), math.cos(nextYaw)
end

return table.freeze(GuardNavigation)
