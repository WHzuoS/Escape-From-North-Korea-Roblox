--!strict

export type PieceId = "Monitor" | "Keyboard" | "Tower" | "Antenna"

export type CollectResult = {
	accepted: boolean,
	pieceId: string,
	collectedCount: number,
	totalCount: number,
	readyToAssemble: boolean,
	reason: string?,
}

export type AssembleResult = {
	accepted: boolean,
	collectedCount: number,
	totalCount: number,
	reason: string?,
}

export type SendMessageResult = {
	accepted: boolean,
	reason: string?,
}

export type ComputerAssemblyStateImpl = {
	GetRequiredPieceIds: (self: ComputerAssemblyStateImpl) -> { string },
	GetCollectedCount: (self: ComputerAssemblyStateImpl) -> number,
	GetTotalCount: (self: ComputerAssemblyStateImpl) -> number,
	HasPiece: (self: ComputerAssemblyStateImpl, pieceId: string) -> boolean,
	GetMissingPieceIds: (self: ComputerAssemblyStateImpl) -> { string },
	IsReadyToAssemble: (self: ComputerAssemblyStateImpl) -> boolean,
	IsAssembled: (self: ComputerAssemblyStateImpl) -> boolean,
	IsMessageSent: (self: ComputerAssemblyStateImpl) -> boolean,
	TryCollectPiece: (self: ComputerAssemblyStateImpl, pieceId: string) -> CollectResult,
	TryAssemble: (self: ComputerAssemblyStateImpl) -> AssembleResult,
	TrySendMessage: (self: ComputerAssemblyStateImpl) -> SendMessageResult,
	Reset: (self: ComputerAssemblyStateImpl) -> (),
}

local PieceIds = table.freeze({
	Monitor = "Monitor",
	Keyboard = "Keyboard",
	Tower = "Tower",
	Antenna = "Antenna",
})

local PieceOrder: { string } = table.freeze({
	PieceIds.Monitor,
	PieceIds.Keyboard,
	PieceIds.Tower,
	PieceIds.Antenna,
})

local ComputerAssemblyState = {
	PieceIds = PieceIds,
	PieceOrder = PieceOrder,
}

function ComputerAssemblyState.new(requiredPieceIds: { string }?): ComputerAssemblyStateImpl
	local requiredOrder: { string } = {}
	local validPieces: { [string]: boolean } = {}

	local source = if requiredPieceIds ~= nil and #requiredPieceIds > 0
		then requiredPieceIds
		else PieceOrder
	for _, pieceId in source do
		if not validPieces[pieceId] then
			validPieces[pieceId] = true
			table.insert(requiredOrder, pieceId)
		end
	end

	local totalCount = #requiredOrder
	local collected: { [string]: boolean } = {}
	local collectedCount = 0
	local assembled = false
	local messageSent = false

	local state = {} :: ComputerAssemblyStateImpl

	function state:GetRequiredPieceIds(): { string }
		return table.clone(requiredOrder)
	end

	function state:GetCollectedCount(): number
		return collectedCount
	end

	function state:GetTotalCount(): number
		return totalCount
	end

	function state:HasPiece(pieceId: string): boolean
		return collected[pieceId] == true
	end

	function state:GetMissingPieceIds(): { string }
		local missing: { string } = {}
		for _, pieceId in requiredOrder do
			if not collected[pieceId] then
				table.insert(missing, pieceId)
			end
		end
		return missing
	end

	function state:IsReadyToAssemble(): boolean
		return collectedCount >= totalCount and not assembled
	end

	function state:IsAssembled(): boolean
		return assembled
	end

	function state:IsMessageSent(): boolean
		return messageSent
	end

	function state:TryCollectPiece(pieceId: string): CollectResult
		if not validPieces[pieceId] then
			return {
				accepted = false,
				pieceId = pieceId,
				collectedCount = collectedCount,
				totalCount = totalCount,
				readyToAssemble = collectedCount >= totalCount and not assembled,
				reason = "UnknownPiece",
			}
		end

		if assembled then
			return {
				accepted = false,
				pieceId = pieceId,
				collectedCount = collectedCount,
				totalCount = totalCount,
				readyToAssemble = false,
				reason = "AlreadyAssembled",
			}
		end

		if collected[pieceId] then
			return {
				accepted = false,
				pieceId = pieceId,
				collectedCount = collectedCount,
				totalCount = totalCount,
				readyToAssemble = collectedCount >= totalCount and not assembled,
				reason = "AlreadyCollected",
			}
		end

		collected[pieceId] = true
		collectedCount += 1

		return {
			accepted = true,
			pieceId = pieceId,
			collectedCount = collectedCount,
			totalCount = totalCount,
			readyToAssemble = collectedCount >= totalCount and not assembled,
			reason = nil,
		}
	end

	function state:TryAssemble(): AssembleResult
		if assembled then
			return {
				accepted = false,
				collectedCount = collectedCount,
				totalCount = totalCount,
				reason = "AlreadyAssembled",
			}
		end

		if collectedCount < totalCount then
			return {
				accepted = false,
				collectedCount = collectedCount,
				totalCount = totalCount,
				reason = "MissingParts",
			}
		end

		assembled = true
		return {
			accepted = true,
			collectedCount = collectedCount,
			totalCount = totalCount,
			reason = nil,
		}
	end

	function state:TrySendMessage(): SendMessageResult
		if messageSent then
			return {
				accepted = false,
				reason = "AlreadySent",
			}
		end

		if not assembled then
			return {
				accepted = false,
				reason = "NotAssembled",
			}
		end

		messageSent = true
		return {
			accepted = true,
			reason = nil,
		}
	end

	function state:Reset()
		table.clear(collected)
		collectedCount = 0
		assembled = false
		messageSent = false
	end

	return state
end

return table.freeze(ComputerAssemblyState)
