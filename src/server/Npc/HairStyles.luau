--!strict
-- Customer hair, fitted to the R15 head (no asset ids):
--   * Shell - a copy of the head's own mesh, slightly enlarged and lifted: the top of the hair has exactly
--             the head's rounded shape
--   * Tile  - small thin "pixels" wrapped around the head's rounded-square outline (sides, back, beard).
--             They hug the head instead of boxing it in, and fades show as a fine gradient across them
--   * Block / Wedge / Ball - small clumps, strands and curls that give each style its texture
--
-- Coordinates are fractions of the head size: the head spans -0.5..0.5 on each axis, faces -Z, +Y is up.
-- Seen from above, the R15 head is a rounded square with corner radius ~0.22 (checked in Studio).
--
-- Every piece belongs to a haircut section (Top / LeftSide / RightSide / Back / Beard); cutting a section
-- changes only its pieces (see CustomerRig.layoutSection):
--   * Shell pieces blend from their Short* shape (length 0) to the full shape (length 1)
--   * Tiles get thinner and see-through as their effective length drops; a fade sets that per tile
--   * Block / Wedge / Ball tufts shrink a little with length and disappear below MinLength

export type Kind = "Shell" | "Tile" | "Block" | "Wedge" | "Ball"

export type Piece = {
	Kind: Kind,
	Pos: Vector3,
	Size: Vector3,
	Rot: Vector3?, -- degrees (X, Y, Z); Block / Wedge / Ball / Shell
	ShortPos: Vector3?, -- Shell only
	ShortSize: Vector3?,
	MinLength: number?, -- tufts only
	Shade: number?, -- > 0 lighter, < 0 darker than the base hair colour
	Alpha: number?, -- base transparency (shells)
	-- Tile only: Pos is the tile centre on the head surface, Face its outward normal, Tangent its
	-- horizontal direction; Size.X / Size.Y are its width / height; MaxThick its thickness at full length.
	Face: Vector3?,
	Tangent: Vector3?,
	MaxThick: number?,
}

export type Style = {
	Name: string,
	Weight: number,
	Sections: { [string]: { Piece } },
}

local V = Vector3.new

local HairStyles = {}

HairStyles.DefaultMinLength = 0.4 -- clippers cut to 0.35, so they remove every tuft
HairStyles.CornerRadius = 0.22

----------------------------------------------------------------------
-- Head outline: a rounded square, walked by arc length
----------------------------------------------------------------------

local R = HairStyles.CornerRadius
local A = 0.5 - R -- half-length of each flat edge
local CORNER = math.pi * R / 2
local EDGE = 2 * A
local PERIMETER = 4 * EDGE + 4 * CORNER

-- Point and outward normal (both in the XZ plane) at arc length s, starting at the front centre (0, -0.5)
-- and walking toward +X (the customer's right... seen from the front, the head's -X is its right side;
-- only symmetry matters here).
local function outline(s: number): (Vector3, Vector3)
	s = s % PERIMETER
	-- Segments: half front edge, then corner, edge, corner, edge, corner, edge, corner, half front edge.
	local segments = {
		{ "line", A, V(0, 0, -0.5), V(1, 0, 0), V(0, 0, -1) },
		{ "arc", CORNER, V(A, 0, -A), -90 },
		{ "line", EDGE, V(0.5, 0, -A), V(0, 0, 1), V(1, 0, 0) },
		{ "arc", CORNER, V(A, 0, A), 0 },
		{ "line", EDGE, V(A, 0, 0.5), V(-1, 0, 0), V(0, 0, 1) },
		{ "arc", CORNER, V(-A, 0, A), 90 },
		{ "line", EDGE, V(-0.5, 0, A), V(0, 0, -1), V(-1, 0, 0) },
		{ "arc", CORNER, V(-A, 0, -A), 180 },
		{ "line", A, V(-A, 0, -0.5), V(1, 0, 0), V(0, 0, -1) },
	}
	for _, seg in segments do
		local length = seg[2] :: number
		if s <= length then
			if seg[1] == "line" then
				local start, dir, normal = seg[3] :: Vector3, seg[4] :: Vector3, seg[5] :: Vector3
				return start + dir * s, normal
			else
				local centre, startDeg = seg[3] :: Vector3, seg[4] :: number
				local angle = math.rad(startDeg) + s / R
				local normal = V(math.cos(angle), 0, math.sin(angle))
				return centre + normal * R, normal
			end
		end
		s -= length
	end
	return V(0, 0, -0.5), V(0, 0, -1)
