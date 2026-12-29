--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

export type LaserStatePayload = {
	state: Types.LaserState,
	pairId: string,
	order: number,
	startPos: Vector3,
	endPos: Vector3,
	warningSeconds: number,
}

type LaserPair = {
	pairId: string,
	groupId: string?,
	chapter: string,
	order: number,
	startInstance: Instance?,
	endInstance: Instance?,
	startPos: Vector3,
	endPos: Vector3,
	midPos: Vector3,
	halfLength: number,
	state: Types.LaserState,
	phaseElapsed: number,
	initialDelayRemaining: number,
}

local DEFAULT_CHAPTER_ID = ChapterConfig.Chapters.Chapter1
local SAFE_SECONDS = ChapterConfig.LaserSafeSeconds
local WARNING_SECONDS = ChapterConfig.LaserWarningSeconds
local ACTIVE_SECONDS = ChapterConfig.LaserActiveSeconds
local CYCLE_SECONDS = SAFE_SECONDS + WARNING_SECONDS + ACTIVE_SECONDS

-- Generous enough that any standing avatar rig is hit, while jumping clears easily.
local BEAM_HIT_RADIUS = 1.0
local HIT_DEBOUNCE_SECONDS = 1.0
local MAX_FRAME_DT = 0.25
local CLIENT_VISUALS_FOLDER_NAME = "ClientLaserVisuals"

local BODY_PART_NAMES: { string } = {
	"HumanoidRootPart",
	"UpperTorso",
	"LowerTorso",
	"Torso",
}

local LaserHazardService = {
	Priority = 41,
}

local started = false
local pairsById: { [string]: LaserPair } = {}
local sortedPairs: { LaserPair } = {}
local disabledGroups: { [string]: boolean } = {}
local lastHitAt: { [number]: number } = {}
local connections: { any } = {}
local heartbeatConnection: RBXScriptConnection? = nil
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
raycastParams.IgnoreWater = true

local function resolveMountChapter(instance: Instance): string
	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	if type(chapterAttr) == "string" and chapterAttr ~= "" then
		return chapterAttr
	end
	return DEFAULT_CHAPTER_ID
end

local function isPairActiveForCurrentChapter(pair: LaserPair): boolean
	return RunStateService.GetPhase() == "Active" and pair.chapter == RunStateService.GetChapterId()
end

