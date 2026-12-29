--!strict

local ServerStorage = game:GetService("ServerStorage")

local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local VillageMaterials = require(script.Parent:WaitForChild("VillageMaterials"))
local VillagePalette = require(script.Parent:WaitForChild("VillagePalette"))

local C = VillagePalette.Colors
local v = VillagePalette.v
local makeWedge = VillagePalette.makeWedge

local VillageFoliageBuilder = {}

local function tryCloneAsset(assetName: string): (BasePart | Model)?
	local assetsFolder = ServerStorage:FindFirstChild("VillageAssets")
	if assetsFolder == nil then
		return nil
	end
	local template = assetsFolder:FindFirstChild(assetName)
	if template == nil then
		return nil
	end
	if template:IsA("BasePart") or template:IsA("Model") then
		return template:Clone()
	end
	return nil
end

local function configureDecorInstance(inst: Instance, castShadow: boolean)
	if inst:IsA("BasePart") then
		inst.Anchored = true
		inst.CanCollide = false
		inst.CanQuery = false
		inst.CanTouch = false
		inst.CastShadow = castShadow
	end
	for _, descendant in inst:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.Anchored = true
			descendant.CanCollide = false
			descendant.CanQuery = false
			descendant.CanTouch = false
			descendant.CastShadow = castShadow
		end
	end
end

local function placeClonedCluster(
	parent: Instance,
	assetName: string,
	name: string,
	cframe: CFrame,
	scale: number,
	castShadow: boolean
): boolean
	local cloned = tryCloneAsset(assetName)
	if cloned == nil then
		return false
	end
	cloned.Name = name
	if cloned:IsA("Model") then
		cloned:ScaleTo(scale)
		cloned:PivotTo(cframe)
	else
		cloned.Size = cloned.Size * scale
		cloned.CFrame = cframe
	end
	configureDecorInstance(cloned, castShadow)
	cloned.Parent = parent
	return true
end

-- Builds a Cylinder oriented along fromPos -> toPos (local coordinates relative to VILLAGE_ORIGIN).
-- Roblox Cylinders extend along local +X (Size.X = length, Size.Y = Size.Z = diameter).
local function makeCylinderSegment(
	parent: Instance,
	name: string,
	fromLocal: Vector3,
	toLocal: Vector3,
	diameter: number,
	color: Color3,
	material: Enum.Material,
	materialVariant: string?,
	canCollide: boolean,
	castShadow: boolean
): Part
	local fromWorld = v(fromLocal.X, fromLocal.Y, fromLocal.Z)
	local toWorld = v(toLocal.X, toLocal.Y, toLocal.Z)
	local dir = toWorld - fromWorld
	local len = math.max(0.15, dir.Magnitude)
	local mid = (fromWorld + toWorld) * 0.5
	local lookCF = CFrame.lookAt(mid, toWorld) * CFrame.Angles(0, math.rad(90), 0)

	return GrayboxPrimitives.MakePart({
		name = name,
		cframe = lookCF,
		size = Vector3.new(len, diameter, diameter),
		shape = Enum.PartType.Cylinder,
		color = color,
		material = material,
		materialVariant = materialVariant,
		canCollide = canCollide,
		canQuery = canCollide,
		canTouch = canCollide,
		castShadow = castShadow,
		parent = parent,
	})
end

-- Places a symmetric peaked foliage tier (2 back-to-back wedges meeting along central vertical plane).
local function addSpireTier(
	parent: Instance,
	namePrefix: string,
	centerLocal: Vector3,
	width: number,
	height: number,
	depth: number,
	yawRad: number,
	tiltRad: number,
	color: Color3,
	castShadow: boolean
)
	local centerCF = CFrame.new(v(centerLocal.X, centerLocal.Y, centerLocal.Z))
		* CFrame.Angles(0, yawRad, tiltRad)
	local halfDepth = depth * 0.5

	-- WedgePart low edge is at local -Z, high vertical face is at local +Z.
	makeWedge(
		parent,
		`{namePrefix}_A`,
		centerCF * CFrame.new(0, 0, -halfDepth * 0.5),
		Vector3.new(width, height, halfDepth),
		color,
		Enum.Material.LeafyGrass,
		false,
		nil,
		castShadow,
		false,
		false
	)
	makeWedge(
		parent,
		`{namePrefix}_B`,
		centerCF * CFrame.new(0, 0, halfDepth * 0.5) * CFrame.Angles(0, math.pi, 0),
		Vector3.new(width, height, halfDepth),
		color,
		Enum.Material.LeafyGrass,
		false,
		nil,
		castShadow,
		false,
		false
	)
end

