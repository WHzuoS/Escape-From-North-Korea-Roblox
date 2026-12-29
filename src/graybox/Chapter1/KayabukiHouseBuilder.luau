--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local VillageFoliageBuilder = require(script.Parent:WaitForChild("VillageFoliageBuilder"))
local VillageMaterials = require(script.Parent:WaitForChild("VillageMaterials"))
local VillagePalette = require(script.Parent:WaitForChild("VillagePalette"))

local C = VillagePalette.Colors
local CHAPTER_NAME = VillagePalette.CHAPTER_NAME
local v = VillagePalette.v
local makeWedge = VillagePalette.makeWedge

export type WearLevel = "moderate" | "heavy" | "dilapidated"
export type RoofPatchStyle = "none" | "tin" | "tarp"

export type RoofOptions = {
	hollowInterior: boolean?,
	thatchTone: Color3?,
	eaveOverhangZ: number?,
	eaveOverhangX: number?,
	ridgePegCount: number?,
	wearLevel: WearLevel?,
	seed: number?,
	roofPatchStyle: RoofPatchStyle?,
	addChimney: boolean?,
	chimneySmoke: boolean?,
	chimneyOffset: Vector2?,
}

export type NeighborHouseConfig = {
	name: string,
	localPos: Vector3,
	yawDegrees: number,
	width: number,
	length: number,
	withPorch: boolean?,
	thatchTone: Color3?,
	wearLevel: WearLevel?,
	seed: number?,
	roofPatchStyle: RoofPatchStyle?,
	addChimney: boolean?,
}

local KayabukiHouseBuilder = {}

local function wearIntensity(wear: WearLevel): number
	if wear == "dilapidated" then
		return 1.0
	elseif wear == "heavy" then
		return 0.65
	end
	return 0.35
end

local function storeSolidAndGhost(part: BasePart)
	part:SetAttribute("SolidColor", part.Color)
	part:SetAttribute("SolidMaterial", part.Material.Name)
	part:SetAttribute("SolidTransparency", part.Transparency)
	part:SetAttribute("SolidCanCollide", part.CanCollide)

	part.Color = C.GHOST_COLOR
	part.Material = Enum.Material.Neon
	part.Transparency = 0.78
	part.CanCollide = false
	part.CastShadow = false
end

