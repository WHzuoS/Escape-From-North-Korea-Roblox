--!strict

local CollectionService = game:GetService("CollectionService")

local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local VillageMaterials = require(script.Parent:WaitForChild("VillageMaterials"))
local VillagePalette = require(script.Parent:WaitForChild("VillagePalette"))

local C = VillagePalette.Colors
local O = VillagePalette.O
local v = VillagePalette.v
local makeWedge = VillagePalette.makeWedge

-- Harvested ripple normal texture from Creator Store asset 2781687485 ("Realistic Water")
-- after auditing and stripping its 2 legacy 2019 scripts.
local WATER_RIPPLE_TEXTURE = "rbxasset://textures/water/normal_21.dds"

local WATER_SURFACE_Y = -0.85
local RIVERBED_Y = -4.2
local NORTH_DECK_EDGE_Z = 60.0
local SOUTH_DECK_EDGE_Z = 92.0
local BANK_SLOPE_RUN = 5.6
local UNDERWATER_TOE_INSET = 1.4
local FLOW_SPEED = 4.5
local CHANNEL_MIN_X = -240
local CHANNEL_MAX_X = 240
local SEGMENT_COUNT = 24

local VillageRiverBuilder = {}

VillageRiverBuilder.WATER_SURFACE_Y = WATER_SURFACE_Y
VillageRiverBuilder.NORTH_DECK_EDGE_Z = NORTH_DECK_EDGE_Z
VillageRiverBuilder.SOUTH_DECK_EDGE_Z = SOUTH_DECK_EDGE_Z

function VillageRiverBuilder.GetCenterZ(x: number): number
	return 76.0 + 1.8 * math.sin((x + 20) * 0.028)
end

function VillageRiverBuilder.GetWaterHalfWidth(x: number): number
	return 9.0 + 0.6 * math.cos(x * 0.04)
end

local function makeWhitewaterEmitter(
	parent: Instance,
	name: string,
	localPos: Vector3,
	size: Vector3,
	rate: number
)
	local host = GrayboxPrimitives.MakePart({
		name = name,
		position = v(localPos.X, localPos.Y, localPos.Z),
		size = size,
		transparency = 1,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "WhitewaterFoam"
	emitter:SetAttribute("VillageAmbientEmitter", true)
	emitter.Rate = rate
	emitter.Lifetime = NumberRange.new(0.7, 1.35)
	emitter.Speed = NumberRange.new(1.0, 2.6)
	emitter.SpreadAngle = Vector2.new(38, 22)
	emitter.Acceleration = Vector3.new(1.8, -0.4, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-40, 40)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.9),
		NumberSequenceKeypoint.new(1, 0.45),
	})
	emitter.Color = ColorSequence.new(C.RIVER_FOAM)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(0.4, 0.32),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Enabled = true
	emitter.Parent = host
end

