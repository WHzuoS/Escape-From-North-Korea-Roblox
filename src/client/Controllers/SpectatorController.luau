--!strict

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Strings = require(Shared:WaitForChild("Strings"))
local Types = require(Shared:WaitForChild("Types"))

local SpectatorController = {
	Priority = 35,
}

local GUI_NAME = "SpectatorHud"
local CONTAINER_NAME = "SpectatorBar"

local BG_COLOR = Color3.fromRGB(16, 20, 28)
local BUTTON_COLOR = Color3.fromRGB(30, 41, 59)
local BUTTON_BORDER_COLOR = Color3.fromRGB(56, 189, 248)
local ACCENT_COLOR = Color3.fromRGB(56, 189, 248)
local TEXT_COLOR = Color3.fromRGB(245, 248, 255)
local MUTED_TEXT_COLOR = Color3.fromRGB(186, 230, 253)

local CAMERA_POLL_INTERVAL_SECONDS = 0.35

type SpectateCandidate = {
	player: Player,
	humanoid: Humanoid,
}

local initialized = false
local started = false

local screenGui: ScreenGui? = nil
local barFrame: Frame? = nil
local targetLabel: TextLabel? = nil

local isSpectating = false
local activeParticipantIds: { number } = {}
local watchedUserId: number? = nil
local currentIndex = 1
local restoreToken = 0
local pollAccumulator = 0

local function getLocalPlayer(): Player
	local player = Players.LocalPlayer
	assert(player ~= nil, "SpectatorController requires Players.LocalPlayer")
	return player
end

local function isUserIdInList(list: { number }, targetId: number): boolean
	return table.find(list, targetId) ~= nil
end

local function getSpectateCandidates(): { SpectateCandidate }
	local localPlayer = getLocalPlayer()
	local candidates: { SpectateCandidate } = {}

	for _, userId in activeParticipantIds do
		if userId == localPlayer.UserId then
			continue
		end
		local player = Players:GetPlayerByUserId(userId)
		if player == nil then
			continue
		end
		local character = player.Character
		if character == nil then
			continue
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid ~= nil then
			table.insert(candidates, {
				player = player,
				humanoid = humanoid,
			})
		end
	end

	return candidates
end

local function updateTargetLabel(text: string)
	if targetLabel ~= nil then
		targetLabel.Text = text
	end
end

local function setCameraSubjectSafe(subject: Humanoid)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Custom then
		camera.CameraType = Enum.CameraType.Custom
	end
	if camera.CameraSubject ~= subject then
		camera.CameraSubject = subject
	end
end

local function focusCandidate(candidate: SpectateCandidate, index: number)
	watchedUserId = candidate.player.UserId
	currentIndex = index
	setCameraSubjectSafe(candidate.humanoid)
	updateTargetLabel(candidate.player.DisplayName)
end

