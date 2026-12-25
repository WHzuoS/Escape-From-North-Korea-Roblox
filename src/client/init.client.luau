--!strict

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared:WaitForChild("Remotes"))

local ControllersFolder = script:WaitForChild("Controllers")
local CueController = require(ControllersFolder:WaitForChild("CueController"))
local HudController = require(ControllersFolder:WaitForChild("HudController"))

type ControllerEntry = {
	name: string,
	priority: number,
	module: { [string]: any },
}

local CORE_CONTROLLERS: { [string]: boolean } = {
	CueController = true,
	HudController = true,
}

local DEFAULT_PRIORITY = 100

local function invokeLifecycle(name: string, module: { [string]: any }, methodName: string)
	local method = module[methodName]
	if type(method) ~= "function" then
		return
	end
	local ok, err = pcall(method)
	if not ok then
		warn(`[ClientBootstrap] {name}.{methodName}() failed: {tostring(err)}`)
	end
end

local function discoverControllers(): { ControllerEntry }
	local discovered: { ControllerEntry } = {}

	for _, child in ControllersFolder:GetChildren() do
		if not child:IsA("ModuleScript") then
			continue
		end
		if CORE_CONTROLLERS[child.Name] then
			continue
		end

		local ok, loaded = pcall(require, child)
		if not ok then
			warn(`[ClientBootstrap] Failed to require controller {child.Name}: {tostring(loaded)}`)
			continue
		end
		if type(loaded) ~= "table" then
			warn(`[ClientBootstrap] Controller {child.Name} must return a table`)
			continue
		end

		local priority = if type(loaded.Priority) == "number"
			then loaded.Priority
			else DEFAULT_PRIORITY
		table.insert(discovered, {
			name = child.Name,
			priority = priority,
			module = loaded,
		})
	end

	table.sort(discovered, function(a: ControllerEntry, b: ControllerEntry): boolean
		if a.priority ~= b.priority then
			return a.priority < b.priority
		end
		return a.name < b.name
	end)

	return discovered
end

-- 1. Wait for server-created remotes before starting controllers.
Remotes.WaitForFolder(15)

-- 2. Initialize core HUD and cue controllers first.
CueController.Init()
HudController.Init()

-- 3. Discover, require, and sort all other controllers under Controllers/.
local extraControllers = discoverControllers()

-- 4. Call Init() on discovered controllers in priority order.
for _, entry in extraControllers do
	invokeLifecycle(entry.name, entry.module, "Init")
end

-- 5. Call Start() on CueController, HudController, then discovered controllers.
CueController.Start()
HudController.Start()
for _, entry in extraControllers do
	invokeLifecycle(entry.name, entry.module, "Start")
end
