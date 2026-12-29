--!strict

local SoundService = game:GetService("SoundService")

local CueController = require(script.Parent:WaitForChild("CueController"))

--[[
	Chapter 1 Audio Asset Drop-In Map
	---------------------------------
	All soundId entries intentionally remain "" until verified, owned or Creator
	Store audio assets are uploaded for this experience (avoiding broken 403
	asset loads in Studio Output). Replace any empty string below with its
	uploaded "rbxassetid://<id>" string to enable SFX while preserving every
	paired accessible visual cue glyph, shape, label, and color.

	  ComputerAssemble  -> makeshift computer power-on & assembly chime
	  ComputerSend      -> keyboard/message send confirm chime
	  ArrestCut         -> brief prison alarm sting / siren pulse
	  ItemPickup        -> crisp metallic shard / shovel pickup chime
	  GrateOpen         -> heavy iron cell door / grate slide & clank
	  CheckpointReached -> uplifting checkpoint ding
	  GuardAlert        -> short guard whistle / alert chirp
	  LaserWarning      -> rising security laser charge hum
	  PlushieSqueak     -> comic rubber plushie squeak
	  RatCharge         -> giant sewer rat charge screech
	  RatHit            -> heavy grate slam / stunned impact thud
	  BaoRadio          -> short maintenance radio static crackle + squelch
	  ChapterComplete   -> chapter escape clear fanfare
	  GuardCorridor     -> subtle low radio click (transition cue)
	  MaintenanceRoom   -> subtle low radio click (transition cue)
	  SewerDrop         -> subtle drip / radio click (transition cue)
	  RatArenaEntry     -> subtle rumble / radio click (transition cue)
]]

local CHAPTER1_CUE_ORDER: { string } = table.freeze({
	"ComputerAssemble",
	"ComputerSend",
	"ArrestCut",
	"ItemPickup",
	"GrateOpen",
	"CheckpointReached",
	"GuardAlert",
	"LaserWarning",
	"PlushieSqueak",
	"RatCharge",
	"RatHit",
	"BaoRadio",
	"ChapterComplete",
	"GuardCorridor",
	"ControlRoom",
	"GarageTrap",
	"DigProgress",
	"MaintenanceRoom",
	"SewerDrop",
	"RatArenaEntry",
})