-- Organic village pine with 3-segment tapered trunk, root buttresses, visible limbs, and layered needle fronds.
function VillageFoliageBuilder.BuildSculptedPine(
	parent: Instance,
	name: string,
	localBase: Vector3,
	scale: number,
	seed: number
): Model
	local rng = Random.new(seed)
	local tree = Instance.new("Model")
	tree.Name = name
	tree.Parent = parent

	local barkVariant = VillageMaterials.GetVariantName("BarkPine")
	local leanX = rng:NextNumber(-0.45, 0.45) * scale
	local leanZ = rng:NextNumber(-0.45, 0.45) * scale

	local p0 = localBase + Vector3.new(0, -0.35, 0)
	local p1 = localBase + Vector3.new(leanX * 0.4, 3.6 * scale, leanZ * 0.4)
	local p2 = localBase + Vector3.new(leanX * 0.9, 7.2 * scale, leanZ * 0.9)
	local p3 = localBase + Vector3.new(leanX * 1.15, 10.6 * scale, leanZ * 1.15)

	makeCylinderSegment(
		tree,
		"TrunkBase",
		p0,
		p1,
		1.35 * scale,
		C.CEDAR_TRUNK,
		Enum.Material.Wood,
		barkVariant,
		true,
		true
	)
	makeCylinderSegment(
		tree,
		"TrunkMid",
		p1 - Vector3.new(0, 0.25, 0),
		p2,
		1.0 * scale,
		C.CEDAR_TRUNK,
		Enum.Material.Wood,
		barkVariant,
		false,
		true
	)
	makeCylinderSegment(
		tree,
		"TrunkTop",
		p2 - Vector3.new(0, 0.2, 0),
		p3,
		0.62 * scale,
		C.CEDAR_TRUNK,
		Enum.Material.Wood,
		barkVariant,
		false,
		false
	)

	-- 2 flared root buttresses gripping ground
	local rootYaw = rng:NextNumber(0, math.pi * 2)
	for i = 1, 2 do
		local ang = rootYaw + (i - 1) * math.pi * rng:NextNumber(0.85, 1.15)
		local foot = localBase
			+ Vector3.new(math.cos(ang) * 1.25 * scale, -0.2, math.sin(ang) * 1.25 * scale)
		local top = localBase
			+ Vector3.new(math.cos(ang) * 0.22 * scale, 1.15 * scale, math.sin(ang) * 0.22 * scale)
		makeCylinderSegment(
			tree,
			`Root_{i}`,
			foot,
			top,
			0.48 * scale,
			C.CEDAR_TRUNK,
			Enum.Material.Wood,
			barkVariant,
			false,
			false
		)
	end

	-- 4 angled visible limbs extending outward into the needle whorls
	local limbBaseYaw = rng:NextNumber(0, math.pi * 2)
	local limbSpecs = {
		{ yFrac = 0.62, reach = 2.6, rise = 0.7, diam = 0.42 },
		{ yFrac = 0.70, reach = 2.2, rise = 0.85, diam = 0.36 },
		{ yFrac = 0.80, reach = 1.9, rise = 0.9, diam = 0.32 },
		{ yFrac = 0.88, reach = 1.4, rise = 0.8, diam = 0.26 },
	}
	for i, limb in limbSpecs do
		local ang = limbBaseYaw + (i - 1) * 1.58 + rng:NextNumber(-0.25, 0.25)
		local startPt = p0:Lerp(p3, limb.yFrac)
		local endPt = startPt
			+ Vector3.new(
				math.cos(ang) * limb.reach * scale,
				limb.rise * scale,
				math.sin(ang) * limb.reach * scale
			)
		makeCylinderSegment(
			tree,
			`Limb_{i}`,
			startPt,
			endPt,
			limb.diam * scale,
			C.CEDAR_TRUNK,
			Enum.Material.Wood,
			barkVariant,
			false,
			false
		)
	end

	-- Try template cluster meshes if Studio assets exist under ServerStorage.VillageAssets
	local usedAsset = false
	local clusterSpots = {
		{ offset = Vector3.new(0, 7.6, 0), s = 1.05, shadow = true },
		{ offset = Vector3.new(2.0, 8.8, 0.8), s = 0.85, shadow = true },
		{ offset = Vector3.new(-1.8, 9.6, -0.7), s = 0.85, shadow = true },
		{ offset = Vector3.new(0.3, 11.4, 0.2), s = 0.72, shadow = false },
	}
	for i, spot in clusterSpots do
		local spotCF = CFrame.new(
			v(
				localBase.X + leanX + spot.offset.X * scale,
				localBase.Y + spot.offset.Y * scale,
				localBase.Z + leanZ + spot.offset.Z * scale
			)
		) * CFrame.Angles(
			rng:NextNumber(-0.12, 0.12),
			rng:NextNumber(0, math.pi * 2),
			rng:NextNumber(-0.12, 0.12)
		)
		if
			placeClonedCluster(
				tree,
				"PineFoliageCluster",
				`PineCluster_{i}`,
				spotCF,
				spot.s * scale,
				spot.shadow
			)
		then
			usedAsset = true
		end
	end

	if not usedAsset then
		-- Rich layered procedural needle frond whorls (zero sphere primitives!)
		local pinePalette = { C.CEDAR_GREEN, C.PINE_GREEN, C.PINE_LIGHT }
		local whorls = {
			{
				y = 6.9,
				count = 4,
				rad = 1.9,
				w = 3.2,
				h = 1.35,
				len = 3.9,
				pitch = 24,
				shadow = true,
			},
			{
				y = 8.7,
				count = 4,
				rad = 1.45,
				w = 2.8,
				h = 1.25,
				len = 3.3,
				pitch = 20,
				shadow = true,
			},
			{
				y = 10.4,
				count = 3,
				rad = 1.0,
				w = 2.4,
				h = 1.2,
				len = 2.7,
				pitch = 16,
				shadow = false,
			},
			{
				y = 11.9,
				count = 2,
				rad = 0.35,
				w = 2.0,
				h = 1.9,
				len = 2.0,
				pitch = 8,
				shadow = false,
			},
		}
		local frondIdx = 0
		for wIdx, whorl in whorls do
			local baseYaw = limbBaseYaw + (wIdx - 1) * 0.72
			for j = 0, whorl.count - 1 do
				frondIdx += 1
				local ang = baseYaw + (j / whorl.count) * math.pi * 2 + rng:NextNumber(-0.22, 0.22)
				local pitch = math.rad(whorl.pitch + rng:NextNumber(-4, 5))
				local dist = whorl.rad * scale
				local frondPos = v(
					localBase.X + leanX * (0.7 + wIdx * 0.1) + math.cos(ang) * dist,
					localBase.Y + (whorl.y + rng:NextNumber(-0.25, 0.25)) * scale,
					localBase.Z + leanZ * (0.7 + wIdx * 0.1) + math.sin(ang) * dist
				)
				local frondCF = CFrame.new(frondPos)
					* CFrame.Angles(0, -ang + math.pi * 0.5, 0)
					* CFrame.Angles(pitch, 0, rng:NextNumber(-0.14, 0.14))
				local col = pinePalette[(frondIdx + wIdx) % #pinePalette + 1]
				makeWedge(
					tree,
					`Frond_{frondIdx}`,
					frondCF,
					Vector3.new(whorl.w * scale, whorl.h * scale, whorl.len * scale),
					col,
					Enum.Material.LeafyGrass,
					false,
					nil,
					whorl.shadow,
					false,
					false
				)
			end
		end
	end

	return tree
end

-- Focal Sakura / plum blossom tree with gnarled trunk, visible roots/limbs, layered blossoms + spring leaves, and falling petals.
function VillageFoliageBuilder.BuildSakuraTree(
	parent: Instance,
	name: string,
	localBase: Vector3,
	seed: number
): Model
	local rng = Random.new(seed)
	local tree = Instance.new("Model")
	tree.Name = name
	tree.Parent = parent

	local barkVariant = VillageMaterials.GetVariantName("BarkSakura")

	-- Gnarled 3-segment leaning trunk
	local t0 = localBase + Vector3.new(0, -0.35, 0)
	local t1 = localBase + Vector3.new(0.45, 3.0, 0.15)
	local t2 = localBase + Vector3.new(0.15, 6.2, 0.55)
	local t3 = localBase + Vector3.new(-0.2, 8.6, 0.35)

	makeCylinderSegment(
		tree,
		"SakuraTrunkBase",
		t0,
		t1,
		1.65,
		C.SAKURA_BARK,
		Enum.Material.Wood,
		barkVariant,
		true,
		true
	)
	makeCylinderSegment(
		tree,
		"SakuraTrunkMid",
		t1 - Vector3.new(0, 0.25, 0),
		t2,
		1.28,
		C.SAKURA_BARK,
		Enum.Material.Wood,
		barkVariant,
		false,
		true
	)
	makeCylinderSegment(
		tree,
		"SakuraTrunkUpper",
		t2 - Vector3.new(0, 0.2, 0),
		t3,
		0.92,
		C.SAKURA_BARK,
		Enum.Material.Wood,
		barkVariant,
		false,
		true
	)

	-- 3 mossy flared roots gripping the shrine pad
	for i = 1, 3 do
		local ang = (i - 1) * (math.pi * 2 / 3) + 0.4
		local foot = localBase + Vector3.new(math.cos(ang) * 1.8, -0.25, math.sin(ang) * 1.8)
		local top = localBase + Vector3.new(math.cos(ang) * 0.35, 1.25, math.sin(ang) * 0.35)
		makeCylinderSegment(
			tree,
			`SakuraRoot_{i}`,
			foot,
			top,
			0.58,
			C.SAKURA_BARK,
			Enum.Material.Wood,
			barkVariant,
			false,
			false
		)
	end

	-- 5 arching forked limbs
	local limbTargets = {
		{ from = t2, to = localBase + Vector3.new(-4.3, 9.6, 1.6), diam = 0.62 },
		{ from = t2, to = localBase + Vector3.new(4.1, 10.2, -1.2), diam = 0.58 },
		{ from = t3, to = localBase + Vector3.new(0.8, 12.2, 3.0), diam = 0.50 },
		{ from = t3, to = localBase + Vector3.new(-2.4, 12.4, -2.0), diam = 0.48 },
		{ from = t3, to = localBase + Vector3.new(2.2, 13.4, 0.8), diam = 0.42 },
	}
	for i, limb in limbTargets do
		makeCylinderSegment(
			tree,
			`SakuraLimb_{i}`,
			limb.from,
			limb.to,
			limb.diam,
			C.SAKURA_BARK,
			Enum.Material.Wood,
			barkVariant,
			false,
			false
		)
	end

	-- Blossom cluster template check
	local usedAsset = false
	for i, limb in limbTargets do
		local cf = CFrame.new(v(limb.to.X, limb.to.Y + 0.6, limb.to.Z))
			* CFrame.Angles(
				rng:NextNumber(-0.18, 0.18),
				rng:NextNumber(0, math.pi * 2),
				rng:NextNumber(-0.18, 0.18)
			)
		if
			placeClonedCluster(tree, "SakuraBlossomCluster", `SakuraCluster_{i}`, cf, 1.15, i <= 3)
		then
			usedAsset = true
		end
	end

	if not usedAsset then
		-- Layered angular blossom fan sprays + spring green leaf cards (ZERO ball spheres)
		local blossomColors = { C.SAKURA_LIGHT, C.SAKURA_PINK, C.SAKURA_DEEP }
		local sprayAnchors = {
			Vector3.new(-4.4, 9.9, 1.6),
			Vector3.new(-5.2, 9.2, 0.5),
			Vector3.new(-3.2, 10.8, 2.5),
			Vector3.new(4.2, 10.4, -1.2),
			Vector3.new(5.0, 9.7, 0.4),
			Vector3.new(3.1, 11.4, -2.2),
			Vector3.new(0.8, 12.4, 3.2),
			Vector3.new(-0.8, 10.8, 3.6),
			Vector3.new(2.2, 11.2, 3.0),
			Vector3.new(-2.4, 12.6, -2.0),
			Vector3.new(-1.2, 11.6, -3.4),
			Vector3.new(2.3, 13.5, 0.8),
			Vector3.new(0.5, 14.0, -0.4),
			Vector3.new(-1.1, 13.6, 0.9),
			Vector3.new(0.2, 12.2, 0.4),
			Vector3.new(3.4, 12.4, 1.5),
			Vector3.new(-3.6, 11.6, -0.6),
			Vector3.new(1.5, 10.6, -2.9),
			Vector3.new(-0.2, 13.2, -1.9),
			Vector3.new(1.4, 14.5, 0.2),
		}
		for i, pt in sprayAnchors do
			local yaw = rng:NextNumber(0, math.pi * 2)
			local pitch = rng:NextNumber(-0.32, 0.36)
			local roll = rng:NextNumber(-0.28, 0.28)
			local w = rng:NextNumber(2.8, 4.1)
			local h = rng:NextNumber(1.0, 1.85)
			local d = rng:NextNumber(2.8, 3.9)
			local col = blossomColors[(i % #blossomColors) + 1]
			makeWedge(
				tree,
				`SakuraSpray_{i}`,
				CFrame.new(v(localBase.X + pt.X, localBase.Y + pt.Y, localBase.Z + pt.Z))
					* CFrame.Angles(pitch, yaw, roll),
				Vector3.new(w, h, d),
				col,
				Enum.Material.Fabric,
				false,
				nil,
				i <= 10,
				false,
				false
			)
		end

		-- 5 sparse spring-green leaf cards filtering through the blossom canopy
		local leafOffsets = {
			Vector3.new(-2.8, 10.2, 1.1),
			Vector3.new(2.8, 10.6, -0.5),
			Vector3.new(0.4, 11.8, 2.2),
			Vector3.new(-1.3, 12.0, -1.6),
			Vector3.new(1.2, 13.0, 0.4),
		}
		for i, lo in leafOffsets do
			makeWedge(
				tree,
				`SakuraLeaf_{i}`,
				CFrame.new(v(localBase.X + lo.X, localBase.Y + lo.Y, localBase.Z + lo.Z))
					* CFrame.Angles(
						rng:NextNumber(-0.25, 0.25),
						rng:NextNumber(0, math.pi * 2),
						rng:NextNumber(-0.2, 0.2)
					),
				Vector3.new(2.1, 0.75, 2.2),
				C.SPRING_LEAF,
				Enum.Material.LeafyGrass,
				false,
				nil,
				false,
				false,
				false
			)
		end
	end

	-- Low-rate ambient drifting pink petals emitter (controlled client-side by VillageAtmosphereController)
	local emitterPart = GrayboxPrimitives.MakePart({
		name = "SakuraPetalEmitter",
		position = v(localBase.X, localBase.Y + 11.2, localBase.Z),
		size = Vector3.new(10, 2, 10),
		transparency = 1,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = tree,
	})
	local petals = Instance.new("ParticleEmitter")
	petals.Name = "SakuraPetals"
	petals:SetAttribute("VillageAmbientEmitter", true)
	petals.Rate = 5
	petals.Lifetime = NumberRange.new(5.5, 8.5)
	petals.Speed = NumberRange.new(0.8, 1.8)
	petals.SpreadAngle = Vector2.new(45, 45)
	petals.Acceleration = Vector3.new(1.4, -1.6, 0.8)
	petals.RotSpeed = NumberRange.new(-90, 90)
	petals.Rotation = NumberRange.new(0, 360)
	petals.Size = NumberSequence.new(0.24, 0.16)
	petals.Color = ColorSequence.new(C.SAKURA_LIGHT, C.SAKURA_PINK)
	petals.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.15),
		NumberSequenceKeypoint.new(0.8, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	petals.Enabled = true
	petals.Parent = emitterPart

	return tree
end

-- Multi-frond textured bush/fern cluster (replaces single-ball shrubs).
function VillageFoliageBuilder.BuildShrub(
	parent: Instance,
	name: string,
	localBase: Vector3,
	scale: number,
	seed: number
): Model
	local rng = Random.new(seed)
	local shrub = Instance.new("Model")
	shrub.Name = name
	shrub.Parent = parent

	local cf = CFrame.new(v(localBase.X, localBase.Y + 0.9 * scale, localBase.Z))
		* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
	if placeClonedCluster(shrub, "ShrubCluster", "ShrubMesh", cf, scale, false) then
		return shrub
	end

	local palette = { C.PINE_GREEN, C.PINE_LIGHT, C.WEED_OLIVE }
	local frondCount = 6
	local baseYaw = rng:NextNumber(0, math.pi * 2)
	for i = 1, frondCount do
		local ang = baseYaw + (i / frondCount) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
		local r = 0.55 * scale
		local pos = v(
			localBase.X + math.cos(ang) * r,
			localBase.Y + rng:NextNumber(0.55, 1.05) * scale,
			localBase.Z + math.sin(ang) * r
		)
		local frondCF = CFrame.new(pos)
			* CFrame.Angles(0, -ang + math.pi * 0.5, 0)
			* CFrame.Angles(math.rad(rng:NextNumber(14, 34)), 0, 0)
		makeWedge(
			shrub,
			`ShrubFrond_{i}`,
			frondCF,
			Vector3.new(
				rng:NextNumber(1.3, 1.9) * scale,
				rng:NextNumber(1.1, 1.7) * scale,
				rng:NextNumber(1.8, 2.5) * scale
			),
			palette[(i % #palette) + 1],
			Enum.Material.LeafyGrass,
			false,
			nil,
			false,
			false,
			false
		)
	end

	return shrub
end

-- Grounded compact tuft tucked against plinths, retaining walls, and fence posts.
-- Uses lightweight 3-blade WedgePart clusters (24 tris total) for high FPS.
function VillageFoliageBuilder.BuildGrassTuft(
	parent: Instance,
	name: string,
	localBase: Vector3,
	scale: number,
	seed: number
): Model
	local tuft = Instance.new("Model")
	tuft.Name = name
	tuft.Parent = parent

	local color = if seed % 2 == 0 then C.WEED_OLIVE else C.GRASS_ALT
	VillageFoliageBuilder.BuildRealisticGrassPatch(tuft, "TuftMesh", localBase, {
		widthScale = math.max(0.45, 0.85 * scale),
		heightScale = math.max(0.55, 0.95 * scale),
		sinkDepth = 0.12,
		seed = seed,
		color = color,
	})
	return tuft
end

-- Grounded roadside wildflower clump with lightweight WedgePart grass base and thin tilted blossom cards.
function VillageFoliageBuilder.BuildWildflowerClump(
	parent: Instance,
	name: string,
	localBase: Vector3,
	width: number,
	seed: number
): Model
	local rng = Random.new(seed)
	local clump = Instance.new("Model")
	clump.Name = name
	clump.Parent = parent

	local yaw = rng:NextNumber(0, math.pi)
	for i = 1, 3 do
		makeWedge(
			clump,
			`GrassBase_{i}`,
			CFrame.new(v(localBase.X, localBase.Y + 0.42, localBase.Z))
				* CFrame.Angles(
					math.rad(rng:NextNumber(-10, 10)),
					yaw + (i - 1) * math.rad(60),
					math.rad(rng:NextNumber(-12, 12))
				),
			Vector3.new(0.28, 0.92, width * 0.88),
			if i % 2 == 1 then C.GRASS_ALT else C.WEED_OLIVE,
			Enum.Material.Grass,
			false,
			nil,
			false,
			false,
			false
		)
	end

	for j = 1, 3 do
		local ox = (j - 2) * (width * 0.28) + rng:NextNumber(-0.15, 0.15)
		local oz = if j == 2 then 0.3 else -0.25
		local flowerColor = if (seed + j) % 3 == 0 then C.WILDFLOWER_YELLOW else C.WILDFLOWER_WHITE
		GrayboxPrimitives.MakePart({
			name = `FlowerPetal_{j}`,
			cframe = CFrame.new(
				v(localBase.X + ox, localBase.Y + 0.72 + (j % 2) * 0.14, localBase.Z + oz)
			) * CFrame.Angles(
				rng:NextNumber(-0.35, 0.35),
				rng:NextNumber(0, math.pi * 2),
				rng:NextNumber(-0.35, 0.35)
			),
			size = Vector3.new(0.36, 0.08, 0.32),
			color = flowerColor,
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = clump,
		})
	end

	return clump
end

-- Tall conical mountain sugi cedar with lean cylinder trunk and 4 rotated tapering spire tiers.
function VillageFoliageBuilder.BuildMountainCedar(
	parent: Instance,
	name: string,
	localBase: Vector3,
	trunkH: number,
	trunkW: number,
	seed: number
): Model
	local rng = Random.new(seed)
	local cedar = Instance.new("Model")
	cedar.Name = name
	cedar.Parent = parent

	local leanX = rng:NextNumber(-0.8, 0.8)
	local leanZ = rng:NextNumber(-0.6, 0.6)
	local topLocal = localBase + Vector3.new(leanX, trunkH, leanZ)
	makeCylinderSegment(
		cedar,
		"Trunk",
		localBase + Vector3.new(0, -0.5, 0),
		topLocal,
		trunkW,
		C.CEDAR_TRUNK,
		Enum.Material.Wood,
		VillageMaterials.GetVariantName("BarkPine"),
		false,
		false
	)

	local tiers = {
		{ yFrac = 0.56, w = 12.2, h = 10.2, d = 11.4, yaw = 0, col = C.CEDAR_SHADOW },
		{ yFrac = 0.72, w = 10.0, h = 9.4, d = 9.4, yaw = math.rad(45), col = C.CEDAR_GREEN },
		{ yFrac = 0.86, w = 7.4, h = 8.4, d = 7.0, yaw = math.rad(90), col = C.PINE_GREEN },
		{ yFrac = 0.99, w = 4.6, h = 7.2, d = 4.4, yaw = math.rad(135), col = C.CEDAR_GREEN },
	}
	local baseYaw = rng:NextNumber(-0.25, 0.25)
	for i, tier in tiers do
		local tierCenter = localBase:Lerp(topLocal, tier.yFrac)
		local jitter = rng:NextNumber(0.92, 1.08)
		addSpireTier(
			cedar,
			`Spire_{i}`,
			tierCenter,
			tier.w * jitter,
			tier.h * jitter,
			tier.d * jitter,
			baseYaw + tier.yaw,
			rng:NextNumber(-0.05, 0.05),
			tier.col,
			false
		)
	end

	return cedar
end

-- Overlapping faceted conifer ridge peaks replacing giant rectangular slope canopy cubes.
function VillageFoliageBuilder.BuildSlopeCanopyCluster(
	parent: Instance,
	name: string,
	localPos: Vector3,
	width: number,
	height: number,
	color: Color3,
	seed: number
): Model
	local rng = Random.new(seed)
	local cluster = Instance.new("Model")
	cluster.Name = name
	cluster.Parent = parent

	local yaw1 = rng:NextNumber(0, math.pi * 2)
	local yaw2 = yaw1 + math.rad(rng:NextNumber(65, 115))
	makeWedge(
		cluster,
		"Peak_1",
		CFrame.new(v(localPos.X, localPos.Y, localPos.Z)) * CFrame.Angles(0, yaw1, 0),
		Vector3.new(width * 0.95, height, 20),
		color,
		Enum.Material.LeafyGrass,
		false,
		nil,
		false,
		false,
		false
	)
	makeWedge(
		cluster,
		"Peak_2",
		CFrame.new(
			v(
				localPos.X + rng:NextNumber(-4, 4),
				localPos.Y - 1.0,
				localPos.Z + rng:NextNumber(-2, 2)
			)
		) * CFrame.Angles(0, yaw2, 0),
		Vector3.new(width * 0.78, height * 0.9, 17),
		color,
		Enum.Material.LeafyGrass,
		false,
		nil,
		false,
		false,
		false
	)

	return cluster
end

export type RealisticTreeOptions = {
	scale: number?,
	seed: number?,
	castShadow: boolean?,
	isDistant: boolean?,
	sinkDepth: number?,
	variantIndex: number?,
	fallbackStyle: ("cedar" | "pine")?,
}

-- Canonical target height (studs) that matches normalized Tree_1 templates under ServerStorage.VillageAssets.RealisticTrees
local REALISTIC_TREE_CANONICAL_HEIGHT = 28.0

local function getRealisticTreeTemplates(isDistant: boolean): { Model }
	local assetsFolder = ServerStorage:FindFirstChild("VillageAssets")
	if assetsFolder == nil then
		return {}
	end
	local treesFolder: Instance? = nil
	if isDistant then
		treesFolder = assetsFolder:FindFirstChild("RealisticTreesFar")
	end
	if treesFolder == nil then
		treesFolder = assetsFolder:FindFirstChild("RealisticTrees")
	end
	if treesFolder == nil then
		return {}
	end
	local templates: { Model } = {}
	for _, child in treesFolder:GetChildren() do
		if child:IsA("Model") then
			table.insert(templates, child)
		end
	end
	table.sort(templates, function(a: Model, b: Model): boolean
		return a.Name < b.Name
	end)
	return templates
end

-- Clones a normalized evergreen conifer from ServerStorage.VillageAssets.RealisticTrees (asset 3256343670),
-- sinking its trunk base into sloped terrain, with safe fallback to procedural builders if assets are absent.
function VillageFoliageBuilder.BuildRealisticBackgroundTree(
	parent: Instance,
	name: string,
	localBase: Vector3,
	options: RealisticTreeOptions?
): Model
	local opts: RealisticTreeOptions = options or {}
	local seed = opts.seed or 1001
	local scale = opts.scale or 1.0
	local isDistant = opts.isDistant == true
	local castShadow = if isDistant then false else opts.castShadow == true
	local sinkDepth = if opts.sinkDepth ~= nil then opts.sinkDepth else 1.5
	local rng = Random.new(seed)

	local templates = getRealisticTreeTemplates(isDistant)
	if #templates == 0 then
		if opts.fallbackStyle == "pine" then
			return VillageFoliageBuilder.BuildSculptedPine(parent, name, localBase, scale, seed)
		end
		return VillageFoliageBuilder.BuildMountainCedar(
			parent,
			name,
			localBase,
			28 * scale,
			1.25 * scale,
			seed
		)
	end

	local chosenIdx = if opts.variantIndex ~= nil
		then ((opts.variantIndex - 1) % #templates) + 1
		else rng:NextInteger(1, #templates)
	local clone = templates[chosenIdx]:Clone()
	clone.Name = name

	-- Normalize scale against canonical height so arbitrary source heights stay proportional
	local currentScale = clone:GetScale()
	local _, rawSize = clone:GetBoundingBox()
	local heightRatio = if rawSize.Y > 0.1 then REALISTIC_TREE_CANONICAL_HEIGHT / rawSize.Y else 1.0
	local resolvedScale =
		math.max(0.05, currentScale * scale * heightRatio * rng:NextNumber(0.94, 1.06))
	clone:ScaleTo(resolvedScale)

	-- Ground trunk base sunk cleanly into sloped mountain ridges
	local yaw = rng:NextNumber(0, math.pi * 2)
	local tiltX = math.rad(rng:NextNumber(-3.0, 3.0))
	local tiltZ = math.rad(rng:NextNumber(-3.0, 3.0))
	local targetWorld = v(localBase.X, localBase.Y - sinkDepth, localBase.Z)
	clone:PivotTo(CFrame.new(targetWorld) * CFrame.Angles(tiltX, yaw, tiltZ))

	-- Slight cool conifer shade variation to avoid uniform repetition.
	-- CollisionFidelity and RenderFidelity are baked into the .rbxm templates at build time.
	local tintShift = rng:NextNumber(0.78, 1.14)
	for _, desc in clone:GetDescendants() do
		if desc:IsA("BasePart") then
			desc.Anchored = true
			desc.CanCollide = false
			desc.CanQuery = false
			desc.CanTouch = false
			desc.CastShadow = castShadow
			if desc:IsA("MeshPart") and tintShift ~= 1.0 then
				desc.Color = Color3.new(
					math.clamp(desc.Color.R * tintShift, 0, 1),
					math.clamp(desc.Color.G * tintShift, 0, 1),
					math.clamp(desc.Color.B * tintShift, 0, 1)
				)
			end
		end
	end

	clone.Parent = parent
	return clone
end

export type RealisticGrassOptions = {
	widthScale: number?,
	heightScale: number?,
	sinkDepth: number?,
	yawRad: number?,
	slopeNormal: Vector3?,
	seed: number?,
	color: Color3?,
}
export type LightGrassOptions = RealisticGrassOptions

local REALISTIC_GRASS_PALETTE: { Color3 } = {
	C.GRASS_PRIMARY,
	C.GRASS_BRIGHT,
	C.GRASS_ALT,
	C.WEED_OLIVE,
}

local function buildLightweightGrassCluster(
	parent: Instance,
	name: string,
	localBase: Vector3,
	widthScale: number,
	heightScale: number,
	sinkDepth: number,
	yawRad: number,
	slopeNormal: Vector3?,
	baseColor: Color3,
	seed: number
): Model
	local rng = Random.new(seed)
	local cluster = Instance.new("Model")
	cluster.Name = name
	cluster.Parent = parent

	local upVec = if slopeNormal ~= nil and slopeNormal.Magnitude > 0.01
		then slopeNormal.Unit
		else Vector3.yAxis
	local refRight = if math.abs(upVec:Dot(Vector3.xAxis)) < 0.95
		then Vector3.xAxis
		else Vector3.zAxis
	local tangentZ = refRight:Cross(upVec).Unit
	local tangentX = upVec:Cross(tangentZ).Unit
	local slopeRot = CFrame.fromMatrix(Vector3.zero, tangentX, upVec, tangentZ)

	local hue, sat, val = baseColor:ToHSV()
	local bladeThickness = math.clamp(0.18 * math.sqrt(math.max(0.25, widthScale)), 0.12, 0.34)
	local bladeHeight = math.clamp(0.95 * heightScale, 0.55, 1.85)
	local bladeLength = math.clamp(1.75 * widthScale, 0.75, 3.2)
	local baseWorld = v(localBase.X, localBase.Y, localBase.Z)
		+ upVec * (bladeHeight * 0.5 - sinkDepth)

	-- 3 crossed, fanned WedgePart blades (24 triangles total per cluster).
	for i = 1, 3 do
		local bladeYaw = yawRad + (i - 1) * (math.pi / 3) + rng:NextNumber(-0.18, 0.18)
		local pitch = math.rad(rng:NextNumber(-14, 14))
		local roll = math.rad(rng:NextNumber(-16, 16))
		local shade = math.clamp(val * rng:NextNumber(0.88, 1.12), 0, 1)
		local col = Color3.fromHSV(hue, sat, shade)
		local offsetX = rng:NextNumber(-0.14, 0.14) * widthScale
		local offsetZ = rng:NextNumber(-0.14, 0.14) * widthScale
		local localOffset = tangentX * offsetX + tangentZ * offsetZ
		local bladeH = bladeHeight * rng:NextNumber(0.85, 1.12)
		local bladeL = bladeLength * rng:NextNumber(0.88, 1.12)

		makeWedge(
			cluster,
			`Blade_{i}`,
			CFrame.new(baseWorld + localOffset) * slopeRot * CFrame.Angles(pitch, bladeYaw, roll),
			Vector3.new(bladeThickness, bladeH, bladeL),
			col,
			Enum.Material.Grass,
			false,
			nil,
			false,
			false,
			false
		)
	end

	return cluster
end

-- Lightweight grass cluster builder (replaces high-poly 11-MeshPart RealisticGrass scatter).
-- Preserves exported signature, slope alignment, height/width scaling, and palette tinting.
function VillageFoliageBuilder.BuildRealisticGrassPatch(
	parent: Instance,
	name: string,
	localBase: Vector3,
	options: RealisticGrassOptions?
): Instance
	local opts: RealisticGrassOptions = options or {}
	local seed = opts.seed or 2001
	local rng = Random.new(seed)
	local widthScale = opts.widthScale or rng:NextNumber(0.9, 1.4)
	local heightScale = opts.heightScale or rng:NextNumber(0.9, 1.4)
	local sinkDepth = if opts.sinkDepth ~= nil then opts.sinkDepth else 0.14
	local yaw = if opts.yawRad ~= nil then opts.yawRad else rng:NextNumber(0, math.pi * 2)
	local baseColor = opts.color
		or REALISTIC_GRASS_PALETTE[rng:NextInteger(1, #REALISTIC_GRASS_PALETTE)]

	return buildLightweightGrassCluster(
		parent,
		name,
		localBase,
		widthScale,
		heightScale,
		sinkDepth,
		yaw,
		opts.slopeNormal,
		baseColor,
		seed
	)
end

VillageFoliageBuilder.BuildLightGrassPatch = VillageFoliageBuilder.BuildRealisticGrassPatch

return table.freeze(VillageFoliageBuilder)