-- Builds a symmetric trapezoidal sloped slab inside `planeCF`.
-- Local X = horizontal width, local Y = normal (thickness), local Z = downslope (-len/2 top -> +len/2 bottom).
local function buildTrapezoidSlope(
	parent: Instance,
	namePrefix: string,
	planeCF: CFrame,
	slopeLen: number,
	topWidth: number,
	botWidth: number,
	thickness: number,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean,
	materialVariant: string?
)
	local clampedTop = math.max(0.2, math.min(topWidth, botWidth))
	local wingW = (botWidth - clampedTop) * 0.5

	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Center`,
		cframe = planeCF,
		size = Vector3.new(clampedTop, thickness, slopeLen),
		color = color,
		material = material,
		materialVariant = materialVariant,
		canCollide = canCollide,
		parent = parent,
	})

	if wingW > 0.1 then
		-- Left wing (-X): rotate +90 deg around Z so wedge tapers to 0 at z = -slopeLen/2
		makeWedge(
			parent,
			`{namePrefix}_WingL`,
			planeCF
				* CFrame.new(-(clampedTop + wingW) * 0.5, 0, 0)
				* CFrame.Angles(0, 0, math.rad(90)),
			Vector3.new(thickness, wingW, slopeLen),
			color,
			material,
			canCollide,
			materialVariant
		)
		-- Right wing (+X): rotate -90 deg around Z so wedge tapers to 0 at z = -slopeLen/2
		makeWedge(
			parent,
			`{namePrefix}_WingR`,
			planeCF
				* CFrame.new((clampedTop + wingW) * 0.5, 0, 0)
				* CFrame.Angles(0, 0, math.rad(-90)),
			Vector3.new(thickness, wingW, slopeLen),
			color,
			material,
			canCollide,
			materialVariant
		)
	end
end

-- Builds a weathered shoji wood-lattice window with yellowed paper, patches, tears, and optional boarding.
-- Local -Z is inside, local +Z is outside (facing outward).
local function buildShojiWindow(
	parent: Instance,
	namePrefix: string,
	cf: CFrame,
	width: number,
	height: number,
	wearLevel: WearLevel?,
	rng: Random?,
	allowBoardUp: boolean?
)
	local wear: WearLevel = wearLevel or "moderate"
	local gen = rng or Random.new(17)
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local paperColor = if wear == "dilapidated" then C.SHOJI_PAPER else C.SHOJI_AGED

	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Backing`,
		cframe = cf,
		size = Vector3.new(width, height, 0.18),
		color = paperColor,
		material = Enum.Material.Fabric,
		canCollide = false,
		parent = parent,
	})
	-- Outer frame rails
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_TopRail`,
		cframe = cf * CFrame.new(0, height * 0.5 - 0.14, 0.12),
		size = Vector3.new(width + 0.3, 0.28, 0.24),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		materialVariant = woodVar,
		canCollide = false,
		parent = parent,
	})
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_BotSill`,
		cframe = cf * CFrame.new(0, -height * 0.5 + 0.14, 0.16),
		size = Vector3.new(width + 0.45, 0.32, 0.36),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		materialVariant = woodVar,
		canCollide = false,
		parent = parent,
	})
	-- Vertical mullions (one slightly crooked on heavy/dilapidated)
	local vCols = math.max(2, math.floor(width / 1.4))
	local tiltIdx = if wear ~= "moderate" then gen:NextInteger(1, vCols - 1) else -1
	for i = 0, vCols do
		local lx = -width * 0.5 + (width * i) / vCols
		local tilt = if i == tiltIdx then math.rad(gen:NextNumber(-5.5, 5.5)) else 0
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_MullionV_{i}`,
			cframe = cf * CFrame.new(lx, 0, 0.1) * CFrame.Angles(0, 0, tilt),
			size = Vector3.new(0.18, height, 0.14),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			canCollide = false,
			parent = parent,
		})
	end
	-- Horizontal muntin bar
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_MullionH`,
		cframe = cf * CFrame.new(0, 0, 0.1),
		size = Vector3.new(width, 0.16, 0.14),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		canCollide = false,
		parent = parent,
	})

	-- Contrasting patched paper square pasted over a worn cell
	local cellW = width / vCols
	local patchCol = gen:NextInteger(0, vCols - 1)
	local patchX = -width * 0.5 + (patchCol + 0.5) * cellW
	local patchY = (if gen:NextNumber() > 0.5 then 0.25 else -0.25) * height
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Patch`,
		cframe = cf
			* CFrame.new(patchX, patchY, 0.105)
			* CFrame.Angles(0, 0, math.rad(gen:NextNumber(-6, 6))),
		size = Vector3.new(cellW * 0.72, height * 0.3, 0.04),
		color = C.SHOJI_PATCH,
		material = Enum.Material.Fabric,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})

	-- Torn / dark cell hole on heavy/dilapidated windows
	if wear == "heavy" or wear == "dilapidated" then
		local tearCol = (patchCol + 1) % vCols
		local tearX = -width * 0.5 + (tearCol + 0.5) * cellW
		local tearY = -patchY
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_Tear`,
			cframe = cf * CFrame.new(tearX, tearY, 0.11),
			size = Vector3.new(cellW * 0.68, height * 0.32, 0.04),
			color = C.SHOJI_TEAR_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = parent,
		})
	end

	-- Diagonal mismatched wooden boards nailed across dilapidated (or flagged heavy) windows
	if allowBoardUp and (wear == "dilapidated" or wear == "heavy") then
		for b = 1, 2 do
			local angleDeg = if b == 1 then gen:NextNumber(12, 20) else gen:NextNumber(-20, -11)
			local yOff = if b == 1 then height * 0.16 else -height * 0.18
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Board_{b}`,
				cframe = cf * CFrame.new(0, yOff, 0.24) * CFrame.Angles(0, 0, math.rad(angleDeg)),
				size = Vector3.new(width + 0.85, 0.52, 0.14),
				color = if b == 1 then C.TIMBER_REPAIR_LIGHT else C.TIMBER_WEATHERED_GREY,
				material = Enum.Material.WoodPlanks,
				materialVariant = woodVar,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = parent,
			})
		end
	end
end

-- Adds peeling plaster patches, damp-rot base skirting, water drip stains, and repair planks on an exterior wall face.
-- `faceCF` sits on the exterior wall surface with local +Z pointing outward.
local function addExteriorWallWeathering(
	parent: Instance,
	namePrefix: string,
	faceCF: CFrame,
	width: number,
	wainscotH: number,
	upperH: number,
	wear: WearLevel,
	rng: Random
)
	local intensity = wearIntensity(wear)
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")

	-- Dark damp-rot base strip where cedar wainscoting meets stone plinth
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_RotSkirt`,
		cframe = faceCF * CFrame.new(0, 0.42, 0.03),
		size = Vector3.new(width - 0.3, 0.84, 0.06),
		color = C.TIMBER_ROT,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})

	-- Peeling plaster / exposed mud-lath patch on upper band
	local patchX = rng:NextNumber(-width * 0.32, width * 0.32)
	local patchW = rng:NextNumber(1.6, 2.8 + intensity * 1.4)
	local patchH = rng:NextNumber(0.85, math.min(upperH * 0.55, 1.8))
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_PeelPlaster`,
		cframe = faceCF * CFrame.new(patchX, wainscotH + upperH * 0.42, 0.04),
		size = Vector3.new(patchW, patchH, 0.08),
		color = if rng:NextNumber() > 0.45 then C.MUD_EXPOSE else C.PLASTER_CRACK,
		material = Enum.Material.Slate,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})

	-- Vertical rainwater drip stain beneath eave/plaster
	local stainX = rng:NextNumber(-width * 0.36, width * 0.36)
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_WaterStain`,
		cframe = faceCF * CFrame.new(stainX, wainscotH + upperH * 0.15, 0.035),
		size = Vector3.new(rng:NextNumber(0.65, 1.25), upperH * 0.9 + 1.2, 0.04),
		color = C.GRIME_STAIN,
		material = Enum.Material.Slate,
		transparency = 0.46,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})

	-- Mismatched nailed repair plank on lower wainscoting
	local boardX = rng:NextNumber(-width * 0.3, width * 0.3)
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_RepairBoard`,
		cframe = faceCF
			* CFrame.new(boardX, rng:NextNumber(1.3, 3.0), 0.055)
			* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-3.5, 3.5))),
		size = Vector3.new(rng:NextNumber(2.8, 4.4), 0.56, 0.09),
		color = if rng:NextNumber() > 0.5 then C.TIMBER_REPAIR_LIGHT else C.TIMBER_WEATHERED_GREY,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})
end

-- Small rural bucket + leaning bamboo poles tucked unobtrusively near house corners.
local function addHouseClutter(parent: Instance, namePrefix: string, localCF: CFrame, rng: Random)
	local rustVar = VillageMaterials.GetVariantName("RustTin")
	-- Rusted water bucket
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Bucket`,
		cframe = localCF * CFrame.new(0, 0.55, 0) * CFrame.Angles(0, 0, math.rad(90)),
		size = Vector3.new(1.1, 0.95, 0.95),
		shape = Enum.PartType.Cylinder,
		color = C.RUST_TIN_DARK,
		material = Enum.Material.CorrodedMetal,
		materialVariant = rustVar,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})
	-- Leaning bamboo pole
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_LeanPole`,
		cframe = localCF
			* CFrame.new(0.85, 3.0, -0.25)
			* CFrame.Angles(math.rad(rng:NextNumber(11, 16)), 0, math.rad(rng:NextNumber(-6, 6))),
		size = Vector3.new(0.18, 6.2, 0.18),
		color = C.TIMBER_POLE,
		material = Enum.Material.Wood,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = parent,
	})
end

function KayabukiHouseBuilder.BuildIrimoyaRoof(
	parent: Instance,
	namePrefix: string,
	baseCF: CFrame,
	spanX: number,
	spanZ: number,
	eaveY: number,
	options: RoofOptions?
): Model
	local opts: RoofOptions = options or {}
	local roof = Instance.new("Model")
	roof.Name = `{namePrefix}_IrimoyaRoof`
	roof.Parent = parent

	local mainThatch = opts.thatchTone or C.THATCH_MAIN
	local eaveOverhangZ = opts.eaveOverhangZ or 3.5
	local eaveOverhangX = opts.eaveOverhangX or 3.1
	local pegCount = opts.ridgePegCount or 7
	local wear: WearLevel = opts.wearLevel or "moderate"
	local intensity = wearIntensity(wear)
	local rng = Random.new(opts.seed or 101)
	local thatchVar = VillageMaterials.GetVariantName("ThatchWeathered")
	local mossVar = VillageMaterials.GetVariantName("ThatchMossy")
	local rustVar = VillageMaterials.GetVariantName("RustTin")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")

	local halfX = spanX * 0.5
	local halfZ = spanZ * 0.5
	local ridgeRise = halfZ * 1.38
	local ridgeLen = spanX * 0.72
	local halfRidge = ridgeLen * 0.5

	local yEave = eaveY - 0.65
	local yHipTop = eaveY + ridgeRise * 0.48
	local yRidge = eaveY + ridgeRise

	local zHalfHipTop = halfZ * 0.44
	local zHalfEave = halfZ + eaveOverhangZ
	local xHalfEave = halfX + eaveOverhangX

	-- 1. Steep upper slopes (±Z) from ridge down to yHipTop (~55°)
	local upperDy = yRidge - yHipTop
	local upperDz = zHalfHipTop
	local upperLen = math.sqrt(upperDy * upperDy + upperDz * upperDz) + 0.55
	local upperPitch = math.atan2(upperDy, upperDz)
	local upperMidY = (yRidge + yHipTop) * 0.5
	local upperMidZ = zHalfHipTop * 0.5

	for _, zSide in { -1, 1 } do
		local yaw = if zSide > 0 then 0 else math.pi
		local planeCF = CFrame.new(0, upperMidY, zSide * upperMidZ)
			* CFrame.Angles(0, yaw, 0)
			* CFrame.Angles(upperPitch, 0, 0)
		buildTrapezoidSlope(
			roof,
			`{namePrefix}_Upper_{zSide}`,
			planeCF * CFrame.new(0, 0.55, 0),
			upperLen,
			ridgeLen,
			ridgeLen + 0.45,
			1.15,
			mainThatch,
			Enum.Material.Grass,
			true,
			thatchVar
		)
	end

	-- 2. Flared lower skirts (±Z) from yHipTop down to yEave (~37°) + staggered ragged eaves & moss
	local lowerZDy = yHipTop - yEave
	local lowerZDz = zHalfEave - zHalfHipTop
	local lowerZLen = math.sqrt(lowerZDy * lowerZDy + lowerZDz * lowerZDz) + 0.4
	local lowerZPitch = math.atan2(lowerZDy, lowerZDz)
	local lowerZMidY = (yHipTop + yEave) * 0.5
	local lowerZMidZ = (zHalfHipTop + zHalfEave) * 0.5

	local frontSkirtPlaneCF: CFrame? = nil
	for _, zSide in { -1, 1 } do
		local yaw = if zSide > 0 then 0 else math.pi
		local planeCF = CFrame.new(0, lowerZMidY, zSide * lowerZMidZ)
			* CFrame.Angles(0, yaw, 0)
			* CFrame.Angles(lowerZPitch, 0, 0)
		if zSide > 0 then
			frontSkirtPlaneCF = planeCF
		end
		buildTrapezoidSlope(
			roof,
			`{namePrefix}_SkirtZ_{zSide}`,
			planeCF * CFrame.new(0, 0.58, 0),
			lowerZLen,
			ridgeLen + 0.4,
			xHalfEave * 2,
			1.2,
			C.THATCH_DARK,
			Enum.Material.Grass,
			true,
			mossVar
		)

		-- Staggered, slightly drooping ragged cut-thatch eave bundles
		local eaveSegs = 3
		local totalW = xHalfEave * 2 + 0.3
		local segW = totalW / eaveSegs
		for s = 0, eaveSegs - 1 do
			local sx = -totalW * 0.5 + (s + 0.5) * segW
			local droop = -0.08 - rng:NextNumber(0.02, 0.2 * intensity + 0.06)
			local roll = math.rad(rng:NextNumber(-2.6, 2.6) * (0.6 + intensity))
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_EaveFasciaZ_{zSide}_{s}`,
				cframe = CFrame.new(sx, yEave + droop, zSide * (zHalfEave - 0.25))
					* CFrame.Angles(0, 0, roll),
				size = Vector3.new(segW + 0.2, 1.15 + rng:NextNumber(-0.1, 0.16), 1.18),
				color = if (s + zSide) % 2 == 0 then C.THATCH_EAVE_DARK else C.THATCH_DARK,
				material = Enum.Material.Grass,
				materialVariant = mossVar,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				parent = roof,
			})
		end

		-- Moss patch on lower skirt (north side always heavier moss)
		local mossX = rng:NextNumber(-ridgeLen * 0.32, ridgeLen * 0.32)
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_MossSkirt_{zSide}`,
			cframe = planeCF
				* CFrame.new(mossX, 1.2, lowerZLen * rng:NextNumber(0.05, 0.25))
				* CFrame.Angles(0, math.rad(rng:NextNumber(-10, 10)), 0),
			size = Vector3.new(
				rng:NextNumber(3.4, 5.8 + intensity * 1.8),
				0.14,
				rng:NextNumber(2.0, 3.3)
			),
			color = if zSide < 0 then C.MOSS_DARK else C.THATCH_MOSS,
			material = Enum.Material.LeafyGrass,
			materialVariant = mossVar,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = roof,
		})
	end

	-- Hanging ragged straw tufts along front (+Z) eave edge
	for t = 1, 2 do
		local tx = rng:NextNumber(-xHalfEave * 0.7, xHalfEave * 0.7)
		makeWedge(
			roof,
			`{namePrefix}_EaveTuft_{t}`,
			CFrame.new(tx, yEave - 0.75, zHalfEave + 0.12)
				* CFrame.Angles(math.rad(rng:NextNumber(8, 22)), 0, math.rad(rng:NextNumber(-8, 8))),
			Vector3.new(rng:NextNumber(1.4, 2.2), 0.75, 0.55),
			C.THATCH_DARK,
			Enum.Material.Grass,
			false,
			mossVar,
			false,
			false,
			false
		)
	end

	-- 3. Flared hipped lower ends (±X) meeting the ±Z skirt corners seamlessly
	local lowerXDy = yHipTop - yEave
	local lowerXDx = xHalfEave - halfRidge
	local lowerXLen = math.sqrt(lowerXDy * lowerXDy + lowerXDx * lowerXDx) + 0.4
	local lowerXPitch = math.atan2(lowerXDy, lowerXDx)
	local lowerXMidY = (yHipTop + yEave) * 0.5
	local lowerXMidX = (halfRidge + xHalfEave) * 0.5

	for _, xSide in { -1, 1 } do
		local yaw = if xSide > 0 then math.rad(90) else math.rad(-90)
		local planeCF = CFrame.new(xSide * lowerXMidX, lowerXMidY, 0)
			* CFrame.Angles(0, yaw, 0)
			* CFrame.Angles(lowerXPitch, 0, 0)
		buildTrapezoidSlope(
			roof,
			`{namePrefix}_HipX_{xSide}`,
			planeCF * CFrame.new(0, 0.56, 0),
			lowerXLen,
			zHalfHipTop * 2,
			zHalfEave * 2,
			1.2,
			C.THATCH_DARK,
			Enum.Material.Grass,
			true,
			mossVar
		)
		-- Slightly staggered cut-thatch eave fascia on ±X ends
		local droop = -0.1 - rng:NextNumber(0.02, 0.16 * intensity + 0.04)
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_EaveFasciaX_{xSide}`,
			cframe = CFrame.new(xSide * (xHalfEave - 0.25), yEave + droop, 0)
				* CFrame.Angles(math.rad(rng:NextNumber(-2.2, 2.2) * (0.5 + intensity)), 0, 0),
			size = Vector3.new(1.18, 1.15, zHalfEave * 2 + 0.3),
			color = C.THATCH_EAVE_DARK,
			material = Enum.Material.Grass,
			materialVariant = mossVar,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			parent = roof,
		})
		if xSide == 1 then
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_MossHip_{xSide}`,
				cframe = planeCF * CFrame.new(rng:NextNumber(-2.2, 2.2), 1.19, lowerXLen * 0.14),
				size = Vector3.new(rng:NextNumber(2.8, 4.4), 0.14, rng:NextNumber(1.8, 2.6)),
				color = C.THATCH_MOSS,
				material = Enum.Material.LeafyGrass,
				materialVariant = mossVar,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = roof,
			})
		end
	end

	-- Exposed worn-thin roof lath patch on heavy / dilapidated houses
	if frontSkirtPlaneCF ~= nil and (wear == "heavy" or wear == "dilapidated") then
		local lathX = rng:NextNumber(-ridgeLen * 0.28, ridgeLen * 0.28)
		local lathZ = lowerZLen * rng:NextNumber(-0.18, 0.12)
		local lathCF = frontSkirtPlaneCF * CFrame.new(lathX, 1.2, lathZ)
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_ExposedHole`,
			cframe = lathCF,
			size = Vector3.new(3.2, 0.1, 2.2),
			color = C.SOOT_DARK,
			material = Enum.Material.Slate,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = roof,
		})
		for l = -1, 1, 2 do
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_ExposedLath_{l}`,
				cframe = lathCF * CFrame.new(0, 0.08, l * 0.55),
				size = Vector3.new(3.0, 0.12, 0.2),
				color = C.TIMBER_ROT,
				material = Enum.Material.Wood,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = roof,
			})
		end
	end

	-- Makeshift corrugated rusted-tin or faded tarp patch weighted with fieldstones
	local patchStyle: RoofPatchStyle = opts.roofPatchStyle or "none"
	if frontSkirtPlaneCF ~= nil and patchStyle ~= "none" then
		local px = -rng:NextNumber(ridgeLen * 0.16, ridgeLen * 0.34)
		local pz = lowerZLen * rng:NextNumber(-0.08, 0.22)
		local pCF = frontSkirtPlaneCF
			* CFrame.new(px, 1.24, pz)
			* CFrame.Angles(0, math.rad(rng:NextNumber(-6, 6)), 0)
		local isTin = patchStyle == "tin"
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_RepairPatch`,
			cframe = pCF,
			size = Vector3.new(rng:NextNumber(4.2, 5.6), 0.16, rng:NextNumber(3.0, 4.0)),
			color = if isTin then C.RUST_TIN_DARK else C.TARP_FADED,
			material = if isTin then Enum.Material.CorrodedMetal else Enum.Material.Fabric,
			materialVariant = if isTin then rustVar else nil,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = roof,
		})
		for s = -1, 1, 2 do
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_PatchStone_{s}`,
				cframe = pCF * CFrame.new(s * 1.4, 0.24, 0.7 * s),
				size = Vector3.new(0.65, 0.36, 0.55),
				color = C.STONE_MID,
				material = Enum.Material.Cobblestone,
				canCollide = false,
				canQuery = false,
				canTouch = false,
				castShadow = false,
				parent = roof,
			})
		end
	end

	-- 4. Recessed soot-darkened upper gable smoke vents (±X triangles)
	local ventH = yRidge - yHipTop
	local ventW = zHalfHipTop
	for _, xSide in { -1, 1 } do
		local gx = xSide * (halfRidge - 0.35)
		makeWedge(
			roof,
			`{namePrefix}_GableVent_{xSide}_N`,
			CFrame.new(gx, yHipTop + ventH * 0.5, -ventW * 0.5),
			Vector3.new(0.65, ventH, ventW),
			C.SOOT_DARK,
			Enum.Material.WoodPlanks,
			false
		)
		makeWedge(
			roof,
			`{namePrefix}_GableVent_{xSide}_S`,
			CFrame.new(gx, yHipTop + ventH * 0.5, ventW * 0.5) * CFrame.Angles(0, math.pi, 0),
			Vector3.new(0.65, ventH, ventW),
			C.SOOT_DARK,
			Enum.Material.WoodPlanks,
			false
		)
		-- Horizontal louver slats (slightly tilted on heavy/dilapidated roofs)
		for slat = 1, 2 do
			local frac = slat * 0.3
			local slatY = yHipTop + ventH * frac
			local slatW = ventW * 2 * (1 - frac)
			local slatTilt = if slat == 1 and wear ~= "moderate"
				then math.rad(rng:NextNumber(-5, 5))
				else 0
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_VentSlat_{xSide}_{slat}`,
				cframe = CFrame.new(gx + xSide * 0.38, slatY, 0) * CFrame.Angles(slatTilt, 0, 0),
				size = Vector3.new(0.24, 0.32, slatW),
				color = C.TIMBER_ROT,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				canCollide = false,
				parent = roof,
			})
		end
		-- Bargeboard trim framing the upper gable edges
		for _, zSide in { -1, 1 } do
			local bYaw = if zSide > 0 then 0 else math.pi
			local bCF = CFrame.new(xSide * (halfRidge + 0.12), upperMidY + 0.12, zSide * upperMidZ)
				* CFrame.Angles(0, bYaw, 0)
				* CFrame.Angles(upperPitch, 0, 0)
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Bargeboard_{xSide}_{zSide}`,
				cframe = bCF,
				size = Vector3.new(0.45, 0.65, upperLen + 0.3),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				canCollide = false,
				parent = roof,
			})
		end
	end

	-- 5. Weathered Miyama ridge-saddle crest (bowed poles + crooked/missing UmaPegs)
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_RidgeCap`,
		position = Vector3.new(0, yRidge + 0.72, 0),
		size = Vector3.new(ridgeLen + 1.4, 1.15, 2.2),
		color = C.THATCH_RIDGE,
		material = Enum.Material.Grass,
		materialVariant = mossVar,
		canCollide = false,
		parent = roof,
	})
	for _, zSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_CrestPole_{zSide}`,
			cframe = CFrame.new(0, yRidge + 1.25, zSide * 0.58)
				* CFrame.Angles(0, 0, math.rad(rng:NextNumber(-1.6, 1.6) * (0.5 + intensity))),
			size = Vector3.new(ridgeLen + 3.0, 0.28, 0.28),
			color = C.TIMBER_WEATHERED_GREY,
			material = Enum.Material.Wood,
			canCollide = false,
			parent = roof,
		})
	end
	local skipPeg = if wear == "dilapidated"
		then rng:NextInteger(1, math.max(1, pegCount - 2))
		else -1
	local maxPegTilt = if wear == "dilapidated" then 12 elseif wear == "heavy" then 8 else 4
	for i = 0, pegCount - 1 do
		if i == skipPeg then
			continue
		end
		local frac = if pegCount > 1 then i / (pegCount - 1) else 0.5
		local px = -halfRidge + ridgeLen * frac
		local skewZ = math.rad(rng:NextNumber(-maxPegTilt, maxPegTilt))
		for _, angleDeg in { -38, 38 } do
			local jitterX = rng:NextNumber(-maxPegTilt * 0.6, maxPegTilt * 0.6)
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_UmaPeg_{i}_{angleDeg}`,
				cframe = CFrame.new(px, yRidge + 1.12, 0)
					* CFrame.Angles(math.rad(angleDeg + jitterX), 0, skewZ),
				size = Vector3.new(0.24, 2.9, 0.24),
				color = C.TIMBER_POLE,
				material = Enum.Material.Wood,
				canCollide = false,
				parent = roof,
			})
		end
	end

	-- Optional rusted stovepipe chimney (+ hearth smoke emitter on HeroFarmhouse)
	if opts.addChimney then
		local off = opts.chimneyOffset or Vector2.new(-halfRidge * 0.55, -halfZ * 0.28)
		local chY = yRidge - 1.1
		local pipe = GrayboxPrimitives.MakePart({
			name = `{namePrefix}_Chimney`,
			cframe = CFrame.new(off.X, chY, off.Y) * CFrame.Angles(0, 0, math.rad(90)),
			size = Vector3.new(5.4, 0.85, 0.85),
			shape = Enum.PartType.Cylinder,
			color = C.IRON_DARK,
			material = Enum.Material.CorrodedMetal,
			materialVariant = rustVar,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			parent = roof,
		})
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_ChimneyCap`,
			cframe = CFrame.new(off.X, chY + 2.95, off.Y) * CFrame.Angles(0, 0, math.rad(90)),
			size = Vector3.new(0.2, 1.35, 1.35),
			shape = Enum.PartType.Cylinder,
			color = C.RUST_TIN_DARK,
			material = Enum.Material.CorrodedMetal,
			materialVariant = rustVar,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = roof,
		})
		if opts.chimneySmoke then
			local smoke = Instance.new("ParticleEmitter")
			smoke.Name = "ChimneySmoke"
			smoke:SetAttribute("VillageAmbientEmitter", true)
			smoke.EmissionDirection = Enum.NormalId.Right
			smoke.Rate = 2.5
			smoke.Lifetime = NumberRange.new(4, 7)
			smoke.Speed = NumberRange.new(1.2, 2.2)
			smoke.SpreadAngle = Vector2.new(18, 18)
			smoke.Acceleration = Vector3.new(0.8, 0.9, 0.4)
			smoke.Size = NumberSequence.new(0.6, 2.6)
			smoke.Color =
				ColorSequence.new(Color3.fromRGB(196, 192, 186), Color3.fromRGB(152, 150, 148))
			smoke.Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.55),
				NumberSequenceKeypoint.new(0.5, 0.72),
				NumberSequenceKeypoint.new(1, 1),
			})
			smoke.Enabled = true
			smoke.Parent = pipe
		end
	end

	-- 6. Optional exposed interior rafters & tie beams for walkable HeroFarmhouse
	if opts.hollowInterior then
		local rafterCount = 4
		for i = 0, rafterCount do
			local rx = -halfRidge * 0.85 + (ridgeLen * 0.85 * i) / rafterCount
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_TieBeam_{i}`,
				position = Vector3.new(rx, eaveY - 0.55, 0),
				size = Vector3.new(0.45, 0.5, spanZ - 0.8),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				canCollide = false,
				parent = roof,
			})
			for _, zSide in { -1, 1 } do
				local rYaw = if zSide > 0 then 0 else math.pi
				local rCF = CFrame.new(rx, upperMidY - 0.45, zSide * upperMidZ)
					* CFrame.Angles(0, rYaw, 0)
					* CFrame.Angles(upperPitch, 0, 0)
				GrayboxPrimitives.MakePart({
					name = `{namePrefix}_Rafter_{i}_{zSide}`,
					cframe = rCF,
					size = Vector3.new(0.38, 0.42, upperLen),
					color = C.CEDAR_DARK,
					material = Enum.Material.Wood,
					canCollide = false,
					parent = roof,
				})
			end
		end
	end

	roof.WorldPivot = CFrame.new(0, 0, 0)
	roof:PivotTo(baseCF)
	return roof
