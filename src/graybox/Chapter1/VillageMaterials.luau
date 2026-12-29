--!strict

local MaterialService = game:GetService("MaterialService")

export type MaterialDef = {
	name: string,
	baseMaterial: Enum.Material,
	pattern: Enum.MaterialPattern,
	studsPerTile: number,
	colorMap: string,
	normalMap: string,
	roughnessMap: string,
	metalnessMap: string,
}

-- Logical keys mapping to MaterialVariant names in MaterialService.
local Names = table.freeze({
	ThatchWeathered = "VillageThatchWeathered",
	ThatchMossy = "VillageThatchMossy",
	PlasterWorn = "VillagePlasterWorn",
	WoodWeathered = "VillageWoodWeathered",
	BarkPine = "VillageBarkPine",
	BarkSakura = "VillageBarkSakura",
	StoneMossy = "VillageStoneMossy",
	RustTin = "VillageRustTin",
	RoadCracked = "VillageRoadCracked",
})

-- Centralized PBR MaterialVariant registry (mirrors Chapter1PostersBuilder.luau).
-- Populate rbxassetid:// maps after generating seamless textures in Roblox Studio.
-- Entries with empty map IDs are skipped during Register() so parts fall back
-- cleanly to BaseMaterial with weathered Color3 values instead of blank textures.
local DEFINITIONS: { [string]: MaterialDef } = {
	ThatchWeathered = {
		name = Names.ThatchWeathered,
		baseMaterial = Enum.Material.Grass,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 8,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	ThatchMossy = {
		name = Names.ThatchMossy,
		baseMaterial = Enum.Material.Grass,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 7,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	PlasterWorn = {
		name = Names.PlasterWorn,
		baseMaterial = Enum.Material.Limestone,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 8,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	WoodWeathered = {
		name = Names.WoodWeathered,
		baseMaterial = Enum.Material.WoodPlanks,
		pattern = Enum.MaterialPattern.Regular,
		studsPerTile = 6,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	BarkPine = {
		name = Names.BarkPine,
		baseMaterial = Enum.Material.Wood,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 5,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	BarkSakura = {
		name = Names.BarkSakura,
		baseMaterial = Enum.Material.Wood,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 5,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	StoneMossy = {
		name = Names.StoneMossy,
		baseMaterial = Enum.Material.Cobblestone,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 8,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	RustTin = {
		name = Names.RustTin,
		baseMaterial = Enum.Material.CorrodedMetal,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 6,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
	RoadCracked = {
		name = Names.RoadCracked,
		baseMaterial = Enum.Material.Asphalt,
		pattern = Enum.MaterialPattern.Organic,
		studsPerTile = 10,
		colorMap = "",
		normalMap = "",
		roughnessMap = "",
		metalnessMap = "",
	},
}

local VillageMaterials = {}

VillageMaterials.Names = Names
VillageMaterials.DEFINITIONS = table.freeze(DEFINITIONS)

function VillageMaterials.HasMaps(def: MaterialDef): boolean
	return def.colorMap ~= ""
		or def.normalMap ~= ""
		or def.roughnessMap ~= ""
		or def.metalnessMap ~= ""
end

-- Idempotently registers populated MaterialVariants under MaterialService.
function VillageMaterials.Register()
	for _, def in DEFINITIONS do
		if not VillageMaterials.HasMaps(def) then
			continue
		end

		local existing = MaterialService:FindFirstChild(def.name)
		local variant: MaterialVariant
		if existing ~= nil and existing:IsA("MaterialVariant") then
			variant = existing
		else
			if existing ~= nil then
				existing:Destroy()
			end
			variant = Instance.new("MaterialVariant")
			variant.Name = def.name
			variant.Parent = MaterialService
		end

		variant.BaseMaterial = def.baseMaterial
		variant.MaterialPattern = def.pattern
		variant.StudsPerTile = def.studsPerTile
		variant.ColorMap = def.colorMap
		variant.NormalMap = def.normalMap
		variant.RoughnessMap = def.roughnessMap
		variant.MetalnessMap = def.metalnessMap
	end
end

-- Returns the MaterialVariant name only when PBR maps are populated; otherwise nil.
function VillageMaterials.GetVariantName(key: string): string?
	local def = DEFINITIONS[key]
	if def ~= nil and VillageMaterials.HasMaps(def) then
		return def.name
	end
	return nil
end

function VillageMaterials.GetBaseMaterial(key: string, fallback: Enum.Material): Enum.Material
	local def = DEFINITIONS[key]
	if def ~= nil then
		return def.baseMaterial
	end
	return fallback
end

return table.freeze(VillageMaterials)
