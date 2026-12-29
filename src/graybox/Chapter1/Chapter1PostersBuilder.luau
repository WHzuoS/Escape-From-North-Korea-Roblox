--!strict

local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))
local GrayboxPrimitives = require(script.Parent.Parent:WaitForChild("GrayboxPrimitives"))

export type PosterAssetEntry = {
	assetId: string,
	headline: string,
	subtext: string,
	bgColor: Color3,
	accentColor: Color3,
}

-- Centralized Roblox image asset table. Populate assetId strings after uploading
-- PNGs from docs/assets/chapter1-posters/ via Roblox Studio / Creator Hub.
-- Entries with assetId == "" render crisp SurfaceGui propaganda fallbacks.
-- IMG4 defaults to "" so it uses the razor-sharp procedural flag renderer at 12-18 studs.
local POSTER_ASSETS: { [string]: PosterAssetEntry } = {
	IMG1 = {
		assetId = "rbxassetid://120566074715924",
		headline = "JOIN BIG KIM'S\nGLORIOUS GUARD",
		subtext = "WHISTLES & CLIPBOARDS INCLUDED",
		bgColor = Color3.fromRGB(168, 28, 32),
		accentColor = Color3.fromRGB(246, 204, 68),
	},
	IMG2 = {
		assetId = "rbxassetid://126513547135965",
		headline = "ROBL-ISM\nSCIENCE & TECH",
		subtext = "DEFEND GLORIOUS INNOVATION",
		bgColor = Color3.fromRGB(178, 52, 34),
		accentColor = Color3.fromRGB(248, 214, 72),
	},
	IMG3 = {
		assetId = "rbxassetid://92748817041130",
		headline = "WORK HARDER\nFOR BIG KIM",
		subtext = "110% LOYALTY GUARANTEED",
		bgColor = Color3.fromRGB(154, 24, 28),
		accentColor = Color3.fromRGB(246, 204, 68),
	},
	IMG4 = {
		assetId = "",
		headline = "GLORIOUS BANNER",
		subtext = "PROCEDURAL FLAG",
		bgColor = Color3.fromRGB(190, 24, 34),
		accentColor = Color3.fromRGB(24, 76, 152),
	},
	NEW_A = {
		assetId = "rbxassetid://117311364700328",
		headline = "BIG KIM IS\nALWAYS WATCHING",
		subtext = "1. SMILE\n2. DO NOT ESCAPE\n3. DO NOT CHECK TOILET",
		bgColor = Color3.fromRGB(238, 226, 202),
		accentColor = Color3.fromRGB(168, 28, 32),
	},
	NEW_B = {
		assetId = "rbxassetid://98837903735580",
		headline = "MINISTRY OF\nAPPROVED HAIRCUTS",
		subtext = "18 GLORIOUS STYLES\n(ALL LOOK LIKE BIG KIM)",
		bgColor = Color3.fromRGB(238, 226, 202),
		accentColor = Color3.fromRGB(164, 28, 32),
	},
	NEW_C = {
		assetId = "rbxassetid://128705185861697",
		headline = "GLORY TO BIG KIM'S ETERNAL PARADISE",
		subtext = "NO ESCAPING - MANDATORY SMILING",
		bgColor = Color3.fromRGB(164, 24, 28),
		accentColor = Color3.fromRGB(248, 206, 68),
	},
	NEW_D = {
		assetId = "rbxassetid://108510596557579",
		headline = "REPORT UNAUTHORIZED\nSHOVELS",
		subtext = "& ESCAPE TUNNELS IMMEDIATELY",
		bgColor = Color3.fromRGB(236, 198, 52),
		accentColor = Color3.fromRGB(164, 24, 28),
	},
	NEW_E = {
		assetId = "rbxassetid://71248898201868",
		headline = "CLAP WITH 100%\nENTHUSIASM",
		subtext = "MANDATORY PARADE PRACTICE",
		bgColor = Color3.fromRGB(168, 28, 32),
		accentColor = Color3.fromRGB(248, 212, 72),
	},
	NEW_F = {
		assetId = "rbxassetid://133692509606176",
		headline = "WANTED\nBIG BAO",
		subtext = "CRIMES: UNAUTHORIZED WIFI\n& BAD JOKES",
		bgColor = Color3.fromRGB(232, 216, 186),
		accentColor = Color3.fromRGB(168, 26, 30),
	},
}

