--!strict

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local ClientRoot = script.Parent.Parent
local UI = ClientRoot:WaitForChild("UI")
local ContextualInteractButton = require(UI:WaitForChild("ContextualInteractButton"))

type ActivePromptEntry = {
	prompt: ProximityPrompt,
	shownOrder: number,
	connections: { RBXScriptConnection },
}

type RectBounds = {
	left: number,
	top: number,
	right: number,
	bottom: number,
}

local MobileInputController = {
	Priority = 45,
}

local GUI_NAME = "EscapeMobileGui"
local INPUT_REPORT_DEBOUNCE_SECONDS = 0.5
local MIN_SAFE_VIEWPORT_WIDTH = 360
local MIN_SAFE_VIEWPORT_HEIGHT = 320

local initialized = false
local started = false
local mobileGui: ScreenGui? = nil

local currentInputType: Types.InputTypeLabel = "Unknown"
local lastReportedInputType: Types.InputTypeLabel? = nil
local pendingInputType: Types.InputTypeLabel? = nil
local inputReportToken = 0
local lastReportAt = -math.huge

local activePrompts: { ActivePromptEntry } = {}
local nextShownOrder = 0
local displayedPrompt: ProximityPrompt? = nil
local lastAuditSignature = ""

local lifecycleConnections: { RBXScriptConnection } = {}
local cameraViewportConnection: RBXScriptConnection? = nil

local function classifyInputType(
	lastInput: Enum.UserInputType?,
	touchEnabled: boolean,
	keyboardEnabled: boolean,
	gamepadEnabled: boolean
): Types.InputTypeLabel
	if lastInput ~= nil then
		if lastInput == Enum.UserInputType.Touch then
			return "Touch"
		end

		local name = lastInput.Name
		if string.sub(name, 1, 7) == "Gamepad" then
			return "Gamepad"
		end

		if
			lastInput == Enum.UserInputType.Keyboard
			or lastInput == Enum.UserInputType.MouseButton1
			or lastInput == Enum.UserInputType.MouseButton2
			or lastInput == Enum.UserInputType.MouseButton3
			or lastInput == Enum.UserInputType.MouseWheel
			or lastInput == Enum.UserInputType.MouseMovement
		then
			return "Desktop"
		end
	end

	if touchEnabled and not keyboardEnabled then
		return "Touch"
	elseif gamepadEnabled and not keyboardEnabled and not touchEnabled then
		return "Gamepad"
	elseif keyboardEnabled then
		return "Desktop"
	elseif touchEnabled then
		return "Touch"
	elseif gamepadEnabled then
		return "Gamepad"
	end

	return "Unknown"
end

local function detectCurrentInputType(lastInput: Enum.UserInputType?): Types.InputTypeLabel
	local inputToCheck = lastInput
	if inputToCheck == nil then
		local ok, current = pcall(function()
			return UserInputService:GetLastInputType()
		end)
		if ok then
			inputToCheck = current
		end
	end

	return classifyInputType(
		inputToCheck,
		UserInputService.TouchEnabled,
		UserInputService.KeyboardEnabled,
		UserInputService.GamepadEnabled
	)
end

local function shouldShowTouchButton(): boolean
	return UserInputService.TouchEnabled or currentInputType == "Touch"
end

local function fireInputTypeTelemetry(inputType: Types.InputTypeLabel)
	if lastReportedInputType == inputType then
		return
	end
	lastReportedInputType = inputType
	lastReportAt = os.clock()

	pcall(function()
		Remotes.GetEvent(Remotes.Names.ReportInputType):FireServer(inputType)
	end)
end

