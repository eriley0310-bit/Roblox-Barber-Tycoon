--!strict
-- Customer simulation tuning: categories, demand, population limits, movement and appearance.
-- Demand (customers/minute) = BaseDemand x Reputation x Marketing x Location x Pricing x Event, each clamped.

export type Range = { Min: number, Max: number }

export type Category = {
	Id: string,
	Name: string,
	Weight: number, -- relative spawn weight among unlocked categories
	MinReputation: number, -- shop reputation (0..100) needed before this category visits
	Budget: Range, -- most they will pay for a service
	Patience: Range, -- seconds of waiting tolerated before walking out
	TipChance: number, -- 0..1 at 100% satisfaction (scaled down by satisfaction)
	TipRate: Range, -- tip as a fraction of the price
	PriceSensitivity: number, -- how strongly prices above base reduce satisfaction
	Expectation: number, -- 0..1 quality they expect
	PreferredServices: { [string]: number }, -- service id -> extra weight
	WalkSpeed: number,
}

local categories: { Category } = {
	{
		Id = "budget", Name = "Budget", Weight = 30, MinReputation = 0,
		Budget = { Min = 12, Max = 22 }, Patience = { Min = 120, Max = 180 },
		TipChance = 0.25, TipRate = { Min = 0.05, Max = 0.12 }, PriceSensitivity = 1.6, Expectation = 0.55,
		PreferredServices = { buzz_cut = 3, basic_haircut = 2 }, WalkSpeed = 10,
	},
	{
		Id = "regular", Name = "Regular", Weight = 40, MinReputation = 0,
		Budget = { Min = 15, Max = 40 }, Patience = { Min = 90, Max = 150 },
		TipChance = 0.45, TipRate = { Min = 0.08, Max = 0.18 }, PriceSensitivity = 1.0, Expectation = 0.65,
		PreferredServices = { basic_haircut = 3, taper = 2, beard_trim = 1 }, WalkSpeed = 10,
	},
	{
		Id = "business", Name = "Business Professional", Weight = 18, MinReputation = 30,
		Budget = { Min = 25, Max = 65 }, Patience = { Min = 60, Max = 100 },
		TipChance = 0.6, TipRate = { Min = 0.1, Max = 0.2 }, PriceSensitivity = 0.6, Expectation = 0.75,
		PreferredServices = { taper = 3, scissor_cut = 2, beard_trim = 2 }, WalkSpeed = 12,
	},
	{
		Id = "trendy", Name = "Trend-Conscious", Weight = 16, MinReputation = 35,
		Budget = { Min = 25, Max = 60 }, Patience = { Min = 80, Max = 130 },
		TipChance = 0.5, TipRate = { Min = 0.08, Max = 0.2 }, PriceSensitivity = 0.8, Expectation = 0.75,
		PreferredServices = { fade = 4, skin_fade = 3, hair_styling = 2 }, WalkSpeed = 11,
	},
	{
		Id = "high_spender", Name = "High Spender", Weight = 8, MinReputation = 50,
		Budget = { Min = 60, Max = 150 }, Patience = { Min = 70, Max = 120 },
		TipChance = 0.7, TipRate = { Min = 0.12, Max = 0.25 }, PriceSensitivity = 0.4, Expectation = 0.82,
		PreferredServices = { premium_package = 4, scissor_cut = 2, beard_styling = 2 }, WalkSpeed = 10,
	},
	{
		Id = "vip", Name = "VIP", Weight = 4, MinReputation = 65,
		Budget = { Min = 100, Max = 250 }, Patience = { Min = 50, Max = 90 },
		TipChance = 0.8, TipRate = { Min = 0.15, Max = 0.3 }, PriceSensitivity = 0.3, Expectation = 0.88,
		PreferredServices = { vip_package = 5, premium_package = 3 }, WalkSpeed = 10,
	},
	{
		Id = "influencer", Name = "Influencer", Weight = 3, MinReputation = 75,
		Budget = { Min = 60, Max = 200 }, Patience = { Min = 60, Max = 100 },
		TipChance = 0.5, TipRate = { Min = 0.1, Max = 0.25 }, PriceSensitivity = 0.5, Expectation = 0.85,
		PreferredServices = { skin_fade = 3, hair_styling = 3, premium_package = 2 }, WalkSpeed = 11,
	},
	{
		Id = "celebrity", Name = "Celebrity", Weight = 1, MinReputation = 88,
		Budget = { Min = 150, Max = 400 }, Patience = { Min = 45, Max = 80 },
		TipChance = 0.9, TipRate = { Min = 0.2, Max = 0.4 }, PriceSensitivity = 0.2, Expectation = 0.92,
		PreferredServices = { vip_package = 5 }, WalkSpeed = 10,
	},
}

local byId: { [string]: Category } = {}
for _, category in categories do
	byId[category.Id] = table.freeze(category)
end

