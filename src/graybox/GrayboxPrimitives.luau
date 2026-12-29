--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local WALL_THICKNESS = 1
local FLOOR_THICKNESS = 1
local DEFAULT_DOOR_WIDTH = 10
local DEFAULT_DOOR_HEIGHT = 11

export type PartProps = {
	name: string?,
	size: Vector3?,
	cframe: CFrame?,
	position: Vector3?,
	color: Color3?,
	material: Enum.Material?,
	materialVariant: string?,
	transparency: number?,
	canCollide: boolean?,
	canQuery: boolean?,
	canTouch: boolean?,
	anchored: boolean?,
	castShadow: boolean?,
	shape: Enum.PartType?,
	parent: Instance?,
}

export type DoorOpening = {
	width: number?,
	height: number?,
	offset: number?,
	fullOpen: boolean?,
}

export type RoomOpenings = {
	minusX: DoorOpening?,
	plusX: DoorOpening?,
	minusZ: DoorOpening?,
	plusZ: DoorOpening?,
	omitFloor: boolean?,
	omitCeiling: boolean?,
	wallMaterial: Enum.Material?,
	floorMaterial: Enum.Material?,
	ceilingMaterial: Enum.Material?,
	wallMaterialVariant: string?,
}

local GrayboxPrimitives = {}

GrayboxPrimitives.WALL_THICKNESS = WALL_THICKNESS
GrayboxPrimitives.FLOOR_THICKNESS = FLOOR_THICKNESS

function GrayboxPrimitives.MakePart(props: PartProps): Part
	local part = Instance.new("Part")
	part.Name = props.name or "Part"
	part.Size = props.size or Vector3.new(4, 1, 4)
	if props.cframe ~= nil then
		part.CFrame = props.cframe
	elseif props.position ~= nil then
		part.Position = props.position
	end
	part.Color = props.color or Color3.fromRGB(163, 162, 165)
	part.Material = props.material or Enum.Material.SmoothPlastic
	if props.materialVariant ~= nil and props.materialVariant ~= "" then
		part.MaterialVariant = props.materialVariant
	end
	part.Transparency = props.transparency or 0
	part.Anchored = if props.anchored ~= nil then props.anchored else true
	part.CanCollide = if props.canCollide ~= nil then props.canCollide else true
	if props.canQuery ~= nil then
		part.CanQuery = props.canQuery
	end
	if props.canTouch ~= nil then
		part.CanTouch = props.canTouch
	end
	if props.castShadow ~= nil then
		part.CastShadow = props.castShadow
	end
	if props.shape ~= nil then
		part.Shape = props.shape
	end
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.parent ~= nil then
		part.Parent = props.parent
	end
	return part
end

function GrayboxPrimitives.TagInstance(
	instance: Instance,
	tagName: string,
	attributes: { [string]: any }?
)
	CollectionService:AddTag(instance, tagName)
	if attributes ~= nil then
		for key, value in attributes do
			instance:SetAttribute(key, value)
		end
	end
end

