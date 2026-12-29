--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent:WaitForChild("GrayboxPrimitives"))

local CHAPTER_NAME = ChapterConfig.Chapters.Mansion
local FOLDER_NAME = "MansionPrototype"

-- Offset far from Chapter1 (origin around 0,0,0) so both chapters coexist cleanly.
local ORIGIN = Vector3.new(2000, 0, 0)

local DEBRIS_FOLDER_NAMES: { [string]: boolean } = {
	RuntimeDebris = true,
	CollapseDebris = true,
	HallwayDebris = true,
	Debris = true,
}

local MansionBuilder = {}

local currentFolder: Folder? = nil
local trackedGates: { BasePart } = {}
local trackedTrophyParts: { BasePart } = {}
local trackedHallwaySegments: { BasePart } = {}
local trackedCar: Model? = nil

local function facePlusZ(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, 1))
end

local function faceMinusZ(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(0, 0, -1))
end

local function facePlusX(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(1, 0, 0))
end

local function faceMinusX(pos: Vector3): CFrame
	return CFrame.lookAt(pos, pos + Vector3.new(-1, 0, 0))
end

local function saveInitialState(part: BasePart)
	part:SetAttribute("InitialCFrame", part.CFrame)
	part:SetAttribute("InitialTransparency", part.Transparency)
	part:SetAttribute("InitialCanCollide", part.CanCollide)
end

local function restorePartInitialState(part: BasePart)
	local initialCFrame = part:GetAttribute("InitialCFrame")
	if typeof(initialCFrame) == "CFrame" then
		part.CFrame = initialCFrame
	end
	local initialTransparency = part:GetAttribute("InitialTransparency")
	if type(initialTransparency) == "number" then
		part.Transparency = initialTransparency
	else
		part.Transparency = 0
	end
	local initialCanCollide = part:GetAttribute("InitialCanCollide")
	if type(initialCanCollide) == "boolean" then
		part.CanCollide = initialCanCollide
	end
	part.Anchored = true
end

local function addCeilingLight(
	parent: Instance,
	pos: Vector3,
	size: Vector3?,
	color: Color3?,
	brightness: number?,
	range: number?
)
	local resolvedColor = color or Color3.fromRGB(255, 240, 210)
	local fixture = GrayboxPrimitives.MakePart({
		name = "CeilingLight",
		position = pos,
		size = size or Vector3.new(6, 0.3, 1.4),
		color = resolvedColor,
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})
	local light = Instance.new("PointLight")
	light.Brightness = brightness or 1.0
	light.Range = range or 34
	light.Color = resolvedColor
	light.Parent = fixture
end

