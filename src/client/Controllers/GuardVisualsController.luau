--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))
local Types = require(Shared:WaitForChild("Types"))

local CueController = require(script.Parent:WaitForChild("CueController"))

type GuardPayload = {
	state: Types.GuardState,
	position: Vector3?,
	targetUserId: number?,
	telegraphSeconds: number?,
}

type GuardRefs = {
	model: Model,
	billboard: BillboardGui?,
	pulseScale: UIScale?,
	badgeFrame: Frame?,
	badgeStroke: UIStroke?,
	exclamationLabel: TextLabel?,
	pillStroke: UIStroke?,
	stateLabel: TextLabel?,
	spotLight: SpotLight?,
	flashlightLens: BasePart?,
	coneMainParts: { BasePart },
	coneEdgeParts: { BasePart },
	coneChevronParts: { BasePart },
	conePulseParts: { BasePart },
}

local GuardVisualsController = {
	Priority = 40,
}

local GUARD_MODEL_NAME = "CorridorGuard"

local COLORS = {
	Patrol = Color3.fromRGB(255, 224, 130),
	Alert = Color3.fromRGB(255, 175, 20),
	AlertAccent = Color3.fromRGB(255, 245, 190),
	Chase = Color3.fromRGB(240, 56, 56),
	ChaseAccent = Color3.fromRGB(255, 255, 255),
	Return = Color3.fromRGB(215, 195, 145),
}

local initialized = false
local started = false

local remoteConn: RBXScriptConnection? = nil
local renderConn: RBXScriptConnection? = nil
local childAddedConn: RBXScriptConnection? = nil
local destroyingConn: RBXScriptConnection? = nil
local activeTweens: { Tween } = {}

local guardRefs: GuardRefs? = nil
local currentState: Types.GuardState = "Patrol"
local stateEnteredAt = 0

local function cancelTweens()
	for _, tween in activeTweens do
		tween:Cancel()
	end
	table.clear(activeTweens)
end

local function trackTween(tween: Tween): Tween
	table.insert(activeTweens, tween)
	return tween
end

local function clearGuardRefs()
	if destroyingConn ~= nil then
		destroyingConn:Disconnect()
		destroyingConn = nil
	end
	cancelTweens()
	guardRefs = nil
end

local function collectConeParts(
	coneModel: Instance?
): ({ BasePart }, { BasePart }, { BasePart }, { BasePart })
	local mainParts: { BasePart } = {}
	local edgeParts: { BasePart } = {}
	local chevronParts: { BasePart } = {}
	local pulseParts: { BasePart } = {}
	if coneModel == nil then
		return mainParts, edgeParts, chevronParts, pulseParts
	end
	for _, child in coneModel:GetChildren() do
		if not child:IsA("BasePart") then
			continue
		end
		local name = child.Name
		if string.sub(name, 1, 10) == "ConeSlice_" or name == "ConeLeft" or name == "ConeRight" then
			table.insert(mainParts, child)
		elseif string.sub(name, 1, 8) == "ConeEdge" then
			table.insert(edgeParts, child)
		elseif string.sub(name, 1, 11) == "ConeChevron" then
			table.insert(chevronParts, child)
		elseif string.sub(name, 1, 9) == "ConePulse" then
			table.insert(pulseParts, child)
		end
	end
	return mainParts, edgeParts, chevronParts, pulseParts
end