local function reportInputTypeDebounced(inputType: Types.InputTypeLabel, immediate: boolean)
	if inputType == lastReportedInputType then
		pendingInputType = nil
		inputReportToken += 1
		return
	end

	if immediate then
		inputReportToken += 1
		pendingInputType = nil
		fireInputTypeTelemetry(inputType)
		return
	end

	local elapsed = os.clock() - lastReportAt
	if elapsed >= INPUT_REPORT_DEBOUNCE_SECONDS then
		inputReportToken += 1
		pendingInputType = nil
		fireInputTypeTelemetry(inputType)
		return
	end

	pendingInputType = inputType
	inputReportToken += 1
	local myToken = inputReportToken
	local delaySeconds = math.max(0.05, INPUT_REPORT_DEBOUNCE_SECONDS - elapsed)
	task.delay(delaySeconds, function()
		if inputReportToken ~= myToken then
			return
		end
		local toSend = pendingInputType
		pendingInputType = nil
		if toSend ~= nil then
			fireInputTypeTelemetry(toSend)
		end
	end)
end

local function getPromptWorldPosition(prompt: ProximityPrompt): Vector3?
	local parent = prompt.Parent
	if parent == nil then
		return nil
	end
	if parent:IsA("Attachment") then
		return parent.WorldPosition
	elseif parent:IsA("BasePart") then
		return parent.Position
	elseif parent:IsA("Model") then
		return parent:GetPivot().Position
	end
	return nil
end

local function getLocalRootPosition(): Vector3?
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return nil
	end
	local character = localPlayer.Character
	if character == nil then
		return nil
	end
	local rootPart = character:FindFirstChild("HumanoidRootPart")
	if rootPart ~= nil and rootPart:IsA("BasePart") then
		return rootPart.Position
	end
	return nil
end

local function disconnectEntry(entry: ActivePromptEntry)
	for _, conn in entry.connections do
		conn:Disconnect()
	end
	table.clear(entry.connections)
end

local function findEntryIndex(prompt: ProximityPrompt): number?
	for index, entry in activePrompts do
		if entry.prompt == prompt then
			return index
		end
	end
	return nil
end

local function pickBestPrompt(): ProximityPrompt?
	local playerPos = getLocalRootPosition()
	local bestPrompt: ProximityPrompt? = nil
	local bestDistance = math.huge
	local bestOrder = -1

	local index = #activePrompts
	while index >= 1 do
		local entry = activePrompts[index]
		local prompt = entry.prompt
		if prompt.Parent == nil or not prompt:IsDescendantOf(Workspace) then
			disconnectEntry(entry)
			table.remove(activePrompts, index)
		elseif prompt.Enabled then
			local distance = math.huge
			if playerPos ~= nil then
				local promptPos = getPromptWorldPosition(prompt)
				if promptPos ~= nil then
					distance = (promptPos - playerPos).Magnitude
				end
			end

			local isCloser = distance < bestDistance - 0.05
			local isTieNewer = math.abs(distance - bestDistance) <= 0.05
				and entry.shownOrder > bestOrder

			if bestPrompt == nil or isCloser or isTieNewer then
				bestPrompt = prompt
				bestDistance = distance
				bestOrder = entry.shownOrder
			end
		end
		index -= 1
	end

	return bestPrompt
end

local function refreshInteractButton()
	if not shouldShowTouchButton() then
		displayedPrompt = nil
		ContextualInteractButton.Hide()
		return
	end

	local best = pickBestPrompt()
	if best == nil then
		displayedPrompt = nil
		ContextualInteractButton.Hide()
		return
	end

	displayedPrompt = best
	ContextualInteractButton.ShowForPrompt(best)
end

local function removePrompt(prompt: ProximityPrompt)
	local idx = findEntryIndex(prompt)
	if idx == nil then
		return
	end
	local entry = activePrompts[idx]
	disconnectEntry(entry)
	table.remove(activePrompts, idx)
	refreshInteractButton()
end

