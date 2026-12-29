--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))
local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))

local CHAPTER_NAME = Chapter1Layout.ChapterName

local ControlRoomAndSecurityBuilder = {}

local function buildSoldierProp(parent: Instance, name: string, basePos: Vector3)
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	-- Soldiers face -X toward the garage shutter
	local uniform = Color3.fromRGB(54, 68, 48)
	local skin = Color3.fromRGB(224, 186, 152)
	local gear = Color3.fromRGB(32, 34, 38)
	local trim = Color3.fromRGB(186, 48, 44)
	local brass = Color3.fromRGB(218, 178, 72)

	-- Split legs and boots
	for _, zSide in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = if zSide < 0 then "LeftLeg" else "RightLeg",
			position = basePos + Vector3.new(0, 1.15, zSide * 0.45),
			size = Vector3.new(0.95, 1.7, 0.78),
			color = uniform,
			material = Enum.Material.Fabric,
			parent = model,
		})
		GrayboxPrimitives.MakePart({
			name = if zSide < 0 then "LeftBoot" else "RightBoot",
			position = basePos + Vector3.new(-0.08, 0.25, zSide * 0.45),
			size = Vector3.new(1.15, 0.5, 0.82),
			color = gear,
			material = Enum.Material.SmoothPlastic,
			parent = model,
		})
	end

	-- Torso, belt, and brass buckle
	GrayboxPrimitives.MakePart({
		name = "Torso",
		position = basePos + Vector3.new(0, 3.0, 0),
		size = Vector3.new(1.1, 2.0, 2.0),
		color = uniform,
		material = Enum.Material.Fabric,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "Belt",
		position = basePos + Vector3.new(0, 2.15, 0),
		size = Vector3.new(1.2, 0.28, 2.1),
		color = gear,
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "BeltBuckle",
		position = basePos + Vector3.new(-0.62, 2.15, 0),
		size = Vector3.new(0.08, 0.26, 0.34),
		color = brass,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = model,
	})

	-- Arms holding a stylized prop rifle toward -X
	GrayboxPrimitives.MakePart({
		name = "LeftArm",
		cframe = CFrame.new(basePos + Vector3.new(-0.35, 3.25, -1.25))
			* CFrame.Angles(0, math.rad(-18), 0),
		size = Vector3.new(1.3, 0.62, 0.62),
		color = uniform,
		material = Enum.Material.Fabric,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "RightArm",
		position = basePos + Vector3.new(-0.45, 3.15, 1.25),
		size = Vector3.new(1.5, 0.62, 0.62),
		color = uniform,
		material = Enum.Material.Fabric,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "PropRifleBody",
		cframe = CFrame.new(basePos + Vector3.new(-1.15, 3.2, 0.1))
			* CFrame.Angles(0, math.rad(12), 0),
		size = Vector3.new(2.2, 0.28, 0.22),
		color = gear,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "PropRifleStock",
		cframe = CFrame.new(basePos + Vector3.new(-0.55, 3.05, 0.85))
			* CFrame.Angles(0, math.rad(12), 0),
		size = Vector3.new(0.95, 0.34, 0.2),
		color = Color3.fromRGB(108, 70, 42),
		material = Enum.Material.Wood,
		canCollide = false,
		parent = model,
	})

	-- Head, visor glasses, helmet, brim, and crimson star emblem
	GrayboxPrimitives.MakePart({
		name = "Head",
		position = basePos + Vector3.new(0, 4.7, 0),
		size = Vector3.new(1.3, 1.3, 1.3),
		color = skin,
		material = Enum.Material.SmoothPlastic,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "VisorEyes",
		position = basePos + Vector3.new(-0.66, 4.82, 0),
		size = Vector3.new(0.12, 0.26, 1.08),
		color = gear,
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "Helmet",
		position = basePos + Vector3.new(0, 5.45, 0),
		size = Vector3.new(1.5, 0.55, 1.5),
		color = uniform,
		material = Enum.Material.Metal,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "HelmetVisor",
		position = basePos + Vector3.new(-0.88, 5.2, 0),
		size = Vector3.new(0.42, 0.12, 1.4),
		color = gear,
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "Band",
		position = basePos + Vector3.new(0, 5.2, 0),
		size = Vector3.new(1.54, 0.16, 1.54),
		color = trim,
		material = Enum.Material.Fabric,
		parent = model,
	})
	GrayboxPrimitives.MakePart({
		name = "HelmetEmblem",
		position = basePos + Vector3.new(-0.78, 5.48, 0),
		size = Vector3.new(0.08, 0.24, 0.24),
		color = trim,
		material = Enum.Material.Metal,
		canCollide = false,
		parent = model,
	})
