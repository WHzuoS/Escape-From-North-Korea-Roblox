--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))

type DecorPartEntry = {
	part: BasePart,
	relativeCFrame: CFrame,
	originalTransparency: number,
	originalColor: Color3,
	isWarningTrim: boolean,
}

type MovingPlatformEntry = {
	part: BasePart,
	originalCFrame: CFrame,
	originalTransparency: number,
	originalColor: Color3,
	decorParts: { DecorPartEntry },
	warningLabels: { TextLabel },
	warningBanners: { Frame },
	phase: string,
	phaseOffset: number,
}

type SewageScrollTrack = {
	sewage: BasePart,
	scrollingFrame: Frame,
}

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local APPLIED_ATTR = "SewerContrastApplied"
local SEWAGE_DECOR_NAME = "SewerHazardDecor"
local PLATFORM_DECOR_NAME = "SewerPlatformDecor"
local MAX_GAP_STUDS = 10

-- Moving raft cycle timing (seconds): generous, fair, and readable.
local CYCLE_DURATION = 7.0
local SAFE_END = 3.0
local WARNING_END = 4.5
local SINK_END = 5.1
local HOLD_END = 6.0

local BOB_AMPLITUDE = 0.2
local BOB_FREQUENCY = 2.1
local WARNING_DIP = -0.32
local WARNING_TREMOR_Y = 0.08
local WARNING_TREMOR_X = 0.09
local SUBMERGED_OFFSET = -2.55
local WARNING_SHIMMER_MAX = 0.28
local SUBMERGED_TRANSPARENCY = 0.42

local SEWAGE_SCROLL_SPEED = 0.14

-- High-contrast accessible palettes (clear luminance separation even in grayscale)
local SEWAGE_BAND_DARK = Color3.fromRGB(20, 28, 18)
local SEWAGE_BAND_LIGHT = Color3.fromRGB(224, 248, 178)
local SEWAGE_GLYPH_DARK = Color3.fromRGB(16, 22, 16)
local SEWAGE_GLYPH_LIGHT = Color3.fromRGB(244, 255, 224)

local STATIC_CAP_COLOR = Color3.fromRGB(226, 219, 200)
local STATIC_TREAD_COLOR = Color3.fromRGB(52, 46, 38)
local RAIL_OUTER_COLOR = Color3.fromRGB(24, 26, 30)
local STATIC_RAIL_LIP_COLOR = Color3.fromRGB(248, 248, 242)

local MOVING_CAP_COLOR = Color3.fromRGB(246, 222, 134)
local MOVING_RAIL_LIP_COLOR = Color3.fromRGB(255, 198, 56)
local MOVING_FLASH_BRIGHT = Color3.fromRGB(255, 252, 232)
local MOVING_FLASH_DARK = Color3.fromRGB(32, 24, 20)
local MOVING_BADGE_BG = Color3.fromRGB(26, 24, 20)

local SewerDebrisTuning = {}

local movingPlatforms: { [BasePart]: MovingPlatformEntry } = {}
local sewageScrollTracks: { [BasePart]: SewageScrollTrack } = {}

