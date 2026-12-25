--!strict

return {
	["lune test runner executes smoke assertions"] = function()
		assert(1 + 1 == 2, "expected basic arithmetic to hold")
		assert(string.upper("escape") == "ESCAPE", "expected string library to work")
	end,
}
