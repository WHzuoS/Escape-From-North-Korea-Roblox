--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local PrisonCellDoorState = require(Shared:WaitForChild("PrisonCellDoorState"))
local Tags = require(Shared:WaitForChild("Tags"))

export type BuildOptions = {
	parent: Instance,
	name: string?,
	cframe: CFrame,
	doorId: string?,
	cellNumber: string?,
	locked: boolean?,
	slideDirection: number?,
	slideDistance: number?,
	openDuration: number?,
	closeDuration: number?,
	debounceSeconds: number?,
	requiredFlag: string?,
	requiredKeyAttribute: string?,
	autoCloseDelay: number?,
	obstructionCheckEnabled: boolean?,
	promptDistance: number?,
	promptHoldDuration: number?,
	gateId: string?,
	nextObjectiveId: string?,
	lockedHint: string?,
	chapter: string?,
	soundLockId: string?,
	soundUnlockId: string?,
	soundSlideId: string?,
	soundCloseSlamId: string?,
	soundLockedRattleId: string?,
	soundVolume: number?,
	detailLevel: PrisonCellDoorState.DetailLevel?,
}

-- Oppressive, weathered, desaturated North Korean detention facility palette
local PALETTE = {
	PAINTED_STEEL = Color3.fromRGB(48, 54, 52),
	PAINTED_STEEL_ALT = Color3.fromRGB(40, 46, 44),
	DARK_STEEL = Color3.fromRGB(30, 34, 36),
	CHIPPED_STEEL = Color3.fromRGB(76, 80, 82),
	RUST_DARK = Color3.fromRGB(46, 44, 42),
	RUST_MUTED = Color3.fromRGB(54, 48, 44),
	GRIME_STEEL = Color3.fromRGB(32, 31, 29),
	IRON_ROLLER = Color3.fromRGB(26, 28, 30),
	CONCRETE_MAIN = Color3.fromRGB(100, 98, 92),
	CONCRETE_STAINED = Color3.fromRGB(74, 72, 66),
	CONCRETE_DARK = Color3.fromRGB(56, 54, 50),
	PLAQUE_BG = Color3.fromRGB(28, 32, 34),
	PLAQUE_BORDER = Color3.fromRGB(68, 66, 62),
	PLAQUE_TEXT = Color3.fromRGB(204, 198, 182),
	BUMPER_RUBBER = Color3.fromRGB(22, 22, 24),
	GREASE = Color3.fromRGB(22, 22, 20),
	KEYHOLE_VOID = Color3.fromRGB(12, 12, 14),
}

local Attr = PrisonCellDoorState.Attributes
local Defaults = PrisonCellDoorState.Defaults

-- Clear doorway opening is 5.0 wide (X: -2.50..+2.50) x 9.0 tall (Y: 0.0..9.0).
-- Wall thickness is 1.0 (Z: -0.50..+0.50); -Z is corridor exterior, +Z is cell interior.
local LEAF_CENTER_Z = -0.84
local LEAF_WIDTH = 5.24
local LEAF_BOTTOM_Y = 0.06
local LEAF_TOP_Y = 9.00
local LEAF_HEIGHT = LEAF_TOP_Y - LEAF_BOTTOM_Y -- 8.94
local LEAF_CENTER_Y = (LEAF_BOTTOM_Y + LEAF_TOP_Y) / 2 -- 4.53
local STILE_WIDTH = 0.36
local STILE_CENTER_X = LEAF_WIDTH / 2 - STILE_WIDTH / 2 -- 2.44
local FRAME_DEPTH = 0.28
local INNER_OPENING_WIDTH = LEAF_WIDTH - 2 * STILE_WIDTH -- 4.52

-- Overhead rail & roller exact seating math:
-- MainRailBeam center Y = 9.52, height = 0.34 -> top running surface = 9.69.
-- Roller wheel diameter = 0.34 (radius = 0.17) -> wheel center Y = 9.69 + 0.17 = 9.86.
local RAIL_CENTER_Y = 9.52
local RAIL_HEIGHT = 0.34
local RAIL_TOP_Y = RAIL_CENTER_Y + RAIL_HEIGHT / 2 -- 9.69
local ROLLER_DIAMETER = 0.34
local ROLLER_CENTER_Y = RAIL_TOP_Y + ROLLER_DIAMETER / 2 -- 9.86

local BAR_DIAMETER = 0.17
local KICKPLATE_TOP_Y = 1.48
local LOWER_BEAM_Y = 3.10
local LOWER_BEAM_H = 0.28
local MID_BEAM_Y = 4.25
local MID_BEAM_H = 0.34
local UPPER_BEAM_Y = 7.15
local UPPER_BEAM_H = 0.30
local TOP_RAIL_HEIGHT = 0.36
local TOP_RAIL_BOTTOM_Y = LEAF_TOP_Y - TOP_RAIL_HEIGHT -- 8.64
local BOTTOM_RAIL_HEIGHT = 0.36

local PrisonCellDoorBuilder = {}

local function makeLocalPart(
	baseCF: CFrame,
	parent: Instance,
	name: string,
	size: Vector3,
	localCF: CFrame,
	color: Color3,
	material: Enum.Material,
	props: {
		canCollide: boolean?,
		canTouch: boolean?,
		canQuery: boolean?,
		transparency: number?,
		castShadow: boolean?,
		shape: Enum.PartType?,
		className: ("Part" | "WedgePart")?,
	}?
): BasePart
	local className = if props ~= nil and props.className ~= nil then props.className else "Part"
	local part: BasePart
	if className == "WedgePart" then
		part = Instance.new("WedgePart")
	else
		local p = Instance.new("Part")
		if props ~= nil and props.shape ~= nil then
			p.Shape = props.shape
		end
		part = p
	end

	part.Name = name
	part.Size = size
	part.CFrame = baseCF * localCF
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = if props ~= nil and props.canCollide ~= nil then props.canCollide else false
	part.CanTouch = if props ~= nil and props.canTouch ~= nil then props.canTouch else false
	part.CanQuery = if props ~= nil and props.canQuery ~= nil then props.canQuery else false
	part.Transparency = if props ~= nil and props.transparency ~= nil then props.transparency else 0
	part.CastShadow = if props ~= nil and props.castShadow ~= nil then props.castShadow else true
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function makeVerticalCylinder(
	baseCF: CFrame,
	parent: Instance,
	name: string,
	pos: Vector3,
	length: number,
	diameter: number,
	color: Color3,
	material: Enum.Material,
	castShadow: boolean?
): BasePart
	-- Roblox Cylinder extends along local X; rotate Z by 90 deg so it stands vertically along Y.
	return makeLocalPart(
		baseCF,
		parent,
		name,
		Vector3.new(length, diameter, diameter),
		CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material,
		{
			shape = Enum.PartType.Cylinder,
			castShadow = if castShadow ~= nil then castShadow else true,
		}
	)
end

local function makeBolt(
	baseCF: CFrame,
	parent: Instance,
	name: string,
	pos: Vector3,
	radius: number?,
	depth: number?,
	axis: ("X" | "Y" | "Z")?,
	color: Color3?
)
	local dia = (radius or 0.04) * 2
	local d = depth or 0.04
	local rot: CFrame
	if axis == "X" then
		rot = CFrame.new()
	elseif axis == "Y" then
		rot = CFrame.Angles(0, 0, math.rad(90))
	else
		rot = CFrame.Angles(0, math.rad(90), 0)
	end
	makeLocalPart(
		baseCF,
		parent,
		name,
		Vector3.new(d, dia, dia),
		CFrame.new(pos) * rot,
		color or PALETTE.DARK_STEEL,
		Enum.Material.Metal,
		{
			shape = Enum.PartType.Cylinder,
			castShadow = false,
		}
	)
