--!strict

local TableUtil = {}

function TableUtil.DeepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy: any = {}
	for k, v in value :: any do
		copy[k] = TableUtil.DeepCopy(v)
	end
	return copy
end

-- A template table counts as a "dictionary to recurse into" when it has string keys.
-- Arrays and empty containers are treated as leaf values and never merged.
local function isDictionary(t: { [any]: any }): boolean
	return next(t) ~= nil and #t == 0
end

-- Fills keys missing from `target` using `template` (deep). Never overwrites existing values.
function TableUtil.Reconcile(target: { [any]: any }, template: { [any]: any })
	for key, templateValue in template do
		local current = target[key]
		if current == nil then
			target[key] = TableUtil.DeepCopy(templateValue)
		elseif type(current) == "table" and type(templateValue) == "table" and isDictionary(templateValue) then
			TableUtil.Reconcile(current, templateValue)
		end
	end
end

function TableUtil.Count(t: { [any]: any }): number
	local n = 0
	for _ in t do
		n += 1
	end
	return n
end

return TableUtil