end

-- Arc-length landmarks.
local S_RIGHT_TEMPLE = A + CORNER * 0.85 -- just round the front corner, on the side of the head
local S_BACK_RIGHT = A + CORNER + EDGE + CORNER / 2 -- middle of the back corner
local S_BACK_LEFT = S_BACK_RIGHT + CORNER + EDGE
local S_LEFT_TEMPLE = PERIMETER - S_RIGHT_TEMPLE

-- Hairline heights.
local SIDE_BOTTOM = -0.26 -- sideburn
local NAPE_BOTTOM = -0.42
local WRAP_TOP = 0.3 -- the top shell takes over above this

local TILE_WIDTH = 0.1
local TILE_HEIGHT = 0.11

-- Deterministic per-tile shade so the hair has a pixel texture.
local function jitter(i: number, j: number): number
	return (((i * 37 + j * 11) % 7) - 3) * 0.018
end

-- Tiles between arc lengths s0..s1 (s1 may exceed the perimeter), bottom edge per column from `bottomAt`.
local function wrap(s0: number, s1: number, bottomAt: (normal: Vector3) -> number, topAt: (normal: Vector3) -> number, maxThick: number, width: number, height: number, thinAt: number?): { Piece }
	local tiles: { Piece } = {}
	local cols = math.max(1, math.round((s1 - s0) / width))
	local w = (s1 - s0) / cols
	for i = 0, cols - 1 do
		local point, normal = outline(s0 + (i + 0.5) * w)
		local tangent = V(-normal.Z, 0, normal.X)
		local bottom, top = bottomAt(normal), topAt(normal)
		local rows = math.max(1, math.round((top - bottom) / height))
		local h = (top - bottom) / rows
		for j = 0, rows - 1 do
			table.insert(tiles, {
				Kind = "Tile",
				Pos = V(point.X, bottom + (j + 0.5) * h, point.Z),
				Face = normal,
				Tangent = tangent,
				Size = V(w * 1.08, h * 1.04, 0), -- slight overlap hides seams on the curve
				-- Thinner toward the face edge (thinAt), so the side hair blends into the temple.
				MaxThick = if thinAt then maxThick * math.clamp(0.3 + math.abs(s0 + (i + 0.5) * w - thinAt) / 0.3, 0.3, 1) else maxThick,
				Shade = jitter(i, j) - (rows - 1 - j) * 0.008, -- a touch darker low down
			})
		end
	end
	return tiles
end

local function hairBottom(normal: Vector3): number
	-- Sideburn height on the sides, dropping to the nape at the back.
	return SIDE_BOTTOM + (NAPE_BOTTOM - SIDE_BOTTOM) * math.clamp(normal.Z, 0, 1)
end

local function hairTop(_: Vector3): number
	return WRAP_TOP
end

local function sideTiles(right: boolean): { Piece }
	if right then
		return wrap(S_RIGHT_TEMPLE, S_BACK_RIGHT, hairBottom, hairTop, 0.085, TILE_WIDTH, TILE_HEIGHT, S_RIGHT_TEMPLE)
	end
	return wrap(S_BACK_LEFT, S_LEFT_TEMPLE, hairBottom, hairTop, 0.085, TILE_WIDTH, TILE_HEIGHT, S_LEFT_TEMPLE)
end

local function backTiles(): { Piece }
	return wrap(S_BACK_RIGHT, S_BACK_LEFT, hairBottom, hairTop, 0.1, TILE_WIDTH, TILE_HEIGHT)
end

----------------------------------------------------------------------
-- Top of the head
----------------------------------------------------------------------

-- Lifted copy of the head mesh, tilted so the hairline sits above the eyes. At length 0 it is a thin
-- see-through cap (a buzz).
local function topShell(): Piece
	return {
		Kind = "Shell",
		Pos = V(0, 0.42, 0.04),
		Size = V(1.06, 0.42, 1.07),
		ShortPos = V(0, 0.4, 0.04),
		ShortSize = V(1.025, 0.34, 1.03),
		Rot = V(12, 0, 0),
	}
end

local function add(sections: { [string]: { Piece } }, sectionName: string, pieces: { Piece })
	for _, piece in pieces do
		table.insert(sections[sectionName], piece)
	end
end

local function base(): { [string]: { Piece } }
	return {
		Top = { topShell() },
		LeftSide = sideTiles(false),
		RightSide = sideTiles(true),
		Back = backTiles(),
	}
end