end

local function buildHeroWorkbench(house: Model, deskLocal: Vector3)
	local deskPos = v(deskLocal.X, deskLocal.Y, deskLocal.Z)
	local deskTopY = deskPos.Y + 2.8

	local bench = Instance.new("Model")
	bench.Name = "ComputerWorkbench"
	bench.Parent = house

	GrayboxPrimitives.MakePart({
		name = "WorkbenchTop",
		position = Vector3.new(deskPos.X, deskTopY, deskPos.Z),
		size = Vector3.new(7.8, 0.42, 3.6),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		parent = bench,
	})
	for _, xOff in { -3.3, 3.3 } do
		for _, zOff in { -1.35, 1.35 } do
			GrayboxPrimitives.MakePart({
				name = `Leg_{xOff}_{zOff}`,
				position = Vector3.new(deskPos.X + xOff, deskPos.Y + 1.32, deskPos.Z + zOff),
				size = Vector3.new(0.45, 2.64, 0.45),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				parent = bench,
			})
		end
	end
	GrayboxPrimitives.MakePart({
		name = "WorkbenchStretcher",
		position = Vector3.new(deskPos.X, deskPos.Y + 0.85, deskPos.Z),
		size = Vector3.new(6.4, 0.28, 0.28),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		parent = bench,
	})

	-- Blueprint schematic mat (rotated +90° around Y with swapped X/Z so Top SurfaceGui reads left-to-right along front -Z edge)
	local mat = GrayboxPrimitives.MakePart({
		name = "BlueprintMat",
		cframe = CFrame.new(deskPos.X, deskTopY + 0.23, deskPos.Z - 0.15)
			* CFrame.Angles(0, math.rad(90), 0),
		size = Vector3.new(3.1, 0.05, 6.8),
		color = Color3.fromRGB(36, 72, 108),
		material = Enum.Material.Fabric,
		canCollide = false,
		castShadow = false,
		parent = bench,
	})
	local matGui = Instance.new("SurfaceGui")
	matGui.Name = "BlueprintGui"
	matGui.Face = Enum.NormalId.Top
	matGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	matGui.PixelsPerStud = 32
	matGui.MaxDistance = 80
	matGui.Parent = mat
	local matStrip = Instance.new("Frame")
	matStrip.Position = UDim2.fromScale(0.03, 0.74)
	matStrip.Size = UDim2.fromScale(0.94, 0.24)
	matStrip.BackgroundColor3 = Color3.fromRGB(20, 44, 70)
	matStrip.BorderSizePixel = 0
	matStrip.Parent = matGui
	local matLabel = Instance.new("TextLabel")
	matLabel.Size = UDim2.fromScale(1, 1)
	matLabel.BackgroundTransparency = 1
	matLabel.Text = "COMPUTER SCHEMATIC  •  4 PARTS REQUIRED"
	matLabel.TextColor3 = Color3.fromRGB(165, 232, 255)
	matLabel.TextScaled = true
	matLabel.Font = Enum.Font.GothamBold
	matLabel.Parent = matStrip

	-- Interactable anchor (used by OpeningController)
	local anchor = GrayboxPrimitives.MakePart({
		name = "OpeningComputer",
		position = Vector3.new(deskPos.X, deskTopY + 1.6, deskPos.Z),
		size = Vector3.new(6.4, 2.6, 2.6),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = bench,
	})
	GrayboxPrimitives.TagInstance(anchor, Tags.Names.Interactable, {
		[Tags.Attributes.Id] = Tags.InteractableIds.OpeningComputer,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Wooden stool facing -Z workbench side
	GrayboxPrimitives.MakePart({
		name = "StoolSeat",
		position = Vector3.new(deskPos.X + 1.8, deskPos.Y + 1.6, deskPos.Z - 2.8),
		size = Vector3.new(1.8, 0.3, 1.8),
		color = C.TIMBER_LIGHT,
		material = Enum.Material.Wood,
		parent = bench,
	})
	GrayboxPrimitives.MakePart({
		name = "StoolBase",
		position = Vector3.new(deskPos.X + 1.8, deskPos.Y + 0.8, deskPos.Z - 2.8),
		size = Vector3.new(0.6, 1.45, 0.6),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		parent = bench,
	})

	-- Slot 1: Monitor (desk center, facing -Z toward room center)
	local monitorSlot = Instance.new("Model")
	monitorSlot.Name = "DeskSlot_Monitor"
	monitorSlot.Parent = bench
	local mStand = GrayboxPrimitives.MakePart({
		name = "MonitorStand",
		position = Vector3.new(deskPos.X, deskTopY + 0.56, deskPos.Z + 0.55),
		size = Vector3.new(0.9, 0.6, 0.7),
		color = Color3.fromRGB(48, 52, 58),
		material = Enum.Material.Metal,
		parent = monitorSlot,
	})
	local mBezel = GrayboxPrimitives.MakePart({
		name = "MonitorBezel",
		position = Vector3.new(deskPos.X, deskTopY + 1.82, deskPos.Z + 0.55),
		size = Vector3.new(3.1, 2.1, 0.55),
		color = Color3.fromRGB(52, 58, 66),
		material = Enum.Material.SmoothPlastic,
		parent = monitorSlot,
	})
	local mScreen = GrayboxPrimitives.MakePart({
		name = "MonitorScreen",
		position = Vector3.new(deskPos.X, deskTopY + 1.82, deskPos.Z + 0.24),
		size = Vector3.new(2.65, 1.65, 0.08),
		color = Color3.fromRGB(28, 36, 44),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		castShadow = false,
		parent = monitorSlot,
	})
	mScreen:SetAttribute("IsPowerScreen", true)
	local screenLight = Instance.new("PointLight")
	screenLight.Name = "ScreenLight"
	screenLight.Color = Color3.fromRGB(90, 215, 255)
	screenLight.Brightness = 1.4
	screenLight.Range = 14
	screenLight.Enabled = false
	screenLight.Parent = mScreen
	storeSolidAndGhost(mStand)
	storeSolidAndGhost(mBezel)
	storeSolidAndGhost(mScreen)
	GrayboxPrimitives.TagInstance(monitorSlot, Tags.Names.ComputerDeskSlot, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Monitor",
	})

	-- Slot 2: Keyboard (desk front center facing -Z)
	local keyboardSlot = Instance.new("Model")
	keyboardSlot.Name = "DeskSlot_Keyboard"
	keyboardSlot.Parent = bench
	local kbBody = GrayboxPrimitives.MakePart({
		name = "KeyboardBody",
		position = Vector3.new(deskPos.X, deskTopY + 0.34, deskPos.Z - 0.65),
		size = Vector3.new(2.3, 0.22, 0.9),
		color = Color3.fromRGB(64, 68, 74),
		material = Enum.Material.SmoothPlastic,
		parent = keyboardSlot,
	})
	local kbKeys = GrayboxPrimitives.MakePart({
		name = "KeyboardKeys",
		position = Vector3.new(deskPos.X, deskTopY + 0.46, deskPos.Z - 0.65),
		size = Vector3.new(2.05, 0.08, 0.7),
		color = Color3.fromRGB(168, 172, 176),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = keyboardSlot,
	})
	storeSolidAndGhost(kbBody)
	storeSolidAndGhost(kbKeys)
	GrayboxPrimitives.TagInstance(keyboardSlot, Tags.Names.ComputerDeskSlot, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Keyboard",
	})

	-- Slot 3: Tower (desk left side from -Z view)
	local towerSlot = Instance.new("Model")
	towerSlot.Name = "DeskSlot_Tower"
	towerSlot.Parent = bench
	local tCase = GrayboxPrimitives.MakePart({
		name = "TowerCase",
		position = Vector3.new(deskPos.X - 2.55, deskTopY + 1.32, deskPos.Z + 0.15),
		size = Vector3.new(1.25, 2.2, 2.1),
		color = Color3.fromRGB(56, 60, 66),
		material = Enum.Material.Metal,
		parent = towerSlot,
	})
	local tLed = GrayboxPrimitives.MakePart({
		name = "TowerPowerLed",
		position = Vector3.new(deskPos.X - 2.55, deskTopY + 2.0, deskPos.Z - 0.92),
		size = Vector3.new(0.28, 0.18, 0.08),
		color = Color3.fromRGB(48, 56, 62),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = towerSlot,
	})
	tLed:SetAttribute("IsPowerLed", true)
	storeSolidAndGhost(tCase)
	storeSolidAndGhost(tLed)
	GrayboxPrimitives.TagInstance(towerSlot, Tags.Names.ComputerDeskSlot, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Tower",
	})

	-- Slot 4: Contraband Wi-Fi Antenna (desk right side from -Z view)
	local antennaSlot = Instance.new("Model")
	antennaSlot.Name = "DeskSlot_Antenna"
	antennaSlot.Parent = bench
	local aBase = GrayboxPrimitives.MakePart({
		name = "AntennaBase",
		position = Vector3.new(deskPos.X + 2.55, deskTopY + 0.48, deskPos.Z + 0.35),
		size = Vector3.new(0.95, 0.5, 0.95),
		color = Color3.fromRGB(48, 54, 62),
		material = Enum.Material.Metal,
		parent = antennaSlot,
	})
	local aMast = GrayboxPrimitives.MakePart({
		name = "AntennaMast",
		position = Vector3.new(deskPos.X + 2.55, deskTopY + 1.85, deskPos.Z + 0.35),
		size = Vector3.new(0.18, 2.35, 0.18),
		color = Color3.fromRGB(168, 176, 184),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = antennaSlot,
	})
	local aDish = GrayboxPrimitives.MakePart({
		name = "AntennaTip",
		position = Vector3.new(deskPos.X + 2.55, deskTopY + 3.05, deskPos.Z + 0.35),
		size = Vector3.new(0.42, 0.42, 0.42),
		shape = Enum.PartType.Ball,
		color = Color3.fromRGB(64, 72, 80),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = antennaSlot,
	})
	aDish:SetAttribute("IsPowerLed", true)
	storeSolidAndGhost(aBase)
	storeSolidAndGhost(aMast)
	storeSolidAndGhost(aDish)
	GrayboxPrimitives.TagInstance(antennaSlot, Tags.Names.ComputerDeskSlot, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.PieceId] = "Antenna",
	})