local function bindGuardModel(model: Model): GuardRefs
	clearGuardRefs()

	local head = model:FindFirstChild("Head")
	local billboard: BillboardGui? = nil
	local pulseScale: UIScale? = nil
	local badgeFrame: Frame? = nil
	local badgeStroke: UIStroke? = nil
	local exclamationLabel: TextLabel? = nil
	local pillStroke: UIStroke? = nil
	local stateLabel: TextLabel? = nil

	if head ~= nil then
		local foundGui = head:FindFirstChild("AlertBillboard")
		if foundGui ~= nil and foundGui:IsA("BillboardGui") then
			billboard = foundGui
			local container = foundGui:FindFirstChild("Container")
			if container ~= nil then
				local foundScale = container:FindFirstChild("PulseScale")
				if foundScale ~= nil and foundScale:IsA("UIScale") then
					pulseScale = foundScale
				end
				local foundBadge = container:FindFirstChild("BadgeFrame")
				if foundBadge ~= nil and foundBadge:IsA("Frame") then
					badgeFrame = foundBadge
					local foundBadgeStroke = foundBadge:FindFirstChild("BadgeStroke")
					if foundBadgeStroke ~= nil and foundBadgeStroke:IsA("UIStroke") then
						badgeStroke = foundBadgeStroke
					end
				end
				local foundExclaim = container:FindFirstChild("ExclamationLabel")
				if foundExclaim ~= nil and foundExclaim:IsA("TextLabel") then
					exclamationLabel = foundExclaim
				end
				local foundPill = container:FindFirstChild("StatePill")
				if foundPill ~= nil then
					local foundPillStroke = foundPill:FindFirstChild("PillStroke")
					if foundPillStroke ~= nil and foundPillStroke:IsA("UIStroke") then
						pillStroke = foundPillStroke
					end
					local foundStateLabel = foundPill:FindFirstChild("StateLabel")
					if foundStateLabel ~= nil and foundStateLabel:IsA("TextLabel") then
						stateLabel = foundStateLabel
					end
				end
			end
		end
	end

	local flashlightLensInst = model:FindFirstChild("FlashlightLens")
	local flashlightLens = if flashlightLensInst ~= nil and flashlightLensInst:IsA("BasePart")
		then flashlightLensInst
		else nil
	local spotLight: SpotLight? = nil
	if flashlightLens ~= nil then
		local foundLight = flashlightLens:FindFirstChild("GuardSpotLight")
		if foundLight ~= nil and foundLight:IsA("SpotLight") then
			spotLight = foundLight
		end
	end

	local coneModel = model:FindFirstChild("VisionCone")
	local coneMainParts, coneEdgeParts, coneChevronParts, conePulseParts =
		collectConeParts(coneModel)
	local refs: GuardRefs = {
		model = model,
		billboard = billboard,
		pulseScale = pulseScale,
		badgeFrame = badgeFrame,
		badgeStroke = badgeStroke,
		exclamationLabel = exclamationLabel,
		pillStroke = pillStroke,
		stateLabel = stateLabel,
		spotLight = spotLight,
		flashlightLens = flashlightLens,
		coneMainParts = coneMainParts,
		coneEdgeParts = coneEdgeParts,
		coneChevronParts = coneChevronParts,
		conePulseParts = conePulseParts,
	}

	destroyingConn = model.Destroying:Connect(function()
		if guardRefs == refs then
			clearGuardRefs()
		end
	end)

	guardRefs = refs
	return refs
end

local function ensureGuardRefs(): GuardRefs?
	if guardRefs ~= nil and guardRefs.model.Parent ~= nil then
		return guardRefs
	end
	local existing = Workspace:FindFirstChild(GUARD_MODEL_NAME)
	if existing ~= nil and existing:IsA("Model") then
		return bindGuardModel(existing)
	end
	return nil
end

local function setPartsStyle(parts: { BasePart }, color: Color3, transparency: number)
	for _, part in parts do
		part.Color = color
		part.Transparency = transparency
	end
end