-- A strand: wedge with its thick root at the back (+Z) and thin tip forward, tipped down by `droop`.
local function strand(x: number, y: number, z: number, w: number, len: number, droop: number, yaw: number, shade: number?): Piece
	return { Kind = "Wedge", Pos = V(x, y, z), Size = V(w, 0.1, len), Rot = V(-droop, yaw, 0), Shade = shade }
end

-- Small textured clump lying on the crown.
local function clump(x: number, y: number, z: number, size: number, yaw: number, shade: number?): Piece
	return { Kind = "Block", Pos = V(x, y, z), Size = V(size, size * 0.42, size * 1.1), Rot = V(8, yaw, (yaw % 3) * 4 - 4), Shade = shade }
end

----------------------------------------------------------------------
-- Styles (tops inspired by textured "low taper" hair: messy crown, fringe over the forehead)
----------------------------------------------------------------------

local function texturedFringe(): Style
	local s = base()
	local pieces: { Piece } = {}
	-- Messy fringe: uneven strands flopping forward over the forehead.
	local fringe = { { -0.34, 0.3, 30, 14 }, { -0.2, 0.36, 38, 6 }, { -0.07, 0.4, 44, -2 }, { 0.06, 0.38, 40, 4 }, { 0.19, 0.42, 46, -6 }, { 0.32, 0.34, 34, -14 } }
	for i, f in fringe do
		table.insert(pieces, strand(f[1], 0.6, -0.36, 0.16, f[2], f[3], f[4], if i % 2 == 0 then 0.07 else 0.02))
	end
	-- Textured crown: overlapping clumps at slightly different heights and angles.
	local crown = {
		{ -0.24, 0.64, -0.18, 0.3, 12 }, { 0.02, 0.67, -0.2, 0.32, -8 }, { 0.26, 0.64, -0.16, 0.3, 20 },
		{ -0.3, 0.63, 0.06, 0.28, -14 }, { -0.06, 0.68, 0.04, 0.32, 6 }, { 0.2, 0.66, 0.06, 0.3, -20 },
		{ -0.18, 0.64, 0.28, 0.3, 10 }, { 0.12, 0.64, 0.28, 0.3, -6 },
	}
	for i, c in crown do
		table.insert(pieces, clump(c[1], c[2], c[3], c[4], c[5], if i % 3 == 0 then 0.09 elseif i % 3 == 1 then 0.03 else -0.02))
	end
	add(s, "Top", pieces)
	return { Name = "TexturedFringe", Weight = 4, Sections = s }
end

local function curlyTop(): Style
	local s = base()
	local curls: { Piece } = {}
	-- Small tight curls: a fringe row low on the forehead and a packed crown.
	for i = 0, 6 do
		local x = -0.36 + i * 0.12
		table.insert(curls, { Kind = "Ball", Pos = V(x, 0.5 + (i % 2) * 0.03, -0.44), Size = V(0.15, 0.15, 0.15), Shade = if i % 2 == 0 then 0.06 else -0.02 })
	end
	local n = 0
	for row = 0, 3 do
		for col = 0, 4 do
			n += 1
			local x = -0.32 + col * 0.16 + (row % 2) * 0.06
			local z = -0.3 + row * 0.2
			local r = 0.18 + (n % 3) * 0.02
			table.insert(curls, { Kind = "Ball", Pos = V(x, 0.62 + (n % 2) * 0.03, z), Size = V(r, r * 0.9, r), Shade = if n % 3 == 0 then 0.08 elseif n % 3 == 1 then 0.0 else -0.04 })
		end
	end
	add(s, "Top", curls)
	return { Name = "Curly", Weight = 3, Sections = s }
end

local function crop(): Style
	-- French crop: short choppy top, straight blunt fringe.
	local s = base()
	local pieces: { Piece } = {}
	for i = 0, 6 do
		local x = -0.36 + i * 0.12
		table.insert(pieces, strand(x, 0.58, -0.4, 0.13, 0.2, 52 + (i % 2) * 6, 0, if i % 2 == 0 then 0.06 else 0.0))
	end
	for i, p in { V(-0.2, 0.62, -0.14), V(0.06, 0.64, -0.12), V(0.28, 0.61, -0.06), V(-0.12, 0.63, 0.14), V(0.16, 0.62, 0.18) } do
		table.insert(pieces, clump(p.X, p.Y, p.Z, 0.26, i * 9 - 18, if i % 2 == 0 then 0.07 else 0.02))
	end
	add(s, "Top", pieces)
	return { Name = "Crop", Weight = 2, Sections = s }
