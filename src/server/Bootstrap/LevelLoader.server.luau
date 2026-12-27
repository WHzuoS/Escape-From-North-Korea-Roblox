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

local function configureLighting()
	Lighting.GlobalShadows = true
	Lighting.Brightness = 1.6
	Lighting.ClockTime = 14.5
	Lighting.ExposureCompensation = -0.2
	Lighting.EnvironmentDiffuseScale = 0.25
	Lighting.EnvironmentSpecularScale = 0.2
	Lighting.ShadowSoftness = 0.3
	Lighting.Ambient = Color3.fromRGB(58, 60, 66)
	Lighting.OutdoorAmbient = Color3.fromRGB(72, 76, 86)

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