local FRAME_WOOD_COLOR = Color3.fromRGB(108, 22, 24)
local GOLD_TRIM_COLOR = Color3.fromRGB(224, 182, 56)
local CANVAS_COLOR = Color3.fromRGB(240, 234, 222)
local FLAG_BLUE = Color3.fromRGB(20, 68, 146)
local FLAG_WHITE = Color3.fromRGB(244, 240, 230)
local FLAG_CRIMSON = Color3.fromRGB(192, 24, 34)
local BANNER_CRIMSON = Color3.fromRGB(178, 24, 32)
local CREAM_TEXT = Color3.fromRGB(248, 240, 222)
local DARK_TEXT = Color3.fromRGB(36, 24, 24)

local Chapter1PostersBuilder = {}

Chapter1PostersBuilder.POSTER_ASSETS = POSTER_ASSETS

local function isLightColor(color: Color3): boolean
	local lum = 0.299 * color.R + 0.587 * color.G + 0.114 * color.B
	return lum > 0.55
end

local function attachProceduralFlagGui(canvas: Part)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "FlagSurfaceGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0.85
	gui.AlwaysOnTop = false
	gui.MaxDistance = 140
	gui.Parent = canvas

	local root = Instance.new("Frame")
	root.Name = "FlagRoot"
	root.Size = UDim2.fromScale(1, 1)
	root.BackgroundColor3 = FLAG_CRIMSON
	root.BorderSizePixel = 0
	root.Parent = gui

	local function addStripe(name: string, yPos: number, height: number, color: Color3)
		local stripe = Instance.new("Frame")
		stripe.Name = name
		stripe.Position = UDim2.fromScale(0, yPos)
		stripe.Size = UDim2.fromScale(1, height)
		stripe.BackgroundColor3 = color
		stripe.BorderSizePixel = 0
		stripe.Parent = root
	end

	addStripe("TopBlue", 0.0, 0.16, FLAG_BLUE)
	addStripe("TopWhite", 0.16, 0.04, FLAG_WHITE)
	addStripe("CenterCrimson", 0.20, 0.60, FLAG_CRIMSON)
	addStripe("BottomWhite", 0.80, 0.04, FLAG_WHITE)
	addStripe("BottomBlue", 0.84, 0.16, FLAG_BLUE)

	local medallion = Instance.new("Frame")
	medallion.Name = "StarMedallion"
	medallion.AnchorPoint = Vector2.new(0.5, 0.5)
	medallion.Position = UDim2.fromScale(0.34, 0.50)
	medallion.Size = UDim2.fromScale(0.48, 0.48)
	medallion.BackgroundColor3 = FLAG_WHITE
	medallion.BorderSizePixel = 0
	medallion.Parent = root

	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 1
	aspect.DominantAxis = Enum.DominantAxis.Height
	aspect.Parent = medallion

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = medallion

	local stroke = Instance.new("UIStroke")
	stroke.Color = GOLD_TRIM_COLOR
	stroke.Thickness = 4
	stroke.Parent = medallion

	local star = Instance.new("TextLabel")
	star.Name = "CenterStar"
	star.AnchorPoint = Vector2.new(0.5, 0.5)
	star.Position = UDim2.fromScale(0.5, 0.49)
	star.Size = UDim2.fromScale(0.86, 0.86)
	star.BackgroundTransparency = 1
	star.Text = "★"
	star.TextColor3 = FLAG_CRIMSON
	star.TextScaled = true
	star.Font = Enum.Font.GothamBlack
	star.Parent = medallion
end

