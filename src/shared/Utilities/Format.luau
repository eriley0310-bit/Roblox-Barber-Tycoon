--!strict

local Format = {}

local function withCommas(n: number): string
	local s = tostring(math.floor(math.abs(n) + 0.5))
	local out = s
	while true do
		local replaced, count = string.gsub(out, "^(%d+)(%d%d%d)", "%1,%2")
		out = replaced
		if count == 0 then
			break
		end
	end
	return out
end

-- 1234567 -> "$1,234,567"; -5 -> "-$5"
function Format.Money(amount: number): string
	local rounded = math.floor(amount + 0.5)
	if rounded < 0 then
		return "-$" .. withCommas(rounded)
	end
	return "$" .. withCommas(rounded)
end

-- Reputation (0..100) -> stars (0..5) with one decimal, e.g. 2.0
function Format.Stars(reputation: number): string
	return string.format("%.1f", math.clamp(reputation, 0, 100) / 20)
end

return Format
