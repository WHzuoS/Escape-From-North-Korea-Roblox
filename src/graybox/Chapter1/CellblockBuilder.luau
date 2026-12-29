--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local PrisonCellDoorBuilder = require(script.Parent.Parent:WaitForChild("PrisonCellDoorBuilder"))
local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))

local CHAPTER_NAME = Chapter1Layout.ChapterName
local WALL_T = 1.0
local WALL_COLOR = Chapter1Layout.PRISON_BRICK_COLORS.MainHall
local WALL_MATERIAL = Chapter1Layout.PRISON_WALL_MATERIAL
local WALL_MATERIAL_VARIANT = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT
local FLOOR1_COLOR = Color3.fromRGB(70, 74, 80)
local FLOOR2_COLOR = Color3.fromRGB(82, 86, 94)
local CEIL_COLOR = Color3.fromRGB(64, 68, 72)
local RAIL_COLOR = Color3.fromRGB(46, 52, 58)

local CellblockBuilder = {}

type Cutout = { startPos: number, endPos: number, bottomY: number, topY: number }

local function buildWallWithCutoutsAlongX(
	parent: Instance,
	namePrefix: string,
	wallZ: number,
	minX: number,
	maxX: number,
	bottomY: number,
	topY: number,
	cutouts: { Cutout },
	color: Color3
)
	table.sort(cutouts, function(a: Cutout, b: Cutout): boolean
		return a.startPos < b.startPos
	end)

	local wallH = topY - bottomY
	local cursor = minX
	local idx = 0

	for _, c in cutouts do
		local segStart = cursor
		local segEnd = math.max(cursor, c.startPos)
		if segEnd - segStart > 0.05 then
			idx += 1
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Seg_{idx}`,
				position = Vector3.new((segStart + segEnd) * 0.5, bottomY + wallH * 0.5, wallZ),
				size = Vector3.new(segEnd - segStart, wallH, WALL_T),
				color = color,
				material = WALL_MATERIAL,
				materialVariant = WALL_MATERIAL_VARIANT,
				parent = parent,
			})
		end

		local cw = c.endPos - c.startPos
		local cx = (c.startPos + c.endPos) * 0.5
		if c.bottomY - bottomY > 0.05 then
			local h = c.bottomY - bottomY
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Sill_{idx}`,
				position = Vector3.new(cx, bottomY + h * 0.5, wallZ),
				size = Vector3.new(cw, h, WALL_T),
				color = color,
				material = WALL_MATERIAL,
				materialVariant = WALL_MATERIAL_VARIANT,
				parent = parent,
			})
		end
		if topY - c.topY > 0.05 then
			local h = topY - c.topY
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Lintel_{idx}`,
				position = Vector3.new(cx, c.topY + h * 0.5, wallZ),
				size = Vector3.new(cw, h, WALL_T),
				color = color,
				material = WALL_MATERIAL,
				materialVariant = WALL_MATERIAL_VARIANT,
				parent = parent,
			})
		end
		cursor = math.max(cursor, c.endPos)
	end

	if maxX - cursor > 0.05 then
		idx += 1
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_End`,
			position = Vector3.new((cursor + maxX) * 0.5, bottomY + wallH * 0.5, wallZ),
			size = Vector3.new(maxX - cursor, wallH, WALL_T),
			color = color,
			material = WALL_MATERIAL,
			materialVariant = WALL_MATERIAL_VARIANT,
			parent = parent,
		})
	end
end

