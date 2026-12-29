--!strict

local RunService = game:GetService("RunService")
if not RunService:IsStudio() then
	return
end

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local ComputerAssemblyState = require(Shared:WaitForChild("ComputerAssemblyState"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local LEVELS_LOADED_TIMEOUT_SECONDS = 15
local LEVELS_LOADED_POLL_SECONDS = 0.05
local SPAWN_VERTICAL_OFFSET = Vector3.new(0, 3.5, 0)
local FAN_OUT_SPACING = 2.0

local WARP_ALIASES: { [string]: { checkpointId: Types.CheckpointId, chapterId: Types.ChapterId } } =
	{
		opening = { checkpointId = "Opening", chapterId = "Chapter1" },
		cell = { checkpointId = "Cell", chapterId = "Chapter1" },
		controlroom = { checkpointId = "ControlRoom", chapterId = "Chapter1" },
		securityoffice = { checkpointId = "SecurityOffice", chapterId = "Chapter1" },
		sewerentry = { checkpointId = "SewerEntry", chapterId = "Chapter1" },
		sewermid = { checkpointId = "SewerMid", chapterId = "Chapter1" },
		prerat = { checkpointId = "PreRat", chapterId = "Chapter1" },
		-- Legacy transition aliases
		prelaser = { checkpointId = "ControlRoom", chapterId = "Chapter1" },
		precatwalk = { checkpointId = "SecurityOffice", chapterId = "Chapter1" },
		mansionstart = { checkpointId = "MansionStart", chapterId = "Mansion" },
		mansiongallery = { checkpointId = "MansionGallery", chapterId = "Mansion" },
		mansionbedroom = { checkpointId = "MansionBedroom", chapterId = "Mansion" },
		mansioncourtyard = { checkpointId = "MansionCourtyard", chapterId = "Mansion" },
	}

local CHAPTER_ALIASES: { [string]: Types.ChapterId } = {
	chapter1 = "Chapter1",
	mansion = "Mansion",
}

local function safeRequire(instance: Instance?): any
	if instance == nil or not instance:IsA("ModuleScript") then
		return nil
	end
	local ok, result = pcall(function()
		return (require :: any)(instance)
	end)
	if not ok then
		warn(`[QA] Failed to require {instance:GetFullName()}: {tostring(result)}`)
		return nil
	end
	return result
end

local function waitForLevelsLoaded()
	local deadline = os.clock() + LEVELS_LOADED_TIMEOUT_SECONDS
	while Workspace:GetAttribute("LevelsLoaded") ~= true do
		if os.clock() >= deadline then
			warn(
				`[QA] Timed out after {LEVELS_LOADED_TIMEOUT_SECONDS}s waiting for LevelsLoaded == true`
			)
			return
		end
		task.wait(LEVELS_LOADED_POLL_SECONDS)
	end
end

local ServerRoot = script.Parent.Parent
local ServicesFolder = ServerRoot:WaitForChild("Services")

waitForLevelsLoaded()

local RunStateService = safeRequire(ServicesFolder:FindFirstChild("RunStateService"))
local RunStateModel = safeRequire(ServicesFolder:FindFirstChild("RunStateModel"))
local PlaytestTelemetryService =
	safeRequire(ServicesFolder:FindFirstChild("PlaytestTelemetryService"))

local ChaptersFolder = ServerRoot:FindFirstChild("Chapters")
local Chapter1Folder = if ChaptersFolder ~= nil
	then ChaptersFolder:FindFirstChild("Chapter1")
	else nil
local RatBossService = safeRequire(
	if Chapter1Folder ~= nil then Chapter1Folder:FindFirstChild("RatBossService") else nil
)

local function getInstanceCFrame(instance: Instance): CFrame?
	if instance:IsA("BasePart") then
		return instance.CFrame + SPAWN_VERTICAL_OFFSET
	elseif instance:IsA("Model") then
		return instance:GetPivot() + SPAWN_VERTICAL_OFFSET
	end
	return nil
end

local function findPadByIdAndChapter(
	tagName: string,
	checkpointId: string,
	chapterId: string
): Instance?
	for _, inst in CollectionService:GetTagged(tagName) do
		if
			inst:GetAttribute(Tags.Attributes.Id) == checkpointId
			and inst:GetAttribute(Tags.Attributes.Chapter) == chapterId
		then
			return inst
		end
	end
	return nil
end

local function findChapterSpawnPart(chapterId: string): BasePart?
	for _, inst in CollectionService:GetTagged(Tags.Names.SpawnPoint) do
		if inst:IsA("BasePart") and inst:GetAttribute(Tags.Attributes.Chapter) == chapterId then
			return inst
		end
	end
	return nil
end

local function teleportCharacter(player: Player, targetCFrame: CFrame): boolean
	local character = player.Character
	if character == nil then
		return false
	end

	character:PivotTo(targetCFrame)
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		rootPart.AssemblyLinearVelocity = Vector3.zero
		rootPart.AssemblyAngularVelocity = Vector3.zero
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if humanoid ~= nil and humanoid.Health > 0 then
		humanoid.Health = humanoid.MaxHealth
	end

	return true
end

local function resetLevelVisuals()
	local grayboxBuilders = ServerStorage:FindFirstChild("GrayboxBuilders")
	if grayboxBuilders == nil then
		warn("[QA] ServerStorage.GrayboxBuilders not found; skipping visual reset")
		return
	end

	local chapter1Builder = safeRequire(grayboxBuilders:FindFirstChild("Chapter1Builder"))
	if chapter1Builder ~= nil and type(chapter1Builder.ResetVisuals) == "function" then
		local ok, err = pcall(chapter1Builder.ResetVisuals)
		if not ok then
			warn(`[QA] Chapter1Builder.ResetVisuals failed: {tostring(err)}`)
		end
	end

	local mansionBuilder = safeRequire(grayboxBuilders:FindFirstChild("MansionBuilder"))
	if mansionBuilder ~= nil and type(mansionBuilder.ResetHallway) == "function" then
		local ok, err = pcall(mansionBuilder.ResetHallway)
		if not ok then
			warn(`[QA] MansionBuilder.ResetHallway failed: {tostring(err)}`)
		end
	end
end

local function printHelp()
	print(table.concat({
		"[QA] Studio Debug Commands:",
		"  /qa help",
		"  /qa warp <Opening|Cell|ControlRoom|SecurityOffice|SewerEntry|SewerMid|PreRat|MansionStart|MansionGallery|MansionBedroom|MansionCourtyard>",
		"  /qa resetrat",
		"  /qa wipe",
		"  /qa simgrab",
		"  /qa chapter <Chapter1|Mansion>",
		"  /qa telemetry",
	}, "\n"))
end

local function handleWarp(player: Player, targetArg: string?)
	if RunStateService == nil then
		warn("[QA] RunStateService unavailable")
		return
	end
	if targetArg == nil or targetArg == "" then
		print(
			"[QA] Usage: /qa warp <Opening|Cell|ControlRoom|SecurityOffice|SewerEntry|SewerMid|PreRat|MansionStart>"
		)
		return
	end

	local entry = WARP_ALIASES[string.lower(targetArg)]
	if entry == nil then
		print(
			`[QA] Unknown warp target "{targetArg}". Valid: Opening, Cell, ControlRoom, SecurityOffice, SewerEntry, SewerMid, PreRat, MansionStart`
		)
		return
	end

	local activeChapter = RunStateService.GetChapterId()
	if activeChapter ~= entry.chapterId then
		print(
			`[QA] {entry.checkpointId} belongs to {entry.chapterId} (active: {activeChapter}). Run /qa chapter {entry.chapterId} first.`
		)
		return
	end

	local pad = findPadByIdAndChapter(Tags.Names.Checkpoint, entry.checkpointId, entry.chapterId)
	if pad == nil then
		pad = findPadByIdAndChapter(Tags.Names.SpawnPoint, entry.checkpointId, entry.chapterId)
	end
	if pad == nil and (entry.checkpointId == "Opening" or entry.checkpointId == "MansionStart") then
		pad = findChapterSpawnPart(entry.chapterId)
	end

	if pad == nil then
		print(`[QA] Could not find pad for {entry.checkpointId} in {entry.chapterId}`)
		return
	end

	local targetCFrame = getInstanceCFrame(pad)
	if targetCFrame == nil then
		print(`[QA] Target pad {pad:GetFullName()} is not a BasePart or Model`)
		return
	end

	local didTeleport = teleportCharacter(player, targetCFrame)
	if not didTeleport then
		print(`[QA] {player.Name} has no active character to warp`)
		return
	end

	local updatedPlayer, updatedPartyBest =
		RunStateService.SetPlayerCheckpoint(player.UserId, entry.checkpointId)
	print(
		`[QA] Warped {player.Name} -> {entry.checkpointId} (checkpointUpdated={tostring(
			updatedPlayer
		)}, partyBest={tostring(updatedPartyBest)})`
	)
end

local function handleResetRat()
	if RatBossService == nil or type(RatBossService.ForceReset) ~= "function" then
		warn("[QA] RatBossService.ForceReset unavailable")
		return
	end
	RatBossService.ForceReset()
	print("[QA] Rat boss force-reset to Idle.")
end

local function handleWipe()
	if RatBossService == nil or type(RatBossService.TriggerWipeReset) ~= "function" then
		warn("[QA] RatBossService.TriggerWipeReset unavailable")
		return
	end
	RatBossService.TriggerWipeReset()
	print("[QA] Simulated full rat arena wipe reset.")
end

local function handleSimGrab()
	if RunStateModel == nil then
		warn("[QA] RunStateModel unavailable")
		return
	end

	local syntheticActors: { number } = { -901, -902, -903, -904, -905 }
	local model = RunStateModel.new(ChapterConfig, os.clock)
	for _, actorId in syntheticActors do
		model:AddParticipant(actorId)
	end

	local checks: { { label: string, kind: string, id: string } } = {
		{
			label = 'SetPartyFlag("HasComputerMonitor")',
			kind = "flag",
			id = ChapterConfig.Flags.HasComputerMonitor,
		},
		{
			label = 'SetPartyFlag("HasComputerKeyboard")',
			kind = "flag",
			id = ChapterConfig.Flags.HasComputerKeyboard,
		},
		{
			label = 'SetPartyFlag("HasComputerTower")',
			kind = "flag",
			id = ChapterConfig.Flags.HasComputerTower,
		},
		{
			label = 'SetPartyFlag("HasComputerAntenna")',
			kind = "flag",
			id = ChapterConfig.Flags.HasComputerAntenna,
		},
		{
			label = 'SetPartyFlag("ComputerAssembled")',
			kind = "flag",
			id = ChapterConfig.Flags.ComputerAssembled,
		},
		{ label = 'SetPartyFlag("HasShard")', kind = "flag", id = ChapterConfig.Flags.HasShard },
		{ label = 'UnlockGate("CellDoor")', kind = "gate", id = ChapterConfig.Gates.CellDoor },
		{ label = 'SetPartyFlag("HasShovel")', kind = "flag", id = ChapterConfig.Flags.HasShovel },
		{ label = 'UnlockGate("SewerGrate")', kind = "gate", id = ChapterConfig.Gates.SewerGrate },
	}

	local allPassed = true
	print(`[QA] Running simgrab with {#syntheticActors} synthetic actors...`)

	for _, check in checks do
		local succeededCount = 0
		local completedCount = 0

		for _, actorId in syntheticActors do
			task.spawn(function()
				local ok: boolean
				if check.kind == "flag" then
					ok = model:SetPartyFlag(check.id, actorId)
				else
					ok = model:UnlockGate(check.id, actorId)
				end
				if ok then
					succeededCount += 1
				end
				completedCount += 1
			end)
		end

		local deadline = os.clock() + 1.0
		while completedCount < #syntheticActors and os.clock() < deadline do
			task.wait()
		end

		local status = if succeededCount == 1 then "PASS" else "FAIL"
		if succeededCount ~= 1 then
			allPassed = false
		end
		print(
			`[QA] [{status}] {check.label}: succeededCount={succeededCount} (actors={completedCount})`
		)
	end

	-- ComputerAssemblyState 5-actor concurrent piece collection, assembly & texting idempotency
	local assembly = ComputerAssemblyState.new()
	local assemblyChecks: { { label: string, run: () -> boolean } } = {}
	for _, pieceId in ComputerAssemblyState.PieceOrder do
		table.insert(assemblyChecks, {
			label = `ComputerAssemblyState:TryCollectPiece("{pieceId}")`,
			run = function()
				return assembly:TryCollectPiece(pieceId).accepted
			end,
		})
	end
	table.insert(assemblyChecks, {
		label = "ComputerAssemblyState:TryAssemble()",
		run = function()
			return assembly:TryAssemble().accepted
		end,
	})
	table.insert(assemblyChecks, {
		label = "ComputerAssemblyState:TrySendMessage()",
		run = function()
			return assembly:TrySendMessage().accepted
		end,
	})

	for _, check in assemblyChecks do
		local succeededCount = 0
		local completedCount = 0

		for _ = 1, #syntheticActors do
			task.spawn(function()
				if check.run() then
					succeededCount += 1
				end
				completedCount += 1
			end)
		end

		local deadline = os.clock() + 1.0
		while completedCount < #syntheticActors and os.clock() < deadline do
			task.wait()
		end

		local status = if succeededCount == 1 then "PASS" else "FAIL"
		if succeededCount ~= 1 then
			allPassed = false
		end
		print(
			`[QA] [{status}] {check.label}: succeededCount={succeededCount} (actors={completedCount})`
		)
	end

	print(
		`[QA] simgrab result: {if allPassed
			then "PASS (all succeededCount == 1)"
			else "FAIL (non-idempotent result detected)"}`
	)
end

local function handleChapterSwitch(targetArg: string?)
	if RunStateService == nil then
		warn("[QA] RunStateService unavailable")
		return
	end
	if targetArg == nil or targetArg == "" then
		print("[QA] Usage: /qa chapter <Chapter1|Mansion>")
		return
	end

	local targetChapter = CHAPTER_ALIASES[string.lower(targetArg)]
	if targetChapter == nil then
		print(`[QA] Unknown chapter "{targetArg}". Valid: Chapter1, Mansion`)
		return
	end

	resetLevelVisuals()
	Workspace:SetAttribute("ActiveChapter", targetChapter)
	local newRunId = RunStateService.RestartRun(targetChapter)

	local spawnPart = findChapterSpawnPart(targetChapter)
	if spawnPart ~= nil then
		local baseCFrame = spawnPart.CFrame + SPAWN_VERTICAL_OFFSET
		local allPlayers = Players:GetPlayers()
		local total = #allPlayers
		for index, p in allPlayers do
			local centered = index - (total + 1) / 2
			teleportCharacter(p, baseCFrame * CFrame.new(centered * FAN_OUT_SPACING, 0, 0))
		end
	else
		warn(`[QA] Missing SpawnPoint for chapter {targetChapter}`)
	end

	print(`[QA] Switched chapter -> {targetChapter} (runId={newRunId})`)
end

local function handleTelemetry()
	if
		PlaytestTelemetryService == nil
		or type(PlaytestTelemetryService.GetCurrentSummary) ~= "function"
		or type(PlaytestTelemetryService.FormatSummary) ~= "function"
	then
		warn("[QA] PlaytestTelemetryService unavailable")
		return
	end

	local summary = PlaytestTelemetryService.GetCurrentSummary()
	print(PlaytestTelemetryService.FormatSummary(summary))
end

local function onPlayerChatted(player: Player, message: string)
	local trimmed = string.match(message, "^%s*(.-)%s*$") or ""
	local tokens: { string } = {}
	for token in string.gmatch(trimmed, "%S+") do
		table.insert(tokens, token)
	end

	if #tokens == 0 or string.lower(tokens[1]) ~= "/qa" then
		return
	end

	local subcommand = if tokens[2] ~= nil then string.lower(tokens[2]) else "help"
	if subcommand == "help" then
		printHelp()
	elseif subcommand == "warp" then
		handleWarp(player, tokens[3])
	elseif subcommand == "resetrat" then
		handleResetRat()
	elseif subcommand == "wipe" then
		handleWipe()
	elseif subcommand == "simgrab" then
		handleSimGrab()
	elseif subcommand == "chapter" then
		handleChapterSwitch(tokens[3])
	elseif subcommand == "telemetry" then
		handleTelemetry()
	else
		print(`[QA] Unknown command "{tokens[2]}". Run /qa help for available commands.`)
	end
end

local chattedConnections: { [Player]: RBXScriptConnection } = {}

local function bindPlayer(player: Player)
	if chattedConnections[player] ~= nil then
		return
	end
	chattedConnections[player] = player.Chatted:Connect(function(message: string)
		onPlayerChatted(player, message)
	end)
end

Players.PlayerAdded:Connect(bindPlayer)
Players.PlayerRemoving:Connect(function(player: Player)
	local conn = chattedConnections[player]
	if conn ~= nil then
		conn:Disconnect()
		chattedConnections[player] = nil
	end
end)

for _, player in Players:GetPlayers() do
	bindPlayer(player)
end

print("[QA] Studio QA commands enabled. Type /qa help in chat.")
