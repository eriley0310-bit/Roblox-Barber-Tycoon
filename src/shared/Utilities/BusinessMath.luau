--!strict
-- Pure business formulas (no instances, no services) so they are unit-testable and shared by
-- server systems and client previews. Every output is clamped to a sane range.

local CustomerConfig = require(script.Parent.Parent.Config.CustomerConfig)
local HaircutConfig = require(script.Parent.Parent.Config.HaircutConfig)

local BusinessMath = {}

local function lerp(a: number, b: number, t: number): number
	return a + (b - a) * t
end

local function clampRange(value: number, range: { Min: number, Max: number }): number
	return math.clamp(value, range.Min, range.Max)
end

local function finite(value: number, fallback: number): number
	if value ~= value or value == math.huge or value == -math.huge then
		return fallback
	end
	return value
end

-- Reputation 0..100 -> demand multiplier.
function BusinessMath.ReputationMultiplier(reputation: number): number
	local range = CustomerConfig.Demand.ReputationMultiplier
	return lerp(range.Min, range.Max, math.clamp(finite(reputation, 0), 0, 100) / 100)
end

-- priceRatio = average (current price / base price) over offered services. 1.0 = list price.
function BusinessMath.PricingMultiplier(priceRatio: number): number
	local demand = CustomerConfig.Demand
	local ratio = math.max(finite(priceRatio, 1), 0)
	return clampRange(1 - (ratio - 1) * demand.PricingElasticity, demand.PricingMultiplier)
end

export type DemandInputs = {
	Reputation: number,
	PriceRatio: number,
	Marketing: number?,
	Location: number?,
	Event: number?,
}

-- Customers per minute. Separate from physical capacity: excess demand becomes queues and walkouts.
function BusinessMath.CustomerDemand(inputs: DemandInputs): number
	local demand = CustomerConfig.Demand
	local value = demand.BaseDemand
		* BusinessMath.ReputationMultiplier(inputs.Reputation)
		* BusinessMath.PricingMultiplier(inputs.PriceRatio)
		* clampRange(finite(inputs.Marketing or 1, 1), demand.MarketingMultiplier)
		* clampRange(finite(inputs.Location or 1, 1), demand.LocationMultiplier)
		* clampRange(finite(inputs.Event or 1, 1), demand.EventMultiplier)
	return math.max(value, 0)
end

-- Seconds until the next arrival. `jitter01` is a uniform random number in [0, 1].
function BusinessMath.SpawnInterval(customersPerMinute: number, jitter01: number): number
	local demand = CustomerConfig.Demand
	local base = if customersPerMinute > 0 then 60 / customersPerMinute else demand.MaxSpawnInterval
	local jitter = 1 + (math.clamp(jitter01, 0, 1) * 2 - 1) * demand.IntervalJitter
	return math.clamp(base * jitter, demand.MinSpawnInterval, demand.MaxSpawnInterval)
end

-- Accuracy (0..1) for a timing hit: distance of the marker from the zone centre, in bar units.
function BusinessMath.HitAccuracy(distanceFromCentre: number, zoneWidth: number): number
	local halfWidth = math.max(zoneWidth / 2, 1e-3)
	local units = math.abs(finite(distanceFromCentre, 1)) / halfWidth
	if units <= HaircutConfig.Timing.PerfectFraction then
		return 1
	end
	local falloff = HaircutConfig.Timing.MissFalloff
	return math.clamp(1 - (units - HaircutConfig.Timing.PerfectFraction) / (falloff - HaircutConfig.Timing.PerfectFraction), 0, 1)
end

export type SatisfactionInputs = {
	Accuracy: number, -- 0..1 from the minigame (or employee skill later)
	EquipmentQuality: number, -- 0..1
	OptionalDone: boolean,
	Expectation: number, -- 0..1 from the customer category
	SatisfactionPotential: number, -- 0..100 from the service
	Waited: number, -- seconds
	Patience: number, -- seconds
	PriceRatio: number, -- paid price / base price
	PriceSensitivity: number,
	Greeted: boolean,
}

export type SatisfactionBreakdown = {
	Total: number,
	Quality: number,
	Wait: number,
	Price: number,
	Greeting: number,
}

-- Weighted, normalised 0..100 satisfaction.
function BusinessMath.Satisfaction(inputs: SatisfactionInputs): SatisfactionBreakdown
	local weights = HaircutConfig.SatisfactionWeights
	local quality = math.clamp(finite(inputs.Accuracy, 0), 0, 1) * math.clamp(finite(inputs.EquipmentQuality, 0), 0, 1)
	if inputs.OptionalDone then
		quality += HaircutConfig.Session.OptionalBonus
	end
	local expectation = math.max(finite(inputs.Expectation, 0.5), 0.1)
	local potential = math.clamp(finite(inputs.SatisfactionPotential, 100), 0, 100)
	local qualityScore = math.clamp(quality / expectation, 0, 1) * potential

	local patience = math.max(finite(inputs.Patience, 1), 1)
	local waitScore = math.clamp(1 - finite(inputs.Waited, 0) / patience, 0, 1) * 100

	local over = math.max(finite(inputs.PriceRatio, 1) - 1, 0)
	local priceScore = math.clamp(1 - over * math.max(finite(inputs.PriceSensitivity, 1), 0), 0, 1) * 100

	local greetingScore = if inputs.Greeted then 100 else HaircutConfig.UngreetedScore

	local total = qualityScore * weights.Quality + waitScore * weights.Wait + priceScore * weights.Price + greetingScore * weights.Greeting
	return {
		Total = math.clamp(total, 0, 100),
		Quality = qualityScore,
		Wait = waitScore,
		Price = priceScore,
		Greeting = greetingScore,
	}
end

-- 0..100 satisfaction -> 1..5 stars, rounded to the nearest half star.
function BusinessMath.Stars(satisfaction: number): number
	local stars = 1 + 4 * math.clamp(finite(satisfaction, 0), 0, 100) / 100
	return math.floor(stars * 2 + 0.5) / 2
end

-- Whole-dollar tip. roll01 decides whether they tip; rate01 picks within the category's tip range.
function BusinessMath.Tip(price: number, satisfaction: number, category: CustomerConfig.Category, roll01: number, rate01: number): number
	local happiness = math.clamp(finite(satisfaction, 0), 0, 100) / 100
	if roll01 >= category.TipChance * happiness then
		return 0
	end
	local rate = lerp(category.TipRate.Min, category.TipRate.Max, math.clamp(rate01, 0, 1))
	return math.max(1, math.floor(price * rate * happiness + 0.5))
end

-- Reputation change for one finished visit (bounded, so one bad visit can never sink a shop).
function BusinessMath.ReputationDelta(satisfaction: number): number
	local cfg = HaircutConfig.Reputation
	local delta = (math.clamp(finite(satisfaction, 0), 0, 100) - cfg.NeutralSatisfaction) * cfg.GainPerPoint
	return math.clamp(delta, -cfg.MaxLossPerVisit, cfg.MaxGainPerVisit)
end

return table.freeze(BusinessMath)
