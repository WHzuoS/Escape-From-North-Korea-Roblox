--!strict

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))

local Chapter1Modules = script.Parent:WaitForChild("Chapter1")
local OpeningVillageBuilder = require(Chapter1Modules:WaitForChild("OpeningVillageBuilder"))
local OpeningAndSpawnCellBuilder =
	require(Chapter1Modules:WaitForChild("OpeningAndSpawnCellBuilder"))
local CellblockBuilder = require(Chapter1Modules:WaitForChild("CellblockBuilder"))
local ControlRoomAndSecurityBuilder =
	require(Chapter1Modules:WaitForChild("ControlRoomAndSecurityBuilder"))
local DigShaftAndMaintenanceBuilder =
	require(Chapter1Modules:WaitForChild("DigShaftAndMaintenanceBuilder"))
local SewerAndRatArenaBuilder = require(Chapter1Modules:WaitForChild("SewerAndRatArenaBuilder"))
local Chapter1PostersBuilder = require(Chapter1Modules:WaitForChild("Chapter1PostersBuilder"))

local CHAPTER_NAME = ChapterConfig.Chapters.Chapter1
local DIM_LIGHT_COLOR = Color3.fromRGB(45, 50, 55)

local Chapter1Builder = {}

local currentFolder: Folder? = nil
local trackedGates: { Part } = {}
local trackedPickups: { BasePart } = {}
local trackedStageLights: { Part } = {}
local trackedShutterSlats: { BasePart } = {}

function Chapter1Builder.Build(parent: Instance?): Folder
	local targetParent: Instance = parent or Workspace
	Chapter1Builder.Destroy(targetParent)

	trackedGates = {}
	trackedPickups = {}
	trackedStageLights = {}
	trackedShutterSlats = {}

	local folder = Instance.new("Folder")
	folder.Name = CHAPTER_NAME
	folder.Parent = targetParent
	currentFolder = folder

	OpeningVillageBuilder.Build(folder)
	OpeningAndSpawnCellBuilder.BuildSpawnCell(folder, trackedPickups)
	CellblockBuilder.Build(folder)
	ControlRoomAndSecurityBuilder.Build(folder, trackedShutterSlats)
	DigShaftAndMaintenanceBuilder.Build(folder, trackedPickups)
	SewerAndRatArenaBuilder.Build(folder, trackedGates, trackedStageLights)
	Chapter1PostersBuilder.Build(folder)

	Chapter1Builder.ResetVisuals()

	return folder
end

function Chapter1Builder.Destroy(parent: Instance?)
	local targetParent: Instance = parent or Workspace
	if currentFolder ~= nil and currentFolder.Parent ~= nil then
		currentFolder:Destroy()
	end
	currentFolder = nil

	local existing = targetParent:FindFirstChild(CHAPTER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local staleVillage = targetParent:FindFirstChild("OpeningVillage")
	if staleVillage ~= nil then
		staleVillage:Destroy()
	end

	if targetParent == Workspace then
		local region = Region3.new(Vector3.new(-720, -12, 132), Vector3.new(-480, 16, 336))
			:ExpandToGrid(4)
		Workspace.Terrain:FillRegion(region, 4, Enum.Material.Air)
	end

	table.clear(trackedGates)
	table.clear(trackedPickups)
	table.clear(trackedStageLights)
	table.clear(trackedShutterSlats)
end

function Chapter1Builder.ResetVisuals()
	-- Restore tracked PartyGate parts (fallback to CollectionService lookup if needed)
	local gatesToReset: { Instance } = {}
	if #trackedGates > 0 then
		for _, gate in trackedGates do
			table.insert(gatesToReset, gate)
		end
	else
		for _, gate in CollectionService:GetTagged(Tags.Names.PartyGate) do
			if gate:GetAttribute(Tags.Attributes.Chapter) == CHAPTER_NAME then
				table.insert(gatesToReset, gate)
			end
		end
	end

	for _, gate in gatesToReset do
		if gate:IsA("BasePart") then
			local closedCFrame = gate:GetAttribute("ClosedCFrame")
			if typeof(closedCFrame) == "CFrame" then
				gate.CFrame = closedCFrame
			end
			local closedTransparency = gate:GetAttribute("ClosedTransparency")
			if type(closedTransparency) == "number" then
				gate.Transparency = closedTransparency
			else
				gate.Transparency = 0
			end
			gate.CanCollide = true
		end
	end

	-- Restore Roll-Up Garage shutter slats
	for _, slat in trackedShutterSlats do
		if slat.Parent ~= nil then
			local closedCFrame = slat:GetAttribute("ClosedCFrame")
			if typeof(closedCFrame) == "CFrame" then
				slat.CFrame = closedCFrame
			end
			slat.CanCollide = true
		end
	end

	-- Restore ToiletShard and MaintenanceShovel visibility
	for _, pickup in trackedPickups do
		if pickup.Parent ~= nil then
			pickup.Transparency = 0
		end
	end
	if #trackedPickups == 0 then
		for _, inst in CollectionService:GetTagged(Tags.Names.Interactable) do
			local id = inst:GetAttribute(Tags.Attributes.Id)
			if
				(
					id == Tags.InteractableIds.ToiletShard
					or id == Tags.InteractableIds.MaintenanceShovel
				) and inst:IsA("BasePart")
			then
				inst.Transparency = 0
			end
		end
	end

	-- Reset StageLight1..3 on RatExitGate to dim
	if #trackedStageLights > 0 then
		for _, lightPart in trackedStageLights do
			if lightPart.Parent ~= nil then
				lightPart.Color = DIM_LIGHT_COLOR
				lightPart.Material = Enum.Material.SmoothPlastic
			end
		end
	elseif currentFolder ~= nil then
		for i = 1, 3 do
			local lightInst = currentFolder:FindFirstChild(`StageLight{i}`, true)
			if lightInst ~= nil and lightInst:IsA("BasePart") then
				lightInst.Color = DIM_LIGHT_COLOR
				lightInst.Material = Enum.Material.SmoothPlastic
			end
		end
	end
end

function Chapter1Builder.GetFolder(): Folder?
	if currentFolder ~= nil and currentFolder.Parent ~= nil then
		return currentFolder
	end
	local existing = Workspace:FindFirstChild(CHAPTER_NAME)
	if existing ~= nil and existing:IsA("Folder") then
		currentFolder = existing
		return existing
	end
	return nil
end

return Chapter1Builder