return table.freeze({
	Categories = categories,
	ById = byId,

	Demand = table.freeze({
		BaseDemand = 2.0, -- customers per minute for a 2-star, fairly priced shop
		ReputationMultiplier = table.freeze({ Min = 0.6, Max = 1.6 }), -- lerped over reputation 0..100
		PricingMultiplier = table.freeze({ Min = 0.5, Max = 1.3 }),
		PricingElasticity = 0.9, -- demand change per 100% price above/below base
		MarketingMultiplier = table.freeze({ Min = 1, Max = 3 }),
		LocationMultiplier = table.freeze({ Min = 0.5, Max = 2 }),
		EventMultiplier = table.freeze({ Min = 0.5, Max = 2 }),
		MinSpawnInterval = 8, -- seconds; hard floor however high demand gets
		MaxSpawnInterval = 75,
		IntervalJitter = 0.35, -- +-35% randomness on each interval
	}),

	Limits = table.freeze({
		-- A shop holds one customer per barber station and waiting chair, plus this many walking in or out
		-- (starter shop: 1 + 3 + 2 = 6), never more than MaxCustomersPerShop.
		ExtraCustomersPerShop = 2,
		MaxCustomersPerShop = 14, -- 4 stations + 8 chairs + 2
		MaxCustomersPerServer = 30,
		RigPoolSize = 12,
	}),

	Movement = table.freeze({
		AgentRadius = 1.5,
		AgentHeight = 5,
		PathRetries = 2, -- recomputes after a blocked path before falling back
		StuckSeconds = 3, -- no progress for this long counts as stuck
		WaypointTimeoutPadding = 2, -- seconds added to distance / speed before giving up on a waypoint
		ArriveDistance = 2.5,
		SeatedRootHeight = 1.15, -- HumanoidRootPart height above a seat surface while sitting
		StandingRootHeight = 3, -- HumanoidRootPart height above the floor when placed directly
	}),

	Timing = table.freeze({
		GreetWindow = 6, -- seconds a customer lingers at reception hoping to be greeted
		TutorialGreetWindow = 180,
		RequestPause = 1.2,
		PayPause = 1.5,
		ReviewSeconds = 4,
		SeatedPatienceRate = 0.5, -- patience drains at half speed once seated in the barber chair
		PatienceTick = 0.5,
		DespawnAfterLeaving = 1,
	}),

	Names = table.freeze({
		"Marcus", "Dante", "Theo", "Andre", "Leo", "Jamal", "Owen", "Rafael", "Kenji", "Malik",
		"Elijah", "Hugo", "Isaac", "Darius", "Felix", "Omar", "Victor", "Jonah", "Mateo", "Tobias",
		"Sam", "Nico", "Gabe", "Rory", "Kai", "Zane", "Arlo", "Milo", "Ezra", "Jasper",
		"Priya", "Maya", "Zoe", "Lena", "Ava", "Nora", "Ines", "Ruby", "Tess", "Kira",
	}),

	Appearance = table.freeze({
		SkinTones = table.freeze({
			Color3.fromRGB(255, 220, 190), Color3.fromRGB(234, 192, 160), Color3.fromRGB(204, 152, 115),
			Color3.fromRGB(168, 116, 84), Color3.fromRGB(124, 84, 58), Color3.fromRGB(86, 58, 42),
		}),
		ShirtColors = table.freeze({
			Color3.fromRGB(52, 90, 160), Color3.fromRGB(170, 50, 50), Color3.fromRGB(60, 130, 80),
			Color3.fromRGB(230, 230, 230), Color3.fromRGB(40, 40, 45), Color3.fromRGB(210, 160, 60),
			Color3.fromRGB(120, 70, 150), Color3.fromRGB(70, 150, 170),
		}),
		PantsColors = table.freeze({
			Color3.fromRGB(35, 45, 70), Color3.fromRGB(50, 50, 55), Color3.fromRGB(110, 90, 70),
			Color3.fromRGB(25, 25, 28), Color3.fromRGB(80, 95, 110),
		}),
		HairColors = table.freeze({
			Color3.fromRGB(25, 20, 18), Color3.fromRGB(60, 40, 25), Color3.fromRGB(110, 75, 40),
			Color3.fromRGB(190, 150, 90), Color3.fromRGB(150, 60, 35), Color3.fromRGB(170, 170, 175),
		}),
		BeardChance = 0.35, -- customers wanting a beard service always get one
		ShoeColors = table.freeze({
			Color3.fromRGB(240, 240, 240), Color3.fromRGB(30, 30, 34), Color3.fromRGB(150, 40, 40),
			Color3.fromRGB(110, 75, 45), Color3.fromRGB(50, 80, 140),
		}),
		-- The cut customers walk in with (HaircutConfig.Fades key; "None" = no fade).
		ArrivalFades = table.freeze({ None = 5, LowTaper = 2, MidFade = 1, Burst = 1, Taper = 1 }),
		GlassesChance = 0.2,
		WatchChance = 0.3,
		ScaleRange = table.freeze({ Min = 0.92, Max = 1.08 }),
	}),

	-- Review lines are chosen by satisfaction band, then a reason tag appended when it applies.
	Reviews = table.freeze({
		Bands = table.freeze({
			table.freeze({ MinSatisfaction = 85, Lines = table.freeze({ "Best cut I've had in years!", "Flawless work. I'll be back.", "Absolutely loved it!" }) }),
			table.freeze({ MinSatisfaction = 65, Lines = table.freeze({ "Solid haircut, friendly place.", "Good cut, fair price.", "Pretty happy with this." }) }),
			table.freeze({ MinSatisfaction = 45, Lines = table.freeze({ "It's okay, nothing special.", "Decent, but could be sharper.", "Average visit." }) }),
			table.freeze({ MinSatisfaction = 0, Lines = table.freeze({ "Not what I asked for.", "Disappointed with this one.", "I expected better." }) }),
		}),
		Reasons = table.freeze({
			LongWait = "The wait was long though.",
			Expensive = "A bit pricey for what it was.",
			Greeted = "Great welcome at the door.",
			Bargain = "Great value!",
		}),
		WalkoutLines = table.freeze({ "Waited forever. I'm out.", "Nobody served me.", "Too slow, leaving." }),
	}),
})