end

local function buildBoltCluster(
	baseCF: CFrame,
	parent: Instance,
	prefix: string,
	centerX: number,
	centerY: number,
	zPos: number,
	halfSpanX: number,
	halfSpanY: number,
	radius: number?,
	color: Color3?
)
	for _, sx in { -1, 1 } do
		for _, sy in { -1, 1 } do
			makeBolt(
				baseCF,
				parent,
				`{prefix}_{sx}_{sy}`,
				Vector3.new(centerX + sx * halfSpanX, centerY + sy * halfSpanY, zPos),
				radius or 0.032,
				0.035,
				"Z",
				color or PALETTE.DARK_STEEL
			)
		end
	end
end

local function buildCellPlaque(
	baseCF: CFrame,
	parent: Instance,
	name: string,
	localCF: CFrame,
	size: Vector3,
	cellNumber: string,
	isFull: boolean
)
	-- Outer chipped border plate
	if isFull then
		makeLocalPart(
			baseCF,
			parent,
			`{name}_Back`,
			Vector3.new(size.X + 0.05, size.Y + 0.05, size.Z * 0.7),
			localCF * CFrame.new(0, 0, 0.01),
			PALETTE.PLAQUE_BORDER,
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end

	local plaque = makeLocalPart(
		baseCF,
		parent,
		name,
		size,
		localCF,
		PALETTE.PLAQUE_BG,
		Enum.Material.Metal,
		{ castShadow = false }
	)

	local gui = Instance.new("SurfaceGui")
	gui.Name = "CellNumberGui"
	-- NormalId.Front faces local -Z (corridor side for exterior plaque, rotated 180 for interior)
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 100
	gui.LightInfluence = 0.35
	gui.AlwaysOnTop = false
	gui.MaxDistance = 90
	gui.Parent = plaque

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundTransparency = 1
	bg.Parent = gui

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Text = cellNumber
	label.TextColor3 = PALETTE.PLAQUE_TEXT
	label.TextScaled = true
	label.Font = Enum.Font.Code
	label.Parent = bg

	local padding = Instance.new("UIPadding")
	padding.PaddingTop = UDim.new(0.10, 0)
	padding.PaddingBottom = UDim.new(0.10, 0)
	padding.PaddingLeft = UDim.new(0.08, 0)
	padding.PaddingRight = UDim.new(0.08, 0)
	padding.Parent = label

	-- Tiny oxidized corner rivets around the plaque (on local -Z front face)
	if isFull then
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				local rivetOffset = CFrame.new(
					sx * (size.X / 2 - 0.045),
					sy * (size.Y / 2 - 0.045),
					-size.Z / 2 - 0.008
				) * CFrame.Angles(0, math.rad(90), 0)
				makeLocalPart(
					baseCF,
					parent,
					`{name}_Rivet_{sx}_{sy}`,
					Vector3.new(0.02, 0.036, 0.036),
					localCF * rivetOffset,
					PALETTE.RUST_DARK,
					Enum.Material.Metal,
					{ shape = Enum.PartType.Cylinder, castShadow = false }
				)
			end
		end
	end
end

local function buildConcreteFrame(
	baseCF: CFrame,
	stationary: Folder,
	slideDir: number,
	cellNumber: string,
	isFull: boolean
)
	local frameFolder = Instance.new("Folder")
	frameFolder.Name = "ConcreteFrame"
	frameFolder.Parent = stationary

	-- Primary collidable structural concrete surround (3 parts total)
	makeLocalPart(
		baseCF,
		frameFolder,
		"LeftJamb",
		Vector3.new(1.20, 9.00, 1.24),
		CFrame.new(-3.10, 4.50, 0),
		PALETTE.CONCRETE_MAIN,
		Enum.Material.Concrete,
		{ canCollide = true, canTouch = true, canQuery = true }
	)
	makeLocalPart(
		baseCF,
		frameFolder,
		"RightJamb",
		Vector3.new(1.20, 9.00, 1.24),
		CFrame.new(3.10, 4.50, 0),
		PALETTE.CONCRETE_MAIN,
		Enum.Material.Concrete,
		{ canCollide = true, canTouch = true, canQuery = true }
	)
	makeLocalPart(
		baseCF,
		frameFolder,
		"TopHeader",
		Vector3.new(7.40, 0.90, 1.28),
		CFrame.new(0, 9.45, 0),
		PALETTE.CONCRETE_MAIN,
		Enum.Material.Concrete,
		{ canCollide = true, canTouch = true, canQuery = true }
	)

	if isFull then
		-- Aged & floor-grime stained concrete lower skirts (offset proud to prevent z-fighting)
		for _, side in { -1, 1 } do
			local jx = side * 3.10
			makeLocalPart(
				baseCF,
				frameFolder,
				`GrimeSkirt_{side}`,
				Vector3.new(1.23, 1.38, 1.27),
				CFrame.new(jx, 0.69, 0),
				PALETTE.CONCRETE_STAINED,
				Enum.Material.Concrete,
				{ castShadow = false }
			)
			-- Lower damp/chipped concrete base reveal
			makeLocalPart(
				baseCF,
				frameFolder,
				`BaseReveal_{side}`,
				Vector3.new(1.25, 0.24, 1.29),
				CFrame.new(jx, 0.12, 0),
				PALETTE.CONCRETE_DARK,
				Enum.Material.Basalt,
				{ castShadow = false }
			)
			-- Beveled concrete outer edge chamfer strips (exterior corridor side)
			makeLocalPart(
				baseCF,
				frameFolder,
				`BevelOuter_{side}`,
				Vector3.new(0.10, 9.00, 0.10),
				CFrame.new(side * 3.66, 4.50, -0.60) * CFrame.Angles(0, math.rad(45), 0),
				PALETTE.CONCRETE_DARK,
				Enum.Material.Concrete,
				{ castShadow = false }
			)
			-- Subtle weathered water/stain patch mid-height on concrete jamb
			makeLocalPart(
				baseCF,
				frameFolder,
				`ConcreteStain_{side}`,
				Vector3.new(0.42, 1.65, 0.02),
				CFrame.new(jx + side * 0.12, 3.8 + (side > 0 and 0.9 or -0.5), -0.63),
				PALETTE.CONCRETE_STAINED,
				Enum.Material.Concrete,
				{ castShadow = false }
			)

			-- Dark bolted steel reveal channel liner framing the inner doorway opening
			makeLocalPart(
				baseCF,
				frameFolder,
				`FrameLiner_{side}`,
				Vector3.new(0.10, 8.96, 1.28),
				CFrame.new(side * 2.46, 4.52, 0),
				PALETTE.DARK_STEEL,
				Enum.Material.Metal,
				{ castShadow = false }
			)
			-- Inner steel corner wear strip (scraped bare metal near hand height)
			makeLocalPart(
				baseCF,
				frameFolder,
				`FrameLinerWear_{side}`,
				Vector3.new(0.03, 1.35, 0.12),
				CFrame.new(side * 2.40, 4.25, -0.54),
				PALETTE.CHIPPED_STEEL,
				Enum.Material.Metal,
				{ castShadow = false }
			)
			-- Anchor bolts along interior steel reveal flange
			for _, by in { 1.4, 3.6, 5.8, 8.0 } do
				makeBolt(
					baseCF,
					frameFolder,
					`LinerBolt_{side}_{by}`,
					Vector3.new(side * 2.46, by, -0.65),
					0.032,
					0.03,
					"Z",
					PALETTE.RUST_DARK
				)
			end
		end

		-- Top steel lintel liner
		makeLocalPart(
			baseCF,
			frameFolder,
			"FrameLiner_Top",
			Vector3.new(5.02, 0.10, 1.28),
			CFrame.new(0, 8.96, 0),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal,
			{ castShadow = false }
		)

		-- Aged header grime stain band & subtle rust drip streaks beneath rail brackets
		makeLocalPart(
			baseCF,
			frameFolder,
			"HeaderStainStrip",
			Vector3.new(7.42, 0.18, 1.30),
			CFrame.new(0, 9.81, 0),
			PALETTE.CONCRETE_STAINED,
			Enum.Material.Concrete,
			{ castShadow = false }
		)
		for _, bx in { -2.70, -0.30, 2.10 } do
			makeLocalPart(
				baseCF,
				frameFolder,
				`RustDrip_{bx}`,
				Vector3.new(0.10, 0.34, 0.015),
				CFrame.new(bx * slideDir, 9.18, -0.648),
				PALETTE.RUST_DARK,
				Enum.Material.Slate,
				{ castShadow = false }
			)
		end

		-- Recessed steel floor threshold sill (non-colliding so avatars never snag)
		makeLocalPart(
			baseCF,
			frameFolder,
			"ThresholdSill",
			Vector3.new(5.04, 0.05, 1.30),
			CFrame.new(0, 0.025, 0),
			PALETTE.GRIME_STEEL,
			Enum.Material.Slate,
			{ castShadow = false }
		)
		-- Exterior sliding-path floor channel strip
		makeLocalPart(
			baseCF,
			frameFolder,
			"FloorSlideTrack",
			Vector3.new(10.6, 0.03, 0.30),
			CFrame.new(2.40 * slideDir, 0.015, LEAF_CENTER_Z),
			PALETTE.DARK_STEEL,
			Enum.Material.Slate,
			{ castShadow = false }
		)
		-- Lower floor guide pin keeping the trailing bottom edge aligned as it slides
		makeLocalPart(
			baseCF,
			frameFolder,
			"FloorGuideBlock",
			Vector3.new(0.32, 0.22, 0.14),
			CFrame.new(2.58 * slideDir, 0.11, LEAF_CENTER_Z + 0.22),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		makeLocalPart(
			baseCF,
			frameFolder,
			"FloorGuideBlockOuter",
			Vector3.new(0.32, 0.22, 0.10),
			CFrame.new(2.58 * slideDir, 0.11, LEAF_CENTER_Z - 0.22),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
	end

	-- Cell Identification Plates:
	-- Exterior mounted flush on the widened strike jamb (LeftJamb for slideDir=1, RightJamb for slideDir=-1)
	buildCellPlaque(
		baseCF,
		stationary,
		"CellIdPlate_Exterior",
		CFrame.new(-3.28 * slideDir, 7.15, -0.645),
		Vector3.new(0.62, 0.44, 0.05),
		cellNumber,
		isFull
	)
	buildCellPlaque(
		baseCF,
		stationary,
		"CellIdPlate_Interior",
		CFrame.new(0, 9.45, 0.67) * CFrame.Angles(0, math.rad(180), 0),
		Vector3.new(0.76, 0.48, 0.05),
		cellNumber,
		isFull
	)
end

local function buildStrikeJambReceiver(
	baseCF: CFrame,
	stationary: Folder,
	slideDir: number,
	isFull: boolean
)
	local receiver = Instance.new("Folder")
	receiver.Name = "StrikeJambReceiver"
	receiver.Parent = stationary

	-- Welded steel U-channel post bolted into the strike concrete jamb to catch the closed door leaf
	local postX = -2.76 * slideDir
	makeLocalPart(
		baseCF,
		receiver,
		"ReceiverSpine",
		Vector3.new(0.16, 8.98, 0.56),
		CFrame.new(postX, 4.52, LEAF_CENTER_Z),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal
	)
	if isFull then
		-- Exterior & interior flange lips forming the U-channel pocket
		makeLocalPart(
			baseCF,
			receiver,
			"ReceiverLipOuter",
			Vector3.new(0.24, 8.98, 0.08),
			CFrame.new(postX + 0.12 * slideDir, 4.52, LEAF_CENTER_Z - 0.24),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		makeLocalPart(
			baseCF,
			receiver,
			"ReceiverLipInner",
			Vector3.new(0.24, 8.98, 0.08),
			CFrame.new(postX + 0.12 * slideDir, 4.52, LEAF_CENTER_Z + 0.24),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		-- Dark slam rubber bumper inside channel
		makeLocalPart(
			baseCF,
			receiver,
			"SlamBumper",
			Vector3.new(0.05, 8.60, 0.30),
			CFrame.new(postX + 0.09 * slideDir, 4.52, LEAF_CENTER_Z),
			PALETTE.BUMPER_RUBBER,
			Enum.Material.Rubber,
			{ castShadow = false }
		)
		-- Mounting standoff strap tying receiver post cleanly back to ConcreteFrame jamb
		for _, y in { 1.1, 4.25, 7.6 } do
			makeLocalPart(
				baseCF,
				receiver,
				`ReceiverMount_{y}`,
				Vector3.new(0.28, 0.44, 0.36),
				CFrame.new(postX, y, -0.68),
				PALETTE.DARK_STEEL,
				Enum.Material.Metal
			)
			buildBoltCluster(
				baseCF,
				receiver,
				`ReceiverBolt_{y}`,
				postX,
				y,
				-1.08,
				0.02,
				0.14,
				0.028,
				PALETTE.RUST_DARK
			)
		end

		-- Heavy welded lock keeper housing receiving the deadbolt at Y = 4.25
		makeLocalPart(
			baseCF,
			receiver,
			"KeeperPlate",
			Vector3.new(0.28, 0.84, 0.46),
			CFrame.new(postX + 0.04 * slideDir, MID_BEAM_Y, LEAF_CENTER_Z),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		makeLocalPart(
			baseCF,
			receiver,
			"KeeperPocketVoid",
			Vector3.new(0.18, 0.30, 0.20),
			CFrame.new(postX + 0.10 * slideDir, MID_BEAM_Y, LEAF_CENTER_Z),
			PALETTE.KEYHOLE_VOID,
			Enum.Material.SmoothPlastic,
			{ castShadow = false }
		)
		-- Bare metal scrape mark from years of deadbolt sliding
		makeLocalPart(
			baseCF,
			receiver,
			"KeeperStrikeWear",
			Vector3.new(0.05, 0.42, 0.03),
			CFrame.new(postX + 0.20 * slideDir, MID_BEAM_Y, LEAF_CENTER_Z - 0.275),
			PALETTE.CHIPPED_STEEL,
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end
end

local function buildOverheadRailAssembly(
	baseCF: CFrame,
	stationary: Folder,
	slideDir: number,
	isFull: boolean
)
	local railFolder = Instance.new("Folder")
	railFolder.Name = "OverheadRailAssembly"
	railFolder.Parent = stationary

	local railStartLocal = -3.05
	local railEndLocal = 7.95
	local railLength = railEndLocal - railStartLocal -- 11.00
	local railCenterX = ((railStartLocal + railEndLocal) / 2) * slideDir

	-- Main vertical steel running track beam (top surface exactly Y = RAIL_TOP_Y = 9.69)
	makeLocalPart(
		baseCF,
		railFolder,
		"MainRailBeam",
		Vector3.new(railLength, RAIL_HEIGHT, 0.14),
		CFrame.new(railCenterX, RAIL_CENTER_Y, LEAF_CENTER_Z),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal
	)

	if isFull then
		-- Dark grease wear strip along top running surface of track beam
		makeLocalPart(
			baseCF,
			railFolder,
			"RailGreaseStrip",
			Vector3.new(railLength - 0.40, 0.02, 0.13),
			CFrame.new(railCenterX, RAIL_TOP_Y + 0.005, LEAF_CENTER_Z),
			PALETTE.GREASE,
			Enum.Material.Metal,
			{ castShadow = false }
		)
		-- Lower structural stiffening lip
		makeLocalPart(
			baseCF,
			railFolder,
			"RailLowerFlange",
			Vector3.new(railLength, 0.08, 0.22),
			CFrame.new(railCenterX, RAIL_CENTER_Y - RAIL_HEIGHT / 2 - 0.03, LEAF_CENTER_Z),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		-- Wall-mounted continuous steel backing ledger plate bridging concrete header and side wall
		makeLocalPart(
			baseCF,
			railFolder,
			"RailWallLedger",
			Vector3.new(railLength, 0.54, 0.10),
			CFrame.new(railCenterX, RAIL_CENTER_Y - 0.02, -0.60),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)

		-- 5 heavy wall mounting brackets with gusset webs and hex anchor bolts
		local bracketXs = { -2.70, -0.25, 2.20, 4.75, 7.30 }
		for i, rawX in bracketXs do
			local bx = rawX * slideDir
			makeLocalPart(
				baseCF,
				railFolder,
				`BracketWallPlate_{i}`,
				Vector3.new(0.42, 0.64, 0.06),
				CFrame.new(bx, RAIL_CENTER_Y - 0.06, -0.66),
				PALETTE.DARK_STEEL,
				Enum.Material.Metal
			)
			makeLocalPart(
				baseCF,
				railFolder,
				`BracketArm_{i}`,
				Vector3.new(0.22, 0.16, 0.26),
				CFrame.new(bx, RAIL_CENTER_Y - 0.08, -0.74),
				PALETTE.DARK_STEEL,
				Enum.Material.Metal
			)
			makeLocalPart(
				baseCF,
				railFolder,
				`BracketGusset_{i}`,
				Vector3.new(0.08, 0.26, 0.20),
				CFrame.new(bx, RAIL_CENTER_Y - 0.29, -0.73) * CFrame.Angles(0, math.rad(180), 0),
				PALETTE.RUST_DARK,
				Enum.Material.Slate,
				{ className = "WedgePart", castShadow = false }
			)
			for _, sx in { -0.12, 0.12 } do
				makeBolt(
					baseCF,
					railFolder,
					`BracketBolt_{i}_{sx}`,
					Vector3.new(bx + sx, RAIL_CENTER_Y - 0.28, -0.70),
					0.032,
					0.04,
					"Z",
					PALETTE.RUST_MUTED
				)
			end
		end
	else
		-- Standard mode: 3 minimal standoff brackets keeping rail visually attached to the wall
		for i, rawX in { -2.50, 2.20, 7.20 } do
			local bx = rawX * slideDir
			makeLocalPart(
				baseCF,
				railFolder,
				`BracketArm_{i}`,
				Vector3.new(0.26, 0.22, 0.28),
				CFrame.new(bx, RAIL_CENTER_Y - 0.06, -0.72),
				PALETTE.DARK_STEEL,
				Enum.Material.Metal
			)
		end
	end

	-- Travel end-stop bumpers bolted at both ends of the rail
	for _, endSpec in
		{
			{ label = "CloseStop", x = -2.92 * slideDir },
			{ label = "OpenStop", x = 7.80 * slideDir },
		}
	do
		makeLocalPart(
			baseCF,
			railFolder,
			endSpec.label,
			Vector3.new(0.18, 0.62, 0.30),
			CFrame.new(endSpec.x, RAIL_CENTER_Y + 0.22, LEAF_CENTER_Z),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		if isFull then
			local bumperSide = if endSpec.label == "CloseStop" then 1 else -1
			makeLocalPart(
				baseCF,
				railFolder,
				`{endSpec.label}_Pad`,
				Vector3.new(0.08, 0.32, 0.20),
				CFrame.new(
					endSpec.x + bumperSide * 0.12 * slideDir,
					RAIL_TOP_Y + 0.16,
					LEAF_CENTER_Z
				),
				PALETTE.BUMPER_RUBBER,
				Enum.Material.Rubber,
				{ castShadow = false }
			)
		end
	end
end

local function buildRollerCarriage(
	baseCF: CFrame,
	leaf: Model,
	index: number,
	carriageX: number,
	isFull: boolean
)
	local rollerFolder = Instance.new("Folder")
	rollerFolder.Name = `RollerCarriage_{index}`
	rollerFolder.Parent = leaf

	-- Heavy vertical hanger strap bolted to exterior face of top rail (extends up to axle)
	makeLocalPart(
		baseCF,
		rollerFolder,
		"HangerStrapOuter",
		Vector3.new(0.38, 1.38, 0.08),
		CFrame.new(carriageX, 9.35, LEAF_CENTER_Z - 0.16),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal
	)
	if isFull then
		-- Inner yoke plate wrapping behind MainRailBeam (clears wall brackets below Y = 9.69)
		makeLocalPart(
			baseCF,
			rollerFolder,
			"HangerStrapInner",
			Vector3.new(0.38, 0.44, 0.08),
			CFrame.new(carriageX, ROLLER_CENTER_Y, LEAF_CENTER_Z + 0.16),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		-- Bridge cap tying outer and inner yoke plates above the wheel
		makeLocalPart(
			baseCF,
			rollerFolder,
			"YokeTopCap",
			Vector3.new(0.42, 0.08, 0.42),
			CFrame.new(carriageX, ROLLER_CENTER_Y + ROLLER_DIAMETER / 2 + 0.06, LEAF_CENTER_Z),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal
		)
		-- Welded spacer plate resting flat against the top steel rail
		makeLocalPart(
			baseCF,
			rollerFolder,
			"StrapMountPlate",
			Vector3.new(0.56, 0.34, 0.05),
			CFrame.new(carriageX, 8.82, LEAF_CENTER_Z - 0.16),
			PALETTE.RUST_DARK,
			Enum.Material.Slate
		)
		buildBoltCluster(
			baseCF,
			rollerFolder,
			"StrapBolt",
			carriageX,
			8.82,
			LEAF_CENTER_Z - 0.20,
			0.18,
			0.09,
			0.032,
			PALETTE.DARK_STEEL
		)
	end

	-- Cast-iron cylindrical roller wheel (axle along Z -> rotate Y by 90 deg)
	-- Bottom edge sits EXACTLY at RAIL_TOP_Y = 9.69 with zero gap/overlap!
	makeLocalPart(
		baseCF,
		rollerFolder,
		"RollerWheel",
		Vector3.new(0.18, ROLLER_DIAMETER, ROLLER_DIAMETER),
		CFrame.new(carriageX, ROLLER_CENTER_Y, LEAF_CENTER_Z) * CFrame.Angles(0, math.rad(90), 0),
		PALETTE.IRON_ROLLER,
		Enum.Material.Metal,
		{ shape = Enum.PartType.Cylinder }
	)
	if isFull then
		-- Inner wheel hub rim
		makeLocalPart(
			baseCF,
			rollerFolder,
			"RollerHub",
			Vector3.new(0.24, 0.16, 0.16),
			CFrame.new(carriageX, ROLLER_CENTER_Y, LEAF_CENTER_Z)
				* CFrame.Angles(0, math.rad(90), 0),
			PALETTE.RUST_DARK,
			Enum.Material.Slate,
			{ shape = Enum.PartType.Cylinder, castShadow = false }
		)
		-- Axle bolt & hex nut on exterior yoke face
		makeBolt(
			baseCF,
			rollerFolder,
			"AxleNut",
			Vector3.new(carriageX, ROLLER_CENTER_Y, LEAF_CENTER_Z - 0.22),
			0.055,
			0.06,
			"Z",
			PALETTE.CHIPPED_STEEL
		)
	end
end

local function buildFoodDeliverySlot(baseCF: CFrame, leaf: Model)
	local slotFolder = Instance.new("Folder")
	slotFolder.Name = "FoodDeliverySlot"
	slotFolder.Parent = leaf

	-- Sits cleanly between LowerBeam (top = 3.24) and MidBeam (bottom = 4.08),
	-- X in [-0.90, +0.90] (center 3 vertical bars stop outside this opening -> ZERO clipping!).
	local slotW = 1.80
	local slotBottomY = LOWER_BEAM_Y + LOWER_BEAM_H / 2 -- 3.24
	local slotTopY = MID_BEAM_Y - MID_BEAM_H / 2 -- 4.08
	local slotH = slotTopY - slotBottomY -- 0.84
	local slotCenterY = (slotBottomY + slotTopY) / 2 -- 3.66

	-- Welded rectangular steel frame around pass-through opening
	makeLocalPart(
		baseCF,
		slotFolder,
		"SlotFrame_Left",
		Vector3.new(0.14, slotH + 0.08, 0.28),
		CFrame.new(-slotW / 2 - 0.02, slotCenterY, LEAF_CENTER_Z),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal
	)
	makeLocalPart(
		baseCF,
		slotFolder,
		"SlotFrame_Right",
		Vector3.new(0.14, slotH + 0.08, 0.28),
		CFrame.new(slotW / 2 + 0.02, slotCenterY, LEAF_CENTER_Z),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal
	)
	-- Interior metal serving tray lip projecting slightly into cell
	makeLocalPart(
		baseCF,
		slotFolder,
		"SlotTrayLip",
		Vector3.new(slotW + 0.16, 0.08, 0.44),
		CFrame.new(0, slotBottomY + 0.02, LEAF_CENTER_Z + 0.10),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal
	)
	-- Recessed dark pass-through interior backing
	makeLocalPart(
		baseCF,
		slotFolder,
		"SlotInnerBackdrop",
		Vector3.new(slotW - 0.10, slotH - 0.04, 0.06),
		CFrame.new(0, slotCenterY, LEAF_CENTER_Z + 0.04),
		PALETTE.PAINTED_STEEL_ALT,
		Enum.Material.Metal,
		{ castShadow = false }
	)

	-- Hinged exterior steel flap door (closed flush on -Z face)
	makeLocalPart(
		baseCF,
		slotFolder,
		"FlapDoor",
		Vector3.new(slotW - 0.08, slotH - 0.06, 0.08),
		CFrame.new(0, slotCenterY, LEAF_CENTER_Z - 0.12),
		PALETTE.PAINTED_STEEL,
		Enum.Material.Metal
	)
	-- Chipped wear strip near top edge of flap and localized muted rust near bottom hinge
	makeLocalPart(
		baseCF,
		slotFolder,
		"FlapWearTop",
		Vector3.new(0.58, 0.08, 0.015),
		CFrame.new(0, slotTopY - 0.14, LEAF_CENTER_Z - 0.168),
		PALETTE.CHIPPED_STEEL,
		Enum.Material.Metal,
		{ castShadow = false }
	)
	makeLocalPart(
		baseCF,
		slotFolder,
		"FlapRustPatch",
		Vector3.new(0.42, 0.20, 0.012),
		CFrame.new(0.48, slotBottomY + 0.18, LEAF_CENTER_Z - 0.166),
		PALETTE.RUST_DARK,
		Enum.Material.Slate,
		{ castShadow = false }
	)

	-- 2 horizontal cylindrical barrel hinges along the bottom edge (local X axis already horizontal!)
	for _, hx in { -0.52, 0.52 } do
		makeLocalPart(
			baseCF,
			slotFolder,
			`BarrelHinge_{hx}`,
			Vector3.new(0.28, 0.11, 0.11),
			CFrame.new(hx, slotBottomY + 0.02, LEAF_CENTER_Z - 0.17),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal,
			{ shape = Enum.PartType.Cylinder, castShadow = false }
		)
		-- Hinge strap riveted to flap face
		makeLocalPart(
			baseCF,
			slotFolder,
			`HingeStrap_{hx}`,
			Vector3.new(0.14, 0.20, 0.025),
			CFrame.new(hx, slotBottomY + 0.12, LEAF_CENTER_Z - 0.165),
			PALETTE.RUST_DARK,
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end

	-- Top exterior slide-bolt latch assembly
	makeLocalPart(
		baseCF,
		slotFolder,
		"LatchBackplate",
		Vector3.new(0.76, 0.18, 0.03),
		CFrame.new(0, slotTopY - 0.06, LEAF_CENTER_Z - 0.175),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal,
		{ castShadow = false }
	)
	makeLocalPart(
		baseCF,
		slotFolder,
		"LatchBoltBar",
		Vector3.new(0.46, 0.065, 0.048),
		CFrame.new(0.06, slotTopY - 0.06, LEAF_CENTER_Z - 0.20),
		PALETTE.CHIPPED_STEEL,
		Enum.Material.Metal,
		{ castShadow = false }
	)
	makeLocalPart(
		baseCF,
		slotFolder,
		"LatchKnob",
		Vector3.new(0.06, 0.13, 0.08),
		CFrame.new(0.26, slotTopY - 0.04, LEAF_CENTER_Z - 0.23),
		PALETTE.CHIPPED_STEEL,
		Enum.Material.Metal,
		{ castShadow = false }
	)
	-- Slotted steel keeper staple aligned cleanly over the left end of the slide bolt
	makeLocalPart(
		baseCF,
		slotFolder,
		"LatchStaple",
		Vector3.new(0.16, 0.14, 0.085),
		CFrame.new(-0.14, slotTopY - 0.06, LEAF_CENTER_Z - 0.195),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal,
		{ castShadow = false }
	)
end

local function buildLockAndHandles(baseCF: CFrame, leaf: Model, slideDir: number, isFull: boolean)
	local lockFolder = Instance.new("Folder")
	lockFolder.Name = "LockAssembly"
	lockFolder.Parent = leaf

	-- Heavy welded mechanical lock housing straddling the leading strike stile at Y = 4.25
	local lockX = -2.18 * slideDir
	makeLocalPart(
		baseCF,
		lockFolder,
		"LockHousing",
		Vector3.new(0.84, 1.18, 0.42),
		CFrame.new(lockX, MID_BEAM_Y, LEAF_CENTER_Z),
		PALETTE.DARK_STEEL,
		Enum.Material.Metal
	)
	if isFull then
		-- Rust weld border plate along inner edge of lock housing
		makeLocalPart(
			baseCF,
			lockFolder,
			"LockWeldTrim",
			Vector3.new(0.08, 1.24, 0.44),
			CFrame.new(lockX + 0.42 * slideDir, MID_BEAM_Y, LEAF_CENTER_Z),
			PALETTE.RUST_DARK,
			Enum.Material.Slate,
			{ castShadow = false }
		)
		-- 4 hex mounting bolts on exterior and interior lockbox faces
		buildBoltCluster(
			baseCF,
			lockFolder,
			"LockBoltExt",
			lockX,
			MID_BEAM_Y,
			LEAF_CENTER_Z - 0.22,
			0.31,
			0.46,
			0.036,
			PALETTE.RUST_DARK
		)
		buildBoltCluster(
			baseCF,
			lockFolder,
			"LockBoltInt",
			lockX,
			MID_BEAM_Y,
			LEAF_CENTER_Z + 0.22,
			0.31,
			0.46,
			0.036,
			PALETTE.RUST_DARK
		)

		-- Exterior scratched keyhole escutcheon plate & recessed cylinder
		makeLocalPart(
			baseCF,
			lockFolder,
			"KeyholePlate",
			Vector3.new(0.34, 0.48, 0.035),
			CFrame.new(lockX - 0.06 * slideDir, MID_BEAM_Y, LEAF_CENTER_Z - 0.225),
			PALETTE.CHIPPED_STEEL,
			Enum.Material.Metal,
			{ castShadow = false }
		)
		makeLocalPart(
			baseCF,
			lockFolder,
			"KeyCylinder",
			Vector3.new(0.04, 0.16, 0.16),
			CFrame.new(lockX - 0.06 * slideDir, MID_BEAM_Y + 0.04, LEAF_CENTER_Z - 0.245)
				* CFrame.Angles(0, math.rad(90), 0),
			PALETTE.DARK_STEEL,
			Enum.Material.Metal,
			{ shape = Enum.PartType.Cylinder, castShadow = false }
		)
		makeLocalPart(
			baseCF,
			lockFolder,
			"KeySlot",
			Vector3.new(0.03, 0.11, 0.02),
			CFrame.new(lockX - 0.06 * slideDir, MID_BEAM_Y + 0.03, LEAF_CENTER_Z - 0.268),
			PALETTE.KEYHOLE_VOID,
			Enum.Material.SmoothPlastic,
			{ castShadow = false }
		)
		-- Scratches around the frequently contacted keyhole
		makeLocalPart(
			baseCF,
			lockFolder,
			"KeyScratch",
			Vector3.new(0.22, 0.04, 0.015),
			CFrame.new(lockX + 0.02 * slideDir, MID_BEAM_Y - 0.10, LEAF_CENTER_Z - 0.245)
				* CFrame.Angles(0, 0, math.rad(14)),
			PALETTE.CHIPPED_STEEL,
			Enum.Material.Metal,
			{ castShadow = false }
		)
	end

	-- Animated Deadbolt (direct child of MovingLeaf so PrisonCellDoorService can find & retract it)
	-- When Locked, it extends past the leading stile (-2.62) into the StrikeJambReceiver keeper pocket!
	makeLocalPart(
		baseCF,
		leaf,
		"Deadbolt",
		Vector3.new(0.46, 0.22, 0.14),
		CFrame.new(-2.60 * slideDir, MID_BEAM_Y, LEAF_CENTER_Z),
		PALETTE.CHIPPED_STEEL,
		Enum.Material.Metal,
		{ castShadow = false }
	)

	-- Heavy welded pull handles on BOTH exterior (-Z) and interior (+Z) faces
	local handleX = -1.52 * slideDir
	for _, side in { -1, 1 } do
		local zFace = LEAF_CENTER_Z + side * 0.16
		local zGrip = LEAF_CENTER_Z + side * 0.34
		local label = if side < 0 then "Ext" else "Int"

		-- Grip bar (worn bare steel in the middle)
		makeVerticalCylinder(
			baseCF,
			lockFolder,
			`HandleGrip_{label}`,
			Vector3.new(handleX, MID_BEAM_Y, zGrip),
			0.92,
			0.085,
			PALETTE.CHIPPED_STEEL,
			Enum.Material.Metal,
			false
		)
		if isFull then
			-- Top & bottom welded mounting standoffs and flange plates
			for _, sy in { -0.40, 0.40 } do
				makeLocalPart(
					baseCF,
					lockFolder,
					`HandleStand_{label}_{sy}`,
					Vector3.new(0.08, 0.08, 0.20),
					CFrame.new(handleX, MID_BEAM_Y + sy, (zFace + zGrip) / 2),
					PALETTE.DARK_STEEL,
					Enum.Material.Metal,
					{ castShadow = false }
				)
				makeLocalPart(
					baseCF,
					lockFolder,
					`HandleFlange_{label}_{sy}`,
					Vector3.new(0.22, 0.20, 0.04),
					CFrame.new(handleX, MID_BEAM_Y + sy, zFace + side * 0.02),
					PALETTE.DARK_STEEL,
					Enum.Material.Metal,
					{ castShadow = false }
				)
			end
		end
	end
end

local function buildMovingLeaf(
	baseCF: CFrame,
	model: Model,
	slideDir: number,
	isFull: boolean
): Model
	local leaf = Instance.new("Model")
	leaf.Name = "MovingLeaf"
	leaf.Parent = model

	-- Invisible PrimaryPart pivot at closed center (used for pure relative CFrame sliding)
	local leafPivot = makeLocalPart(
		baseCF,
		leaf,
		"LeafPivot",
		Vector3.new(0.2, 0.2, 0.2),
		CFrame.new(0, LEAF_CENTER_Y, LEAF_CENTER_Z),
		PALETTE.DARK_STEEL,
		Enum.Material.SmoothPlastic,
		{ transparency = 1, castShadow = false }
	)
	leaf.PrimaryPart = leafPivot

	-- Single optimized collision proxy for the entire moving door leaf
	makeLocalPart(
		baseCF,
		leaf,
		"CollisionProxy",
		Vector3.new(5.16, 8.92, 0.34),
		CFrame.new(0, LEAF_CENTER_Y, LEAF_CENTER_Z),
		PALETTE.DARK_STEEL,
		Enum.Material.SmoothPlastic,
		{
			transparency = 1,
			canCollide = true,
			canTouch = true,
			canQuery = true,
			castShadow = false,
		}
	)

	local frameFolder = Instance.new("Folder")
	frameFolder.Name = "SteelFrame"
	frameFolder.Parent = leaf

	-- Thick welded rectangular perimeter frame (2 vertical stiles + top & bottom rails)
	makeLocalPart(
		baseCF,
		frameFolder,
		"LeftStile",
		Vector3.new(STILE_WIDTH, LEAF_HEIGHT, FRAME_DEPTH),
		CFrame.new(-STILE_CENTER_X, LEAF_CENTER_Y, LEAF_CENTER_Z),
		PALETTE.PAINTED_STEEL,
		Enum.Material.Metal
	)
	makeLocalPart(
		baseCF,
		frameFolder,
		"RightStile",
		Vector3.new(STILE_WIDTH, LEAF_HEIGHT, FRAME_DEPTH),
		CFrame.new(STILE_CENTER_X, LEAF_CENTER_Y, LEAF_CENTER_Z),
		PALETTE.PAINTED_STEEL,
		Enum.Material.Metal
	)
	makeLocalPart(
		baseCF,
		frameFolder,
		"TopRail",
		Vector3.new(LEAF_WIDTH, TOP_RAIL_HEIGHT, FRAME_DEPTH),
		CFrame.new(0, LEAF_TOP_Y - TOP_RAIL_HEIGHT / 2, LEAF_CENTER_Z),
		PALETTE.PAINTED_STEEL,
		Enum.Material.Metal
	)
	makeLocalPart(
		baseCF,
		frameFolder,
		"BottomRail",
		Vector3.new(LEAF_WIDTH, BOTTOM_RAIL_HEIGHT, FRAME_DEPTH),
		CFrame.new(0, LEAF_BOTTOM_Y + BOTTOM_RAIL_HEIGHT / 2, LEAF_CENTER_Z),
		PALETTE.GRIME_STEEL,
		Enum.Material.Slate
	)

	if isFull then
		-- Corner weld seam beads & bolted gusset plates on all 4 corners (front & back)
		for _, sx in { -1, 1 } do
			for _, sy in { -1, 1 } do
				local cx = sx * (STILE_CENTER_X - 0.14)
				local cy = if sy > 0 then TOP_RAIL_BOTTOM_Y + 0.08 else LEAF_BOTTOM_Y + 0.28
				for _, fz in { -1, 1 } do
					makeLocalPart(
						baseCF,
						frameFolder,
						`CornerGusset_{sx}_{sy}_{fz}`,
						Vector3.new(0.46, 0.42, 0.03),
						CFrame.new(cx, cy, LEAF_CENTER_Z + fz * (FRAME_DEPTH / 2 + 0.015)),
						PALETTE.RUST_DARK,
						Enum.Material.Slate,
						{ castShadow = false }
					)
					makeBolt(
						baseCF,
						frameFolder,
						`CornerBolt_{sx}_{sy}_{fz}`,
						Vector3.new(cx + sx * 0.12, cy + sy * 0.10, LEAF_CENTER_Z + fz * 0.175),
						0.032,
						0.035,
						"Z",
						PALETTE.DARK_STEEL
					)
				end
			end
		end
	end

	-- Lower steel kickplate (Y = 0.42 .. 1.48) with grime accumulation, chipped paint, and rivets
	local kickBottom = LEAF_BOTTOM_Y + BOTTOM_RAIL_HEIGHT -- 0.42
	local kickHeight = KICKPLATE_TOP_Y - kickBottom -- 1.06
	local kickCenterY = (kickBottom + KICKPLATE_TOP_Y) / 2
	makeLocalPart(
		baseCF,
		frameFolder,
		"Kickplate",
		Vector3.new(INNER_OPENING_WIDTH, kickHeight, 0.14),
		CFrame.new(0, kickCenterY, LEAF_CENTER_Z),
		PALETTE.PAINTED_STEEL,
		Enum.Material.Metal
	)
	if isFull then
		makeLocalPart(
			baseCF,
			frameFolder,
			"KickplateGrime",
			Vector3.new(INNER_OPENING_WIDTH, 0.48, 0.155),
			CFrame.new(0, kickBottom + 0.24, LEAF_CENTER_Z),
			PALETTE.GRIME_STEEL,
			Enum.Material.Slate,
			{ castShadow = false }
		)
		makeLocalPart(
			baseCF,
			frameFolder,
			"KickplateRust_L",
			Vector3.new(0.92, 0.34, 0.018),
			CFrame.new(-1.32, kickBottom + 0.56, LEAF_CENTER_Z - 0.08),
			PALETTE.RUST_DARK,
			Enum.Material.Slate,
			{ castShadow = false }
		)
		makeLocalPart(
			baseCF,
			frameFolder,
			"KickplateRust_R",
			Vector3.new(0.48, 0.26, 0.018),
			CFrame.new(1.56, kickBottom + 0.52, LEAF_CENTER_Z - 0.08),
			PALETTE.RUST_MUTED,
			Enum.Material.Slate,
			{ castShadow = false }
		)
		makeLocalPart(
			baseCF,
			frameFolder,
			"KickplateChip_R",
			Vector3.new(0.55, 0.16, 0.018),
			CFrame.new(0.95, kickBottom + 0.72, LEAF_CENTER_Z - 0.08),
			PALETTE.CHIPPED_STEEL,
			Enum.Material.Metal,
			{ castShadow = false }
		)
		for rx = -2.0, 2.0, 0.5 do
			makeBolt(
				baseCF,
				frameFolder,
				`KickRivet_{rx}`,
				Vector3.new(rx, KICKPLATE_TOP_Y - 0.09, LEAF_CENTER_Z - 0.085),
				0.025,
				0.03,
				"Z",
				PALETTE.DARK_STEEL
			)
		end
	end

	-- 3 horizontal reinforcement beams with welded end collars & hex bolts
	local beams = {
		{ name = "LowerBeam", y = LOWER_BEAM_Y, h = LOWER_BEAM_H },
		{ name = "MidBeam", y = MID_BEAM_Y, h = MID_BEAM_H },
		{ name = "UpperBeam", y = UPPER_BEAM_Y, h = UPPER_BEAM_H },
	}
	for _, b in beams do
		makeLocalPart(
			baseCF,
			frameFolder,
			b.name,
			Vector3.new(INNER_OPENING_WIDTH, b.h, 0.24),
			CFrame.new(0, b.y, LEAF_CENTER_Z),
			PALETTE.PAINTED_STEEL_ALT,
			Enum.Material.Metal
		)
		if isFull then
			makeLocalPart(
				baseCF,
				frameFolder,
				`{b.name}_Wear`,
				Vector3.new(INNER_OPENING_WIDTH - 0.4, 0.03, 0.02),
				CFrame.new(0, b.y + b.h / 2 - 0.02, LEAF_CENTER_Z - 0.125),
				PALETTE.CHIPPED_STEEL,
				Enum.Material.Metal,
				{ castShadow = false }
			)
			for _, sx in { -1, 1 } do
				makeLocalPart(
					baseCF,
					frameFolder,
					`{b.name}_Collar_{sx}`,
					Vector3.new(0.18, b.h + 0.08, 0.27),
					CFrame.new(sx * (INNER_OPENING_WIDTH / 2 - 0.09), b.y, LEAF_CENTER_Z),
					PALETTE.RUST_DARK,
					Enum.Material.Slate,
					{ castShadow = false }
				)
				makeBolt(
					baseCF,
					frameFolder,
					`{b.name}_Bolt_{sx}`,
					Vector3.new(sx * (INNER_OPENING_WIDTH / 2 - 0.09), b.y, LEAF_CENTER_Z - 0.145),
					0.028,
					0.03,
					"Z",
					PALETTE.DARK_STEEL
				)
			end
		end
	end

	-- 7 evenly spaced cylindrical vertical steel bars
	-- In Full mode, center 3 bars stop outside the food delivery slot; in Standard mode all 7 run straight.
	local barsFolder = Instance.new("Folder")
	barsFolder.Name = "VerticalBars"
	barsFolder.Parent = leaf

	local barXs = { -1.80, -1.20, -0.60, 0.00, 0.60, 1.20, 1.80 }
	local barSegments: { { x: number, y0: number, y1: number, id: string } } = {}
	for i, bx in barXs do
		if isFull and math.abs(bx) <= 0.65 then
			table.insert(barSegments, {
				x = bx,
				y0 = KICKPLATE_TOP_Y,
				y1 = LOWER_BEAM_Y - LOWER_BEAM_H / 2,
				id = `Bar_{i}_Low`,
			})
			table.insert(barSegments, {
				x = bx,
				y0 = MID_BEAM_Y + MID_BEAM_H / 2,
				y1 = TOP_RAIL_BOTTOM_Y,
				id = `Bar_{i}_High`,
			})
		else
			table.insert(barSegments, {
				x = bx,
				y0 = KICKPLATE_TOP_Y,
				y1 = TOP_RAIL_BOTTOM_Y,
				id = `Bar_{i}`,
			})
		end
	end

	for _, seg in barSegments do
		local len = seg.y1 - seg.y0
		local midY = (seg.y0 + seg.y1) / 2
		makeVerticalCylinder(
			baseCF,
			barsFolder,
			seg.id,
			Vector3.new(seg.x, midY, LEAF_CENTER_Z),
			len,
			BAR_DIAMETER,
			PALETTE.PAINTED_STEEL,
			Enum.Material.Metal
		)

		if isFull then
			-- Circular weld collars at top & bottom junctions of each bar segment
			for _, jy in { seg.y0 + 0.035, seg.y1 - 0.035 } do
				makeVerticalCylinder(
					baseCF,
					barsFolder,
					`{seg.id}_Weld_{string.format("%.2f", jy)}`,
					Vector3.new(seg.x, jy, LEAF_CENTER_Z),
					0.07,
					BAR_DIAMETER + 0.06,
					PALETTE.RUST_DARK,
					Enum.Material.Slate,
					false
				)
			end

			-- Weld collars where bars intersect the horizontal reinforcement beams
			for _, beamY in { LOWER_BEAM_Y, MID_BEAM_Y, UPPER_BEAM_Y } do
				if beamY > seg.y0 + 0.15 and beamY < seg.y1 - 0.15 then
					makeVerticalCylinder(
						baseCF,
						barsFolder,
						`{seg.id}_BeamWeld_{string.format("%.1f", beamY)}`,
						Vector3.new(seg.x, beamY, LEAF_CENTER_Z),
						0.08,
						BAR_DIAMETER + 0.06,
						PALETTE.RUST_DARK,
						Enum.Material.Slate,
						false
					)
				end
			end

			-- Subtle rubbed bare-metal grip wear on frequently grabbed bars at chest height
			if seg.y1 > 5.8 and (math.abs(seg.x) <= 0.65 or seg.x == -1.20) then
				makeVerticalCylinder(
					baseCF,
					barsFolder,
					`{seg.id}_GripWear`,
					Vector3.new(seg.x, 5.05, LEAF_CENTER_Z),
					0.78,
					BAR_DIAMETER + 0.005,
					Color3.fromRGB(64, 68, 69),
					Enum.Material.Metal,
					false
				)
			end
		end
	end

	-- Hinged food delivery slot (Full only), mechanical lock housing, deadbolt, handles, and overhead rollers
	if isFull then
		buildFoodDeliverySlot(baseCF, leaf)
	end
	buildLockAndHandles(baseCF, leaf, slideDir, isFull)
	buildRollerCarriage(baseCF, leaf, 1, -1.75, isFull)
	buildRollerCarriage(baseCF, leaf, 2, 1.75, isFull)

	return leaf
end

function PrisonCellDoorBuilder.Build(options: BuildOptions): Model
	assert(options ~= nil and options.parent ~= nil, "PrisonCellDoorBuilder.Build requires parent")
	local baseCF = options.cframe
	local slideDir = PrisonCellDoorState.NormalizeDirection(options.slideDirection)
	local cellNumber = options.cellNumber or Defaults.CellNumber
	local locked = if options.locked ~= nil then options.locked else Defaults.Locked
	local detailLevel = PrisonCellDoorState.NormalizeDetailLevel(options.detailLevel)
	local isFull = detailLevel == PrisonCellDoorState.DetailLevels.Full

	local model = Instance.new("Model")
	model.Name = options.name or `PrisonCellDoor_{cellNumber}`

	local stationary = Instance.new("Folder")
	stationary.Name = "Stationary"
	stationary.Parent = model

	buildConcreteFrame(baseCF, stationary, slideDir, cellNumber, isFull)
	buildStrikeJambReceiver(baseCF, stationary, slideDir, isFull)
	buildOverheadRailAssembly(baseCF, stationary, slideDir, isFull)

	-- Invisible obstruction detection volume spanning the clear doorway + leaf slide plane
	makeLocalPart(
		baseCF,
		stationary,
		"ObstructionZone",
		Vector3.new(4.85, 8.60, 1.55),
		CFrame.new(0, 4.40, -0.45),
		PALETTE.DARK_STEEL,
		Enum.Material.SmoothPlastic,
		{ transparency = 1, canQuery = true, castShadow = false }
	)

	-- Interaction anchor placed near lock housing, reachable from BOTH corridor and cell interior
	makeLocalPart(
		baseCF,
		stationary,
		"InteractionAnchor",
		Vector3.new(0.60, 0.60, 0.60),
		CFrame.new(-1.95 * slideDir, MID_BEAM_Y, -0.42),
		PALETTE.DARK_STEEL,
		Enum.Material.SmoothPlastic,
		{ transparency = 1, castShadow = false }
	)

	local leaf = buildMovingLeaf(baseCF, model, slideDir, isFull)
	model.PrimaryPart = leaf.PrimaryPart
	model:SetAttribute(Attr.DetailLevel, detailLevel)

	-- Configure all door attributes cleanly
	model:SetAttribute(Attr.DoorId, options.doorId or model.Name)
	model:SetAttribute(Attr.CellNumber, cellNumber)
	model:SetAttribute(
		Attr.State,
		if locked then PrisonCellDoorState.States.Locked else PrisonCellDoorState.States.Unlocked
	)
	model:SetAttribute(Attr.Locked, locked)
	model:SetAttribute(Attr.OpenDuration, options.openDuration or Defaults.OpenDuration)
	model:SetAttribute(Attr.CloseDuration, options.closeDuration or Defaults.CloseDuration)
	model:SetAttribute(Attr.SlideDistance, options.slideDistance or Defaults.SlideDistance)
	model:SetAttribute(Attr.SlideDirection, slideDir)
	model:SetAttribute(Attr.DebounceSeconds, options.debounceSeconds or Defaults.DebounceSeconds)
	model:SetAttribute(Attr.RequiredFlag, options.requiredFlag or Defaults.RequiredFlag)
	model:SetAttribute(
		Attr.RequiredKeyAttribute,
		options.requiredKeyAttribute or Defaults.RequiredKeyAttribute
	)
	model:SetAttribute(Attr.AutoCloseDelay, options.autoCloseDelay or Defaults.AutoCloseDelay)
	model:SetAttribute(
		Attr.ObstructionCheckEnabled,
		if options.obstructionCheckEnabled ~= nil
			then options.obstructionCheckEnabled
			else Defaults.ObstructionCheckEnabled
	)
	model:SetAttribute(Attr.PromptDistance, options.promptDistance or Defaults.PromptDistance)
	model:SetAttribute(
		Attr.PromptHoldDuration,
		options.promptHoldDuration or Defaults.PromptHoldDuration
	)
	model:SetAttribute(Attr.GateId, options.gateId or Defaults.GateId)
	model:SetAttribute(Attr.NextObjectiveId, options.nextObjectiveId or Defaults.NextObjectiveId)
	model:SetAttribute(Attr.LockedHint, options.lockedHint or Defaults.LockedHint)
	model:SetAttribute(Attr.SoundLockId, options.soundLockId or Defaults.SoundLockId)
	model:SetAttribute(Attr.SoundUnlockId, options.soundUnlockId or Defaults.SoundUnlockId)
	model:SetAttribute(Attr.SoundSlideId, options.soundSlideId or Defaults.SoundSlideId)
	model:SetAttribute(Attr.SoundCloseSlamId, options.soundCloseSlamId or Defaults.SoundCloseSlamId)
	model:SetAttribute(
		Attr.SoundLockedRattleId,
		options.soundLockedRattleId or Defaults.SoundLockedRattleId
	)
	model:SetAttribute(Attr.SoundVolume, options.soundVolume or Defaults.SoundVolume)

	if options.chapter ~= nil then
		model:SetAttribute(Tags.Attributes.Chapter, options.chapter)
	end

	CollectionService:AddTag(model, Tags.Names.PrisonCellDoor)
	if options.gateId ~= nil and options.gateId ~= "" then
		CollectionService:AddTag(model, Tags.Names.PartyGate)
		model:SetAttribute(Tags.Attributes.Id, options.gateId)
	end

	model.Parent = options.parent
	return model
end

return table.freeze(PrisonCellDoorBuilder)
