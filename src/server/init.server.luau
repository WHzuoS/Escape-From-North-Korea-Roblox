--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local ServicesFolder = script:WaitForChild("Services")
local RunStateService = require(ServicesFolder:WaitForChild("RunStateService"))

type LoadedModule = {
	name: string,
	priority: number,
	mod: { [string]: any },
}

local EXCLUDED_SERVICES: { [string]: boolean } = {
	RunStateModel = true,
	RunStateService = true,
}

local DEFAULT_PRIORITY = 100
local LEVELS_LOADED_POLL_SECONDS = 0.05
local LEVELS_LOADED_TIMEOUT_SECONDS = 10

local function collectModuleScripts(
	folder: Instance?,
	excludeNames: { [string]: boolean }?,
	out: { ModuleScript }
)
	if folder == nil then
		return
	end

	for _, child in folder:GetChildren() do
		if child:IsA("ModuleScript") then
			if excludeNames == nil or not excludeNames[child.Name] then
				table.insert(out, child)
			end
		end
	end
end

local function loadModules(moduleScripts: { ModuleScript }): { LoadedModule }
	local loaded: { LoadedModule } = {}

	for _, moduleScript in moduleScripts do
		local ok, result = pcall(function()
			return require(moduleScript)
		end)
		if not ok then
			warn(
				`[ServerBootstrap] Failed to require {moduleScript:GetFullName()}: {tostring(result)}`
			)
			continue
		end
		if type(result) ~= "table" then
			warn(`[ServerBootstrap] Module {moduleScript:GetFullName()} did not return a table`)
			continue
		end

		local priority = if type(result.Priority) == "number"
			then result.Priority
			else DEFAULT_PRIORITY

		table.insert(loaded, {
			name = moduleScript.Name,
			priority = priority,
			mod = result,
		})
	end

	table.sort(loaded, function(a: LoadedModule, b: LoadedModule): boolean
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return a.name < b.name
	end)

	return loaded
end

local function waitForLevelsLoaded()
	local deadline = os.clock() + LEVELS_LOADED_TIMEOUT_SECONDS
	while workspace:GetAttribute("LevelsLoaded") ~= true do
		if os.clock() >= deadline then
			warn(
				`[ServerBootstrap] Timed out after {LEVELS_LOADED_TIMEOUT_SECONDS}s waiting for workspace.LevelsLoaded == true; starting modules anyway`
			)
			return
		end
		task.wait(LEVELS_LOADED_POLL_SECONDS)
	end
end

-- 1. Ensure RemoteEvents exist before anything accesses them.
Remotes.EnsureRemotes()

-- 2. Initialize authoritative run state service.
RunStateService.Init()

-- 3. Discover and safely require service and chapter modules.
local discovered: { ModuleScript } = {}
collectModuleScripts(ServicesFolder, EXCLUDED_SERVICES, discovered)

local chaptersFolder = script:FindFirstChild("Chapters")
if chaptersFolder ~= nil then
	collectModuleScripts(chaptersFolder:FindFirstChild("Chapter1"), nil, discovered)
	collectModuleScripts(chaptersFolder:FindFirstChild("Mansion"), nil, discovered)
end

local loadedModules = loadModules(discovered)

-- 4. Call Init() on all modules in sorted order.
for _, entry in loadedModules do
	local initFn = entry.mod.Init
	if type(initFn) == "function" then
		local ok, err = pcall(initFn)
		if not ok then
			warn(`[ServerBootstrap] {entry.name}.Init() failed: {tostring(err)}`)
		end
	end
end

-- 5. Wait for graybox/level builders to signal completion.
waitForLevelsLoaded()

-- 6. Call Start() on all modules in sorted order.
for _, entry in loadedModules do
	local startFn = entry.mod.Start
	if type(startFn) == "function" then
		local ok, err = pcall(startFn)
		if not ok then
			warn(`[ServerBootstrap] {entry.name}.Start() failed: {tostring(err)}`)
		end
	end
end