local CHAPTER1_CUES: { [string]: CueController.CueDefinition } = {
	ComputerAssemble = {
		soundId = "",
		volume = 0.7,
		playbackSpeed = 1.05,
		icon = "★",
		shape = "star",
		label = "COMPUTER BUILT",
		color = Color3.fromRGB(56, 189, 248),
		duration = 2.0,
	},
	ComputerSend = {
		soundId = "",
		volume = 0.55,
		playbackSpeed = 1.0,
		icon = "▶",
		shape = "circle",
		label = "MESSAGE SENT",
		color = Color3.fromRGB(56, 189, 248),
		duration = 1.6,
	},
	ArrestCut = {
		soundId = "",
		volume = 0.8,
		playbackSpeed = 0.95,
		icon = "!",
		shape = "triangle",
		label = "BUSTED!",
		color = Color3.fromRGB(248, 113, 113),
		duration = 2.0,
	},
	ItemPickup = {
		soundId = "",
		volume = 0.6,
		playbackSpeed = 1.1,
		icon = "◆",
		shape = "diamond",
		label = "ITEM FOUND",
		color = Color3.fromRGB(250, 204, 21),
		duration = 1.6,
	},
	GrateOpen = {
		soundId = "",
		volume = 0.75,
		playbackSpeed = 0.9,
		icon = "■",
		shape = "square",
		label = "GRATE OPEN",
		color = Color3.fromRGB(96, 165, 250),
		duration = 1.9,
	},
	CheckpointReached = {
		soundId = "",
		volume = 0.6,
		playbackSpeed = 1.05,
		icon = "◆",
		shape = "diamond",
		label = "CHECKPOINT",
		color = Color3.fromRGB(52, 211, 153),
		duration = 2.0,
	},
	GuardAlert = {
		soundId = "",
		volume = 0.75,
		playbackSpeed = 1.0,
		icon = "!",
		shape = "triangle",
		label = "GUARD ALERT",
		color = Color3.fromRGB(251, 191, 36),
		duration = 1.8,
	},
	LaserWarning = {
		soundId = "",
		volume = 0.65,
		playbackSpeed = 1.0,
		icon = "▲",
		shape = "triangle",
		label = "LASER WARNING",
		color = Color3.fromRGB(251, 146, 60),
		duration = 1.2,
	},
	PlushieSqueak = {
		soundId = "",
		volume = 0.7,
		playbackSpeed = 1.2,
		icon = "◎",
		shape = "circle",
		label = "SQUEAK!",
		color = Color3.fromRGB(244, 114, 182),
		duration = 1.3,
	},
	RatCharge = {
		soundId = "",
		volume = 0.8,
		playbackSpeed = 0.95,
		icon = "»",
		shape = "triangle",
		label = "RAT CHARGE",
		color = Color3.fromRGB(248, 113, 113),
		duration = 1.4,
	},
	RatHit = {
		soundId = "",
		volume = 0.85,
		playbackSpeed = 0.9,
		icon = "✦",
		shape = "star",
		label = "RAT SLAM!",
		color = Color3.fromRGB(52, 211, 153),
		duration = 1.8,
	},
	BaoRadio = {
		soundId = "",
		volume = 0.65,
		playbackSpeed = 1.0,
		icon = "♫",
		shape = "circle",
		label = "BAO RADIO",
		color = Color3.fromRGB(56, 189, 248),
		duration = 2.4,
	},
	ChapterComplete = {
		soundId = "",
		volume = 0.85,
		playbackSpeed = 1.0,
		icon = "★",
		shape = "star",
		label = "ESCAPED!",
		color = Color3.fromRGB(250, 204, 21),
		duration = 2.5,
	},
	-- Subtle transition cues paired with NarrativeBeatsService zones
	GuardCorridor = {
		soundId = "",
		volume = 0.35,
		playbackSpeed = 1.0,
		icon = "◈",
		shape = "diamond",
		label = "PATROL ZONE",
		color = Color3.fromRGB(251, 191, 36),
		duration = 1.8,
	},
	ControlRoom = {
		soundId = "",
		volume = 0.55,
		playbackSpeed = 1.0,
		icon = "◆",
		shape = "diamond",
		label = "CONTROL ROOM",
		color = Color3.fromRGB(56, 189, 248),
		duration = 2.0,
	},
	GarageTrap = {
		soundId = "",
		volume = 0.75,
		playbackSpeed = 0.95,
		icon = "!",
		shape = "triangle",
		label = "GARRISON TRAP!",
		color = Color3.fromRGB(248, 113, 113),
		duration = 2.2,
	},
	DigProgress = {
		soundId = "",
		volume = 0.55,
		playbackSpeed = 1.05,
		icon = "■",
		shape = "square",
		label = "DIGGING",
		color = Color3.fromRGB(250, 204, 21),
		duration = 1.6,
	},
	MaintenanceRoom = {
		soundId = "",
		volume = 0.35,
		playbackSpeed = 1.0,
		icon = "■",
		shape = "square",
		label = "MAINTENANCE",
		color = Color3.fromRGB(250, 204, 21),
		duration = 1.8,
	},
	SewerDrop = {
		soundId = "",
		volume = 0.4,
		playbackSpeed = 0.95,
		icon = "▲",
		shape = "triangle",
		label = "SEWER HAZARD",
		color = Color3.fromRGB(74, 222, 128),
		duration = 1.8,
	},
	RatArenaEntry = {
		soundId = "",
		volume = 0.45,
		playbackSpeed = 0.9,
		icon = "◉",
		shape = "circle",
		label = "RAT LAIR",
		color = Color3.fromRGB(248, 113, 113),
		duration = 2.0,
	},
}

local SOUND_GROUP_NAME = "EscapeCues"

local Chapter1AudioCues = {
	Priority = 45,
}

local registered = false
local started = false

local function readAudioStateSafely(): (boolean, Enum.ReverbType?)
	local isMuted = false
	local reverb: Enum.ReverbType? = nil

	local okReverb, reverbValue = pcall(function()
		return SoundService.AmbientReverb
	end)
	if okReverb then
		reverb = reverbValue
	end

	local okGroup, group = pcall(function()
		return SoundService:FindFirstChild(SOUND_GROUP_NAME)
	end)
	if okGroup and group ~= nil and group:IsA("SoundGroup") then
		local okVol, vol = pcall(function()
			return group.Volume
		end)
		if okVol and type(vol) == "number" and vol <= 0 then
			isMuted = true
		end
	end

	return isMuted, reverb
end

local function registerAllCues()
	if registered then
		return
	end
	registered = true

	-- Respect muted SoundGroup / AmbientReverb environment without ever throwing.
	readAudioStateSafely()

	for _, cueId in CHAPTER1_CUE_ORDER do
		local definition = CHAPTER1_CUES[cueId]
		if definition ~= nil then
			CueController.RegisterCue(cueId, definition)
		end
	end
end

function Chapter1AudioCues.IsAudioMuted(): boolean
	local isMuted = readAudioStateSafely()
	return isMuted
end

function Chapter1AudioCues.GetRegisteredCueIds(): { string }
	return table.clone(CHAPTER1_CUE_ORDER)
end

function Chapter1AudioCues.Init()
	registerAllCues()
end

function Chapter1AudioCues.Start()
	if not registered then
		registerAllCues()
	end
	if started then
		return
	end
	started = true
end

return Chapter1AudioCues
