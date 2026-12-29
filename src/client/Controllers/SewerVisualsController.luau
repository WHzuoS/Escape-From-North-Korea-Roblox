--!strict

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local SEWAGE_CHEVRON_TAG = "SewageChevronTrack"
local SEWAGE_SCROLL_SPEED = 0.08
local MAX_HORIZ_DIST = 160
local MAX_VERT_DIST = 70

type TrackEntry = {
	frame: Frame,
	hostPart: BasePart?,
}

local SewerVisualsController = {
	Priority = 42,
}

local initialized = false
local started = false

local tracksByFrame: { [Frame]: TrackEntry } = {}
local addedConn: RBXScriptConnection? = nil
local removedConn: RBXScriptConnection? = nil
local renderConn: RBXScriptConnection? = nil

local function registerTrack(inst: Instance)
	if not inst:IsA("Frame") or tracksByFrame[inst] ~= nil then
		return
	end
	tracksByFrame[inst] = {
		frame = inst,
		hostPart = inst:FindFirstAncestorWhichIsA("BasePart"),
	}
end

local function unregisterTrack(inst: Instance)
	if inst:IsA("Frame") then
		tracksByFrame[inst] = nil
	end
end

local function getViewerPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	if camera ~= nil then
		return camera.CFrame.Position
	end
	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil and localPlayer.Character ~= nil then
		local root = localPlayer.Character:FindFirstChild("HumanoidRootPart")
		if root ~= nil and root:IsA("BasePart") then
			return root.Position
		end
	end
	return nil
end

local function isNearHostPart(viewerPos: Vector3, hostPart: BasePart): boolean
	local center = hostPart.Position
	local half = hostPart.Size * 0.5
	local dx = math.max(0, math.abs(viewerPos.X - center.X) - half.X)
	local dz = math.max(0, math.abs(viewerPos.Z - center.Z) - half.Z)
	local dy = math.max(0, math.abs(viewerPos.Y - center.Y) - half.Y)
	return (dx * dx + dz * dz) <= (MAX_HORIZ_DIST * MAX_HORIZ_DIST) and dy <= MAX_VERT_DIST
end

local function onRenderStepped(_dt: number)
	if next(tracksByFrame) == nil then
		return
	end
	local viewerPos = getViewerPosition()
	if viewerPos == nil then
		return
	end

	local scrollProgress = (os.clock() * SEWAGE_SCROLL_SPEED) % 1
	for frame, entry in tracksByFrame do
		if frame.Parent == nil then
			tracksByFrame[frame] = nil
			continue
		end
		local hostPart = entry.hostPart
		if hostPart == nil or hostPart.Parent == nil then
			hostPart = frame:FindFirstAncestorWhichIsA("BasePart")
			entry.hostPart = hostPart
		end
		if hostPart == nil or not isNearHostPart(viewerPos, hostPart) then
			continue
		end
		frame.Position = UDim2.fromScale(0, -scrollProgress)
	end
end

function SewerVisualsController.Init()
	if initialized then
		return
	end
	initialized = true
end

function SewerVisualsController.Start()
	if not initialized then
		SewerVisualsController.Init()
	end
	if started then
		return
	end
	started = true

	table.clear(tracksByFrame)
	for _, inst in CollectionService:GetTagged(SEWAGE_CHEVRON_TAG) do
		registerTrack(inst)
	end

	addedConn = CollectionService:GetInstanceAddedSignal(SEWAGE_CHEVRON_TAG):Connect(registerTrack)
	removedConn = CollectionService:GetInstanceRemovedSignal(SEWAGE_CHEVRON_TAG)
		:Connect(unregisterTrack)
	renderConn = RunService.RenderStepped:Connect(onRenderStepped)
end

function SewerVisualsController.Destroy()
	if renderConn ~= nil then
		renderConn:Disconnect()
		renderConn = nil
	end
	if addedConn ~= nil then
		addedConn:Disconnect()
		addedConn = nil
	end
	if removedConn ~= nil then
		removedConn:Disconnect()
		removedConn = nil
	end
	table.clear(tracksByFrame)
	started = false
end

return SewerVisualsController