local function attachFallbackPosterGui(canvas: Part, entry: PosterAssetEntry): SurfaceGui
	local gui = Instance.new("SurfaceGui")
	gui.Name = "FallbackPosterGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 48
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.LightInfluence = 0.85
	gui.AlwaysOnTop = false
	gui.MaxDistance = 120
	gui.Parent = canvas

	local lightBg = isLightColor(entry.bgColor)
	local mainTextColor = if lightBg then DARK_TEXT else CREAM_TEXT
	local starColor = if lightBg then entry.accentColor else GOLD_TRIM_COLOR

	local bg = Instance.new("Frame")
	bg.Name = "PosterBg"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = entry.bgColor
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local innerBorder = Instance.new("Frame")
	innerBorder.Name = "InnerBorder"
	innerBorder.AnchorPoint = Vector2.new(0.5, 0.5)
	innerBorder.Position = UDim2.fromScale(0.5, 0.5)
	innerBorder.Size = UDim2.fromScale(0.92, 0.92)
	innerBorder.BackgroundTransparency = 1
	innerBorder.Parent = bg

	local borderStroke = Instance.new("UIStroke")
	borderStroke.Color = entry.accentColor
	borderStroke.Thickness = 5
	borderStroke.Parent = innerBorder

	local star = Instance.new("TextLabel")
	star.Name = "TopStar"
	star.AnchorPoint = Vector2.new(0.5, 0)
	star.Position = UDim2.fromScale(0.5, 0.06)
	star.Size = UDim2.fromScale(0.28, 0.22)
	star.BackgroundTransparency = 1
	star.Text = "★"
	star.TextColor3 = starColor
	star.TextScaled = true
	star.Font = Enum.Font.GothamBlack
	star.Parent = innerBorder

	local headline = Instance.new("TextLabel")
	headline.Name = "Headline"
	headline.AnchorPoint = Vector2.new(0.5, 0.5)
	headline.Position = UDim2.fromScale(0.5, 0.48)
	headline.Size = UDim2.fromScale(0.88, 0.36)
	headline.BackgroundTransparency = 1
	headline.Text = entry.headline
	headline.TextColor3 = mainTextColor
	headline.TextScaled = true
	headline.TextWrapped = true
	headline.Font = Enum.Font.GothamBlack
	headline.Parent = innerBorder

	local banner = Instance.new("Frame")
	banner.Name = "SubtextBanner"
	banner.AnchorPoint = Vector2.new(0.5, 1)
	banner.Position = UDim2.fromScale(0.5, 0.94)
	banner.Size = UDim2.fromScale(0.92, 0.24)
	banner.BackgroundColor3 = entry.accentColor
	banner.BorderSizePixel = 0
	banner.Parent = innerBorder

	local subtextColor = if isLightColor(entry.accentColor) then DARK_TEXT else CREAM_TEXT
	local subtext = Instance.new("TextLabel")
	subtext.Name = "Subtext"
	subtext.Size = UDim2.fromScale(1, 1)
	subtext.BackgroundTransparency = 1
	subtext.Text = entry.subtext
	subtext.TextColor3 = subtextColor
	subtext.TextScaled = true
	subtext.TextWrapped = true
	subtext.Font = Enum.Font.GothamBold
	subtext.Parent = banner

	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0.06, 0)
	pad.PaddingRight = UDim.new(0.06, 0)
	pad.PaddingTop = UDim.new(0.08, 0)
	pad.PaddingBottom = UDim.new(0.08, 0)
	pad.Parent = subtext

	return gui
end

-- Creates a framed propaganda poster proud of the interior wall face.
-- `cframe` follows Chapter1Layout.Face*: local -Z (Front face) points into the room.
function Chapter1PostersBuilder.MakeFramedPoster(
	parent: Instance,
	name: string,
	cframe: CFrame,
	width: number,
	height: number,
	posterKey: string
): Model
	local entry = POSTER_ASSETS[posterKey] or POSTER_ASSETS.NEW_A
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local border = math.clamp(math.min(width, height) * 0.055, 0.16, 0.42)
	local goldBorder = border * 0.45

	-- Outer dark-red wooden frame backing (spans 0.01..0.09 studs proud of wall)
	GrayboxPrimitives.MakePart({
		name = "FrameOuter",
		cframe = cframe * CFrame.new(0, 0, 0.03),
		size = Vector3.new(width + border * 2, height + border * 2, 0.08),
		color = FRAME_WOOD_COLOR,
		material = Enum.Material.Wood,
		canCollide = false,
		castShadow = false,
		parent = model,
	})

	-- Inner gold trim molding (spans 0.05..0.10 studs proud of wall)
	GrayboxPrimitives.MakePart({
		name = "FrameGoldTrim",
		cframe = cframe * CFrame.new(0, 0, 0.005),
		size = Vector3.new(width + goldBorder * 2, height + goldBorder * 2, 0.05),
		color = GOLD_TRIM_COLOR,
		material = Enum.Material.Metal,
		canCollide = false,
		castShadow = false,
		parent = model,
	})

	-- Poster canvas (spans 0.08..0.13 studs proud; front face faces into room)
	local canvas = GrayboxPrimitives.MakePart({
		name = "PosterCanvas",
		cframe = cframe * CFrame.new(0, 0, -0.025),
		size = Vector3.new(width, height, 0.05),
		color = CANVAS_COLOR,
		material = Enum.Material.SmoothPlastic,
		canCollide = false,
		castShadow = false,
		parent = model,
	})

	if posterKey == "IMG4" and entry.assetId == "" then
		attachProceduralFlagGui(canvas)
	elseif entry.assetId ~= "" then
		local decal = Instance.new("Decal")
		decal.Name = "PosterDecal"
		decal.Face = Enum.NormalId.Front
		decal.Texture = entry.assetId
		decal.Parent = canvas
	else
		attachFallbackPosterGui(canvas, entry)
	end

	return model