local function registerPrompt(prompt: ProximityPrompt)
	if prompt.Parent == nil then
		return
	end

	nextShownOrder += 1
	local existingIdx = findEntryIndex(prompt)
	if existingIdx ~= nil then
		activePrompts[existingIdx].shownOrder = nextShownOrder
		refreshInteractButton()
		return
	end

	local entry: ActivePromptEntry = {
		prompt = prompt,
		shownOrder = nextShownOrder,
		connections = {},
	}

	table.insert(
		entry.connections,
		prompt:GetPropertyChangedSignal("Enabled"):Connect(function()
			refreshInteractButton()
		end)
	)
	table.insert(
		entry.connections,
		prompt.AncestryChanged:Connect(function(_child: Instance, newParent: Instance?)
			if newParent == nil or not prompt:IsDescendantOf(Workspace) then
				removePrompt(prompt)
			end
		end)
	)

	table.insert(activePrompts, entry)
	refreshInteractButton()
end

local function rectsOverlap(a: RectBounds, b: RectBounds): boolean
	return a.left < b.right and a.right > b.left and a.top < b.bottom and a.bottom > b.top
end

local function getGuiBounds(guiObject: GuiObject): RectBounds
	local pos = guiObject.AbsolutePosition
	local size = guiObject.AbsoluteSize
	return {
		left = pos.X,
		top = pos.Y,
		right = pos.X + size.X,
		bottom = pos.Y + size.Y,
	}
end

local function ensureSafeTouchControlsDefault()
	-- Never disable Roblox's default mobile thumbstick move or jump controls.
	pcall(function()
		GuiService.TouchControlsEnabled = true
	end)
end

function MobileInputController.RunHudBoundsAudit(): { string }
	local warnings: { string } = {}
	local camera = Workspace.CurrentCamera
	local viewport = if camera ~= nil then camera.ViewportSize else Vector2.new(0, 0)
	if viewport.X <= 0 or viewport.Y <= 0 then
		return warnings
	end

	if viewport.X < MIN_SAFE_VIEWPORT_WIDTH or viewport.Y < MIN_SAFE_VIEWPORT_HEIGHT then
		table.insert(
			warnings,
			`Ultra-narrow viewport detected ({math.floor(viewport.X)}x{math.floor(viewport.Y)}); check HUD fit.`
		)
	end

	-- Reserved Roblox mobile touch zones: bottom-left thumbstick & bottom-right jump + interact.
	local thumbstickZone: RectBounds = {
		left = 0,
		top = viewport.Y - 170,
		right = 170,
		bottom = viewport.Y,
	}
	local rightActionZone: RectBounds = {
		left = viewport.X - 150,
		top = viewport.Y - 256,
		right = viewport.X,
		bottom = viewport.Y,
	}

	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return warnings
	end
	local playerGui = localPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui == nil then
		return warnings
	end

	local targets: { { guiName: string, path: { string }, checkRightZone: boolean } } = {
		{ guiName = "EscapeHud", path = { "ObjectiveBanner" }, checkRightZone = true },
		{ guiName = "EscapeHud", path = { "NarrativeToast" }, checkRightZone = true },
		{
			guiName = "EscapeHud",
			path = { "FailureOverlay", "BannerCard" },
			checkRightZone = false,
		},
		{ guiName = "EscapeHud", path = { "FinishModal", "Card" }, checkRightZone = false },
		{ guiName = "EscapeCueGui", path = { "CueBadge" }, checkRightZone = true },
	}

	for _, target in targets do
		local rootGui = playerGui:FindFirstChild(target.guiName)
		if rootGui == nil then
			continue
		end
		local current: Instance? = rootGui
		for _, segment in target.path do
			if current == nil then
				break
			end
			current = current:FindFirstChild(segment)
		end
		if current == nil or not current:IsA("GuiObject") then
			continue
		end

		local size = current.AbsoluteSize
		if size.X <= 0 or size.Y <= 0 then
			continue
		end

		local bounds = getGuiBounds(current)
		local label = `{target.guiName}.{table.concat(target.path, ".")}`
		if rectsOverlap(bounds, thumbstickZone) then
			table.insert(warnings, `{label} overlaps bottom-left thumbstick safe zone.`)
		end
		if target.checkRightZone and rectsOverlap(bounds, rightActionZone) then
			table.insert(warnings, `{label} overlaps bottom-right jump/interact safe zone.`)
		end
	end

	local signature = table.concat(warnings, "|")
	if #warnings > 0 and signature ~= lastAuditSignature then
		lastAuditSignature = signature
		for _, message in warnings do
			warn(`[MobileInputController] {message}`)
		end
	elseif #warnings == 0 then
		lastAuditSignature = ""
	end

	return warnings