local function getMountCenter(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	end
	return nil
end

local function getHalfExtentAlongDirection(instance: Instance, unitDir: Vector3): number
	if not instance:IsA("BasePart") then
		return 0
	end
	local cf = instance.CFrame
	local halfSize = instance.Size * 0.5
	return math.abs(cf.RightVector:Dot(unitDir)) * halfSize.X
		+ math.abs(cf.UpVector:Dot(unitDir)) * halfSize.Y
		+ math.abs(cf.LookVector:Dot(unitDir)) * halfSize.Z
end

local function recomputePairEndpoints(pair: LaserPair): boolean
	if pair.startInstance == nil or pair.endInstance == nil then
		return false
	end
	local rawStart = getMountCenter(pair.startInstance)
	local rawEnd = getMountCenter(pair.endInstance)
	if rawStart == nil or rawEnd == nil then
		return false
	end

	local delta = rawEnd - rawStart
	local distance = delta.Magnitude
	if distance <= 1e-4 then
		pair.startPos = rawStart
		pair.endPos = rawEnd
		pair.midPos = rawStart
		pair.halfLength = 0
		return true
	end

	local dir = delta / distance
	local startInset = getHalfExtentAlongDirection(pair.startInstance, dir)
	local endInset = getHalfExtentAlongDirection(pair.endInstance, dir)
	if startInset + endInset < distance - 0.5 then
		pair.startPos = rawStart + dir * startInset
		pair.endPos = rawEnd - dir * endInset
	else
		pair.startPos = rawStart
		pair.endPos = rawEnd
	end
	pair.midPos = (pair.startPos + pair.endPos) * 0.5
	pair.halfLength = (pair.endPos - pair.startPos).Magnitude * 0.5
	return true
end

local function computeInitialDelay(order: number): number
	-- Stagger odd vs even pairs by half a cycle so they alternate cleanly after starting Safe.
	return ((math.max(1, order) - 1) % 2) * (CYCLE_SECONDS * 0.5)
end

local function rebuildSortedPairs()
	table.clear(sortedPairs)
	for _, pair in pairsById do
		if pair.startInstance ~= nil and pair.endInstance ~= nil then
			if recomputePairEndpoints(pair) then
				table.insert(sortedPairs, pair)
			end
		end
	end
	table.sort(sortedPairs, function(a: LaserPair, b: LaserPair): boolean
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.pairId < b.pairId
	end)
end

local function makePayload(pair: LaserPair): LaserStatePayload
	return {
		state = pair.state,
		pairId = pair.pairId,
		order = pair.order,
		startPos = pair.startPos,
		endPos = pair.endPos,
		warningSeconds = WARNING_SECONDS,
	}
end

local function broadcastPairState(pair: LaserPair, targetPlayer: Player?)
	local remote = Remotes.GetEvent(Remotes.Names.LaserStateChanged)
	local payload = makePayload(pair)
	if targetPlayer ~= nil then
		remote:FireClient(targetPlayer, payload)
	else
		remote:FireAllClients(payload)
	end
end

local function setPairState(pair: LaserPair, nextState: Types.LaserState, forceBroadcast: boolean?)
	if pair.state == nextState and not forceBroadcast then
		return
	end
	pair.state = nextState
	broadcastPairState(pair)
end

local function resetPairToSafe(pair: LaserPair, forceBroadcast: boolean?)
	local changed = pair.state ~= "Safe"
	pair.state = "Safe"
	pair.phaseElapsed = 0
	pair.initialDelayRemaining = computeInitialDelay(pair.order)
	if changed or forceBroadcast then
		broadcastPairState(pair)
	end
end

local function resetAllPairs(forceBroadcast: boolean?)
	table.clear(lastHitAt)
	for _, pair in sortedPairs do
		resetPairToSafe(pair, forceBroadcast)
	end
	-- Also clear any incomplete pair entries that might still be tracked.
	for _, pair in pairsById do
		if pair.startInstance == nil or pair.endInstance == nil then
			pair.state = "Safe"
			pair.phaseElapsed = 0
			pair.initialDelayRemaining = computeInitialDelay(pair.order)
		end
	end
end

local function bindMount(instance: Instance)
	local pairIdAttr = instance:GetAttribute(Tags.Attributes.PairId)
	local roleAttr = instance:GetAttribute(Tags.Attributes.Role)
	if type(pairIdAttr) ~= "string" or pairIdAttr == "" then
		return
	end
	if roleAttr ~= "Start" and roleAttr ~= "End" then
		return
	end

	local chapter = resolveMountChapter(instance)
	local groupAttr = instance:GetAttribute(Tags.Attributes.GroupId)
	local groupId = if type(groupAttr) == "string" and groupAttr ~= "" then groupAttr else nil
	local orderAttr = instance:GetAttribute(Tags.Attributes.Order)
	local order = if type(orderAttr) == "number" then orderAttr else 1

	local pair = pairsById[pairIdAttr]
	if pair == nil then
		pair = {
			pairId = pairIdAttr,
			groupId = groupId,
			chapter = chapter,
			order = order,
			startInstance = nil,
			endInstance = nil,
			startPos = Vector3.zero,
			endPos = Vector3.zero,
			midPos = Vector3.zero,
			halfLength = 0,
			state = "Safe",
			phaseElapsed = 0,
			initialDelayRemaining = computeInitialDelay(order),
		}
		pairsById[pairIdAttr] = pair
	else
		pair.chapter = chapter
		if groupId ~= nil then
			pair.groupId = groupId
		end
		if type(orderAttr) == "number" then
			pair.order = order
		end
	end

	if roleAttr == "Start" then
		pair.startInstance = instance
	else
		pair.endInstance = instance
	end

	rebuildSortedPairs()

	if started and pair.startInstance ~= nil and pair.endInstance ~= nil then
		resetPairToSafe(pair, true)
	end
end

local function unbindMount(instance: Instance)
	local pairIdAttr = instance:GetAttribute(Tags.Attributes.PairId)
	if type(pairIdAttr) ~= "string" then
		return
	end
	local pair = pairsById[pairIdAttr]
	if pair == nil then
		return
	end

	local wasComplete = pair.startInstance ~= nil and pair.endInstance ~= nil
	if pair.startInstance == instance then
		pair.startInstance = nil
	end
	if pair.endInstance == instance then
		pair.endInstance = nil
	end

	if wasComplete and (pair.startInstance == nil or pair.endInstance == nil) then
		setPairState(pair, "Safe", true)
	end

	if pair.startInstance == nil and pair.endInstance == nil then
		pairsById[pairIdAttr] = nil
	end

	rebuildSortedPairs()
end

local function pointToSegmentClosest(
	point: Vector3,
	segStart: Vector3,
	segEnd: Vector3
): (Vector3, number)
	local segment = segEnd - segStart
	local lengthSq = segment:Dot(segment)
	if lengthSq <= 1e-6 then
		return segStart, (point - segStart).Magnitude
	end
	local t = math.clamp((point - segStart):Dot(segment) / lengthSq, 0, 1)
	local closest = segStart + segment * t
	return closest, (point - closest).Magnitude
end

local function hasClearLineFromMount(pair: LaserPair, hitPoint: Vector3, character: Model): boolean
	local exclude: { Instance } = { character }
	if pair.startInstance ~= nil then
		table.insert(exclude, pair.startInstance)
	end
	if pair.endInstance ~= nil then
		table.insert(exclude, pair.endInstance)
	end
	local clientFolder = Workspace:FindFirstChild(CLIENT_VISUALS_FOLDER_NAME)
	if clientFolder ~= nil then
		table.insert(exclude, clientFolder)
	end
	raycastParams.FilterDescendantsInstances = exclude

	local toPoint = hitPoint - pair.startPos
	if toPoint.Magnitude > 0.05 then
		local result = Workspace:Raycast(pair.startPos, toPoint, raycastParams)
		if result ~= nil and result.Instance.CanCollide then
			return false
		end
	end
	return true
end

local function checkCharacterHitByLaser(character: Model, pair: LaserPair): boolean
	for _, partName in BODY_PART_NAMES do
		local bodyPart = character:FindFirstChild(partName)
		if bodyPart ~= nil and bodyPart:IsA("BasePart") then
			local closest, dist =
				pointToSegmentClosest(bodyPart.Position, pair.startPos, pair.endPos)
			if dist <= BEAM_HIT_RADIUS then
				return hasClearLineFromMount(pair, closest, character)
			end
		end
	end
	return false
end

local function checkActiveHits(now: number)
	local activePlayers = RunStateService.GetActivePlayers()
	if #activePlayers == 0 then
		return
	end

	for _, player in activePlayers do
		local userId = player.UserId
		if RunStateService.IsSpectator(userId) then
			continue
		end

		local lastHit = lastHitAt[userId]
		if lastHit ~= nil and (now - lastHit) < HIT_DEBOUNCE_SECONDS then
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
		local rootPos = if root ~= nil and root:IsA("BasePart") then root.Position else nil

		for _, pair in sortedPairs do
			if pair.state ~= "Active" or not isPairActiveForCurrentChapter(pair) then
				continue
			end
			if rootPos ~= nil and (rootPos - pair.midPos).Magnitude > (pair.halfLength + 12) then
				continue
			end
			if checkCharacterHitByLaser(character, pair) then
				lastHitAt[userId] = now
				RunStateService.RespawnPlayerAtCheckpoint(player, "HitByLaser")
				break
			end
		end
	end
end

local function advancePair(pair: LaserPair, dt: number)
	local remaining = dt
	if pair.initialDelayRemaining > 0 then
		if remaining < pair.initialDelayRemaining then
			pair.initialDelayRemaining -= remaining
			setPairState(pair, "Safe", false)
			return
		end
		remaining -= pair.initialDelayRemaining
		pair.initialDelayRemaining = 0
	end

	if pair.state == "Safe" then
		pair.phaseElapsed += remaining
		if pair.phaseElapsed >= SAFE_SECONDS then
			pair.phaseElapsed = math.min(pair.phaseElapsed - SAFE_SECONDS, WARNING_SECONDS)
			setPairState(pair, "Warning", false)
		end
	elseif pair.state == "Warning" then
		pair.phaseElapsed += remaining
		if pair.phaseElapsed >= WARNING_SECONDS then
			pair.phaseElapsed = math.min(pair.phaseElapsed - WARNING_SECONDS, ACTIVE_SECONDS)
			setPairState(pair, "Active", false)
		end
	elseif pair.state == "Active" then
		pair.phaseElapsed += remaining
		if pair.phaseElapsed >= ACTIVE_SECONDS then
			pair.phaseElapsed = math.min(pair.phaseElapsed - ACTIVE_SECONDS, SAFE_SECONDS)
			setPairState(pair, "Safe", false)
		end
	end
end

local function onHeartbeat(dt: number)
	if #sortedPairs == 0 then
		return
	end

	local clampedDt = math.min(dt, MAX_FRAME_DT)
	local anyActive = false

	for _, pair in sortedPairs do
		if not isPairActiveForCurrentChapter(pair) then
			if pair.state ~= "Safe" then
				resetPairToSafe(pair, false)
			end
			continue
		end

		if pair.groupId ~= nil and disabledGroups[pair.groupId] == true then
			if pair.state ~= "Safe" then
				resetPairToSafe(pair, true)
			end
			continue
		end

		advancePair(pair, clampedDt)
		if pair.state == "Active" then
			anyActive = true
		end
	end

	if anyActive then
		checkActiveHits(os.clock())
	end
end

local function onPlayerAdded(player: Player)
	for _, pair in sortedPairs do
		broadcastPairState(pair, player)
	end
end

local function onPlayerRemoving(player: Player)
	lastHitAt[player.UserId] = nil
end

local function onRunReset(_runId: number, _chapterId: Types.ChapterId)
	table.clear(disabledGroups)
	resetAllPairs(true)
end

function LaserHazardService.SetGroupDisabled(groupId: string, disabled: boolean)
	if groupId == "" then
		return
	end
	if disabled then
		disabledGroups[groupId] = true
	else
		disabledGroups[groupId] = nil
	end

	for _, pair in sortedPairs do
		if pair.groupId == groupId then
			resetPairToSafe(pair, true)
		end
	end
end

function LaserHazardService.IsGroupDisabled(groupId: string): boolean
	return disabledGroups[groupId] == true
end

function LaserHazardService.Init()
	-- Mount discovery runs in Start() after graybox builders finish.
end

function LaserHazardService.Start()
	if started then
		return
	end
	started = true

	for _, instance in CollectionService:GetTagged(Tags.Names.LaserEmitter) do
		bindMount(instance)
	end

	table.insert(
		connections,
		CollectionService:GetInstanceAddedSignal(Tags.Names.LaserEmitter):Connect(bindMount)
	)
	table.insert(
		connections,
		CollectionService:GetInstanceRemovedSignal(Tags.Names.LaserEmitter):Connect(unbindMount)
	)
	table.insert(connections, Players.PlayerAdded:Connect(onPlayerAdded))
	table.insert(connections, Players.PlayerRemoving:Connect(onPlayerRemoving))
	table.insert(connections, RunStateService.OnRunReset:Connect(onRunReset))

	resetAllPairs(true)

	heartbeatConnection = RunService.Heartbeat:Connect(onHeartbeat)
end

function LaserHazardService.Stop()
	if not started then
		return
	end
	started = false

	if heartbeatConnection ~= nil then
		heartbeatConnection:Disconnect()
		heartbeatConnection = nil
	end

	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)

	resetAllPairs(true)
	table.clear(lastHitAt)
end

return LaserHazardService
