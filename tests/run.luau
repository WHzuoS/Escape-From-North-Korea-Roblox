--!strict
local fs = require("@lune/fs")
local process = require("@lune/process")

local TESTS_DIR = "tests"
local SPEC_SUFFIX = ".spec.luau"

local function discoverSpecs(dir: string, relativePrefix: string, results: { string })
	local entries = fs.readDir(dir)
	table.sort(entries)

	for _, entry in entries do
		local fullPath = dir .. "/" .. entry
		local relPath = if relativePrefix == "" then entry else relativePrefix .. "/" .. entry

		if fs.isDir(fullPath) then
			discoverSpecs(fullPath, relPath, results)
		elseif fs.isFile(fullPath) and string.sub(entry, -#SPEC_SUFFIX) == SPEC_SUFFIX then
			table.insert(results, relPath)
		end
	end
end

local function runTest(label: string, fn: () -> ()): (boolean, string?)
	local ok, err = pcall(fn)
	if ok then
		print(`[PASS] {label}`)
		return true, nil
	end

	local errText = tostring(err)
	print(`[FAIL] {label}: {errText}`)
	return false, errText
end

local specFiles: { string } = {}
if fs.isDir(TESTS_DIR) then
	discoverSpecs(TESTS_DIR, "", specFiles)
end

local passed = 0
local failed = 0

if #specFiles == 0 then
	print("No *.spec.luau files found under tests/.")
	process.exit(0)
end

for _, relPath in specFiles do
	local modulePath = "./" .. string.sub(relPath, 1, -6)
	local specLabel = string.sub(relPath, 1, -6)
	local loadOk, spec = pcall(require, modulePath)

	if not loadOk then
		failed += 1
		print(`[FAIL] {specLabel} (load error): {tostring(spec)}`)
		continue
	end

	if type(spec) == "function" then
		local ok = runTest(specLabel, spec)
		if ok then
			passed += 1
		else
			failed += 1
		end
	elseif type(spec) == "table" then
		local testNames: { string } = {}
		for key, value in spec do
			if type(key) == "string" and type(value) == "function" then
				table.insert(testNames, key)
			end
		end
		table.sort(testNames)

		for _, testName in testNames do
			local ok = runTest(`{specLabel} :: {testName}`, spec[testName])
			if ok then
				passed += 1
			else
				failed += 1
			end
		end
	else
		failed += 1
		print(`[FAIL] {specLabel}: spec module must return a function or a table of test functions`)
	end
end

local total = passed + failed
print(`\nTest summary: {passed} passed, {failed} failed, {total} total ({#specFiles} spec file(s))`)

if failed > 0 then
	process.exit(1)
end
process.exit(0)
