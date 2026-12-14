--!strict
-- Customer hair as individual strands. Pure data + maths shared by the server (state, tests) and the
-- client (HairController builds the parts). The server never builds strands: it publishes each section's
-- state as model attributes (see CustomerRig), and every client lays out its own strands from them.
--
-- Coordinates are fractions of the head size: the head spans -0.5..0.5 on each axis, faces -Z, +Y is up.
-- The head is modelled as a superellipsoid (exponent 4), close to the R15 head's rounded-box shape.
--
-- Each strand has a root on the scalp, a direction (its style's comb direction, lifted off the head by
-- `Lift`) and a full length. Cutting scales every strand of a section; a fade scales each strand by its
-- position (same fade shapes as HaircutConfig.Fades), so the fade reads as a gradient of shorter strands.

local HaircutConfig = require(script.Parent.Parent.Config.HaircutConfig)

local V = Vector3.new

export type Look = {
	Length: number, -- strand length at full hair length (head units)
	Lift: number, -- 0 = lies along the head, 1 = sticks straight out
	Flow: (root: Vector3, normal: Vector3) -> Vector3, -- comb direction (head space)
	Spread: number?, -- random wobble of the direction (0..1)
	Width: number?, -- strand width (head units)
	LengthAt: ((root: Vector3) -> number)?, -- per-root length multiplier
	LiftAt: ((root: Vector3) -> number)?, -- per-root multiplier of how far a lying strand rises off the head
	Curl: boolean?, -- each strand is a short hook (out, then bent back) instead of a straight spike
}

export type Style = {
	Name: string,
	Weight: number,
	Top: Look,
	Sides: Look,
	Back: Look?, -- defaults to Sides
}

export type Root = { Pos: Vector3, Normal: Vector3 }

export type Strand = {
	Pos: Vector3, -- root on the scalp
	Normal: Vector3,
	-- Polyline at full hair length, from just off the root to the tip (2 points, or 3 when the strand is
	-- long enough to bend round the head). Each piece is one part; cutting trims from the tip.
	Points: { Vector3 },
	Length: number, -- polyline length at full hair length
	Width: number,
	Shade: number, -- > 0 lighter, < 0 darker than the hair colour
}

-- Cut/fade state of one section, as published by the server.
export type SectionState = {
	Length: number, -- 0..1 of full length (styling can push it slightly above 1)
	Fades: { string }?, -- HaircutConfig.Fades keys; the shortest share wins per strand
	FadeTop: number, -- fade blends from FadeFloor (share 0) up to FadeTop (share 1)
	FadeFloor: number?, -- forced floor (0) for a fade the customer walked in with
}

local HairStyles = {}

HairStyles.Tag = "CustomerHair" -- CollectionService tag on customer models whose hair clients should build
HairStyles.Sections = HaircutConfig.Sections
HairStyles.SkinBelow = 0.05 -- effective length under which a strand is shaved to skin
HairStyles.Thickness = 0.024 -- strand thickness (head units)
HairStyles.RootLift = 0.03 -- strands start just off the scalp so they never z-fight with it

local BEND_FROM = 0.22 -- strands at least this long get a bend (3 points)
local HUG_BELOW = -0.45 -- below this height hair stops following the head and hangs freely
local WALK_STEP = 0.03

----------------------------------------------------------------------
-- Scalp roots
----------------------------------------------------------------------

local EXP = 4
local SIDE_BOTTOM = -0.26 -- sideburn
local NAPE_BOTTOM = -0.42
local TOP_FROM = 0.3 -- above this height a root belongs to the Top section
local FRONT_HAIRLINE = 0.4 -- forehead: front-facing roots below this are skin

local function sgn(x: number): number
	return if x < 0 then -1 else 1
end

-- Point on the head surface in direction `dir` from the centre, and the outward normal there.
local function surface(dir: Vector3): (Vector3, Vector3)
	local s = 0.5 / ((math.abs(dir.X) ^ EXP + math.abs(dir.Y) ^ EXP + math.abs(dir.Z) ^ EXP) ^ (1 / EXP))
	local p = dir * s
	local n = V(sgn(p.X) * math.abs(p.X) ^ (EXP - 1), sgn(p.Y) * math.abs(p.Y) ^ (EXP - 1), sgn(p.Z) * math.abs(p.Z) ^ (EXP - 1)).Unit
	return p, n
end