local function addWarmLantern(
	parent: Instance,
	name: string,
	localPos: Vector3,
	brightness: number,
	range: number
): Part
	local lamp = GrayboxPrimitives.MakePart({
		name = name,
		position = v(localPos.X, localPos.Y, localPos.Z),
		size = Vector3.new(0.55, 0.85, 0.55),
		color = C.LANTERN_AMBER,
		material = Enum.Material.Neon,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Color = C.LANTERN_AMBER
	light.Brightness = brightness
	light.Range = range
	light.Parent = lamp
	return lamp
end

local function buildReedCluster(parent: Instance, name: string, localBase: Vector3, seed: number)
	local rng = Random.new(seed)
	local cluster = Instance.new("Model")
	cluster.Name = name
	cluster.Parent = parent

	local stalkCount = 5
	for i = 1, stalkCount do
		local ox = rng:NextNumber(-1.05, 1.05)
		local oz = rng:NextNumber(-0.85, 0.85)
		local h = rng:NextNumber(2.8, 4.6)
		local tiltX = math.rad(rng:NextNumber(-11, 11))
		local tiltZ = math.rad(rng:NextNumber(-11, 11))
		local stalkCF = CFrame.new(
			v(localBase.X + ox, localBase.Y + h * 0.5 - 0.3, localBase.Z + oz)
		) * CFrame.Angles(tiltX, rng:NextNumber(0, math.pi), tiltZ)
		GrayboxPrimitives.MakePart({
			name = `Reed_{i}`,
			cframe = stalkCF,
			size = Vector3.new(0.14, h, 0.14),
			color = if i % 2 == 0 then C.REED_STALK else C.WEED_OLIVE,
			material = Enum.Material.LeafyGrass,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = cluster,
		})
		if i <= 3 then
			GrayboxPrimitives.MakePart({
				name = `Cattail_{i}`,
				cframe = stalkCF * CFrame.new(0, h * 0.32, 0),
				size = Vector3.new(0.28, 0.78, 0.28),
				color = C.CATTAIL_HEAD,
				material = Enum.Material.Fabric,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = cluster,
			})
		end
	end
end

local function buildMossyBoulder(
	parent: Instance,
	name: string,
	localPos: Vector3,
	size: Vector3,
	seed: number,
	collidable: boolean
)
	local rng = Random.new(seed)
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local cf = CFrame.new(v(localPos.X, localPos.Y, localPos.Z))
		* CFrame.Angles(
			math.rad(rng:NextNumber(-8, 8)),
			rng:NextNumber(0, math.pi * 2),
			math.rad(rng:NextNumber(-8, 8))
		)
	local rock = GrayboxPrimitives.MakePart({
		name = name,
		cframe = cf,
		size = size,
		color = if seed % 2 == 0 then C.STONE_MID else C.RIVER_RIPRAP,
		material = Enum.Material.Rock,
		materialVariant = stoneVar,
		canCollide = collidable,
		canQuery = collidable,
		canTouch = collidable,
		castShadow = collidable,
		parent = parent,
	})
	local rockMesh = Instance.new("SpecialMesh")
	rockMesh.MeshType = Enum.MeshType.Sphere
	rockMesh.Scale = Vector3.new(1.05, 0.92, 1.0)
	rockMesh.Parent = rock

	local moss = GrayboxPrimitives.MakePart({
		name = `{name}_Moss`,
		cframe = cf * CFrame.new(0, size.Y * 0.28, 0),
		size = Vector3.new(size.X * 0.78, size.Y * 0.38, size.Z * 0.76),
		color = C.MOSS_DARK,
		material = Enum.Material.LeafyGrass,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})
	local mossMesh = Instance.new("SpecialMesh")
	mossMesh.MeshType = Enum.MeshType.Sphere
	mossMesh.Parent = moss
end

local function buildRiverChannelAndWater(parent: Instance)
	local channel = Instance.new("Model")
	channel.Name = "RiverChannel"
	channel.Parent = parent

	local waterGroup = Instance.new("Model")
	waterGroup.Name = "RiverWaterLayers"
	waterGroup.Parent = parent

	local foamGroup = Instance.new("Model")
	foamGroup.Name = "RiverWhitewater"
	foamGroup.Parent = parent

	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local segDx = (CHANNEL_MAX_X - CHANNEL_MIN_X) / SEGMENT_COUNT
	local overlapLen = 2.6

	for i = 0, SEGMENT_COUNT - 1 do
		local x0 = CHANNEL_MIN_X + i * segDx
		local x1 = x0 + segDx
		local midX = (x0 + x1) * 0.5
		local z0 = VillageRiverBuilder.GetCenterZ(x0)
		local z1 = VillageRiverBuilder.GetCenterZ(x1)
		local midZ = (z0 + z1) * 0.5
		local waterHalf = VillageRiverBuilder.GetWaterHalfWidth(midX)
		local segWidth = waterHalf * 2.0

		local tangent = Vector3.new(x1 - x0, 0, z1 - z0)
		local segLen = tangent.Magnitude
		local unitFlow = tangent.Unit
		-- Local -Z points downstream (+X tangent); local +X points South (+Z)
		local segCF = CFrame.lookAt(v(midX, 0, midZ), v(x1, 0, z1))
		local bedLen = segLen + overlapLen

		-- 1. Cobblestone riverbed (walkable if player wades down)
		local bedDepthY = if i % 2 == 0 then RIVERBED_Y else RIVERBED_Y - 0.35
		GrayboxPrimitives.MakePart({
			name = `Riverbed_{i}`,
			cframe = segCF * CFrame.new(0, bedDepthY - 0.65, 0),
			size = Vector3.new(segWidth + 1.2, 1.3, bedLen),
			color = C.RIVER_BED,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			canCollide = true,
			parent = channel,
		})

		-- Subtle mossy silt patches on riverbed
		if i % 2 == 1 then
			GrayboxPrimitives.MakePart({
				name = `RiverSilt_{i}`,
				cframe = segCF
					* CFrame.new((if i % 4 == 1 then -2.2 else 2.0), bedDepthY + 0.04, 0),
				size = Vector3.new(segWidth * 0.42, 0.08, segLen * 0.72),
				color = C.RIVER_SILT,
				material = Enum.Material.LeafyGrass,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = channel,
			})
		end

		-- 2. Walkable sloped riprap banks (local -X = North, local +X = South)
		-- WedgePart low edge is at local -Z, high vertical face at local +Z.
		local toeOffset = waterHalf - UNDERWATER_TOE_INSET
		local slopeCenterOffset = toeOffset + BANK_SLOPE_RUN * 0.5
		local lipOffset = toeOffset + BANK_SLOPE_RUN
		local bankRise = 0.0 - RIVERBED_Y

		-- North riprap bank: rises toward local -X (yaw = -90 deg maps local +Z to parent -X, away from water)
		makeWedge(
			channel,
			`BankSlope_N_{i}`,
			segCF
				* CFrame.new(-slopeCenterOffset, RIVERBED_Y + bankRise * 0.5, 0)
				* CFrame.Angles(0, math.rad(-90), 0),
			Vector3.new(bedLen, bankRise, BANK_SLOPE_RUN),
			C.RIVER_RIPRAP,
			Enum.Material.Cobblestone,
			true,
			stoneVar,
			true,
			true,
			true
		)
		-- South riprap bank: rises toward local +X (yaw = +90 deg maps local +Z to parent +X, away from water)
		makeWedge(
			channel,
			`BankSlope_S_{i}`,
			segCF
				* CFrame.new(slopeCenterOffset, RIVERBED_Y + bankRise * 0.5, 0)
				* CFrame.Angles(0, math.rad(90), 0),
			Vector3.new(bedLen, bankRise, BANK_SLOPE_RUN),
			C.RIVER_RIPRAP,
			Enum.Material.Cobblestone,
			true,
			stoneVar,
			true,
			true,
			true
		)

		-- 3. Contoured grass aprons bridging bank lips cleanly to ValleyFloor_North (Z=60) & ValleyFloor_South (Z=92)
		local northLipZ = midZ - lipOffset
		local northApronDepth = math.max(0.8, northLipZ - NORTH_DECK_EDGE_Z + 1.2)
		local northApronCenterZ = NORTH_DECK_EDGE_Z + northApronDepth * 0.5 - 0.6
		GrayboxPrimitives.MakePart({
			name = `BankApron_N_{i}`,
			position = v(midX, -2.1, northApronCenterZ),
			size = Vector3.new(segDx + 2.4, 4.2, northApronDepth),
			color = if midX >= -10 and midX <= 105 then C.GRASS_BRIGHT else C.GRASS_PRIMARY,
			material = Enum.Material.Grass,
			parent = channel,
		})

		local southLipZ = midZ + lipOffset
		local southApronDepth = math.max(0.8, SOUTH_DECK_EDGE_Z - southLipZ + 1.2)
		local southApronCenterZ = southLipZ + southApronDepth * 0.5 - 0.6
		GrayboxPrimitives.MakePart({
			name = `BankApron_S_{i}`,
			position = v(midX, -2.1, southApronCenterZ),
			size = Vector3.new(segDx + 2.4, 4.2, southApronDepth),
			color = if midX >= -20 and midX <= 110 then C.GRASS_BRIGHT else C.GRASS_PRIMARY,
			material = Enum.Material.Grass,
			parent = channel,
		})

		-- 4. Multi-layer Realistic Water rig (styled after asset 2781687485)
		-- Use tight overlap (0.08) so semi-transparent water segments do not double-darken at seams.
		-- Widen water layers so shoreline meets the sloped cobblestone riprap seamlessly (at Y = -0.85,
		-- BankSlope surface is at waterHalf + 3.07) and RiverVolume sides tuck cleanly inside the banks.
		local waterLen = segLen + 0.08
		-- 4a. Deep slate-teal attenuation volume (Y = -4.0 .. -0.90)
		local volumeHeight = 3.1
		local volume = GrayboxPrimitives.MakePart({
			name = `RiverVolume_{i}`,
			cframe = segCF * CFrame.new(0, -0.90 - volumeHeight * 0.5, 0),
			size = Vector3.new(segWidth + 5.6, volumeHeight, waterLen),
			color = C.RIVER_DEEP,
			material = Enum.Material.SmoothPlastic,
			transparency = 0.24,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = waterGroup,
		})
		if x1 >= -112 and x0 <= 112 then
			CollectionService:AddTag(volume, "VillageRiverWater")
			volume:SetAttribute("FlowDirX", unitFlow.X)
			volume:SetAttribute("FlowDirZ", unitFlow.Z)
			volume:SetAttribute("FlowSpeed", FLOW_SPEED)
			volume:SetAttribute("SurfaceY", O.Y + WATER_SURFACE_Y)
		end

		-- 4b. Primary flowing surface layer (top strictly at Y = -0.85)
		local surface = GrayboxPrimitives.MakePart({
			name = `RiverSurface_{i}`,
			cframe = segCF * CFrame.new(0, WATER_SURFACE_Y - 0.025, 0),
			size = Vector3.new(segWidth + 6.4, 0.05, waterLen),
			color = C.RIVER_SURFACE,
			material = Enum.Material.SmoothPlastic,
			transparency = 0.26,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = waterGroup,
		})
		surface.Reflectance = 0.24

		local primaryTex = Instance.new("Texture")
		primaryTex.Name = "PrimaryRipple"
		primaryTex.Face = Enum.NormalId.Top
		primaryTex.Texture = WATER_RIPPLE_TEXTURE
		primaryTex.Color3 = Color3.fromRGB(132, 168, 192)
		primaryTex.Transparency = 0.68
		primaryTex.StudsPerTileU = 11
		primaryTex.StudsPerTileV = 11
		primaryTex:SetAttribute("RiverScrollTexture", true)
		primaryTex:SetAttribute("ScrollSpeedU", 0.35)
		primaryTex:SetAttribute("ScrollSpeedV", 3.4)
		primaryTex.Parent = surface

		-- 4c. Secondary cross-ripple overlay (ultra-thin layer at Y = -0.82)
		local overlay = GrayboxPrimitives.MakePart({
			name = `RiverOverlay_{i}`,
			cframe = segCF * CFrame.new(0, WATER_SURFACE_Y + 0.03, 0),
			size = Vector3.new(segWidth + 6.2, 0.02, waterLen),
			transparency = 1,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = waterGroup,
		})
		local crossTex = Instance.new("Texture")
		crossTex.Name = "CrossRipple"
		crossTex.Face = Enum.NormalId.Top
		crossTex.Texture = WATER_RIPPLE_TEXTURE
		crossTex.Color3 = Color3.fromRGB(186, 210, 224)
		crossTex.Transparency = 0.78
		crossTex.StudsPerTileU = 16
		crossTex.StudsPerTileV = 13
		crossTex:SetAttribute("RiverScrollTexture", true)
		crossTex:SetAttribute("ScrollSpeedU", -0.55)
		crossTex:SetAttribute("ScrollSpeedV", 2.15)
		crossTex.Parent = overlay
	end

	-- 5. Mid-stream mossy boulders with gentle downstream whitewater foam emitters
	local riverBoulderSpecs = {
		{ x = -84, dz = -1.6, size = Vector3.new(3.6, 2.8, 3.0) },
		{ x = -68, dz = 2.4, size = Vector3.new(2.8, 2.4, 2.5) },
		{ x = -32, dz = -2.2, size = Vector3.new(3.2, 2.6, 2.8) },
		{ x = -22, dz = 3.1, size = Vector3.new(2.5, 2.2, 2.3) },
		{ x = -2, dz = -1.4, size = Vector3.new(3.8, 2.9, 3.1) },
		{ x = 14, dz = 2.2, size = Vector3.new(2.9, 2.5, 2.4) },
		{ x = 36, dz = -1.8, size = Vector3.new(3.4, 2.7, 2.9) },
		{ x = 48, dz = 2.8, size = Vector3.new(2.6, 2.3, 2.2) },
		{ x = 78, dz = -1.2, size = Vector3.new(3.5, 2.8, 2.7) },
		{ x = 94, dz = 2.0, size = Vector3.new(2.9, 2.4, 2.6) },
	}
	for i, b in riverBoulderSpecs do
		local bz = VillageRiverBuilder.GetCenterZ(b.x) + b.dz
		buildMossyBoulder(
			channel,
			`RiverBoulder_{i}`,
			Vector3.new(b.x, RIVERBED_Y + b.size.Y * 0.48 + 0.9, bz),
			b.size,
			1500 + i * 17,
			false
		)
		if i % 2 == 1 then
			makeWhitewaterEmitter(
				foamGroup,
				`BoulderFoam_{i}`,
				Vector3.new(b.x + b.size.X * 0.35, WATER_SURFACE_Y + 0.08, bz),
				Vector3.new(1.6, 0.2, b.size.Z * 0.8),
				4
			)
		end
	end
end

local function buildDeckSpan(
	parent: Instance,
	name: string,
	startPos: Vector3,
	endPos: Vector3,
	width: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	materialVariant: string?
): CFrame
	local mid = (startPos + endPos) * 0.5
	local len = (endPos - startPos).Magnitude
	local lookCF = CFrame.lookAt(v(mid.X, mid.Y, mid.Z), v(endPos.X, endPos.Y, endPos.Z))
	GrayboxPrimitives.MakePart({
		name = name,
		cframe = lookCF * CFrame.new(0, -thickness * 0.5, 0),
		size = Vector3.new(width, thickness, len + 0.55),
		color = color,
		material = material,
		materialVariant = materialVariant,
		canCollide = true,
		parent = parent,
	})
	return lookCF
end

local function buildVillageRiverBridge(parent: Instance)
	local bridge = Instance.new("Model")
	bridge.Name = "VillageRiverBridge"
	bridge.Parent = parent

	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")

	-- Connects CurvingMacadamRoad south approach (-53.5, 0.15, 84.5) to north road (-43.5, 0.45, 64.5)
	local p0 = Vector3.new(-53.5, 0.15, 84.5)
	local p1 = Vector3.new(-50.2, 1.35, 77.8)
	local p2 = Vector3.new(-46.8, 1.35, 71.2)
	local p3 = Vector3.new(-43.5, 0.45, 64.5)
	local width = 11.4

	-- Stone abutments grounding bridge ends into banks
	for idx, endPt in { p0, p3 } do
		local yawDir = if idx == 1 then p1 else p2
		local abutCF = CFrame.lookAt(v(endPt.X, -2.5, endPt.Z), v(yawDir.X, -2.5, yawDir.Z))
		GrayboxPrimitives.MakePart({
			name = `BridgeAbutment_{idx}`,
			cframe = abutCF,
			size = Vector3.new(width + 1.8, 5.4, 3.2),
			color = C.STONE_MID,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			parent = bridge,
		})
	end

	-- Two stone river piers with upstream cutwaters + whitewater emitters
	for idx, pierPt in { p1, p2 } do
		local dirNext = if idx == 1 then p2 else p3
		local pierCF = CFrame.lookAt(v(pierPt.X, -2.2, pierPt.Z), v(dirNext.X, -2.2, dirNext.Z))
		GrayboxPrimitives.MakePart({
			name = `BridgePier_{idx}`,
			cframe = pierCF,
			size = Vector3.new(width + 1.2, 6.4, 2.2),
			color = C.STONE_DARK,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			parent = bridge,
		})
		GrayboxPrimitives.MakePart({
			name = `BridgeCutwater_{idx}`,
			cframe = pierCF
				* CFrame.new(-(width * 0.5 + 0.9), -0.6, 0)
				* CFrame.Angles(0, math.rad(45), 0),
			size = Vector3.new(1.8, 4.4, 1.8),
			color = C.STONE_MID,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			parent = bridge,
		})
		makeWhitewaterEmitter(
			bridge,
			`PierFoam_{idx}`,
			Vector3.new(pierPt.X - 6.2, WATER_SURFACE_Y + 0.12, pierPt.Z),
			Vector3.new(1.6, 0.2, 2.2),
			4
		)
	end

	-- Smooth 3-segment arched timber deck (slopes <= 9 degrees, zero snagging)
	local pts = { p0, p1, p2, p3 }
	for s = 1, 3 do
		local a = pts[s]
		local b = pts[s + 1]
		local spanCF = buildDeckSpan(
			bridge,
			`BridgeDeck_{s}`,
			a,
			b,
			width,
			0.75,
			C.TIMBER_MID,
			Enum.Material.WoodPlanks,
			woodVar
		)
		local spanLen = (b - a).Magnitude
		for _, side in { -1, 1 } do
			-- Timber edge curb & guardrails
			GrayboxPrimitives.MakePart({
				name = `BridgeCurb_{s}_{side}`,
				cframe = spanCF * CFrame.new(side * (width * 0.5 - 0.35), 0.26, 0),
				size = Vector3.new(0.7, 0.52, spanLen + 0.3),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = bridge,
			})
			GrayboxPrimitives.MakePart({
				name = `BridgeRailTop_{s}_{side}`,
				cframe = spanCF * CFrame.new(side * (width * 0.5 - 0.28), 2.75, 0),
				size = Vector3.new(0.32, 0.32, spanLen + 0.4),
				color = C.TIMBER_LIGHT,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = bridge,
			})
			GrayboxPrimitives.MakePart({
				name = `BridgeRailMid_{s}_{side}`,
				cframe = spanCF * CFrame.new(side * (width * 0.5 - 0.28), 1.55, 0),
				size = Vector3.new(0.24, 0.24, spanLen + 0.3),
				color = C.TIMBER_MID,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				canCollide = false,
				parent = bridge,
			})
		end
	end

	-- Guardrail posts + 2 warm hanging bridge lanterns
	local bridgeDir = (p3 - p0).Unit
	local rightVec = bridgeDir:Cross(Vector3.new(0, 1, 0)).Unit
	for idx, pt in pts do
		for _, side in { -1, 1 } do
			local postPos = pt + rightVec * (side * (width * 0.5 - 0.28))
			local isLanternPost = (idx == 2 and side == 1) or (idx == 3 and side == -1)
			local postH = if isLanternPost then 6.2 else 3.2
			GrayboxPrimitives.MakePart({
				name = `BridgePost_{idx}_{side}`,
				position = v(postPos.X, postPos.Y + postH * 0.5, postPos.Z),
				size = Vector3.new(0.55, postH, 0.55),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = bridge,
			})
			if isLanternPost then
				local armOffset = -rightVec * side * 0.85
				GrayboxPrimitives.MakePart({
					name = `BridgeLanternArm_{idx}`,
					position = v(
						postPos.X + armOffset.X * 0.5,
						postPos.Y + 5.7,
						postPos.Z + armOffset.Z * 0.5
					),
					size = Vector3.new(1.1, 0.24, 0.24),
					color = C.IRON_DARK,
					material = Enum.Material.Metal,
					canCollide = false,
					parent = bridge,
				})
				addWarmLantern(
					bridge,
					`BridgeLantern_{idx}`,
					Vector3.new(postPos.X + armOffset.X, postPos.Y + 4.95, postPos.Z + armOffset.Z),
					1.15,
					20
				)
			end
		end
	end
end

local function buildEastFootbridge(parent: Instance)
	local footbridge = Instance.new("Model")
	footbridge.Name = "VillageEastFootbridge"
	footbridge.Parent = parent

	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local fx = 62.0
	local width = 5.6

	-- Aligned directly with Stair_MeadowToMidRight (X = 62, bottom Z = 63.8)
	local p0 = Vector3.new(fx, 0.05, 63.8)
	local p1 = Vector3.new(fx, 0.85, 72.0)
	local p2 = Vector3.new(fx, 0.85, 83.0)
	local p3 = Vector3.new(fx, 0.05, 90.5)
	local pts = { p0, p1, p2, p3 }

	for s = 1, 3 do
		buildDeckSpan(
			footbridge,
			`FootbridgeDeck_{s}`,
			pts[s],
			pts[s + 1],
			width,
			0.55,
			C.TIMBER_LIGHT,
			Enum.Material.WoodPlanks,
			woodVar
		)
	end

	-- Low mossy boulder piers supporting mid-span
	for idx, pierZ in { 72.0, 83.0 } do
		GrayboxPrimitives.MakePart({
			name = `FootbridgePier_{idx}`,
			position = v(fx, -2.1, pierZ),
			size = Vector3.new(width + 0.8, 5.4, 2.1),
			color = C.STONE_MID,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			parent = footbridge,
		})
	end

	-- Rustic West-side posts & rope handrail (keeps East view open)
	local railX = fx - width * 0.5 + 0.25
	for idx, pt in pts do
		GrayboxPrimitives.MakePart({
			name = `FootbridgePost_{idx}`,
			position = v(railX, pt.Y + 1.55, pt.Z),
			size = Vector3.new(0.36, 3.1, 0.36),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			materialVariant = woodVar,
			parent = footbridge,
		})
	end
	for s = 1, 3 do
		local a = Vector3.new(railX, pts[s].Y + 2.65, pts[s].Z)
		local b = Vector3.new(railX, pts[s + 1].Y + 2.65, pts[s + 1].Z)
		buildDeckSpan(
			footbridge,
			`FootbridgeRope_{s}`,
			a,
			b,
			0.18,
			0.18,
			C.TIMBER_POLE,
			Enum.Material.Fabric,
			nil
		)
	end
end

local function buildIrrigationSpillway(parent: Instance)
	local spillway = Instance.new("Model")
	spillway.Name = "IrrigationSpillway"
	spillway.Parent = parent

	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local sx = 26.0
	local steps = {
		{ z = 60.0, y = 0.05, len = 2.6 },
		{ z = 62.6, y = -0.15, len = 2.6 },
		{ z = 65.2, y = -0.45, len = 2.8 },
		{ z = 67.8, y = -0.78, len = 2.8 },
	}
	for i, st in steps do
		GrayboxPrimitives.MakePart({
			name = `SpillwayBed_{i}`,
			position = v(sx, st.y - 0.35, st.z),
			size = Vector3.new(3.2, 0.7, st.len),
			color = C.STONE_DARK,
			material = Enum.Material.Cobblestone,
			materialVariant = stoneVar,
			parent = spillway,
		})
		for _, side in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `SpillwayCurb_{i}_{side}`,
				position = v(sx + side * 1.65, st.y + 0.15, st.z),
				size = Vector3.new(0.65, 0.7, st.len + 0.2),
				color = C.STONE_MID,
				material = Enum.Material.Cobblestone,
				materialVariant = stoneVar,
				parent = spillway,
			})
		end
		GrayboxPrimitives.MakePart({
			name = `SpillwayWater_{i}`,
			position = v(sx, st.y + 0.06, st.z),
			size = Vector3.new(2.2, 0.12, st.len + 0.1),
			color = C.RIVER_SURFACE,
			material = Enum.Material.SmoothPlastic,
			transparency = 0.28,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = spillway,
		})
	end
	makeWhitewaterEmitter(
		spillway,
		"SpillwayOutfallSplash",
		Vector3.new(sx, WATER_SURFACE_Y + 0.2, 68.8),
		Vector3.new(2.2, 0.3, 1.0),
		6
	)
