--!strict

local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local VillageAtmosphereController = {
	Priority = 55,
}

local VILLAGE_X_THRESHOLD = -300
local POLL_INTERVAL = 0.25

type ScrollingTexture = {
	texture: Texture,
	speedU: number,
	speedV: number,
}

local initialized = false
local started = false
local activeInVillage: boolean? = nil

local sunRays: SunRaysEffect? = nil
local colorCorrection: ColorCorrectionEffect? = nil
local riverTextures: { ScrollingTexture } = {}

local baselineDensity = 0.20
local baselineOffset = 0.25
local baselineColor = Color3.fromRGB(162, 168, 174)
local baselineDecay = Color3.fromRGB(102, 108, 116)
local baselineHaze = 1.1
local baselineGlare = 0.04
local hasBaseline = false

local heartbeatConn: RBXScriptConnection? = nil
local charAddedConn: RBXScriptConnection? = nil
local pollElapsed = 0

local function captureAtmosphereBaseline()
	if hasBaseline then
		return
	end
	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere ~= nil then
		baselineDensity = atmosphere.Density
		baselineOffset = atmosphere.Offset
		baselineColor = atmosphere.Color
		baselineDecay = atmosphere.Decay
		baselineHaze = atmosphere.Haze
		baselineGlare = atmosphere.Glare
		hasBaseline = true
	end
end

local function refreshRiverTextures(village: Instance?)
	table.clear(riverTextures)
	if village == nil then
		return
	end
	for _, desc in village:GetDescendants() do
		if desc:IsA("Texture") and desc:GetAttribute("RiverScrollTexture") == true then
			local speedU = desc:GetAttribute("ScrollSpeedU")
			local speedV = desc:GetAttribute("ScrollSpeedV")
			table.insert(riverTextures, {
				texture = desc,
				speedU = if type(speedU) == "number" then speedU else 0,
				speedV = if type(speedV) == "number" then speedV else 2.5,
			})
		end
	end
end

local function updateRiverFlow(dt: number)
	if activeInVillage ~= true then
		return
	end
	for i = #riverTextures, 1, -1 do
		local entry = riverTextures[i]
		local tex = entry.texture
		if tex.Parent == nil then
			table.remove(riverTextures, i)
			continue
		end
		if tex.StudsPerTileU > 0.001 then
			tex.OffsetStudsU = (tex.OffsetStudsU + entry.speedU * dt) % tex.StudsPerTileU
		end
		if tex.StudsPerTileV > 0.001 then
			tex.OffsetStudsV = (tex.OffsetStudsV + entry.speedV * dt) % tex.StudsPerTileV
		end
	end
end

local function setVillageState(inVillage: boolean)
	if activeInVillage == inVillage then
		return
	end
	activeInVillage = inVillage

	-- Keep sunny sun rays off under heavy overcast Gray Sky
	if sunRays ~= nil then
		sunRays.Enabled = false
	end
	if colorCorrection ~= nil then
		colorCorrection.Enabled = inVillage
	end

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere ~= nil then
		if inVillage then
			captureAtmosphereBaseline()
			atmosphere.Color = Color3.fromRGB(168, 174, 180)
			atmosphere.Decay = Color3.fromRGB(106, 112, 120)
			atmosphere.Density = 0.34
			atmosphere.Offset = 0.20
			atmosphere.Haze = 2.0
			atmosphere.Glare = 0.04
		elseif hasBaseline then
			atmosphere.Color = baselineColor
			atmosphere.Decay = baselineDecay
			atmosphere.Density = baselineDensity
			atmosphere.Offset = baselineOffset
			atmosphere.Haze = baselineHaze
			atmosphere.Glare = baselineGlare
		end
	end

	local chapterFolder = Workspace:FindFirstChild("Chapter1")
	local village = if chapterFolder ~= nil
		then chapterFolder:FindFirstChild("OpeningVillage")
		else nil
	if village ~= nil then
		for _, desc in village:GetDescendants() do
			if
				desc:IsA("ParticleEmitter")
				and desc:GetAttribute("VillageAmbientEmitter") == true
			then
				desc.Enabled = inVillage
			end
		end
	end

	if inVillage then
		refreshRiverTextures(village)
	else
		table.clear(riverTextures)
	end
end

local function evaluatePlayerPosition()
	local localPlayer = Players.LocalPlayer
	if localPlayer == nil then
		return
	end
	local character = localPlayer.Character
	local rootPart: BasePart? = nil
	if character ~= nil then
		local hrp = character:FindFirstChild("HumanoidRootPart")
		if hrp ~= nil and hrp:IsA("BasePart") then
			rootPart = hrp
		else
			rootPart = character.PrimaryPart
		end
	end

	if rootPart == nil then
		setVillageState(false)
		return
	end
	setVillageState(rootPart.Position.X < VILLAGE_X_THRESHOLD)
end

function VillageAtmosphereController.Init()
	if initialized then
		return
	end
	initialized = true

	captureAtmosphereBaseline()

	local existingRays = Lighting:FindFirstChild("VillageSunRays")
	if existingRays ~= nil and existingRays:IsA("SunRaysEffect") then
		sunRays = existingRays
		sunRays.Enabled = false
	else
		local rays = Instance.new("SunRaysEffect")
		rays.Name = "VillageSunRays"
		rays.Intensity = 0.09
		rays.Spread = 0.55
		rays.Enabled = false
		rays.Parent = Lighting
		sunRays = rays
	end

	local existingCC = Lighting:FindFirstChild("VillageColorCorrection")
	if existingCC ~= nil and existingCC:IsA("ColorCorrectionEffect") then
		colorCorrection = existingCC
	else
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "VillageColorCorrection"
		cc.Parent = Lighting
		colorCorrection = cc
	end
	colorCorrection.Saturation = -0.16
	colorCorrection.Contrast = 0.07
	colorCorrection.Brightness = 0.02
	colorCorrection.TintColor = Color3.fromRGB(234, 240, 246)
	colorCorrection.Enabled = false
end

function VillageAtmosphereController.Start()
	if not initialized then
		VillageAtmosphereController.Init()
	end
	if started then
		return
	end
	started = true

	local localPlayer = Players.LocalPlayer
	if localPlayer ~= nil then
		charAddedConn = localPlayer.CharacterAdded:Connect(function(_character: Model)
			pollElapsed = 0
			task.delay(0.1, evaluatePlayerPosition)
		end)
	end

	evaluatePlayerPosition()

	heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		updateRiverFlow(dt)
		pollElapsed += dt
		if pollElapsed < POLL_INTERVAL then
			return
		end
		pollElapsed = 0
		evaluatePlayerPosition()
	end)
end

function VillageAtmosphereController.Destroy()
	if heartbeatConn ~= nil then
		heartbeatConn:Disconnect()
		heartbeatConn = nil
	end
	if charAddedConn ~= nil then
		charAddedConn:Disconnect()
		charAddedConn = nil
	end
	setVillageState(false)
	table.clear(riverTextures)
	started = false
end

return VillageAtmosphereController