local function matchesChapter1(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_NAME
end

local function isMovingDebrisPlatform(instance: BasePart): boolean
	return instance:GetAttribute(Tags.Attributes.Moving) == true
end

local function easeInOutQuad(t: number): number
	local clamped = math.clamp(t, 0, 1)
	if clamped < 0.5 then
		return 2 * clamped * clamped
	end
	return 1 - ((-2 * clamped + 2) ^ 2) / 2
end

local function easeOutQuad(t: number): number
	local clamped = math.clamp(t, 0, 1)
	return 1 - (1 - clamped) * (1 - clamped)
end

local function makeDecorPart(
	parent: Instance,
	name: string,
	cframe: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	transparency: number?
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.CFrame = cframe
	part.Size = size
	part.Color = color
	part.Material = material
	part.Transparency = transparency or 0
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function decorateSewage(sewage: BasePart)
	if
		sewage:GetAttribute(APPLIED_ATTR) == true
		or sewage:FindFirstChild(SEWAGE_DECOR_NAME) ~= nil
	then
		return
	end
	sewage:SetAttribute(APPLIED_ATTR, true)

	local decor = Instance.new("Folder")
	decor.Name = SEWAGE_DECOR_NAME
	decor.Parent = sewage

	local topSurfaceOffset = sewage.Size.Y * 0.5 + 0.04
	local surfacePlate = makeDecorPart(
		decor,
		"SewageSurfaceOverlay",
		sewage.CFrame * CFrame.new(0, topSurfaceOffset, 0),
		Vector3.new(sewage.Size.X, 0.06, sewage.Size.Z),
		SEWAGE_BAND_LIGHT,
		Enum.Material.SmoothPlastic,
		1
	)

	-- High-contrast tiling chevron SurfaceGui readable in grayscale without relying on hue.
	local gui = Instance.new("SurfaceGui")
	gui.Name = "SewageChevronGui"
	gui.Face = Enum.NormalId.Top
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 12
	gui.LightInfluence = 0.15
	gui.AlwaysOnTop = false
	gui.Parent = surfacePlate

	local clip = Instance.new("Frame")
	clip.Name = "Clip"
	clip.Size = UDim2.fromScale(1, 1)
	clip.BackgroundTransparency = 1
	clip.ClipsDescendants = true
	clip.BorderSizePixel = 0
	clip.Parent = gui

	-- Double-height scrolling track for seamless looping chevron bands.
	local bandCountPerHalf = 10
	local totalBands = bandCountPerHalf * 2
	local track = Instance.new("Frame")
	track.Name = "ChevronTrack"
	track.Size = UDim2.fromScale(1, 2)
	track.Position = UDim2.fromScale(0, 0)
	track.BackgroundTransparency = 1
	track.BorderSizePixel = 0
	track.Parent = clip

	for i = 1, totalBands do
		local isLight = (i % 2 == 1)
		local band = Instance.new("Frame")
		band.Name = `ChevronBand_{i}`
		band.Size = UDim2.fromScale(1, 1 / totalBands)
		band.Position = UDim2.fromScale(0, (i - 1) / totalBands)
		band.BackgroundColor3 = if isLight then SEWAGE_BAND_LIGHT else SEWAGE_BAND_DARK
		band.BackgroundTransparency = if isLight then 0.3 else 0.18
		band.BorderSizePixel = 0
		band.Parent = track

		local label = Instance.new("TextLabel")
		label.Name = "ChevronGlyphs"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = if isLight then "▼  ▲  ▼  ▲  ▼" else "▲  HAZARD  ▲  HAZARD  ▲"
		label.TextColor3 = if isLight then SEWAGE_GLYPH_DARK else SEWAGE_GLYPH_LIGHT
		label.TextTransparency = 0.1
		label.TextScaled = true
		label.Font = Enum.Font.GothamBlack
		label.Parent = band
	end

	sewageScrollTracks[sewage] = {
		sewage = sewage,
		scrollingFrame = track,
	}

	-- Crisp high-contrast warning border strips along the long edges of the sewage basin.
	for _, xSign in { -1, 1 } do
		makeDecorPart(
			decor,
			if xSign < 0 then "SewageEdge_MinusX" else "SewageEdge_PlusX",
			sewage.CFrame * CFrame.new(xSign * (sewage.Size.X * 0.5 - 0.35), topSurfaceOffset, 0),
			Vector3.new(0.45, 0.08, sewage.Size.Z),
			SEWAGE_BAND_DARK,
			Enum.Material.SmoothPlastic,
			0.1
		)
	end

	-- Rising animated toxic bubbles (large popping puffs + small fizz)
	local largeBubbles = Instance.new("ParticleEmitter")
	largeBubbles.Name = "ToxicBubblesLarge"
	largeBubbles.EmissionDirection = Enum.NormalId.Top
	largeBubbles.Rate = 28
	largeBubbles.Lifetime = NumberRange.new(1.0, 2.0)
	largeBubbles.Speed = NumberRange.new(1.6, 3.2)
	largeBubbles.SpreadAngle = Vector2.new(14, 14)
	largeBubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.3),
		NumberSequenceKeypoint.new(0.75, 0.95),
		NumberSequenceKeypoint.new(1, 0),
	})
	largeBubbles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(0.7, 0.3),
		NumberSequenceKeypoint.new(1, 1),
	})
	largeBubbles.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Color3.fromRGB(238, 255, 212)),
		ColorSequenceKeypoint.new(1, Color3.fromRGB(165, 232, 130)),
	})
	largeBubbles.LightEmission = 0.55
	largeBubbles.Parent = surfacePlate

	local smallBubbles = Instance.new("ParticleEmitter")
	smallBubbles.Name = "ToxicBubblesSmall"
	smallBubbles.EmissionDirection = Enum.NormalId.Top
	smallBubbles.Rate = 40
	smallBubbles.Lifetime = NumberRange.new(0.6, 1.3)
	smallBubbles.Speed = NumberRange.new(2.2, 4.4)
	smallBubbles.SpreadAngle = Vector2.new(20, 20)
	smallBubbles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.14),
		NumberSequenceKeypoint.new(0.65, 0.32),
		NumberSequenceKeypoint.new(1, 0),
	})
	smallBubbles.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(0.8, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	smallBubbles.Color = ColorSequence.new(Color3.fromRGB(248, 255, 238))
	smallBubbles.LightEmission = 0.65
	smallBubbles.Parent = surfacePlate
end

local function createRailDecor(
	decor: Folder,
	platformCFrame: CFrame,
	name: string,
	localOffset: Vector3,
	outerSize: Vector3,
	lipSize: Vector3,
	lipColor: Color3,
	isMoving: boolean,
	decorParts: { DecorPartEntry }
)
	local outerPart = makeDecorPart(
		decor,
		`{name}_Outer`,
		platformCFrame * CFrame.new(localOffset),
		outerSize,
		RAIL_OUTER_COLOR,
		Enum.Material.SmoothPlastic,
		0
	)
	local lipPart = makeDecorPart(
		decor,
		`{name}_Lip`,
		platformCFrame * CFrame.new(localOffset + Vector3.new(0, outerSize.Y * 0.5 + 0.03, 0)),
		lipSize,
		lipColor,
		if isMoving then Enum.Material.Neon else Enum.Material.SmoothPlastic,
		0
	)

	table.insert(decorParts, {
		part = outerPart,
		relativeCFrame = platformCFrame:ToObjectSpace(outerPart.CFrame),
		originalTransparency = outerPart.Transparency,
		originalColor = outerPart.Color,
		isWarningTrim = false,
	})
	table.insert(decorParts, {
		part = lipPart,
		relativeCFrame = platformCFrame:ToObjectSpace(lipPart.CFrame),
		originalTransparency = lipPart.Transparency,
		originalColor = lipPart.Color,
		isWarningTrim = isMoving,
	})
end

local function decoratePlatform(platform: BasePart)
	local isMoving = isMovingDebrisPlatform(platform)
	if
		platform:GetAttribute(APPLIED_ATTR) == true
		or platform:FindFirstChild(PLATFORM_DECOR_NAME) ~= nil
	then
		return
	end
	platform:SetAttribute(APPLIED_ATTR, true)

	local decor = Instance.new("Folder")
	decor.Name = PLATFORM_DECOR_NAME
	decor.Parent = platform

	local baseCFrame = platform.CFrame
	local size = platform.Size
	local topLocalY = size.Y * 0.5

	local decorParts: { DecorPartEntry } = {}
	local warningLabels: { TextLabel } = {}
	local warningBanners: { Frame } = {}

	-- High-contrast top cap plate (non-colliding so landing collision stays completely flat & snag-free).
	local capSize = Vector3.new(math.max(1, size.X - 0.55), 0.06, math.max(1, size.Z - 0.55))
	local capColor = if isMoving then MOVING_CAP_COLOR else STATIC_CAP_COLOR
	local capPart = makeDecorPart(
		decor,
		"TopCapPlate",
		baseCFrame * CFrame.new(0, topLocalY + 0.03, 0),
		capSize,
		capColor,
		Enum.Material.SmoothPlastic,
		0
	)
	table.insert(decorParts, {
		part = capPart,
		relativeCFrame = baseCFrame:ToObjectSpace(capPart.CFrame),
		originalTransparency = capPart.Transparency,
		originalColor = capPart.Color,
		isWarningTrim = isMoving,
	})

	-- Top surface visual pattern (grip treads for static, bold warning badge for moving rafts).
	local topGui = Instance.new("SurfaceGui")
	topGui.Name = "PlatformTopGui"
	topGui.Face = Enum.NormalId.Top
	topGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	topGui.PixelsPerStud = 24
	topGui.LightInfluence = 0.2
	topGui.AlwaysOnTop = false
	topGui.Parent = capPart

	if not isMoving then
		for i = 1, 4 do
			local tread = Instance.new("Frame")
			tread.Name = `GripTread_{i}`
			tread.Size = UDim2.fromScale(0.84, 0.09)
			tread.Position = UDim2.fromScale(0.08, 0.1 + (i - 1) * 0.23)
			tread.BackgroundColor3 = STATIC_TREAD_COLOR
			tread.BackgroundTransparency = 0.18
			tread.BorderSizePixel = 0
			tread.Parent = topGui
		end
	else
		local topBanner = Instance.new("Frame")
		topBanner.Name = "SinkWarningBanner"
		topBanner.Size = UDim2.fromScale(0.88, 0.72)
		topBanner.Position = UDim2.fromScale(0.06, 0.14)
		topBanner.BackgroundColor3 = MOVING_BADGE_BG
		topBanner.BackgroundTransparency = 0.25
		topBanner.BorderSizePixel = 2
		topBanner.BorderColor3 = MOVING_RAIL_LIP_COLOR
		topBanner.Parent = topGui

		local topLabel = Instance.new("TextLabel")
		topLabel.Name = "WarningGlyph"
		topLabel.Size = UDim2.fromScale(1, 1)
		topLabel.BackgroundTransparency = 1
		topLabel.Text = "◆"
		topLabel.TextColor3 = MOVING_FLASH_BRIGHT
		topLabel.TextScaled = true
		topLabel.Font = Enum.Font.GothamBlack
		topLabel.Parent = topBanner

		table.insert(warningBanners, topBanner)
		table.insert(warningLabels, topLabel)

		-- Side warning strips on all 4 vertical faces so the sink cue reads from any angle.
		local sideFacePart = makeDecorPart(
			decor,
			"SideWarningStrip",
			baseCFrame,
			Vector3.new(size.X + 0.06, math.max(0.7, size.Y - 0.1), size.Z + 0.06),
			RAIL_OUTER_COLOR,
			Enum.Material.SmoothPlastic,
			1
		)
		table.insert(decorParts, {
			part = sideFacePart,
			relativeCFrame = baseCFrame:ToObjectSpace(sideFacePart.CFrame),
			originalTransparency = sideFacePart.Transparency,
			originalColor = sideFacePart.Color,
			isWarningTrim = false,
		})

		for _, face in
			{
				Enum.NormalId.Front,
				Enum.NormalId.Back,
				Enum.NormalId.Left,
				Enum.NormalId.Right,
			}
		do
			local sideGui = Instance.new("SurfaceGui")
			sideGui.Name = `SideWarning_{face.Name}`
			sideGui.Face = face
			sideGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			sideGui.PixelsPerStud = 24
			sideGui.LightInfluence = 0.1
			sideGui.Parent = sideFacePart

			local sideBanner = Instance.new("Frame")
			sideBanner.Size = UDim2.fromScale(1, 1)
			sideBanner.BackgroundColor3 = MOVING_BADGE_BG
			sideBanner.BackgroundTransparency = 0.15
			sideBanner.BorderSizePixel = 0
			sideBanner.Parent = sideGui

			local sideLabel = Instance.new("TextLabel")
			sideLabel.Size = UDim2.fromScale(1, 1)
			sideLabel.BackgroundTransparency = 1
			sideLabel.Text = "◆  ◆  ◆"
			sideLabel.TextColor3 = MOVING_RAIL_LIP_COLOR
			sideLabel.TextScaled = true
			sideLabel.Font = Enum.Font.GothamBlack
			sideLabel.Parent = sideBanner

			table.insert(warningBanners, sideBanner)
			table.insert(warningLabels, sideLabel)
		end
	end

	-- Crisp raised edge trim rails wrapping all four sides (CanCollide = false, zero snagging).
	local railHeight = 0.24
	local railOuterThickness = 0.26
	local railLipThickness = 0.16
	local railCenterLocalY = topLocalY + railHeight * 0.5 - 0.08
	local lipColor = if isMoving then MOVING_RAIL_LIP_COLOR else STATIC_RAIL_LIP_COLOR

	for _, xSign in { -1, 1 } do
		local name = if xSign < 0 then "TrimRail_MinusX" else "TrimRail_PlusX"
		createRailDecor(
			decor,
			baseCFrame,
			name,
			Vector3.new(xSign * (size.X * 0.5 - railOuterThickness * 0.5), railCenterLocalY, 0),
			Vector3.new(railOuterThickness, railHeight, size.Z),
			Vector3.new(railLipThickness, 0.07, size.Z),
			lipColor,
			isMoving,
			decorParts
		)
	end

	for _, zSign in { -1, 1 } do
		local name = if zSign < 0 then "TrimRail_MinusZ" else "TrimRail_PlusZ"
		createRailDecor(
			decor,
			baseCFrame,
			name,
			Vector3.new(0, railCenterLocalY, zSign * (size.Z * 0.5 - railOuterThickness * 0.5)),
			Vector3.new(size.X, railHeight, railOuterThickness),
			Vector3.new(size.X, 0.07, railLipThickness),
			lipColor,
			isMoving,
			decorParts
		)
	end

	if isMoving then
		local phaseAttr = platform:GetAttribute(Tags.Attributes.Phase)
		local phaseOffset = if type(phaseAttr) == "number" then phaseAttr else 0
		movingPlatforms[platform] = {
			part = platform,
			originalCFrame = baseCFrame,
			originalTransparency = platform.Transparency,
			originalColor = platform.Color,
			decorParts = decorParts,
			warningLabels = warningLabels,
			warningBanners = warningBanners,
			phase = "Safe",
			phaseOffset = phaseOffset,
		}
	end
end

local function applyMovingPlatformVisuals(
	entry: MovingPlatformEntry,
	offset: Vector3,
	transparency: number,
	phase: string,
	flashOn: boolean
)
	local targetCFrame = entry.originalCFrame + offset
	entry.part.CFrame = targetCFrame
	entry.part.Transparency = transparency
	entry.part.CanCollide = true
	entry.phase = phase

	for _, decorItem in entry.decorParts do
		if decorItem.part.Parent == nil then
			continue
		end
		decorItem.part.CFrame = targetCFrame * decorItem.relativeCFrame
		decorItem.part.Transparency = math.max(decorItem.originalTransparency, transparency)

		if decorItem.isWarningTrim then
			if phase == "Warning" then
				decorItem.part.Color = if flashOn then MOVING_FLASH_BRIGHT else MOVING_FLASH_DARK
			elseif phase == "Sinking" or phase == "Submerged" then
				decorItem.part.Color = if flashOn then MOVING_RAIL_LIP_COLOR else MOVING_FLASH_DARK
			else
				decorItem.part.Color = decorItem.originalColor
			end
		end
	end

	local labelText = "◆"
	local sideText = "◆  ◆  ◆"
	local labelColor = MOVING_FLASH_BRIGHT
	local bannerBg = MOVING_BADGE_BG
	local bannerTransparency = 0.35

	if phase == "Warning" then
		labelText = "▼"
		sideText = "▼  SINK  ▼"
		if flashOn then
			labelColor = MOVING_FLASH_DARK
			bannerBg = MOVING_FLASH_BRIGHT
			bannerTransparency = 0.05
		else
			labelColor = MOVING_RAIL_LIP_COLOR
			bannerBg = MOVING_BADGE_BG
			bannerTransparency = 0.1
		end
	elseif phase == "Sinking" or phase == "Submerged" then
		labelText = "▼"
		sideText = "▼  ▼  ▼"
		labelColor = if flashOn then MOVING_FLASH_BRIGHT else MOVING_RAIL_LIP_COLOR
		bannerBg = MOVING_FLASH_DARK
		bannerTransparency = 0.15
	elseif phase == "Rising" then
		labelText = "▲"
		sideText = "▲  ▲  ▲"
		labelColor = MOVING_FLASH_BRIGHT
		bannerBg = MOVING_BADGE_BG
		bannerTransparency = 0.25
	end

	for index, label in entry.warningLabels do
		if label.Parent == nil then
			continue
		end
		label.Text = if index == 1 then labelText else sideText
		label.TextColor3 = labelColor
	end
	for _, banner in entry.warningBanners do
		if banner.Parent == nil then
			continue
		end
		banner.BackgroundColor3 = bannerBg
		banner.BackgroundTransparency = bannerTransparency
	end
end

local function computeHorizontalBoxGap(a: BasePart, b: BasePart): number
	local dx = math.max(0, math.abs(a.Position.X - b.Position.X) - (a.Size.X + b.Size.X) * 0.5)
	local dz = math.max(0, math.abs(a.Position.Z - b.Position.Z) - (a.Size.Z + b.Size.Z) * 0.5)
	return math.sqrt(dx * dx + dz * dz)
end

local function findSewerLandmark(name: string): BasePart?
	for _, desc in Workspace:GetDescendants() do
		if desc.Name == name and desc:IsA("BasePart") then
			return desc
		end
	end
	return nil
end

function SewerDebrisTuning.ApplyVisualContrast()
	for _, inst in CollectionService:GetTagged(Tags.Names.HazardVolume) do
		if
			inst:IsA("BasePart")
			and inst:GetAttribute(Tags.Attributes.Kind) == Tags.HazardKinds.Sewage
			and matchesChapter1(inst)
		then
			decorateSewage(inst)
		end
	end

	for _, inst in CollectionService:GetTagged(Tags.Names.DebrisPlatform) do
		if inst:IsA("BasePart") and matchesChapter1(inst) then
			decoratePlatform(inst)
		end
	end
end

function SewerDebrisTuning.UpdateMovingPlatforms(elapsed: number)
	local safeElapsed = math.max(0, elapsed)

	for platform, entry in movingPlatforms do
		if platform.Parent == nil then
			movingPlatforms[platform] = nil
			continue
		end

		local localElapsed = safeElapsed + entry.phaseOffset
		local cycleTime = localElapsed % CYCLE_DURATION

		local yOffset = 0
		local xOffset = 0
		local transparency = 0
		local phase = "Safe"
		local flashOn = false

		if cycleTime < SAFE_END then
			-- Calm, readable floating bob while safe.
			phase = "Safe"
			yOffset = math.sin(localElapsed * BOB_FREQUENCY) * BOB_AMPLITUDE
			transparency = 0
			flashOn = false
		elseif cycleTime < WARNING_END then
			-- Clear sink warning: gentle dip + tremor + flashing ▼ + shimmer.
			phase = "Warning"
			local t = (cycleTime - SAFE_END) / (WARNING_END - SAFE_END)
			yOffset = WARNING_DIP * easeOutQuad(t) + math.sin(t * math.pi * 10) * WARNING_TREMOR_Y
			xOffset = math.sin(t * math.pi * 14) * WARNING_TREMOR_X
			local pulse = 0.5 + 0.5 * math.sin(t * math.pi * 10)
			transparency = pulse * WARNING_SHIMMER_MAX
			flashOn = (math.floor(t * 8) % 2) == 0
		elseif cycleTime < SINK_END then
			-- Smoothly dip downward into sewage (never instantly vanish).
			phase = "Sinking"
			local t = (cycleTime - WARNING_END) / (SINK_END - WARNING_END)
			local eased = easeInOutQuad(t)
			yOffset = WARNING_DIP + (SUBMERGED_OFFSET - WARNING_DIP) * eased
			transparency = WARNING_SHIMMER_MAX
				+ (SUBMERGED_TRANSPARENCY - WARNING_SHIMMER_MAX) * eased
			flashOn = (math.floor(cycleTime * 10) % 2) == 0
		elseif cycleTime < HOLD_END then
			-- Brief submerged hold with subtle ripple bob while still visible underneath.
			phase = "Submerged"
			local t = (cycleTime - SINK_END) / (HOLD_END - SINK_END)
			yOffset = SUBMERGED_OFFSET + math.sin(t * math.pi * 2) * 0.08
			transparency = SUBMERGED_TRANSPARENCY
			flashOn = (math.floor(cycleTime * 8) % 2) == 0
		else
			-- Smooth rise back to resting height.
			phase = "Rising"
			local t = (cycleTime - HOLD_END) / (CYCLE_DURATION - HOLD_END)
			local eased = easeOutQuad(t)
			yOffset = SUBMERGED_OFFSET * (1 - eased)
			transparency = SUBMERGED_TRANSPARENCY * (1 - eased)
			flashOn = false
		end

		local offset = Vector3.new(xOffset, yOffset, 0)
		applyMovingPlatformVisuals(entry, offset, transparency, phase, flashOn)
	end

	-- Scroll sewage warning chevron surface slowly so the toxic surface feels alive.
	local scrollProgress = (safeElapsed * SEWAGE_SCROLL_SPEED) % 1
	for sewage, trackInfo in sewageScrollTracks do
		if sewage.Parent == nil or trackInfo.scrollingFrame.Parent == nil then
			sewageScrollTracks[sewage] = nil
			continue
		end
		trackInfo.scrollingFrame.Position = UDim2.fromScale(0, -scrollProgress)
	end
end

function SewerDebrisTuning.Reset()
	for platform, entry in movingPlatforms do
		if platform.Parent == nil then
			movingPlatforms[platform] = nil
			continue
		end
		entry.part.Color = entry.originalColor
		applyMovingPlatformVisuals(entry, Vector3.zero, entry.originalTransparency, "Safe", false)
	end

	for sewage, trackInfo in sewageScrollTracks do
		if sewage.Parent == nil or trackInfo.scrollingFrame.Parent == nil then
			sewageScrollTracks[sewage] = nil
			continue
		end
		trackInfo.scrollingFrame.Position = UDim2.fromScale(0, 0)
	end
end

function SewerDebrisTuning.VerifyPlatformGaps(): { string }
	local warnings: { string } = {}
	local sections: { [number]: { BasePart } } = {}

	for _, inst in CollectionService:GetTagged(Tags.Names.DebrisPlatform) do
		if not inst:IsA("BasePart") or not matchesChapter1(inst) then
			continue
		end
		local sectionAttr = inst:GetAttribute(Tags.Attributes.Section)
		if type(sectionAttr) ~= "number" then
			table.insert(
				warnings,
				`DebrisPlatform '{inst.Name}' is missing numeric Section attribute`
			)
			continue
		end
		local list = sections[sectionAttr]
		if list == nil then
			list = {}
			sections[sectionAttr] = list
		end
		table.insert(list, inst)
	end

	local sectionNumbers: { number } = {}
	for sectionNum in sections do
		table.insert(sectionNumbers, sectionNum)
	end
	table.sort(sectionNumbers)

	local checkGap = function(a: BasePart, b: BasePart, label: string)
		local gap = computeHorizontalBoxGap(a, b)
		if gap > MAX_GAP_STUDS then
			table.insert(
				warnings,
				`{label}: gap {string.format("%.2f", gap)} studs exceeds {MAX_GAP_STUDS} studs ({a.Name} -> {b.Name})`
			)
		end
	end

	for _, sectionNum in sectionNumbers do
		local list = sections[sectionNum]
		table.sort(list, function(a: BasePart, b: BasePart): boolean
			local orderA = a:GetAttribute(Tags.Attributes.Order)
			local orderB = b:GetAttribute(Tags.Attributes.Order)
			local numA = if type(orderA) == "number" then orderA else 0
			local numB = if type(orderB) == "number" then orderB else 0
			return numA < numB
		end)

		for i = 1, #list - 1 do
			checkGap(list[i], list[i + 1], `Section {sectionNum}`)
		end
	end

	local startLedge = findSewerLandmark("SewerStartLedge")
	local restIsland = findSewerLandmark("SewerRestIsland")
	local turbineIsland = findSewerLandmark("SewerTurbineIsland")
	local preRatLanding = findSewerLandmark("PreRatLanding")

	local s1 = sections[1]
	if s1 ~= nil and #s1 > 0 then
		if startLedge ~= nil then
			checkGap(startLedge, s1[1], "SewerStartLedge -> Section 1")
		end
		if restIsland ~= nil then
			checkGap(s1[#s1], restIsland, "Section 1 -> SewerRestIsland")
		end
	end

	local s2 = sections[2]
	if s2 ~= nil and #s2 > 0 then
		if restIsland ~= nil then
			checkGap(restIsland, s2[1], "SewerRestIsland -> Section 2")
		end
		local s2End = turbineIsland or preRatLanding
		if s2End ~= nil then
			checkGap(s2[#s2], s2End, `Section 2 -> {s2End.Name}`)
		end
	end

	local s3 = sections[3]
	if s3 ~= nil and #s3 > 0 then
		if preRatLanding ~= nil then
			checkGap(s3[#s3], preRatLanding, "Section 3 -> PreRatLanding")
		end
	end

	return warnings
end

return SewerDebrisTuning
