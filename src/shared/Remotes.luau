--!strict

local Names = table.freeze({
	ObjectiveChanged = "ObjectiveChanged",
	CheckpointReached = "CheckpointReached",
	FailureFeedback = "FailureFeedback",
	NarrativeCue = "NarrativeCue",
	EncounterStateChanged = "EncounterStateChanged",
	ChapterCompleted = "ChapterCompleted",
	RequestRestartRun = "RequestRestartRun",
	RequestSwitchChapter = "RequestSwitchChapter",
	PartyStateChanged = "PartyStateChanged",
	MansionTimerChanged = "MansionTimerChanged",
	GuardStateChanged = "GuardStateChanged",
	LaserStateChanged = "LaserStateChanged",
	OpeningSequenceEvent = "OpeningSequenceEvent",
	GarageEscapeEvent = "GarageEscapeEvent",
	ReportInputType = "ReportInputType",
	RequestCatchUpTeleport = "RequestCatchUpTeleport",
})

local FOLDER_NAME = "Remotes"

local function isKnownEventName(name: string): boolean
	for _, value in Names do
		if value == name then
			return true
		end
	end
	return false
end

local Remotes = {
	FolderName = FOLDER_NAME,
	Names = Names,
}

function Remotes.GetAllEventNames(): { string }
	local list: { string } = {}
	for _, value in Names do
		table.insert(list, value)
	end
	table.sort(list)
	return list
end

function Remotes.EnsureRemotes(): Folder
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local existingFolder = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	local folder: Folder

	if existingFolder == nil then
		local created = Instance.new("Folder")
		created.Name = FOLDER_NAME
		created.Parent = ReplicatedStorage
		folder = created
	else
		assert(
			existingFolder:IsA("Folder"),
			`Expected ReplicatedStorage.{FOLDER_NAME} to be a Folder`
		)
		folder = existingFolder
	end

	for _, eventName in Remotes.GetAllEventNames() do
		local existingEvent = folder:FindFirstChild(eventName)
		if existingEvent == nil then
			local remoteEvent = Instance.new("RemoteEvent")
			remoteEvent.Name = eventName
			remoteEvent.Parent = folder
		else
			assert(
				existingEvent:IsA("RemoteEvent"),
				`Expected ReplicatedStorage.{FOLDER_NAME}.{eventName} to be a RemoteEvent`
			)
		end
	end

	return folder
end

function Remotes.WaitForFolder(timeoutSeconds: number?): Folder
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local instance: Instance? = if timeoutSeconds ~= nil
		then ReplicatedStorage:WaitForChild(FOLDER_NAME, timeoutSeconds)
		else ReplicatedStorage:WaitForChild(FOLDER_NAME)

	assert(instance ~= nil, `Timed out waiting for ReplicatedStorage.{FOLDER_NAME}`)
	assert(instance:IsA("Folder"), `Expected ReplicatedStorage.{FOLDER_NAME} to be a Folder`)
	return instance
end

function Remotes.GetEvent(name: string): RemoteEvent
	assert(isKnownEventName(name), `Unknown RemoteEvent name: {name}`)

	local RunService = game:GetService("RunService")
	local folder = if RunService:IsServer()
		then Remotes.EnsureRemotes()
		else Remotes.WaitForFolder()

	local instance: Instance? = if RunService:IsServer()
		then folder:FindFirstChild(name)
		else folder:WaitForChild(name)

	assert(instance ~= nil, `Missing RemoteEvent: {FOLDER_NAME}.{name}`)
	assert(instance:IsA("RemoteEvent"), `Expected {FOLDER_NAME}.{name} to be a RemoteEvent`)
	return instance
end

return table.freeze(Remotes)
