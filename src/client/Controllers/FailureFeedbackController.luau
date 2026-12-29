--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ChapterConfig = require(Shared:WaitForChild("ChapterConfig"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Types = require(Shared:WaitForChild("Types"))

local ClientRoot = script.Parent.Parent
local UI = ClientRoot:WaitForChild("UI")
local FailureOverlay = require(UI:WaitForChild("FailureOverlay"))

local CueController = require(script.Parent:WaitForChild("CueController"))
local HudController = require(script.Parent:WaitForChild("HudController"))

local FailureFeedbackController = {
	Priority = 25,
}

local FALLBACK_GUI_NAME = "EscapeFailureGui"

local ICON_COLORS_HEX: { [string]: string } = {
	flashlight = "#FBBF24",
	soldiers = "#EF4444",
	laser = "#F87171",
	hazard = "#A3E635",
	pit = "#60A5FA",
	sweeper = "#FB923C",
	rat = "#FB7185",
	debris = "#FB923C",
	timer = "#EF4444",
}

local initialized = false
local started = false
local fallbackGui: ScreenGui? = nil
local lastObjectiveText: string? = nil
local refreshToken = 0

local function resolveHostGui(): ScreenGui
	local ok, hudGui = pcall(function()
		return HudController.GetScreenGui()
	end)
	if ok and hudGui ~= nil then
		return hudGui
	end

	if fallbackGui ~= nil and fallbackGui.Parent ~= nil then
		return fallbackGui
	end

	local localPlayer = Players.LocalPlayer
	assert(localPlayer ~= nil, "FailureFeedbackController requires Players.LocalPlayer")
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(FALLBACK_GUI_NAME)
	if existing ~= nil and existing:IsA("ScreenGui") then
		fallbackGui = existing
		return existing
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = FALLBACK_GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 18
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	fallbackGui = gui
	return gui
end

local function normalizePayload(rawPayload: any): Types.FailurePayload?
	if type(rawPayload) ~= "table" then
		return nil
	end

	local reason = if type(rawPayload.reason) == "string" and rawPayload.reason ~= ""
		then rawPayload.reason
		else "FellInSewage"

	local defaults = Strings.Failures[reason]
	local title = if type(rawPayload.title) == "string" and rawPayload.title ~= ""
		then rawPayload.title
		elseif defaults ~= nil then defaults.title
		else reason

	local detail = if type(rawPayload.detail) == "string" and rawPayload.detail ~= ""
		then rawPayload.detail
		elseif defaults ~= nil then defaults.detail
		else ""

	local icon = if type(rawPayload.icon) == "string" and rawPayload.icon ~= ""
		then rawPayload.icon
		elseif defaults ~= nil then defaults.icon
		else "hazard"

	local restoreSeconds = if type(rawPayload.restoreSeconds) == "number"
			and rawPayload.restoreSeconds > 0
		then math.min(rawPayload.restoreSeconds, ChapterConfig.MaxRespawnRestoreSeconds)
		else ChapterConfig.RespawnFreezeSeconds

	return {
		reason = reason :: Types.FailureReason,
		title = title,
		detail = detail,
		icon = icon,
		restoreSeconds = restoreSeconds,
	}
end

local function handleFailureFeedback(rawPayload: any)
	local payload = normalizePayload(rawPayload)
	if payload == nil then
		return
	end

	FailureOverlay.Show(payload)

	CueController.PlayCue("Failure", {
		id = "Failure",
		icon = payload.icon,
		title = payload.title,
		colorHex = ICON_COLORS_HEX[string.lower(payload.icon)],
		duration = payload.restoreSeconds,
	})

	refreshToken += 1
	local myToken = refreshToken
	task.delay(payload.restoreSeconds, function()
		if refreshToken ~= myToken then
			return
		end
		if lastObjectiveText ~= nil and lastObjectiveText ~= "" then
			HudController.RefreshObjective(lastObjectiveText)
		end
	end)
end

function FailureFeedbackController.Init()
	if initialized then
		return
	end
	initialized = true

	local hostGui = resolveHostGui()
	FailureOverlay.Create(hostGui)
end

function FailureFeedbackController.Start()
	if not initialized then
		FailureFeedbackController.Init()
	end
	if started then
		return
	end
	started = true

	local defaultObjectiveId = ChapterConfig.DefaultObjectiveByChapter[ChapterConfig.DefaultChapter]
	if defaultObjectiveId ~= nil then
		lastObjectiveText = Strings.GetObjective(defaultObjectiveId)
	end

	Remotes.GetEvent(Remotes.Names.ObjectiveChanged).OnClientEvent:Connect(function(payload: any)
		if type(payload) ~= "table" then
			return
		end
		local text = if type(payload.text) == "string" and payload.text ~= ""
			then payload.text
			elseif type(payload.objectiveId) == "string" then Strings.GetObjective(
				payload.objectiveId
			)
			else ""
		if text ~= "" then
			lastObjectiveText = text
		end
	end)

	Remotes.GetEvent(Remotes.Names.FailureFeedback).OnClientEvent:Connect(handleFailureFeedback)
end

return FailureFeedbackController
