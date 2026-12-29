--!strict

local ChapterConfig = require("../src/shared/ChapterConfig")
local DigShaftState = require("../src/shared/DigShaftState")

return {
	["module is frozen and defaults to ChapterConfig.DigShaftLayers"] = function()
		assert(table.isfrozen(DigShaftState), "DigShaftState must be frozen")
		local state = DigShaftState.new(ChapterConfig.DigShaftLayers)
		assert(state:GetTotalLayers() == 5, "Expected 5 total layers")
		assert(state:GetClearedCount() == 0, "Expected 0 cleared layers initially")
		assert(state:GetActiveLayerIndex() == 1, "Expected layer 1 active initially")
		assert(not state:IsCompleted(), "Expected not completed initially")
	end,

	["blocks digging without shovel and enforces strict sequential order"] = function()
		local state = DigShaftState.new(5)

		local noShovel = state:TryDigLayer(1, false)
		assert(not noShovel.accepted and noShovel.reason == "NeedShovel", "Must require shovel")
		assert(state:GetClearedCount() == 0, "Cleared count must stay 0")

		local skipAhead = state:TryDigLayer(3, true)
		assert(
			not skipAhead.accepted and skipAhead.reason == "LockedLayer",
			"Must block skipping ahead to layer 3"
		)
		assert(state:GetActiveLayerIndex() == 1, "Layer 1 must remain active")

		local first = state:TryDigLayer(1, true)
		assert(first.accepted and first.clearedCount == 1 and not first.completed, "Layer 1 dig")
		assert(state:IsLayerCleared(1), "Layer 1 must be marked cleared")
		assert(state:GetActiveLayerIndex() == 2, "Layer 2 must now be active")

		local repeatFirst = state:TryDigLayer(1, true)
		assert(
			not repeatFirst.accepted and repeatFirst.reason == "AlreadyCleared",
			"Re-digging cleared layer must fail"
		)
	end,

	["5-player simultaneous digs advance exactly one player per layer and complete on layer 5"] = function()
		local state = DigShaftState.new(5)

		for layer = 1, 5 do
			local wins = 0
			local lastCompleted = false
			for _ = 1, 5 do
				local res = state:TryDigLayer(layer, true)
				if res.accepted then
					wins += 1
					lastCompleted = res.completed
				end
			end
			assert(wins == 1, `Layer {layer}: expected exactly 1 winner, got {wins}`)
			if layer < 5 then
				assert(not lastCompleted, `Layer {layer} must not complete shaft early`)
				assert(
					state:GetActiveLayerIndex() == layer + 1,
					`Expected next active layer {layer + 1}`
				)
			else
				assert(lastCompleted, "Layer 5 must complete shaft")
				assert(state:IsCompleted(), "Shaft must report completed")
				assert(state:GetActiveLayerIndex() == nil, "No active layer after completion")
			end
		end

		local afterDone = state:TryDigLayer(5, true)
		assert(
			not afterDone.accepted and afterDone.reason == "AlreadyCompleted",
			"Digging after completion must reject as AlreadyCompleted"
		)
	end,

	["Reset restores all 5 solid layers cleanly"] = function()
		local state = DigShaftState.new(5)
		for layer = 1, 5 do
			assert(state:TryDigLayer(layer, true).accepted, `Layer {layer} should clear`)
		end
		assert(state:IsCompleted(), "Expected completed before reset")

		state:Reset()
		assert(state:GetClearedCount() == 0, "Cleared count must reset to 0")
		assert(state:GetActiveLayerIndex() == 1, "Active layer must reset to 1")
		assert(not state:IsCompleted(), "Completed must reset to false")
		assert(not state:IsLayerCleared(1), "Layer 1 must be solid again after reset")
	end,
}
