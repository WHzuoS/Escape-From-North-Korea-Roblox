--!strict

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ChapterConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ChapterConfig"))
local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local grayboxBuilders = ServerStorage:WaitForChild("GrayboxBuilders")
local Chapter1Builder = require(grayboxBuilders:WaitForChild("Chapter1Builder"))
local MansionBuilder = require(grayboxBuilders:WaitForChild("MansionBuilder"))
local VillageMaterials =
	require(grayboxBuilders:WaitForChild("Chapter1"):WaitForChild("VillageMaterials"))

local function configureLighting()
	Lighting.GlobalShadows = true
	Lighting.Brightness = 1.35
	Lighting.ClockTime = 14.5
	Lighting.ExposureCompensation = -0.1
	Lighting.EnvironmentDiffuseScale = 0.45
	Lighting.EnvironmentSpecularScale = 0.35
	Lighting.ShadowSoftness = 0.65
	Lighting.Ambient = Color3.fromRGB(62, 65, 70)
	Lighting.OutdoorAmbient = Color3.fromRGB(84, 90, 98)

	-- Apply Creator Store Gray Sky (10001827700) globally
	local existingSky = Lighting:FindFirstChild("GraySky")
	local sky: Sky
	if existingSky ~= nil and existingSky:IsA("Sky") then
		sky = existingSky
	else
		for _, child in Lighting:GetChildren() do
			if child:IsA("Sky") then
				child:Destroy()
			end
		end
		sky = Instance.new("Sky")
		sky.Name = "GraySky"
		sky.Parent = Lighting
	end
	sky.SkyboxBk = "http://www.roblox.com/asset/?id=10001715170"
	sky.SkyboxDn = "http://www.roblox.com/asset/?id=10001708443"
	sky.SkyboxFt = "http://www.roblox.com/asset/?id=10001728507"
	sky.SkyboxLf = "http://www.roblox.com/asset/?id=10001734180"
	sky.SkyboxRt = "http://www.roblox.com/asset/?id=10001721187"
	sky.SkyboxUp = "http://www.roblox.com/asset/?id=10001738212"
	sky.CelestialBodiesShown = true
	sky.MoonAngularSize = 11
	sky.MoonTextureId = "rbxasset://sky/moon.jpg"
	sky.StarCount = 3000
	sky.SunAngularSize = 21
	sky.SunTextureId = "rbxasset://sky/sun.jpg"

	local existingBloom = Lighting:FindFirstChild("Bloom")
	local bloom: BloomEffect
	if existingBloom ~= nil and existingBloom:IsA("BloomEffect") then
		bloom = existingBloom
	else
		if existingBloom ~= nil then
			existingBloom:Destroy()
		end
		bloom = Instance.new("BloomEffect")
		bloom.Name = "Bloom"
		bloom.Parent = Lighting
	end
	bloom.Enabled = true
	bloom.Intensity = 0.22
	bloom.Size = 16
	bloom.Threshold = 1.65

	local existingAtmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	local atmosphere: Atmosphere
	if existingAtmosphere ~= nil then
		atmosphere = existingAtmosphere
	else
		atmosphere = Instance.new("Atmosphere")
		atmosphere.Name = "MountainAtmosphere"
		atmosphere.Parent = Lighting
	end
	atmosphere.Density = 0.20
	atmosphere.Offset = 0.25
	atmosphere.Color = Color3.fromRGB(162, 168, 174)
	atmosphere.Decay = Color3.fromRGB(102, 108, 116)
	atmosphere.Glare = 0.04
	atmosphere.Haze = 1.1
end

local function findChapterSpawn(chapterId: string): SpawnLocation?
	for _, inst in CollectionService:GetTagged(Tags.Names.SpawnPoint) do
		if
			inst:IsA("SpawnLocation")
			and inst:GetAttribute(Tags.Attributes.Chapter) == chapterId
		then
			return inst
		end
	end
	return nil
end

local function movePlayerToSpawn(player: Player, spawnLocation: SpawnLocation)
	local character = player.Character
	if character == nil then
		return
	end
	local targetCFrame = spawnLocation.CFrame + Vector3.new(0, 3.5, 0)
	character:PivotTo(targetCFrame)
end

-- Configure indoor-friendly lighting before building grayboxes
configureLighting()
VillageMaterials.Register()

-- Build Chapter 1 and Mansion standalone prototype grayboxes
Chapter1Builder.Build()
MansionBuilder.Build()

Workspace:SetAttribute("DefaultChapter", ChapterConfig.DefaultChapter)
Workspace:SetAttribute("AvailableChapters", "Chapter1,Mansion")
if Workspace:GetAttribute("ActiveChapter") == nil then
	Workspace:SetAttribute("ActiveChapter", ChapterConfig.DefaultChapter)
end
Workspace:SetAttribute("LevelsLoaded", true)

-- Reposition any player whose character already spawned before the level finished loading
local activeChapter = Workspace:GetAttribute("ActiveChapter")
local spawnChapter = if type(activeChapter) == "string"
	then activeChapter
	else ChapterConfig.DefaultChapter
local defaultSpawn = findChapterSpawn(spawnChapter)
	or findChapterSpawn(ChapterConfig.DefaultChapter)
if defaultSpawn ~= nil then
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			movePlayerToSpawn(player, defaultSpawn)
		end
	end
end
