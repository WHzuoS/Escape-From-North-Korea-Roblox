--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Strings = require(Shared:WaitForChild("Strings"))
local Tags = require(Shared:WaitForChild("Tags"))
local Types = require(Shared:WaitForChild("Types"))

local ServerRoot = script.Parent.Parent.Parent
local Services = ServerRoot:WaitForChild("Services")
local RunStateService = require(Services:WaitForChild("RunStateService"))

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Fire: (self: Signal<T...>, T...) -> (),
}

type BeatConfig = {
	id: string,
	speaker: string,
	message: string,
	icon: string,
	shape: string,
	colorHex: string,
	duration: number,
}

local CHAPTER_NAME: Types.ChapterId = ChapterConfig.Chapters.Chapter1
local OPENING_INTRO_BEAT_ID = "OpeningIntro"
local BAO_RADIO_BEAT_ID = "BaoRadio"
local OPENING_INTRO_DELAY_SECONDS = 0.6
local BAO_RADIO_DELAY_SECONDS = 2.2

local BEAT_CONFIGS: { [string]: BeatConfig } = {
	OpeningIntro = {
		id = "Narrative",
		speaker = Strings.Characters.System,
		message = Strings.Narrative.OpeningIntro,
		icon = "chat",
		shape = "diamond",
		colorHex = "#38BDF8",
		duration = 4.5,
	},
	CellblockEntry = {
		id = "GuardCorridor",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.CellblockEntry,
		icon = "flashlight",
		shape = "diamond",
		colorHex = "#FBBF24",
		duration = 4.5,
	},
	GuardCorridor = {
		id = "GuardCorridor",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.GuardCorridor,
		icon = "flashlight",
		shape = "diamond",
		colorHex = "#FBBF24",
		duration = 4.0,
	},
	UpperWalkway = {
		id = "ControlRoom",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.UpperWalkway,
		icon = "flashlight",
		shape = "diamond",
		colorHex = "#60A5FA",
		duration = 4.5,
	},
	ControlRoomReached = {
		id = "ControlRoom",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.ControlRoomReached,
		icon = "star",
		shape = "diamond",
		colorHex = "#38BDF8",
		duration = 4.5,
	},
	GarageTrapGag = {
		id = "GarageTrap",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.GarageTrapGag,
		icon = "warning",
		shape = "triangle",
		colorHex = "#F87171",
		duration = 4.5,
	},
	DigShaftRoom = {
		id = "DigProgress",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.DigShaftRoom,
		icon = "tool",
		shape = "square",
		colorHex = "#FACC15",
		duration = 4.5,
	},
	SecurityCatwalk = {
		id = "SecurityCatwalk",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.SecurityCatwalk,
		icon = "hazard",
		shape = "diamond",
		colorHex = "#60A5FA",
		duration = 4.5,
	},
	MaintenanceRoom = {
		id = "MaintenanceRoom",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.MaintenanceRoom,
		icon = "tool",
		shape = "square",
		colorHex = "#FACC15",
		duration = 4.0,
	},
	SewerDrop = {
		id = "SewerDrop",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.SewerDrop,
		icon = "hazard",
		shape = "triangle",
		colorHex = "#4ADE80",
		duration = 4.0,
	},
	SewerMidpoint = {
		id = "SewerMidpoint",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.SewerMidpoint,
		icon = "hazard",
		shape = "triangle",
		colorHex = "#FACC15",
		duration = 4.5,
	},
	RatArenaEntry = {
		id = "RatArenaEntry",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.RatArenaEntry,
		icon = "rat",
		shape = "circle",
		colorHex = "#F87171",
		duration = 5.0,
	},
	EscapeShaft = {
		id = "EscapeShaft",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.EscapeShaft,
		icon = "star",
		shape = "star",
		colorHex = "#34D399",
		duration = 4.0,
	},
	MansionFoyer = {
		id = "MansionFoyer",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.MansionFoyer,
		icon = "chat",
		shape = "diamond",
		colorHex = "#FACC15",
		duration = 4.5,
	},
	MansionGallery = {
		id = "MansionGallery",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.MansionGallery,
		icon = "laser",
		shape = "triangle",
		colorHex = "#F87171",
		duration = 4.5,
	},
	MansionCourtyard = {
		id = "MansionCourtyard",
		speaker = Strings.Characters.BigBao,
		message = Strings.Narrative.MansionCourtyard,
		icon = "alarm",
		shape = "triangle",
		colorHex = "#FB923C",
		duration = 4.5,
	},
}

