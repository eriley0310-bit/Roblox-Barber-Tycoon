--!strict
-- Argument validation helpers. Every remote handler and economy entry point uses these.

local Validate = {}

function Validate.IsFiniteNumber(value: any): boolean
	return type(value) == "number" and value == value and value > -math.huge and value < math.huge
end

-- Whole, positive amount of fictional dollars within [1, max].
function Validate.IsMoneyAmount(value: any, max: number): boolean
	return Validate.IsFiniteNumber(value) and value >= 1 and value <= max and value == math.floor(value)
end

function Validate.IsNonEmptyString(value: any, maxLength: number): boolean
	return type(value) == "string" and #value > 0 and #value <= maxLength
end

return table.freeze(Validate)