local function addOverheadSignRig(
	parent: Instance,
	namePrefix: string,
	signPos: Vector3,
	signSize: Vector3,
	roomCenterX: number,
	roomWidth: number,
	ceilingY: number,
	beamColor: Color3?
)
	local color = beamColor or Color3.fromRGB(92, 74, 48)
	local topY = signPos.Y + signSize.Y * 0.5
	GrayboxPrimitives.MakePart({
		name = `{namePrefix}_Crossbar`,
		position = Vector3.new(roomCenterX, topY + 0.25, signPos.Z - 0.25),
		size = Vector3.new(roomWidth, 0.5, 0.45),
		color = color,
		material = Enum.Material.Metal,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})

	local rodHeight = ceilingY - topY
	if rodHeight > 0.2 then
		for _, xSign in { -1, 1 } do
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Strut_{if xSign < 0 then "L" else "R"}`,
				position = Vector3.new(
					signPos.X + xSign * (signSize.X * 0.35),
					topY + rodHeight * 0.5,
					signPos.Z - 0.25
				),
				size = Vector3.new(0.28, rodHeight, 0.28),
				color = color,
				material = Enum.Material.Metal,
				canCollide = false,
				castShadow = false,
				parent = parent,
			})
		end
	end
end

local function addDoorSurfaceLabel(
	door: Part,
	title: string,
	accentColor: Color3,
	showSlats: boolean
)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = `DoorGui_{face.Name}`
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 20
		gui.MaxDistance = 120
		gui.Parent = door

		local bg = Instance.new("Frame")
		bg.Size = UDim2.fromScale(1, 1)
		bg.BackgroundTransparency = 1
		bg.Parent = gui

		if showSlats then
			for i = 1, 7 do
				local slat = Instance.new("Frame")
				slat.Size = UDim2.fromScale(1, 0.03)
				slat.Position = UDim2.fromScale(0, (i - 0.5) / 7 - 0.015)
				slat.BackgroundColor3 = Color3.fromRGB(48, 52, 60)
				slat.BorderSizePixel = 0
				slat.Parent = bg
			end
		end

		local stripe = Instance.new("Frame")
		stripe.Size = UDim2.fromScale(1, 0.2)
		stripe.Position = UDim2.fromScale(0, 0.4)
		stripe.BackgroundColor3 = accentColor
		stripe.BorderSizePixel = 0
		stripe.Parent = bg

		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = title
		label.TextColor3 = Color3.fromRGB(20, 20, 24)
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.Parent = stripe
	end
end

local function makeTrophyPart(
	parent: Instance,
	name: string,
	cframe: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = GrayboxPrimitives.MakePart({
		name = name,
		cframe = cframe,
		size = size,
		color = color,
		material = material,
		canCollide = false,
		castShadow = true,
		parent = parent,
	})
	saveInitialState(part)
	table.insert(trackedTrophyParts, part)
	return part
end

local function buildPedestalAndTrophy(room: Instance)
	local pedestalCenter = ORIGIN + Vector3.new(0, 0, -22)

	local pedestalModel = Instance.new("Model")
	pedestalModel.Name = "MansionPedestalModel"
	pedestalModel.Parent = room

	-- Stepped ornate marble & gold base
	GrayboxPrimitives.MakePart({
		name = "PedestalBase",
		position = pedestalCenter + Vector3.new(0, 0.35, 0),
		size = Vector3.new(5.6, 0.7, 5.6),
		color = Color3.fromRGB(218, 208, 192),
		material = Enum.Material.Marble,
		parent = pedestalModel,
	})
	GrayboxPrimitives.MakePart({
		name = "PedestalGoldTrimBottom",
		position = pedestalCenter + Vector3.new(0, 0.8, 0),
		size = Vector3.new(4.8, 0.2, 4.8),
		color = Color3.fromRGB(228, 186, 54),
		material = Enum.Material.Metal,
		parent = pedestalModel,
	})

	-- Main interactable pedestal column (tagged with both MansionPedestal and Interactable)
	local pedestalCore = GrayboxPrimitives.MakePart({
		name = Tags.InteractableIds.MansionPedestal,
		position = pedestalCenter + Vector3.new(0, 2.3, 0),
		size = Vector3.new(3.4, 2.8, 3.4),
		color = Color3.fromRGB(232, 224, 208),
		material = Enum.Material.Marble,
		parent = pedestalModel,
	})
	GrayboxPrimitives.TagInstance(pedestalCore, Tags.Names.MansionPedestal, {
		[Tags.Attributes.Id] = Tags.InteractableIds.MansionPedestal,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	GrayboxPrimitives.TagInstance(pedestalCore, Tags.Names.Interactable, {
		[Tags.Attributes.Id] = Tags.InteractableIds.MansionPedestal,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	pedestalModel.PrimaryPart = pedestalCore

	GrayboxPrimitives.MakePart({
		name = "PedestalGoldTrimTop",
		position = pedestalCenter + Vector3.new(0, 3.8, 0),
		size = Vector3.new(4.2, 0.22, 4.2),
		color = Color3.fromRGB(228, 186, 54),
		material = Enum.Material.Metal,
		parent = pedestalModel,
	})

	-- Velvet royal cushion on top
	GrayboxPrimitives.MakePart({
		name = "RoyalCushion",
		position = pedestalCenter + Vector3.new(0, 4.15, 0),
		size = Vector3.new(3.6, 0.48, 3.0),
		color = Color3.fromRGB(165, 22, 34),
		material = Enum.Material.Fabric,
		parent = pedestalModel,
	})

	-- Comical Royal Underwear Trophy displayed upright on top of the cushion, facing +Z (spawn)
	local trophyModel = Instance.new("Model")
	trophyModel.Name = "RoyalUnderwearTrophy"
	trophyModel.Parent = pedestalModel

	local trophyCenter = pedestalCenter + Vector3.new(0, 5.45, 0)
	trophyModel:SetAttribute("InitialCFrame", CFrame.new(trophyCenter))

	local goldColor = Color3.fromRGB(255, 208, 48)
	local fabricWhite = Color3.fromRGB(248, 244, 232)
	local royalRed = Color3.fromRGB(190, 28, 38)

	-- Thick ornate gold waistband
	local waistband = makeTrophyPart(
		trophyModel,
		"Waistband",
		CFrame.new(trophyCenter + Vector3.new(0, 0.65, 0)),
		Vector3.new(3.4, 0.55, 0.65),
		goldColor,
		Enum.Material.Metal
	)
	trophyModel.PrimaryPart = waistband

	-- Royal briefs upper body
	makeTrophyPart(
		trophyModel,
		"GarmentUpper",
		CFrame.new(trophyCenter + Vector3.new(0, 0.05, 0)),
		Vector3.new(3.2, 0.72, 0.56),
		fabricWhite,
		Enum.Material.Fabric
	)
	-- Tapered lower center panel
	makeTrophyPart(
		trophyModel,
		"GarmentLower",
		CFrame.new(trophyCenter + Vector3.new(0, -0.58, 0)),
		Vector3.new(1.5, 0.62, 0.56),
		fabricWhite,
		Enum.Material.Fabric
	)
	-- Angled gold leg trims
	makeTrophyPart(
		trophyModel,
		"LeftLegTrim",
		CFrame.new(trophyCenter + Vector3.new(-1.12, -0.52, 0)) * CFrame.Angles(0, 0, math.rad(-42)),
		Vector3.new(1.25, 0.22, 0.62),
		goldColor,
		Enum.Material.Metal
	)
	makeTrophyPart(
		trophyModel,
		"RightLegTrim",
		CFrame.new(trophyCenter + Vector3.new(1.12, -0.52, 0)) * CFrame.Angles(0, 0, math.rad(42)),
		Vector3.new(1.25, 0.22, 0.62),
		goldColor,
		Enum.Material.Metal
	)
	-- Tiny royal crest dot on the front center
	makeTrophyPart(
		trophyModel,
		"RoyalCrest",
		CFrame.new(trophyCenter + Vector3.new(0, 0.05, 0.31)),
		Vector3.new(0.75, 0.5, 0.1),
		royalRed,
		Enum.Material.Neon
	)

	-- Oversized glowing cyan garage keycard clipped directly to the waistband (+Z face)
	local keycardCFrame = CFrame.lookAt(
		trophyCenter + Vector3.new(1.15, 0.52, 0.48),
		trophyCenter + Vector3.new(1.15, 0.52, 1.48)
	) * CFrame.Angles(0, 0, math.rad(-14))

	local keycard = makeTrophyPart(
		trophyModel,
		"KeycardProp",
		keycardCFrame,
		Vector3.new(1.55, 0.98, 0.14),
		Color3.fromRGB(32, 178, 208),
		Enum.Material.SmoothPlastic
	)

	-- Clip clasp joining the keycard to the gold waistband
	makeTrophyPart(
		trophyModel,
		"KeycardClip",
		CFrame.new(trophyCenter + Vector3.new(0.95, 0.85, 0.38)),
		Vector3.new(0.32, 0.4, 0.22),
		Color3.fromRGB(220, 228, 236),
		Enum.Material.Metal
	)

	local keyGui = Instance.new("SurfaceGui")
	keyGui.Name = "KeycardGui"
	keyGui.Face = Enum.NormalId.Front
	keyGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	keyGui.PixelsPerStud = 40
	keyGui.LightInfluence = 0
	keyGui.Brightness = 0.85
	keyGui.MaxDistance = 80
	keyGui.Parent = keycard

	local keyBg = Instance.new("Frame")
	keyBg.Size = UDim2.fromScale(1, 1)
	keyBg.BackgroundColor3 = Color3.fromRGB(42, 196, 224)
	keyBg.BorderSizePixel = 0
	keyBg.Parent = keyGui

	local keyStripe = Instance.new("Frame")
	keyStripe.Size = UDim2.fromScale(1, 0.22)
	keyStripe.Position = UDim2.fromScale(0, 0.08)
	keyStripe.BackgroundColor3 = Color3.fromRGB(16, 44, 68)
	keyStripe.BorderSizePixel = 0
	keyStripe.Parent = keyBg

	local keyLabel = Instance.new("TextLabel")
	keyLabel.Size = UDim2.fromScale(0.92, 0.56)
	keyLabel.Position = UDim2.fromScale(0.04, 0.36)
	keyLabel.BackgroundTransparency = 1
	keyLabel.Text = "GARAGE KEY"
	keyLabel.TextColor3 = Color3.fromRGB(10, 24, 38)
	keyLabel.TextScaled = true
	keyLabel.Font = Enum.Font.GothamBlack
	keyLabel.Parent = keyBg

	local keyLight = Instance.new("PointLight")
	keyLight.Color = Color3.fromRGB(70, 235, 255)
	keyLight.Brightness = 0.6
	keyLight.Range = 10
	keyLight.Parent = keycard

	-- Overhead spotlight illuminating the pedestal
	local spotHolder = GrayboxPrimitives.MakePart({
		name = "PedestalSpotlight",
		position = pedestalCenter + Vector3.new(0, 15.6, 0),
		size = Vector3.new(2.2, 0.4, 2.2),
		color = Color3.fromRGB(255, 245, 200),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = pedestalModel,
	})
	local spotLight = Instance.new("SpotLight")
	spotLight.Face = Enum.NormalId.Bottom
	spotLight.Brightness = 1.45
	spotLight.Range = 22
	spotLight.Angle = 48
	spotLight.Color = Color3.fromRGB(255, 240, 195)
	spotLight.Parent = spotHolder

	-- Flanking gold stanchions with draped crimson velvet ropes (front +Z approach stays wide open)
	for _, xSide in { -5.5, 5.5 } do
		for _, zOff in { -2.8, 2.8 } do
			local postPos = pedestalCenter + Vector3.new(xSide, 0, zOff)
			GrayboxPrimitives.MakePart({
				name = `StanchionBase_{xSide}_{zOff}`,
				position = postPos + Vector3.new(0, 0.2, 0),
				size = Vector3.new(1.2, 0.4, 1.2),
				color = Color3.fromRGB(228, 186, 54),
				material = Enum.Material.Metal,
				parent = pedestalModel,
			})
			GrayboxPrimitives.MakePart({
				name = `StanchionPost_{xSide}_{zOff}`,
				position = postPos + Vector3.new(0, 1.9, 0),
				size = Vector3.new(0.35, 3.0, 0.35),
				color = Color3.fromRGB(228, 186, 54),
				material = Enum.Material.Metal,
				parent = pedestalModel,
			})
			GrayboxPrimitives.MakePart({
				name = `StanchionFinial_{xSide}_{zOff}`,
				position = postPos + Vector3.new(0, 3.55, 0),
				size = Vector3.new(0.5, 0.5, 0.5),
				shape = Enum.PartType.Ball,
				color = Color3.fromRGB(242, 202, 68),
				material = Enum.Material.Metal,
				canCollide = false,
				parent = pedestalModel,
			})
		end
		-- 3 curved draped crimson velvet rope segments joining Z = -2.8 to Z = +2.8
		local pStart = pedestalCenter + Vector3.new(xSide, 2.95, -2.8)
		local pEnd = pedestalCenter + Vector3.new(xSide, 2.95, 2.8)
		local ropeSegs = 3
		for s = 1, ropeSegs do
			local t0 = (s - 1) / ropeSegs
			local t1 = s / ropeSegs
			local a = pStart:Lerp(pEnd, t0) - Vector3.new(0, 4 * 0.75 * t0 * (1 - t0), 0)
			local b = pStart:Lerp(pEnd, t1) - Vector3.new(0, 4 * 0.75 * t1 * (1 - t1), 0)
			local len = (b - a).Magnitude
			local mid = (a + b) * 0.5
			GrayboxPrimitives.MakePart({
				name = `VelvetRope_{xSide}_{s}`,
				cframe = CFrame.lookAt(mid, b) * CFrame.Angles(0, math.rad(90), 0),
				size = Vector3.new(len + 0.08, 0.22, 0.22),
				shape = Enum.PartType.Cylinder,
				color = Color3.fromRGB(165, 22, 34),
				material = Enum.Material.Fabric,
				canCollide = false,
				parent = pedestalModel,
			})
		end
	end
end

local function makeMansionMovingPlatform(
	parent: Instance,
	name: string,
	position: Vector3,
	size: Vector3,
	axis: string,
	distance: number,
	speed: number,
	phase: number
): Part
	local platform = GrayboxPrimitives.MakePart({
		name = name,
		position = position,
		size = size,
		color = Color3.fromRGB(224, 180, 56),
		material = Enum.Material.Metal,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(platform, Tags.Names.MovingPlatform, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.Axis] = axis,
		[Tags.Attributes.Distance] = distance,
		[Tags.Attributes.Speed] = speed,
		[Tags.Attributes.Phase] = phase,
	})

	local gui = Instance.new("SurfaceGui")
	gui.Name = "MansionMovingGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 20
	gui.MaxDistance = 120
	gui.Parent = platform

	local label = Instance.new("TextLabel")
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromOffset(size.X * 18, size.Z * 16)
	label.Rotation = 90
	label.BackgroundTransparency = 1
	label.Text = "←\u{00A0}◆\u{00A0}→"
	label.TextColor3 = Color3.fromRGB(48, 22, 18)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBlack
	label.Parent = gui

	return platform
end

local function makeMansionSweeper(
	parent: Instance,
	name: string,
	position: Vector3,
	size: Vector3,
	mode: string,
	axis: string,
	distance: number,
	speed: number,
	phase: number
): Part
	local beam = GrayboxPrimitives.MakePart({
		name = name,
		position = position,
		size = size,
		color = Color3.fromRGB(255, 68, 52),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(beam, Tags.Names.SweepingHazard, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.Mode] = mode,
		[Tags.Attributes.Axis] = axis,
		[Tags.Attributes.Distance] = distance,
		[Tags.Attributes.Speed] = speed,
		[Tags.Attributes.Phase] = phase,
		[Tags.Attributes.FailureReason] = "HitBySweeper",
	})
	return beam
end

local function buildGrandFoyer(parent: Instance)
	-- Interior X: [-15, 15] (30 wide), Y: [0, 18], Z: [100, 190] (90 long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"GrandFoyer",
		ORIGIN + Vector3.new(0, 9, 145),
		Vector3.new(30, 18, 90),
		Color3.fromRGB(128, 44, 50),
		Color3.fromRGB(108, 88, 66),
		{
			omitFloor = true,
			minusZ = { width = 12, height = 12, offset = 0 },
		}
	)

	-- Entry landing (Z: 170 to 190, top Y=0; inset X to avoid coplanar overlap with pit walls)
	GrayboxPrimitives.MakePart({
		name = "FoyerEntryLanding",
		position = ORIGIN + Vector3.new(0, -6, 180),
		size = Vector3.new(30, 12, 20),
		color = Color3.fromRGB(122, 98, 72),
		material = Enum.Material.Marble,
		parent = room,
	})
	-- Far gallery landing (Z: 100 to 112, top Y=0; inset X to avoid coplanar overlap with pit walls)
	GrayboxPrimitives.MakePart({
		name = "FoyerExitLanding",
		position = ORIGIN + Vector3.new(0, -6, 106),
		size = Vector3.new(30, 12, 12),
		color = Color3.fromRGB(122, 98, 72),
		material = Enum.Material.Marble,
		parent = room,
	})

	-- Pit floor & side pit walls (Y=-12 to Y=0)
	GrayboxPrimitives.MakePart({
		name = "FoyerPitFloor",
		position = ORIGIN + Vector3.new(0, -12.5, 145),
		size = Vector3.new(32, 1, 90),
		color = Color3.fromRGB(36, 20, 22),
		material = Enum.Material.Concrete,
		parent = room,
	})
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "FoyerPitWall_MinusX" else "FoyerPitWall_PlusX",
			position = ORIGIN + Vector3.new(xSign * 15.5, -6, 145),
			size = Vector3.new(1, 12, 90),
			color = Color3.fromRGB(82, 32, 36),
			material = Enum.Material.Concrete,
			parent = room,
		})
	end

	-- Sunken security laser pit hazard (Z: 112 to 170)
	local pitHazard = GrayboxPrimitives.MakePart({
		name = "FoyerPitHazard",
		position = ORIGIN + Vector3.new(0, -8.8, 141),
		size = Vector3.new(30, 4.5, 58),
		color = Color3.fromRGB(220, 42, 52),
		material = Enum.Material.Neon,
		transparency = 0.42,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(pitHazard, Tags.Names.HazardVolume, {
		[Tags.Attributes.Kind] = Tags.HazardKinds.Pit,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Spawn pad & starting checkpoint facing -Z toward chandelier chasm
	local spawnPad = GrayboxPrimitives.MakeSpawnPad(
		room,
		CHAPTER_NAME,
		ORIGIN + Vector3.new(0, 0.15, 184),
		Vector3.new(6, 0.3, 6)
	)
	spawnPad.Enabled = false
	spawnPad.CFrame = faceMinusZ(ORIGIN + Vector3.new(0, 0.15, 184))

	local startCheckpoint = GrayboxPrimitives.MakeCheckpointPad(
		room,
		"MansionStart",
		CHAPTER_NAME,
		ORIGIN + Vector3.new(0, 0.1, 176),
		Vector3.new(8, 0.2, 6)
	)
	startCheckpoint.CFrame = faceMinusZ(ORIGIN + Vector3.new(0, 0.1, 176))

	-- Chandelier Chasm Obby platforms
	GrayboxPrimitives.MakePart({
		name = "FoyerBalcony_1",
		position = ORIGIN + Vector3.new(0, -0.5, 162),
		size = Vector3.new(9.5, 1.2, 6.0),
		color = Color3.fromRGB(168, 32, 40),
		material = Enum.Material.Fabric,
		parent = room,
	})
	makeMansionMovingPlatform(
		room,
		"FoyerSlider_1",
		ORIGIN + Vector3.new(0, -0.5, 152),
		Vector3.new(8.5, 1.2, 6.5),
		"X",
		6.0,
		1.25,
		0
	)
	GrayboxPrimitives.MakePart({
		name = "FoyerChandelierIsland",
		position = ORIGIN + Vector3.new(0, -0.5, 139),
		size = Vector3.new(18, 1.2, 14),
		color = Color3.fromRGB(218, 206, 186),
		material = Enum.Material.Marble,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ChandelierHub",
		position = ORIGIN + Vector3.new(0, 0.9, 139),
		size = Vector3.new(2.4, 1.8, 2.4),
		color = Color3.fromRGB(228, 186, 54),
		material = Enum.Material.Metal,
		parent = room,
	})
	makeMansionSweeper(
		room,
		"FoyerSpinSweeper",
		ORIGIN + Vector3.new(0, 1.35, 139),
		Vector3.new(16, 0.75, 0.75),
		"Spin",
		"Y",
		0,
		1.45,
		0
	)
	makeMansionMovingPlatform(
		room,
		"FoyerSlider_2",
		ORIGIN + Vector3.new(0, -0.5, 125),
		Vector3.new(8.5, 1.2, 6.5),
		"X",
		6.0,
		1.3,
		math.pi
	)
	GrayboxPrimitives.MakePart({
		name = "FoyerBalcony_2",
		position = ORIGIN + Vector3.new(0, -0.5, 116.5),
		size = Vector3.new(9.5, 1.2, 5.5),
		color = Color3.fromRGB(168, 32, 40),
		material = Enum.Material.Fabric,
		parent = room,
	})

	local foyerSignPos = ORIGIN + Vector3.new(0, 14.2, 170)
	local foyerSignSize = Vector3.new(15, 2.0, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"BIG KIM'S PALACE — CHANDELIER FOYER",
		facePlusZ(foyerSignPos),
		foyerSignSize,
		Color3.fromRGB(64, 18, 22),
		Color3.fromRGB(255, 222, 96)
	)
	addOverheadSignRig(
		room,
		"FoyerSignRig",
		foyerSignPos,
		foyerSignSize,
		ORIGIN.X,
		30,
		18,
		Color3.fromRGB(182, 146, 52)
	)
	GrayboxPrimitives.MakeSign(
		room,
		"PORTRAIT LASER GALLERY →",
		facePlusZ(ORIGIN + Vector3.new(0, 13.6, 100.4)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(52, 22, 24),
		Color3.fromRGB(255, 140, 120)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"MansionFoyer",
		CHAPTER_NAME,
		CFrame.new(ORIGIN + Vector3.new(0, 5, 178)),
		Vector3.new(26, 10, 14)
	)

	addCeilingLight(room, ORIGIN + Vector3.new(0, 17.6, 176), Vector3.new(8, 0.3, 1.8))
	addCeilingLight(room, ORIGIN + Vector3.new(0, 17.6, 139), Vector3.new(10, 0.3, 2.0))
	addCeilingLight(room, ORIGIN + Vector3.new(0, 17.6, 108), Vector3.new(8, 0.3, 1.8))
end

local function buildPortraitGallery(parent: Instance)
	-- Interior X: [-10, 10] (20 wide), Y: [0, 16], Z: [1, 99] (98 long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"PortraitGallery",
		ORIGIN + Vector3.new(0, 8, 50),
		Vector3.new(20, 16, 98),
		Color3.fromRGB(112, 38, 44),
		Color3.fromRGB(96, 82, 68),
		{
			plusZ = { fullOpen = true },
			minusZ = { fullOpen = true },
		}
	)

	local galleryCheckpoint = GrayboxPrimitives.MakeCheckpointPad(
		room,
		"MansionGallery",
		CHAPTER_NAME,
		ORIGIN + Vector3.new(0, 0.1, 93),
		Vector3.new(8, 0.2, 6)
	)
	galleryCheckpoint.CFrame = faceMinusZ(ORIGIN + Vector3.new(0, 0.1, 93))

	-- Red carpet runner
	GrayboxPrimitives.MakePart({
		name = "GalleryCarpet",
		position = ORIGIN + Vector3.new(0, 0.04, 50),
		size = Vector3.new(8.0, 0.08, 96),
		color = Color3.fromRGB(158, 24, 34),
		material = Enum.Material.Fabric,
		canCollide = false,
		castShadow = false,
		parent = room,
	})

	-- Decorative gilded portraits along both walls with unique procedural royal artwork
	local portraitSpecs = {
		{
			title = "BIG KIM I",
			sub = "1998 — FOREVER",
			bg = Color3.fromRGB(118, 24, 34),
			accent = Color3.fromRGB(242, 198, 64),
			emblem = "★",
		},
		{
			title = "GLORIOUS HAIR",
			sub = "STYLE #01",
			bg = Color3.fromRGB(28, 56, 98),
			accent = Color3.fromRGB(238, 196, 72),
			emblem = "▲",
		},
		{
			title = "SUPREME SNOOZE",
			sub = "ROYAL NAP",
			bg = Color3.fromRGB(64, 32, 78),
			accent = Color3.fromRGB(244, 206, 86),
			emblem = "◆",
		},
		{
			title = "GOLF SCORE: 18",
			sub = "HOLE-IN-ONE",
			bg = Color3.fromRGB(28, 78, 52),
			accent = Color3.fromRGB(246, 212, 82),
			emblem = "●",
		},
		{
			title = "BEST DRESSED",
			sub = "GOLD WAISTBAND",
			bg = Color3.fromRGB(132, 62, 24),
			accent = Color3.fromRGB(252, 216, 92),
			emblem = "■",
		},
		{
			title = "PARADE JUDGE",
			sub = "CLAP SCORE 10/10",
			bg = Color3.fromRGB(98, 22, 46),
			accent = Color3.fromRGB(240, 198, 68),
			emblem = "★",
		},
		{
			title = "WIFI BANNER",
			sub = "NO BAO ALLOWED",
			bg = Color3.fromRGB(32, 48, 72),
			accent = Color3.fromRGB(224, 92, 82),
			emblem = "!",
		},
		{
			title = "ETERNAL SMILE",
			sub = "MANDATORY",
			bg = Color3.fromRGB(82, 58, 24),
			accent = Color3.fromRGB(248, 214, 96),
			emblem = "◆",
		},
	}
	local portraitIdx = 0
	for i, zPos in { 84, 64, 44, 24 } do
		for _, xSide in { -9.75, 9.75 } do
			portraitIdx += 1
			local spec = portraitSpecs[portraitIdx] or portraitSpecs[1]
			local canvasX = if xSide < 0 then -9.52 else 9.52
			local canvasCF = if xSide < 0
				then facePlusX(ORIGIN + Vector3.new(canvasX, 8.5, zPos))
				else faceMinusX(ORIGIN + Vector3.new(canvasX, 8.5, zPos))
			GrayboxPrimitives.MakePart({
				name = `PortraitFrame_{i}_{if xSide < 0 then "W" else "E"}`,
				position = ORIGIN + Vector3.new(xSide, 8.5, zPos),
				size = Vector3.new(0.35, 6.2, 5.2),
				color = Color3.fromRGB(228, 186, 54),
				material = Enum.Material.Metal,
				canCollide = false,
				parent = room,
			})
			local canvas = GrayboxPrimitives.MakePart({
				name = `PortraitCanvas_{i}_{if xSide < 0 then "W" else "E"}`,
				cframe = canvasCF,
				size = Vector3.new(4.2, 5.2, 0.12),
				color = spec.bg,
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				parent = room,
			})

			local pGui = Instance.new("SurfaceGui")
			pGui.Name = "PortraitArtGui"
			pGui.Face = Enum.NormalId.Front
			pGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
			pGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			pGui.PixelsPerStud = 36
			pGui.LightInfluence = 0.2
			pGui.MaxDistance = 120
			pGui.Parent = canvas

			local pBg = Instance.new("Frame")
			pBg.Size = UDim2.fromScale(1, 1)
			pBg.BackgroundColor3 = spec.bg
			pBg.BorderSizePixel = 0
			pBg.ZIndex = 1
			pBg.Parent = pGui

			local pBorder = Instance.new("Frame")
			pBorder.AnchorPoint = Vector2.new(0.5, 0.5)
			pBorder.Position = UDim2.fromScale(0.5, 0.5)
			pBorder.Size = UDim2.fromScale(0.9, 0.92)
			pBorder.BackgroundTransparency = 1
			pBorder.ZIndex = 2
			pBorder.Parent = pBg

			local pStroke = Instance.new("UIStroke")
			pStroke.Color = spec.accent
			pStroke.Thickness = 4
			pStroke.Parent = pBorder

			-- Layered stylized Big Kim bust portrait silhouette inside gilded oval mat
			local oval = Instance.new("Frame")
			oval.AnchorPoint = Vector2.new(0.5, 0.4)
			oval.Position = UDim2.fromScale(0.5, 0.38)
			oval.Size = UDim2.fromScale(0.68, 0.58)
			oval.BackgroundColor3 = Color3.fromRGB(28, 22, 24)
			oval.BorderSizePixel = 0
			oval.ClipsDescendants = true
			oval.ZIndex = 3
			oval.Parent = pBorder

			local ovalCorner = Instance.new("UICorner")
			ovalCorner.CornerRadius = UDim.new(0.5, 0)
			ovalCorner.Parent = oval

			local ovalStroke = Instance.new("UIStroke")
			ovalStroke.Color = spec.accent
			ovalStroke.Thickness = 3
			ovalStroke.Parent = oval

			-- Suit shoulders
			local shoulders = Instance.new("Frame")
			shoulders.AnchorPoint = Vector2.new(0.5, 1)
			shoulders.Position = UDim2.fromScale(0.5, 1.08)
			shoulders.Size = UDim2.fromScale(0.84, 0.42)
			shoulders.BackgroundColor3 = Color3.fromRGB(36, 40, 48)
			shoulders.BorderSizePixel = 0
			shoulders.ZIndex = 4
			shoulders.Parent = oval
			local shCorner = Instance.new("UICorner")
			shCorner.CornerRadius = UDim.new(0.35, 0)
			shCorner.Parent = shoulders

			-- White shirt collar & crimson tie
			local collar = Instance.new("Frame")
			collar.AnchorPoint = Vector2.new(0.5, 0)
			collar.Position = UDim2.fromScale(0.5, 0.04)
			collar.Size = UDim2.fromScale(0.28, 0.42)
			collar.BackgroundColor3 = Color3.fromRGB(242, 238, 228)
			collar.BorderSizePixel = 0
			collar.ZIndex = 5
			collar.Parent = shoulders
			local tie = Instance.new("Frame")
			tie.AnchorPoint = Vector2.new(0.5, 0)
			tie.Position = UDim2.fromScale(0.5, 0.14)
			tie.Size = UDim2.fromScale(0.11, 0.56)
			tie.BackgroundColor3 = Color3.fromRGB(192, 34, 42)
			tie.BorderSizePixel = 0
			tie.ZIndex = 6
			tie.Parent = shoulders

			-- Gold medal badge on lapel
			local medal = Instance.new("Frame")
			medal.Position = UDim2.fromScale(0.18, 0.24)
			medal.Size = UDim2.fromScale(0.14, 0.24)
			medal.BackgroundColor3 = spec.accent
			medal.BorderSizePixel = 0
			medal.ZIndex = 6
			medal.Parent = shoulders
			local medalCorner = Instance.new("UICorner")
			medalCorner.CornerRadius = UDim.new(0.5, 0)
			medalCorner.Parent = medal

			-- Head oval & iconic flat-top haircut
			local headFrame = Instance.new("Frame")
			headFrame.AnchorPoint = Vector2.new(0.5, 0.5)
			headFrame.Position = UDim2.fromScale(0.5, 0.44)
			headFrame.Size = UDim2.fromScale(0.46, 0.46)
			headFrame.BackgroundColor3 = Color3.fromRGB(236, 198, 162)
			headFrame.BorderSizePixel = 0
			headFrame.ZIndex = 5
			headFrame.Parent = oval
			local headCorner = Instance.new("UICorner")
			headCorner.CornerRadius = UDim.new(0.42, 0)
			headCorner.Parent = headFrame

			local hair = Instance.new("Frame")
			hair.AnchorPoint = Vector2.new(0.5, 0)
			hair.Position = UDim2.fromScale(0.5, -0.14)
			hair.Size = UDim2.fromScale(1.06, 0.38)
			hair.BackgroundColor3 = Color3.fromRGB(22, 22, 26)
			hair.BorderSizePixel = 0
			hair.ZIndex = 6
			hair.Parent = headFrame

			-- Subtle emblem watermark in upper-right corner of oval
			local emblem = Instance.new("TextLabel")
			emblem.Position = UDim2.fromScale(0.72, 0.08)
			emblem.Size = UDim2.fromScale(0.22, 0.22)
			emblem.BackgroundTransparency = 1
			emblem.Text = spec.emblem
			emblem.TextColor3 = spec.accent
			emblem.Font = Enum.Font.GothamBlack
			emblem.TextScaled = true
			emblem.ZIndex = 7
			emblem.Parent = oval

			local plaque = Instance.new("Frame")
			plaque.AnchorPoint = Vector2.new(0.5, 1)
			plaque.Position = UDim2.fromScale(0.5, 0.94)
			plaque.Size = UDim2.fromScale(0.86, 0.24)
			plaque.BackgroundColor3 = Color3.fromRGB(26, 20, 18)
			plaque.BorderSizePixel = 0
			plaque.ZIndex = 4
			plaque.Parent = pBorder

			local plaqueStroke = Instance.new("UIStroke")
			plaqueStroke.Color = spec.accent
			plaqueStroke.Thickness = 2
			plaqueStroke.Parent = plaque

			local titleLbl = Instance.new("TextLabel")
			titleLbl.Size = UDim2.fromScale(1, 0.56)
			titleLbl.BackgroundTransparency = 1
			titleLbl.Text = spec.title
			titleLbl.TextColor3 = spec.accent
			titleLbl.Font = Enum.Font.GothamBlack
			titleLbl.TextScaled = true
			titleLbl.ZIndex = 5
			titleLbl.Parent = plaque

			local subLbl = Instance.new("TextLabel")
			subLbl.Position = UDim2.fromScale(0, 0.56)
			subLbl.Size = UDim2.fromScale(1, 0.44)
			subLbl.BackgroundTransparency = 1
			subLbl.Text = spec.sub
			subLbl.TextColor3 = Color3.fromRGB(238, 230, 212)
			subLbl.Font = Enum.Font.GothamBold
			subLbl.TextScaled = true
			subLbl.ZIndex = 5
			subLbl.Parent = plaque
		end
	end

	-- 6 Mansion security laser pairs
	local laserConfigs = {
		{ order = 1, z = 80, y = 2.5 },
		{ order = 2, z = 68, y = 2.8 },
		{ order = 3, z = 56, y = 2.5 },
		{ order = 4, z = 34, y = 3.0 },
		{ order = 5, z = 22, y = 2.5 },
		{ order = 6, z = 10, y = 3.2 },
	}
	for _, cfg in laserConfigs do
		local pairId = `MansionLaser{cfg.order}`
		local startMount = GrayboxPrimitives.MakePart({
			name = `{pairId}_Start`,
			position = ORIGIN + Vector3.new(-9.4, cfg.y, cfg.z),
			size = Vector3.new(1.2, 1.6, 1.6),
			color = Color3.fromRGB(210, 170, 52),
			material = Enum.Material.Metal,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(startMount, Tags.Names.LaserEmitter, {
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.PairId] = pairId,
			[Tags.Attributes.Role] = "Start",
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		})

		local endMount = GrayboxPrimitives.MakePart({
			name = `{pairId}_End`,
			position = ORIGIN + Vector3.new(9.4, cfg.y, cfg.z),
			size = Vector3.new(1.2, 1.6, 1.6),
			color = Color3.fromRGB(210, 170, 52),
			material = Enum.Material.Metal,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(endMount, Tags.Names.LaserEmitter, {
			[Tags.Attributes.Order] = cfg.order,
			[Tags.Attributes.PairId] = pairId,
			[Tags.Attributes.Role] = "End",
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
		})
	end

	-- Mid-gallery sliding low sweeper beam
	makeMansionSweeper(
		room,
		"GallerySlideSweeper",
		ORIGIN + Vector3.new(0, 1.5, 45),
		Vector3.new(18, 0.75, 0.75),
		"Slide",
		"Z",
		6.5,
		1.55,
		0
	)

	local gallerySignPos = ORIGIN + Vector3.new(0, 13.4, 86)
	local gallerySignSize = Vector3.new(14, 1.8, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"ROYAL PORTRAIT GALLERY — WATCH THE LASERS",
		facePlusZ(gallerySignPos),
		gallerySignSize,
		Color3.fromRGB(54, 20, 24),
		Color3.fromRGB(255, 214, 96)
	)
	addOverheadSignRig(
		room,
		"GallerySignRig",
		gallerySignPos,
		gallerySignSize,
		ORIGIN.X,
		20,
		16,
		Color3.fromRGB(182, 146, 52)
	)
	GrayboxPrimitives.MakeSign(
		room,
		"ROYAL BEDROOM AHEAD",
		facePlusZ(ORIGIN + Vector3.new(0, 13.4, 1.4)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(64, 18, 22),
		Color3.fromRGB(255, 224, 96)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"MansionGallery",
		CHAPTER_NAME,
		CFrame.new(ORIGIN + Vector3.new(0, 5, 92)),
		Vector3.new(18, 10, 12)
	)

	for _, lightZ in { 88, 64, 40, 16 } do
		addCeilingLight(room, ORIGIN + Vector3.new(0, 15.6, lightZ), Vector3.new(6, 0.3, 1.6))
	end
end

local function buildBedroom(parent: Instance)
	-- Interior X: [-15, 15] (30 wide), Y: [0, 16], Z: [-34, 0] (34 long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"Bedroom",
		ORIGIN + Vector3.new(0, 8, -17),
		Vector3.new(30, 16, 34),
		Color3.fromRGB(132, 42, 48),
		Color3.fromRGB(118, 92, 66),
		{
			plusZ = { width = 12, height = 12, offset = 0 },
			minusZ = { width = 12, height = 12, offset = 0 },
		}
	)

	-- Bedroom checkpoint right inside doorway so debris deaths retry from Bedroom
	local bedroomCheckpoint = GrayboxPrimitives.MakeCheckpointPad(
		room,
		"MansionBedroom",
		CHAPTER_NAME,
		ORIGIN + Vector3.new(0, 0.1, -6.5),
		Vector3.new(8, 0.2, 5)
	)
	bedroomCheckpoint.CFrame = faceMinusZ(ORIGIN + Vector3.new(0, 0.1, -6.5))

	-- Red royal carpet runner from spawn straight through to hallway door
	GrayboxPrimitives.MakePart({
		name = "BedroomCarpet",
		position = ORIGIN + Vector3.new(0, 0.04, -17),
		size = Vector3.new(9, 0.08, 32),
		color = Color3.fromRGB(156, 24, 34),
		material = Enum.Material.Fabric,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	for _, xEdge in { -4.65, 4.65 } do
		GrayboxPrimitives.MakePart({
			name = "BedroomCarpetTrim",
			position = ORIGIN + Vector3.new(xEdge, 0.045, -17),
			size = Vector3.new(0.3, 0.08, 32),
			color = Color3.fromRGB(228, 186, 54),
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
	end

	-- Ornate bed pushed against -X wall (keeps center sightline open; zero headboard/frame overlap)
	GrayboxPrimitives.MakePart({
		name = "RoyalBedFrame",
		position = ORIGIN + Vector3.new(-10.6, 1.4, -18),
		size = Vector3.new(7.0, 2.8, 10.5),
		color = Color3.fromRGB(110, 68, 36),
		material = Enum.Material.Wood,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "RoyalBedMattress",
		position = ORIGIN + Vector3.new(-10.6, 3.15, -18),
		size = Vector3.new(6.6, 0.9, 9.8),
		color = Color3.fromRGB(184, 32, 42),
		material = Enum.Material.Fabric,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "RoyalBedHeadboard",
		position = ORIGIN + Vector3.new(-14.55, 3.7, -18),
		size = Vector3.new(0.9, 7.4, 10.7),
		color = Color3.fromRGB(224, 182, 52),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "RoyalBedPillow",
		position = ORIGIN + Vector3.new(-12.8, 3.85, -18),
		size = Vector3.new(2.0, 0.65, 6.2),
		color = Color3.fromRGB(246, 240, 224),
		material = Enum.Material.Fabric,
		parent = room,
	})

	-- Gilded dresser against +X wall
	GrayboxPrimitives.MakePart({
		name = "RoyalDresser",
		position = ORIGIN + Vector3.new(12.6, 2.2, -18),
		size = Vector3.new(4.2, 4.4, 9.0),
		color = Color3.fromRGB(122, 74, 38),
		material = Enum.Material.Wood,
		parent = room,
	})
	local mirror = GrayboxPrimitives.MakePart({
		name = "RoyalDresserMirror",
		position = ORIGIN + Vector3.new(14.56, 6.4, -18),
		size = Vector3.new(0.16, 4.3, 6.5),
		color = Color3.fromRGB(110, 134, 152),
		material = Enum.Material.SmoothPlastic,
		parent = room,
	})
	mirror.Reflectance = 0.45
	local mirrorGui = Instance.new("SurfaceGui")
	mirrorGui.Name = "MirrorSheenGui"
	mirrorGui.Face = Enum.NormalId.Left
	mirrorGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	mirrorGui.PixelsPerStud = 24
	mirrorGui.LightInfluence = 0.65
	mirrorGui.MaxDistance = 100
	mirrorGui.Parent = mirror
	local sheen = Instance.new("Frame")
	sheen.Size = UDim2.fromScale(1, 1)
	sheen.BackgroundColor3 = Color3.fromRGB(210, 230, 245)
	sheen.BackgroundTransparency = 0.72
	sheen.BorderSizePixel = 0
	sheen.Parent = mirrorGui
	local sheenGrad = Instance.new("UIGradient")
	sheenGrad.Rotation = 35
	sheenGrad.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.9),
		NumberSequenceKeypoint.new(0.35, 0.35),
		NumberSequenceKeypoint.new(0.55, 0.85),
		NumberSequenceKeypoint.new(1, 1),
	})
	sheenGrad.Parent = sheen
	GrayboxPrimitives.MakePart({
		name = "RoyalDresserFrame",
		position = ORIGIN + Vector3.new(14.78, 6.4, -18),
		size = Vector3.new(0.24, 5.0, 7.2),
		color = Color3.fromRGB(228, 186, 54),
		material = Enum.Material.Metal,
		parent = room,
	})

	buildPedestalAndTrophy(room)

	-- Prompt signs mounted cleanly above MansionHallwayDoor (Y = 12.0)
	GrayboxPrimitives.MakeSign(
		room,
		"BIG KIM'S ROYAL WARDROBE",
		facePlusZ(ORIGIN + Vector3.new(0, 14.6, -33.7)),
		Vector3.new(13, 1.5, 0.25),
		Color3.fromRGB(64, 18, 22),
		Color3.fromRGB(255, 220, 96)
	)
	GrayboxPrimitives.MakeSign(
		room,
		"HALLWAY → GARAGE",
		facePlusZ(ORIGIN + Vector3.new(0, 12.9, -33.7)),
		Vector3.new(10, 1.2, 0.25),
		Color3.fromRGB(28, 34, 42),
		Color3.fromRGB(120, 240, 255)
	)

	-- Locked hallway door (PartyGate) leading into the collapsing hallway
	local hallwayDoor = GrayboxPrimitives.MakeDoor(
		room,
		"MansionHallwayDoor",
		CFrame.new(ORIGIN + Vector3.new(0, 6, -34.5)),
		Vector3.new(12, 12, 0.8),
		ChapterConfig.Gates.MansionHallwayDoor,
		Color3.fromRGB(108, 42, 46),
		CHAPTER_NAME
	)
	addDoorSurfaceLabel(hallwayDoor, "LOCKED — KEYCARD", Color3.fromRGB(72, 225, 250), false)
	table.insert(trackedGates, hallwayDoor)

	addCeilingLight(room, ORIGIN + Vector3.new(-7, 15.6, -12), Vector3.new(4, 0.3, 2))
	addCeilingLight(room, ORIGIN + Vector3.new(7, 15.6, -12), Vector3.new(4, 0.3, 2))
	addCeilingLight(room, ORIGIN + Vector3.new(0, 15.6, -29), Vector3.new(5, 0.3, 1.6))
end

local function buildCollapsingHallway(parent: Instance)
	-- Interior X: [-9, 9] (18 wide), Y: [0, 18], Z: [-155, -35] (120 long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"CollapsingHallway",
		ORIGIN + Vector3.new(0, 9, -95),
		Vector3.new(18, 18, 120),
		Color3.fromRGB(118, 48, 52),
		Color3.fromRGB(84, 72, 64),
		{
			plusZ = { fullOpen = true },
			minusZ = { fullOpen = true },
		}
	)

	-- Seal top sky strip above Bedroom ceiling (Y: 17..19) at Z = -34.5
	GrayboxPrimitives.MakePart({
		name = "Wall_PlusZ_UpperBulkhead",
		position = ORIGIN + Vector3.new(0, 18.0, -34.5),
		size = Vector3.new(20, 2, 1),
		color = Color3.fromRGB(118, 48, 52),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Long red carpet runner guiding sightline straight toward the garage
	GrayboxPrimitives.MakePart({
		name = "HallwayCarpet",
		position = ORIGIN + Vector3.new(0, 0.04, -95),
		size = Vector3.new(7.4, 0.08, 120),
		color = Color3.fromRGB(168, 26, 36),
		material = Enum.Material.Fabric,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	for _, xEdge in { -3.85, 3.85 } do
		GrayboxPrimitives.MakePart({
			name = "HallwayCarpetTrim",
			position = ORIGIN + Vector3.new(xEdge, 0.045, -95),
			size = Vector3.new(0.28, 0.08, 120),
			color = Color3.fromRGB(228, 186, 54),
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
	end

	-- Wall columns, sconces, and directional signs along the corridor
	local columnZs = { -45, -65, -85, -105, -125, -145 }
	for i, zPos in columnZs do
		for _, xSide in { -8.35, 8.35 } do
			GrayboxPrimitives.MakePart({
				name = `HallwayColumn_{i}`,
				position = ORIGIN + Vector3.new(xSide, 9, zPos),
				size = Vector3.new(1.3, 18, 1.5),
				color = Color3.fromRGB(218, 206, 188),
				material = Enum.Material.Marble,
				parent = room,
			})
			GrayboxPrimitives.MakePart({
				name = `HallwaySconce_{i}`,
				position = ORIGIN + Vector3.new(if xSide < 0 then -8.8 else 8.8, 8.5, zPos + 5),
				size = Vector3.new(0.35, 1.6, 0.6),
				color = Color3.fromRGB(255, 198, 92),
				material = Enum.Material.Neon,
				canCollide = false,
				castShadow = false,
				parent = room,
			})
		end

		if i % 2 == 1 then
			addCeilingLight(
				room,
				ORIGIN + Vector3.new(0, 17.6, zPos),
				Vector3.new(6, 0.3, 1.2),
				Color3.fromRGB(255, 224, 175),
				1.3,
				38
			)
		end
	end

	-- Bright directional signs pointing straight toward the garage (-Z)
	for _, signZ in { -55, -95, -135 } do
		GrayboxPrimitives.MakeSign(
			room,
			"GARAGE →",
			facePlusX(ORIGIN + Vector3.new(-8.82, 11.2, signZ)),
			Vector3.new(6.8, 1.8, 0.2),
			Color3.fromRGB(24, 42, 34),
			Color3.fromRGB(110, 255, 145)
		)
		GrayboxPrimitives.MakeSign(
			room,
			"← GARAGE",
			faceMinusX(ORIGIN + Vector3.new(8.82, 11.2, signZ)),
			Vector3.new(6.8, 1.8, 0.2),
			Color3.fromRGB(24, 42, 34),
			Color3.fromRGB(110, 255, 145)
		)
	end

	-- Overhead exit signs facing +Z (straight at the sprinting player)
	local hallwayExitSignPos = ORIGIN + Vector3.new(0, 14.5, -75)
	local hallwayExitSignSize = Vector3.new(10, 2.0, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"EXIT — GARAGE",
		facePlusZ(hallwayExitSignPos),
		hallwayExitSignSize,
		Color3.fromRGB(22, 112, 54),
		Color3.fromRGB(245, 255, 245)
	)
	addOverheadSignRig(
		room,
		"HallwayExitSignRig",
		hallwayExitSignPos,
		hallwayExitSignSize,
		ORIGIN.X,
		18,
		18,
		Color3.fromRGB(48, 60, 52)
	)
	GrayboxPrimitives.MakeSign(
		room,
		"GARAGE",
		facePlusZ(ORIGIN + Vector3.new(0, 13.8, -154.6)),
		Vector3.new(12, 2.6, 0.3),
		Color3.fromRGB(22, 112, 54),
		Color3.fromRGB(245, 255, 245)
	)

	-- Low fallen-column hurdles along the collapsing hallway for sprint-jumping
	local hurdleZs = { -64, -106, -134 }
	for i, hurdleZ in hurdleZs do
		GrayboxPrimitives.MakePart({
			name = `HallwayHurdle_{i}`,
			position = ORIGIN + Vector3.new(0, 1.0, hurdleZ),
			size = Vector3.new(12, 2.0, 1.8),
			color = Color3.fromRGB(218, 206, 188),
			material = Enum.Material.Marble,
			parent = room,
		})
		GrayboxPrimitives.MakePart({
			name = `HallwayHurdleStripe_{i}`,
			position = ORIGIN + Vector3.new(0, 2.04, hurdleZ),
			size = Vector3.new(12, 0.12, 1.85),
			color = Color3.fromRGB(245, 198, 54),
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
	end

	-- 8 CollapseZone anchors (Wave 1..4, Order 1..8) + matching overhead HallwaySegment1..8 props
	local zoneSpecs = {
		{ x = 0, z = -44, w = 10, l = 10, wave = 1 },
		{ x = -3.5, z = -58, w = 10, l = 10, wave = 1 },
		{ x = 3.5, z = -72, w = 10, l = 10, wave = 2 },
		{ x = 0, z = -86, w = 11, l = 10, wave = 2 },
		{ x = -3.5, z = -100, w = 10, l = 10, wave = 3 },
		{ x = 3.5, z = -114, w = 10, l = 10, wave = 3 },
		{ x = -2.0, z = -128, w = 11, l = 10, wave = 4 },
		{ x = 2.0, z = -142, w = 11, l = 10, wave = 4 },
	}

	for order, spec in zoneSpecs do
		local zone = GrayboxPrimitives.MakePart({
			name = `CollapseZone_{order}`,
			position = ORIGIN + Vector3.new(spec.x, 0.25, spec.z),
			size = Vector3.new(spec.w, 0.5, spec.l),
			color = Color3.fromRGB(255, 92, 62),
			transparency = 1,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(zone, Tags.Names.CollapseZone, {
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
			[Tags.Attributes.Wave] = spec.wave,
			[Tags.Attributes.Order] = order,
		})

		local segment = GrayboxPrimitives.MakePart({
			name = `HallwaySegment{order}`,
			position = ORIGIN + Vector3.new(spec.x, 17.15, spec.z),
			size = Vector3.new(math.min(spec.w + 2, 16), 1.4, 2.2),
			color = Color3.fromRGB(142, 132, 122),
			material = Enum.Material.Concrete,
			canCollide = true,
			parent = room,
		})
		saveInitialState(segment)
		table.insert(trackedHallwaySegments, segment)
	end
end

local function buildCourtyardChasmWing(parent: Instance)
	-- Interior X: [-13, 13] (26 wide), Y: [0, 18], Z: [-276, -156] (120 long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"CourtyardChasmWing",
		ORIGIN + Vector3.new(0, 9, -216),
		Vector3.new(26, 18, 120),
		Color3.fromRGB(108, 42, 46),
		Color3.fromRGB(78, 68, 62),
		{
			omitFloor = true,
			plusZ = { width = 14, height = 12, offset = 0 },
			minusZ = { fullOpen = true },
		}
	)

	-- Seal top sky strip above Garage ceiling (Y: 17..19) at Z = -276.5
	GrayboxPrimitives.MakePart({
		name = "Wall_MinusZ_UpperBulkhead",
		position = ORIGIN + Vector3.new(0, 18.0, -276.5),
		size = Vector3.new(28, 2, 1),
		color = Color3.fromRGB(108, 42, 46),
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Entry balcony (Z: -168 to -155, top Y=0)
	GrayboxPrimitives.MakePart({
		name = "CourtyardEntryBalcony",
		position = ORIGIN + Vector3.new(0, -6, -161.5),
		size = Vector3.new(28, 12, 13),
		color = Color3.fromRGB(108, 92, 74),
		material = Enum.Material.Marble,
		parent = room,
	})

	-- Courtyard sprint runway (Z: -276 to -226, top Y=0)
	GrayboxPrimitives.MakePart({
		name = "CourtyardSprintFloor",
		position = ORIGIN + Vector3.new(0, -6, -251),
		size = Vector3.new(28, 12, 50),
		color = Color3.fromRGB(102, 88, 74),
		material = Enum.Material.Marble,
		parent = room,
	})

	-- Chasm pit floor & walls under Z: [-226, -168]
	GrayboxPrimitives.MakePart({
		name = "CourtyardPitFloor",
		position = ORIGIN + Vector3.new(0, -12.5, -197),
		size = Vector3.new(28, 1, 58),
		color = Color3.fromRGB(36, 18, 18),
		material = Enum.Material.Concrete,
		parent = room,
	})
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "CourtyardPitWall_MinusX" else "CourtyardPitWall_PlusX",
			position = ORIGIN + Vector3.new(xSign * 13.5, -6, -197),
			size = Vector3.new(1, 12, 58),
			color = Color3.fromRGB(78, 30, 32),
			material = Enum.Material.Concrete,
			parent = room,
		})
	end

	local chasmHazard = GrayboxPrimitives.MakePart({
		name = "CourtyardPitHazard",
		position = ORIGIN + Vector3.new(0, -8.8, -197),
		size = Vector3.new(26, 4.5, 58),
		color = Color3.fromRGB(235, 64, 38),
		material = Enum.Material.Neon,
		transparency = 0.38,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(chasmHazard, Tags.Names.HazardVolume, {
		[Tags.Attributes.Kind] = Tags.HazardKinds.Pit,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Mid-chase checkpoint right before the crumbling chasm
	local courtyardCheckpoint = GrayboxPrimitives.MakeCheckpointPad(
		room,
		"MansionCourtyard",
		CHAPTER_NAME,
		ORIGIN + Vector3.new(0, 0.1, -162),
		Vector3.new(8, 0.2, 6)
	)
	courtyardCheckpoint.CFrame = faceMinusZ(ORIGIN + Vector3.new(0, 0.1, -162))

	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"MansionCourtyard",
		CHAPTER_NAME,
		CFrame.new(ORIGIN + Vector3.new(0, 5, -162)),
		Vector3.new(22, 10, 10)
	)

	-- Stage A: Crumbling Chasm Parkour (Z: -168 to -226)
	GrayboxPrimitives.MakePart({
		name = "ChasmSlab_1",
		position = ORIGIN + Vector3.new(-3.5, -0.5, -176),
		size = Vector3.new(8.5, 1.2, 7.0),
		color = Color3.fromRGB(196, 184, 166),
		material = Enum.Material.Marble,
		parent = room,
	})
	makeMansionMovingPlatform(
		room,
		"ChasmSlider_1",
		ORIGIN + Vector3.new(0, -0.5, -187),
		Vector3.new(8.5, 1.2, 6.5),
		"X",
		5.5,
		1.45,
		0
	)
	GrayboxPrimitives.MakePart({
		name = "ChasmDeck_Center",
		position = ORIGIN + Vector3.new(0, -0.5, -199),
		size = Vector3.new(14, 1.2, 10),
		color = Color3.fromRGB(196, 184, 166),
		material = Enum.Material.Marble,
		parent = room,
	})
	makeMansionMovingPlatform(
		room,
		"ChasmSlider_2",
		ORIGIN + Vector3.new(0, -0.5, -211),
		Vector3.new(8.5, 1.2, 6.5),
		"X",
		5.5,
		1.5,
		math.pi
	)
	GrayboxPrimitives.MakePart({
		name = "ChasmSlab_3",
		position = ORIGIN + Vector3.new(3.5, -0.5, -220),
		size = Vector3.new(9.0, 1.2, 6.5),
		color = Color3.fromRGB(196, 184, 166),
		material = Enum.Material.Marble,
		parent = room,
	})

	-- Stage B: Courtyard Sprint Sweepers & CollapseZones (Z: -226 to -276)
	makeMansionSweeper(
		room,
		"CourtyardSweeper_1",
		ORIGIN + Vector3.new(0, 1.5, -238),
		Vector3.new(22, 0.75, 0.75),
		"Slide",
		"Z",
		6.0,
		1.65,
		0
	)
	makeMansionSweeper(
		room,
		"CourtyardSweeper_2",
		ORIGIN + Vector3.new(0, 1.5, -258),
		Vector3.new(22, 0.75, 0.75),
		"Slide",
		"Z",
		6.0,
		1.75,
		math.pi
	)

	-- Additional CollapseZones (Waves 5..7, Orders 9..13)
	local extraZones = {
		{ order = 9, x = 0, z = -199, w = 10, l = 9, wave = 5 },
		{ order = 10, x = -4.0, z = -233, w = 10, l = 10, wave = 5 },
		{ order = 11, x = 4.0, z = -245, w = 10, l = 10, wave = 6 },
		{ order = 12, x = -3.5, z = -257, w = 10, l = 10, wave = 6 },
		{ order = 13, x = 3.5, z = -268, w = 10, l = 10, wave = 7 },
	}
	for _, spec in extraZones do
		local zone = GrayboxPrimitives.MakePart({
			name = `CollapseZone_{spec.order}`,
			position = ORIGIN + Vector3.new(spec.x, 0.25, spec.z),
			size = Vector3.new(spec.w, 0.5, spec.l),
			color = Color3.fromRGB(255, 92, 62),
			transparency = 1,
			canCollide = false,
			castShadow = false,
			parent = room,
		})
		GrayboxPrimitives.TagInstance(zone, Tags.Names.CollapseZone, {
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
			[Tags.Attributes.Wave] = spec.wave,
			[Tags.Attributes.Order] = spec.order,
		})

		local segment = GrayboxPrimitives.MakePart({
			name = `HallwaySegment{spec.order}`,
			position = ORIGIN + Vector3.new(spec.x, 17.15, spec.z),
			size = Vector3.new(math.min(spec.w + 2, 18), 1.4, 2.2),
			color = Color3.fromRGB(142, 132, 122),
			material = Enum.Material.Concrete,
			canCollide = true,
			parent = room,
		})
		saveInitialState(segment)
		table.insert(trackedHallwaySegments, segment)
	end

	local chasmSignPos = ORIGIN + Vector3.new(0, 14.2, -168)
	local chasmSignSize = Vector3.new(14, 2.0, 0.3)
	GrayboxPrimitives.MakeSign(
		room,
		"CRUMBLING CHASM — KEEP SPRINTING!",
		facePlusZ(chasmSignPos),
		chasmSignSize,
		Color3.fromRGB(68, 22, 18),
		Color3.fromRGB(255, 224, 96)
	)
	addOverheadSignRig(
		room,
		"ChasmSignRig",
		chasmSignPos,
		chasmSignSize,
		ORIGIN.X,
		26,
		18,
		Color3.fromRGB(92, 54, 48)
	)
	GrayboxPrimitives.MakeSign(
		room,
		"GARAGE STRAIGHT AHEAD!",
		facePlusZ(ORIGIN + Vector3.new(0, 13.8, -275.6)),
		Vector3.new(13, 2.4, 0.3),
		Color3.fromRGB(22, 112, 54),
		Color3.fromRGB(245, 255, 245)
	)

	for _, lightZ in { -174, -193, -225, -262 } do
		addCeilingLight(
			room,
			ORIGIN + Vector3.new(0, 17.6, lightZ),
			Vector3.new(8, 0.3, 1.6),
			Color3.fromRGB(255, 212, 160),
			1.4,
			42
		)
	end
end

local function buildGetawayCar(parent: Instance): Model
	local car = Instance.new("Model")
	car.Name = "GetawayCar"
	car.Parent = parent

	-- Centered on exit lane facing -Z (straight toward garage door and driveway)
	local basePos = ORIGIN + Vector3.new(0, 0, -293)
	local goldPaint = Color3.fromRGB(238, 192, 42)
	local crimsonTrim = Color3.fromRGB(182, 26, 36)
	local glassColor = Color3.fromRGB(38, 52, 68)
	local tireColor = Color3.fromRGB(28, 30, 34)
	local rimColor = Color3.fromRGB(220, 224, 230)

	local body = GrayboxPrimitives.MakePart({
		name = "CarBody",
		position = basePos + Vector3.new(0, 2.2, 0),
		size = Vector3.new(8.6, 2.2, 16.4),
		color = goldPaint,
		material = Enum.Material.Metal,
		parent = car,
	})
	car.PrimaryPart = body

	-- Crimson racing stripe down the center
	GrayboxPrimitives.MakePart({
		name = "HoodStripe",
		position = basePos + Vector3.new(0, 3.33, -4.4),
		size = Vector3.new(1.8, 0.08, 7.2),
		color = crimsonTrim,
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		castShadow = false,
		parent = car,
	})

	-- Raised cabin roof and A/B/C pillars (non-colliding; extra headroom for seated avatars & trophy)
	GrayboxPrimitives.MakePart({
		name = "CarRoof",
		position = basePos + Vector3.new(0, 6.75, 1.0),
		size = Vector3.new(7.4, 0.45, 8.6),
		color = goldPaint,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = car,
	})
	for _, xSide in { -3.55, 3.55 } do
		GrayboxPrimitives.MakePart({
			name = "CarPillarA",
			cframe = CFrame.new(basePos + Vector3.new(xSide, 4.92, -3.75))
				* CFrame.Angles(math.rad(16), 0, 0),
			size = Vector3.new(0.35, 3.38, 0.35),
			color = goldPaint,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = car,
		})
		GrayboxPrimitives.MakePart({
			name = "CarPillarB",
			position = basePos + Vector3.new(xSide, 4.92, 0.8),
			size = Vector3.new(0.35, 3.3, 0.45),
			color = goldPaint,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = car,
		})
		GrayboxPrimitives.MakePart({
			name = "CarPillarC",
			cframe = CFrame.new(basePos + Vector3.new(xSide, 4.92, 5.75))
				* CFrame.Angles(math.rad(-16), 0, 0),
			size = Vector3.new(0.35, 3.38, 0.45),
			color = goldPaint,
			material = Enum.Material.Metal,
			canCollide = false,
			parent = car,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "Windshield",
		cframe = CFrame.new(basePos + Vector3.new(0, 4.92, -3.75))
			* CFrame.Angles(math.rad(16), 0, 0),
		size = Vector3.new(7.1, 3.25, 0.24),
		color = glassColor,
		material = Enum.Material.Glass,
		transparency = 0.35,
		canCollide = false,
		parent = car,
	})
	GrayboxPrimitives.MakePart({
		name = "RearWindow",
		cframe = CFrame.new(basePos + Vector3.new(0, 4.92, 5.75))
			* CFrame.Angles(math.rad(-16), 0, 0),
		size = Vector3.new(7.1, 3.25, 0.24),
		color = glassColor,
		material = Enum.Material.Glass,
		transparency = 0.35,
		canCollide = false,
		parent = car,
	})

	-- Bumpers
	GrayboxPrimitives.MakePart({
		name = "FrontBumper",
		position = basePos + Vector3.new(0, 1.35, -8.35),
		size = Vector3.new(8.8, 0.8, 0.55),
		color = rimColor,
		material = Enum.Material.Metal,
		parent = car,
	})
	GrayboxPrimitives.MakePart({
		name = "RearBumper",
		position = basePos + Vector3.new(0, 1.35, 8.35),
		size = Vector3.new(8.8, 0.8, 0.55),
		color = rimColor,
		material = Enum.Material.Metal,
		parent = car,
	})

	-- Headlights (front = -Z) with SpotLights projecting out toward garage door
	for _, xSide in { -3.0, 3.0 } do
		local headlight = GrayboxPrimitives.MakePart({
			name = "Headlight",
			position = basePos + Vector3.new(xSide, 2.35, -8.28),
			size = Vector3.new(1.5, 0.65, 0.2),
			color = Color3.fromRGB(255, 250, 200),
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = car,
		})
		local beam = Instance.new("SpotLight")
		beam.Face = Enum.NormalId.Front
		beam.Brightness = 2.4
		beam.Range = 36
		beam.Angle = 42
		beam.Color = Color3.fromRGB(255, 248, 210)
		beam.Parent = headlight

		GrayboxPrimitives.MakePart({
			name = "Taillight",
			position = basePos + Vector3.new(xSide, 2.35, 8.28),
			size = Vector3.new(1.5, 0.65, 0.2),
			color = Color3.fromRGB(255, 52, 52),
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = car,
		})
	end

	-- 4 Cylindrical wheels resting upright flush on Y = 0 (Roblox Cylinder axle is along X)
	local wheelOffsets = {
		Vector3.new(-4.45, 1.45, -5.0),
		Vector3.new(4.45, 1.45, -5.0),
		Vector3.new(-4.45, 1.45, 5.0),
		Vector3.new(4.45, 1.45, 5.0),
	}
	for i, offset in wheelOffsets do
		GrayboxPrimitives.MakePart({
			name = `Wheel_{i}`,
			cframe = CFrame.new(basePos + offset),
			size = Vector3.new(1.2, 2.9, 2.9),
			color = tireColor,
			material = Enum.Material.Rubber,
			shape = Enum.PartType.Cylinder,
			parent = car,
		})
		GrayboxPrimitives.MakePart({
			name = `WheelRim_{i}`,
			cframe = CFrame.new(basePos + offset),
			size = Vector3.new(1.26, 1.5, 1.5),
			color = rimColor,
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			canCollide = false,
			parent = car,
		})
	end

	-- 5 Seat anchors inside the cabin (2 front, 3 back) lowered for generous roof clearance
	local seatOffsets = {
		Vector3.new(-2.0, 1.65, -1.2), -- Driver
		Vector3.new(2.0, 1.65, -1.2), -- Front passenger
		Vector3.new(-2.4, 1.65, 2.8), -- Rear left
		Vector3.new(0.0, 1.65, 2.8), -- Rear center
		Vector3.new(2.4, 1.65, 2.8), -- Rear right
	}
	for i, offset in seatOffsets do
		local seat: BasePart
		if i == 1 then
			local driverSeat = Instance.new("VehicleSeat")
			driverSeat.Disabled = true
			driverSeat.MaxSpeed = 0
			driverSeat.Torque = 0
			driverSeat.TurnSpeed = 0
			seat = driverSeat
		else
			local passengerSeat = Instance.new("Seat")
			passengerSeat.Disabled = true
			seat = passengerSeat
		end
		seat.Name = `SeatAnchor{i}`
		seat.Size = Vector3.new(1.6, 0.4, 1.6)
		seat.CFrame = faceMinusZ(basePos + offset)
		seat.Transparency = 1
		seat.Anchored = true
		seat.CanCollide = false
		seat.TopSurface = Enum.SurfaceType.Smooth
		seat.BottomSurface = Enum.SurfaceType.Smooth
		seat.Parent = car
	end

	-- Save initial pivot CFrame for ResetHallway()
	local initialCFrame = car:GetPivot()
	car:SetAttribute("InitialCFrame", initialCFrame)
	GrayboxPrimitives.TagInstance(car, Tags.Names.MansionGetawayCar, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	trackedCar = car
	return car
end

local function buildGarage(parent: Instance)
	-- Interior X: [-16, 16] (32 wide), Y: [0, 16], Z: [-307, -277] (30 long)
	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"Garage",
		ORIGIN + Vector3.new(0, 8, -292),
		Vector3.new(32, 16, 30),
		Color3.fromRGB(98, 102, 108),
		Color3.fromRGB(76, 80, 86),
		{
			plusZ = { width = 14, height = 12, offset = 0 },
			minusZ = { width = 18, height = 12, offset = 0 },
		}
	)

	-- Checkered floor accent grid covering the central bay (6x6 tiles)
	local tileSize = 4
	local startX = -10
	local startZ = -303
	for row = 0, 5 do
		for col = 0, 5 do
			local isLight = (row + col) % 2 == 0
			GrayboxPrimitives.MakePart({
				name = `CheckTile_{row}_{col}`,
				position = ORIGIN
					+ Vector3.new(startX + col * tileSize, 0.03, startZ + row * tileSize),
				size = Vector3.new(tileSize, 0.06, tileSize),
				color = if isLight
					then Color3.fromRGB(224, 224, 220)
					else Color3.fromRGB(38, 40, 44),
				material = Enum.Material.SmoothPlastic,
				canCollide = false,
				castShadow = false,
				parent = room,
			})
		end
	end

	-- Side garage props (kept clear of the center getaway lane)
	GrayboxPrimitives.MakePart({
		name = "ToolCabinet",
		position = ORIGIN + Vector3.new(-14.2, 2.8, -287),
		size = Vector3.new(2.8, 5.6, 8.0),
		color = Color3.fromRGB(186, 46, 42),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "Workbench",
		position = ORIGIN + Vector3.new(-14.0, 2.0, -299),
		size = Vector3.new(3.2, 4.0, 9.0),
		color = Color3.fromRGB(108, 84, 58),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	local tireJitters = {
		Vector2.new(0, 0),
		Vector2.new(0.18, -0.1),
		Vector2.new(-0.14, 0.14),
		Vector2.new(0.08, 0.06),
	}
	for i, jitter in tireJitters do
		local tirePos = ORIGIN + Vector3.new(13.8 + jitter.X, 0.55 + (i - 1) * 1.1, -289 + jitter.Y)
		GrayboxPrimitives.MakePart({
			name = `TireStack_{i}`,
			cframe = CFrame.new(tirePos) * CFrame.Angles(0, 0, math.rad(90)),
			size = Vector3.new(1.1, 3.1, 3.1),
			color = Color3.fromRGB(32, 34, 38),
			material = Enum.Material.Rubber,
			shape = Enum.PartType.Cylinder,
			parent = room,
		})
		GrayboxPrimitives.MakePart({
			name = `TireStackHub_{i}`,
			cframe = CFrame.new(tirePos) * CFrame.Angles(0, 0, math.rad(90)),
			size = Vector3.new(1.14, 1.45, 1.45),
			color = Color3.fromRGB(72, 76, 84),
			material = Enum.Material.Metal,
			shape = Enum.PartType.Cylinder,
			canCollide = false,
			parent = room,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "StorageRack",
		position = ORIGIN + Vector3.new(14.2, 4.0, -299),
		size = Vector3.new(2.8, 8.0, 7.6),
		color = Color3.fromRGB(72, 78, 88),
		material = Enum.Material.Metal,
		parent = room,
	})

	-- Bright GARAGE sign above the roll-up exit door
	GrayboxPrimitives.MakeSign(
		room,
		"GARAGE",
		facePlusZ(ORIGIN + Vector3.new(0, 14.0, -306.7)),
		Vector3.new(12, 2.4, 0.3),
		Color3.fromRGB(24, 30, 38),
		Color3.fromRGB(255, 224, 92)
	)

	buildGetawayCar(room)

	-- Garage exit trigger encompassing the car and surrounding bay
	local exitTrigger = GrayboxPrimitives.MakePart({
		name = "MansionGarageExit",
		position = ORIGIN + Vector3.new(0, 5, -293),
		size = Vector3.new(24, 10, 22),
		color = Color3.fromRGB(70, 255, 130),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(exitTrigger, Tags.Names.MansionGarageExit, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	-- Roll-up garage exit door (tagged PartyGate AND MansionGarageDoor)
	local garageDoor = GrayboxPrimitives.MakeDoor(
		room,
		"MansionGarageDoor",
		CFrame.new(ORIGIN + Vector3.new(0, 6, -307.5)),
		Vector3.new(18, 12, 0.8),
		ChapterConfig.Gates.MansionGarageDoor,
		Color3.fromRGB(168, 174, 182),
		CHAPTER_NAME
	)
	GrayboxPrimitives.TagInstance(garageDoor, Tags.Names.MansionGarageDoor, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	addDoorSurfaceLabel(garageDoor, "GARAGE EXIT", Color3.fromRGB(242, 188, 52), true)
	table.insert(trackedGates, garageDoor)

	addCeilingLight(room, ORIGIN + Vector3.new(-8, 15.6, -292), Vector3.new(6, 0.3, 1.5))
	addCeilingLight(room, ORIGIN + Vector3.new(8, 15.6, -292), Vector3.new(6, 0.3, 1.5))
end

local function buildDriveway(parent: Instance)
	-- Exterior escape runway running 96 studs past the garage door (Z: -308 to -404)
	local driveway = Instance.new("Model")
	driveway.Name = "Driveway"
	driveway.Parent = parent

	local length = 96
	local centerZ = -308 - length / 2

	-- Asphalt road surface flush at Y = 0
	GrayboxPrimitives.MakePart({
		name = "RoadSurface",
		position = ORIGIN + Vector3.new(0, -0.5, centerZ),
		size = Vector3.new(24, 1, length),
		color = Color3.fromRGB(48, 50, 56),
		material = Enum.Material.Asphalt,
		parent = driveway,
	})

	-- Sidewalks & low perimeter curbs on both sides
	for _, xSide in { -14, 14 } do
		GrayboxPrimitives.MakePart({
			name = "Sidewalk",
			position = ORIGIN + Vector3.new(xSide, -0.35, centerZ),
			size = Vector3.new(4, 1.3, length),
			color = Color3.fromRGB(142, 144, 148),
			material = Enum.Material.Concrete,
			parent = driveway,
		})
		GrayboxPrimitives.MakePart({
			name = "PerimeterHedge",
			position = ORIGIN + Vector3.new(if xSide < 0 then -16.8 else 16.8, 2.0, centerZ),
			size = Vector3.new(1.6, 4.0, length),
			color = Color3.fromRGB(46, 84, 48),
			material = Enum.Material.Grass,
			parent = driveway,
		})
	end

	-- White edge lane markings
	for _, xLine in { -10.8, 10.8 } do
		GrayboxPrimitives.MakePart({
			name = "EdgeStripe",
			position = ORIGIN + Vector3.new(xLine, 0.03, centerZ),
			size = Vector3.new(0.4, 0.06, length),
			color = Color3.fromRGB(238, 238, 238),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			castShadow = false,
			parent = driveway,
		})
	end

	-- Dashed yellow center lane stripes
	for zPos = -315, -397, -12 do
		GrayboxPrimitives.MakePart({
			name = "CenterStripe",
			position = ORIGIN + Vector3.new(0, 0.03, zPos),
			size = Vector3.new(0.55, 0.06, 6.2),
			color = Color3.fromRGB(245, 206, 56),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			castShadow = false,
			parent = driveway,
		})
	end

	-- Streetlights along both edges of the escape runway
	for i, zPos in { -321, -345, -369, -393 } do
		local xSide = if i % 2 == 1 then -13.5 else 13.5
		local armDir = if xSide < 0 then 1 else -1
		GrayboxPrimitives.MakePart({
			name = `StreetlightPole_{i}`,
			position = ORIGIN + Vector3.new(xSide, 7.5, zPos),
			size = Vector3.new(0.6, 15, 0.6),
			color = Color3.fromRGB(54, 58, 66),
			material = Enum.Material.Metal,
			parent = driveway,
		})
		GrayboxPrimitives.MakePart({
			name = `StreetlightArm_{i}`,
			position = ORIGIN + Vector3.new(xSide + armDir * 1.8, 14.8, zPos),
			size = Vector3.new(4.0, 0.45, 0.45),
			color = Color3.fromRGB(54, 58, 66),
			material = Enum.Material.Metal,
			parent = driveway,
		})
		local bulb = GrayboxPrimitives.MakePart({
			name = `StreetlightBulb_{i}`,
			position = ORIGIN + Vector3.new(xSide + armDir * 3.4, 14.4, zPos),
			size = Vector3.new(1.4, 0.4, 0.9),
			color = Color3.fromRGB(255, 236, 178),
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = driveway,
		})
		local lamp = Instance.new("PointLight")
		lamp.Color = Color3.fromRGB(255, 232, 175)
		lamp.Brightness = 1.6
		lamp.Range = 36
		lamp.Parent = bulb
	end

	-- Far runway marker arch framing the scripted getaway car exit
	GrayboxPrimitives.MakePart({
		name = "RunwayGateCrossbarTop",
		position = ORIGIN + Vector3.new(0, 13.5, -399),
		size = Vector3.new(24.2, 0.9, 1.0),
		color = Color3.fromRGB(54, 58, 66),
		material = Enum.Material.Metal,
		parent = driveway,
	})
	GrayboxPrimitives.MakePart({
		name = "RunwayGateCrossbarBottom",
		position = ORIGIN + Vector3.new(0, 11.4, -399),
		size = Vector3.new(24.2, 0.55, 0.75),
		color = Color3.fromRGB(54, 58, 66),
		material = Enum.Material.Metal,
		parent = driveway,
	})
	GrayboxPrimitives.MakeSign(
		driveway,
		"ESCAPE!",
		facePlusZ(ORIGIN + Vector3.new(0, 12.45, -398.45)),
		Vector3.new(14, 3.0, 0.35),
		Color3.fromRGB(22, 112, 54),
		Color3.fromRGB(245, 255, 245)
	)
	for _, xPost in { -11.5, 11.5 } do
		GrayboxPrimitives.MakePart({
			name = "RunwayGatePost",
			position = ORIGIN + Vector3.new(xPost, 7.0, -399),
			size = Vector3.new(1.2, 14, 1.2),
			color = Color3.fromRGB(54, 58, 66),
			material = Enum.Material.Metal,
			parent = driveway,
		})
	end

	-- Exterior Palace Grounds framing so Driveway never floats in a sky void
	local lawnColor = Color3.fromRGB(52, 92, 54)
	local wallStoneColor = Color3.fromRGB(128, 122, 112)
	-- Flanking lawns clear of Courtyard/Garage/Foyer pits (|X| >= 16.5, Z in [-540..-280])
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "EstateLawn_West" else "EstateLawn_East",
			position = ORIGIN + Vector3.new(xSign * 118.25, -1.0, -410),
			size = Vector3.new(203.5, 1.0, 260),
			color = lawnColor,
			material = Enum.Material.Grass,
			parent = driveway,
		})
		GrayboxPrimitives.MakePart({
			name = if xSign < 0 then "EstatePerimeterWall_West" else "EstatePerimeterWall_East",
			position = ORIGIN + Vector3.new(xSign * 48, 3.5, -400),
			size = Vector3.new(2.0, 7.0, 220),
			color = wallStoneColor,
			material = Enum.Material.Concrete,
			parent = driveway,
		})
		-- Stylized evergreen trees lining the estate lawn
		for _, tz in { -325, -352, -379, -418, -448, -478 } do
			for _, txDist in { 24, 34 } do
				local tx = xSign * txDist
				GrayboxPrimitives.MakePart({
					name = `TreeTrunk_{tx}_{tz}`,
					position = ORIGIN + Vector3.new(tx, 3.0, tz),
					size = Vector3.new(1.4, 6.0, 1.4),
					color = Color3.fromRGB(92, 66, 44),
					material = Enum.Material.Wood,
					canCollide = false,
					parent = driveway,
				})
				GrayboxPrimitives.MakePart({
					name = `TreeCanopyLow_{tx}_{tz}`,
					position = ORIGIN + Vector3.new(tx, 8.2, tz),
					size = Vector3.new(6.8, 5.2, 6.8),
					color = Color3.fromRGB(36, 76, 42),
					material = Enum.Material.Grass,
					canCollide = false,
					parent = driveway,
				})
				GrayboxPrimitives.MakePart({
					name = `TreeCanopyTop_{tx}_{tz}`,
					position = ORIGIN + Vector3.new(tx, 12.6, tz),
					size = Vector3.new(4.4, 4.4, 4.4),
					color = Color3.fromRGB(44, 92, 48),
					material = Enum.Material.Grass,
					canCollide = false,
					parent = driveway,
				})
			end
		end
	end

	-- Horizon road & lawn apron beyond the escape gate (Z in [-540..-404])
	GrayboxPrimitives.MakePart({
		name = "RoadExtension",
		position = ORIGIN + Vector3.new(0, -0.5, -472),
		size = Vector3.new(24, 1.0, 136),
		color = Color3.fromRGB(48, 50, 56),
		material = Enum.Material.Asphalt,
		parent = driveway,
	})
	GrayboxPrimitives.MakePart({
		name = "HorizonLawnStrip",
		position = ORIGIN + Vector3.new(0, -1.0, -472),
		size = Vector3.new(33, 1.0, 136),
		color = lawnColor,
		material = Enum.Material.Grass,
		parent = driveway,
	})
	for zPos = -414, -530, -14 do
		GrayboxPrimitives.MakePart({
			name = "ExtensionCenterStripe",
			position = ORIGIN + Vector3.new(0, 0.03, zPos),
			size = Vector3.new(0.55, 0.06, 6.2),
			color = Color3.fromRGB(245, 206, 56),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			castShadow = false,
			parent = driveway,
		})
	end

	-- Distant hillside silhouettes closing the far horizon
	for i, hill in
		{
			{ x = -90, w = 130, h = 42, z = -525 },
			{ x = 0, w = 160, h = 52, z = -535 },
			{ x = 95, w = 140, h = 44, z = -522 },
		}
	do
		GrayboxPrimitives.MakePart({
			name = `HorizonHill_{i}`,
			position = ORIGIN + Vector3.new(hill.x, hill.h * 0.5 - 2, hill.z),
			size = Vector3.new(hill.w, hill.h, 28),
			color = Color3.fromRGB(48, 70, 56),
			material = Enum.Material.Grass,
			canCollide = false,
			castShadow = false,
			parent = driveway,
		})
	end
end

function MansionBuilder.Build(parent: Instance?): Folder
	local targetParent: Instance = parent or Workspace
	local existing = targetParent:FindFirstChild(FOLDER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	trackedGates = {}
	trackedTrophyParts = {}
	trackedHallwaySegments = {}
	trackedCar = nil

	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = targetParent
	currentFolder = folder

	buildGrandFoyer(folder)
	buildPortraitGallery(folder)
	buildBedroom(folder)
	buildCollapsingHallway(folder)
	buildCourtyardChasmWing(folder)
	buildGarage(folder)
	buildDriveway(folder)

	MansionBuilder.ResetHallway()

	return folder
end

function MansionBuilder.ResetHallway()
	local folder = MansionBuilder.GetFolder()

	-- 1. Restore MansionHallwayDoor and MansionGarageDoor
	local gatesToReset: { Instance } = {}
	if #trackedGates > 0 then
		for _, gate in trackedGates do
			table.insert(gatesToReset, gate)
		end
	else
		for _, gate in CollectionService:GetTagged(Tags.Names.PartyGate) do
			if gate:GetAttribute(Tags.Attributes.Chapter) == CHAPTER_NAME then
				table.insert(gatesToReset, gate)
			end
		end
	end

	for _, gate in gatesToReset do
		if gate:IsA("BasePart") then
			local closedCFrame = gate:GetAttribute("ClosedCFrame")
			if typeof(closedCFrame) == "CFrame" then
				gate.CFrame = closedCFrame
			end
			local closedTransparency = gate:GetAttribute("ClosedTransparency")
			if type(closedTransparency) == "number" then
				gate.Transparency = closedTransparency
			else
				gate.Transparency = 0
			end
			gate.CanCollide = true
		end
	end

	-- 2. Restore RoyalUnderwearTrophy and KeycardProp
	if #trackedTrophyParts > 0 then
		for _, part in trackedTrophyParts do
			if part.Parent ~= nil then
				restorePartInitialState(part)
			end
		end
	elseif folder ~= nil then
		local trophyModel = folder:FindFirstChild("RoyalUnderwearTrophy", true)
		if trophyModel ~= nil then
			for _, desc in trophyModel:GetDescendants() do
				if desc:IsA("BasePart") then
					restorePartInitialState(desc)
				end
			end
		end
	end

	-- 3. Restore GetawayCar to InitialCFrame
	local car = trackedCar
	if car == nil or car.Parent == nil then
		for _, inst in CollectionService:GetTagged(Tags.Names.MansionGetawayCar) do
			if inst:IsA("Model") and inst:GetAttribute(Tags.Attributes.Chapter) == CHAPTER_NAME then
				car = inst
				trackedCar = inst
				break
			end
		end
	end
	if car ~= nil and car.Parent ~= nil then
		local initialCarCFrame = car:GetAttribute("InitialCFrame")
		if typeof(initialCarCFrame) == "CFrame" then
			car:PivotTo(initialCarCFrame)
		end
	end

	-- 4. Clean up any runtime debris folders spawned inside MansionPrototype
	if folder ~= nil then
		for _, child in folder:GetChildren() do
			if
				child:IsA("Folder")
				and (
					DEBRIS_FOLDER_NAMES[child.Name]
					or child:GetAttribute("IsRuntimeDebris") == true
				)
			then
				child:Destroy()
			end
		end
	end

	-- 5. Restore decorative HallwaySegment* ceiling props
	if #trackedHallwaySegments > 0 then
		for _, segment in trackedHallwaySegments do
			if segment.Parent ~= nil then
				restorePartInitialState(segment)
			end
		end
	elseif folder ~= nil then
		for _, desc in folder:GetDescendants() do
			if desc:IsA("BasePart") and string.sub(desc.Name, 1, 14) == "HallwaySegment" then
				restorePartInitialState(desc)
			end
		end
	end
end

function MansionBuilder.GetFolder(): Folder?
	if currentFolder ~= nil and currentFolder.Parent ~= nil then
		return currentFolder
	end
	local existing = Workspace:FindFirstChild(FOLDER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		currentFolder = existing
		return existing
	end
	return nil
end

return MansionBuilder
