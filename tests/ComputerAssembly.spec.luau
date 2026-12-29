--!strict

local ChapterConfig = require("../src/shared/ChapterConfig")
local ComputerAssemblyState = require("../src/shared/ComputerAssemblyState")

local function assertStringArrayEquals(actual: { string }, expected: { string }, label: string)
	assert(#actual == #expected, `{label}: expected length {#expected}, got {#actual}`)
	for i, value in expected do
		assert(actual[i] == value, `{label}[{i}]: expected {value}, got {tostring(actual[i])}`)
	end
end

return {
	["module is frozen and defaults to ChapterConfig.ComputerPiecesRequired"] = function()
		assert(table.isfrozen(ComputerAssemblyState), "ComputerAssemblyState must be frozen")
		assert(table.isfrozen(ComputerAssemblyState.PieceIds), "PieceIds must be frozen")
		assert(table.isfrozen(ComputerAssemblyState.PieceOrder), "PieceOrder must be frozen")

		local state = ComputerAssemblyState.new()
		assert(
			state:GetTotalCount() == ChapterConfig.ComputerPiecesRequired,
			`Expected total count {ChapterConfig.ComputerPiecesRequired}, got {state:GetTotalCount()}`
		)
		assert(state:GetCollectedCount() == 0, "Expected 0 pieces collected initially")
		assert(not state:IsReadyToAssemble(), "Must not be ready to assemble at 0/4")
		assert(not state:IsAssembled(), "Must not be assembled initially")
		assert(not state:IsMessageSent(), "Must not be message sent initially")
		assertStringArrayEquals(
			state:GetMissingPieceIds(),
			{ "Monitor", "Keyboard", "Tower", "Antenna" },
			"Initial missing pieces"
		)

		-- Returning a clone prevents external mutation
		local requiredCopy = state:GetRequiredPieceIds()
		table.insert(requiredCopy, "Bogus")
		assert(state:GetTotalCount() == 4, "GetRequiredPieceIds must return a defensive copy")
	end,

	["rejects unknown pieces, premature assembly, and premature texting"] = function()
		local state = ComputerAssemblyState.new()

		local unknown = state:TryCollectPiece("FluxCapacitor")
		assert(not unknown.accepted and unknown.reason == "UnknownPiece", "Reject unknown piece")
		assert(state:GetCollectedCount() == 0, "Unknown piece must not increment count")

		local earlyAssemble = state:TryAssemble()
		assert(
			not earlyAssemble.accepted and earlyAssemble.reason == "MissingParts",
			"Must reject assembly before 4/4"
		)

		local earlyText = state:TrySendMessage()
		assert(
			not earlyText.accepted and earlyText.reason == "NotAssembled",
			"Must reject texting before assembly"
		)

		-- Even with 3/4 pieces, assembly and texting remain blocked
		assert(state:TryCollectPiece("Monitor").accepted, "Collect Monitor")
		assert(state:TryCollectPiece("Keyboard").accepted, "Collect Keyboard")
		assert(state:TryCollectPiece("Tower").accepted, "Collect Tower")
		assert(not state:IsReadyToAssemble(), "3/4 must not be ready to assemble")
		assertStringArrayEquals(state:GetMissingPieceIds(), { "Antenna" }, "Missing Antenna")

		local stillMissing = state:TryAssemble()
		assert(
			not stillMissing.accepted and stillMissing.reason == "MissingParts",
			"3/4 must reject assembly"
		)
		local stillNotAssembled = state:TrySendMessage()
		assert(
			not stillNotAssembled.accepted and stillNotAssembled.reason == "NotAssembled",
			"3/4 must reject texting"
		)
	end,

	["supports order-independent collection and transitions cleanly to assembled and sent"] = function()
		local state = ComputerAssemblyState.new()

		local order = { "Antenna", "Tower", "Monitor", "Keyboard" }
		for i, pieceId in order do
			local res = state:TryCollectPiece(pieceId)
			assert(res.accepted, `Expected {pieceId} accepted`)
			assert(res.collectedCount == i, `Expected collectedCount == {i}`)
			assert(res.totalCount == 4, "Expected totalCount == 4")
			assert(state:HasPiece(pieceId), `Expected HasPiece({pieceId}) == true`)
			assert(res.readyToAssemble == (i == 4), `readyToAssemble mismatch at step {i}`)
		end

		assert(state:IsReadyToAssemble(), "Should be ready to assemble at 4/4")
		assert(#state:GetMissingPieceIds() == 0, "No missing pieces at 4/4")

		-- Texting still blocked until assembled
		local preText = state:TrySendMessage()
		assert(not preText.accepted and preText.reason == "NotAssembled", "Assemble required first")

		local build = state:TryAssemble()
		assert(build.accepted, "Assembly should succeed at 4/4")
		assert(state:IsAssembled(), "State must report assembled")
		assert(not state:IsReadyToAssemble(), "No longer ready-to-assemble once built")

		local postBuildCollect = state:TryCollectPiece("Monitor")
		assert(
			not postBuildCollect.accepted and postBuildCollect.reason == "AlreadyAssembled",
			"Cannot collect after assembly"
		)

		local send = state:TrySendMessage()
		assert(send.accepted, "Texting should succeed once assembled")
		assert(state:IsMessageSent(), "State must report message sent")
	end,

	["5-player concurrent duplicate pickups, assemble, and text succeed exactly once each"] = function()
		local state = ComputerAssemblyState.new()

		for _, pieceId in ComputerAssemblyState.PieceOrder do
			local wins = 0
			for _ = 1, 5 do
				local res = state:TryCollectPiece(pieceId)
				if res.accepted then
					wins += 1
				elseif res.reason ~= "AlreadyCollected" then
					error(`Unexpected rejection reason for {pieceId}: {tostring(res.reason)}`)
				end
			end
			assert(wins == 1, `Piece {pieceId}: expected exactly 1 win, got {wins}`)
		end

		local assembleWins = 0
		for _ = 1, 5 do
			local res = state:TryAssemble()
			if res.accepted then
				assembleWins += 1
			elseif res.reason ~= "AlreadyAssembled" then
				error(`Unexpected assemble rejection reason: {tostring(res.reason)}`)
			end
		end
		assert(assembleWins == 1, `Expected exactly 1 assemble win, got {assembleWins}`)

		local sendWins = 0
		for _ = 1, 5 do
			local res = state:TrySendMessage()
			if res.accepted then
				sendWins += 1
			elseif res.reason ~= "AlreadySent" then
				error(`Unexpected send rejection reason: {tostring(res.reason)}`)
			end
		end
		assert(sendWins == 1, `Expected exactly 1 send win, got {sendWins}`)
	end,

	["Reset restores clean 0/4 state for a full replay cycle"] = function()
		local state = ComputerAssemblyState.new()
		for _, pieceId in ComputerAssemblyState.PieceOrder do
			assert(state:TryCollectPiece(pieceId).accepted, `Collect {pieceId}`)
		end
		assert(state:TryAssemble().accepted, "Assemble")
		assert(state:TrySendMessage().accepted, "Send message")

		state:Reset()
		assert(state:GetCollectedCount() == 0, "Collected count must reset to 0")
		assert(not state:IsReadyToAssemble(), "ReadyToAssemble must reset to false")
		assert(not state:IsAssembled(), "Assembled must reset to false")
		assert(not state:IsMessageSent(), "MessageSent must reset to false")
		for _, pieceId in ComputerAssemblyState.PieceOrder do
			assert(not state:HasPiece(pieceId), `{pieceId} must be cleared on reset`)
		end

		-- Full second run succeeds cleanly
		for _, pieceId in { "Keyboard", "Monitor", "Antenna", "Tower" } do
			assert(state:TryCollectPiece(pieceId).accepted, `Replay collect {pieceId}`)
		end
		assert(state:TryAssemble().accepted, "Replay assemble")
		assert(state:TrySendMessage().accepted, "Replay send")
	end,
}
