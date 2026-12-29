--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local RunStateService = require(script.Parent:WaitForChild("RunStateService"))

type MovingPlatformEntry = {
	part: BasePart,
	chapter: string?,
	baseCFrame: CFrame,
	axisVector: Vector3,
	distance: number,
	speed: number,
	phase: number,
	sleeping: boolean,
}

type SweepingHazardEntry = {
	part: BasePart,
	chapter: string?,
	baseCFrame: CFrame,
	mode: string,
	axisVector: Vector3,
	distance: number,
	speed: number,
	phase: number,
	failureReason: Types.FailureReason,
	touchConnection: RBXScriptConnection,
}

local DEBOUNCE_SECONDS = 1.0
local MAX_FRAME_DT = 0.25
local SWEEPER_TOUCH_PADDING = 0.75
local ACTIVE_HORIZ_DIST = 160
local ACTIVE_VERT_DIST = 70

local ObbyMechanicsService = {
	Priority = 43,
}

local started = false
local elapsed = 0

local movingPlatforms: { [BasePart]: MovingPlatformEntry } = {}
local sweepingHazards: { [BasePart]: SweepingHazardEntry } = {}
local pitConnections: { [BasePart]: RBXScriptConnection } = {}
local playerDebounceUntil: { [number]: number } = {}
local serviceConnections: { RBXScriptConnection } = {}
local runResetConnection: RunStateService.Connection? = nil

local function parseAxisVector(rawAxis: any): Vector3
	if rawAxis == "Y" then
		return Vector3.new(0, 1, 0)
	elseif rawAxis == "Z" then
		return Vector3.new(0, 0, 1)
	end
	return Vector3.new(1, 0, 0)
end

local function parseFailureReason(rawReason: any): Types.FailureReason
	if rawReason == "HitByLaser" then
		return "HitByLaser"
	elseif rawReason == "FellInPit" then
		return "FellInPit"
	elseif rawReason == "FellInSewage" then
		return "FellInSewage"
	end
	return "HitBySweeper"
end

local function matchesActiveChapter(chapter: string?): boolean
	if chapter == nil then
		return true
	end
	return chapter == RunStateService.GetChapterId()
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

local function triggerPlayerFailure(player: Player, reason: Types.FailureReason)
	if RunStateService.GetPhase() ~= "Active" then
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
	playerDebounceUntil[player.UserId] = now + DEBOUNCE_SECONDS

	RunStateService.RespawnPlayerAtCheckpoint(player, reason)
end

local function bindMovingPlatform(instance: Instance)
	if not instance:IsA("BasePart") or movingPlatforms[instance] ~= nil then
		return
	end

	local savedCFrame = instance:GetAttribute("InitialCFrame")
	local baseCFrame = if typeof(savedCFrame) == "CFrame" then savedCFrame else instance.CFrame
	instance:SetAttribute("InitialCFrame", baseCFrame)

	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	local distAttr = instance:GetAttribute(Tags.Attributes.Distance)
	local speedAttr = instance:GetAttribute(Tags.Attributes.Speed)
	local phaseAttr = instance:GetAttribute(Tags.Attributes.Phase)

	movingPlatforms[instance] = {
		part = instance,
		chapter = if type(chapterAttr) == "string" then chapterAttr else nil,
		baseCFrame = baseCFrame,
		axisVector = parseAxisVector(instance:GetAttribute(Tags.Attributes.Axis)),
		distance = if type(distAttr) == "number" then distAttr else 6,
		speed = if type(speedAttr) == "number" then speedAttr else 1.4,
		phase = if type(phaseAttr) == "number" then phaseAttr else 0,
		sleeping = false,
	}
end

local function unbindMovingPlatform(instance: Instance)
	if instance:IsA("BasePart") then
		movingPlatforms[instance] = nil
	end
end

