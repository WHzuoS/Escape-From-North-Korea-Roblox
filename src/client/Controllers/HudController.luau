--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Types = require(Shared:WaitForChild("Types"))

local ClientRoot = script.Parent.Parent
local UI = ClientRoot:WaitForChild("UI")
local ObjectiveBanner = require(UI:WaitForChild("ObjectiveBanner"))
local NarrativeToast = require(UI:WaitForChild("NarrativeToast"))
local FinishModal = require(UI:WaitForChild("FinishModal"))
local CueController = require(script.Parent:WaitForChild("CueController"))

local HudController = {
	Priority = 20,
}

local GUI_NAME = "EscapeHud"

local screenGui: ScreenGui? = nil
local currentChapterId: string = ChapterConfig.DefaultChapter
local lastRunId: number? = nil
local lastChapterId: string = ChapterConfig.DefaultChapter
local initialized = false
local started = false
local restartPending = false
local switchPending = false

local function alignCameraToCharacterFacing()
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local character = localPlayer.Character
	local hrp = if character ~= nil then character:FindFirstChild("HumanoidRootPart") else nil
	local camera = Workspace.CurrentCamera
	if hrp == nil or not hrp:IsA("BasePart") or camera == nil then
		return
	end
	local look = Vector3.new(hrp.CFrame.LookVector.X, 0, hrp.CFrame.LookVector.Z)
	if look.Magnitude < 1e-3 then
		return
	end
	look = look.Unit
	local rootPos = hrp.Position
	camera.CameraType = Enum.CameraType.Custom
	camera.CFrame = CFrame.lookAt(
		rootPos - look * 12 + Vector3.new(0, 5, 0),
		rootPos + look * 6 + Vector3.new(0, 2, 0)
	)
end

local function handleReplayRequested()
	if restartPending or switchPending then
		return
	end
	restartPending = true
	Remotes.GetEvent(Remotes.Names.RequestRestartRun):FireServer(currentChapterId)
end

local function handleSwitchChapterRequested(targetChapter: string)
	if restartPending or switchPending then
		return
	end
	switchPending = true
	Remotes.GetEvent(Remotes.Names.RequestSwitchChapter):FireServer(targetChapter)
end

function HudController.Init()
	if initialized then
		return
	end
	initialized = true

	local localPlayer = Players.LocalPlayer
	assert(localPlayer ~= nil, "HudController requires Players.LocalPlayer")
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 10
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	ObjectiveBanner.Create(gui)
	local defaultObjectiveId = ChapterConfig.DefaultObjectiveByChapter[currentChapterId]
	if defaultObjectiveId ~= nil then
		ObjectiveBanner.SetObjective(Strings.GetObjective(defaultObjectiveId))
	end

	NarrativeToast.Create(gui)
	FinishModal.Create(gui, handleReplayRequested, handleSwitchChapterRequested)

	gui.Parent = playerGui
	screenGui = gui
end

function HudController.Start()
	if not initialized then
		HudController.Init()
	end
	if started then
		return
	end
	started = true

	local objectiveEvent = Remotes.GetEvent(Remotes.Names.ObjectiveChanged)
	objectiveEvent.OnClientEvent:Connect(function(payload: Types.ObjectivePayload)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.chapterId) == "string" and payload.chapterId ~= "" then
			currentChapterId = payload.chapterId
		end
		local text = if type(payload.text) == "string" and payload.text ~= ""
			then payload.text
			elseif type(payload.objectiveId) == "string" then Strings.GetObjective(
				payload.objectiveId
			)
			else ""
		if text ~= "" then
			HudController.RefreshObjective(text)
		end
	end)

	local narrativeEvent = Remotes.GetEvent(Remotes.Names.NarrativeCue)
	narrativeEvent.OnClientEvent:Connect(function(payload: Types.CuePayload)
		if type(payload) ~= "table" then
			return
		end
		HudController.ShowToast(payload)
		local cueId = if type(payload.id) == "string" and payload.id ~= ""
			then payload.id
			else "Narrative"
		CueController.PlayCue(cueId, payload)
	end)

	local checkpointEvent = Remotes.GetEvent(Remotes.Names.CheckpointReached)
	checkpointEvent.OnClientEvent:Connect(function(payload: Types.CheckpointPayload)
		local detail = Strings.UI.CheckpointReached
		if type(payload) == "table" and payload.isPartyBest then
			detail = `{Strings.UI.CheckpointReached}!`
		end
		local cuePayload: Types.CuePayload = {
			id = "CheckpointReached",
			speaker = Strings.Characters.System,
			title = Strings.UI.CheckpointReached,
			message = detail,
			icon = "checkpoint",
			shape = "diamond",
			colorHex = "#34D399",
			duration = 2.5,
		}
		CueController.PlayCue("CheckpointReached", cuePayload)
		HudController.ShowToast(cuePayload)
	end)

	local chapterCompletedEvent = Remotes.GetEvent(Remotes.Names.ChapterCompleted)
	chapterCompletedEvent.OnClientEvent:Connect(function(payload: Types.ChapterCompletedPayload)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.chapterId) == "string" and payload.chapterId ~= "" then
			currentChapterId = payload.chapterId
		end
		restartPending = false
		switchPending = false
		FinishModal.Show(payload)
		CueController.PlayCue("ChapterComplete", {
			id = "ChapterComplete",
			title = Strings.UI.ChapterCompleteTitle,
			icon = "star",
			colorHex = "#FACC15",
			duration = 2.5,
		})
	end)

	local partyStateEvent = Remotes.GetEvent(Remotes.Names.PartyStateChanged)
	partyStateEvent.OnClientEvent:Connect(function(payload: Types.PartyStatePayload)
		if type(payload) ~= "table" then
			return
		end
		if type(payload.chapterId) == "string" and payload.chapterId ~= "" then
			currentChapterId = payload.chapterId
		end
		if payload.phase == "Active" then
			local runChanged = payload.runId ~= lastRunId
			local chapterChanged = payload.chapterId ~= lastChapterId
			lastRunId = payload.runId
			lastChapterId = currentChapterId
			if runChanged or chapterChanged then
				task.delay(0.12, function()
					RunService.RenderStepped:Once(alignCameraToCharacterFacing)
				end)
			end
			restartPending = false
			switchPending = false
			if FinishModal.IsVisible() then
				HudController.HideFinishModal()
			end
		end
	end)
end

function HudController.GetScreenGui(): ScreenGui
	assert(screenGui ~= nil, "HudController.Init must be called before GetScreenGui")
	return screenGui
end

function HudController.RefreshObjective(text: string)
	ObjectiveBanner.SetObjective(text)
	ObjectiveBanner.SetVisible(true)
end

function HudController.ShowToast(payload: Types.CuePayload)
	NarrativeToast.Show(payload)
end

function HudController.HideFinishModal()
	restartPending = false
	switchPending = false
	FinishModal.Hide()
end

return HudController