end

local function buildRiverDock(parent: Instance)
	local dock = Instance.new("Model")
	dock.Name = "VillageRiverDock"
	dock.Parent = parent

	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local dx = -14.0
	local dockY = 0.25
	local startZ = 63.0
	local endZ = 72.5
	local width = 7.4
	local length = endZ - startZ
	local midZ = (startZ + endZ) * 0.5

	-- Walkable plank deck
	GrayboxPrimitives.MakePart({
		name = "DockDeck",
		position = v(dx, dockY - 0.18, midZ),
		size = Vector3.new(width, 0.36, length),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = dock,
	})
	-- Subtle moss strip near waterline edge
	GrayboxPrimitives.MakePart({
		name = "DockMoss",
		position = v(dx + 1.8, dockY + 0.01, endZ - 0.8),
		size = Vector3.new(2.6, 0.04, 1.1),
		color = C.MOSS_DARK,
		material = Enum.Material.LeafyGrass,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = dock,
	})

	-- 4 mossy timber pilings driven down into the riverbed
	for _, xSide in { -1, 1 } do
		for _, zPos in { 65.5, 71.8 } do
			local isLanternPost = (xSide == 1 and zPos == 71.8)
			local topY = if isLanternPost then 4.8 else 1.5
			local botY = -5.0
			local h = topY - botY
			GrayboxPrimitives.MakePart({
				name = `DockPiling_{xSide}_{zPos}`,
				position = v(dx + xSide * (width * 0.5 - 0.4), botY + h * 0.5, zPos),
				size = Vector3.new(0.65, h, 0.65),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = dock,
			})
		end
	end

	-- Dockside wooden wash bucket & coil of rope
	GrayboxPrimitives.MakePart({
		name = "DockBucket",
		cframe = CFrame.new(v(dx - 2.3, dockY + 0.55, 70.6)) * CFrame.Angles(0, 0, math.rad(90)),
		size = Vector3.new(1.1, 1.0, 1.0),
		shape = Enum.PartType.Cylinder,
		color = C.TIMBER_LIGHT,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		canCollide = false,
		parent = dock,
	})
	GrayboxPrimitives.MakePart({
		name = "DockRopeCoil",
		cframe = CFrame.new(v(dx + 2.0, dockY + 0.14, 67.2)) * CFrame.Angles(0, 0, math.rad(90)),
		size = Vector3.new(0.28, 1.4, 1.4),
		shape = Enum.PartType.Cylinder,
		color = C.TIMBER_POLE,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = dock,
	})

	-- Warm amber dockside lantern post contrasting against gray sky & slate river
	addWarmLantern(dock, "DockLantern", Vector3.new(dx + width * 0.5 - 0.4, 5.25, 71.8), 1.05, 19)