local function bindSweepingHazard(instance: Instance)
	if not instance:IsA("BasePart") or sweepingHazards[instance] ~= nil then
		return
	end

	local savedCFrame = instance:GetAttribute("InitialCFrame")
	local baseCFrame = if typeof(savedCFrame) == "CFrame" then savedCFrame else instance.CFrame
	instance:SetAttribute("InitialCFrame", baseCFrame)

	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	local modeAttr = instance:GetAttribute(Tags.Attributes.Mode)
	local distAttr = instance:GetAttribute(Tags.Attributes.Distance)
	local speedAttr = instance:GetAttribute(Tags.Attributes.Speed)
	local phaseAttr = instance:GetAttribute(Tags.Attributes.Phase)
	local failureReason = parseFailureReason(instance:GetAttribute(Tags.Attributes.FailureReason))
	local chapter = if type(chapterAttr) == "string" then chapterAttr else nil

	local touchConn = instance.Touched:Connect(function(hit: BasePart)
		if not matchesActiveChapter(chapter) then
			return
		end
		local player = getAlivePlayerFromHit(hit)
		if player ~= nil then
			triggerPlayerFailure(player, failureReason)
		end
	end)

	sweepingHazards[instance] = {
		part = instance,
		chapter = chapter,
		baseCFrame = baseCFrame,
		mode = if type(modeAttr) == "string" then modeAttr else "Spin",
		axisVector = parseAxisVector(instance:GetAttribute(Tags.Attributes.Axis)),
		distance = if type(distAttr) == "number" then distAttr else 6,
		speed = if type(speedAttr) == "number" then speedAttr else 1.6,
		phase = if type(phaseAttr) == "number" then phaseAttr else 0,
		failureReason = failureReason,
		touchConnection = touchConn,
	}
end