local BAO_RADIO_CONFIG: BeatConfig = {
	id = "BaoRadio",
	speaker = Strings.Characters.BigBao,
	message = Strings.Narrative.BaoMaintenanceRadio,
	icon = "radio",
	shape = "circle",
	colorHex = "#38BDF8",
	duration = 5.5,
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
				warn(`[NarrativeBeatsService] Signal listener error: {tostring(err)}`)
			end
		end
	end

	return signal :: Signal<T...>
end

local OnBeatTriggered: Signal<string, number?> = createSignal()

local NarrativeBeatsService = {
	Priority = 45,
	OnBeatTriggered = OnBeatTriggered,
}

local initialized = false
local started = false
local runToken = 0
local baoRadioScheduled = false

local triggeredBeats: { [string]: boolean } = {}
local zoneConnections: { [Instance]: RBXScriptConnection } = {}
local sewerExitConnections: { [Instance]: RBXScriptConnection } = {}

local function isChapter1(): boolean
	return RunStateService.GetChapterId() == CHAPTER_NAME
end

local function matchesChapter1(instance: Instance): boolean
	return instance:GetAttribute(Tags.Attributes.Chapter) == CHAPTER_NAME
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

local function isEligibleParticipant(player: Player): boolean
	if RunStateService.IsSpectator(player.UserId) then
		return false
	end
	if RunStateService.IsActiveParticipant(player.UserId) then
		return true
	end
	return Workspace:GetAttribute("PartyLifecycleManaged") ~= true
end

local function hasEligiblePlayerInServer(): boolean
	if #RunStateService.GetActivePlayers() > 0 then
		return true
	end
	if Workspace:GetAttribute("PartyLifecycleManaged") == true then
		return false
	end
	for _, player in Players:GetPlayers() do
		if not RunStateService.IsSpectator(player.UserId) then
			return true
		end
	end
	return false
end

local function buildCuePayload(config: BeatConfig): Types.CuePayload
	return {
		id = config.id,
		speaker = config.speaker,
		message = config.message,
		icon = config.icon,
		shape = config.shape,
		colorHex = config.colorHex,
		duration = config.duration,
	}
end

local function triggerBeat(beatId: string, actorUserId: number?, expectedChapter: string?): boolean
	local config = BEAT_CONFIGS[beatId]
	if config == nil then
		return false
	end
	if triggeredBeats[beatId] then
		return false
	end
	local chapterToMatch = expectedChapter or CHAPTER_NAME
	if
		RunStateService.GetChapterId() ~= chapterToMatch
		or RunStateService.GetPhase() ~= "Active"
	then
		return false
	end

	triggeredBeats[beatId] = true
	RunStateService.SendNarrativeCue(buildCuePayload(config))
	OnBeatTriggered:Fire(beatId, actorUserId)

	if
		beatId == "MaintenanceRoom"
		and not RunStateService.GetPartyFlag(ChapterConfig.Flags.HasShovel)
	then
		local currentObj = RunStateService.GetObjective()
		if
			currentObj == "CrossCatwalk"
			or currentObj == "CrossLaserRoom"
			or currentObj == "EnterSecurityWing"
		then
			RunStateService.SetObjective("FindShovel")
		end
	end

	return true
end

local function triggerBaoRadio(actorUserId: number?): boolean
	if not isChapter1() then
		return false
	end
	if RunStateService.GetPhase() == "Resetting" then
		return false
	end
	if triggeredBeats[BAO_RADIO_BEAT_ID] then
		return false
	end
	if not RunStateService.SetPartyFlag(ChapterConfig.Flags.BaoRadioPlayed, actorUserId) then
		return false
	end

	triggeredBeats[BAO_RADIO_BEAT_ID] = true
	RunStateService.SendNarrativeCue(buildCuePayload(BAO_RADIO_CONFIG))
	OnBeatTriggered:Fire(BAO_RADIO_BEAT_ID, actorUserId)
	return true
end

local function scheduleBaoRadio(actorUserId: number?)
	if not isChapter1() then
		return
	end
	if baoRadioScheduled or triggeredBeats[BAO_RADIO_BEAT_ID] then
		return
	end
	if RunStateService.GetPartyFlag(ChapterConfig.Flags.BaoRadioPlayed) then
		return
	end

	baoRadioScheduled = true
	local expectedToken = runToken

	task.delay(BAO_RADIO_DELAY_SECONDS, function()
		if runToken ~= expectedToken then
			return
		end
		if not isChapter1() or RunStateService.GetPhase() ~= "Active" then
			return
		end
		triggerBaoRadio(actorUserId)
	end)
end

local function scheduleOpeningIntro()
	if not isChapter1() then
		return
	end
	local expectedToken = runToken

	task.delay(OPENING_INTRO_DELAY_SECONDS, function()
		if runToken ~= expectedToken then
			return
		end
		if not isChapter1() or RunStateService.GetPhase() ~= "Active" then
			return
		end
		if triggeredBeats[OPENING_INTRO_BEAT_ID] then
			return
		end
		if RunStateService.GetPartyFlag(ChapterConfig.Flags.OpeningMessageSent) then
			return
		end
		if not hasEligiblePlayerInServer() then
			return
		end

		triggerBeat(OPENING_INTRO_BEAT_ID, nil)
	end)
end

local function handleZoneTouched(beatId: string, zoneChapter: string, hit: BasePart)
	if triggeredBeats[beatId] then
		return
	end
	if RunStateService.GetChapterId() ~= zoneChapter or RunStateService.GetPhase() ~= "Active" then
		return
	end
	local player = getAlivePlayerFromHit(hit)
	if player == nil or not isEligibleParticipant(player) then
		return
	end
	triggerBeat(beatId, player.UserId, zoneChapter)
end

local function bindNarrativeZone(instance: Instance)
	if zoneConnections[instance] ~= nil then
		return
	end
	if not instance:IsA("BasePart") then
		return
	end

	local chapterAttr = instance:GetAttribute(Tags.Attributes.Chapter)
	if type(chapterAttr) ~= "string" or chapterAttr == "" then
		return
	end

	local beatId = instance:GetAttribute(Tags.Attributes.BeatId)
	if type(beatId) ~= "string" or BEAT_CONFIGS[beatId] == nil then
		return
	end

	zoneConnections[instance] = instance.Touched:Connect(function(hit: BasePart)
		handleZoneTouched(beatId, chapterAttr, hit)
	end)
end

local function unbindNarrativeZone(instance: Instance)
	local conn = zoneConnections[instance]
	if conn ~= nil then
		conn:Disconnect()
		zoneConnections[instance] = nil
	end
end

local function handleSewerExitTouched(hit: BasePart)
	if not isChapter1() or RunStateService.GetPhase() == "Resetting" then
		return
	end
	if RunStateService.GetPartyFlag(ChapterConfig.Flags.BaoRadioPlayed) then
		return
	end
	local ratGateReady = RunStateService.IsGateOpened(ChapterConfig.Gates.RatExitGate)
		or RunStateService.GetPartyFlag(ChapterConfig.Flags.RatDefeated)
	if not ratGateReady then
		return
	end

	local player = getAlivePlayerFromHit(hit)
	if player == nil or not isEligibleParticipant(player) then
		return
	end

	triggerBaoRadio(player.UserId)
end

local function bindSewerExit(instance: Instance)
	if sewerExitConnections[instance] ~= nil then
		return
	end
	if not instance:IsA("BasePart") or not matchesChapter1(instance) then
		return
	end

	sewerExitConnections[instance] = instance.Touched:Connect(handleSewerExitTouched)
end

local function unbindSewerExit(instance: Instance)
	local conn = sewerExitConnections[instance]
	if conn ~= nil then
		conn:Disconnect()
		sewerExitConnections[instance] = nil
	end
end

local function onGateOpened(gateId: string, actorUserId: number?)
	if gateId == ChapterConfig.Gates.RatExitGate then
		scheduleBaoRadio(actorUserId)
	end
end

local function onFlagSet(flagId: string, actorUserId: number?)
	if flagId == ChapterConfig.Flags.RatDefeated then
		scheduleBaoRadio(actorUserId)
	end
end

local function onRunReset(_runId: number, chapterId: Types.ChapterId)
	runToken += 1
	baoRadioScheduled = false
	table.clear(triggeredBeats)

	if chapterId == CHAPTER_NAME then
		scheduleOpeningIntro()
	end
end

function NarrativeBeatsService.HasBeatPlayed(beatId: string): boolean
	return triggeredBeats[beatId] == true
end

function NarrativeBeatsService.Init()
	if initialized then
		return
	end
	initialized = true
end

function NarrativeBeatsService.Start()
	if not initialized then
		NarrativeBeatsService.Init()
	end
	if started then
		return
	end
	started = true

	for _, instance in CollectionService:GetTagged(Tags.Names.NarrativeZone) do
		bindNarrativeZone(instance)
	end
	for _, instance in CollectionService:GetTagged(Tags.Names.SewerExit) do
		bindSewerExit(instance)
	end

	CollectionService:GetInstanceAddedSignal(Tags.Names.NarrativeZone):Connect(bindNarrativeZone)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.NarrativeZone)
		:Connect(unbindNarrativeZone)
	CollectionService:GetInstanceAddedSignal(Tags.Names.SewerExit):Connect(bindSewerExit)
	CollectionService:GetInstanceRemovedSignal(Tags.Names.SewerExit):Connect(unbindSewerExit)

	RunStateService.OnGateOpened:Connect(onGateOpened)
	RunStateService.OnFlagSet:Connect(onFlagSet)
	RunStateService.OnRunReset:Connect(onRunReset)

	if isChapter1() then
		scheduleOpeningIntro()
	end
end

return NarrativeBeatsService