local function buildWallAlongAxis(
	parent: Instance,
	wallName: string,
	wallCenter: Vector3,
	wallLength: number,
	wallHeight: number,
	thickness: number,
	alongX: boolean,
	color: Color3,
	opening: DoorOpening?,
	wallMaterial: Enum.Material,
	wallMaterialVariant: string?
)
	if opening ~= nil and opening.fullOpen == true then
		return
	end

	local function makeSegment(
		segName: string,
		lateralOffset: number,
		segLength: number,
		bottomOffset: number,
		segHeight: number
	)
		if segLength <= 0.05 or segHeight <= 0.05 then
			return
		end
		local yPos = wallCenter.Y - wallHeight / 2 + bottomOffset + segHeight / 2
		local pos: Vector3
		local size: Vector3
		if alongX then
			pos = Vector3.new(wallCenter.X + lateralOffset, yPos, wallCenter.Z)
			size = Vector3.new(segLength, segHeight, thickness)
		else
			pos = Vector3.new(wallCenter.X, yPos, wallCenter.Z + lateralOffset)
			size = Vector3.new(thickness, segHeight, segLength)
		end
		GrayboxPrimitives.MakePart({
			name = segName,
			position = pos,
			size = size,
			color = color,
			material = wallMaterial,
			materialVariant = wallMaterialVariant,
			parent = parent,
		})
	end

	if opening == nil then
		makeSegment(wallName, 0, wallLength, 0, wallHeight)
		return
	end

	local doorWidth = math.min(opening.width or DEFAULT_DOOR_WIDTH, wallLength)
	local doorHeight = math.min(opening.height or DEFAULT_DOOR_HEIGHT, wallHeight)
	local offset = opening.offset or 0
	local maxOffset = math.max(0, (wallLength - doorWidth) / 2)
	offset = math.clamp(offset, -maxOffset, maxOffset)

	local halfWall = wallLength / 2
	local openStart = offset - doorWidth / 2
	local openEnd = offset + doorWidth / 2

	local leftLen = openStart - -halfWall
	if leftLen > 0.05 then
		makeSegment(`{wallName}_Left`, -halfWall + leftLen / 2, leftLen, 0, wallHeight)
	end

	local rightLen = halfWall - openEnd
	if rightLen > 0.05 then
		makeSegment(`{wallName}_Right`, openEnd + rightLen / 2, rightLen, 0, wallHeight)
	end

	local lintelHeight = wallHeight - doorHeight
	if lintelHeight > 0.05 then
		makeSegment(`{wallName}_Top`, offset, doorWidth, doorHeight, lintelHeight)
	end
end