end

-- Creates a hanging double-sided crimson propaganda pennant for upper balcony edges.
function Chapter1PostersBuilder.MakeHangingBanner(
	parent: Instance,
	name: string,
	cframe: CFrame,
	width: number,
	height: number
): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent

	local bodyHeight = height * 0.82
	local tailHeight = height - bodyHeight
	local bodyCenterY = height * 0.5 - bodyHeight * 0.5

	-- Top horizontal gold mounting rod and end finials
	GrayboxPrimitives.MakePart({
		name = "BannerRod",
		cframe = cframe * CFrame.new(0, height * 0.5 + 0.14, 0),
		size = Vector3.new(width + 0.6, 0.28, 0.28),
		color = GOLD_TRIM_COLOR,
		material = Enum.Material.Metal,
		canCollide = false,
		castShadow = false,
		parent = model,
	})
	for _, xSign in { -1, 1 } do
		local sideTag = if xSign < 0 then "L" else "R"
		GrayboxPrimitives.MakePart({
			name = `BannerFinial_{sideTag}`,
			cframe = cframe * CFrame.new(xSign * (width * 0.5 + 0.45), height * 0.5 + 0.14, 0),
			size = Vector3.new(0.42, 0.42, 0.42),
			color = GOLD_TRIM_COLOR,
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = model,
		})
		-- Horizontal dark-iron mounting brackets extending back into F2 balcony fascia (+Z)
		GrayboxPrimitives.MakePart({
			name = `BannerBracket_{sideTag}`,
			cframe = cframe * CFrame.new(xSign * (width * 0.38), height * 0.5 + 0.14, 0.45),
			size = Vector3.new(0.24, 0.24, 0.9),
			color = Color3.fromRGB(42, 46, 52),
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = model,
		})
		-- Vertical hanging chains/rods connecting BannerRod up to balcony railing base
		GrayboxPrimitives.MakePart({
			name = `BannerChain_{sideTag}`,
			cframe = cframe * CFrame.new(xSign * (width * 0.38), height * 0.5 + 0.59, 0.05),
			size = Vector3.new(0.18, 0.9, 0.18),
			color = Color3.fromRGB(54, 58, 64),
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = model,
		})
		GrayboxPrimitives.MakePart({
			name = `BannerClamp_{sideTag}`,
			cframe = cframe * CFrame.new(xSign * (width * 0.38), height * 0.5 + 1.04, 0.05),
			size = Vector3.new(0.38, 0.22, 0.38),
			color = Color3.fromRGB(42, 46, 52),
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = model,
		})
	end

	-- Main crimson fabric banner body
	local body = GrayboxPrimitives.MakePart({
		name = "BannerBody",
		cframe = cframe * CFrame.new(0, bodyCenterY, 0),
		size = Vector3.new(width, bodyHeight, 0.12),
		color = BANNER_CRIMSON,
		material = Enum.Material.Fabric,
		canCollide = false,
		castShadow = false,
		parent = model,
	})

	-- Left and right vertical gold edge trims (proud on both faces)
	for _, xSign in { -1, 1 } do
		GrayboxPrimitives.MakePart({
			name = `BannerGoldTrim_{if xSign < 0 then "L" else "R"}`,
			cframe = cframe * CFrame.new(xSign * (width * 0.5 - 0.12), bodyCenterY, 0),
			size = Vector3.new(0.24, bodyHeight, 0.16),
			color = GOLD_TRIM_COLOR,
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = model,
		})
	end

	-- Horizontal gold divider bar above pennant taper
	local tailTopY = height * 0.5 - bodyHeight
	GrayboxPrimitives.MakePart({
		name = "BannerBottomBar",
		cframe = cframe * CFrame.new(0, tailTopY, 0),
		size = Vector3.new(width, 0.24, 0.16),
		color = GOLD_TRIM_COLOR,
		material = Enum.Material.Metal,
		canCollide = false,
		castShadow = false,
		parent = model,
	})

	-- Stepped crimson + gold bottom pennant taper (stays inside [center.Y - height/2, center.Y + height/2])
	local taperSteps = {
		{ fracW = 0.82, fracH = 0.34, offsetY = 0.17 },
		{ fracW = 0.56, fracH = 0.33, offsetY = 0.505 },
		{ fracW = 0.26, fracH = 0.33, offsetY = 0.835 },
	}
	for i, step in taperSteps do
		GrayboxPrimitives.MakePart({
			name = `BannerTail_{i}`,
			cframe = cframe * CFrame.new(0, tailTopY - tailHeight * step.offsetY, 0),
			size = Vector3.new(width * step.fracW, tailHeight * step.fracH, 0.12),
			color = BANNER_CRIMSON,
			material = Enum.Material.Fabric,
			canCollide = false,
			castShadow = false,
			parent = model,
		})
		GrayboxPrimitives.MakePart({
			name = `BannerTailTrim_{i}`,
			cframe = cframe
				* CFrame.new(0, tailTopY - tailHeight * (step.offsetY + step.fracH * 0.5) + 0.06, 0),
			size = Vector3.new(width * step.fracW + 0.08, 0.12, 0.15),
			color = GOLD_TRIM_COLOR,
			material = Enum.Material.Metal,
			canCollide = false,
			castShadow = false,
			parent = model,
		})
	end

	-- Double-sided gold star & motto SurfaceGuis
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
		local gui = Instance.new("SurfaceGui")
		gui.Name = `BannerGui_{face.Name}`
		gui.Face = face
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 32
		gui.LightInfluence = 0.85
		gui.AlwaysOnTop = false
		gui.MaxDistance = 140
		gui.Parent = body

		local star = Instance.new("TextLabel")
		star.Name = "BannerStar"
		star.AnchorPoint = Vector2.new(0.5, 0)
		star.Position = UDim2.fromScale(0.5, 0.10)
		star.Size = UDim2.fromScale(0.70, 0.30)
		star.BackgroundTransparency = 1
		star.Text = "★"
		star.TextColor3 = GOLD_TRIM_COLOR
		star.TextScaled = true
		star.Font = Enum.Font.GothamBlack
		star.Parent = gui

		local motto = Instance.new("TextLabel")
		motto.Name = "BannerMotto"
		motto.AnchorPoint = Vector2.new(0.5, 0.5)
		motto.Position = UDim2.fromScale(0.5, 0.64)
		motto.Size = UDim2.fromScale(0.76, 0.44)
		motto.BackgroundTransparency = 1
		motto.Text = "GLORY\nTO\nBIG KIM"
		motto.TextColor3 = CREAM_TEXT
		motto.TextScaled = true
		motto.TextWrapped = true
		motto.Font = Enum.Font.GothamBlack
		motto.Parent = gui
	end

	return model