local function applyStateVisuals(state: Types.GuardState, playCue: boolean)
	currentState = state
	stateEnteredAt = os.clock()
	cancelTweens()

	if playCue and state == "Alert" then
		CueController.PlayCue("GuardAlert")
	end

	local refs = ensureGuardRefs()
	if refs == nil then
		return
	end

	if state == "Alert" then
		if refs.billboard ~= nil then
			refs.billboard.Enabled = true
		end
		if refs.badgeFrame ~= nil then
			refs.badgeFrame.BackgroundColor3 = COLORS.Alert
		end
		if refs.badgeStroke ~= nil then
			refs.badgeStroke.Color = Color3.fromRGB(20, 22, 28)
		end
		if refs.exclamationLabel ~= nil then
			refs.exclamationLabel.Text = "!"
			refs.exclamationLabel.TextColor3 = Color3.fromRGB(20, 22, 28)
		end
		if refs.pillStroke ~= nil then
			refs.pillStroke.Color = COLORS.Alert
		end
		if refs.stateLabel ~= nil then
			refs.stateLabel.Text = "ALERT"
		end
		if refs.pulseScale ~= nil then
			refs.pulseScale.Scale = 1.45
			trackTween(
				TweenService:Create(
					refs.pulseScale,
					TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
					{ Scale = 1.05 }
				)
			):Play()
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Alert
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Alert
			refs.spotLight.Brightness = 6.2
		end

		setPartsStyle(refs.coneMainParts, COLORS.Alert, 0.48)
		setPartsStyle(refs.coneEdgeParts, COLORS.AlertAccent, 0.15)
		setPartsStyle(refs.coneChevronParts, COLORS.AlertAccent, 0.25)
		setPartsStyle(refs.conePulseParts, COLORS.Alert, 0.52)
	elseif state == "Chase" then
		if refs.billboard ~= nil then
			refs.billboard.Enabled = true
		end
		if refs.badgeFrame ~= nil then
			refs.badgeFrame.BackgroundColor3 = COLORS.Chase
		end
		if refs.badgeStroke ~= nil then
			refs.badgeStroke.Color = COLORS.ChaseAccent
		end
		if refs.exclamationLabel ~= nil then
			refs.exclamationLabel.Text = "!!"
			refs.exclamationLabel.TextColor3 = COLORS.ChaseAccent
		end
		if refs.pillStroke ~= nil then
			refs.pillStroke.Color = COLORS.Chase
		end
		if refs.stateLabel ~= nil then
			refs.stateLabel.Text = "CHASE"
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Chase
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Chase
			refs.spotLight.Brightness = 5.8
		end

		setPartsStyle(refs.coneMainParts, COLORS.Chase, 0.52)
		setPartsStyle(refs.coneEdgeParts, COLORS.ChaseAccent, 0.06)
		setPartsStyle(refs.coneChevronParts, COLORS.ChaseAccent, 0.04)
		setPartsStyle(refs.conePulseParts, COLORS.Chase, 0.62)
	elseif state == "Return" then
		if refs.billboard ~= nil then
			refs.billboard.Enabled = false
		end
		if refs.pulseScale ~= nil then
			refs.pulseScale.Scale = 1
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Return
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Return
			refs.spotLight.Brightness = 2.2
		end

		setPartsStyle(refs.coneMainParts, COLORS.Return, 0.82)
		setPartsStyle(refs.coneEdgeParts, COLORS.Return, 0.65)
		setPartsStyle(refs.coneChevronParts, COLORS.Return, 1)
		setPartsStyle(refs.conePulseParts, COLORS.Return, 1)
	else
		-- Patrol
		if refs.billboard ~= nil then
			refs.billboard.Enabled = false
		end
		if refs.pulseScale ~= nil then
			refs.pulseScale.Scale = 1
		end
		if refs.flashlightLens ~= nil then
			refs.flashlightLens.Color = COLORS.Patrol
		end
		if refs.spotLight ~= nil then
			refs.spotLight.Color = COLORS.Patrol
			refs.spotLight.Brightness = 2.6
		end

		setPartsStyle(refs.coneMainParts, COLORS.Patrol, 0.78)
		setPartsStyle(refs.coneEdgeParts, COLORS.Patrol, 0.55)
		setPartsStyle(refs.coneChevronParts, COLORS.Patrol, 0.88)
		setPartsStyle(refs.conePulseParts, COLORS.Patrol, 1)
	end
end