end

local function quiff(): Style
	-- Front swept up and back.
	local s = base()
	local pieces: { Piece } = {}
	for i, x in { -0.24, -0.08, 0.08, 0.24 } do
		table.insert(pieces, { Kind = "Wedge", Pos = V(x, 0.7, -0.28), Size = V(0.16, 0.22, 0.34), Rot = V(-18, 180, (i - 2.5) * 6), Shade = if i % 2 == 0 then 0.08 else 0.03 })
	end
	for i, p in { V(-0.18, 0.65, 0.02), V(0.14, 0.66, 0.04), V(-0.06, 0.63, 0.26), V(0.2, 0.62, 0.26) } do
		table.insert(pieces, clump(p.X, p.Y, p.Z, 0.3, i * 7 - 14, if i % 2 == 0 then 0.05 else 0.0))
	end
	add(s, "Top", pieces)
	return { Name = "Quiff", Weight = 2, Sections = s }
end

local function spiky(): Style
	local s = base()
	local spikes: { Piece } = {}
	local layout = {
		{ -0.3, -0.28, 0.24 }, { -0.1, -0.32, 0.28 }, { 0.1, -0.32, 0.28 }, { 0.3, -0.28, 0.24 },
		{ -0.22, -0.04, 0.26 }, { 0.0, -0.06, 0.3 }, { 0.22, -0.04, 0.26 },
		{ -0.12, 0.2, 0.22 }, { 0.12, 0.2, 0.22 },
	}
	for i, l in layout do
		table.insert(spikes, {
			Kind = "Wedge",
			Pos = V(l[1], 0.6 + l[3] / 2, l[2]),
			Size = V(0.11, l[3], 0.22),
			Rot = V(16 + i * 2, l[1] * 40, 0),
			Shade = if i % 2 == 0 then 0.09 else 0.0,
		})
	end
	add(s, "Top", spikes)
	return { Name = "Spiky", Weight = 1, Sections = s }
end

local function long(): Style
	local s = base()
	add(s, "Top", {
		strand(-0.22, 0.6, -0.34, 0.26, 0.44, 30, 16, 0.05),
		strand(0.0, 0.62, -0.36, 0.2, 0.36, 34, 0, 0.08),
		strand(0.22, 0.6, -0.34, 0.26, 0.44, 30, -16, 0.03),
		clump(-0.14, 0.65, 0.06, 0.4, 6, 0.06),
		clump(0.16, 0.64, 0.12, 0.38, -8, 0.02),
	})
	-- Hair falling past the ears and down the back of the neck.
	add(s, "LeftSide", { { Kind = "Block", Pos = V(-0.56, -0.26, 0.16), Size = V(0.06, 0.6, 0.54), Rot = V(0, 0, -4), Shade = -0.02, MinLength = 0.5 } })
	add(s, "RightSide", { { Kind = "Block", Pos = V(0.56, -0.26, 0.16), Size = V(0.06, 0.6, 0.54), Rot = V(0, 0, 4), Shade = -0.02, MinLength = 0.5 } })
	add(s, "Back", { { Kind = "Block", Pos = V(0, -0.52, 0.57), Size = V(0.92, 0.66, 0.07), Rot = V(-5, 0, 0), Shade = 0.02, MinLength = 0.5 } })
	return { Name = "Long", Weight = 1, Sections = s }
end

HairStyles.Styles = { texturedFringe(), curlyTop(), crop(), quiff(), spiky(), long() }

----------------------------------------------------------------------
-- Beard: pixel tiles round the jaw and chin, plus a pixel moustache
----------------------------------------------------------------------

local function beard(): { Piece }
	-- From the left cheek, round the chin, to the right cheek.
	local cheek = A + CORNER + 0.32
	local tiles = wrap(PERIMETER - cheek, PERIMETER + cheek, function()
		return -0.49
	end, function(normal: Vector3)
		-- Higher on the cheeks, below the mouth at the front.
		return -0.34 + 0.16 * math.abs(normal.X)
	end, 0.08, 0.11, 0.09)
	for i = 0, 3 do
		table.insert(tiles, {
			Kind = "Tile",
			Pos = V(-0.15 + i * 0.1, -0.14, -0.5),
			Face = V(0, 0, -1),
			Tangent = V(1, 0, 0),
			Size = V(0.1, 0.06, 0),
			MaxThick = 0.05,
			Shade = jitter(i, 9),
		})
	end
	return tiles
end

HairStyles.Beard = beard()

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

return HairStyles