-- Evenly spread directions (Fibonacci sphere).
local function fibonacci(count: number, visit: (dir: Vector3) -> ())
	local golden = math.pi * (3 - math.sqrt(5))
	for i = 0, count - 1 do
		local y = 1 - 2 * (i + 0.5) / count
		local r = math.sqrt(1 - y * y)
		local phi = i * golden
		visit(V(math.cos(phi) * r, y, math.sin(phi) * r))
	end
end

local function hairSection(p: Vector3, n: Vector3): string?
	if p.Y > TOP_FROM then
		if n.Z < -0.55 and p.Y < FRONT_HAIRLINE then
			return nil -- forehead
		end
		return "Top"
	end
	local bottom = SIDE_BOTTOM + (NAPE_BOTTOM - SIDE_BOTTOM) * math.clamp(n.Z, 0, 1)
	if p.Y >= bottom and n.Z > -0.25 then
		if n.Z > 0.7 then
			return "Back"
		end
		return if p.X > 0 then "RightSide" else "LeftSide"
	end
	return nil
end

local function isBeard(p: Vector3, n: Vector3): boolean
	-- Jaw and chin, from cheek to cheek: higher on the cheeks, below the mouth at the front.
	return n.Z <= 0.1 and p.Y <= -0.34 + 0.16 * math.abs(n.X)
end

local function buildRoots(): { [string]: { Root } }
	local roots: { [string]: { Root } } = {}
	for _, name in HairStyles.Sections do
		roots[name] = {}
	end
	-- The top is what players look at, so it is sampled more densely than the short sides and back.
	fibonacci(1150, function(dir)
		local p, n = surface(dir)
		if hairSection(p, n) == "Top" then
			table.insert(roots.Top, { Pos = p, Normal = n })
		end
	end)
	fibonacci(900, function(dir)
		local p, n = surface(dir)
		local section = hairSection(p, n)
		if section and section ~= "Top" then
			table.insert(roots[section], { Pos = p, Normal = n })
		end
	end)
	fibonacci(700, function(dir)
		local p, n = surface(dir)
		if hairSection(p, n) == nil and isBeard(p, n) then
			table.insert(roots.Beard, { Pos = p, Normal = n })
		end
	end)
	-- Moustache: a small explicit grid above the lip.
	for i = 0, 9 do
		for j = 0, 1 do
			local p, n = surface(V(-0.18 + i * 0.04, -0.17 + j * 0.035, -0.5).Unit)
			table.insert(roots.Beard, { Pos = p, Normal = n })
		end
	end
	return roots
end

HairStyles.Roots = buildRoots()

----------------------------------------------------------------------
-- Styles
----------------------------------------------------------------------

local function const(v: Vector3): (Vector3, Vector3) -> Vector3
	return function()
		return v
	end
end

local SHORT_SIDES: Look = { Length = 0.17, Lift = 0.04, Flow = const(V(0, -1, 0.3)), Spread = 0.12, Width = 0.06 }
local SHORT_BACK: Look = { Length = 0.17, Lift = 0.04, Flow = const(V(0, -1, 0)), Spread = 0.12, Width = 0.06 }

HairStyles.Beard = { Length = 0.1, Lift = 0.3, Flow = const(V(0, -1, -0.2)), Spread = 0.3, Width = 0.05 } :: Look