function GrayboxPrimitives.MakeRoom(
	parent: Instance,
	name: string,
	center: Vector3,
	size: Vector3,
	wallColor: Color3?,
	floorColor: Color3?,
	openings: RoomOpenings?
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local w = size.X
	local h = size.Y
	local l = size.Z
	local floorY = center.Y - h / 2
	local ceilY = center.Y + h / 2

	local resolvedWallColor = wallColor or Color3.fromRGB(110, 114, 120)
	local resolvedFloorColor = floorColor or Color3.fromRGB(82, 86, 92)
	local resolvedCeilingColor = Color3.fromRGB(70, 72, 78)

	local opts: RoomOpenings = openings or {}
	local resolvedWallMaterial = opts.wallMaterial or Enum.Material.Concrete
	local resolvedFloorMaterial = opts.floorMaterial or Enum.Material.Concrete
	local resolvedCeilingMaterial = opts.ceilingMaterial or Enum.Material.Concrete

	local extendMinusX = if opts.minusX ~= nil and opts.minusX.fullOpen then 0 else WALL_THICKNESS
	local extendPlusX = if opts.plusX ~= nil and opts.plusX.fullOpen then 0 else WALL_THICKNESS
	local extendMinusZ = if opts.minusZ ~= nil and opts.minusZ.fullOpen then 0 else WALL_THICKNESS
	local extendPlusZ = if opts.plusZ ~= nil and opts.plusZ.fullOpen then 0 else WALL_THICKNESS

	local slabSizeX = w + extendMinusX + extendPlusX
	local slabSizeZ = l + extendMinusZ + extendPlusZ
	local slabCenterX = center.X + (extendPlusX - extendMinusX) / 2
	local slabCenterZ = center.Z + (extendPlusZ - extendMinusZ) / 2

	if not opts.omitFloor then
		GrayboxPrimitives.MakePart({
			name = "Floor",
			position = Vector3.new(slabCenterX, floorY - FLOOR_THICKNESS / 2, slabCenterZ),
			size = Vector3.new(slabSizeX, FLOOR_THICKNESS, slabSizeZ),
			color = resolvedFloorColor,
			material = resolvedFloorMaterial,
			parent = model,
		})
	end

	if not opts.omitCeiling then
		GrayboxPrimitives.MakePart({
			name = "Ceiling",
			position = Vector3.new(slabCenterX, ceilY + WALL_THICKNESS / 2, slabCenterZ),
			size = Vector3.new(slabSizeX, WALL_THICKNESS, slabSizeZ),
			color = resolvedCeilingColor,
			material = resolvedCeilingMaterial,
			parent = model,
		})
	end

	buildWallAlongAxis(
		model,
		"Wall_MinusZ",
		Vector3.new(slabCenterX, center.Y, center.Z - l / 2 - WALL_THICKNESS / 2),
		slabSizeX,
		h,
		WALL_THICKNESS,
		true,
		resolvedWallColor,
		opts.minusZ,
		resolvedWallMaterial,
		opts.wallMaterialVariant
	)

	buildWallAlongAxis(
		model,
		"Wall_PlusZ",
		Vector3.new(slabCenterX, center.Y, center.Z + l / 2 + WALL_THICKNESS / 2),
		slabSizeX,
		h,
		WALL_THICKNESS,
		true,
		resolvedWallColor,
		opts.plusZ,
		resolvedWallMaterial,
		opts.wallMaterialVariant
	)

	buildWallAlongAxis(
		model,
		"Wall_MinusX",
		Vector3.new(center.X - w / 2 - WALL_THICKNESS / 2, center.Y, center.Z),
		l,
		h,
		WALL_THICKNESS,
		false,
		resolvedWallColor,
		opts.minusX,
		resolvedWallMaterial,
		opts.wallMaterialVariant
	)

	buildWallAlongAxis(
		model,
		"Wall_PlusX",
		Vector3.new(center.X + w / 2 + WALL_THICKNESS / 2, center.Y, center.Z),
		l,
		h,
		WALL_THICKNESS,
		false,
		resolvedWallColor,
		opts.plusX,
		resolvedWallMaterial,
		opts.wallMaterialVariant
	)

	return model
end

function GrayboxPrimitives.MakeDoor(
	parent: Instance,
	name: string,
	cframe: CFrame,
	size: Vector3,
	gateId: string,
	color: Color3?,
	chapter: string?
): Part
	local door = GrayboxPrimitives.MakePart({
		name = name,
		cframe = cframe,
		size = size,
		color = color or Color3.fromRGB(90, 96, 108),
		material = Enum.Material.DiamondPlate,
		transparency = 0,
		canCollide = true,
		parent = parent,
	})

	door:SetAttribute("ClosedCFrame", cframe)
	door:SetAttribute("ClosedTransparency", door.Transparency)

	local attrs: { [string]: any } = {
		[Tags.Attributes.Id] = gateId,
	}
	if chapter ~= nil then
		attrs[Tags.Attributes.Chapter] = chapter
	end

	GrayboxPrimitives.TagInstance(door, Tags.Names.PartyGate, attrs)

	return door
end

function GrayboxPrimitives.MakeCheckpointPad(
	parent: Instance,
	checkpointId: string,
	chapter: string,
	position: Vector3,
	size: Vector3?
): Part
	local padSize = size or Vector3.new(6, 0.2, 6)
	local pad = GrayboxPrimitives.MakePart({
		name = `Checkpoint_{checkpointId}`,
		position = position,
		size = padSize,
		color = Color3.fromRGB(58, 128, 96),
		material = Enum.Material.Concrete,
		transparency = 0,
		canCollide = true,
		parent = parent,
	})

	local padLight = Instance.new("PointLight")
	padLight.Brightness = 0.18
	padLight.Range = 6
	padLight.Color = Color3.fromRGB(75, 220, 150)
	padLight.Parent = pad

	GrayboxPrimitives.TagInstance(pad, Tags.Names.Checkpoint, {
		[Tags.Attributes.Id] = checkpointId,
		[Tags.Attributes.Chapter] = chapter,
	})

	local trim = GrayboxPrimitives.MakePart({
		name = `CheckpointTrim_{checkpointId}`,
		position = position - Vector3.new(0, 0.04, 0),
		size = Vector3.new(padSize.X + 0.8, padSize.Y, padSize.Z + 0.8),
		color = Color3.fromRGB(32, 40, 44),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = parent,
	})
	trim.CastShadow = false

	return pad
end

function GrayboxPrimitives.MakeSpawnPad(
	parent: Instance,
	chapter: string,
	position: Vector3,
	size: Vector3?
): SpawnLocation
	local spawnLocation = Instance.new("SpawnLocation")
	spawnLocation.Name = `Spawn_{chapter}`
	spawnLocation.Size = size or Vector3.new(6, 0.3, 6)
	spawnLocation.Position = position
	spawnLocation.Anchored = true
	spawnLocation.CanCollide = false
	spawnLocation.Neutral = true
	spawnLocation.Enabled = chapter == "Chapter1"
	spawnLocation.Color = Color3.fromRGB(70, 145, 220)
	spawnLocation.Transparency = 1
	spawnLocation.Material = Enum.Material.SmoothPlastic
	spawnLocation.TopSurface = Enum.SurfaceType.Smooth
	spawnLocation.BottomSurface = Enum.SurfaceType.Smooth
	spawnLocation.Duration = 0
	local defaultDecal = spawnLocation:FindFirstChildOfClass("Decal")
	if defaultDecal ~= nil then
		defaultDecal:Destroy()
	end
	spawnLocation.Parent = parent

	GrayboxPrimitives.TagInstance(spawnLocation, Tags.Names.SpawnPoint, {
		[Tags.Attributes.Chapter] = chapter,
	})

	return spawnLocation
end

function GrayboxPrimitives.MakeSign(
	parent: Instance,
	text: string,
	cframe: CFrame,
	size: Vector3?,
	bgColor: Color3?,
	textColor: Color3?
): Part
	local boardSize = size or Vector3.new(10, 2, 0.3)
	local board = GrayboxPrimitives.MakePart({
		name = `Sign_{string.sub(text, 1, 20)}`,
		cframe = cframe,
		size = boardSize,
		color = bgColor or Color3.fromRGB(28, 32, 38),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = parent,
	})
	board.CastShadow = false

	local surfaceGui = Instance.new("SurfaceGui")
	surfaceGui.Name = "SignGui"
	surfaceGui.Face = Enum.NormalId.Front
	surfaceGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surfaceGui.PixelsPerStud = 32
	surfaceGui.LightInfluence = 0.25
	surfaceGui.AlwaysOnTop = false
	surfaceGui.MaxDistance = 140
	surfaceGui.Parent = board

	local label = Instance.new("TextLabel")
	label.Name = "Label"
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = text
	label.TextColor3 = textColor or Color3.fromRGB(245, 245, 245)
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.Parent = surfaceGui

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0.06, 0)
	padding.PaddingRight = UDim.new(0.06, 0)
	padding.PaddingTop = UDim.new(0.12, 0)
	padding.PaddingBottom = UDim.new(0.12, 0)
	padding.Parent = label

	return board
end

function GrayboxPrimitives.MakeNarrativeZone(
	parent: Instance,
	beatId: string,
	chapter: string,
	cframe: CFrame,
	size: Vector3
): Part
	local zone = GrayboxPrimitives.MakePart({
		name = `Narrative_{beatId}`,
		cframe = cframe,
		size = size,
		color = Color3.fromRGB(100, 170, 255),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = parent,
	})

	GrayboxPrimitives.TagInstance(zone, Tags.Names.NarrativeZone, {
		[Tags.Attributes.BeatId] = beatId,
		[Tags.Attributes.Chapter] = chapter,
	})

	return zone
end

return table.freeze(GrayboxPrimitives)
