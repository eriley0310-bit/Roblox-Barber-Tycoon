--!strict
-- Business ranks. Phase 1 only displays the rank name; ProgressionService (Phase 7) will
-- evaluate these thresholds. Rank is NOT money-only: every threshold is a combination.

export type Rank = {
	Id: string,
	Name: string,
	MinLifetimeRevenue: number,
	MinReputation: number,
	MinCustomersServed: number,
	MinEmployees: number,
}

local ranks: { Rank } = {
	{ Id = "startup", Name = "Startup Barber", MinLifetimeRevenue = 0, MinReputation = 0, MinCustomersServed = 0, MinEmployees = 0 },
	{ Id = "neighborhood", Name = "Neighborhood Barber", MinLifetimeRevenue = 500, MinReputation = 35, MinCustomersServed = 20, MinEmployees = 0 },
	{ Id = "local_favorite", Name = "Local Favorite", MinLifetimeRevenue = 2_500, MinReputation = 45, MinCustomersServed = 75, MinEmployees = 1 },
	{ Id = "established", Name = "Established Barber", MinLifetimeRevenue = 10_000, MinReputation = 55, MinCustomersServed = 200, MinEmployees = 2 },
	{ Id = "professional", Name = "Professional Studio", MinLifetimeRevenue = 40_000, MinReputation = 62, MinCustomersServed = 500, MinEmployees = 3 },
	{ Id = "premium_lounge", Name = "Premium Barber Lounge", MinLifetimeRevenue = 150_000, MinReputation = 70, MinCustomersServed = 1_200, MinEmployees = 4 },
	{ Id = "luxury", Name = "Luxury Barber Shop", MinLifetimeRevenue = 500_000, MinReputation = 78, MinCustomersServed = 3_000, MinEmployees = 6 },
	{ Id = "celebrity", Name = "Celebrity Barber Studio", MinLifetimeRevenue = 1_500_000, MinReputation = 85, MinCustomersServed = 7_000, MinEmployees = 8 },
	{ Id = "franchise", Name = "Barber Franchise", MinLifetimeRevenue = 5_000_000, MinReputation = 90, MinCustomersServed = 15_000, MinEmployees = 12 },
	{ Id = "empire", Name = "Barber Empire", MinLifetimeRevenue = 20_000_000, MinReputation = 95, MinCustomersServed = 40_000, MinEmployees = 20 },
}

return table.freeze({
	Ranks = ranks,
})