HairStyles.Styles = {
	{
		-- Textured fringe: messy top pushed forward, front strands falling over the forehead.
		Name = "TexturedFringe",
		Weight = 4,
		Top = {
			Length = 0.42,
			Lift = 0.3,
			Spread = 0.45,
			Flow = function(p)
				return if p.Z < -0.15 then V(p.X * 0.4, -0.7, -1) else V(p.X * 0.3, -0.1, -1)
			end,
			LengthAt = function(p)
				return if p.Z < -0.15 then 0.75 else 1 -- fringe stops above the eyes
			end,
		},
		Sides = SHORT_SIDES,
		Back = SHORT_BACK,
	},
	{
		-- Curly: short springy strands pointing every which way.
		Name = "Curly",
		Weight = 3,
		Top = { Length = 0.24, Lift = 0.55, Width = 0.07, Curl = true, Flow = const(V(0, 1, 0)) },
		Sides = { Length = 0.16, Lift = 0.4, Width = 0.065, Curl = true, Flow = const(V(0, -1, 0.2)) },
	},
	{
		-- French crop: short choppy top combed forward to a blunt fringe.
		Name = "Crop",
		Weight = 2,
		Top = {
			Length = 0.26,
			Lift = 0.25,
			Spread = 0.25,
			Flow = const(V(0, -0.25, -1)),
			LengthAt = function(p)
				return if p.Z < -0.2 then 0.55 else 1 -- blunt fringe mid-forehead, clear of the eyes
			end,
		},
		Sides = SHORT_SIDES,
		Back = SHORT_BACK,
	},
	{
		-- Quiff: front swept up and back, shorter toward the crown.
		Name = "Quiff",
		Weight = 2,
		Top = {
			Length = 0.4,
			Lift = 0.45,
			Spread = 0.2,
			Flow = function(p)
				return if p.Z < 0.05 then V(0, 1, 0.7) else V(0, -0.2, 1)
			end,
			LengthAt = function(p)
				return math.clamp(1.1 - p.Z * 0.9, 0.65, 1.4)
			end,
			LiftAt = function(p)
				return math.clamp(1 - p.Z * 5, 0.4, 3) -- front rises well off the head, the crown lies flat
			end,
		},
		Sides = SHORT_SIDES,
		Back = SHORT_BACK,
	},
	{
		-- Spiky: strands standing up off the crown.
		Name = "Spiky",
		Weight = 1,
		Top = { Length = 0.32, Lift = 0.85, Spread = 0.35, Width = 0.07, Flow = const(V(0, 1, 0)) },
		Sides = SHORT_SIDES,
		Back = SHORT_BACK,
	},
	{
		-- Long: top swept back, sides and back falling past the ears and down the neck.
		Name = "Long",
		Weight = 1,
		Top = { Length = 0.6, Lift = 0.15, Spread = 0.2, Flow = function(p)
			return V(p.X * 0.6, -0.3, 0.8)
		end },
		Sides = { Length = 0.85, Lift = 0.08, Spread = 0.12, Flow = const(V(0, -1, 0.15)) },
		Back = { Length = 0.9, Lift = 0.08, Spread = 0.12, Flow = const(V(0, -1, 0.05)) },
	},
} :: { Style }

function HairStyles.Pick(rng: Random): Style
	local total = 0
	for _, style in HairStyles.Styles do
		total += style.Weight
	end
	local roll = rng:NextNumber() * total
	for _, style in HairStyles.Styles do
		roll -= style.Weight
		if roll <= 0 then
			return style
		end
	end
	return HairStyles.Styles[1]
end

function HairStyles.ByName(name: string): Style?
	for _, style in HairStyles.Styles do
		if style.Name == name then
			return style
		end
	end
	return nil
end

local function lookFor(style: Style, sectionName: string): Look
	if sectionName == "Top" then
		return style.Top
	elseif sectionName == "Back" then
		return style.Back or style.Sides
	elseif sectionName == "Beard" then
		return HairStyles.Beard
	end
	return style.Sides
end

local function tangentOf(v: Vector3, n: Vector3): Vector3
	local t = v - n * v:Dot(n)
	return if t.Magnitude > 1e-3 then t.Unit else n
end

-- Path of a strand that lies along the head: walks over the surface in the comb direction, layering a
-- little further out as it goes, and hangs freely once it passes below the jaw line.
local function walk(root: Root, flow: Vector3, length: number, volume: number): { Vector3 }
	local p, n = root.Pos, root.Normal
	local hanging = false
	local path = { root.Pos + root.Normal * HairStyles.RootLift }
	local travelled = 0
	while travelled < length - 1e-6 do
		local step = math.min(WALK_STEP, length - travelled)
		travelled += step
		local t = tangentOf(flow, n)
		if hanging then
			p += flow.Unit * step
		else
			local q = p + t * step
			if q.Y < HUG_BELOW then
				hanging = true
				p = q
			else
				p, n = surface(q.Unit)
			end
		end
		table.insert(path, p + n * (HairStyles.RootLift + volume * travelled / length))
	end
	return path
end

