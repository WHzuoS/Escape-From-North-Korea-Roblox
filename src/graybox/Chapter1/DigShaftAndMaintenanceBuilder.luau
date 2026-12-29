--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))

local CHAPTER_NAME = Chapter1Layout.ChapterName

local DigShaftAndMaintenanceBuilder = {}

function DigShaftAndMaintenanceBuilder.Build(parent: Instance, trackedPickups: { BasePart }): Folder
	local group = Instance.new("Folder")
	group.Name = "MaintenanceAndDigShaft"
	group.Parent = parent

	local mt = Chapter1Layout.MAINTENANCE
	local sh = Chapter1Layout.DIG_SHAFT
	local mtW = mt.maxX - mt.minX -- 40
	local mtL = mt.maxZ - mt.minZ -- 39
	local mtMidX = (mt.minX + mt.maxX) * 0.5 -- 116
	local mtMidZ = (mt.minZ + mt.maxZ) * 0.5 -- -112.5

	local room = GrayboxPrimitives.MakeRoom(
		group,
		"MaintenanceRoom",
		Vector3.new(mtMidX, mt.floorY + mt.height * 0.5, mtMidZ),
		Vector3.new(mtW, mt.height, mtL),
		Chapter1Layout.PRISON_BRICK_COLORS.Maintenance,
		Color3.fromRGB(78, 76, 70),
		{
			omitFloor = true,
			plusZ = { fullOpen = true }, -- shared doorway with SecurityOffice north wall
			wallMaterial = Chapter1Layout.PRISON_WALL_MATERIAL,
			wallMaterialVariant = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT,
		}
	)

	-- 4 solid floor slabs leaving exact 12x12 cutout at X [110..122], Z [-126..-114]
	local floorColor = Color3.fromRGB(78, 76, 70)
	local sMinX, sMaxX = sh.centerX - sh.width * 0.5, sh.centerX + sh.width * 0.5 -- 110, 122
	local sMinZ, sMaxZ = sh.centerZ - sh.length * 0.5, sh.centerZ + sh.length * 0.5 -- -126, -114

	-- South slab (Z: -114 to -92.5)
	GrayboxPrimitives.MakePart({
		name = "Floor_South",
		position = Vector3.new(mtMidX, mt.floorY - 0.5, (sMaxZ + mt.maxZ) * 0.5),
		size = Vector3.new(mtW + 2, 1, mt.maxZ - sMaxZ + 1),
		color = floorColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	-- North slab (Z: -132 to -126)
	GrayboxPrimitives.MakePart({
		name = "Floor_North",
		position = Vector3.new(mtMidX, mt.floorY - 0.5, (mt.minZ + sMinZ) * 0.5),
		size = Vector3.new(mtW + 2, 1, sMinZ - mt.minZ + 1),
		color = floorColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	-- West slab (X: 96 to 110, Z: -126 to -114)
	GrayboxPrimitives.MakePart({
		name = "Floor_West",
		position = Vector3.new((mt.minX + sMinX) * 0.5, mt.floorY - 0.5, sh.centerZ),
		size = Vector3.new(sMinX - mt.minX + 1, 1, sh.length),
		color = floorColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	-- East slab (X: 122 to 136, Z: -126 to -114)
	GrayboxPrimitives.MakePart({
		name = "Floor_East",
		position = Vector3.new((sMaxX + mt.maxX) * 0.5, mt.floorY - 0.5, sh.centerZ),
		size = Vector3.new(mt.maxX - sMaxX + 1, 1, sh.length),
		color = floorColor,
		material = Enum.Material.Concrete,
		parent = room,
	})

	-- Storage shelves along West wall holding MaintenanceShovel
	for i, sz in { -104, -114, -124 } do
		GrayboxPrimitives.MakePart({
			name = `Shelf_{i}`,
			position = Vector3.new(mt.minX + 2.5, mt.floorY + 3.2, sz),
			size = Vector3.new(3.2, 6.4, 7.0),
			color = Color3.fromRGB(92, 76, 56),
			material = Enum.Material.WoodPlanks,
			parent = room,
		})
	end

	local handleCFrame = CFrame.new(mt.minX + 4.8, mt.floorY + 3.35, -109)
		* CFrame.Angles(0, 0, math.rad(14))
	local shovelHandle = GrayboxPrimitives.MakePart({
		name = "MaintenanceShovel",
		cframe = handleCFrame,
		size = Vector3.new(0.45, 4.6, 0.45),
		color = Color3.fromRGB(160, 114, 62),
		material = Enum.Material.Wood,
		canCollide = false,
		parent = room,
	})
	GrayboxPrimitives.TagInstance(shovelHandle, Tags.Names.Interactable, {
		[Tags.Attributes.Id] = Tags.InteractableIds.MaintenanceShovel,
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	table.insert(trackedPickups, shovelHandle)

	local shovelBlade = GrayboxPrimitives.MakePart({
		name = "MaintenanceShovelBlade",
		cframe = handleCFrame * CFrame.new(0, -2.55, 0),
		size = Vector3.new(0.22, 1.6, 1.4),
		color = Color3.fromRGB(190, 200, 212),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = room,
	})
	table.insert(trackedPickups, shovelBlade)

	GrayboxPrimitives.MakeSign(
		room,
		"SHOVEL",
		Chapter1Layout.FacePlusX(Vector3.new(mt.minX + 0.6, mt.floorY + 7.2, -109)),
		Vector3.new(4.8, 1.2, 0.25),
		Color3.fromRGB(40, 36, 28),
		Color3.fromRGB(255, 220, 95)
	)

	-- Bao's radio crate prop
	GrayboxPrimitives.MakePart({
		name = "RadioCrate",
		position = Vector3.new(mt.maxX - 4.0, mt.floorY + 1.3, -104),
		size = Vector3.new(3.2, 2.6, 3.2),
		color = Color3.fromRGB(110, 84, 56),
		material = Enum.Material.WoodPlanks,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "BaoRadioProp",
		position = Vector3.new(mt.maxX - 4.0, mt.floorY + 3.1, -104),
		size = Vector3.new(1.6, 1.0, 0.9),
		color = Color3.fromRGB(44, 54, 48),
		material = Enum.Material.Metal,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "BaoRadioLight",
		position = Vector3.new(mt.maxX - 4.5, mt.floorY + 3.15, -103.52),
		size = Vector3.new(0.25, 0.25, 0.08),
		color = Color3.fromRGB(90, 255, 130),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = room,
	})

	-- Protective caution curbs around 3 edges of the Dig Shaft opening
	local curbColor = Color3.fromRGB(235, 185, 45)
	GrayboxPrimitives.MakePart({
		name = "ShaftCurb_North",
		position = Vector3.new(sh.centerX, mt.floorY + 0.6, sMinZ - 0.35),
		size = Vector3.new(sh.width + 1.4, 1.2, 0.7),
		color = curbColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ShaftCurb_West",
		position = Vector3.new(sMinX - 0.35, mt.floorY + 0.6, sh.centerZ),
		size = Vector3.new(0.7, 1.2, sh.length),
		color = curbColor,
		material = Enum.Material.Concrete,
		parent = room,
	})
	GrayboxPrimitives.MakePart({
		name = "ShaftCurb_East",
		position = Vector3.new(sMaxX + 0.35, mt.floorY + 0.6, sh.centerZ),
		size = Vector3.new(0.7, 1.2, sh.length),
		color = curbColor,
		material = Enum.Material.Concrete,
		parent = room,
	})

	GrayboxPrimitives.MakeSign(
		room,
		"DIG SHAFT — NEED SHOVEL (5 LAYERS)",
		Chapter1Layout.FacePlusZ(Vector3.new(sh.centerX, mt.floorY + 11.5, mt.minZ + 0.15)),
		Vector3.new(13, 1.8, 0.3),
		Color3.fromRGB(48, 38, 22),
		Color3.fromRGB(255, 206, 76)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"MaintenanceRoom",
		CHAPTER_NAME,
		CFrame.new(mtMidX, mt.floorY + 5, -100),
		Vector3.new(30, 10, 12)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		room,
		"DigShaftRoom",
		CHAPTER_NAME,
		CFrame.new(sh.centerX, mt.floorY + 5, sh.centerZ),
		Vector3.new(18, 10, 18)
	)
	Chapter1Layout.AddCeilingLight(
		room,
		Vector3.new(mtMidX, mt.floorY + mt.height - 0.3, mtMidZ),
		Vector3.new(10, 0.3, 1.6),
		44
	)

	-- 40-stud vertical dirt dig shaft terminating flush above Sewer ceiling (Y = -1 down to Y = -39)
	local shaft = Instance.new("Model")
	shaft.Name = "DigShaft"
	shaft.Parent = group

	local wallTopY = sh.topY - 1.0 -- -1 (flush with Maintenance floor slab bottom)
	local wallBottomY = sh.bottomY + 1.0 -- -39 (flush with Sewer ceiling slab top)
	local shaftH = wallTopY - wallBottomY -- 38
	local shaftMidY = (wallTopY + wallBottomY) * 0.5 -- -20
	local wallColor = Color3.fromRGB(82, 66, 52)
	GrayboxPrimitives.MakePart({
		name = "ShaftWall_North",
		position = Vector3.new(sh.centerX, shaftMidY, sMinZ - 0.5),
		size = Vector3.new(sh.width + 2, shaftH, 1),
		color = wallColor,
		material = Enum.Material.Rock,
		parent = shaft,
	})
	GrayboxPrimitives.MakePart({
		name = "ShaftWall_South",
		position = Vector3.new(sh.centerX, shaftMidY, sMaxZ + 0.5),
		size = Vector3.new(sh.width + 2, shaftH, 1),
		color = wallColor,
		material = Enum.Material.Rock,
		parent = shaft,
	})
	GrayboxPrimitives.MakePart({
		name = "ShaftWall_West",
		position = Vector3.new(sMinX - 0.5, shaftMidY, sh.centerZ),
		size = Vector3.new(1, shaftH, sh.length),
		color = wallColor,
		material = Enum.Material.Rock,
		parent = shaft,
	})
	GrayboxPrimitives.MakePart({
		name = "ShaftWall_East",
		position = Vector3.new(sMaxX + 0.5, shaftMidY, sh.centerZ),
		size = Vector3.new(1, shaftH, sh.length),
		color = wallColor,
		material = Enum.Material.Rock,
		parent = shaft,
	})

	-- Shaft work lights spaced cleanly above the sewer ceiling (Y = -40)
	for _, ly in { -6, -16, -26, -36 } do
		local lamp = GrayboxPrimitives.MakePart({
			name = `ShaftLamp_{math.abs(ly)}`,
			position = Vector3.new(sh.centerX, ly, sMinZ + 0.25),
			size = Vector3.new(3.0, 0.5, 0.3),
			color = Color3.fromRGB(255, 224, 150),
			material = Enum.Material.Neon,
			canCollide = false,
			castShadow = false,
			parent = shaft,
		})
		local pt = Instance.new("PointLight")
		pt.Brightness = 0.9
		pt.Range = 22
		pt.Color = Color3.fromRGB(255, 222, 156)
		pt.Parent = lamp
	end

	-- 5 horizontal dirt strata (8 studs/layer, all strictly above Y = -40)
	local dirtTones = {
		Color3.fromRGB(118, 88, 58),
		Color3.fromRGB(102, 74, 48),
		Color3.fromRGB(88, 64, 42),
		Color3.fromRGB(76, 56, 38),
		Color3.fromRGB(64, 50, 36),
	}
	for i = 1, Chapter1Layout.DIG_SHAFT_LAYERS do
		local topY = if i == 1 then -0.2 else -((i - 1) * Chapter1Layout.DIG_LAYER_SPACING)
		local slab = GrayboxPrimitives.MakePart({
			name = `DigShaftLayer_{i}`,
			position = Vector3.new(sh.centerX, topY - 1.0, sh.centerZ),
			size = Vector3.new(sh.width, 2.0, sh.length),
			color = dirtTones[i] or dirtTones[1],
			material = Enum.Material.Ground,
			parent = shaft,
		})
		GrayboxPrimitives.TagInstance(slab, Tags.Names.DigShaftLayer, {
			[Tags.Attributes.Chapter] = CHAPTER_NAME,
			[Tags.Attributes.LayerIndex] = i,
		})

		-- Decorative rocks parented inside the layer so they fade together on dig
		for r = 1, 2 do
			GrayboxPrimitives.MakePart({
				name = `DirtRock_{i}_{r}`,
				position = Vector3.new(
					sh.centerX + (if r == 1 then -3.0 else 3.2),
					topY + 0.15,
					sh.centerZ + (if r == 1 then 2.4 else -2.8)
				),
				size = Vector3.new(1.8, 0.5, 1.5),
				color = Color3.fromRGB(92, 88, 82),
				material = Enum.Material.Rock,
				canCollide = false,
				parent = slab,
			})
		end
	end

	return group
end

return table.freeze(DigShaftAndMaintenanceBuilder)
