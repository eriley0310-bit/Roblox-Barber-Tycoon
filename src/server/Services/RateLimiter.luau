--!strict
-- Fixed-window per-player rate limiter used by every remote handler.

local Players = game:GetService("Players")

local RateLimiter = {}

local buckets: { [Player]: { [string]: { count: number, windowStart: number } } } = {}

-- Returns true if the call is allowed (and counts it), false if the player is over the limit.
function RateLimiter.Allow(player: Player, key: string, maxCalls: number, windowSeconds: number): boolean
	local now = os.clock()
	local playerBuckets = buckets[player]
	if not playerBuckets then
		playerBuckets = {}
		buckets[player] = playerBuckets
	end

	local bucket = playerBuckets[key]
	if not bucket or now - bucket.windowStart >= windowSeconds then
		playerBuckets[key] = { count = 1, windowStart = now }
		return true
	end
	if bucket.count >= maxCalls then
		return false
	end
	bucket.count += 1
	return true
end

Players.PlayerRemoving:Connect(function(player)
	buckets[player] = nil
end)

return RateLimiter