end

local function disconnectLifecycleConnections()
	for _, conn in lifecycleConnections do
		conn:Disconnect()
	end
	table.clear(lifecycleConnections)
	if cameraViewportConnection ~= nil then
		cameraViewportConnection:Disconnect()
		cameraViewportConnection = nil
	end
end

local function bindViewportAudit()
	if cameraViewportConnection ~= nil then
		cameraViewportConnection:Disconnect()
		cameraViewportConnection = nil
	end
	local camera = Workspace.CurrentCamera
	if camera == nil then
		return
	end
	cameraViewportConnection = camera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
		MobileInputController.RunHudBoundsAudit()
	end)
end

function MobileInputController.Init()
	if initialized then
		return
	end
	initialized = true

	ensureSafeTouchControlsDefault()

	local localPlayer = Players.LocalPlayer
	assert(localPlayer ~= nil, "MobileInputController requires Players.LocalPlayer")
	local playerGui = localPlayer:WaitForChild("PlayerGui")

	local existing = playerGui:FindFirstChild(GUI_NAME)
	if existing ~= nil then
		existing:Destroy()
	end

	-- DisplayOrder 9 sits below EscapeHud (10) so FailureOverlay & FinishModal always layer above.
	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = false
	gui.DisplayOrder = 9
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	ContextualInteractButton.Create(gui)

	gui.Parent = playerGui
	mobileGui = gui

	currentInputType = detectCurrentInputType(nil)
end

function MobileInputController.Start()
	if not initialized then
		MobileInputController.Init()
	end
	if started then
		return
	end
	started = true

	disconnectLifecycleConnections()
	ensureSafeTouchControlsDefault()

	currentInputType = detectCurrentInputType(nil)
	reportInputTypeDebounced(currentInputType, true)

	table.insert(
		lifecycleConnections,
		UserInputService.LastInputTypeChanged:Connect(function(lastInput: Enum.UserInputType)
			local classified = detectCurrentInputType(lastInput)
			if classified ~= currentInputType then
				currentInputType = classified
				reportInputTypeDebounced(classified, false)
				refreshInteractButton()
			end
		end)
	)

	table.insert(
		lifecycleConnections,
		ProximityPromptService.PromptShown:Connect(function(prompt: ProximityPrompt)
			registerPrompt(prompt)
		end)
	)

	table.insert(
		lifecycleConnections,
		ProximityPromptService.PromptHidden:Connect(function(prompt: ProximityPrompt)
			removePrompt(prompt)
		end)
	)

	table.insert(
		lifecycleConnections,
		Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
			bindViewportAudit()
			MobileInputController.RunHudBoundsAudit()
		end)
	)

	bindViewportAudit()
	task.defer(function()
		MobileInputController.RunHudBoundsAudit()
	end)
end

function MobileInputController.GetCurrentInputType(): Types.InputTypeLabel
	return currentInputType
end

function MobileInputController.GetActivePrompt(): ProximityPrompt?
	return displayedPrompt
end

function MobileInputController.IsTouchUiActive(): boolean
	return shouldShowTouchButton()
end

function MobileInputController.GetScreenGui(): ScreenGui
	assert(mobileGui ~= nil, "MobileInputController.Init must be called before GetScreenGui")
	return mobileGui
end

return MobileInputController
