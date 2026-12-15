--!strict
-- Generates one player's barbershop: shell, facade, roof, interior finish and furniture.
--
-- Gameplay contract (other services depend on these; keep them when restyling):
--   * BarberStation-tagged Models with StationId + SeatPoint / BarberSpot / CustomerApproach markers
--   * WaitingSeat-tagged Seats with WaitingIndex
--   Both are furniture (build mode): one Model per placement under the shop's "Furniture" folder, built from the
--   owner's saved layout (FurnitureConfig grid) by ShopBuilder.BuildItem. The shop model keeps its origin in the
--   "ShopOrigin" attribute so items can be rebuilt later.
--   * a "ShopControl" child (tutorial highlight) holding the owner-only prompt
--   * the walkable route: sidewalk -> door (x = 0) -> desk -> chairs / waiting seats
-- Coordinates are shop-local: origin on the plot surface at the shop centre, +Z = street side.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FurnitureConfig = require(Shared.Config.FurnitureConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local FurnitureMath = require(Shared.Utilities.FurnitureMath)
local ShopStyleConfig = require(Shared.Config.ShopStyleConfig)
local Kit = require(script.Parent.BuildKit)
local Props = require(script.Parent.ShopProps)

local P = ShopStyleConfig.Palette
local F = ShopStyleConfig.Fonts
local SOLID = Kit.SOLID
local M = Enum.Material

-- World-space navigation anchors for NPCs (see ShopConfig.Markers).
export type ShopMarkers = {
	EntranceOutside: CFrame,
	EntranceInside: CFrame,
	ReceptionSpot: CFrame,
	SidewalkPoints: { CFrame },
}

export type BuildResult = {
	Model: Model,
	OpenSign: BasePart,
	OpenLabel: TextLabel,
	Prompt: ProximityPrompt,
	Markers: ShopMarkers,
}

export type PlotRef = { Base: BasePart, Model: Model }

local ShopBuilder = {}

-- Turn an origin so its front (-Z) faces a direction in shop space.
local FACE_STREET = CFrame.Angles(0, math.pi, 0) -- toward +Z
local FACE_ROOM_FROM_BACK = CFrame.Angles(0, math.pi, 0) -- back wall, facing +Z
local FACE_ROOM_FROM_LEFT = CFrame.Angles(0, -math.pi / 2, 0) -- left wall, facing +X
local FACE_ROOM_FROM_RIGHT = CFrame.Angles(0, math.pi / 2, 0) -- right wall, facing -X

----------------------------------------------------------------------
-- Shell
----------------------------------------------------------------------

type Ctx = {
	at: (x: number, y: number, z: number) -> CFrame,
	model: Model,
	W: number,
	H: number,
	D: number,
	T: number,
	floorTop: number,
	top: number, -- top of the walls
}

local function buildFloor(ctx: Ctx): BasePart
	local at, W, D = ctx.at, ctx.W, ctx.D
	local floor = Kit.Part(ctx.model, "Floor", Vector3.new(W, ctx.floorTop, D), at(0, ctx.floorTop / 2, 0), P.FloorLight, M.Marble, SOLID)
	local tiles = Kit.Model(ctx.model, "FloorTiles")
	local size = ShopStyleConfig.Floor.TileSize
	local nx = math.floor((W - 2 * ctx.T) / size)
	local nz = math.floor((D - 2 * ctx.T) / size)
	local x0 = -nx * size / 2 + size / 2
	local z0 = -nz * size / 2 + size / 2
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			if (i + j) % 2 == 0 then
				Kit.Part(tiles, "Tile", Vector3.new(size - 0.02, 0.02, size - 0.02), at(x0 + i * size, ctx.floorTop + 0.01, z0 + j * size), P.FloorDark, M.Marble, { shadow = false })
			end
		end
	end
	return floor
end

local function buildWalls(ctx: Ctx)
	local at, W, H, D, T, top = ctx.at, ctx.W, ctx.H, ctx.D, ctx.T, ctx.top
	local walls = Kit.Model(ctx.model, "Walls")
	local wallY = ctx.floorTop + H / 2

	-- Structural walls (plaster inside).
	Kit.Part(walls, "BackWall", Vector3.new(W, H, T), at(0, wallY, -D / 2 + T / 2), P.Plaster, M.Plaster, SOLID)
	Kit.Part(walls, "LeftWall", Vector3.new(T, H, D), at(-W / 2 + T / 2, wallY, 0), P.Plaster, M.Plaster, SOLID)
	Kit.Part(walls, "RightWall", Vector3.new(T, H, D), at(W / 2 - T / 2, wallY, 0), P.Plaster, M.Plaster, SOLID)

	-- Brick skins outside, rising a little past the roof as a parapet.
	local skinH = top + 1.2
	Kit.Part(walls, "LeftSkin", Vector3.new(0.3, skinH, D + 0.6), at(-W / 2 - 0.15, skinH / 2, 0), P.Brick, M.Brick, SOLID)
	Kit.Part(walls, "RightSkin", Vector3.new(0.3, skinH, D + 0.6), at(W / 2 + 0.15, skinH / 2, 0), P.Brick, M.Brick, SOLID)
	Kit.Part(walls, "BackSkin", Vector3.new(W + 0.6, skinH, 0.3), at(0, skinH / 2, -D / 2 - 0.15), P.Brick, M.Brick, SOLID)
	Kit.Part(walls, "LeftCoping", Vector3.new(0.7, 0.2, D + 0.8), at(-W / 2 - 0.15, skinH + 0.1, 0), P.Stone, M.Concrete)
	Kit.Part(walls, "RightCoping", Vector3.new(0.7, 0.2, D + 0.8), at(W / 2 + 0.15, skinH + 0.1, 0), P.Stone, M.Concrete)
	Kit.Part(walls, "BackCoping", Vector3.new(W + 1, 0.2, 0.7), at(0, skinH + 0.1, -D / 2 - 0.15), P.Stone, M.Concrete)

	-- Plinth band around the base of the side and back walls.
	Kit.Part(walls, "LeftPlinth", Vector3.new(0.5, 0.8, D + 0.8), at(-W / 2 - 0.25, 0.4, 0), P.Stone, M.Concrete)
	Kit.Part(walls, "RightPlinth", Vector3.new(0.5, 0.8, D + 0.8), at(W / 2 + 0.25, 0.4, 0), P.Stone, M.Concrete)
	Kit.Part(walls, "BackPlinth", Vector3.new(W + 1, 0.8, 0.5), at(0, 0.4, -D / 2 - 0.25), P.Stone, M.Concrete)

	-- Downspouts and gutter at the back.
	Kit.Part(walls, "Gutter", Vector3.new(W + 0.6, 0.35, 0.5), at(0, top + 1.0, -D / 2 - 0.55), P.Metal, M.Metal)
	for _, x in { -W / 2 + 0.8, W / 2 - 0.8 } do
		Kit.Part(walls, "Downspout", Vector3.new(0.45, top + 1, 0.45), at(x, (top + 1) / 2, -D / 2 - 0.55), P.Metal, M.Metal)
	end
end

local function buildRoof(ctx: Ctx)
	local at, W, D, top = ctx.at, ctx.W, ctx.D, ctx.top
	local roof = Kit.Model(ctx.model, "Roof")
	CollectionService:AddTag(roof, "ShopRoof")
	Kit.Part(roof, "Ceiling", Vector3.new(W - 2 * ctx.T, 0.2, D - 2 * ctx.T), at(0, top - 0.2, 0), P.Ceiling, M.Plaster, SOLID)
	Kit.Part(roof, "Membrane", Vector3.new(W + 0.6, 0.6, D + 0.6), at(0, top + 0.3, 0), P.Roof, M.Concrete, SOLID)
	local deck = top + 0.6
	Props.ACUnit(roof, at(-8, deck, -6))
	Props.ACUnit(roof, at(7, deck, -8) * CFrame.Angles(0, math.rad(90), 0))
	Kit.Part(roof, "Hatch", Vector3.new(3, 0.6, 3), at(2, deck + 0.3, 6), P.Metal, M.DiamondPlate, SOLID)
	for _, pos in { Vector3.new(12, 0, 4), Vector3.new(-14, 0, 8) } do
		Kit.Cyl(roof, "Vent", 1.4, 0.5, at(pos.X, deck + 0.7, pos.Z), P.Chrome, M.Metal)
		Kit.Cyl(roof, "VentCap", 0.25, 0.8, at(pos.X, deck + 1.5, pos.Z), P.Metal, M.Metal)
	end
end

----------------------------------------------------------------------
-- Facade
----------------------------------------------------------------------

local function buildWindow(ctx: Ctx, facade: Model, cx: number, width: number, sill: number, head: number, lettering: string)
	local at = ctx.at
	local zFront = ctx.D / 2
	local height = head - sill
	local cy = sill + height / 2
	local glass = Kit.Part(facade, "WindowGlass", Vector3.new(width, height, 0.15), at(cx, cy, zFront - 0.45), P.Glass, M.Glass, {
		collide = true,
		transparency = 0.6,
		shadow = false,
	})
	Kit.Frame(facade, "WindowFrame", width - 0.6, height - 0.6, 0.3, 0.5, at(cx, cy, zFront - 0.4), P.Metal, M.Metal)
	Kit.Part(facade, "Mullion", Vector3.new(0.22, height, 0.35), at(cx, cy, zFront - 0.4), P.Metal, M.Metal)
	local transomY = head - 1.5
	Kit.Part(facade, "Transom", Vector3.new(width, 0.22, 0.35), at(cx, transomY, zFront - 0.4), P.Metal, M.Metal)
	Kit.Part(facade, "Sill", Vector3.new(width + 0.6, 0.25, 1.2), at(cx, sill + 0.12, zFront + 0.2), P.Stone, M.Concrete)
	Kit.Part(facade, "InnerSill", Vector3.new(width, 0.15, 0.6), at(cx, sill + 0.07, zFront - 1.25), P.Wood, M.Wood)

	-- Gold leaf lettering, below the transom, readable from the street (+Z face).
	local fromTop = (head - transomY) / height
	local _, gui = Kit.Text(glass, Enum.NormalId.Back, lettering, {
		Font = F.Serif,
		Color = P.Gold,
		Stroke = Color3.fromRGB(60, 40, 10),
		StrokeTransparency = 0.6,
		Position = UDim2.fromScale(0.08, fromTop + 0.05),
		Size = UDim2.fromScale(0.84, 0.11),
	})
	Kit.Text(glass, Enum.NormalId.Back, "— EST. 2026 —", {
		Gui = gui,
		Font = F.Script,
		Color = P.Gold,
		Position = UDim2.fromScale(0.3, fromTop + 0.17),
		Size = UDim2.fromScale(0.4, 0.06),
	})
end

local function buildDoor(ctx: Ctx, facade: Model, doorW: number, doorH: number)
	local at = ctx.at
	local zFront = ctx.D / 2
	local f = ctx.floorTop
	local half = doorW / 2
	for _, side in { -1, 1 } do
		Kit.Part(facade, "Jamb", Vector3.new(0.4, doorH, 1.2), at(side * (half - 0.2), f + doorH / 2, zFront - 0.5), P.Metal, M.Metal, SOLID)
	end
	Kit.Part(facade, "DoorHead", Vector3.new(doorW, 0.4, 1.2), at(0, f + doorH - 0.2, zFront - 0.5), P.Metal, M.Metal)
	local inner = doorW - 0.8
	Kit.Part(facade, "TransomGlass", Vector3.new(inner, 1.4, 0.1), at(0, f + doorH - 1.1, zFront - 0.5), P.Glass, M.Glass, { transparency = 0.55 })
	Kit.Part(facade, "TransomBar", Vector3.new(inner, 0.25, 0.4), at(0, f + doorH - 1.9, zFront - 0.5), P.Metal, M.Metal)
	Kit.Part(facade, "Threshold", Vector3.new(inner, 0.06, 1.2), at(0, f + 0.03, zFront - 0.5), P.Chrome, M.DiamondPlate)

	-- Two glass leaves, swung open into the shop (decor only: they never block the doorway).
	local leafW, leafH = inner / 2 - 0.1, doorH - 2.2
	for _, side in { -1, 1 } do
		local hingeX = side * (inner / 2 - 0.08)
		local leaf = at(hingeX, f + leafH / 2 + 0.1, zFront - 1.1 - leafW / 2)
		Kit.Part(facade, "DoorGlass", Vector3.new(0.1, leafH - 0.4, leafW - 0.4), leaf, P.Glass, M.Glass, { transparency = 0.55 })
		Kit.Part(facade, "DoorRail", Vector3.new(0.18, 0.3, leafW), leaf * CFrame.new(0, leafH / 2 - 0.15, 0), P.Metal, M.Metal)
		Kit.Part(facade, "DoorRail", Vector3.new(0.18, 0.45, leafW), leaf * CFrame.new(0, -leafH / 2 + 0.22, 0), P.Metal, M.Metal)
		Kit.Part(facade, "DoorStile", Vector3.new(0.18, leafH, 0.22), leaf * CFrame.new(0, 0, leafW / 2 - 0.11), P.Metal, M.Metal)
		Kit.Part(facade, "DoorStile", Vector3.new(0.18, leafH, 0.22), leaf * CFrame.new(0, 0, -leafW / 2 + 0.11), P.Metal, M.Metal)
		Kit.Part(facade, "PushBar", Vector3.new(0.1, 0.1, leafW - 0.8), leaf * CFrame.new(-side * 0.18, -0.4, 0), P.Chrome, M.Metal)
	end

	-- Entrance canopy with a downlight.
	local canopy = Kit.Part(facade, "Canopy", Vector3.new(doorW + 0.8, 0.3, 2.6), at(0, f + doorH + 0.55, zFront + 1.3), P.Metal, M.Metal)
	Kit.Part(facade, "CanopyFascia", Vector3.new(doorW + 0.8, 0.4, 0.1), at(0, f + doorH + 0.55, zFront + 2.62), P.Gold, M.Metal)
	Kit.Light(canopy, "SurfaceLight", { Face = Enum.NormalId.Bottom, Range = 10, Brightness = 1.2, Angle = 100, Color = P.WarmLight })

	-- Mats.
	local outsideMat = Kit.Part(facade, "Doormat", Vector3.new(doorW - 2, 0.05, 2.6), at(0, 0.03, zFront + 1.6), P.LeatherDark, M.Fabric)
	Kit.Text(outsideMat, Enum.NormalId.Top, "WELCOME", { Font = F.Sign, Color = P.Gold })
end

local function buildSignBoard(ctx: Ctx, facade: Model, ownerName: string, y: number)
	local at = ctx.at
	local zFront = ctx.D / 2
	local board = Kit.Part(facade, "ShopSign", Vector3.new(11, 2.6, 0.4), at(0, y, zFront + 0.2), P.SignBoard, M.Metal)
	Kit.Frame(facade, "SignBorder", 11, 2.6, 0.18, 0.5, at(0, y, zFront + 0.25), P.Gold, M.Metal)
	local _, gui = Kit.Text(board, Enum.NormalId.Back, ownerName .. "'s", {
		Font = F.Script,
		Color = P.Gold,
		Position = UDim2.fromScale(0.1, 0.04),
		Size = UDim2.fromScale(0.8, 0.32),
	})
	Kit.Text(board, Enum.NormalId.Back, "BARBERSHOP", {
		Gui = gui,
		Font = F.Sign,
		Color = P.Stone,
		Position = UDim2.fromScale(0.05, 0.34),
		Size = UDim2.fromScale(0.9, 0.46),
	})
	Kit.Text(board, Enum.NormalId.Back, "CUTS  ·  SHAVES  ·  STYLE", {
		Gui = gui,
		Font = F.Body,
		Color = P.Gold,
		Position = UDim2.fromScale(0.2, 0.8),
		Size = UDim2.fromScale(0.6, 0.15),
	})
	-- Gooseneck lamps washing the sign.
	for i, x in { -4, 0, 4 } do
		Kit.Part(facade, "LampArm", Vector3.new(0.12, 0.12, 1.3), at(x, y + 1.55, zFront + 0.8), P.Metal, M.Metal)
		local shade = Kit.Cyl(facade, "LampShade", 0.4, 0.55, at(x, y + 1.45, zFront + 1.45), P.Metal, M.Metal)
		Kit.Ball(facade, "LampBulb", 0.3, at(x, y + 1.2, zFront + 1.45), P.WarmLight, M.Neon)
		if i == 2 then
			Kit.Light(shade, "SpotLight", { Face = Enum.NormalId.Left, Range = 7, Brightness = 2, Angle = 120, Color = P.WarmLight })
		end
	end
end

local function buildBladeSign(ctx: Ctx, facade: Model, x: number)
	local at = ctx.at
	local zFront = ctx.D / 2
	local center = at(x, 11.6, zFront + 1.9)
	local board = Kit.Part(facade, "BladeSign", Vector3.new(0.35, 5, 2.4), center, P.SignBoard, M.Metal)
	Kit.Frame(facade, "BladeBorder", 2.4, 5, 0.15, 0.45, center * CFrame.Angles(0, math.pi / 2, 0), P.Gold, M.Metal)
	Kit.Part(facade, "BladeBracket", Vector3.new(0.2, 0.2, 3.0), at(x, 14.35, zFront + 1.6), P.Metal, M.Metal)
	for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
		Kit.Text(board, face, "B\nA\nR\nB\nE\nR", {
			Font = F.Sign,
			Color = P.Neon,
			Glow = true,
			Position = UDim2.fromScale(0.15, 0.04),
			Size = UDim2.fromScale(0.7, 0.92),
			LineHeight = 0.85,
		})
	end
end

local function buildFacade(ctx: Ctx, ownerName: string): (BasePart, TextLabel)
	local at, W, D, top = ctx.at, ctx.W, ctx.D, ctx.top
	local cfg = ShopConfig.Shop
	local doorW, doorH = cfg.DoorWidth, cfg.DoorHeight
	local f = ctx.floorTop
	local zWall = D / 2 - ctx.T / 2
	local zFront = D / 2
	local facade = Kit.Model(ctx.model, "Facade")

	local half = W / 2
	local doorHalf = doorW / 2
	local sill, head = f + 2.5, f + doorH -- windows share the door's head height
	local winOuter = half - 3 -- 3-stud corner piers
	local winInner = doorHalf + 2 -- 2-stud piers beside the door

	-- Piers (full height up to the window head), knee walls, header band.
	for _, side in { -1, 1 } do
		local cornerX = side * (half - 1.5)
		local doorPierX = side * (doorHalf + 1)
		Kit.Part(facade, "CornerPier", Vector3.new(3, head, ctx.T), at(cornerX, head / 2, zWall), P.Brick, M.Brick, SOLID)
		Kit.Part(facade, "DoorPier", Vector3.new(2, head, ctx.T), at(doorPierX, head / 2, zWall), P.Brick, M.Brick, SOLID)
		local winW = winOuter - winInner
		local winX = side * (winInner + winW / 2)
		Kit.Part(facade, "KneeWall", Vector3.new(winW, sill, ctx.T), at(winX, sill / 2, zWall), P.Brick, M.Brick, SOLID)
		buildWindow(ctx, facade, winX, winW, sill, head, if side < 0 then "HAIRCUTS  &  SHAVES" else "BEARDS  ·  STYLING")

		-- Pilasters and plinth.
		Kit.Part(facade, "Pilaster", Vector3.new(1.4, top, 0.4), at(side * (half - 0.4), top / 2, zFront + 0.2), P.BrickDark, M.Brick, SOLID)
		Kit.Part(facade, "DoorPilaster", Vector3.new(2.0, head, 0.3), at(doorPierX, head / 2, zFront + 0.15), P.BrickDark, M.Brick, SOLID)
		Kit.Part(facade, "Plinth", Vector3.new(half - doorHalf + 0.3, 0.8, 0.4), at(side * (doorHalf + (half - doorHalf) / 2 + 0.15), 0.4, zFront + 0.2), P.Stone, M.Concrete)

		-- Awning, barber pole, lantern, planter.
		Props.Awning(facade, at(winX, head + 0.8, zFront) * FACE_STREET, winW + 0.6)
		Props.BarberPole(facade, at(doorPierX, f + 6.4, zFront + 0.3) * FACE_STREET)
		Props.Sconce(facade, at(side * (half - 2.2), f + 8, zFront) * FACE_STREET)
		Props.Planter(facade, at(side * (winInner + 2.2), 0, zFront + 1.4))
	end

	local headerH = top - head
	Kit.Part(facade, "Header", Vector3.new(W, headerH, ctx.T), at(0, head + headerH / 2, zWall), P.Brick, M.Brick, SOLID)

	-- Parapet, pediment and cornices.
	local parapetH = 3
	Kit.Part(facade, "Parapet", Vector3.new(W + 0.6, parapetH, ctx.T), at(0, top + parapetH / 2, zWall), P.Brick, M.Brick, SOLID)
	Kit.Part(facade, "Pediment", Vector3.new(14, 1.4, ctx.T), at(0, top + parapetH + 0.7, zWall), P.Brick, M.Brick)
	Kit.Part(facade, "PedimentCap", Vector3.new(14.6, 0.3, ctx.T + 0.5), at(0, top + parapetH + 1.55, zWall + 0.1), P.Stone, M.Concrete)
	Kit.Part(facade, "BeltCourse", Vector3.new(W + 1.2, 0.5, 0.8), at(0, top + 0.1, zFront + 0.3), P.Stone, M.Concrete)
	Kit.Part(facade, "Cornice", Vector3.new(W + 1.2, 0.35, ctx.T + 0.6), at(0, top + parapetH + 0.15, zWall + 0.2), P.Stone, M.Concrete)
	for _, x in { -6, 6 } do
		Kit.Ball(facade, "Finial", 0.7, at(x, top + parapetH + 2.05, zWall), P.Stone, M.Concrete)
	end
	local plaque = Kit.Part(facade, "Datestone", Vector3.new(5, 0.9, 0.1), at(0, top + parapetH + 0.7, zFront + 0.05), P.Stone, M.Concrete)
	Kit.Text(plaque, Enum.NormalId.Back, "EST. 2026", { Font = F.Serif, Color = P.BrickDark })

	buildDoor(ctx, facade, doorW, doorH)
	buildSignBoard(ctx, facade, ownerName, head + 2.15)
	buildBladeSign(ctx, facade, half - 1.2)

	-- Street furniture.
	Props.Bench(facade, at(-(winInner + 5.8), 0, zFront + 1.4) * FACE_STREET)
	Props.AFrame(facade, at(winInner + 5.8, 0, zFront + 3.8) * CFrame.Angles(0, math.rad(160), 0), "WALK-INS\nWELCOME\n\nFresh fades\nHot towel shaves")

	-- OPEN / CLOSED sign on the outside of the right window, below the gold lettering.
	-- (SurfaceGui text behind transparent glass does not render, so it must sit in front of it.)
	local openSign = Kit.Part(facade, "OpenSign", Vector3.new(4, 1.6, 0.15), at(winInner + (winOuter - winInner) / 2, f + 5.0, zFront + 0.12), P.AwningA, M.Neon)
	Kit.Frame(facade, "OpenSignFrame", 4, 1.6, 0.12, 0.2, openSign.CFrame, P.Metal, M.Metal)
	local openLabel = Kit.Text(openSign, Enum.NormalId.Back, "CLOSED", { Font = F.Sign, Color = Color3.new(1, 1, 1), Glow = true })
	return openSign, openLabel
end

----------------------------------------------------------------------
-- Back of the building
----------------------------------------------------------------------

local function buildBack(ctx: Ctx)
	local at, D = ctx.at, ctx.D
	local back = Kit.Model(ctx.model, "BackLot")
	-- Exterior faces -Z (identity orientation already faces away from the street).
	Props.InteriorDoor(back, at(8.5, 0, -D / 2 - 0.55), "DELIVERIES") -- in front of the plinth band
	Props.Sconce(back, at(8.5, 9.4, -D / 2 - 0.3))
	Props.Dumpster(back, at(-8, 0, -D / 2 - 4.5))
	Props.ACUnit(back, at(14, 0, -D / 2 - 3))
end

----------------------------------------------------------------------
-- Interior
----------------------------------------------------------------------

local function buildInteriorFinish(ctx: Ctx)
	local at, W, D, T = ctx.at, ctx.W, ctx.D, ctx.T
	local finish = Kit.Model(ctx.model, "InteriorFinish")
	local innerW, innerD = W - 2 * T, D - 2 * T
	local backZ, leftX, rightX = -D / 2 + T, -W / 2 + T, W / 2 - T
	local panelH = 4
	local railY = ctx.floorTop + panelH + 0.05
	local ceiling = ctx.top - 0.3

	-- Wood wainscoting + chair rail on the back and side walls.
	Kit.Part(finish, "WainscotBack", Vector3.new(innerW, panelH, 0.2), at(0, ctx.floorTop + panelH / 2, backZ + 0.1), P.Wood, M.WoodPlanks)
	Kit.Part(finish, "WainscotLeft", Vector3.new(0.2, panelH, innerD), at(leftX + 0.1, ctx.floorTop + panelH / 2, 0), P.Wood, M.WoodPlanks)
	Kit.Part(finish, "WainscotRight", Vector3.new(0.2, panelH, innerD), at(rightX - 0.1, ctx.floorTop + panelH / 2, 0), P.Wood, M.WoodPlanks)
	Kit.Part(finish, "RailBack", Vector3.new(innerW, 0.25, 0.35), at(0, railY, backZ + 0.17), P.WoodDark, M.Wood)
	Kit.Part(finish, "RailLeft", Vector3.new(0.35, 0.25, innerD), at(leftX + 0.17, railY, 0), P.WoodDark, M.Wood)
	Kit.Part(finish, "RailRight", Vector3.new(0.35, 0.25, innerD), at(rightX - 0.17, railY, 0), P.WoodDark, M.Wood)

	-- Navy accent on the upper back wall.
	local accentH = ceiling - railY
	Kit.Part(finish, "AccentWall", Vector3.new(innerW, accentH, 0.1), at(0, railY + accentH / 2, backZ + 0.05), P.Accent, M.Plaster)

	-- Crown moulding.
	Kit.Part(finish, "CrownBack", Vector3.new(innerW, 0.4, 0.4), at(0, ceiling - 0.2, backZ + 0.2), P.Stone, M.Wood)
	Kit.Part(finish, "CrownFront", Vector3.new(innerW, 0.4, 0.4), at(0, ceiling - 0.2, D / 2 - T - 0.2), P.Stone, M.Wood)
	Kit.Part(finish, "CrownLeft", Vector3.new(0.4, 0.4, innerD), at(leftX + 0.2, ceiling - 0.2, 0), P.Stone, M.Wood)
	Kit.Part(finish, "CrownRight", Vector3.new(0.4, 0.4, innerD), at(rightX - 0.2, ceiling - 0.2, 0), P.Stone, M.Wood)
end

----------------------------------------------------------------------
-- Furniture (build mode). Each builder gets `o`: the footprint centre on the floor, turned by the placement.
----------------------------------------------------------------------

-- Barber station. The chair sits at o facing the mirror (-Z); the barber stands and the customer walks up on +Z.
local function buildStation(item: Model, o: CFrame, stationId: string)
	item:SetAttribute("StationId", stationId)
	item:SetAttribute("ChairId", ShopConfig.StartingEquipment[1])
	item:SetAttribute("MirrorId", ShopConfig.StartingEquipment[2])
	item:SetAttribute("WorkstationId", ShopConfig.StartingEquipment[3])
	item:SetAttribute("ToolId", ShopConfig.StartingEquipment[4])

	Props.Vanity(item, o * CFrame.new(0, 0, -5.8) * FACE_ROOM_FROM_BACK)
	local seat = Props.BarberChair(item, o)
	Props.ToolCart(item, o * CFrame.new(-3.4, 0, -0.6))
	Props.Pendant(item, o * CFrame.new(0, ShopConfig.Shop.Size.Y - 0.3, -0.6), 2.6)

	-- Gameplay anchors (customer seating, barber standing spot, approach point).
	local function marker(name: string, cf: CFrame)
		Kit.Part(item, name, Vector3.new(1, 0.2, 1), cf, Color3.new(1, 1, 1), nil, { transparency = 1 })
	end
	marker("SeatPoint", seat.CFrame * CFrame.new(0, 0.6, 0))
	marker("BarberSpot", o * CFrame.new(0, 0.1, 3.8))
	marker("CustomerApproach", o * CFrame.new(0, 0.1, 5.5))

	CollectionService:AddTag(item, "BarberStation")
	item.PrimaryPart = seat
end

-- Waiting armchair around a gameplay Seat; the sitter faces -Z.
local function buildWaitingChair(item: Model, o: CFrame, waitingIndex: number)
	local seat = Kit.Part(item, "WaitingSeat", Vector3.new(2, 1, 2), o * CFrame.new(0, 1.2, 0), P.Leather, M.Leather, {
		collide = true,
		class = "Seat",
	})
	-- Reserved for customers (QueueService); players must not get stuck in them.
	seat.Disabled = true
	seat:SetAttribute("WaitingIndex", waitingIndex)
	CollectionService:AddTag(seat, "WaitingSeat")
	Props.WaitingChair(item, seat)
	item.PrimaryPart = seat
end

-- Welcome desk. The desk stands toward +Z with its stool behind; customers check in on the -Z side, at the
-- "ReceptionSpot" marker (it faces the desk), which is inside the footprint so nothing can block it.
local function buildReceptionDesk(item: Model, o: CFrame)
	Props.ReceptionDesk(item, o * CFrame.new(0, 0, 1))
	Kit.Part(item, "ReceptionSpot", Vector3.new(1, 0.2, 1), o * CFrame.new(-2, 0, -2.5) * CFrame.Angles(0, math.pi, 0), Color3.new(1, 1, 1), nil, { transparency = 1 })
end

-- Grooming products shelf: its back on the footprint's +Z edge (against a wall by default), facing -Z.
local function buildProductShelf(item: Model, o: CFrame)
	Props.RetailShelf(item, o * CFrame.new(0, 0, 1), 6)
end

-- Builds one placed item into the shop's Furniture folder. `order` sorts waiting chairs (queue order).
function ShopBuilder.BuildItem(shopModel: Model, placement: FurnitureConfig.Placement, order: number): Model?
	local shopCF = shopModel:GetAttribute("ShopOrigin")
	local folder = shopModel:FindFirstChild("Furniture")
	if typeof(shopCF) ~= "CFrame" or not folder then
		return nil
	end
	local x, z, yaw = FurnitureMath.Center(placement)
	local o = shopCF * CFrame.new(x, ShopConfig.Shop.FloorThickness, z) * CFrame.Angles(0, yaw, 0)
	local item = Instance.new("Model")
	item.Name = "Furniture_" .. placement.Id
	item:SetAttribute("FurnitureId", placement.Id)
	item:SetAttribute("Item", placement.Item)
	item:SetAttribute("OwnerUserId", shopModel:GetAttribute("OwnerUserId"))
	if placement.Item == "BarberStation" then
		buildStation(item, o, "Station_" .. placement.Id)
	elseif placement.Item == "WaitingChair" then
		buildWaitingChair(item, o, order)
	elseif placement.Item == "ReceptionDesk" then
		buildReceptionDesk(item, o)
	elseif placement.Item == "ProductShelf" then
		buildProductShelf(item, o)
	elseif placement.Item == "FloorLamp" then
		Props.FloorLamp(item, o)
	else
		item:Destroy()
		return nil
	end
	item.Parent = folder
	return item
end

local function buildWaitingArea(ctx: Ctx)
	local at = ctx.at
	local f = ctx.floorTop
	local waiting = Kit.Model(ctx.model, "WaitingArea")
	local seatX = 17
	local wallX = ctx.W / 2 - ctx.T - 0.2

	-- The chairs and the floor lamp are furniture; the waiting corner keeps its rug, TV and plant.
	Props.Rug(waiting, at(seatX - 1.6, f, 0), 6, 12, P.Rug)
	Props.TV(waiting, at(wallX, 8.4, 0) * FACE_ROOM_FROM_RIGHT, 6.2, 3.6)
	Props.Plant(waiting, at(seatX + 0.3, f, 9.6), 1)
end

local function buildDecor(ctx: Ctx, menuRows: { Props.MenuRow })
	local at = ctx.at
	local f = ctx.floorTop
	local top = ctx.top
	local decor = Kit.Model(ctx.model, "Decor")
	local backWall = -ctx.D / 2 + ctx.T + 0.2
	local leftWall = -ctx.W / 2 + ctx.T + 0.2
	local rightWall = ctx.W / 2 - ctx.T - 0.2
	local frontInner = ctx.D / 2 - ctx.T

	-- Back wall: neon sign, poster, staff door, wash station.
	Props.NeonSign(decor, at(-1, 11.3, backWall) * FACE_ROOM_FROM_BACK, 9, 2.2, "Barbershop")
	Props.Poster(decor, at(1.5, 7.0, backWall) * FACE_ROOM_FROM_BACK, 3, 4, "FRESH CUTS", "since 2026", P.SignBoard)
	Props.InteriorDoor(decor, at(8.5, f, backWall) * FACE_ROOM_FROM_BACK, "STAFF ONLY")
	Props.WashStation(decor, at(15.6, f, backWall) * FACE_ROOM_FROM_BACK)

	-- Left wall: clock, poster, price board, coat rack (the product shelf is furniture).
	Props.Clock(decor, at(leftWall, 10.5, -3) * FACE_ROOM_FROM_LEFT)
	Props.Poster(decor, at(leftWall, 7.5, -9) * FACE_ROOM_FROM_LEFT, 3.2, 4.2, "THE CLASSIC CUT", "sharp lines, every time", P.Accent)
	Props.MenuBoard(decor, at(leftWall, 7.4, 9.5) * FACE_ROOM_FROM_LEFT, 4.6, 5, menuRows)
	Props.CoatRack(decor, at(leftWall + 1.2, f, 12.4))

	-- Ceiling.
	Props.CeilingFan(decor, at(2, top - 0.3, 3))
	for _, pos in { Vector3.new(-11, 0, 3), Vector3.new(3, 0, -6), Vector3.new(8, 0, 8) } do
		Props.RecessedLight(decor, at(pos.X, top - 0.3, pos.Z))
	end

	-- Entrance rug and window-sill plants.
	Props.Rug(decor, at(0, f, frontInner - 2.4), 6, 3, P.Rug)
	for _, x in { -15, -8, 8, 15 } do
		Props.Plant(decor, at(x, f + 2.6, frontInner - 0.25), 0.45)
	end
	Props.Plant(decor, at(rightWall - 0.6, f, frontInner - 1.0), 0.8)
end

----------------------------------------------------------------------
-- Public
----------------------------------------------------------------------

function ShopBuilder.Build(owner: Player, plot: PlotRef, menuRows: { Props.MenuRow }, layout: { FurnitureConfig.Placement }): BuildResult
	local cfg = ShopConfig.Shop
	local shopCF = plot.Base.CFrame * CFrame.new(cfg.CenterOffset.X, plot.Base.Size.Y / 2, cfg.CenterOffset.Z)

	local model = Instance.new("Model")
	model.Name = "Shop_" .. owner.UserId
	model:SetAttribute("OwnerUserId", owner.UserId)
	model:SetAttribute("ShopOpen", false)
	model:SetAttribute("ShopOrigin", shopCF)

	local ctx: Ctx = {
		at = function(x: number, y: number, z: number): CFrame
			return shopCF * CFrame.new(x, y, z)
		end,
		model = model,
		W = cfg.Size.X,
		H = cfg.Size.Y,
		D = cfg.Size.Z,
		T = cfg.WallThickness,
		floorTop = cfg.FloorThickness,
		top = cfg.FloorThickness + cfg.Size.Y,
	}

	local floor = buildFloor(ctx)
	model.PrimaryPart = floor
	buildWalls(ctx)
	buildRoof(ctx)
	local openSign, openLabel = buildFacade(ctx, owner.DisplayName)
	buildBack(ctx)
	buildInteriorFinish(ctx)

	local furniture = Instance.new("Folder")
	furniture.Name = "Furniture"
	furniture.Parent = model
	for order, placement in layout do
		ShopBuilder.BuildItem(model, placement, order)
	end
	buildWaitingArea(ctx)
	buildDecor(ctx, menuRows)

	-- Shop control podium (owner-only prompt), turned to face the doorway.
	local _, body = Props.ShopControl(model, ctx.at(-7, ctx.floorTop, 12) * CFrame.Angles(0, -math.pi / 2, 0))
	local prompt = Instance.new("ProximityPrompt")
	prompt.ObjectText = "Shop Control"
	prompt.ActionText = "Open Shop"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OwnerUserId", owner.UserId)
	CollectionService:AddTag(prompt, "OwnerOnlyPrompt") -- hidden client-side for visitors (PromptController)
	prompt.Parent = body

	model.Parent = plot.Model

	-- Navigation anchors on the floor, facing into the shop (-Z) unless noted.
	local markerCfg = ShopConfig.Markers
	local function anchor(pos: Vector3): CFrame
		return ctx.at(pos.X, ctx.floorTop, pos.Z)
	end
	local sidewalk: { CFrame } = {}
	for _, pos in markerCfg.SidewalkPoints do
		table.insert(sidewalk, anchor(pos))
	end

	return {
		Model = model,
		OpenSign = openSign,
		OpenLabel = openLabel,
		Prompt = prompt,
		Markers = {
			EntranceOutside = anchor(markerCfg.EntranceOutside),
			EntranceInside = anchor(markerCfg.EntranceInside),
			ReceptionSpot = anchor(markerCfg.ReceptionSpot) * CFrame.Angles(0, math.rad(180), 0), -- faces the desk (+Z)
			SidewalkPoints = sidewalk,
		},
	}
end

return ShopBuilder
