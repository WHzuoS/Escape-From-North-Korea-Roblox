--!strict

export type ObstacleBox = {
	minX: number,
	maxX: number,
	minZ: number,
	maxZ: number,
}

local GuardNavigation = {}

local EPSILON = 1e-6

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

	local alreadyOnOpenSide = if openOnPlusX then fromX >= openX - 0.25 else fromX <= openX + 0.25

	if alreadyOnOpenSide then
		return openX, farZ
	end
	return openX, nearZ
end

return table.freeze(GuardNavigation)