local function buildWallWithCutoutsAlongZ(
	parent: Instance,
	namePrefix: string,
	wallX: number,
	minZ: number,
	maxZ: number,
	bottomY: number,
	topY: number,
	cutouts: { Cutout },
	color: Color3
)
	table.sort(cutouts, function(a: Cutout, b: Cutout): boolean
		return a.startPos < b.startPos
	end)

	local wallH = topY - bottomY
	local cursor = minZ
	local idx = 0

	for _, c in cutouts do
		local segStart = cursor
		local segEnd = math.max(cursor, c.startPos)
		if segEnd - segStart > 0.05 then
			idx += 1
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Seg_{idx}`,
				position = Vector3.new(wallX, bottomY + wallH * 0.5, (segStart + segEnd) * 0.5),
				size = Vector3.new(WALL_T, wallH, segEnd - segStart),
				color = color,
				material = WALL_MATERIAL,
				materialVariant = WALL_MATERIAL_VARIANT,
				parent = parent,
			})
		end

		local cw = c.endPos - c.startPos
		local cz = (c.startPos + c.endPos) * 0.5
		if c.bottomY - bottomY > 0.05 then
			local h = c.bottomY - bottomY
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Sill_{idx}`,
				position = Vector3.new(wallX, bottomY + h * 0.5, cz),
				size = Vector3.new(WALL_T, h, cw),
				color = color,
				material = WALL_MATERIAL,
				materialVariant = WALL_MATERIAL_VARIANT,
				parent = parent,
			})
		end
		if topY - c.topY > 0.05 then
			local h = topY - c.topY
			GrayboxPrimitives.MakePart({
				name = `{namePrefix}_Lintel_{idx}`,
				position = Vector3.new(wallX, c.topY + h * 0.5, cz),
				size = Vector3.new(WALL_T, h, cw),
				color = color,
				material = WALL_MATERIAL,
				materialVariant = WALL_MATERIAL_VARIANT,
				parent = parent,
			})
		end
		cursor = math.max(cursor, c.endPos)
	end

	if maxZ - cursor > 0.05 then
		idx += 1
		GrayboxPrimitives.MakePart({
			name = `{namePrefix}_End`,
			position = Vector3.new(wallX, bottomY + wallH * 0.5, (cursor + maxZ) * 0.5),
			size = Vector3.new(WALL_T, wallH, maxZ - cursor),
			color = color,
			material = WALL_MATERIAL,
			materialVariant = WALL_MATERIAL_VARIANT,
			parent = parent,
		})
	end
end

local function buildRailingAlongX(
	parent: Instance,
	name: string,
	z: number,
	minX: number,
	maxX: number,
	y: number
)
	local len = maxX - minX
	local midX = (minX + maxX) * 0.5
	GrayboxPrimitives.MakePart({
		name = `{name}_Top`,
		position = Vector3.new(midX, y + 3.2, z),
		size = Vector3.new(len, 0.28, 0.28),
		color = RAIL_COLOR,
		material = Enum.Material.Metal,
		parent = parent,
	})
	GrayboxPrimitives.MakePart({
		name = `{name}_Mid`,
		position = Vector3.new(midX, y + 1.6, z),
		size = Vector3.new(len, 0.18, 0.18),
		color = RAIL_COLOR,
		material = Enum.Material.Metal,
		parent = parent,
	})
	local postCount = math.max(2, math.floor(len / 8) + 1)
	for i = 0, postCount - 1 do
		local px = minX + (len * i) / (postCount - 1)
		GrayboxPrimitives.MakePart({
			name = `{name}_Post_{i}`,
			position = Vector3.new(px, y + 1.6, z),
			size = Vector3.new(0.24, 3.2, 0.24),
			color = RAIL_COLOR,
			material = Enum.Material.Metal,
			parent = parent,
		})
	end
end

local function buildRailingAlongZ(
	parent: Instance,
	name: string,
	x: number,
	minZ: number,
	maxZ: number,
	y: number
)
	local len = maxZ - minZ
	local midZ = (minZ + maxZ) * 0.5
	GrayboxPrimitives.MakePart({
		name = `{name}_Top`,
		position = Vector3.new(x, y + 3.2, midZ),
		size = Vector3.new(0.28, 0.28, len),
		color = RAIL_COLOR,
		material = Enum.Material.Metal,
		parent = parent,
	})
	GrayboxPrimitives.MakePart({
		name = `{name}_Mid`,
		position = Vector3.new(x, y + 1.6, midZ),
		size = Vector3.new(0.18, 0.18, len),
		color = RAIL_COLOR,
		material = Enum.Material.Metal,
		parent = parent,
	})
	local postCount = math.max(2, math.floor(len / 8) + 1)
	for i = 0, postCount - 1 do
		local pz = minZ + (len * i) / (postCount - 1)
		GrayboxPrimitives.MakePart({
			name = `{name}_Post_{i}`,
			position = Vector3.new(x, y + 1.6, pz),
			size = Vector3.new(0.24, 3.2, 0.24),
			color = RAIL_COLOR,
			material = Enum.Material.Metal,
			parent = parent,
		})
	end
end