end

local function buildRiverfrontDressing(parent: Instance)
	local dressing = Instance.new("Model")
	dressing.Name = "RiverfrontDressing"
	dressing.Parent = parent

	-- Reeds & cattails lining both north and south shorelines (skipping bridge, dock & footbridge)
	local reedSpots = {
		{ x = -94, side = -1 },
		{ x = -80, side = 1 },
		{ x = -72, side = -1 },
		{ x = -64, side = 1 },
		{ x = -34, side = -1 },
		{ x = -30, side = 1 },
		{ x = -23, side = -1 },
		{ x = -6, side = 1 },
		{ x = -4, side = -1 },
		{ x = 8, side = -1 },
		{ x = 16, side = 1 },
		{ x = 35, side = -1 },
		{ x = 42, side = 1 },
		{ x = 50, side = -1 },
		{ x = 74, side = -1 },
		{ x = 78, side = 1 },
		{ x = 88, side = -1 },
		{ x = 94, side = 1 },
	}
	for i, spot in reedSpots do
		local cz = VillageRiverBuilder.GetCenterZ(spot.x)
		local hw = VillageRiverBuilder.GetWaterHalfWidth(spot.x)
		local rz = cz + spot.side * (hw - 0.35)
		buildReedCluster(
			dressing,
			`ReedCluster_{i}`,
			Vector3.new(spot.x, WATER_SURFACE_Y - 0.1, rz),
			1800 + i * 29
		)
	end

	-- Mossy bank boulders framing shoreline bends
	local bankBoulders = {
		{ x = -86, side = 1, s = Vector3.new(3.4, 2.2, 2.8) },
		{ x = -62, side = -1, s = Vector3.new(2.8, 1.9, 2.4) },
		{ x = -28, side = -1, s = Vector3.new(3.2, 2.1, 2.6) },
		{ x = -18, side = 1, s = Vector3.new(3.6, 2.3, 3.0) },
		{ x = 4, side = 1, s = Vector3.new(3.0, 2.0, 2.5) },
		{ x = 20, side = -1, s = Vector3.new(2.9, 2.0, 2.3) },
		{ x = 44, side = 1, s = Vector3.new(3.4, 2.2, 2.7) },
		{ x = 54, side = -1, s = Vector3.new(2.7, 1.8, 2.2) },
		{ x = 72, side = 1, s = Vector3.new(3.3, 2.1, 2.6) },
		{ x = 86, side = -1, s = Vector3.new(3.1, 2.0, 2.5) },
	}
	for i, b in bankBoulders do
		local cz = VillageRiverBuilder.GetCenterZ(b.x)
		local hw = VillageRiverBuilder.GetWaterHalfWidth(b.x)
		local bz = cz + b.side * (hw + 1.45)
		buildMossyBoulder(
			dressing,
			`BankBoulder_{i}`,
			Vector3.new(b.x, -0.35, bz),
			b.s,
			1950 + i * 19,
			true
		)
	end
end

function VillageRiverBuilder.Build(parent: Instance): Model
	local river = Instance.new("Model")
	river.Name = "VillageRiver"
	river.Parent = parent

	buildRiverChannelAndWater(river)
	buildVillageRiverBridge(river)
	buildEastFootbridge(river)
	buildIrrigationSpillway(river)
	buildRiverDock(river)
	buildRiverfrontDressing(river)

	return river
end

return table.freeze(VillageRiverBuilder)
