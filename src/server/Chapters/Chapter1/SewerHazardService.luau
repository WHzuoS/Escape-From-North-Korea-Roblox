--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

type SewerDebrisTuningModule = {
	ApplyVisualContrast: () -> (),
	HasPlayerNearSewer: (maxHorizDist: number, maxVertDist: number) -> boolean,
	UpdateMovingPlatforms: (elapsed: number) -> (),
	Reset: () -> (),
	VerifyPlatformGaps: () -> { string },
}

local CHAPTER_ID = ChapterConfig.Chapters.Chapter1
local SEWAGE_DEBOUNCE_SECONDS = 1.0

local SewerHazardService = {
	Priority = 42,
}

local started = false
local tuningModule: SewerDebrisTuningModule? = nil
local platformElapsed = 0

local sewageConnections: { [Instance]: RBXScriptConnection } = {}
local playerDebounceUntil: { [number]: number } = {}
local serviceConnections: { RBXScriptConnection } = {}
local runResetConnection: RunStateService.Connection? = nil

local function loadTuningModule(): SewerDebrisTuningModule?
	if tuningModule ~= nil then
		return tuningModule
	end

	local grayboxBuilders = ServerStorage:FindFirstChild("GrayboxBuilders")
	if grayboxBuilders == nil then
		warn("[SewerHazardService] ServerStorage.GrayboxBuilders not found")
		return nil
	end

	local moduleScript = grayboxBuilders:FindFirstChild("SewerDebrisTuning")
	if moduleScript == nil or not moduleScript:IsA("ModuleScript") then
		warn("[SewerHazardService] ServerStorage.GrayboxBuilders.SewerDebrisTuning not found")
		return nil
	end

	local ok, result = pcall(function()
		return (require :: any)(moduleScript)
	end)
	if not ok or type(result) ~= "table" then
		warn(`[SewerHazardService] Failed to require SewerDebrisTuning: {tostring(result)}`)
		return nil
	end

	tuningModule = result :: SewerDebrisTuningModule
	return tuningModule
end

local function matchesChapter1(instance: Instance): boolean
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	return chapterAttr == nil or chapterAttr == CHAPTER_ID
end

local function isSewageHazard(instance: Instance): boolean
	if not instance:IsA("BasePart") then
		return false
	end
	if instance:GetAttribute(Tags.Attributes.Kind) ~= Tags.HazardKinds.Sewage then
		return false
	end
	return matchesChapter1(instance)
end

local function getAlivePlayerFromHit(hit: BasePart): Player?
	local parent = hit.Parent
	if parent == nil then
		return nil
	end

	local player = Players:GetPlayerFromCharacter(parent)
	if player == nil then
		local ancestorModel = hit:FindFirstAncestorOfClass("Model")
		if ancestorModel ~= nil then
			player = Players:GetPlayerFromCharacter(ancestorModel)
		end
	end
	if player == nil then
		return nil
	end

	local character = player.Character
	if character == nil then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return nil
	end

	return player
end

local function handleSewageTouched(hit: BasePart)
	if RunStateService.GetChapterId() ~= CHAPTER_ID then
		return
	end
	if RunStateService.GetPhase() ~= "Active" then
		return
	end

	local player = getAlivePlayerFromHit(hit)
	if player == nil then
		return
	end
	if RunStateService.IsSpectator(player.UserId) then
		return
	end

	local now = os.clock()
	local cooldownUntil = playerDebounceUntil[player.UserId]
	if cooldownUntil ~= nil and now < cooldownUntil then
		return
	end
	playerDebounceUntil[player.UserId] = now + SEWAGE_DEBOUNCE_SECONDS

	RunStateService.RespawnPlayerAtCheckpoint(player, "FellInSewage")
end

local function bindSewageHazard(instance: Instance)
	if not isSewageHazard(instance) or not instance:IsA("BasePart") then
		return
	end
	if sewageConnections[instance] ~= nil then
		return
	end

	sewageConnections[instance] = instance.Touched:Connect(handleSewageTouched)

	local tuning = loadTuningModule()
	if tuning ~= nil then
		tuning.ApplyVisualContrast()
	end
end

local function unbindSewageHazard(instance: Instance)
	local conn = sewageConnections[instance]
	if conn ~= nil then
		conn:Disconnect()
		sewageConnections[instance] = nil
	end
end

local function handleRunReset(_runId: number, _chapterId: Types.ChapterId)
	platformElapsed = 0
	table.clear(playerDebounceUntil)

	local tuning = loadTuningModule()
	if tuning ~= nil then
		tuning.Reset()
		tuning.ApplyVisualContrast()
	end
end

function SewerHazardService.Init()
	-- Nothing required before LevelsLoaded; hazard binding and contrast run in Start().
end

function SewerHazardService.Start()
	if started then
		return
	end
	started = true

	local tuning = loadTuningModule()
	if tuning ~= nil then
		tuning.ApplyVisualContrast()

		local gapWarnings = tuning.VerifyPlatformGaps()
		for _, warningText in gapWarnings do
			warn(`[SewerHazardService] Platform gap warning: {warningText}`)
		end
	end

	for _, inst in CollectionService:GetTagged(Tags.Names.HazardVolume) do
		bindSewageHazard(inst)
	end
	table.insert(
		serviceConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.HazardVolume):Connect(bindSewageHazard)
	)
	table.insert(
		serviceConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.HazardVolume)
			:Connect(unbindSewageHazard)
	)

	table.insert(
		serviceConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.DebrisPlatform):Connect(function()
			local currentTuning = loadTuningModule()
			if currentTuning ~= nil then
				currentTuning.ApplyVisualContrast()
			end
		end)
	)

	runResetConnection = RunStateService.OnRunReset:Connect(handleRunReset)

	table.insert(
		serviceConnections,
		Players.PlayerRemoving:Connect(function(player: Player)
			playerDebounceUntil[player.UserId] = nil
		end)
	)

	table.insert(
		serviceConnections,
		RunService.Heartbeat:Connect(function(dt: number)
			if RunStateService.GetChapterId() ~= CHAPTER_ID then
				return
			end
			if RunStateService.GetPhase() ~= "Active" then
				return
			end

			platformElapsed += dt
			local currentTuning = loadTuningModule()
			if currentTuning ~= nil and currentTuning.HasPlayerNearSewer(160, 70) then
				currentTuning.UpdateMovingPlatforms(platformElapsed)
			end
		end)
	)
end

function SewerHazardService.Stop()
	if not started then
		return
	end
	started = false

	for _, conn in serviceConnections do
		conn:Disconnect()
	end
	table.clear(serviceConnections)

	if runResetConnection ~= nil then
		runResetConnection:Disconnect()
		runResetConnection = nil
	end

	for inst, conn in sewageConnections do
		conn:Disconnect()
		sewageConnections[inst] = nil
	end

	table.clear(playerDebounceUntil)
end

return SewerHazardService