local function onRenderStepped(_dt: number)
	if currentState ~= "Alert" and currentState ~= "Chase" then
		return
	end

	local refs = ensureGuardRefs()
	if refs == nil then
		return
	end

	local elapsed = os.clock() - stateEnteredAt
	if currentState == "Alert" then
		-- Sharp rapid telegraph pulse during Alert window.
		local wave = 0.5 + 0.5 * math.sin(elapsed * 22)
		if refs.pulseScale ~= nil and elapsed >= 0.22 then
			refs.pulseScale.Scale = 1.0 + wave * 0.28
		end
		if refs.badgeFrame ~= nil then
			refs.badgeFrame.BackgroundColor3 = COLORS.Alert:Lerp(COLORS.AlertAccent, wave * 0.45)
		end
		setPartsStyle(refs.coneMainParts, COLORS.Alert, 0.40 + (1 - wave) * 0.22)
		setPartsStyle(refs.conePulseParts, COLORS.Alert, 0.42 + (1 - wave) * 0.42)
		setPartsStyle(refs.coneEdgeParts, COLORS.AlertAccent, 0.08 + (1 - wave) * 0.28)
		setPartsStyle(refs.coneChevronParts, COLORS.AlertAccent, 0.15 + (1 - wave) * 0.35)
		if refs.spotLight ~= nil then
			refs.spotLight.Brightness = 4.6 + wave * 2.8
		end
	elseif currentState == "Chase" then
		-- Urgent high-contrast pulse with crisp white outline & directional chevron.
		local wave = 0.5 + 0.5 * math.sin(elapsed * 16)
		if refs.pulseScale ~= nil then
			refs.pulseScale.Scale = 1.02 + wave * 0.22
		end
		setPartsStyle(refs.coneMainParts, COLORS.Chase, 0.46 + (1 - wave) * 0.18)
		setPartsStyle(refs.conePulseParts, COLORS.Chase, 0.54 + (1 - wave) * 0.32)
		setPartsStyle(refs.coneEdgeParts, COLORS.ChaseAccent, 0.04 + (1 - wave) * 0.26)
		setPartsStyle(refs.coneChevronParts, COLORS.ChaseAccent, 0.02 + (1 - wave) * 0.32)
		if refs.spotLight ~= nil then
			refs.spotLight.Brightness = 4.4 + wave * 2.2
		end
	end
end

local function isValidGuardState(value: any): boolean
	return value == "Patrol" or value == "Alert" or value == "Chase" or value == "Return"
end

local function onGuardStateChanged(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local typed = payload :: GuardPayload
	if not isValidGuardState(typed.state) then
		return
	end
	applyStateVisuals(typed.state, true)
end

local function syncFromExistingGuard()
	local refs = ensureGuardRefs()
	if refs == nil then
		return
	end
	local attr = refs.model:GetAttribute("GuardState")
	local initialState: Types.GuardState = if isValidGuardState(attr)
		then attr :: Types.GuardState
		else currentState
	applyStateVisuals(initialState, false)
end

function GuardVisualsController.Init()
	if initialized then
		return
	end
	initialized = true
end

function GuardVisualsController.Start()
	if not initialized then
		GuardVisualsController.Init()
	end
	if started then
		return
	end
	started = true

	syncFromExistingGuard()

	if childAddedConn == nil then
		childAddedConn = Workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == GUARD_MODEL_NAME and child:IsA("Model") then
				-- Defer one frame so replicated descendants (Head, VisionCone, SpotLight) are attached.
				task.defer(function()
					if child.Parent ~= nil then
						bindGuardModel(child)
						syncFromExistingGuard()
					end
				end)
			end
		end)
	end

	if remoteConn == nil then
		remoteConn = Remotes.GetEvent(Remotes.Names.GuardStateChanged).OnClientEvent
			:Connect(onGuardStateChanged)
	end

	if renderConn == nil then
		renderConn = RunService.RenderStepped:Connect(onRenderStepped)
	end
end

return GuardVisualsController
