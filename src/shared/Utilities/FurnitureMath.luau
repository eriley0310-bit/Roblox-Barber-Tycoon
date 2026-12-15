--!strict
-- Pure build-mode maths shared by the server (authority) and the client (placement preview).
-- A placement covers the cells [X, X + w) x [Z, Z + d), where w and d swap on odd quarter turns.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FurnitureConfig = require(ReplicatedStorage.Shared.Config.FurnitureConfig)

type Placement = FurnitureConfig.Placement

local FurnitureMath = {}

-- Footprint in cells for an item at a rotation.
function FurnitureMath.Footprint(itemId: string, r: number): (number, number)
	local item = FurnitureConfig.Items[itemId]
	if not item then
		return 0, 0
	end
	if r % 2 == 1 then
		return item.Depth, item.Width
	end
	return item.Width, item.Depth
end

-- Shop-local centre (studs, on the floor) and yaw (radians) of a placement.
function FurnitureMath.Center(p: Placement): (number, number, number)
	local w, d = FurnitureMath.Footprint(p.Item, p.R)
	local cell = FurnitureConfig.Cell
	local origin = FurnitureConfig.Origin
	return origin.X + (p.X + w / 2) * cell, origin.Z + (p.Z + d / 2) * cell, p.R * math.pi / 2
end

-- Cell whose footprint is centred nearest a shop-local point (for snapping the cursor).
function FurnitureMath.Snap(itemId: string, r: number, x: number, z: number): (number, number)
	local w, d = FurnitureMath.Footprint(itemId, r)
	local cell = FurnitureConfig.Cell
	local origin = FurnitureConfig.Origin
	local cx = math.floor((x - origin.X) / cell - w / 2 + 0.5)
	local cz = math.floor((z - origin.Z) / cell - d / 2 + 0.5)
	return math.clamp(cx, 0, math.max(FurnitureConfig.Columns - w, 0)), math.clamp(cz, 0, math.max(FurnitureConfig.Rows - d, 0))
end

local function overlaps(ax1: number, az1: number, ax2: number, az2: number, bx1: number, bz1: number, bx2: number, bz2: number): boolean
	return ax1 < bx2 and bx1 < ax2 and az1 < bz2 and bz1 < az2
end

-- Checks a placement against the grid, the blocked areas and the rest of the layout (ignoring its own id).
-- Returns (ok, errorCode).
function FurnitureMath.CanPlace(layout: { Placement }, p: Placement): (boolean, string?)
	if not FurnitureConfig.Items[p.Item] then
		return false, "UnknownFurniture"
	end
	if p.X % 1 ~= 0 or p.Z % 1 ~= 0 or p.R % 1 ~= 0 or p.R < 0 or p.R > 3 then
		return false, "FurnitureOutOfBounds"
	end
	local w, d = FurnitureMath.Footprint(p.Item, p.R)
	if p.X < 0 or p.Z < 0 or p.X + w > FurnitureConfig.Columns or p.Z + d > FurnitureConfig.Rows then
		return false, "FurnitureOutOfBounds"
	end
	local cell = FurnitureConfig.Cell
	local origin = FurnitureConfig.Origin
	local x1, z1 = origin.X + p.X * cell, origin.Z + p.Z * cell
	local x2, z2 = x1 + w * cell, z1 + d * cell
	for _, area in FurnitureConfig.Blocked do
		if overlaps(x1, z1, x2, z2, area.X1, area.Z1, area.X2, area.Z2) then
			return false, "FurnitureBlocked"
		end
	end
	for _, other in layout do
		if other.Id ~= p.Id then
			local ow, od = FurnitureMath.Footprint(other.Item, other.R)
			if overlaps(p.X, p.Z, p.X + w, p.Z + d, other.X, other.Z, other.X + ow, other.Z + od) then
				return false, "FurnitureBlocked"
			end
		end
	end
	return true, nil
end

function FurnitureMath.Count(layout: { Placement }, itemId: string): number
	local count = 0
	for _, p in layout do
		if p.Item == itemId then
			count += 1
		end
	end
	return count
end

function FurnitureMath.Find(layout: { Placement }, id: string): (Placement?, number?)
	for index, p in layout do
		if p.Id == id then
			return p, index
		end
	end
	return nil, nil
end

-- The placement whose footprint covers a shop-local floor point, if any.
function FurnitureMath.At(layout: { Placement }, x: number, z: number): Placement?
	local cell = FurnitureConfig.Cell
	local origin = FurnitureConfig.Origin
	local cx, cz = (x - origin.X) / cell, (z - origin.Z) / cell
	for _, p in layout do
		local w, d = FurnitureMath.Footprint(p.Item, p.R)
		if cx >= p.X and cx < p.X + w and cz >= p.Z and cz < p.Z + d then
			return p
		end
	end
	return nil
end

-- A fresh id ("F<n>") not used in the layout.
function FurnitureMath.NextId(layout: { Placement }): string
	local highest = 0
	for _, p in layout do
		local n = tonumber(string.match(p.Id, "^F(%d+)$"))
		if n and n > highest then
			highest = n
		end
	end
	return "F" .. (highest + 1)
end

function FurnitureMath.SellPrice(itemId: string): number
	local item = FurnitureConfig.Items[itemId]
	return if item then math.floor(item.Price * FurnitureConfig.SellFraction) else 0
end

-- A saved layout made safe to build: drops unknown, malformed, overlapping and over-limit entries. An item below
-- its minimum (e.g. a fixture added to the game after the save) gets its default placement back; only when that
-- spot is taken does the whole layout fall back to the default. An empty save means "never edited".
function FurnitureMath.Sanitize(raw: any): { Placement }
	local layout: { Placement } = {}
	if type(raw) == "table" then
		for _, entry in raw do
			if type(entry) == "table" and type(entry.Id) == "string" and type(entry.Item) == "string" then
				local p: Placement = {
					Id = entry.Id,
					Item = entry.Item,
					X = tonumber(entry.X) or -1,
					Z = tonumber(entry.Z) or -1,
					R = tonumber(entry.R) or 0,
				}
				local item = FurnitureConfig.Items[p.Item]
				if item and not FurnitureMath.Find(layout, p.Id) and FurnitureMath.Count(layout, p.Item) < item.Max and FurnitureMath.CanPlace(layout, p) then
					table.insert(layout, p)
				end
			end
		end
	end
	if #layout > 0 then
		for _, default in FurnitureConfig.DefaultLayout do
			local item = FurnitureConfig.Items[default.Item]
			if FurnitureMath.Count(layout, item.Id) < item.Min then
				local restored = table.clone(default)
				if FurnitureMath.Find(layout, restored.Id) then
					restored.Id = FurnitureMath.NextId(layout)
				end
				if FurnitureMath.CanPlace(layout, restored) then
					table.insert(layout, restored)
				end
			end
		end
		for _, item in FurnitureConfig.Items do
			if FurnitureMath.Count(layout, item.Id) < item.Min then
				layout = {}
				break
			end
		end
	end
	if #layout == 0 then
		for _, p in FurnitureConfig.DefaultLayout do
			table.insert(layout, table.clone(p))
		end
	end
	return layout
end

return FurnitureMath
