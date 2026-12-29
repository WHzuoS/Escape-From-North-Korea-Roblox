--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local RunStateService = require(script.Parent:WaitForChild("RunStateService"))

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
}

export type RespawnHook = (
	player: Player,
	reason: Types.FailureReason,
	defaultCheckpointId: string
) -> string?

local HIGHLIGHT_NAME = "RespawnFailureHighlight"
local SPAWN_VERTICAL_OFFSET = Vector3.new(0, 4, 0)
local MAX_FAN_OUT_OFFSET = 1.5
local CHARACTER_RELOAD_MIN_BUDGET = 0.25
local RESTORE_SAFETY_MARGIN = 0.1
local FALLBACK_HIGHLIGHT_COLOR = Color3.fromRGB(248, 113, 113)

local FAILURE_HIGHLIGHT_COLORS: { [string]: Color3 } = {
	CaughtByGuard = Color3.fromRGB(251, 191, 36),
	CaughtBySoldiers = Color3.fromRGB(239, 68, 68),
	HitByLaser = Color3.fromRGB(239, 68, 68),
	FellInSewage = Color3.fromRGB(132, 204, 22),
	FellInPit = Color3.fromRGB(96, 165, 250),
	HitBySweeper = Color3.fromRGB(249, 115, 22),
	HitByRat = Color3.fromRGB(244, 63, 94),
	MansionDebris = Color3.fromRGB(249, 115, 22),
	MansionTimeout = Color3.fromRGB(220, 38, 38),
}

local function createSignal<T...>(): Signal<T...>
	local listeners: { (T...) -> () } = {}
	local signal = {} :: any

	function signal.Connect(_self: any, fn: (T...) -> ()): Connection
		table.insert(listeners, fn)
		local connection: Connection = {
			Connected = true,
			Disconnect = function(self: Connection)
				if not self.Connected then
					return
				end
				self.Connected = false
				local idx = table.find(listeners, fn)
				if idx ~= nil then
					table.remove(listeners, idx)
				end
			end,
		}
		return connection
	end

	function signal.Fire(_self: any, ...: T...)
		local snapshot = table.clone(listeners)
		for _, fn in snapshot do
			local ok, err = pcall(fn, ...)
			if not ok then
				warn(`[RespawnService] Signal listener error: {tostring(err)}`)
			end
		end
	end

	return signal :: Signal<T...>
end

local OnPlayerRespawned: Signal<number, Types.FailureReason, number, string> = createSignal()

local RespawnService = {
	Priority = 10,
	OnPlayerRespawned = OnPlayerRespawned,
}

local initialized = false
local started = false
local nextToken = 0
local checkpointResolver: RespawnHook? = nil

local respawningByUserId: { [number]: boolean } = {}
local respawnTokensByUserId: { [number]: number } = {}
local invulnerableByUserId: { [number]: boolean } = {}
local invulnerableUntilByUserId: { [number]: number } = {}
local invulnTokensByUserId: { [number]: number } = {}
local activeHighlightsByUserId: { [number]: Highlight } = {}
local frozenRootsByUserId: { [number]: BasePart } = {}

local playerRemovingConnection: RBXScriptConnection? = nil
local runResetConnection: RunStateService.Connection? = nil

local function allocateToken(): number
	nextToken += 1
	return nextToken
end

local function destroyHighlight(userId: number)
	local highlight = activeHighlightsByUserId[userId]
	if highlight ~= nil then
		activeHighlightsByUserId[userId] = nil
		if highlight.Parent ~= nil then
			highlight:Destroy()
		end
	end
end

local function releaseFrozenRoot(userId: number)
	local rootPart = frozenRootsByUserId[userId]
	if rootPart ~= nil then
		frozenRootsByUserId[userId] = nil
		if rootPart.Parent ~= nil then
			rootPart.Anchored = false
		end
	end
end

local function clearPlayerState(userId: number)
	respawningByUserId[userId] = nil
	respawnTokensByUserId[userId] = nil
	invulnerableByUserId[userId] = nil
	invulnerableUntilByUserId[userId] = nil
	invulnTokensByUserId[userId] = nil
	destroyHighlight(userId)
	releaseFrozenRoot(userId)
end