local function ensureValidSpectateTarget(forceAdvance: boolean)
	if not isSpectating then
		return
	end

	local candidates = getSpectateCandidates()
	if #candidates == 0 then
		watchedUserId = nil
		currentIndex = 1
		updateTargetLabel("Waiting for players...")
		return
	end

	if not forceAdvance and watchedUserId ~= nil then
		for index, candidate in candidates do
			if candidate.player.UserId == watchedUserId then
				focusCandidate(candidate, index)
				return
			end
		end
	end

	local wrappedIndex = ((currentIndex - 1) % #candidates) + 1
	focusCandidate(candidates[wrappedIndex], wrappedIndex)
end

local function cycleTarget(delta: number)
	if not isSpectating then
		return
	end

	local candidates = getSpectateCandidates()
	if #candidates == 0 then
		watchedUserId = nil
		currentIndex = 1
		updateTargetLabel("Waiting for players...")
		return
	end

	local baseIndex = currentIndex
	if watchedUserId ~= nil then
		for index, candidate in candidates do
			if candidate.player.UserId == watchedUserId then
				baseIndex = index
				break
			end
		end
	end

	local nextIndex = ((baseIndex - 1 + delta) % #candidates) + 1
	focusCandidate(candidates[nextIndex], nextIndex)
end

local function restoreLocalCamera()
	restoreToken += 1
	local myToken = restoreToken

	local function applyIfReady(character: Model?): boolean
		if restoreToken ~= myToken or isSpectating then
			return true
		end
		if character == nil then
			return false
		end
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if humanoid == nil then
			return false
		end
		setCameraSubjectSafe(humanoid)
		return true
	end

	local localPlayer = getLocalPlayer()
	if applyIfReady(localPlayer.Character) then
		return
	end

	task.spawn(function()
		local character = localPlayer.Character or localPlayer.CharacterAdded:Wait()
		if restoreToken ~= myToken or isSpectating then
			return
		end
		local humanoid = character:WaitForChild("Humanoid", 5)
		if restoreToken ~= myToken or isSpectating then
			return
		end
		if humanoid ~= nil and humanoid:IsA("Humanoid") then
			setCameraSubjectSafe(humanoid)
		end
	end)
end

local function setSpectatingState(shouldSpectate: boolean, participants: { number })
	local localPlayer = getLocalPlayer()
	local filteredParticipants: { number } = {}
	for _, userId in participants do
		if type(userId) == "number" and userId ~= localPlayer.UserId then
			table.insert(filteredParticipants, userId)
		end
	end
	activeParticipantIds = filteredParticipants

	local wasSpectating = isSpectating
	isSpectating = shouldSpectate

	if barFrame ~= nil then
		barFrame.Visible = shouldSpectate
	end

	if shouldSpectate then
		restoreToken += 1
		pollAccumulator = 0
		ensureValidSpectateTarget(not wasSpectating)
	else
		watchedUserId = nil
		currentIndex = 1
		if wasSpectating then
			restoreLocalCamera()
		end
	end
end

local function createCycleButton(
	parent: Instance,
	name: string,
	text: string,
	layoutOrder: number,
	onActivated: () -> ()
): TextButton
	local button = Instance.new("TextButton")
	button.Name = name
	button.LayoutOrder = layoutOrder
	button.Size = UDim2.fromOffset(66, 30)
	button.BackgroundColor3 = BUTTON_COLOR
	button.BackgroundTransparency = 0.08
	button.BorderSizePixel = 0
	button.AutoButtonColor = true
	button.Font = Enum.Font.GothamBold
	button.Text = text
	button.TextColor3 = TEXT_COLOR
	button.TextSize = 13
	button.ZIndex = 7

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = button

	local stroke = Instance.new("UIStroke")
	stroke.Color = BUTTON_BORDER_COLOR
	stroke.Thickness = 1.5
	stroke.Transparency = 0.35
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = button

	button.Activated:Connect(onActivated)
	button.Parent = parent
	return button
end

local function buildUI(parent: ScreenGui): Frame
	local existing = parent:FindFirstChild(CONTAINER_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local container = Instance.new("Frame")
	container.Name = CONTAINER_NAME
	container.AnchorPoint = Vector2.new(0, 0)
	container.Position = UDim2.fromOffset(12, 62)
	container.Size = UDim2.fromOffset(252, 74)
	container.BackgroundTransparency = 1
	container.BorderSizePixel = 0
	container.Visible = false
	container.Active = false
	container.ZIndex = 5

	local listLayout = Instance.new("UIListLayout")
	listLayout.FillDirection = Enum.FillDirection.Vertical
	listLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	listLayout.VerticalAlignment = Enum.VerticalAlignment.Top
	listLayout.Padding = UDim.new(0, 6)
	listLayout.SortOrder = Enum.SortOrder.LayoutOrder
	listLayout.Parent = container

	-- Top pill: "Spectating — joining next run"
	local pill = Instance.new("Frame")
	pill.Name = "SpectatorPill"
	pill.LayoutOrder = 1
	pill.Size = UDim2.new(1, 0, 0, 34)
	pill.BackgroundColor3 = BG_COLOR
	pill.BackgroundTransparency = 0.14
	pill.BorderSizePixel = 0
	pill.Active = false
	pill.ZIndex = 6

	local pillCorner = Instance.new("UICorner")
	pillCorner.CornerRadius = UDim.new(0.5, 0)
	pillCorner.Parent = pill

	local pillStroke = Instance.new("UIStroke")
	pillStroke.Color = ACCENT_COLOR
	pillStroke.Thickness = 1.8
	pillStroke.Transparency = 0.25
	pillStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	pillStroke.Parent = pill

	local pillPadding = Instance.new("UIPadding")
	pillPadding.PaddingLeft = UDim.new(0, 10)
	pillPadding.PaddingRight = UDim.new(0, 12)
	pillPadding.Parent = pill

	local pillLayout = Instance.new("UIListLayout")
	pillLayout.FillDirection = Enum.FillDirection.Horizontal
	pillLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	pillLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	pillLayout.Padding = UDim.new(0, 7)
	pillLayout.SortOrder = Enum.SortOrder.LayoutOrder
	pillLayout.Parent = pill

	local badge = Instance.new("Frame")
	badge.Name = "Badge"
	badge.LayoutOrder = 1
	badge.Size = UDim2.fromOffset(18, 18)
	badge.BackgroundColor3 = ACCENT_COLOR
	badge.BorderSizePixel = 0
	badge.Active = false
	badge.ZIndex = 7

	local badgeCorner = Instance.new("UICorner")
	badgeCorner.CornerRadius = UDim.new(0.5, 0)
	badgeCorner.Parent = badge

	local badgeGlyph = Instance.new("TextLabel")
	badgeGlyph.Name = "Glyph"
	badgeGlyph.Size = UDim2.fromScale(1, 1)
	badgeGlyph.BackgroundTransparency = 1
	badgeGlyph.Text = "◈"
	badgeGlyph.TextColor3 = BG_COLOR
	badgeGlyph.Font = Enum.Font.GothamBlack
	badgeGlyph.TextSize = 11
	badgeGlyph.Active = false
	badgeGlyph.ZIndex = 8
	badgeGlyph.Parent = badge
	badge.Parent = pill

	local pillLabel = Instance.new("TextLabel")
	pillLabel.Name = "Label"
	pillLabel.LayoutOrder = 2
	pillLabel.Size = UDim2.new(1, -25, 1, 0)
	pillLabel.BackgroundTransparency = 1
	pillLabel.Text = Strings.UI.SpectatorPill
	pillLabel.TextColor3 = TEXT_COLOR
	pillLabel.Font = Enum.Font.GothamBold
	pillLabel.TextScaled = true
	pillLabel.TextXAlignment = Enum.TextXAlignment.Left
	pillLabel.TextYAlignment = Enum.TextYAlignment.Center
	pillLabel.Active = false
	pillLabel.ZIndex = 7

	local pillTextConstraint = Instance.new("UITextSizeConstraint")
	pillTextConstraint.MinTextSize = 10
	pillTextConstraint.MaxTextSize = 13
	pillTextConstraint.Parent = pillLabel
	pillLabel.Parent = pill
	pill.Parent = container

	-- Bottom row: < Prev | watched name | Next >
	local controlsRow = Instance.new("Frame")
	controlsRow.Name = "Controls"
	controlsRow.LayoutOrder = 2
	controlsRow.Size = UDim2.new(1, 0, 0, 32)
	controlsRow.BackgroundTransparency = 1
	controlsRow.BorderSizePixel = 0
	controlsRow.Active = false
	controlsRow.ZIndex = 6

	local rowLayout = Instance.new("UIListLayout")
	rowLayout.FillDirection = Enum.FillDirection.Horizontal
	rowLayout.HorizontalAlignment = Enum.HorizontalAlignment.Left
	rowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	rowLayout.Padding = UDim.new(0, 6)
	rowLayout.SortOrder = Enum.SortOrder.LayoutOrder
	rowLayout.Parent = controlsRow

	createCycleButton(controlsRow, "PrevButton", "< Prev", 1, function()
		cycleTarget(-1)
	end)

	local watchingBox = Instance.new("Frame")
	watchingBox.Name = "WatchingBox"
	watchingBox.LayoutOrder = 2
	watchingBox.Size = UDim2.new(1, -144, 0, 30)
	watchingBox.BackgroundColor3 = BG_COLOR
	watchingBox.BackgroundTransparency = 0.22
	watchingBox.BorderSizePixel = 0
	watchingBox.Active = false
	watchingBox.ZIndex = 6

	local watchingCorner = Instance.new("UICorner")
	watchingCorner.CornerRadius = UDim.new(0, 8)
	watchingCorner.Parent = watchingBox

	local watchingLabel = Instance.new("TextLabel")
	watchingLabel.Name = "TargetName"
	watchingLabel.Size = UDim2.new(1, -8, 1, 0)
	watchingLabel.Position = UDim2.fromOffset(4, 0)
	watchingLabel.BackgroundTransparency = 1
	watchingLabel.Text = ""
	watchingLabel.TextColor3 = MUTED_TEXT_COLOR
	watchingLabel.Font = Enum.Font.GothamMedium
	watchingLabel.TextSize = 12
	watchingLabel.TextTruncate = Enum.TextTruncate.AtEnd
	watchingLabel.TextXAlignment = Enum.TextXAlignment.Center
	watchingLabel.TextYAlignment = Enum.TextYAlignment.Center
	watchingLabel.Active = false
	watchingLabel.ZIndex = 7
	watchingLabel.Parent = watchingBox
	watchingBox.Parent = controlsRow

	createCycleButton(controlsRow, "NextButton", "Next >", 3, function()
		cycleTarget(1)
	end)

	controlsRow.Parent = container
	container.Parent = parent

	targetLabel = watchingLabel
	return container
end

local function onPartyStateChanged(payload: Types.PartyStatePayload)
	if type(payload) ~= "table" then
		return
	end

	local localPlayer = getLocalPlayer()
	local localIsSpectator = false
	if type(payload.spectators) == "table" then
		localIsSpectator = isUserIdInList(payload.spectators, localPlayer.UserId)
	elseif type(payload.isLocalSpectator) == "boolean" then
		localIsSpectator = payload.isLocalSpectator
	end

	local participants = if type(payload.participants) == "table" then payload.participants else {}
	setSpectatingState(localIsSpectator, participants)
end

function SpectatorController.Init()
	if initialized then
		return
	end
	initialized = true

	local localPlayer = getLocalPlayer()
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 12
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	barFrame = buildUI(gui)
	gui.Parent = playerGui
	screenGui = gui
end

function SpectatorController.Start()
	if not initialized then
		SpectatorController.Init()
	end
	if started then
		return
	end
	started = true

	local localPlayer = getLocalPlayer()

	Remotes.GetEvent(Remotes.Names.PartyStateChanged).OnClientEvent:Connect(onPartyStateChanged)

	Players.PlayerRemoving:Connect(function(leavingPlayer: Player)
		local idx = table.find(activeParticipantIds, leavingPlayer.UserId)
		if idx ~= nil then
			table.remove(activeParticipantIds, idx)
		end
		if isSpectating and watchedUserId == leavingPlayer.UserId then
			ensureValidSpectateTarget(true)
		end
	end)

	localPlayer.CharacterAdded:Connect(function(_character: Model)
		if not isSpectating then
			restoreLocalCamera()
		end
	end)

	RunService.Heartbeat:Connect(function(dt: number)
		if not isSpectating then
			return
		end
		pollAccumulator += dt
		if pollAccumulator < CAMERA_POLL_INTERVAL_SECONDS then
			return
		end
		pollAccumulator = 0
		ensureValidSpectateTarget(false)
	end)
end

function SpectatorController.IsSpectating(): boolean
	return isSpectating
end

function SpectatorController.GetWatchedUserId(): number?
	return watchedUserId
end

function SpectatorController.GetScreenGui(): ScreenGui
	assert(screenGui ~= nil, "SpectatorController.Init must be called before GetScreenGui")
	return screenGui
end

return SpectatorController