local function unbindSweepingHazard(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local entry = sweepingHazards[instance]
	if entry ~= nil then
		entry.touchConnection:Disconnect()
		sweepingHazards[instance] = nil
	end
end

local function bindPitHazard(instance: Instance)
	if not instance:IsA("BasePart") or pitConnections[instance] ~= nil then
		return
	end
	if instance:GetAttribute(Tags.Attributes.Kind) ~= Tags.HazardKinds.Pit then
		return
	end

	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	local chapter = if type(chapterAttr) == "string" then chapterAttr else nil

	pitConnections[instance] = instance.Touched:Connect(function(hit: BasePart)
		if not matchesActiveChapter(chapter) then
			return
		end
		local player = getAlivePlayerFromHit(hit)
		if player ~= nil then
			triggerPlayerFailure(player, "FellInPit")
		end
	end)
end

local function unbindPitHazard(instance: Instance)
	if not instance:IsA("BasePart") then
		return
	end
	local conn = pitConnections[instance]
	if conn ~= nil then
		conn:Disconnect()
		pitConnections[instance] = nil
	end
end

local function checkSweeperOverlap(entry: SweepingHazardEntry, activePlayers: { Player })
	local part = entry.part
	local halfSize = part.Size * 0.5
	local padX = halfSize.X + SWEEPER_TOUCH_PADDING
	local padY = halfSize.Y + SWEEPER_TOUCH_PADDING
	local padZ = halfSize.Z + SWEEPER_TOUCH_PADDING
	local invCF = part.CFrame:Inverse()

	for _, player in activePlayers do
		if RunStateService.IsSpectator(player.UserId) then
			continue
		end
		local character = player.Character
		if character == nil then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid == nil or humanoid.Health <= 0 then
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root == nil or not root:IsA("BasePart") then
			continue
		end

		-- Check lower torso / feet position too so players must actually jump clear of low beams.
		local centerLocal = invCF * root.Position
		local feetLocal = invCF * (root.Position - Vector3.new(0, 1.5, 0))
		local hitsCenter = math.abs(centerLocal.X) <= padX
			and math.abs(centerLocal.Y) <= padY
			and math.abs(centerLocal.Z) <= padZ
		local hitsFeet = math.abs(feetLocal.X) <= padX
			and math.abs(feetLocal.Y) <= padY
			and math.abs(feetLocal.Z) <= padZ

		if hitsCenter or hitsFeet then
			triggerPlayerFailure(player, entry.failureReason)
		end
	end
end

local function resetAllDynamicParts()
	elapsed = 0
	table.clear(playerDebounceUntil)

	for part, entry in movingPlatforms do
		if part.Parent == nil then
			movingPlatforms[part] = nil
			continue
		end
		part.CFrame = entry.baseCFrame
		part.AssemblyLinearVelocity = Vector3.zero
	end

	for part, entry in sweepingHazards do
		if part.Parent == nil then
			entry.touchConnection:Disconnect()
			sweepingHazards[part] = nil
			continue
		end
		part.CFrame = entry.baseCFrame
	end
end

local function collectPlayerPositions(): { Vector3 }
	local positions: { Vector3 } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		if character == nil then
			continue
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			table.insert(positions, root.Position)
		end
	end
	return positions
end

local function hasPlayerNearPosition(anchor: Vector3, playerPositions: { Vector3 }): boolean
	local maxHorizSq = ACTIVE_HORIZ_DIST * ACTIVE_HORIZ_DIST
	for _, pos in playerPositions do
		local dx = pos.X - anchor.X
		local dz = pos.Z - anchor.Z
		local dy = math.abs(pos.Y - anchor.Y)
		if (dx * dx + dz * dz) <= maxHorizSq and dy <= ACTIVE_VERT_DIST then
			return true
		end
	end
	return false
end

local function onHeartbeat(dt: number)
	if RunStateService.GetPhase() ~= "Active" then
		return
	end

	local safeDt = math.min(dt, MAX_FRAME_DT)
	elapsed += safeDt
	local playerPositions = collectPlayerPositions()

	for part, entry in movingPlatforms do
		if part.Parent == nil then
			movingPlatforms[part] = nil
			continue
		end
		if
			not matchesActiveChapter(entry.chapter)
			or not hasPlayerNearPosition(entry.baseCFrame.Position, playerPositions)
		then
			if not entry.sleeping then
				part.AssemblyLinearVelocity = Vector3.zero
				entry.sleeping = true
			end
			continue
		end

		entry.sleeping = false
		local angle = elapsed * entry.speed + entry.phase
		local offsetScalar = math.sin(angle) * entry.distance
		local velocityScalar = math.cos(angle) * entry.distance * entry.speed

		part.CFrame = entry.baseCFrame + entry.axisVector * offsetScalar
		part.AssemblyLinearVelocity = entry.axisVector * velocityScalar
	end

	local activePlayers = RunStateService.GetActivePlayers()
	for part, entry in sweepingHazards do
		if part.Parent == nil then
			entry.touchConnection:Disconnect()
			sweepingHazards[part] = nil
			continue
		end
		if
			not matchesActiveChapter(entry.chapter)
			or not hasPlayerNearPosition(entry.baseCFrame.Position, playerPositions)
		then
			continue
		end

		if entry.mode == "Spin" then
			local angle = elapsed * entry.speed + entry.phase
			part.CFrame = entry.baseCFrame * CFrame.Angles(0, angle, 0)
		else
			local angle = elapsed * entry.speed + entry.phase
			local offsetScalar = math.sin(angle) * entry.distance
			part.CFrame = entry.baseCFrame + entry.axisVector * offsetScalar
		end

		if #activePlayers > 0 then
			checkSweeperOverlap(entry, activePlayers)
		end
	end
end

function ObbyMechanicsService.Init()
	-- Tag discovery runs in Start() after level builders complete.
end

function ObbyMechanicsService.Start()
	if started then
		return
	end
	started = true

	for _, inst in CollectionService:GetTagged(Tags.Names.MovingPlatform) do
		bindMovingPlatform(inst)
	end
	for _, inst in CollectionService:GetTagged(Tags.Names.SweepingHazard) do
		bindSweepingHazard(inst)
	end
	for _, inst in CollectionService:GetTagged(Tags.Names.HazardVolume) do
		bindPitHazard(inst)
	end

	table.insert(
		serviceConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.MovingPlatform)
			:Connect(bindMovingPlatform)
	)
	table.insert(
		serviceConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.MovingPlatform)
			:Connect(unbindMovingPlatform)
	)
	table.insert(
		serviceConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.SweepingHazard)
			:Connect(bindSweepingHazard)
	)
	table.insert(
		serviceConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.SweepingHazard)
			:Connect(unbindSweepingHazard)
	)
	table.insert(
		serviceConnections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.HazardVolume):Connect(bindPitHazard)
	)
	table.insert(
		serviceConnections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.HazardVolume):Connect(unbindPitHazard)
	)

	table.insert(
		serviceConnections,
		Players.PlayerRemoving:Connect(function(player: Player)
			playerDebounceUntil[player.UserId] = nil
		end)
	)

	runResetConnection = RunStateService.OnRunReset:Connect(function()
		resetAllDynamicParts()
	end)

	table.insert(serviceConnections, RunService.Heartbeat:Connect(onHeartbeat))
end

function ObbyMechanicsService.Stop()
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

	for part, entry in sweepingHazards do
		entry.touchConnection:Disconnect()
		sweepingHazards[part] = nil
	end
	for part, conn in pitConnections do
		conn:Disconnect()
		pitConnections[part] = nil
	end

	resetAllDynamicParts()
	table.clear(movingPlatforms)
end

return ObbyMechanicsService