local function clearAllPlayerStates()
	local userIds: { number } = {}
	local seen: { [number]: boolean } = {}

	local function recordKeys(map: { [number]: any })
		for userId in map do
			if not seen[userId] then
				seen[userId] = true
				table.insert(userIds, userId)
			end
		end
	end

	recordKeys(respawningByUserId)
	recordKeys(respawnTokensByUserId)
	recordKeys(invulnerableByUserId)
	recordKeys(invulnerableUntilByUserId)
	recordKeys(invulnTokensByUserId)
	recordKeys(activeHighlightsByUserId)
	recordKeys(frozenRootsByUserId)

	for _, userId in userIds do
		clearPlayerState(userId)
	end
end

local function findTaggedPad(tagName: string, chapterId: string, checkpointId: string?): Instance?
	local tagged = CollectionService:GetTagged(tagName)
	local chapterFallback: Instance? = nil

	for _, instance in tagged do
		local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
		if chapterAttr ~= chapterId then
			continue
		end

		if checkpointId ~= nil then
			local idAttr = instance:GetAttribute(Tags.Attributes.Id)
			if idAttr == checkpointId then
				return instance
			end
		elseif chapterFallback == nil then
			chapterFallback = instance
		end
	end

	return chapterFallback
end

local function getPadCFrameAndRadius(instance: Instance): (CFrame?, number)
	if instance:IsA("BasePart") then
		local minAxis = math.min(instance.Size.X, instance.Size.Z)
		local safeRadius = math.clamp(minAxis * 0.5 - 1.5, 0, MAX_FAN_OUT_OFFSET)
		return instance.CFrame + SPAWN_VERTICAL_OFFSET, safeRadius
	elseif instance:IsA("Model") then
		return instance:GetPivot() + SPAWN_VERTICAL_OFFSET, MAX_FAN_OUT_OFFSET
	end
	return nil, 0
end

local function computeFanOutOffset(userId: number, maxRadius: number): Vector3
	if maxRadius <= 0 then
		return Vector3.zero
	end

	local participants = RunStateService.GetActiveParticipants()
	local count = #participants
	if count <= 1 then
		return Vector3.zero
	end

	local index = table.find(participants, userId)
	if index == nil then
		return Vector3.zero
	end

	local angle = ((index - 1) / count) * math.pi * 2
	return Vector3.new(math.cos(angle) * maxRadius, 0, math.sin(angle) * maxRadius)
end

local function resolveCheckpointCFrame(
	userId: number,
	chapterId: string,
	checkpointId: string
): CFrame?
	local targetPad = findTaggedPad(Tags.Names.Checkpoint, chapterId, checkpointId)
	if targetPad == nil then
		targetPad = findTaggedPad(Tags.Names.SpawnPoint, chapterId, nil)
	end
	if targetPad == nil then
		targetPad = findTaggedPad(Tags.Names.Checkpoint, chapterId, nil)
	end
	if targetPad == nil then
		return nil
	end

	local baseCFrame, safeRadius = getPadCFrameAndRadius(targetPad)
	if baseCFrame == nil then
		return nil
	end

	local offset = computeFanOutOffset(userId, safeRadius)
	return baseCFrame * CFrame.new(offset)
end

local function buildFailurePayload(
	reason: Types.FailureReason,
	restoreSeconds: number
): Types.FailurePayload
	local info = Strings.Failures[reason]
	return {
		reason = reason,
		title = if info ~= nil then info.title else tostring(reason),
		detail = if info ~= nil then info.detail else "",
		icon = if info ~= nil then info.icon else "hazard",
		restoreSeconds = restoreSeconds,
	}
end