local function buildAmbientCell(
	parent: Instance,
	cellNum: number,
	center: Vector3,
	isSouthRow: boolean,
	floorY: number,
	doorCFrame: CFrame,
	detailLevel: "Full" | "Standard",
	locked: boolean
)
	local cellStr = string.format("%02d", cellNum)
	local w = if isSouthRow then Chapter1Layout.CELL_BAY_WIDTH else Chapter1Layout.CELL_DEPTH
	local l = if isSouthRow then Chapter1Layout.CELL_DEPTH else Chapter1Layout.CELL_BAY_WIDTH

	local cell = GrayboxPrimitives.MakeRoom(
		parent,
		`PrisonCell_{cellStr}`,
		Vector3.new(center.X, floorY + Chapter1Layout.CELL_HEIGHT * 0.5, center.Z),
		Vector3.new(w, Chapter1Layout.CELL_HEIGHT, l),
		Chapter1Layout.PRISON_BRICK_COLORS.AmbientCell,
		Color3.fromRGB(66, 68, 72),
		{
			minusZ = if isSouthRow then { fullOpen = true } else nil,
			plusX = if not isSouthRow then { fullOpen = true } else nil,
			wallMaterial = WALL_MATERIAL,
			wallMaterialVariant = WALL_MATERIAL_VARIANT,
		}
	)

	-- Minimal bunk prop against back wall
	if isSouthRow then
		GrayboxPrimitives.MakePart({
			name = `Bunk_{cellStr}`,
			position = Vector3.new(center.X + 2.5, floorY + 1.0, center.Z + 4.8),
			size = Vector3.new(6.8, 2.0, 3.0),
			color = Color3.fromRGB(58, 62, 66),
			material = Enum.Material.Metal,
			parent = cell,
		})
	else
		GrayboxPrimitives.MakePart({
			name = `Bunk_{cellStr}`,
			position = Vector3.new(center.X - 4.8, floorY + 1.0, center.Z - 2.5),
			size = Vector3.new(3.0, 2.0, 6.8),
			color = Color3.fromRGB(58, 62, 66),
			material = Enum.Material.Metal,
			parent = cell,
		})
	end

	-- Light every other ambient cell to keep performance lean while maintaining mood
	if cellNum <= 4 or cellNum % 2 == 0 then
		Chapter1Layout.AddCeilingLight(
			cell,
			Vector3.new(center.X, floorY + Chapter1Layout.CELL_HEIGHT - 0.3, center.Z),
			Vector3.new(3.2, 0.25, 0.9),
			18,
			0.75
		)
	end

	PrisonCellDoorBuilder.Build({
		parent = cell,
		name = `PrisonCellDoor_{cellStr}`,
		detailLevel = detailLevel,
		cframe = doorCFrame,
		doorId = `CellDoor_{cellStr}`,
		cellNumber = cellStr,
		locked = locked,
		slideDirection = 1,
		slideDistance = 5.10,
		openDuration = 1.35,
		closeDuration = 1.25,
		debounceSeconds = 0.45,
		requiredFlag = "",
		lockedHint = `Cell {cellStr} is locked tight.`,
		chapter = CHAPTER_NAME,
	})
end

