--!strict

local Chapter1Layout = require(script.Parent:WaitForChild("Chapter1Layout"))

local O = Chapter1Layout.VILLAGE_ORIGIN
local CHAPTER_NAME = Chapter1Layout.ChapterName

local Colors = table.freeze({
	-- Terraced meadows (rich dark forest/meadow greens)
	GRASS_BRIGHT = Color3.fromRGB(62, 88, 42),
	GRASS_PRIMARY = Color3.fromRGB(48, 72, 34),
	GRASS_ALT = Color3.fromRGB(36, 58, 28),

	-- Macadam road & stone
	ROAD_MACADAM = Color3.fromRGB(128, 126, 122),
	ROAD_CURB = Color3.fromRGB(108, 106, 100),
	CULVERT_CONCRETE = Color3.fromRGB(118, 116, 110),
	STONE_LIGHT = Color3.fromRGB(122, 118, 108),
	STONE_MID = Color3.fromRGB(100, 98, 90),
	STONE_DARK = Color3.fromRGB(76, 76, 72),

	-- Architecture (damp weathered plaster, aged cedar & yellowed shoji)
	CEDAR_DARK = Color3.fromRGB(58, 46, 38),
	TIMBER_MID = Color3.fromRGB(86, 68, 52),
	TIMBER_LIGHT = Color3.fromRGB(118, 96, 72),
	TIMBER_POLE = Color3.fromRGB(154, 138, 114),
	PLASTER_CREAM = Color3.fromRGB(182, 172, 148),
	SHOJI_PAPER = Color3.fromRGB(204, 194, 166),

	-- Layered thatch (drier bleached grey-brown straw)
	THATCH_MAIN = Color3.fromRGB(132, 114, 82),
	THATCH_LIGHT = Color3.fromRGB(148, 130, 94),
	THATCH_DARK = Color3.fromRGB(96, 82, 58),
	THATCH_EAVE_DARK = Color3.fromRGB(78, 66, 48),
	THATCH_RIDGE = Color3.fromRGB(82, 68, 50),

	-- Weathered rural detail tokens
	THATCH_MOSS = Color3.fromRGB(78, 92, 54),
	MOSS_DARK = Color3.fromRGB(58, 74, 44),
	PLASTER_CRACK = Color3.fromRGB(116, 106, 92),
	MUD_EXPOSE = Color3.fromRGB(98, 86, 68),
	GRIME_STAIN = Color3.fromRGB(64, 58, 50),
	TIMBER_ROT = Color3.fromRGB(44, 36, 30),
	TIMBER_WEATHERED_GREY = Color3.fromRGB(108, 102, 92),
	TIMBER_REPAIR_LIGHT = Color3.fromRGB(142, 116, 82),
	SHOJI_AGED = Color3.fromRGB(198, 186, 152),
	SHOJI_PATCH = Color3.fromRGB(218, 210, 188),
	SHOJI_TEAR_DARK = Color3.fromRGB(28, 24, 22),
	SOOT_DARK = Color3.fromRGB(36, 32, 30),
	RUST_TIN_DARK = Color3.fromRGB(104, 58, 44),
	TARP_FADED = Color3.fromRGB(76, 96, 106),
	SAKURA_BARK = Color3.fromRGB(62, 46, 48),
	SPRING_LEAF = Color3.fromRGB(94, 128, 66),
	CEDAR_SHADOW = Color3.fromRGB(32, 52, 34),
	ROAD_VERGE_DIRT = Color3.fromRGB(94, 84, 66),
	ROAD_TIRE_TRACK = Color3.fromRGB(88, 86, 82),
	PUDDLE_WATER = Color3.fromRGB(92, 108, 116),
	WEED_OLIVE = Color3.fromRGB(44, 64, 32),
	CABLE_DARK = Color3.fromRGB(34, 34, 36),

	-- Foliage & blossoms
	SAKURA_PINK = Color3.fromRGB(224, 168, 178),
	SAKURA_LIGHT = Color3.fromRGB(240, 198, 206),
	SAKURA_DEEP = Color3.fromRGB(204, 142, 158),
	CEDAR_TRUNK = Color3.fromRGB(58, 44, 34),
	CEDAR_GREEN = Color3.fromRGB(42, 68, 40),
	PINE_GREEN = Color3.fromRGB(56, 86, 48),
	PINE_LIGHT = Color3.fromRGB(74, 104, 54),
	AUTUMN_RUSSET = Color3.fromRGB(108, 88, 66),
	AUTUMN_OCHRE = Color3.fromRGB(124, 98, 68),
	WILDFLOWER_WHITE = Color3.fromRGB(242, 240, 224),
	WILDFLOWER_YELLOW = Color3.fromRGB(236, 214, 118),

	-- Props & metal
	SHED_ROOF_RUST = Color3.fromRGB(136, 78, 62),
	IRON_DARK = Color3.fromRGB(68, 72, 78),
	POSTBOX_DARK = Color3.fromRGB(48, 46, 48),
	WATER_DITCH = Color3.fromRGB(132, 160, 168),
	RIVER_DEEP = Color3.fromRGB(28, 48, 60),
	RIVER_SURFACE = Color3.fromRGB(68, 102, 124),
	RIVER_BED = Color3.fromRGB(64, 62, 56),
	RIVER_SILT = Color3.fromRGB(46, 54, 46),
	RIVER_RIPRAP = Color3.fromRGB(84, 84, 78),
	RIVER_FOAM = Color3.fromRGB(218, 228, 232),
	REED_STALK = Color3.fromRGB(86, 104, 58),
	CATTAIL_HEAD = Color3.fromRGB(78, 52, 34),
	LANTERN_AMBER = Color3.fromRGB(255, 206, 134),
	PICKUP_ACCENT = Color3.fromRGB(85, 225, 255),
	GHOST_COLOR = Color3.fromRGB(90, 220, 255),
})

local function v(x: number, y: number, z: number): Vector3
	return O + Vector3.new(x, y, z)
end

local function makeWedge(
	parent: Instance,
	name: string,
	cframe: CFrame,
	size: Vector3,
	color: Color3,
	material: Enum.Material,
	canCollide: boolean?,
	materialVariant: string?,
	castShadow: boolean?,
	canQuery: boolean?,
	canTouch: boolean?
): WedgePart
	local wedge = Instance.new("WedgePart")
	wedge.Name = name
	wedge.Size = size
	wedge.CFrame = cframe
	wedge.Color = color
	wedge.Material = material
	if materialVariant ~= nil and materialVariant ~= "" then
		wedge.MaterialVariant = materialVariant
	end
	wedge.Anchored = true
	wedge.CanCollide = if canCollide ~= nil then canCollide else true
	if canQuery ~= nil then
		wedge.CanQuery = canQuery
	end
	if canTouch ~= nil then
		wedge.CanTouch = canTouch
	end
	if castShadow ~= nil then
		wedge.CastShadow = castShadow
	end
	wedge.TopSurface = Enum.SurfaceType.Smooth
	wedge.BottomSurface = Enum.SurfaceType.Smooth
	wedge.Parent = parent
	return wedge
end

local VillagePalette = {
	O = O,
	CHAPTER_NAME = CHAPTER_NAME,
	Colors = Colors,
	v = v,
	makeWedge = makeWedge,
}

return table.freeze(VillagePalette)