local function attachFailureHighlight(userId: number, character: Model, reason: Types.FailureReason)
	destroyHighlight(userId)

	local existing = character:FindFirstChild(HIGHLIGHT_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local color = FAILURE_HIGHLIGHT_COLORS[reason] or FALLBACK_HIGHLIGHT_COLOR
	local highlight = Instance.new("Highlight")
	highlight.Name = HIGHLIGHT_NAME
	highlight.FillColor = color
	highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
	highlight.FillTransparency = 0.42
	highlight.OutlineTransparency = 0
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Adornee = character
	highlight.Parent = character

	activeHighlightsByUserId[userId] = highlight
end

local function grantInvulnerability(userId: number)
	local duration = math.max(0, ChapterConfig.RespawnInvulnerabilitySeconds)
	if duration <= 0 then
		return
	end

	local token = allocateToken()
	invulnTokensByUserId[userId] = token
	invulnerableByUserId[userId] = true
	invulnerableUntilByUserId[userId] = os.clock() + duration

	task.delay(duration, function()
		if invulnTokensByUserId[userId] == token then
			invulnerableByUserId[userId] = nil
			invulnerableUntilByUserId[userId] = nil
			invulnTokensByUserId[userId] = nil
		end
	end)
end

local function sendActiveObjectiveToPlayer(player: Player, chapterId: Types.ChapterId)
	local objectiveId = RunStateService.GetObjective()
	local payload: Types.ObjectivePayload = {
		objectiveId = objectiveId,
		text = Strings.GetObjective(objectiveId),
		chapterId = chapterId,
	}
	Remotes.GetEvent(Remotes.Names.ObjectiveChanged):FireClient(player, payload)
end

local function reloadCharacterWithinBudget(player: Player, deadline: number): Model?
	local remaining = deadline - os.clock()
	if remaining <= 0 or player.Parent == nil then
		return nil
	end

	local loadedCharacter: Model? = nil
	local addedConn = player.CharacterAdded:Connect(function(newChar: Model)
		loadedCharacter = newChar
	end)

	local loadOk = pcall(function()
		player:LoadCharacter()
	end)

	if loadOk then
		while loadedCharacter == nil and os.clock() < deadline and player.Parent ~= nil do
			if player.Character ~= nil then
				local hum = player.Character:FindFirstChildOfClass("Humanoid")
				if hum ~= nil and hum.Health > 0 then
					loadedCharacter = player.Character
					break
				end
			end
			task.wait(0.05)
		end
	end

	addedConn:Disconnect()
	return loadedCharacter or player.Character
end

local function connectLifecycleListeners()
	if playerRemovingConnection == nil then
		playerRemovingConnection = Players.PlayerRemoving:Connect(function(player: Player)
			clearPlayerState(player.UserId)
		end)
	end

	if runResetConnection == nil then
		runResetConnection = RunStateService.OnRunReset:Connect(
			function(_runId: number, _chapterId: Types.ChapterId)
				clearAllPlayerStates()
			end
		)
	end
end

function RespawnService.Init()
	if initialized then
		return
	end
	initialized = true

	RunStateService.RegisterRespawnHandler(RespawnService.RespawnPlayer)
	connectLifecycleListeners()
end

function RespawnService.Start()
	if not initialized then
		RespawnService.Init()
	end
	if started then
		return
	end
	started = true

	connectLifecycleListeners()
end

function RespawnService.SetRespawnHook(fn: RespawnHook?)
	checkpointResolver = fn
end

function RespawnService.IsPlayerRespawning(userId: number): boolean
	return respawningByUserId[userId] == true
end

function RespawnService.IsPlayerInvulnerable(userId: number): boolean
	if invulnerableByUserId[userId] ~= true then
		return false
	end

	local untilTime = invulnerableUntilByUserId[userId]
	if untilTime == nil or os.clock() >= untilTime then
		invulnerableByUserId[userId] = nil
		invulnerableUntilByUserId[userId] = nil
		invulnTokensByUserId[userId] = nil
		return false
	end

	return true
end

function RespawnService.RespawnPlayer(player: Player, reason: Types.FailureReason)
	if typeof(player) ~= "Instance" or not player:IsA("Player") or player.Parent == nil then
		return
	end

	local userId = player.UserId
	if respawningByUserId[userId] then
		return
	end

	if reason ~= "MansionTimeout" and RespawnService.IsPlayerInvulnerable(userId) then
		return
	end

	if RunStateService.IsSpectator(userId) then
		return
	end

	local hitTime = os.clock()
	local myToken = allocateToken()
	respawningByUserId[userId] = true
	respawnTokensByUserId[userId] = myToken

	local maxRestoreSeconds = math.max(0.2, ChapterConfig.MaxRespawnRestoreSeconds)
	local freezeSeconds = math.clamp(
		ChapterConfig.RespawnFreezeSeconds,
		0,
		math.max(0, maxRestoreSeconds - RESTORE_SAFETY_MARGIN)
	)
	local hardDeadline = hitTime + math.max(0.1, maxRestoreSeconds - RESTORE_SAFETY_MARGIN)

	local payload = buildFailurePayload(reason, freezeSeconds)
	Remotes.GetEvent(Remotes.Names.FailureFeedback):FireClient(player, payload)

	local character = player.Character
	if character ~= nil and character.Parent ~= nil then
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if rootPart ~= nil and rootPart:IsA("BasePart") then
			rootPart.AssemblyLinearVelocity = Vector3.zero
			rootPart.AssemblyAngularVelocity = Vector3.zero
			rootPart.Anchored = true
			frozenRootsByUserId[userId] = rootPart
		end
		attachFailureHighlight(userId, character, reason)
	end

	task.spawn(function()
		local targetCheckpointId = RunStateService.GetPlayerCheckpoint(userId)
		local aborted = false

		local ok, err = pcall(function()
			if freezeSeconds > 0 then
				task.wait(freezeSeconds)
			end

			if respawnTokensByUserId[userId] ~= myToken or player.Parent == nil then
				aborted = true
				return
			end

			local chapterId = RunStateService.GetChapterId()
			local defaultCheckpointId = RunStateService.GetPlayerCheckpoint(userId)
			targetCheckpointId = defaultCheckpointId

			local hook = checkpointResolver
			if hook ~= nil then
				local hookOk, resolved = pcall(hook, player, reason, defaultCheckpointId)
				if hookOk and type(resolved) == "string" and resolved ~= "" then
					targetCheckpointId = resolved
				elseif not hookOk then
					warn(`[RespawnService] Respawn hook error: {tostring(resolved)}`)
				end
			end

			local targetCFrame = resolveCheckpointCFrame(userId, chapterId, targetCheckpointId)

			local activeCharacter = player.Character
			local humanoid = if activeCharacter ~= nil
				then activeCharacter:FindFirstChildOfClass("Humanoid")
				else nil

			if
				activeCharacter == nil
				or activeCharacter.Parent == nil
				or humanoid == nil
				or humanoid.Health <= 0
			then
				local budgetDeadline =
					math.max(hardDeadline, os.clock() + CHARACTER_RELOAD_MIN_BUDGET)
				activeCharacter = reloadCharacterWithinBudget(player, budgetDeadline)
				if respawnTokensByUserId[userId] ~= myToken or player.Parent == nil then
					aborted = true
					return
				end
				humanoid = if activeCharacter ~= nil
					then activeCharacter:FindFirstChildOfClass("Humanoid")
					else nil
			end

			if activeCharacter ~= nil and activeCharacter.Parent ~= nil then
				local rootPart = activeCharacter:FindFirstChild("HumanoidRootPart")
				if rootPart == nil then
					local waitBudget = math.max(0.05, hardDeadline - os.clock())
					local waited = activeCharacter:WaitForChild("HumanoidRootPart", waitBudget)
					if waited ~= nil and waited:IsA("BasePart") then
						rootPart = waited
					end
				end

				if humanoid ~= nil and humanoid.Health > 0 then
					humanoid.Health = humanoid.MaxHealth
				end

				if targetCFrame ~= nil then
					activeCharacter:PivotTo(targetCFrame)
				end

				if rootPart ~= nil and rootPart:IsA("BasePart") then
					rootPart.AssemblyLinearVelocity = Vector3.zero
					rootPart.AssemblyAngularVelocity = Vector3.zero
					rootPart.Anchored = false
				end
			end

			releaseFrozenRoot(userId)
			destroyHighlight(userId)

			sendActiveObjectiveToPlayer(player, chapterId)
			grantInvulnerability(userId)
		end)

		if respawnTokensByUserId[userId] == myToken then
			respawningByUserId[userId] = nil
			respawnTokensByUserId[userId] = nil
			releaseFrozenRoot(userId)
			destroyHighlight(userId)
		end

		if not ok then
			warn(`[RespawnService] Respawn flow failed for {userId}: {tostring(err)}`)
		end

		if not aborted and player.Parent ~= nil then
			local durationSeconds = os.clock() - hitTime
			OnPlayerRespawned:Fire(userId, reason, durationSeconds, targetCheckpointId)
		end
	end)
end

return RespawnService