end

function KayabukiHouseBuilder.BuildHeroFarmhouse(parent: Instance, localPos: Vector3): Model
	local house = Instance.new("Model")
	house.Name = "HeroFarmhouse"
	house.Parent = parent

	local cx = localPos.X -- -40
	local baseY = localPos.Y -- 1.6
	local cz = localPos.Z -- 22
	local innerW = 22.0 -- X in [-51, -29]
	local innerL = 16.0 -- Z in [14, 30]
	local wallT = 1.0
	local plinthH = 1.2
	local wallBaseY = baseY + plinthH -- 2.8
	local floorTopY = wallBaseY + 0.06 -- 2.86
	local wallH = 10.0
	local eaveY = wallBaseY + wallH -- 12.8
	local wallMidY = wallBaseY + wallH * 0.5
	local wainscotH = 5.6
	local upperH = wallH - wainscotH
	local heroRng = Random.new(101)
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local plasterVar = VillageMaterials.GetVariantName("PlasterWorn")

	-- Raised mossy dry-stone plinth
	GrayboxPrimitives.MakePart({
		name = "HeroPlinth",
		position = v(cx, baseY + plinthH * 0.5 - 0.15, cz),
		size = Vector3.new(innerW + 3.0, plinthH + 0.3, innerL + 3.0),
		color = C.STONE_MID,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = house,
	})
	-- Interior plank floor
	GrayboxPrimitives.MakePart({
		name = "HeroFloorPlanks",
		position = v(cx, wallBaseY + 0.03, cz),
		size = Vector3.new(innerW + 0.4, 0.06, innerL + 0.4),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		parent = house,
	})

	local southZ = cz + innerL * 0.5 + wallT * 0.5 -- 30.5
	local northZ = cz - innerL * 0.5 - wallT * 0.5 -- 13.5
	local eastX = cx + innerW * 0.5 + wallT * 0.5 -- -28.5 (interior face at -29.0)
	local westX = cx - innerW * 0.5 - wallT * 0.5 -- -51.5

	-- South wall (+Z, facing SW camera): weathered cedar + peeling plaster + 2 aged shoji windows
	GrayboxPrimitives.MakePart({
		name = "Wall_South_Lower",
		position = v(cx, wallBaseY + wainscotH * 0.5, southZ),
		size = Vector3.new(innerW + 2 * wallT, wainscotH, wallT),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "Wall_South_Upper",
		position = v(cx, wallBaseY + wainscotH + upperH * 0.5, southZ),
		size = Vector3.new(innerW + 2 * wallT, upperH, wallT),
		color = C.PLASTER_CREAM,
		material = Enum.Material.Limestone,
		materialVariant = plasterVar,
		parent = house,
	})
	for _, xOff in { -5.2, 5.2 } do
		buildShojiWindow(
			house,
			`SouthShoji_{xOff}`,
			CFrame.new(v(cx + xOff, wallBaseY + 5.2, southZ + 0.52)),
			6.0,
			4.2,
			"moderate",
			heroRng,
			false
		)
	end
	addExteriorWallWeathering(
		house,
		"HeroExt_South",
		CFrame.new(v(cx, wallBaseY, southZ + 0.5)),
		innerW,
		wainscotH,
		upperH,
		"moderate",
		heroRng
	)

	-- North wall (-Z): dark cedar + worn cream plaster
	GrayboxPrimitives.MakePart({
		name = "Wall_North_Lower",
		position = v(cx, wallBaseY + wainscotH * 0.5, northZ),
		size = Vector3.new(innerW + 2 * wallT, wainscotH, wallT),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "Wall_North_Upper",
		position = v(cx, wallBaseY + wainscotH + upperH * 0.5, northZ),
		size = Vector3.new(innerW + 2 * wallT, upperH, wallT),
		color = C.PLASTER_CREAM,
		material = Enum.Material.Limestone,
		materialVariant = plasterVar,
		parent = house,
	})
	addExteriorWallWeathering(
		house,
		"HeroExt_North",
		CFrame.new(v(cx, wallBaseY, northZ - 0.5)) * CFrame.Angles(0, math.pi, 0),
		innerW,
		wainscotH,
		upperH,
		"moderate",
		heroRng
	)

	-- West wall (-X): solid lower/sides + aged lattice window
	GrayboxPrimitives.MakePart({
		name = "Wall_West_Lower",
		position = v(westX, wallBaseY + wainscotH * 0.5, cz),
		size = Vector3.new(wallT, wainscotH, innerL),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "Wall_West_Upper",
		position = v(westX, wallBaseY + wainscotH + upperH * 0.5, cz),
		size = Vector3.new(wallT, upperH, innerL),
		color = C.PLASTER_CREAM,
		material = Enum.Material.Limestone,
		materialVariant = plasterVar,
		parent = house,
	})
	buildShojiWindow(
		house,
		"WestShoji",
		CFrame.new(v(westX - 0.52, wallBaseY + 5.2, cz)) * CFrame.Angles(0, math.rad(-90), 0),
		5.2,
		3.8,
		"moderate",
		heroRng,
		false
	)
	addExteriorWallWeathering(
		house,
		"HeroExt_West",
		CFrame.new(v(westX - 0.5, wallBaseY, cz)) * CFrame.Angles(0, math.rad(-90), 0),
		innerL,
		wainscotH,
		upperH,
		"moderate",
		heroRng
	)

	-- East wall (+X, interior face at X = -29.0):
	-- Wide doorway spans Z in [15.2, 21.6] (width 6.4, height 8.2)
	-- Solid OP-1 wall segment spans Z in [21.6, 30.0] (width 8.4)
	-- NOTE: Never place weathering overlays on the interior face (X = -29.0) where OP-1 sits.
	GrayboxPrimitives.MakePart({
		name = "Wall_East_NorthJamb",
		position = v(eastX, wallMidY, 14.6),
		size = Vector3.new(wallT, wallH, 1.2),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "Wall_East_DoorHeader",
		position = v(eastX, wallBaseY + 9.1, 18.4),
		size = Vector3.new(wallT, 1.8, 6.4),
		color = C.PLASTER_CREAM,
		material = Enum.Material.Limestone,
		materialVariant = plasterVar,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "Wall_East_OP1Lower",
		position = v(eastX, wallBaseY + wainscotH * 0.5, 25.8),
		size = Vector3.new(wallT, wainscotH, 8.4),
		color = C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "Wall_East_OP1Upper",
		position = v(eastX, wallBaseY + wainscotH + upperH * 0.5, 25.8),
		size = Vector3.new(wallT, upperH, 8.4),
		color = C.PLASTER_CREAM,
		material = Enum.Material.Limestone,
		materialVariant = plasterVar,
		parent = house,
	})
	-- Exterior-only weathering on East wall south segment (X = -28.0 facing +X)
	addExteriorWallWeathering(
		house,
		"HeroExt_East",
		CFrame.new(v(eastX + 0.5, wallBaseY, 25.8)) * CFrame.Angles(0, math.rad(90), 0),
		7.6,
		wainscotH,
		upperH,
		"moderate",
		heroRng
	)

	-- Doorframe jambs, lintel, propped-open wooden plank door
	for _, zPos in { 15.2, 21.6 } do
		GrayboxPrimitives.MakePart({
			name = `DoorJamb_{zPos}`,
			position = v(eastX, wallBaseY + 4.1, zPos),
			size = Vector3.new(1.25, 8.2, 0.45),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			parent = house,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "DoorLintel",
		position = v(eastX, wallBaseY + 8.25, 18.4),
		size = Vector3.new(1.3, 0.5, 7.0),
		color = C.CEDAR_DARK,
		material = Enum.Material.Wood,
		parent = house,
	})
	-- Warm weathered exterior entry lantern under East doorway eave (contrasts against overcast sky)
	GrayboxPrimitives.MakePart({
		name = "HeroEntryLanternBracket",
		position = v(eastX + 0.85, wallBaseY + 8.15, 18.4),
		size = Vector3.new(0.9, 0.16, 0.18),
		color = C.IRON_DARK,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = house,
	})
	local entryLantern = GrayboxPrimitives.MakePart({
		name = "HeroEntryLantern",
		position = v(eastX + 1.15, wallBaseY + 7.55, 18.4),
		size = Vector3.new(0.55, 0.85, 0.55),
		color = Color3.fromRGB(255, 206, 134),
		material = Enum.Material.Neon,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = house,
	})
	local entryLight = Instance.new("PointLight")
	entryLight.Color = Color3.fromRGB(255, 206, 134)
	entryLight.Brightness = 1.05
	entryLight.Range = 20
	entryLight.Parent = entryLantern
	GrayboxPrimitives.MakePart({
		name = "ProppedOpenDoor",
		cframe = CFrame.new(v(eastX + 2.2, wallBaseY + 3.9, 15.2))
			* CFrame.Angles(0, math.rad(16), 0),
		size = Vector3.new(4.2, 7.6, 0.35),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = house,
	})

	-- Exterior stone entry stoop + smooth invisible ramp wedge down to terrace Y = 1.6
	GrayboxPrimitives.MakePart({
		name = "HeroEntryStoop",
		position = v(eastX + 1.4, baseY + plinthH * 0.5, 18.4),
		size = Vector3.new(2.2, plinthH, 7.4),
		color = C.STONE_DARK,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = house,
	})
	-- WedgePart high face is local +Z; rotate -90 deg around Y so high face is local -X (at stoop)
	makeWedge(
		house,
		"HeroEntryRamp",
		CFrame.new(v(-24.8, baseY + plinthH * 0.5, 18.4)) * CFrame.Angles(0, math.rad(-90), 0),
		Vector3.new(7.4, plinthH, 3.6),
		C.STONE_MID,
		Enum.Material.Cobblestone,
		true,
		stoneVar
	)

	-- Dark timber corner posts & wall plates
	for _, xSide in { -1, 1 } do
		for _, zSide in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `CornerPost_{xSide}_{zSide}`,
				position = v(
					cx + xSide * (innerW * 0.5 + 0.55),
					wallMidY,
					cz + zSide * (innerL * 0.5 + 0.55)
				),
				size = Vector3.new(0.85, wallH + 0.4, 0.85),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = house,
			})
		end
	end
	for _, zSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `TopBeam_{zSide}`,
			position = v(cx, eaveY - 0.1, cz + zSide * (innerL * 0.5 + 0.55)),
			size = Vector3.new(innerW + 2.4, 0.65, 0.9),
			color = C.CEDAR_DARK,
			material = Enum.Material.Wood,
			materialVariant = woodVar,
			parent = house,
		})
	end

	-- Mossy plinth strips, base weed tufts, and exterior rural clutter (kept away from East doorway)
	for _, side in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `HeroPlinthMoss_{side}`,
			position = v(cx + side * 6.0, baseY + 0.25, cz + innerL * 0.5 + 1.54),
			size = Vector3.new(4.2, 0.55, 0.14),
			color = C.MOSS_DARK,
			material = Enum.Material.LeafyGrass,
			canCollide = false,
			canQuery = false,
			canTouch = false,
			castShadow = false,
			parent = house,
		})
	end
	VillageFoliageBuilder.BuildGrassTuft(
		house,
		"HeroBaseTuft_1",
		Vector3.new(cx - 8.5, baseY, cz + innerL * 0.5 + 2.0),
		0.95,
		1101
	)
	VillageFoliageBuilder.BuildGrassTuft(
		house,
		"HeroBaseTuft_2",
		Vector3.new(cx + 8.0, baseY, cz + innerL * 0.5 + 2.0),
		0.9,
		1102
	)
	addHouseClutter(
		house,
		"HeroClutter",
		CFrame.new(v(cx - innerW * 0.5 - 2.3, baseY, cz + 6.5)),
		heroRng
	)

	-- Authentic steep flared irimoya thatched roof (hollow interior, moderate exterior wear, smoky chimney)
	KayabukiHouseBuilder.BuildIrimoyaRoof(
		house,
		"Hero",
		CFrame.new(v(cx, 0, cz)),
		innerW + 1.0,
		innerL + 1.0,
		eaveY,
		{
			hollowInterior = true,
			thatchTone = C.THATCH_MAIN,
			ridgePegCount = 7,
			wearLevel = "moderate",
			seed = 101,
			addChimney = true,
			chimneySmoke = true,
			chimneyOffset = Vector2.new(-7.5, -5.5),
		}
	)

	-- Interior lived-in props
	-- Clay hearth stove with iron pot & embers (NW corner)
	GrayboxPrimitives.MakePart({
		name = "ClayHearth",
		position = v(-47.5, floorTopY + 1.1, 16.5),
		size = Vector3.new(3.2, 2.2, 3.2),
		color = Color3.fromRGB(132, 92, 68),
		material = Enum.Material.Slate,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "IronPot",
		cframe = CFrame.new(v(-47.5, floorTopY + 2.55, 16.5)) * CFrame.Angles(0, 0, math.rad(90)),
		size = Vector3.new(1.8, 1.0, 1.8),
		shape = Enum.PartType.Cylinder,
		color = C.IRON_DARK,
		material = Enum.Material.Metal,
		parent = house,
	})
	local embers = GrayboxPrimitives.MakePart({
		name = "HearthEmbers",
		position = v(-45.88, floorTopY + 0.85, 16.5),
		size = Vector3.new(0.2, 0.65, 1.2),
		color = Color3.fromRGB(255, 128, 48),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = house,
	})
	local hearthLight = Instance.new("PointLight")
	hearthLight.Color = Color3.fromRGB(255, 152, 74)
	hearthLight.Brightness = 0.85
	hearthLight.Range = 16
	hearthLight.Parent = embers

	-- Sleeping mat & folded blanket (SW corner)
	GrayboxPrimitives.MakePart({
		name = "SleepingMat",
		position = v(-46.8, floorTopY + 0.12, 27.0),
		size = Vector3.new(4.2, 0.24, 5.2),
		color = Color3.fromRGB(168, 146, 102),
		material = Enum.Material.Fabric,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "FoldedBlanket",
		position = v(-46.8, floorTopY + 0.34, 28.0),
		size = Vector3.new(3.8, 0.28, 2.0),
		color = Color3.fromRGB(98, 66, 56),
		material = Enum.Material.Fabric,
		parent = house,
	})

	-- Crates along North interior wall
	GrayboxPrimitives.MakePart({
		name = "HeroCrate_1",
		position = v(-36.5, floorTopY + 1.0, 15.8),
		size = Vector3.new(2.2, 2.0, 2.2),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		parent = house,
	})
	GrayboxPrimitives.MakePart({
		name = "HeroCrate_2",
		position = v(-36.3, floorTopY + 2.6, 15.8),
		size = Vector3.new(1.5, 1.2, 1.5),
		color = C.TIMBER_LIGHT,
		material = Enum.Material.WoodPlanks,
		parent = house,
	})

	-- Solid interior ceiling backing so camera never clips up into the hollow thatch attic
	GrayboxPrimitives.MakePart({
		name = "HeroInteriorCeiling",
		position = v(cx, eaveY - 0.15, cz),
		size = Vector3.new(innerW + 1.4, 0.5, innerL + 1.4),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		canCollide = true,
		parent = house,
	})

	-- Hanging oil lantern above room center
	GrayboxPrimitives.MakePart({
		name = "LanternChain",
		position = v(cx, 11.75, cz),
		size = Vector3.new(0.18, 1.3, 0.18),
		color = C.IRON_DARK,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = house,
	})
	local lantern = GrayboxPrimitives.MakePart({
		name = "HangingLantern",
		position = v(cx, 10.9, cz),
		size = Vector3.new(0.85, 1.2, 0.85),
		color = Color3.fromRGB(255, 206, 120),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = house,
	})
	local lanternLight = Instance.new("PointLight")
	lanternLight.Color = Color3.fromRGB(255, 214, 148)
	lanternLight.Brightness = 1.25
	lanternLight.Range = 30
	lanternLight.Parent = lantern

	-- Spawn_Chapter1 facing +X toward the open East doorway & blossom tree
	local spawnPad = GrayboxPrimitives.MakeSpawnPad(
		house,
		CHAPTER_NAME,
		v(-44.8, floorTopY + 0.15, 19.5),
		Vector3.new(6, 0.3, 6)
	)
	spawnPad.CFrame = CFrame.lookAt(spawnPad.Position, spawnPad.Position + Vector3.new(1, 0, 0))

	-- OpeningIntro narrative zone inside HeroFarmhouse
	GrayboxPrimitives.MakeNarrativeZone(
		house,
		"OpeningIntro",
		CHAPTER_NAME,
		CFrame.new(v(cx, 6.8, cz)),
		Vector3.new(20, 8, 14)
	)

	-- Workbench with 4 translucent ghost slots
	buildHeroWorkbench(house, Vector3.new(-38.0, floorTopY, 25.2))

	return house
