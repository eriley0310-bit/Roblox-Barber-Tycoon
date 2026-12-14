--!strict
-- Economy tuning. All values here are preliminary balancing targets (see docs/ECONOMY.md).

return table.freeze({
	StartingCash = 500,
	StartingReputation = 40, -- 0..100 internal scale; stars = reputation / 20
	MaxReputation = 100,

	MaxSingleTransaction = 100_000_000,
	MaxLedgerEntries = 50, -- most recent entries kept in the save file
	MaxIdempotencyKeys = 1000, -- per-session duplicate-payment guard window

	-- Pricing limits relative to a service's base price (enforced server-side in a later phase).
	MinPriceMultiplier = 0.5,
	MaxPriceMultiplier = 2.5,
})
