--!strict
-- Equipment levels for the haircut tools. Every tool in HaircutConfig.TrayOrder has three levels:
-- level 1 is the free starter gear every shop has; levels 2 and 3 are bought in order from the equipment store.
-- A tool's level only changes the minigame stages that use that tool: a wider success zone, a slower sweep and
-- better quality (which feeds satisfaction). Owned upgrades are saved as item ids ("<tool>_<level>", lower case)
-- in PlayerData.OwnedEquipment, so no save migration is needed.

export type Level = {
	Name: string, -- tier name shown in the store
	ZoneScale: number, -- multiplies HaircutConfig.Timing.ZoneWidth
	SweepScale: number, -- multiplies HaircutConfig.Timing.SweepPeriod (higher = slower marker)
	Quality: number, -- 0..1, BusinessMath.Satisfaction's EquipmentQuality
}

export type Item = {
	Names: { string }, -- display name per level
	Prices: { number }, -- price per level (level 1 is the free starter)
}

local levels: { Level } = {
	{ Name = "Starter", ZoneScale = 1, SweepScale = 1, Quality = 0.85 },
	{ Name = "Pro", ZoneScale = 1.3, SweepScale = 1.2, Quality = 0.93 },
	{ Name = "Elite", ZoneScale = 1.6, SweepScale = 1.4, Quality = 1 },
}

-- Preliminary prices (see docs/ECONOMY.md). The tools used most often cost the most.
local items: { [string]: Item } = {
	Clippers = { Names = { "Basic Clippers", "Pro Clippers", "Elite Clippers" }, Prices = { 0, 350, 1400 } },
	Trimmers = { Names = { "Basic Trimmers", "Pro Trimmers", "Elite Trimmers" }, Prices = { 0, 300, 1200 } },
	Scissors = { Names = { "Basic Scissors", "Pro Shears", "Elite Shears" }, Prices = { 0, 300, 1200 } },
	Razor = { Names = { "Basic Razor", "Pro Straight Razor", "Elite Straight Razor" }, Prices = { 0, 250, 1000 } },
	Comb = { Names = { "Basic Comb", "Pro Comb Set", "Elite Comb Set" }, Prices = { 0, 120, 500 } },
	Dryer = { Names = { "Basic Hair Dryer", "Pro Hair Dryer", "Elite Hair Dryer" }, Prices = { 0, 200, 800 } },
	Shampoo = { Names = { "Basic Shampoo", "Pro Shampoo", "Elite Shampoo" }, Prices = { 0, 150, 600 } },
}

for _, item in items do
	table.freeze(item.Names)
	table.freeze(item.Prices)
	table.freeze(item)
end
for _, level in levels do
	table.freeze(level)
end

return table.freeze({
	Levels = table.freeze(levels),
	MaxLevel = #levels,
	Items = table.freeze(items),
})