end

function KayabukiHouseBuilder.BuildNeighborFarmhouse(
	parent: Instance,
	config: NeighborHouseConfig
): (Model, CFrame, CFrame?)
	local model = Instance.new("Model")
	model.Name = config.name
	model.Parent = parent

	local baseCF = CFrame.new(v(config.localPos.X, config.localPos.Y, config.localPos.Z))
		* CFrame.Angles(0, math.rad(config.yawDegrees), 0)
	local width = config.width
	local length = config.length
	local plinthTopY = 1.0
	local wallH = 8.4
	local wainscotH = 5.0
	local upperH = wallH - wainscotH
	local eaveY = plinthTopY + wallH
	local wear: WearLevel = config.wearLevel or "heavy"
	local seed = config.seed or 200
	local rng = Random.new(seed)
	local stoneVar = VillageMaterials.GetVariantName("StoneMossy")
	local woodVar = VillageMaterials.GetVariantName("WoodWeathered")
	local plasterVar = VillageMaterials.GetVariantName("PlasterWorn")
	local mossVar = VillageMaterials.GetVariantName("ThatchMossy")

	-- Dry-stone mossy plinth extended 1.5 studs below local Y = 0 so edges never float on terraces
	GrayboxPrimitives.MakePart({
		name = "Plinth",
		cframe = baseCF * CFrame.new(0, (plinthTopY - 1.5) * 0.5, 0),
		size = Vector3.new(width + 2.2, plinthTopY + 1.5, length + 2.2),
		color = C.STONE_MID,
		material = Enum.Material.Cobblestone,
		materialVariant = stoneVar,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "PlinthMoss",
		cframe = baseCF
			* CFrame.new(rng:NextNumber(-width * 0.25, width * 0.25), 0.35, length * 0.5 + 1.14),
		size = Vector3.new(rng:NextNumber(4.0, 6.8), 0.65, 0.14),
		color = C.MOSS_DARK,
		material = Enum.Material.LeafyGrass,
		canCollide = false,
		canQuery = false,
		canTouch = false,
		castShadow = false,
		parent = model,
	})

	-- Weathered cedar lower body + cracked cream plaster upper band
	GrayboxPrimitives.MakePart({
		name = "BodyLower",
		cframe = baseCF * CFrame.new(0, plinthTopY + wainscotH * 0.5, 0),
		size = Vector3.new(width, wainscotH, length),
		color = if wear == "dilapidated" then C.TIMBER_ROT else C.CEDAR_DARK,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "BodyUpper",
		cframe = baseCF * CFrame.new(0, plinthTopY + wainscotH + upperH * 0.5, 0),
		size = Vector3.new(width, upperH, length),
		color = if wear == "dilapidated" then C.PLASTER_CRACK else C.PLASTER_CREAM,
		material = Enum.Material.Limestone,
		materialVariant = plasterVar,
		parent = model,
	})

	-- Exterior weathering on front (+Z) and visible ±X sides
	addExteriorWallWeathering(
		model,
		"ExtFront",
		baseCF * CFrame.new(0, plinthTopY, length * 0.5),
		width,
		wainscotH,
		upperH,
		wear,
		rng
	)
	for _, xSide in { -1, 1 } do
		addExteriorWallWeathering(
			model,
			`ExtSide_{xSide}`,
			baseCF
				* CFrame.new(xSide * width * 0.5, plinthTopY, 0)
				* CFrame.Angles(0, xSide * math.rad(90), 0),
			length,
			wainscotH,
			upperH,
			wear,
			rng
		)
	end

	-- Front (+Z) closed weathered timber sliding door + flanking aged shoji windows
	GrayboxPrimitives.MakePart({
		name = "Door",
		cframe = baseCF * CFrame.new(0, plinthTopY + 3.2, length * 0.5 + 0.14),
		size = Vector3.new(3.6, 6.4, 0.25),
		color = C.TIMBER_MID,
		material = Enum.Material.WoodPlanks,
		materialVariant = woodVar,
		parent = model,
	})
	if width >= 18 then
		for _, xSide in { -1, 1 } do
			buildShojiWindow(
				model,
				`FrontShoji_{xSide}`,
				baseCF * CFrame.new(xSide * (width * 0.28), plinthTopY + 4.4, length * 0.5 + 0.1),
				4.2,
				3.4,
				wear,
				rng,
				wear == "dilapidated" and xSide == 1
			)
		end
	else
		buildShojiWindow(
			model,
			"FrontShoji_C",
			baseCF * CFrame.new(width * 0.26, plinthTopY + 4.4, length * 0.5 + 0.1),
			3.8,
			3.2,
			wear,
			rng,
			wear == "dilapidated"
		)
	end

	-- Side shoji windows (±X)
	for _, xSide in { -1, 1 } do
		buildShojiWindow(
			model,
			`SideShoji_{xSide}`,
			baseCF
				* CFrame.new(xSide * (width * 0.5 + 0.1), plinthTopY + 4.4, 0)
				* CFrame.Angles(0, xSide * math.rad(90), 0),
			4.0,
			3.2,
			wear,
			rng,
			(wear == "dilapidated") or (wear == "heavy" and xSide == -1)
		)
	end

	-- Corner timber posts
	for _, xSide in { -1, 1 } do
		for _, zSide in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `Post_{xSide}_{zSide}`,
				cframe = baseCF * CFrame.new(
					xSide * (width * 0.5 + 0.12),
					plinthTopY + wallH * 0.5,
					zSide * (length * 0.5 + 0.12)
				),
				size = Vector3.new(0.65, wallH + 0.2, 0.65),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = model,
			})
		end
	end

	-- Full weathered Miyama irimoya thatched roof
	KayabukiHouseBuilder.BuildIrimoyaRoof(model, config.name, baseCF, width, length, eaveY, {
		hollowInterior = false,
		thatchTone = config.thatchTone or C.THATCH_MAIN,
		ridgePegCount = if width >= 20 then 7 else 5,
		wearLevel = wear,
		seed = seed,
		roofPatchStyle = config.roofPatchStyle or "none",
		addChimney = config.addChimney,
	})

	-- Optional engawa veranda porch + bench on local +Z face (keep PorchBench exact!)
	local porchBenchTopCF: CFrame? = nil
	if config.withPorch then
		local porchZ = length * 0.5 + 2.5
		GrayboxPrimitives.MakePart({
			name = "PorchDeck",
			cframe = baseCF * CFrame.new(0, 0.55, porchZ),
			size = Vector3.new(width - 0.6, 1.1, 4.4),
			color = C.TIMBER_MID,
			material = Enum.Material.WoodPlanks,
			materialVariant = woodVar,
			parent = model,
		})
		for _, xSide in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `PorchPost_{xSide}`,
				cframe = baseCF * CFrame.new(xSide * (width * 0.42), 4.6, porchZ + 1.8),
				size = Vector3.new(0.5, 7.4, 0.5),
				color = C.CEDAR_DARK,
				material = Enum.Material.Wood,
				materialVariant = woodVar,
				parent = model,
			})
		end
		GrayboxPrimitives.MakePart({
			name = "PorchAwning",
			cframe = baseCF
				* CFrame.new(0, 8.1, porchZ + 0.25)
				* CFrame.Angles(math.rad(-13), 0, 0),
			size = Vector3.new(width + 1.8, 0.55, 5.2),
			color = C.THATCH_EAVE_DARK,
			material = Enum.Material.Grass,
			materialVariant = mossVar,
			parent = model,
		})
		local benchCenter = baseCF * CFrame.new(0, 1.65, porchZ + 0.85)
		GrayboxPrimitives.MakePart({
			name = "PorchBench",
			cframe = benchCenter,
			size = Vector3.new(6.2, 1.1, 2.0),
			color = C.TIMBER_LIGHT,
			material = Enum.Material.WoodPlanks,
			materialVariant = woodVar,
			parent = model,
		})
		-- Exact top surface center of the porch bench (+0.55 above bench center)
		porchBenchTopCF = benchCenter * CFrame.new(0, 0.55, 0)
	end

	-- Uneven weathered firewood stack beside side wall
	for row = 0, 2 do
		local skewYaw = math.rad(rng:NextNumber(-5, 5))
		local xJitter = rng:NextNumber(-0.18, 0.18)
		GrayboxPrimitives.MakePart({
			name = `Firewood_{row}`,
			cframe = baseCF
				* CFrame.new(width * 0.5 + 1.5 + xJitter, 0.45 + row * 0.58, -2.0)
				* CFrame.Angles(0, skewYaw, 0),
			size = Vector3.new(1.3, 0.55, 3.6 - row * 0.22),
			color = if row % 2 == 0 then C.TIMBER_MID else C.CEDAR_DARK,
			material = Enum.Material.Wood,
			parent = model,
		})
	end

	-- Rural clutter & base weed tuft against plinth corner
	addHouseClutter(
		model,
		"Clutter",
		baseCF * CFrame.new(-width * 0.5 - 1.5, 0, length * 0.35),
		rng
	)
	local tuftWorld = (baseCF * CFrame.new(width * 0.5 + 1.45, 0, length * 0.45)).Position
	local tuftLocal = tuftWorld - v(0, 0, 0)
	VillageFoliageBuilder.BuildGrassTuft(model, "BaseWeedTuft", tuftLocal, 0.9, seed + 50)

	return model, baseCF, porchBenchTopCF
end

return table.freeze(KayabukiHouseBuilder)