local function makeObstacleProp(
	parent: Instance,
	name: string,
	pos: Vector3,
	size: Vector3,
	color: Color3,
	material: Enum.Material
)
	local part = GrayboxPrimitives.MakePart({
		name = name,
		position = pos,
		size = size,
		color = color,
		material = material,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(part, Tags.Names.GuardObstacle, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	return part
end

local function buildCafeteriaTable(parent: Instance, name: string, basePos: Vector3): Model
	local tableModel = Instance.new("Model")
	tableModel.Name = name
	tableModel.Parent = parent

	local steelDark = Color3.fromRGB(58, 62, 68)
	local topColor = Color3.fromRGB(132, 108, 82)
	local benchColor = Color3.fromRGB(112, 92, 70)

	-- Tabletop (Y = 2.825..3.175)
	GrayboxPrimitives.MakePart({
		name = "TableTop",
		position = basePos + Vector3.new(0, 3.0, 0),
		size = Vector3.new(9.0, 0.35, 3.4),
		color = topColor,
		material = Enum.Material.WoodPlanks,
		parent = tableModel,
	})
	-- 4 table legs + central stretcher crossbar
	for _, xOff in { -3.8, 3.8 } do
		for _, zOff in { -1.25, 1.25 } do
			GrayboxPrimitives.MakePart({
				name = `TableLeg_{xOff}_{zOff}`,
				position = basePos + Vector3.new(xOff, 1.425, zOff),
				size = Vector3.new(0.32, 2.85, 0.32),
				color = steelDark,
				material = Enum.Material.Metal,
				parent = tableModel,
			})
		end
	end
	GrayboxPrimitives.MakePart({
		name = "TableCrossbar",
		position = basePos + Vector3.new(0, 1.0, 0),
		size = Vector3.new(7.4, 0.24, 0.28),
		color = steelDark,
		material = Enum.Material.Metal,
		parent = tableModel,
	})

	-- Two flanking benches + bench legs
	for _, zSide in { -1, 1 } do
		local bz = zSide * 2.25
		GrayboxPrimitives.MakePart({
			name = if zSide < 0 then "Bench_North" else "Bench_South",
			position = basePos + Vector3.new(0, 1.5, bz),
			size = Vector3.new(8.4, 0.28, 1.0),
			color = benchColor,
			material = Enum.Material.WoodPlanks,
			parent = tableModel,
		})
		for _, xOff in { -3.4, 3.4 } do
			GrayboxPrimitives.MakePart({
				name = `BenchLeg_{zSide}_{xOff}`,
				position = basePos + Vector3.new(xOff, 0.7, bz),
				size = Vector3.new(0.26, 1.4, 0.7),
				color = steelDark,
				material = Enum.Material.Metal,
				parent = tableModel,
			})
		end
	end

	GrayboxPrimitives.TagInstance(tableModel, Tags.Names.GuardObstacle, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	return tableModel
end

function CellblockBuilder.Build(parent: Instance): Model
	local block = Instance.new("Model")
	block.Name = "Cellblock"
	block.Parent = parent

	local f1 = Chapter1Layout.FLOOR1_Y
	local f2 = Chapter1Layout.FLOOR2_Y
	local ceilY = Chapter1Layout.FLOOR2_CEIL_Y
	local minX = Chapter1Layout.HALL_MIN_X
	local maxX = Chapter1Layout.HALL_MAX_X
	local minZ = Chapter1Layout.HALL_MIN_Z
	local maxZ = Chapter1Layout.HALL_MAX_Z
	local hallW = maxX - minX
	local hallL = maxZ - minZ
	local midX = (minX + maxX) * 0.5
	local midZ = (minZ + maxZ) * 0.5

	-- Floor 1 slab & Main High Ceiling
	GrayboxPrimitives.MakePart({
		name = "Floor1_Slab",
		position = Vector3.new(midX, f1 - 0.5, midZ),
		size = Vector3.new(hallW + 2, 1, hallL + 2),
		color = FLOOR1_COLOR,
		material = Enum.Material.Concrete,
		parent = block,
	})
	GrayboxPrimitives.MakePart({
		name = "Hall_Ceiling",
		position = Vector3.new(midX, ceilY + 0.5, midZ),
		size = Vector3.new(hallW + 2, 1, hallL + 2),
		color = CEIL_COLOR,
		material = Enum.Material.Concrete,
		parent = block,
	})

	-- Floor 2 Perimeter Balcony Slabs (Y = 20..22, top Y = 22)
	local slabY = f2 - 1.0
	local slabT = 2.0
	-- North Balcony (full unbroken width X [-50, +70], Z [-110, -94])
	GrayboxPrimitives.MakePart({
		name = "F2_Balcony_North",
		position = Vector3.new(midX, slabY, -102),
		size = Vector3.new(hallW, slabT, 16),
		color = FLOOR2_COLOR,
		material = Enum.Material.Concrete,
		parent = block,
	})
	-- South Balcony (stops at X = +54 to leave open stairwell for SE Staircase)
	GrayboxPrimitives.MakePart({
		name = "F2_Balcony_South",
		position = Vector3.new((-50 + 54) * 0.5, slabY, 2),
		size = Vector3.new(104, slabT, 16),
		color = FLOOR2_COLOR,
		material = Enum.Material.Concrete,
		parent = block,
	})
	-- West Balcony (X [-50, -34], Z [-94, -6])
	GrayboxPrimitives.MakePart({
		name = "F2_Balcony_West",
		position = Vector3.new(-42, slabY, -50),
		size = Vector3.new(16, slabT, 88),
		color = FLOOR2_COLOR,
		material = Enum.Material.Concrete,
		parent = block,
	})
	-- East Balcony (X [+54, +70], Z [-94, -34]; SE staircase lands at Z = -34)
	GrayboxPrimitives.MakePart({
		name = "F2_Balcony_East",
		position = Vector3.new(62, slabY, -64),
		size = Vector3.new(16, slabT, 60),
		color = FLOOR2_COLOR,
		material = Enum.Material.Concrete,
		parent = block,
	})

	-- Waist-high atrium guardrails so players can watch Floor 1 guards from above.
	-- Rail_North leaves X [-34..-20] open for the top landing of GrandStair_West.
	buildRailingAlongX(block, "Rail_North", -94.2, -20, 54, f2)
	buildRailingAlongX(block, "Rail_South", -5.8, -34, 54, f2)
	buildRailingAlongZ(block, "Rail_West", -34.2, -94, -6, f2)
	buildRailingAlongZ(block, "Rail_East", 54.2, -94, -34, f2)
	-- Connect top handrail ends of GrandStair_SE neatly to Rail_East and Wall_East
	buildRailingAlongX(block, "Rail_SE_TopWest", -34.0, 54.2, 56.25, f2)
	buildRailingAlongX(block, "Rail_SE_TopEast", -34.0, 67.75, 70.0, f2)

	-- 2 Grand Staircases (Y = 0 -> Y = 22)
	-- SE Staircase rises South -> North inside X [+56, +68], Z [+4 -> -34]
	Chapter1Layout.BuildStaircase(block, "GrandStair_SE", 62, 12, 4, -34, f1, f2)
	-- West Staircase spans X [-33.9, -20.0], closing the gap against F2_Balcony_West (X = -34)
	Chapter1Layout.BuildStaircase(block, "GrandStair_West", -26.95, 13.9, -56, -94, f1, f2)

	-- Build South Wall cutouts for Cell01..Cell06 (F1) and Cell13..Cell18 (F2)
	local southCutoutsF1: { Cutout } = {}
	local southCutoutsF2: { Cutout } = {}
	for _, cx in Chapter1Layout.SOUTH_ROW_CENTERS_X do
		local doorX = cx + Chapter1Layout.DOOR_LOCAL_X_OFFSET
		table.insert(southCutoutsF1, {
			startPos = doorX - 2.5,
			endPos = doorX + 2.5,
			bottomY = f1,
			topY = f1 + Chapter1Layout.DOOR_HEIGHT,
		})
		table.insert(southCutoutsF2, {
			startPos = doorX - 2.5,
			endPos = doorX + 2.5,
			bottomY = f2,
			topY = f2 + Chapter1Layout.DOOR_HEIGHT,
		})
	end
	buildWallWithCutoutsAlongX(
		block,
		"Wall_South_F1",
		10.5,
		minX - 1,
		maxX + 1,
		f1,
		f2,
		southCutoutsF1,
		WALL_COLOR
	)
	buildWallWithCutoutsAlongX(
		block,
		"Wall_South_F2",
		10.5,
		minX - 1,
		maxX + 1,
		f2,
		ceilY,
		southCutoutsF2,
		WALL_COLOR
	)

	-- Build West Wall cutouts for Cell07..Cell12 (F1) and Cell19..Cell24 (F2)
	local westCutoutsF1: { Cutout } = {}
	local westCutoutsF2: { Cutout } = {}
	for _, cz in Chapter1Layout.WEST_ROW_CENTERS_Z do
		local doorZ = cz + Chapter1Layout.DOOR_LOCAL_X_OFFSET
		table.insert(westCutoutsF1, {
			startPos = doorZ - 2.5,
			endPos = doorZ + 2.5,
			bottomY = f1,
			topY = f1 + Chapter1Layout.DOOR_HEIGHT,
		})
		table.insert(westCutoutsF2, {
			startPos = doorZ - 2.5,
			endPos = doorZ + 2.5,
			bottomY = f2,
			topY = f2 + Chapter1Layout.DOOR_HEIGHT,
		})
	end
	buildWallWithCutoutsAlongZ(
		block,
		"Wall_West_F1",
		-50.5,
		minZ - 1,
		maxZ + 1,
		f1,
		f2,
		westCutoutsF1,
		WALL_COLOR
	)
	buildWallWithCutoutsAlongZ(
		block,
		"Wall_West_F2",
		-50.5,
		minZ - 1,
		maxZ + 1,
		f2,
		ceilY,
		westCutoutsF2,
		WALL_COLOR
	)

	-- East Wall (opening at Z = -60, width 12, height 12 into NE Laser Threshold)
	buildWallWithCutoutsAlongZ(block, "Wall_East", 70.5, minZ - 1, maxZ + 1, f1, ceilY, {
		{ startPos = -66, endPos = -54, bottomY = f1, topY = f1 + 12 },
	}, WALL_COLOR)

	-- North Wall (doorway + glass overlook windows into Floor 2 Control Room at X = +28)
	buildWallWithCutoutsAlongX(block, "Wall_North", -110.5, minX - 1, maxX + 1, f1, ceilY, {
		{ startPos = 12, endPos = 22, bottomY = f2 + 3.5, topY = f2 + 10.5 },
		{ startPos = 23, endPos = 33, bottomY = f2, topY = f2 + 11 },
		{ startPos = 34, endPos = 44, bottomY = f2 + 3.5, topY = f2 + 10.5 },
	}, WALL_COLOR)

	-- Build Cell02..Cell24 (Cell01 is built by OpeningAndSpawnCellBuilder)
	local unlockedAmbient: { [number]: boolean } = {
		[2] = true,
		[8] = true,
		[15] = true,
		[20] = true,
	}
	-- South row Floor 1: Cell02..Cell06
	for i = 2, 6 do
		local cx = Chapter1Layout.SOUTH_ROW_CENTERS_X[i]
		local doorX = cx + Chapter1Layout.DOOR_LOCAL_X_OFFSET
		buildAmbientCell(
			block,
			i,
			Vector3.new(cx, f1, 18.0),
			true,
			f1,
			CFrame.new(doorX, f1, 10.5),
			if i <= 3 then "Full" else "Standard",
			not unlockedAmbient[i]
		)
	end
	-- West row Floor 1: Cell07..Cell12
	for i = 1, 6 do
		local cellNum = 6 + i
		local cz = Chapter1Layout.WEST_ROW_CENTERS_Z[i]
		local doorZ = cz + Chapter1Layout.DOOR_LOCAL_X_OFFSET
		buildAmbientCell(
			block,
			cellNum,
			Vector3.new(-58.0, f1, cz),
			false,
			f1,
			CFrame.new(-50.5, f1, doorZ) * CFrame.Angles(0, -math.rad(90), 0),
			"Standard",
			not unlockedAmbient[cellNum]
		)
	end
	-- South row Floor 2: Cell13..Cell18
	for i = 1, 6 do
		local cellNum = 12 + i
		local cx = Chapter1Layout.SOUTH_ROW_CENTERS_X[i]
		local doorX = cx + Chapter1Layout.DOOR_LOCAL_X_OFFSET
		buildAmbientCell(
			block,
			cellNum,
			Vector3.new(cx, f2, 18.0),
			true,
			f2,
			CFrame.new(doorX, f2, 10.5),
			"Standard",
			not unlockedAmbient[cellNum]
		)
	end
	-- West row Floor 2: Cell19..Cell24
	for i = 1, 6 do
		local cellNum = 18 + i
		local cz = Chapter1Layout.WEST_ROW_CENTERS_Z[i]
		local doorZ = cz + Chapter1Layout.DOOR_LOCAL_X_OFFSET
		buildAmbientCell(
			block,
			cellNum,
			Vector3.new(-58.0, f2, cz),
			false,
			f2,
			CFrame.new(-50.5, f2, doorZ) * CFrame.Angles(0, -math.rad(90), 0),
			"Standard",
			not unlockedAmbient[cellNum]
		)
	end

	-- Full-height Structural Atrium Columns (Y = 0 -> Hall Ceiling Y = 42, tagged GuardObstacle)
	local hallH = ceilY - f1
	local pillarColor = Color3.fromRGB(78, 82, 88)
	local trimConcrete = Color3.fromRGB(64, 68, 74)
	local beamY = ceilY - 1.25
	local beamH = 2.5
	local beamW = 2.6
	local pillarCoords = {
		{ x = -10, z = -34 },
		{ x = 28, z = -34 },
		{ x = -10, z = -76 },
		{ x = 28, z = -76 },
	}
	for i, coord in pillarCoords do
		makeObstacleProp(
			block,
			`AtriumPillar_{i}`,
			Vector3.new(coord.x, f1 + hallH * 0.5, coord.z),
			Vector3.new(4, hallH, 4),
			pillarColor,
			Enum.Material.Concrete
		)
		-- Floor base plinth & ceiling capital anchoring each column structurally
		GrayboxPrimitives.MakePart({
			name = `AtriumPillarPlinth_{i}`,
			position = Vector3.new(coord.x, f1 + 0.65, coord.z),
			size = Vector3.new(4.9, 1.3, 4.9),
			color = trimConcrete,
			material = Enum.Material.Concrete,
			canCollide = false,
			parent = block,
		})
		GrayboxPrimitives.MakePart({
			name = `AtriumPillarCapital_{i}`,
			position = Vector3.new(coord.x, ceilY - 1.4, coord.z),
			size = Vector3.new(5.2, 2.8, 5.2),
			color = trimConcrete,
			material = Enum.Material.Concrete,
			canCollide = false,
			parent = block,
		})
	end

	-- Structural ceiling girders spanning wall-to-wall across the 4 atrium columns
	for i, bz in { -34, -76 } do
		GrayboxPrimitives.MakePart({
			name = `AtriumCeilingBeam_X_{i}`,
			position = Vector3.new(midX, beamY, bz),
			size = Vector3.new(hallW, beamH, beamW),
			color = trimConcrete,
			material = Enum.Material.Concrete,
			canCollide = false,
			parent = block,
		})
	end
	for i, bx in { -10, 28 } do
		GrayboxPrimitives.MakePart({
			name = `AtriumCeilingBeam_Z_{i}`,
			position = Vector3.new(bx, beamY, midZ),
			size = Vector3.new(beamW, beamH, hallL),
			color = trimConcrete,
			material = Enum.Material.Concrete,
			canCollide = false,
			parent = block,
		})
	end

	-- Under-balcony support columns anchoring the Floor 2 perimeter walkways to Floor 1
	local balconyH = (f2 - slabT) - f1 -- 20 studs (Y = 0..20, flush under balcony slabs)
	for i, bPos in
		{
			Vector3.new(-35.1, f1 + balconyH * 0.5, -7.1), -- SW balcony corner
			Vector3.new(-35.1, f1 + balconyH * 0.5, -92.9), -- NW balcony corner
			Vector3.new(55.1, f1 + balconyH * 0.5, -92.9), -- NE balcony corner
			Vector3.new(52.8, f1 + balconyH * 0.5, -7.1), -- SE free edge of South balcony
		}
	do
		makeObstacleProp(
			block,
			`BalconySupportPillar_{i}`,
			bPos,
			Vector3.new(2.2, balconyH, 2.2),
			trimConcrete,
			Enum.Material.Concrete
		)
	end

	-- Floor 1 Stealth Cover Crates & Cafeteria Tables (all tagged GuardObstacle)
	for i, pos in
		{
			Vector3.new(-22, f1 + 2, -6),
			Vector3.new(4, f1 + 2, -10),
			Vector3.new(32, f1 + 2, -8),
			Vector3.new(-42, f1 + 2, -40),
			Vector3.new(-42, f1 + 2, -72),
			Vector3.new(10, f1 + 2, -55),
			Vector3.new(38, f1 + 2, -58),
		}
	do
		makeObstacleProp(
			block,
			`CoverCrate_{i}`,
			pos,
			Vector3.new(4, 4, 4),
			Color3.fromRGB(124, 92, 58),
			Enum.Material.WoodPlanks
		)
	end

	for i, pos in
		{
			Vector3.new(14, f1, -44),
			Vector3.new(14, f1, -68),
		}
	do
		buildCafeteriaTable(block, `CafeteriaTable_{i}`, pos)
	end

	-- 4 Multi-Floor Patrol Zones (strict Y-band isolation)
	-- Guard1: Floor 1 South Row (PingPong)
	Chapter1Layout.MakeGuardZone(
		block,
		"Guard1",
		Vector3.new(2, f1 + 9, -7),
		Vector3.new(96, 18, 30),
		"PingPong",
		{
			Vector3.new(-34, f1 + 3, -1),
			Vector3.new(-8, f1 + 3, -1),
			Vector3.new(20, f1 + 3, -1),
			Vector3.new(42, f1 + 3, -1),
		}
	)
	-- Guard2: Floor 1 Central/East Yard (Loop)
	Chapter1Layout.MakeGuardZone(
		block,
		"Guard2",
		Vector3.new(29, f1 + 9, -57),
		Vector3.new(46, 18, 66),
		"Loop",
		{
			Vector3.new(16, f1 + 3, -30),
			Vector3.new(44, f1 + 3, -30),
			Vector3.new(44, f1 + 3, -82),
			Vector3.new(16, f1 + 3, -82),
		}
	)
	-- Guard3: Floor 1 West Row (PingPong)
	Chapter1Layout.MakeGuardZone(
		block,
		"Guard3",
		Vector3.new(-42, f1 + 9, -58),
		Vector3.new(15, 18, 72),
		"PingPong",
		{
			Vector3.new(-41, f1 + 3, -26),
			Vector3.new(-41, f1 + 3, -56),
			Vector3.new(-41, f1 + 3, -88),
		}
	)
	-- Guard4: Floor 2 Upper North Balcony (PingPong)
	Chapter1Layout.MakeGuardZone(
		block,
		"Guard4",
		Vector3.new(10, f2 + 9, -102),
		Vector3.new(116, 18, 14),
		"PingPong",
		{
			Vector3.new(-34, f2 + 3, -102),
			Vector3.new(4, f2 + 3, -102),
			Vector3.new(46, f2 + 3, -102),
		}
	)

	-- Directional Signage & Narrative Zones
	GrayboxPrimitives.MakeSign(
		block,
		"STAIRS TO FLOOR 2 CONTROL ROOM ^",
		Chapter1Layout.FaceMinusZ(Vector3.new(62, f1 + 12, 9.85)),
		Vector3.new(11, 1.8, 0.3),
		Color3.fromRGB(28, 40, 56),
		Color3.fromRGB(130, 220, 255)
	)
	GrayboxPrimitives.MakeSign(
		block,
		"NE SECURITY WING -> (DISABLE LASERS ON F2)",
		Chapter1Layout.FaceMinusX(Vector3.new(69.85, f1 + 13.5, -60)),
		Vector3.new(14, 1.8, 0.3),
		Color3.fromRGB(54, 24, 24),
		Color3.fromRGB(255, 130, 110)
	)
	GrayboxPrimitives.MakeSign(
		block,
		"CONTROL ROOM ^",
		Chapter1Layout.FacePlusZ(Vector3.new(28, f2 + 12.5, -109.5)),
		Vector3.new(10, 1.8, 0.3),
		Color3.fromRGB(24, 48, 38),
		Color3.fromRGB(140, 255, 190)
	)

	GrayboxPrimitives.MakeNarrativeZone(
		block,
		"CellblockEntry",
		CHAPTER_NAME,
		CFrame.new(-34, f1 + 5, 3),
		Vector3.new(14, 10, 10)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		block,
		"GuardCorridor",
		CHAPTER_NAME,
		CFrame.new(0, f1 + 5, -1),
		Vector3.new(18, 10, 12)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		block,
		"UpperWalkway",
		CHAPTER_NAME,
		CFrame.new(62, f2 + 5, -42),
		Vector3.new(14, 10, 14)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		block,
		"UpperWalkway",
		CHAPTER_NAME,
		CFrame.new(-26, f2 + 5, -101),
		Vector3.new(14, 10, 12)
	)

	-- Atrium overhead lighting (Floor 2 ceiling + under-balcony fill lights)
	for _, lx in { -22, 10, 42 } do
		for _, lz in { -18, -52, -86 } do
			Chapter1Layout.AddCeilingLight(
				block,
				Vector3.new(lx, ceilY - 0.3, lz),
				Vector3.new(8, 0.3, 1.6),
				56,
				1.1
			)
		end
	end
	for _, lx in { -32, 0, 32 } do
		Chapter1Layout.AddCeilingLight(
			block,
			Vector3.new(lx, f2 - 2.2, 2),
			Vector3.new(5, 0.25, 1.0),
			30,
			0.85
		)
	end
	for _, lz in { -22, -52, -82 } do
		Chapter1Layout.AddCeilingLight(
			block,
			Vector3.new(-42, f2 - 2.2, lz),
			Vector3.new(1.0, 0.25, 5),
			30,
			0.85
		)
	end

	return block
end

return table.freeze(CellblockBuilder)
