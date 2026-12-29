--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local PrisonCellDoorBuilder = require(script.Parent.Parent:WaitForChild("PrisonCellDoorBuilder"))
local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))

local CHAPTER_NAME = Chapter1Layout.ChapterName

local OpeningAndSpawnCellBuilder = {}

function OpeningAndSpawnCellBuilder.BuildSpawnCell(parent: Instance, trackedPickups: { BasePart })
	local bayCenterX = Chapter1Layout.SOUTH_ROW_CENTERS_X[1] -- -32.5
	local doorX = bayCenterX + Chapter1Layout.DOOR_LOCAL_X_OFFSET -- -34.0
	local cellCenterZ = 18.0
	local floorY = Chapter1Layout.FLOOR1_Y

	local room = GrayboxPrimitives.MakeRoom(
		parent,
		"PrisonCell_01",
		Vector3.new(bayCenterX, floorY + 7, cellCenterZ),
		Vector3.new(
			Chapter1Layout.CELL_BAY_WIDTH,
			Chapter1Layout.CELL_HEIGHT,
			Chapter1Layout.CELL_DEPTH
		),
		Chapter1Layout.PRISON_BRICK_COLORS.SpawnCell,
		Color3.fromRGB(74, 78, 82),
		{
			minusZ = { fullOpen = true }, -- sealed by Cellblock South wall with exact door cutout
			wallMaterial = Chapter1Layout.PRISON_WALL_MATERIAL,
			wallMaterialVariant = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT,
		}
	)

	GrayboxPrimitives.MakeCheckpointPad(
		room,
		"Cell",
		CHAPTER_NAME,
		Vector3.new(bayCenterX, floorY + 0.1, cellCenterZ - 1.5)
	)

	-- Bunk bed along +X wall
	GrayboxPrimitives.MakePart({
		name = "CellBunkFrame",
		position = Vector3.new(bayCenterX + 5.2, floorY + 1.0, cellCenterZ),
		size = Vector3.new(3.6, 2.0, 8.0),
		color = Color3.fromRGB(72, 76, 82),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "CellMattress",
		position = Vector3.new(bayCenterX + 5.2, floorY + 2.2, cellCenterZ),
		size = Vector3.new(3.4, 0.4, 7.6),
		color = Color3.fromRGB(130, 128, 118),
		material = Enum.Material.Fabric,
		parent = room,
	})

	-- Toilet prop along -X wall with gleaming Metal Shard
	local toiletX = bayCenterX - 5.2
	local toiletZ = cellCenterZ - 1.5
	GrayboxPrimitives.MakePart({
		name = "ToiletBase",
		position = Vector3.new(toiletX, floorY + 0.9, toiletZ),
		size = Vector3.new(2.6, 1.8, 2.8),
		color = Color3.fromRGB(192, 196, 200),
		material = Enum.Material.SmoothPlastic,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ToiletTank",
		position = Vector3.new(toiletX - 1.0, floorY + 2.5, toiletZ),
		size = Vector3.new(1.1, 2.2, 2.6),
		color = Color3.fromRGB(192, 196, 200),
		material = Enum.Material.SmoothPlastic,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ToiletWater",
		position = Vector3.new(toiletX + 0.4, floorY + 1.75, toiletZ),
		size = Vector3.new(1.6, 0.15, 1.8),
		color = Color3.fromRGB(115, 165, 185),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = room,
	})

	local shard = GrayboxPrimitives.MakePart({
		name = "ToiletShard",
		cframe = CFrame.new(toiletX + 0.5, floorY + 2.25, toiletZ + 0.2)
			* CFrame.Angles(0, math.rad(25), math.rad(18)),
		size = Vector3.new(0.45, 0.25, 1.6),
		color = Color3.fromRGB(95, 215, 245),
		material = Enum.Material.Neon,
		canCollide = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(shard, Tags.Names.Interactable, {
		[Tags.Attributes.Id] = Tags.InteractableIds.ToiletShard,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	table.insert(trackedPickups, shard)

	GrayboxPrimitives.MakeSign(
		room,
		"CHECK TOILET",
		Chapter1Layout.FacePlusX(Vector3.new(bayCenterX - 7.2, floorY + 5.2, toiletZ)),
		Vector3.new(5.5, 1.2, 0.25),
		Color3.fromRGB(36, 40, 48),
		Color3.fromRGB(175, 235, 255)
	)

	-- Hero Full-detail sliding steel prison cell door (Cell 01, requires Metal Shard)
	PrisonCellDoorBuilder.Build({
		parent = room,
		name = "PrisonCellDoor_01",
		detailLevel = "Full",
		cframe = CFrame.new(doorX, floorY, 10.5),
		doorId = ChapterConfig.Gates.CellDoor,
		cellNumber = "01",
		locked = true,
		slideDirection = 1,
		slideDistance = 5.10,
		openDuration = 1.35,
		closeDuration = 1.25,
		debounceSeconds = 0.45,
		requiredFlag = ChapterConfig.Flags.HasShard,
		gateId = ChapterConfig.Gates.CellDoor,
		nextObjectiveId = "ReachControlRoom",
		promptDistance = 5.0,
		lockedHint = Strings.Hints.NeedSharpTool,
		chapter = CHAPTER_NAME,
	})

	GrayboxPrimitives.MakeSign(
		room,
		"CELL 01 — NEED SHARP TOOL",
		Chapter1Layout.FacePlusZ(Vector3.new(doorX, floorY + 11.4, 11.2)),
		Vector3.new(9.5, 1.4, 0.3),
		Color3.fromRGB(38, 30, 26),
		Color3.fromRGB(255, 205, 85)
	)

	Chapter1Layout.AddCeilingLight(
		room,
		Vector3.new(bayCenterX, floorY + 13.7, cellCenterZ),
		Vector3.new(4.5, 0.25, 1.0),
		24
	)
end

return table.freeze(OpeningAndSpawnCellBuilder)