end

function Chapter1PostersBuilder.Build(parent: Instance): Folder
	local root = Instance.new("Folder")
	root.Name = "Chapter1Posters"
	root.Parent = parent

	local makePoster = Chapter1PostersBuilder.MakeFramedPoster
	local makeBanner = Chapter1PostersBuilder.MakeHangingBanner
	local facePlusZ = Chapter1Layout.FacePlusZ
	local faceMinusZ = Chapter1Layout.FaceMinusZ
	local facePlusX = Chapter1Layout.FacePlusX
	local faceMinusX = Chapter1Layout.FaceMinusX

	-- A. Opening Village & Spawn / Ambient Cells
	local openingAndCells = Instance.new("Model")
	openingAndCells.Name = "OpeningAndCells"
	openingAndCells.Parent = root

	local villageAnchors = Chapter1Layout.VILLAGE_POSTER_ANCHORS
	makePoster(openingAndCells, "OP-1", faceMinusX(villageAnchors.OP1), 4.0, 5.4, "IMG2")
	makePoster(openingAndCells, "OP-2", facePlusZ(villageAnchors.OP2), 3.6, 4.4, "NEW_B")
	makePoster(openingAndCells, "OP-3", facePlusZ(villageAnchors.OP3), 3.4, 4.4, "NEW_F")
	makePoster(
		openingAndCells,
		"CELL-1",
		faceMinusZ(Vector3.new(-28.0, 7.6, 24.92)),
		4.0,
		5.2,
		"NEW_A"
	)
	makePoster(
		openingAndCells,
		"CELL-AMB_02",
		faceMinusZ(Vector3.new(-17.5, 7.2, 24.92)),
		3.6,
		5.2,
		"IMG2"
	)
	makePoster(
		openingAndCells,
		"CELL-AMB_08",
		facePlusX(Vector3.new(-64.92, 7.2, -32.5)),
		3.6,
		5.2,
		"NEW_B"
	)
	makePoster(
		openingAndCells,
		"CELL-AMB_15",
		faceMinusZ(Vector3.new(-2.5, 29.2, 24.92)),
		3.6,
		5.2,
		"IMG2"
	)
	makePoster(
		openingAndCells,
		"CELL-AMB_20",
		facePlusX(Vector3.new(-64.92, 29.2, -32.5)),
		3.6,
		5.2,
		"NEW_B"
	)

	-- B. 2-Story Cellblock Hall (no lower-wall posters on South Z=10 or West X=-50 door slide walls)
	local cellblock = Instance.new("Model")
	cellblock.Name = "Cellblock"
	cellblock.Parent = root

	-- North Wall (interior face Z = -110.0)
	makePoster(cellblock, "CB-N1", facePlusZ(Vector3.new(28.0, 10.0, -109.92)), 16.0, 8.0, "NEW_C")
	makePoster(cellblock, "CB-N2", facePlusZ(Vector3.new(8.0, 9.5, -109.92)), 7.5, 10.0, "IMG1")
	makePoster(cellblock, "CB-N3", facePlusZ(Vector3.new(48.0, 9.5, -109.92)), 7.0, 10.2, "IMG2")
	makePoster(cellblock, "CB-N4", facePlusZ(Vector3.new(-42.0, 9.5, -109.92)), 8.0, 6.0, "IMG3")
	makePoster(cellblock, "CB-N5", facePlusZ(Vector3.new(-6.0, 31.5, -109.92)), 7.5, 10.0, "IMG1")
	makePoster(cellblock, "CB-N6", facePlusZ(Vector3.new(58.0, 31.5, -109.92)), 7.0, 10.2, "IMG2")

	-- East Wall (interior face X = 70.0)
	makePoster(cellblock, "CB-E1", faceMinusX(Vector3.new(69.92, 31.5, -60.0)), 18.0, 9.0, "IMG4")
	makePoster(cellblock, "CB-E2", faceMinusX(Vector3.new(69.92, 8.5, -82.0)), 7.5, 10.0, "IMG1")
	makePoster(cellblock, "CB-E3", faceMinusX(Vector3.new(69.92, 8.5, -42.0)), 7.5, 10.0, "NEW_D")
	makePoster(cellblock, "CB-E4", faceMinusX(Vector3.new(69.92, 8.5, -98.0)), 5.5, 8.0, "IMG2")
	makePoster(cellblock, "CB-E5", faceMinusX(Vector3.new(69.92, 31.5, -41.0)), 5.5, 8.0, "NEW_E")
	makePoster(cellblock, "CB-E6", faceMinusX(Vector3.new(69.92, 31.0, -88.0)), 8.0, 6.0, "IMG3")

	-- 4 Atrium Pillars (±Z faces) — Wanted: Big Bao flyers
	local pillars = {
		{ id = "CB-P1", x = -10.0, zCenter = -34.0 },
		{ id = "CB-P2", x = 28.0, zCenter = -34.0 },
		{ id = "CB-P3", x = -10.0, zCenter = -76.0 },
		{ id = "CB-P4", x = 28.0, zCenter = -76.0 },
	}
	for _, p in pillars do
		makePoster(
			cellblock,
			p.id,
			facePlusZ(Vector3.new(p.x, 6.5, p.zCenter + 2.08)),
			3.0,
			4.0,
			"NEW_F"
		)
		makePoster(
			cellblock,
			`{p.id}_Back`,
			faceMinusZ(Vector3.new(p.x, 6.5, p.zCenter - 2.08)),
			3.0,
			4.0,
			"NEW_F"
		)
	end

	-- F2 North Balcony hanging crimson pennant banners
	makeBanner(cellblock, "CB-BAN1", facePlusZ(Vector3.new(-10.0, 17.5, -93.9)), 4.0, 8.0)
	makeBanner(cellblock, "CB-BAN2", facePlusZ(Vector3.new(28.0, 17.5, -93.9)), 4.0, 8.0)

	-- C. Floor 2 Control Room
	local controlRoom = Instance.new("Model")
	controlRoom.Name = "ControlRoom"
	controlRoom.Parent = root

	makePoster(controlRoom, "CR-1", facePlusZ(Vector3.new(14.5, 30.5, -136.92)), 5.5, 8.0, "IMG2")
	makePoster(controlRoom, "CR-2", facePlusZ(Vector3.new(41.5, 30.5, -136.92)), 5.5, 8.0, "NEW_B")
	makePoster(controlRoom, "CR-3", facePlusX(Vector3.new(10.08, 31.0, -124.0)), 12.0, 6.0, "IMG4")
	makePoster(controlRoom, "CR-4", faceMinusX(Vector3.new(45.92, 31.0, -124.0)), 8.0, 6.0, "IMG3")

	-- D. Security Office & Roll-Up Garage
	local securityAndGarage = Instance.new("Model")
	securityAndGarage.Name = "SecurityAndGarage"
	securityAndGarage.Parent = root

	makePoster(
		securityAndGarage,
		"SO-1",
		faceMinusZ(Vector3.new(118.0, 8.5, -40.08)),
		12.0,
		6.0,
		"IMG4"
	)
	makePoster(
		securityAndGarage,
		"SO-2",
		faceMinusZ(Vector3.new(103.0, 7.5, -40.08)),
		5.4,
		7.2,
		"IMG1"
	)
	makePoster(
		securityAndGarage,
		"SO-3",
		facePlusZ(Vector3.new(103.0, 7.5, -91.92)),
		5.0,
		7.2,
		"IMG2"
	)
	makePoster(
		securityAndGarage,
		"SO-4",
		facePlusZ(Vector3.new(129.0, 7.5, -91.92)),
		5.4,
		7.2,
		"NEW_D"
	)

	makePoster(
		securityAndGarage,
		"GR-1",
		faceMinusX(Vector3.new(184.92, 8.0, -80.5)),
		7.5,
		10.0,
		"IMG1"
	)
	makePoster(
		securityAndGarage,
		"GR-2",
		faceMinusX(Vector3.new(184.92, 8.0, -51.5)),
		7.5,
		10.0,
		"IMG1"
	)
	makePoster(
		securityAndGarage,
		"GR-3",
		facePlusZ(Vector3.new(165.0, 9.5, -85.92)),
		14.0,
		7.0,
		"IMG4"
	)
	makePoster(
		securityAndGarage,
		"GR-4",
		faceMinusZ(Vector3.new(165.0, 9.5, -46.08)),
		14.0,
		7.0,
		"IMG4"
	)

	-- E. Maintenance & Dig Room
	local maintenance = Instance.new("Model")
	maintenance.Name = "Maintenance"
	maintenance.Parent = root

	makePoster(maintenance, "MT-1", faceMinusX(Vector3.new(135.92, 8.5, -104.0)), 5.2, 7.5, "IMG2")
	makePoster(maintenance, "MT-2", faceMinusX(Vector3.new(135.92, 8.5, -120.0)), 7.2, 5.4, "IMG3")
	makePoster(maintenance, "MT-3", facePlusZ(Vector3.new(103.5, 8.0, -131.92)), 5.4, 7.2, "NEW_D")
	makePoster(maintenance, "MT-4", facePlusZ(Vector3.new(128.5, 8.0, -131.92)), 5.4, 7.2, "IMG1")

	return root
end

return table.freeze(Chapter1PostersBuilder)
