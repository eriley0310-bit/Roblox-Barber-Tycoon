--!strict
-- Data-driven service catalog. Phase 1 only seeds StartingServices / default prices;
-- HaircutService (Phase 2) consumes the rest.

export type Service = {
	Id: string,
	Name: string,
	BasePrice: number,
	BaseDuration: number, -- seconds at skill/equipment modifier 1.0
	Difficulty: number, -- 1..5
	RequiredEquipmentCategory: string,
	RequiredSkill: number,
	UnlockRank: number, -- index into RankConfig.Ranks
	UnlockCost: number, -- 0 = free once rank is reached
	SatisfactionPotential: number, -- max satisfaction contribution, 0..100
	XpReward: number,
	RevenueCategory: string?, -- ledger category (TransactionCategories.Revenue); filled in below
}

-- Ledger category per service; anything not listed is "Haircut".
local REVENUE_CATEGORY: { [string]: string } = {
	beard_trim = "BeardGrooming",
	beard_styling = "BeardGrooming",
	premium_package = "PremiumService",
	vip_package = "VIP",
}

local services: { Service } = {
	{ Id = "basic_haircut", Name = "Basic Haircut", BasePrice = 15, BaseDuration = 25, Difficulty = 1, RequiredEquipmentCategory = "Clippers", RequiredSkill = 1, UnlockRank = 1, UnlockCost = 0, SatisfactionPotential = 70, XpReward = 10 },
	{ Id = "buzz_cut", Name = "Buzz Cut", BasePrice = 12, BaseDuration = 18, Difficulty = 1, RequiredEquipmentCategory = "Clippers", RequiredSkill = 1, UnlockRank = 1, UnlockCost = 0, SatisfactionPotential = 65, XpReward = 8 },
	{ Id = "low_taper_fade", Name = "Low Taper Fade", BasePrice = 20, BaseDuration = 30, Difficulty = 2, RequiredEquipmentCategory = "Clippers", RequiredSkill = 1, UnlockRank = 1, UnlockCost = 0, SatisfactionPotential = 76, XpReward = 13 },
	{ Id = "burst_fade", Name = "Burst Fade", BasePrice = 24, BaseDuration = 34, Difficulty = 3, RequiredEquipmentCategory = "Trimmers", RequiredSkill = 1, UnlockRank = 1, UnlockCost = 0, SatisfactionPotential = 80, XpReward = 16 },
	{ Id = "taper", Name = "Taper", BasePrice = 22, BaseDuration = 30, Difficulty = 2, RequiredEquipmentCategory = "Clippers", RequiredSkill = 2, UnlockRank = 2, UnlockCost = 150, SatisfactionPotential = 78, XpReward = 14 },
	{ Id = "fade", Name = "Fade", BasePrice = 30, BaseDuration = 38, Difficulty = 3, RequiredEquipmentCategory = "Clippers", RequiredSkill = 3, UnlockRank = 2, UnlockCost = 250, SatisfactionPotential = 85, XpReward = 20 },
	{ Id = "skin_fade", Name = "Skin Fade", BasePrice = 45, BaseDuration = 48, Difficulty = 4, RequiredEquipmentCategory = "Trimmers", RequiredSkill = 4, UnlockRank = 3, UnlockCost = 600, SatisfactionPotential = 92, XpReward = 30 },
	{ Id = "scissor_cut", Name = "Scissor Cut", BasePrice = 40, BaseDuration = 45, Difficulty = 3, RequiredEquipmentCategory = "Scissors", RequiredSkill = 3, UnlockRank = 3, UnlockCost = 500, SatisfactionPotential = 90, XpReward = 28 },
	{ Id = "hair_styling", Name = "Hair Styling", BasePrice = 25, BaseDuration = 25, Difficulty = 2, RequiredEquipmentCategory = "HairDryers", RequiredSkill = 2, UnlockRank = 2, UnlockCost = 200, SatisfactionPotential = 75, XpReward = 14 },
	{ Id = "hair_washing", Name = "Hair Washing", BasePrice = 10, BaseDuration = 15, Difficulty = 1, RequiredEquipmentCategory = "WashStations", RequiredSkill = 1, UnlockRank = 2, UnlockCost = 300, SatisfactionPotential = 60, XpReward = 6 },
	{ Id = "beard_trim", Name = "Beard Trim", BasePrice = 18, BaseDuration = 20, Difficulty = 2, RequiredEquipmentCategory = "Trimmers", RequiredSkill = 2, UnlockRank = 2, UnlockCost = 180, SatisfactionPotential = 72, XpReward = 12 },
	{ Id = "beard_styling", Name = "Beard Styling", BasePrice = 28, BaseDuration = 30, Difficulty = 3, RequiredEquipmentCategory = "Trimmers", RequiredSkill = 3, UnlockRank = 3, UnlockCost = 400, SatisfactionPotential = 84, XpReward = 18 },
	{ Id = "premium_package", Name = "Premium Haircut Package", BasePrice = 90, BaseDuration = 80, Difficulty = 4, RequiredEquipmentCategory = "Clippers", RequiredSkill = 4, UnlockRank = 5, UnlockCost = 2_500, SatisfactionPotential = 95, XpReward = 55 },
	{ Id = "vip_package", Name = "VIP Grooming Package", BasePrice = 180, BaseDuration = 140, Difficulty = 5, RequiredEquipmentCategory = "Clippers", RequiredSkill = 5, UnlockRank = 6, UnlockCost = 10_000, SatisfactionPotential = 100, XpReward = 110 },
}

local byId: { [string]: Service } = {}
for _, service in services do
	service.RevenueCategory = REVENUE_CATEGORY[service.Id] or "Haircut"
	byId[service.Id] = table.freeze(service)
end

return table.freeze({
	Services = services,
	ById = byId,
	StartingServices = table.freeze({ "basic_haircut", "buzz_cut", "low_taper_fade", "burst_fade" }),
})
