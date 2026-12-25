--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local ChapterConfig =
	require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("ChapterConfig"))
local Tags = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Tags"))

local grayboxBuilders = ServerStorage:WaitForChild("GrayboxBuilders")
local Chapter1Builder = require(grayboxBuilders:WaitForChild("Chapter1Builder"))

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

-- Build Chapter 1 graybox (Issue #21 will extend this loader for MansionBuilder)
Chapter1Builder.Build()

Workspace:SetAttribute("ActiveChapter", ChapterConfig.DefaultChapter)
Workspace:SetAttribute("LevelsLoaded", true)

-- Reposition any player whose character already spawned before the level finished loading
local defaultSpawn = findChapterSpawn(ChapterConfig.DefaultChapter)
if defaultSpawn ~= nil then
	for _, player in Players:GetPlayers() do
		if player.Character ~= nil then
			movePlayerToSpawn(player, defaultSpawn)
		end
	end
end
