--!strict
-- Pure equipment helpers shared by EquipmentService, HaircutService, the store UI and the unit tests.

local EquipmentConfig = require(script.Parent.Parent.Config.EquipmentConfig)

local EquipmentMath = {}

-- Save id of one tool level, e.g. ("Clippers", 2) -> "clippers_2".
function EquipmentMath.ItemId(toolId: string, level: number): string
	return string.lower(toolId) .. "_" .. tostring(level)
end

-- Highest level of a tool in an OwnedEquipment list. Every tool is at least level 1 (the starter gear).
function EquipmentMath.LevelOf(owned: { string }, toolId: string): number
	local level = 1
	for candidate = 2, EquipmentConfig.MaxLevel do
		if table.find(owned, EquipmentMath.ItemId(toolId, candidate)) then
			level = candidate
		end
	end
	return level
end

-- Level of every tool, keyed by tool id.
function EquipmentMath.Levels(owned: { string }): { [string]: number }
	local result: { [string]: number } = {}
	for toolId in EquipmentConfig.Items do
		result[toolId] = EquipmentMath.LevelOf(owned, toolId)
	end
	return result
end

-- Next level a player can buy and its price, or nil when the tool is maxed (or unknown).
function EquipmentMath.NextUpgrade(owned: { string }, toolId: string): (number?, number?)
	local item = EquipmentConfig.Items[toolId]
	if not item then
		return nil, nil
	end
	local nextLevel = EquipmentMath.LevelOf(owned, toolId) + 1
	if nextLevel > EquipmentConfig.MaxLevel then
		return nil, nil
	end
	return nextLevel, item.Prices[nextLevel]
end

-- Minigame timing for one stage: base values (from the service's difficulty) scaled by the tool's level.
function EquipmentMath.Timing(baseZoneWidth: number, baseSweepPeriod: number, level: number): (number, number)
	local tier = EquipmentConfig.Levels[math.clamp(level, 1, EquipmentConfig.MaxLevel)]
	return baseZoneWidth * tier.ZoneScale, baseSweepPeriod * tier.SweepScale
end

function EquipmentMath.Quality(level: number): number
	return EquipmentConfig.Levels[math.clamp(level, 1, EquipmentConfig.MaxLevel)].Quality
end

return EquipmentMath
