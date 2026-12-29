--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local RiverFlowController = {
	Priority = 56,
}

local RIVER_TAG = "VillageRiverWater"
local VILLAGE_X_THRESHOLD = -300
-- Taper downstream +X current smoothly to 0 well before Bound_East (-600 + 105.5 = -494.5)
local VILLAGE_EAST_LIMIT = -496
local BOUNDARY_TAPER_DIST = 11
local DEFAULT_FLOW_SPEED = 4.5

type RiverZone = {
	part: BasePart,
	flowDir: Vector3,
	flowSpeed: number,
	surfaceY: number,
}

local initialized = false
local started = false

local riverZones: { [BasePart]: RiverZone } = {}
local addedConn: RBXScriptConnection? = nil
local removedConn: RBXScriptConnection? = nil
local heartbeatConn: RBXScriptConnection? = nil

local function registerRiverPart(inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	local fx = inst:GetAttribute("FlowDirX")
	local fz = inst:GetAttribute("FlowDirZ")
	local speed = inst:GetAttribute("FlowSpeed")
	local surfaceY = inst:GetAttribute("SurfaceY")

	local dirVec = Vector3.new(
		if type(fx) == "number" then fx else 1,
		0,
		if type(fz) == "number" then fz else 0
	)
	if dirVec.Magnitude > 0.001 then
		dirVec = dirVec.Unit
	else
		dirVec = Vector3.new(1, 0, 0)
	end

	riverZones[inst] = {
		part = inst,
		flowDir = dirVec,
		flowSpeed = if type(speed) == "number" then speed else DEFAULT_FLOW_SPEED,
		surfaceY = if type(surfaceY) == "number" then surfaceY else -0.85,
	}
end

local function unregisterRiverPart(inst: Instance)
	if inst:IsA("BasePart") then
		riverZones[inst] = nil
	end
end

local function findActiveRiverZone(worldPos: Vector3): RiverZone?
	for part, zone in riverZones do
		if part.Parent == nil then
			continue
		end
		local localPos = part.CFrame:PointToObjectSpace(worldPos)
		local half = part.Size * 0.5
		if
			math.abs(localPos.X) <= half.X + 0.5
			and math.abs(localPos.Z) <= half.Z + 0.5
			and math.abs(localPos.Y) <= half.Y + 1.4
		then
			return zone
		end
	end
	return nil
end

local function onHeartbeat(dt: number)
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local character = localPlayer.Character
	if character == nil then
		return
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart == nil or not rootPart:IsA("BasePart") then
		return
	end

	local pos = rootPart.Position
	if pos.X >= VILLAGE_X_THRESHOLD then
		return
	end

	local zone = findActiveRiverZone(pos)
	if zone == nil or pos.Y >= zone.surfaceY + 0.45 then
		return
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid == nil or humanoid.Health <= 0 then
		return
	end

	-- Gentle West-to-East downstream drift that tapers off cleanly before Bound_East.
	-- Apply horizontal glide via CFrame offset so standing Humanoid ground friction never stalls the current,
	-- while keeping full WalkSpeed/Jump control so players easily swim upstream or climb sloped riprap banks.
	local boundaryFade = math.clamp((VILLAGE_EAST_LIMIT - pos.X) / BOUNDARY_TAPER_DIST, 0, 1)
	local drift = zone.flowDir * (zone.flowSpeed * boundaryFade)
	if boundaryFade > 0.001 then
		rootPart.CFrame = rootPart.CFrame + (drift * dt)
	end

	-- Safe buoyancy lift holding avatar comfortably with head above the surface
	local isJumping = humanoid:GetState() == Enum.HumanoidStateType.Jumping
	if pos.Y < zone.surfaceY - 0.15 and not isJumping then
		local targetVy = math.clamp((zone.surfaceY - 0.05 - pos.Y) * 6.5, -4, 14)
		local vel = rootPart.AssemblyLinearVelocity
		local blendY = math.clamp(dt * 8.0, 0, 1)
		local newY = vel.Y + (targetVy - vel.Y) * blendY
		rootPart.AssemblyLinearVelocity = Vector3.new(vel.X, newY, vel.Z)
	end
end

function RiverFlowController.Init()
	if initialized then
		return
	end
	initialized = true
end

function RiverFlowController.Start()
	if not initialized then
		RiverFlowController.Init()
	end
	if started then
		return
	end
	started = true

	table.clear(riverZones)
	for _, inst in CollectionService:GetTagged(RIVER_TAG) do
		registerRiverPart(inst)
	end

	addedConn = CollectionService:GetInstanceAddedSignal(RIVER_TAG):Connect(registerRiverPart)
	removedConn = CollectionService:GetInstanceRemovedSignal(RIVER_TAG):Connect(unregisterRiverPart)
	heartbeatConn = RunService.Heartbeat:Connect(onHeartbeat)
end

function RiverFlowController.Destroy()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	if addedConn ~= nil then
		addedConn:Disconnect()
		addedConn = nil
	end
	if removedConn ~= nil then
		removedConn:Disconnect()
		removedConn = nil
	end
	table.clear(riverZones)
	started = false
end

return RiverFlowController
