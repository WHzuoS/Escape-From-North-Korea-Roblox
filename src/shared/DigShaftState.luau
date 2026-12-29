--!strict

export type DigResult = {
	accepted: boolean,
	clearedCount: number,
	totalLayers: number,
	completed: boolean,
	reason: string?,
}

export type DigShaftStateImpl = {
	GetTotalLayers: (self: DigShaftStateImpl) -> number,
	GetClearedCount: (self: DigShaftStateImpl) -> number,
	GetActiveLayerIndex: (self: DigShaftStateImpl) -> number?,
	IsCompleted: (self: DigShaftStateImpl) -> boolean,
	IsLayerCleared: (self: DigShaftStateImpl, layerIndex: number) -> boolean,
	TryDigLayer: (self: DigShaftStateImpl, layerIndex: number, hasShovel: boolean) -> DigResult,
	Reset: (self: DigShaftStateImpl) -> (),
}

local DEFAULT_TOTAL_LAYERS = 5

local DigShaftState = {}

function DigShaftState.new(totalLayers: number?): DigShaftStateImpl
	local count = if type(totalLayers) == "number" and totalLayers >= 1
		then math.floor(totalLayers)
		else DEFAULT_TOTAL_LAYERS
	local clearedCount = 0

	local state = {} :: DigShaftStateImpl

	function state:GetTotalLayers(): number
		return count
	end

	function state:GetClearedCount(): number
		return clearedCount
	end

	function state:GetActiveLayerIndex(): number?
		if clearedCount >= count then
			return nil
		end
		return clearedCount + 1
	end

	function state:IsCompleted(): boolean
		return clearedCount >= count
	end

	function state:IsLayerCleared(layerIndex: number): boolean
		return layerIndex >= 1 and layerIndex <= clearedCount
	end

	function state:TryDigLayer(layerIndex: number, hasShovel: boolean): DigResult
		if clearedCount >= count then
			return {
				accepted = false,
				clearedCount = clearedCount,
				totalLayers = count,
				completed = true,
				reason = "AlreadyCompleted",
			}
		end

		if not hasShovel then
			return {
				accepted = false,
				clearedCount = clearedCount,
				totalLayers = count,
				completed = false,
				reason = "NeedShovel",
			}
		end

		local expected = clearedCount + 1
		if layerIndex ~= expected then
			return {
				accepted = false,
				clearedCount = clearedCount,
				totalLayers = count,
				completed = false,
				reason = if layerIndex <= clearedCount then "AlreadyCleared" else "LockedLayer",
			}
		end

		clearedCount += 1
		local done = clearedCount >= count
		return {
			accepted = true,
			clearedCount = clearedCount,
			totalLayers = count,
			completed = done,
			reason = nil,
		}
	end

	function state:Reset()
		clearedCount = 0
	end

	return state
end

return table.freeze(DigShaftState)