-- Point at distance `at` along a polyline.
local function along(path: { Vector3 }, at: number): Vector3
	local done = 0
	for i = 2, #path do
		local piece = (path[i] - path[i - 1]).Magnitude
		if done + piece >= at then
			return path[i - 1]:Lerp(path[i], if piece > 0 then (at - done) / piece else 0)
		end
		done += piece
	end
	return path[#path]
end

local function polylineLength(points: { Vector3 }): number
	local total = 0
	for i = 2, #points do
		total += (points[i] - points[i - 1]).Magnitude
	end
	return total
end

-- The strands of one section for one customer (same seed => same strands on every client).
function HairStyles.Strands(style: Style, sectionName: string, seed: number): { Strand }
	local look = lookFor(style, sectionName)
	local index = table.find(HairStyles.Sections, sectionName) or 0
	local rng = Random.new(seed * 31 + index)
	local strands: { Strand } = {}
	for _, root in HairStyles.Roots[sectionName] or {} do
		local n = root.Normal
		local flow = look.Flow(root.Pos, n)
		local spread = look.Spread or 0
		if spread > 0 then
			flow = flow.Unit + V(rng:NextNumber(-1, 1), rng:NextNumber(-1, 1), rng:NextNumber(-1, 1)) * spread * 0.6
		end
		local length = look.Length * (if look.LengthAt then look.LengthAt(root.Pos) else 1) * rng:NextNumber(0.85, 1.15)
		local base = root.Pos + n * HairStyles.RootLift
		local points: { Vector3 }
		if look.Curl then
			-- A hook: out and to one side, then bent back over, so a head of them reads as tight curls.
			local angle = rng:NextNumber(0, 2 * math.pi)
			local side = tangentOf(V(math.cos(angle), rng:NextNumber(-1, 1), math.sin(angle)), n)
			if side == n then
				side = tangentOf(Vector3.xAxis, n) -- random pick was along the normal
			end
			local bend = base + n * (length * 0.5) + side * (length * 0.3)
			points = { base, bend, bend + (n * 0.25 - side).Unit * (length * 0.5) }
		elseif look.Lift >= 0.5 then
			-- Springy / spiky: a straight strand standing off the head.
			local dir = (n * look.Lift + tangentOf(flow, n) * (1 - look.Lift)).Unit
			points = { base, base + dir * length }
		else
			-- Lies along the head, lifted a little more toward the tip by the style's Lift (volume).
			local lift = look.Lift * (if look.LiftAt then look.LiftAt(root.Pos) else 1)
			local path = walk(root, flow, length, 0.02 + lift * 0.25)
			local pathLength = polylineLength(path)
			points = if length >= BEND_FROM then { path[1], along(path, pathLength * 0.5), path[#path] } else { path[1], path[#path] }
		end
		table.insert(strands, {
			Pos = root.Pos,
			Normal = n,
			Points = points,
			Length = polylineLength(points),
			Width = (look.Width or 0.05) * rng:NextNumber(0.8, 1.2),
			Shade = rng:NextNumber(-0.09, 0.09),
		})
	end
	return strands
end

----------------------------------------------------------------------
-- Fades
----------------------------------------------------------------------

local function ramp(value: number, low: number, high: number): number
	if high <= low then
		return if value >= high then 1 else 0
	end
	return math.clamp((value - low) / (high - low), 0, 1)
end

-- Share (0..1) of the cut length a strand at `pos` keeps under one fade shape.
local function shapeShare(shape: any, pos: Vector3, normal: Vector3): number
	local share = 1
	if shape.Skin and shape.Full then
		-- Blend side -> back values by how much the root faces backwards.
		local back = math.clamp((normal.Z - 0.3) / 0.5, 0, 1)
		local skin = shape.Skin + ((shape.BackSkin or shape.Skin) - shape.Skin) * back
		local full = shape.Full + ((shape.BackFull or shape.Full) - shape.Full) * back
		local minShare = shape.Min or 0
		share = math.min(share, minShare + (1 - minShare) * ramp(pos.Y, skin, full))
	end
	if shape.EarInner and shape.EarOuter then
		local ear = HaircutConfig.EarPosition
		local nearest = V(if pos.X < 0 then -ear.X else ear.X, ear.Y, ear.Z)
		share = math.min(share, ramp((pos - nearest).Magnitude, shape.EarInner, shape.EarOuter))
	end
	return share
end

-- Length (0..1+) a strand at `pos` has under the section's cut and fades.
function HairStyles.Effective(state: SectionState, pos: Vector3, normal: Vector3): number
	local fades = state.Fades
	if not fades or #fades == 0 then
		return state.Length
	end
	local share = 1
	for _, name in fades do
		local shape = HaircutConfig.Fades[name]
		if shape then
			share = math.min(share, shapeShare(shape, pos, normal))
		end
	end
	local floor = math.min(state.Length, state.FadeFloor or state.Length)
	local top = math.max(floor, state.FadeTop)
	return floor + share * (top - floor)
end

return HairStyles