end

local function addLaserPair(
	parent: Instance,
	pairId: string,
	groupId: string,
	order: number,
	startPos: Vector3,
	endPos: Vector3
)
	local startMount = GrayboxPrimitives.MakePart({
		name = `{pairId}_Start`,
		position = startPos,
		size = Vector3.new(1.0, 1.2, 1.0),
		color = Color3.fromRGB(48, 52, 58),
		material = Enum.Material.Metal,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(startMount, Tags.Names.LaserEmitter, {
		[Tags.Attributes.Order] = order,
		[Tags.Attributes.PairId] = pairId,
		[Tags.Attributes.GroupId] = groupId,
		[Tags.Attributes.Role] = "Start",
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})

	local endMount = GrayboxPrimitives.MakePart({
		name = `{pairId}_End`,
		position = endPos,
		size = Vector3.new(1.0, 1.2, 1.0),
		color = Color3.fromRGB(48, 52, 58),
		material = Enum.Material.Metal,
		parent = parent,
	})
	GrayboxPrimitives.TagInstance(endMount, Tags.Names.LaserEmitter, {
		[Tags.Attributes.Order] = order,
		[Tags.Attributes.PairId] = pairId,
		[Tags.Attributes.GroupId] = groupId,
		[Tags.Attributes.Role] = "End",
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
end

function ControlRoomAndSecurityBuilder.Build(
	parent: Instance,
	trackedShutterSlats: { BasePart }
): Folder
	local wing = Instance.new("Folder")
	wing.Name = "ControlAndSecurityWing"
	wing.Parent = parent

	-- 1. Floor 2 Control Room (X [+10..+46], Z [-137..-111], Y [22..40])
	local cr = Chapter1Layout.CONTROL_ROOM
	local crW = cr.maxX - cr.minX -- 36
	local crL = cr.maxZ - cr.minZ -- 26
	local crMidX = (cr.minX + cr.maxX) * 0.5 -- 28
	local crMidZ = (cr.minZ + cr.maxZ) * 0.5 -- -124
	local crRoom = GrayboxPrimitives.MakeRoom(
		wing,
		"ControlRoom",
		Vector3.new(crMidX, cr.floorY + cr.height * 0.5, crMidZ),
		Vector3.new(crW, cr.height, crL),
		Chapter1Layout.PRISON_BRICK_COLORS.ControlRoom,
		Color3.fromRGB(58, 64, 72),
		{
			plusZ = { fullOpen = true }, -- shared with Cellblock North wall & overlook windows
			wallMaterial = Chapter1Layout.PRISON_WALL_MATERIAL,
			wallMaterialVariant = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT,
		}
	)

	-- Glass overlook panes facing the 2-story cellblock
	for _, wx in { 17, 39 } do
		GrayboxPrimitives.MakePart({
			name = `OverlookGlass_{wx}`,
			position = Vector3.new(wx, cr.floorY + 7.0, cr.maxZ + 0.5),
			size = Vector3.new(10, 7.0, 0.25),
			color = Color3.fromRGB(165, 210, 230),
			material = Enum.Material.Glass,
			transparency = 0.65,
			canCollide = false,
			parent = crRoom,
		})
	end

	-- Upper approach laser across Control Room doorway (jumpable / timed)
	addLaserPair(
		crRoom,
		"Laserbeam1",
		"UpperControlApproach",
		1,
		Vector3.new(23.2, cr.floorY + 2.6, cr.maxZ - 1.5),
		Vector3.new(32.8, cr.floorY + 2.6, cr.maxZ - 1.5)
	)

	GrayboxPrimitives.MakeCheckpointPad(
		crRoom,
		"ControlRoom",
		CHAPTER_NAME,
		Vector3.new(crMidX, cr.floorY + 0.1, -120),
		Vector3.new(8, 0.2, 6)
	)

	-- Control desk + Laser Override Console
	GrayboxPrimitives.MakePart({
		name = "ControlDesk",
		position = Vector3.new(crMidX, cr.floorY + 1.8, -130),
		size = Vector3.new(18, 3.6, 4.0),
		color = Color3.fromRGB(48, 54, 62),
		material = Enum.Material.Metal,
		parent = crRoom,
	})
	local monitorSpecs = {
		{
			x = 21,
			title = "CAM-01 // CELLBLOCK",
			status = "PATROL ACTIVE",
			accent = Color3.fromRGB(56, 189, 248),
			bars = { 0.72, 0.45, 0.88 },
		},
		{
			x = 28,
			title = "LASER GRID // STATUS",
			status = "OVERRIDE READY",
			accent = Color3.fromRGB(248, 113, 113),
			bars = { 0.92, 0.92, 0.65 },
		},
		{
			x = 35,
			title = "CAM-03 // SEC WING",
			status = "ARMED",
			accent = Color3.fromRGB(251, 191, 36),
			bars = { 0.54, 0.78, 0.42 },
		},
	}
	for i, spec in monitorSpecs do
		local mx = spec.x
		GrayboxPrimitives.MakePart({
			name = `ControlMonitorBase_{i}`,
			position = Vector3.new(mx, cr.floorY + 3.68, -131.5),
			size = Vector3.new(2.2, 0.16, 1.2),
			color = Color3.fromRGB(36, 40, 46),
			material = Enum.Material.Metal,
			parent = crRoom,
		})
		GrayboxPrimitives.MakePart({
			name = `ControlMonitorStand_{i}`,
			position = Vector3.new(mx, cr.floorY + 4.18, -131.55),
			size = Vector3.new(0.6, 0.85, 0.35),
			color = Color3.fromRGB(44, 48, 56),
			material = Enum.Material.Metal,
			parent = crRoom,
		})
		GrayboxPrimitives.MakePart({
			name = `ControlMonitorBezel_{i}`,
			position = Vector3.new(mx, cr.floorY + 5.7, -131.55),
			size = Vector3.new(5.2, 3.4, 0.36),
			color = Color3.fromRGB(32, 36, 42),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = crRoom,
		})
		local screen = GrayboxPrimitives.MakePart({
			name = `ControlMonitor_{i}`,
			cframe = Chapter1Layout.FacePlusZ(Vector3.new(mx, cr.floorY + 5.7, -131.34)),
			size = Vector3.new(4.6, 2.8, 0.10),
			color = Color3.fromRGB(16, 28, 38),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			castShadow = false,
			parent = crRoom,
		})
		local mGui = Instance.new("SurfaceGui")
		mGui.Name = "MonitorGui"
		mGui.Face = Enum.NormalId.Front
		mGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		mGui.PixelsPerStud = 36
		mGui.LightInfluence = 0.15
		mGui.MaxDistance = 100
		mGui.Parent = screen

		local mBg = Instance.new("Frame")
		mBg.Size = UDim2.fromScale(1, 1)
		mBg.BackgroundColor3 = Color3.fromRGB(12, 22, 32)
		mBg.BorderSizePixel = 0
		mBg.Parent = mGui

		local mHeader = Instance.new("Frame")
		mHeader.Size = UDim2.fromScale(1, 0.22)
		mHeader.BackgroundColor3 = Color3.fromRGB(20, 36, 48)
		mHeader.BorderSizePixel = 0
		mHeader.Parent = mBg

		local mTitle = Instance.new("TextLabel")
		mTitle.Position = UDim2.fromScale(0.05, 0.1)
		mTitle.Size = UDim2.fromScale(0.9, 0.8)
		mTitle.BackgroundTransparency = 1
		mTitle.Text = spec.title
		mTitle.TextColor3 = spec.accent
		mTitle.Font = Enum.Font.Code
		mTitle.TextScaled = true
		mTitle.TextXAlignment = Enum.TextXAlignment.Left
		mTitle.Parent = mHeader

		local mPill = Instance.new("Frame")
		mPill.Position = UDim2.fromScale(0.06, 0.3)
		mPill.Size = UDim2.fromScale(0.48, 0.18)
		mPill.BackgroundColor3 = spec.accent
		mPill.BorderSizePixel = 0
		mPill.Parent = mBg
		local mPillLbl = Instance.new("TextLabel")
		mPillLbl.Size = UDim2.fromScale(1, 1)
		mPillLbl.BackgroundTransparency = 1
		mPillLbl.Text = spec.status
		mPillLbl.TextColor3 = Color3.fromRGB(12, 18, 24)
		mPillLbl.Font = Enum.Font.GothamBlack
		mPillLbl.TextScaled = true
		mPillLbl.Parent = mPill

		for bIdx, frac in spec.bars do
			local barTrack = Instance.new("Frame")
			barTrack.Position = UDim2.fromScale(0.06, 0.56 + (bIdx - 1) * 0.13)
			barTrack.Size = UDim2.fromScale(0.88, 0.08)
			barTrack.BackgroundColor3 = Color3.fromRGB(28, 44, 58)
			barTrack.BorderSizePixel = 0
			barTrack.Parent = mBg
			local barFill = Instance.new("Frame")
			barFill.Size = UDim2.fromScale(frac, 1)
			barFill.BackgroundColor3 = spec.accent
			barFill.BorderSizePixel = 0
			barFill.Parent = barTrack
		end

		for sIdx = 1, 4 do
			local scan = Instance.new("Frame")
			scan.Position = UDim2.fromScale(0, sIdx * 0.2)
			scan.Size = UDim2.new(1, 0, 0, 1)
			scan.BackgroundColor3 = Color3.fromRGB(140, 220, 255)
			scan.BackgroundTransparency = 0.85
			scan.BorderSizePixel = 0
			scan.Parent = mBg
		end

		-- Keyboard & status light strip on desk surface
		GrayboxPrimitives.MakePart({
			name = `ControlKeyboard_{i}`,
			position = Vector3.new(mx, cr.floorY + 3.66, -129.6),
			size = Vector3.new(2.2, 0.12, 0.85),
			color = Color3.fromRGB(40, 44, 50),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = crRoom,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "ControlDeskLedStrip",
		position = Vector3.new(crMidX, cr.floorY + 3.64, -128.15),
		size = Vector3.new(16.5, 0.1, 0.14),
		color = Color3.fromRGB(58, 198, 225),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = crRoom,
	})

	local overrideConsole = GrayboxPrimitives.MakePart({
		name = "LaserOverrideConsole",
		position = Vector3.new(crMidX, cr.floorY + 4.1, -128.4),
		size = Vector3.new(3.2, 1.4, 2.0),
		color = Color3.fromRGB(58, 62, 68),
		material = Enum.Material.Metal,
		parent = crRoom,
	})
	GrayboxPrimitives.MakePart({
		name = "SwitchIndicator",
		position = Vector3.new(crMidX, cr.floorY + 4.95, -128.4),
		size = Vector3.new(1.8, 0.4, 1.2),
		color = Color3.fromRGB(239, 68, 68),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = overrideConsole,
	})
	GrayboxPrimitives.TagInstance(overrideConsole, Tags.Names.SecuritySwitch, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.SwitchKind] = "ControlRoomLaserOverride",
	})

	GrayboxPrimitives.MakeSign(
		crRoom,
		"DISABLE NE SECURITY LASERS",
		Chapter1Layout.FacePlusZ(Vector3.new(crMidX, cr.floorY + 11.2, -135.8)),
		Vector3.new(14, 2.0, 0.3),
		Color3.fromRGB(28, 36, 48),
		Color3.fromRGB(130, 235, 255)
	)
	GrayboxPrimitives.MakeNarrativeZone(
		crRoom,
		"ControlRoomReached",
		CHAPTER_NAME,
		CFrame.new(crMidX, cr.floorY + 5, -120),
		Vector3.new(24, 10, 14)
	)
	Chapter1Layout.AddCeilingLight(
		crRoom,
		Vector3.new(crMidX, cr.floorY + cr.height - 0.3, crMidZ),
		Vector3.new(10, 0.3, 1.6),
		42
	)

	-- 2. Floor 1 NE Laser Threshold (X [+71..+95], Z [-70..-50], Y [0..16])
	local lt = Chapter1Layout.LASER_THRESHOLD
	local ltMidX = (lt.minX + lt.maxX) * 0.5 -- 83
	local ltMidZ = (lt.minZ + lt.maxZ) * 0.5 -- -60
	local ltRoom = GrayboxPrimitives.MakeRoom(
		wing,
		"LaserThreshold",
		Vector3.new(ltMidX, lt.floorY + lt.height * 0.5, ltMidZ),
		Vector3.new(lt.maxX - lt.minX, lt.height, lt.maxZ - lt.minZ),
		Chapter1Layout.PRISON_BRICK_COLORS.LaserThreshold,
		Color3.fromRGB(54, 58, 66),
		{
			minusX = { fullOpen = true },
			plusX = { fullOpen = true },
			wallMaterial = Chapter1Layout.PRISON_WALL_MATERIAL,
			wallMaterialVariant = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT,
		}
	)

	-- Stacked laser barrier: Laser2..Laser10 (3 X stations x 3 heights)
	local order = 2
	for _, lx in { 76, 82, 88 } do
		for _, ly in { 2.0, 4.5, 7.0 } do
			addLaserPair(
				ltRoom,
				`Laser{order}`,
				"SecurityThreshold",
				order,
				Vector3.new(lx, lt.floorY + ly, lt.minZ + 0.6),
				Vector3.new(lx, lt.floorY + ly, lt.maxZ - 0.6)
			)
			order += 1
		end
	end

	local barrierSign = GrayboxPrimitives.MakeSign(
		ltRoom,
		"SECURITY BARRIER — F2 OVERRIDE",
		Chapter1Layout.FaceMinusX(Vector3.new(lt.maxX - 0.15, lt.floorY + 13.2, ltMidZ)),
		Vector3.new(11, 1.8, 0.3),
		Color3.fromRGB(54, 22, 22),
		Color3.fromRGB(255, 118, 108)
	)
	barrierSign.Name = "SecurityBarrierSign"
	Chapter1Layout.AddCeilingLight(
		ltRoom,
		Vector3.new(ltMidX, lt.floorY + lt.height - 0.3, ltMidZ),
		Vector3.new(8, 0.3, 1.4),
		34
	)

	-- 3. Floor 1 Security Office (X [+96..+136], Z [-92..-40], Y [0..16])
	local so = Chapter1Layout.SECURITY_OFFICE
	local soW = so.maxX - so.minX -- 40
	local soL = so.maxZ - so.minZ -- 52
	local soMidX = (so.minX + so.maxX) * 0.5 -- 116
	local soMidZ = (so.minZ + so.maxZ) * 0.5 -- -66
	local soRoom = GrayboxPrimitives.MakeRoom(
		wing,
		"SecurityOffice",
		Vector3.new(soMidX, so.floorY + so.height * 0.5, soMidZ),
		Vector3.new(soW, so.height, soL),
		Chapter1Layout.PRISON_BRICK_COLORS.SecurityOffice,
		Color3.fromRGB(64, 68, 76),
		{
			minusX = { width = 12, height = 12, offset = 6 }, -- Z = -60
			plusX = { width = 16, height = 12, offset = 0 }, -- Z = -66
			minusZ = { width = 12, height = 12, offset = 0 }, -- X = +116
			wallMaterial = Chapter1Layout.PRISON_WALL_MATERIAL,
			wallMaterialVariant = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT,
		}
	)

	-- Safe western alcove checkpoint (outside SecurityGuard bounds X >= 110)
	GrayboxPrimitives.MakeCheckpointPad(
		soRoom,
		"SecurityOffice",
		CHAPTER_NAME,
		Vector3.new(104, so.floorY + 0.1, -60),
		Vector3.new(8, 0.2, 6)
	)

	-- Central desk pillar tagged GuardObstacle
	local centralDesk = GrayboxPrimitives.MakePart({
		name = "SecurityCentralDesk",
		position = Vector3.new(122, so.floorY + 2.2, -66),
		size = Vector3.new(6, 4.4, 14),
		color = Color3.fromRGB(68, 74, 82),
		material = Enum.Material.Metal,
		parent = soRoom,
	})
	GrayboxPrimitives.TagInstance(centralDesk, Tags.Names.GuardObstacle, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	-- Non-colliding desk dressing: wood counter overhang, CCTV monitors, keyboards, papers, mug, lamp
	GrayboxPrimitives.MakePart({
		name = "SecurityDeskTop",
		position = Vector3.new(122, so.floorY + 4.5, -66),
		size = Vector3.new(6.8, 0.28, 14.8),
		color = Color3.fromRGB(96, 74, 54),
		material = Enum.Material.WoodPlanks,
		canCollide = false,
		parent = soRoom,
	})
	for i, mz in { -63, -69 } do
		local monCF = CFrame.new(122.4, so.floorY + 5.75, mz)
			* CFrame.Angles(0, math.rad(if i == 1 then 75 else 105), 0)
		GrayboxPrimitives.MakePart({
			name = `SecDeskMonitorStand_{i}`,
			position = Vector3.new(122.5, so.floorY + 4.95, mz),
			size = Vector3.new(0.45, 0.7, 0.45),
			color = Color3.fromRGB(36, 40, 46),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = soRoom,
		})
		GrayboxPrimitives.MakePart({
			name = `SecDeskMonitorBezel_{i}`,
			cframe = monCF,
			size = Vector3.new(3.2, 2.0, 0.24),
			color = Color3.fromRGB(28, 32, 38),
			material = Enum.Material.Metal,
			canCollide = false,
			parent = soRoom,
		})
		local monScreen = GrayboxPrimitives.MakePart({
			name = `SecDeskMonitorScreen_{i}`,
			cframe = monCF * CFrame.new(0, 0, -0.14),
			size = Vector3.new(2.85, 1.65, 0.06),
			color = Color3.fromRGB(16, 30, 38),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			castShadow = false,
			parent = soRoom,
		})
		local sGui = Instance.new("SurfaceGui")
		sGui.Name = "CctvGui"
		sGui.Face = Enum.NormalId.Front
		sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		sGui.PixelsPerStud = 36
		sGui.LightInfluence = 0.2
		sGui.MaxDistance = 100
		sGui.Parent = monScreen
		local sFrame = Instance.new("Frame")
		sFrame.Size = UDim2.fromScale(1, 1)
		sFrame.BackgroundColor3 = Color3.fromRGB(14, 26, 32)
		sFrame.BorderSizePixel = 0
		sFrame.Parent = sGui
		local sText = Instance.new("TextLabel")
		sText.Size = UDim2.fromScale(0.9, 0.4)
		sText.Position = UDim2.fromScale(0.05, 0.1)
		sText.BackgroundTransparency = 1
		sText.Text = if i == 1 then "CCTV-A // GARAGE" else "CCTV-B // HALL"
		sText.TextColor3 = Color3.fromRGB(98, 224, 178)
		sText.Font = Enum.Font.Code
		sText.TextScaled = true
		sText.TextXAlignment = Enum.TextXAlignment.Left
		sText.Parent = sFrame
		local sRec = Instance.new("TextLabel")
		sRec.Size = UDim2.fromScale(0.4, 0.26)
		sRec.Position = UDim2.fromScale(0.05, 0.62)
		sRec.BackgroundTransparency = 1
		sRec.Text = "● REC"
		sRec.TextColor3 = Color3.fromRGB(248, 92, 92)
		sRec.Font = Enum.Font.GothamBlack
		sRec.TextScaled = true
		sRec.TextXAlignment = Enum.TextXAlignment.Left
		sRec.Parent = sFrame

		GrayboxPrimitives.MakePart({
			name = `SecDeskKeyboard_{i}`,
			position = Vector3.new(120.7, so.floorY + 4.7, mz),
			size = Vector3.new(0.8, 0.12, 1.9),
			color = Color3.fromRGB(40, 44, 50),
			material = Enum.Material.SmoothPlastic,
			canCollide = false,
			parent = soRoom,
		})
	end
	-- Manila clipboard / papers, coffee mug, and small desk lamp
	GrayboxPrimitives.MakePart({
		name = "SecDeskClipboard",
		cframe = CFrame.new(120.4, so.floorY + 4.68, -60.6) * CFrame.Angles(0, math.rad(14), 0),
		size = Vector3.new(1.1, 0.08, 1.5),
		color = Color3.fromRGB(218, 194, 138),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = soRoom,
	})
	GrayboxPrimitives.MakePart({
		name = "SecDeskPaper",
		cframe = CFrame.new(121.2, so.floorY + 4.67, -65.8) * CFrame.Angles(0, math.rad(-11), 0),
		size = Vector3.new(1.0, 0.05, 1.3),
		color = Color3.fromRGB(238, 234, 224),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = soRoom,
	})
	GrayboxPrimitives.MakePart({
		name = "SecDeskMug",
		cframe = CFrame.new(120.6, so.floorY + 4.92, -71.5) * CFrame.Angles(0, 0, math.rad(90)),
		size = Vector3.new(0.56, 0.42, 0.42),
		shape = Enum.PartType.Cylinder,
		color = Color3.fromRGB(192, 62, 56),
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		parent = soRoom,
	})
	GrayboxPrimitives.MakePart({
		name = "SecDeskLampBase",
		position = Vector3.new(123.6, so.floorY + 4.74, -60.4),
		size = Vector3.new(0.75, 0.2, 0.75),
		color = Color3.fromRGB(36, 40, 44),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = soRoom,
	})
	GrayboxPrimitives.MakePart({
		name = "SecDeskLampStem",
		position = Vector3.new(123.6, so.floorY + 5.34, -60.4),
		size = Vector3.new(0.14, 1.1, 0.14),
		color = Color3.fromRGB(48, 52, 58),
		material = Enum.Material.Metal,
		canCollide = false,
		parent = soRoom,
	})
	local secLamp = GrayboxPrimitives.MakePart({
		name = "SecDeskLampShade",
		position = Vector3.new(123.2, so.floorY + 5.88, -60.4),
		size = Vector3.new(0.85, 0.38, 0.65),
		color = Color3.fromRGB(255, 224, 150),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = soRoom,
	})
	local secLampLight = Instance.new("PointLight")
	secLampLight.Color = Color3.fromRGB(255, 218, 148)
	secLampLight.Brightness = 0.55
	secLampLight.Range = 12
	secLampLight.Parent = secLamp

	-- SecurityGuard patrolling loop around central desk (keeps X = 104 safe!)
	Chapter1Layout.MakeGuardZone(
		soRoom,
		"SecurityGuard",
		Vector3.new(122, so.floorY + 8, -66),
		Vector3.new(24, 16, 48),
		"Loop",
		{
			Vector3.new(113, so.floorY + 3, -52),
			Vector3.new(131, so.floorY + 3, -52),
			Vector3.new(131, so.floorY + 3, -80),
			Vector3.new(113, so.floorY + 3, -80),
		}
	)

	GrayboxPrimitives.MakeSign(
		soRoom,
		"GARAGE EXIT ->",
		Chapter1Layout.FaceMinusX(Vector3.new(so.maxX - 0.5, so.floorY + 13.0, -66)),
		Vector3.new(9, 1.8, 0.3),
		Color3.fromRGB(58, 42, 22),
		Color3.fromRGB(255, 212, 92)
	)
	GrayboxPrimitives.MakeSign(
		soRoom,
		"MAINTENANCE & DIG ROOM ^",
		Chapter1Layout.FacePlusZ(Vector3.new(soMidX, so.floorY + 13.0, so.minZ + 0.5)),
		Vector3.new(12, 1.8, 0.3),
		Color3.fromRGB(28, 48, 36),
		Color3.fromRGB(135, 245, 175)
	)
	Chapter1Layout.AddCeilingLight(
		soRoom,
		Vector3.new(soMidX, so.floorY + so.height - 0.3, -54),
		Vector3.new(8, 0.3, 1.6),
		42
	)
	Chapter1Layout.AddCeilingLight(
		soRoom,
		Vector3.new(soMidX, so.floorY + so.height - 0.3, -78),
		Vector3.new(8, 0.3, 1.6),
		42
	)

	-- 4. Floor 1 Roll-Up Garage & Military Yard (X [+137..+185], Z [-86..-46], Y [0..18])
	local gr = Chapter1Layout.GARAGE
	local grMidX = (gr.minX + gr.maxX) * 0.5 -- 161
	local grMidZ = (gr.minZ + gr.maxZ) * 0.5 -- -66
	local garageRoom = GrayboxPrimitives.MakeRoom(
		wing,
		"RollUpGarage",
		Vector3.new(grMidX, gr.floorY + gr.height * 0.5, grMidZ),
		Vector3.new(gr.maxX - gr.minX, gr.height, gr.maxZ - gr.minZ),
		Chapter1Layout.PRISON_BRICK_COLORS.RollUpGarage,
		Color3.fromRGB(62, 60, 56),
		{
			minusX = { fullOpen = true },
			wallMaterial = Chapter1Layout.PRISON_WALL_MATERIAL,
			wallMaterialVariant = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT,
		}
	)

	-- Flush shutter frame & slats inside SecurityOffice.Wall_PlusX doorway (X = 136.5, Z in [-74, -58], Y in [0, 12])
	GrayboxPrimitives.MakePart({
		name = "GarageUpperBulkhead",
		position = Vector3.new(136.5, gr.floorY + 17.0, grMidZ),
		size = Vector3.new(1.0, 2.5, 42),
		color = Chapter1Layout.PRISON_BRICK_COLORS.GarageHeader,
		material = Chapter1Layout.PRISON_WALL_MATERIAL,
		materialVariant = Chapter1Layout.PRISON_WALL_MATERIAL_VARIANT,
		parent = garageRoom,
	})
	for _, jz in { -74.0, -58.0 } do
		GrayboxPrimitives.MakePart({
			name = `GarageShutterTrack_{jz}`,
			position = Vector3.new(136.5, gr.floorY + 6.0, jz),
			size = Vector3.new(1.2, 12.0, 0.5),
			color = Color3.fromRGB(48, 52, 58),
			material = Enum.Material.Metal,
			parent = garageRoom,
		})
	end
	GrayboxPrimitives.MakePart({
		name = "GarageShutterHousing",
		position = Vector3.new(136.5, gr.floorY + 12.3, grMidZ),
		size = Vector3.new(1.3, 0.9, 16.8),
		color = Color3.fromRGB(42, 46, 52),
		material = Enum.Material.Metal,
		parent = garageRoom,
	})

	-- 5 horizontal shutter slats (Roll1..Roll5) sealed flush down to FLOOR1_Y = 0 and into both jamb tracks
	for i = 1, 5 do
		local y = gr.floorY + 1.2 + (i - 1) * 2.4
		local cf = CFrame.new(136.5, y, grMidZ)
		local slat = GrayboxPrimitives.MakePart({
			name = `Roll{i}`,
			cframe = cf,
			size = Vector3.new(0.7, 2.4, 16.2),
			color = if i % 2 == 0 then Color3.fromRGB(96, 100, 104) else Color3.fromRGB(82, 86, 90),
			material = Enum.Material.Metal,
			parent = garageRoom,
		})
		slat:SetAttribute("ClosedCFrame", cf)
		slat:SetAttribute("GarageShutterSlat", true)
		slat:SetAttribute("SlatIndex", i)
		table.insert(trackedShutterSlats, slat)
	end

	-- Garage door switch on Security Office side next to South jamb
	local garageSwitch = GrayboxPrimitives.MakePart({
		name = "GarageDoorSwitch",
		position = Vector3.new(135.4, gr.floorY + 4.2, -56.5),
		size = Vector3.new(1.0, 1.8, 1.2),
		color = Color3.fromRGB(58, 62, 68),
		material = Enum.Material.Metal,
		parent = garageRoom,
	})
	GrayboxPrimitives.MakePart({
		name = "SwitchIndicator",
		position = Vector3.new(134.85, gr.floorY + 4.5, -56.5),
		size = Vector3.new(0.2, 0.7, 0.7),
		color = Color3.fromRGB(239, 68, 68),
		material = Enum.Material.Neon,
		canCollide = false,
		castShadow = false,
		parent = garageSwitch,
	})
	GrayboxPrimitives.TagInstance(garageSwitch, Tags.Names.SecuritySwitch, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
		[Tags.Attributes.SwitchKind] = "GarageDoorSwitch",
	})

	-- Sandbag barricade & 5 stylized Big Kim garrison soldiers
	GrayboxPrimitives.MakePart({
		name = "SoldierBarricade",
		position = Vector3.new(160, gr.floorY + 1.5, grMidZ),
		size = Vector3.new(3.0, 3.0, 26),
		color = Color3.fromRGB(132, 118, 86),
		material = Enum.Material.Sand,
		parent = garageRoom,
	})
	for i, sz in { -78, -72, -66, -60, -54 } do
		buildSoldierProp(
			garageRoom,
			`NorthKoreanSoldier_{i}`,
			Vector3.new(166 + (i % 2) * 3, gr.floorY, sz)
		)
	end

	GrayboxPrimitives.MakeSign(
		garageRoom,
		"BIG KIM GARRISON — NO EXIT!",
		Chapter1Layout.FaceMinusX(Vector3.new(183.5, gr.floorY + 12.5, grMidZ)),
		Vector3.new(18, 2.4, 0.3),
		Color3.fromRGB(115, 24, 24),
		Color3.fromRGB(255, 232, 180)
	)

	-- GarageTrapZone triggers fail-forward CaughtBySoldiers respawn back to SecurityOffice
	local trapZone = GrayboxPrimitives.MakePart({
		name = "GarageTrapZone",
		position = Vector3.new(164, gr.floorY + 6, grMidZ),
		size = Vector3.new(38, 12, 36),
		color = Color3.fromRGB(240, 60, 60),
		transparency = 1,
		canCollide = false,
		castShadow = false,
		parent = garageRoom,
	})
	GrayboxPrimitives.TagInstance(trapZone, Tags.Names.GarageTrapZone, {
		[Tags.Attributes.Chapter] = CHAPTER_NAME,
	})
	GrayboxPrimitives.MakeNarrativeZone(
		garageRoom,
		"GarageTrapGag",
		CHAPTER_NAME,
		CFrame.new(146, gr.floorY + 5, grMidZ),
		Vector3.new(8, 10, 16)
	)
	Chapter1Layout.AddCeilingLight(
		garageRoom,
		Vector3.new(grMidX, gr.floorY + gr.height - 0.3, grMidZ),
		Vector3.new(12, 0.3, 1.8),
		50
	)

	return wing
end

return table.freeze(ControlRoomAndSecurityBuilder)
