--!strict
-- Procedural barbershop props. Every builder takes an origin CFrame `o`:
--   * o.Position is on the floor (or wall surface for wall-mounted props),
--   * o.LookVector (-Z) is the prop's front: where a sitter faces, or out from the wall.
-- Props reuse in later milestones (equipment tiers swap the chair/vanity, build mode places them).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopStyleConfig = require(ReplicatedStorage.Shared.Config.ShopStyleConfig)
local Kit = require(script.Parent.BuildKit)

local P = ShopStyleConfig.Palette
local F = ShopStyleConfig.Fonts
local SOLID = Kit.SOLID
local M = Enum.Material

local Props = {}

local function L(o: CFrame, x: number, y: number, z: number): CFrame
	return o * CFrame.new(x, y, z)
end

local function product(index: number): Color3
	local list = ShopStyleConfig.Products
	return list[((index - 1) % #list) + 1]
end

-- A model that spins around its own vertical axis on clients (AmbientController).
local function makeSpinner(model: Model, pivot: CFrame, degreesPerSecond: number)
	model.WorldPivot = pivot
	model:SetAttribute("SpinSpeed", degreesPerSecond)
	CollectionService:AddTag(model, "Spinner")
end

----------------------------------------------------------------------
-- Stations
----------------------------------------------------------------------

-- Hydraulic barber chair. Returns the seat cushion (gameplay uses it for SeatPoint).
function Props.BarberChair(parent: Instance, o: CFrame): BasePart
	local m = Kit.Model(parent, "BarberChair")
	Kit.Cyl(m, "Base", 0.3, 3.2, L(o, 0, 0.15, 0), P.Chrome, M.Metal, SOLID)
	Kit.Cyl(m, "Column", 0.6, 0.8, L(o, 0, 0.55, 0), P.Metal, M.Metal)
	Kit.Cyl(m, "Ring", 0.12, 1.05, L(o, 0, 0.72, 0), P.Chrome, M.Metal)
	Kit.Part(m, "SeatFrame", Vector3.new(2.8, 0.15, 2.8), L(o, 0, 0.82, 0), P.Chrome, M.Metal)
	local seat = Kit.Part(m, "ChairSeat", Vector3.new(3, 1, 3), L(o, 0, 1.3, 0), P.Leather, M.Leather, SOLID)
	Kit.Part(m, "SeatPiping", Vector3.new(3.06, 0.1, 3.06), L(o, 0, 1.55, 0), P.LeatherDark, M.Leather)

	for _, side in { -1, 1 } do
		local x = side * 1.75
		Kit.Part(m, "ArmPost", Vector3.new(0.22, 0.8, 0.22), L(o, x, 2.15, -0.9), P.Chrome, M.Metal)
		Kit.Part(m, "ArmPost", Vector3.new(0.22, 0.8, 0.22), L(o, x, 2.15, 0.9), P.Chrome, M.Metal)
		Kit.Part(m, "ArmRest", Vector3.new(0.55, 0.35, 2.6), L(o, x, 2.7, 0), P.LeatherDark, M.Leather)
		Kit.Part(m, "ArmCap", Vector3.new(0.58, 0.38, 0.25), L(o, x, 2.7, -1.35), P.Chrome, M.Metal)
	end

	local backCF = L(o, 0, 3.5, 1.35) * CFrame.Angles(math.rad(8), 0, 0)
	Kit.Part(m, "ChairBack", Vector3.new(3, 3.2, 0.6), backCF, P.Leather, M.Leather, SOLID)
	Kit.Part(m, "BackShell", Vector3.new(3.1, 3.3, 0.2), backCF * CFrame.new(0, 0, 0.38), P.LeatherDark, M.Leather)
	Kit.Part(m, "BackTrim", Vector3.new(3.14, 0.12, 0.24), backCF * CFrame.new(0, 1.62, 0.38), P.Chrome, M.Metal)
	for row = 0, 1 do
		for col = -1, 1 do
			Kit.Ball(m, "Tuft", 0.16, backCF * CFrame.new(col * 0.85, -0.5 + row * 1.1, -0.31), P.LeatherDark, M.Leather)
		end
	end
	Kit.Part(m, "HeadPost", Vector3.new(0.2, 0.7, 0.2), backCF * CFrame.new(0, 1.9, 0.2), P.Chrome, M.Metal)
	Kit.Part(m, "Headrest", Vector3.new(1.8, 0.8, 0.5), backCF * CFrame.new(0, 2.55, 0.05), P.Leather, M.Leather)

	Kit.Part(m, "FootStem", Vector3.new(0.2, 0.9, 0.2), L(o, 0, 0.9, -1.7), P.Chrome, M.Metal)
	Kit.Part(m, "FootPlate", Vector3.new(2.4, 0.15, 0.9), L(o, 0, 0.5, -2.05), P.Chrome, M.DiamondPlate)
	Kit.Part(m, "Pedal", Vector3.new(0.35, 0.12, 0.9), L(o, 1.3, 0.38, 1.4) * CFrame.Angles(math.rad(-12), 0, 0), P.Chrome, M.Metal)
	return seat
end

-- Wall vanity: cabinet, marble top, framed mirror, bulb light bar and counter tools.
function Props.Vanity(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "Vanity")
	Kit.Part(m, "ToeKick", Vector3.new(7.6, 0.3, 1.3), L(o, 0, 0.15, -0.7), P.WoodDark, M.Wood, SOLID)
	Kit.Part(m, "Cabinet", Vector3.new(8, 2.6, 1.6), L(o, 0, 1.6, -0.8), P.Wood, M.Wood, SOLID)
	Kit.Part(m, "Counter", Vector3.new(8.4, 0.2, 1.9), L(o, 0, 3.0, -0.95), P.Marble, M.Marble, SOLID)
	Kit.Part(m, "Backsplash", Vector3.new(8.4, 0.8, 0.1), L(o, 0, 3.5, -0.05), P.Marble, M.Marble)
	for i = -1, 1 do
		Kit.Part(m, "Drawer", Vector3.new(2.4, 0.75, 0.08), L(o, i * 2.65, 2.4, -1.64), P.WoodDark, M.Wood)
		Kit.Part(m, "Handle", Vector3.new(0.9, 0.08, 0.1), L(o, i * 2.65, 2.4, -1.72), P.Chrome, M.Metal)
	end
	for _, x in { -1.95, 1.95 } do
		Kit.Part(m, "Door", Vector3.new(3.7, 1.3, 0.08), L(o, x, 1.15, -1.64), P.WoodDark, M.Wood)
		Kit.Ball(m, "Knob", 0.18, L(o, x - math.sign(x) * 1.5, 1.3, -1.72), P.Chrome, M.Metal)
	end

	local mirrorCF = L(o, 0, 6.5, -0.12)
	-- Tinted plastic + two glint strips reads as a mirror; Glass reflects the ceiling and turns flat white.
	Kit.Part(m, "Mirror", Vector3.new(6.6, 5.2, 0.1), mirrorCF, Color3.fromRGB(100, 124, 140), M.SmoothPlastic, { reflectance = 0.12 })
	for i, dx in { -1.2, -0.5 } do
		Kit.Part(m, "Glint", Vector3.new(if i == 1 then 0.35 else 0.18, 4.2, 0.02), mirrorCF * CFrame.new(dx, 0, -0.06) * CFrame.Angles(0, 0, math.rad(-28)), Color3.fromRGB(235, 245, 250), M.SmoothPlastic, { transparency = 0.55, shadow = false })
	end
	Kit.Frame(m, "MirrorFrame", 6.6, 5.2, 0.25, 0.3, mirrorCF * CFrame.new(0, 0, -0.05), P.Gold, M.Metal)

	Kit.Part(m, "LightBar", Vector3.new(6.6, 0.3, 0.3), L(o, 0, 9.65, -0.2), P.Metal, M.Metal)
	for i = 0, 4 do
		local bulb = Kit.Ball(m, "Bulb", 0.5, L(o, -2.6 + i * 1.3, 9.65, -0.45), P.WarmLight, M.Neon)
		if i == 2 then
			Kit.Light(bulb, "PointLight", { Range = 14, Brightness = 1.1, Color = P.WarmLight })
		end
	end

	-- Disinfectant jar with combs.
	Kit.Cyl(m, "Jar", 1.1, 0.75, L(o, 2.8, 3.65, -0.9), Color3.fromRGB(40, 120, 210), M.Glass, { transparency = 0.35 })
	for i = -1, 1 do
		Kit.Part(m, "Comb", Vector3.new(0.06, 1.2, 0.3), L(o, 2.8 + i * 0.15, 3.85, -0.9), P.Metal)
	end
	-- Spray bottle.
	Kit.Cyl(m, "SprayBody", 0.8, 0.4, L(o, -2.9, 3.5, -0.9), Color3.fromRGB(60, 160, 200), M.Glass, { transparency = 0.2 })
	Kit.Part(m, "SprayHead", Vector3.new(0.22, 0.3, 0.3), L(o, -2.9, 4.05, -0.9), P.Metal)
	Kit.Part(m, "SprayNozzle", Vector3.new(0.1, 0.1, 0.25), L(o, -2.9, 4.1, -1.12), P.Metal)
	-- Clippers.
	Kit.Part(m, "Clippers", Vector3.new(0.4, 0.25, 1.0), L(o, 1.1, 3.23, -1.1), P.Metal, M.Metal)
	Kit.Part(m, "ClipperBlade", Vector3.new(0.42, 0.1, 0.15), L(o, 1.1, 3.25, -1.65), P.Chrome, M.Metal)
	Kit.Part(m, "ClipperStripe", Vector3.new(0.42, 0.26, 0.12), L(o, 1.1, 3.23, -0.9), P.Gold, M.Metal)
	-- Product bottles along the backsplash.
	for i = 1, 3 do
		local x = -1.6 + i * 0.45
		Kit.Cyl(m, "Product", 0.7, 0.35, L(o, x, 3.45, -0.35), product(i))
		Kit.Cyl(m, "Cap", 0.12, 0.2, L(o, x, 3.86, -0.35), P.Metal)
	end
	-- Folded towels.
	for i = 0, 2 do
		Kit.Part(m, "Towel", Vector3.new(0.9, 0.18, 0.7), L(o, 3.72, 3.19 + i * 0.19, -0.7), if i % 2 == 0 then P.Towel else P.Accent, M.Fabric)
	end
	-- Cape on a hook.
	Kit.Part(m, "Hook", Vector3.new(0.15, 0.15, 0.4), L(o, 4.1, 8.0, -0.2), P.Chrome, M.Metal)
	Kit.Part(m, "Cape", Vector3.new(1.2, 2.4, 0.06), L(o, 4.1, 6.8, -0.38), P.LeatherDark, M.Fabric)
end

-- Rolling tool cart with dryer, comb and scissors.
function Props.ToolCart(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "ToolCart")
	for _, x in { -0.6, 0.6 } do
		for _, z in { -0.5, 0.5 } do
			Kit.Part(m, "Post", Vector3.new(0.1, 2.6, 0.1), L(o, x, 1.45, z), P.Chrome, M.Metal)
			Kit.Ball(m, "Wheel", 0.3, L(o, x, 0.15, z), P.Metal)
		end
	end
	for _, y in { 0.6, 1.7, 2.75 } do
		Kit.Part(m, "Tray", Vector3.new(1.4, 0.08, 1.2), L(o, 0, y, 0), P.Metal, M.Metal)
	end
	Kit.CylX(m, "DryerBody", 0.9, 0.55, L(o, -0.15, 3.07, -0.15), P.LeatherDark, M.SmoothPlastic)
	Kit.CylX(m, "DryerNozzle", 0.35, 0.3, L(o, 0.45, 3.07, -0.15), P.Metal, M.Metal)
	Kit.Part(m, "DryerHandle", Vector3.new(0.22, 0.15, 0.7), L(o, -0.25, 2.88, 0.3), P.LeatherDark)
	Kit.Part(m, "Comb", Vector3.new(0.9, 0.04, 0.18), L(o, 0.25, 2.81, 0.35), P.Metal)
	Kit.Part(m, "ScissorA", Vector3.new(0.08, 0.04, 0.8), L(o, 0.35, 2.82, -0.2) * CFrame.Angles(0, math.rad(15), 0), P.Chrome, M.Metal)
	Kit.Part(m, "ScissorB", Vector3.new(0.08, 0.04, 0.8), L(o, 0.35, 2.82, -0.2) * CFrame.Angles(0, math.rad(-15), 0), P.Chrome, M.Metal)
	for i = 0, 1 do
		Kit.Part(m, "Towel", Vector3.new(1.0, 0.2, 0.8), L(o, 0, 1.84 + i * 0.21, 0), if i == 0 then P.Towel else P.Accent, M.Fabric)
	end
end

----------------------------------------------------------------------
-- Lighting fixtures (ceilingCF sits on the ceiling's underside)
----------------------------------------------------------------------

function Props.Pendant(parent: Instance, ceilingCF: CFrame, drop: number)
	local m = Kit.Model(parent, "Pendant")
	Kit.Cyl(m, "Canopy", 0.15, 0.6, ceilingCF * CFrame.new(0, -0.08, 0), P.Metal, M.Metal)
	Kit.Part(m, "Cord", Vector3.new(0.08, drop, 0.08), ceilingCF * CFrame.new(0, -drop / 2, 0), P.Metal)
	local shadeCF = ceilingCF * CFrame.new(0, -drop - 0.4, 0)
	Kit.Cyl(m, "Shade", 0.8, 1.6, shadeCF, P.Accent, M.Metal)
	Kit.Cyl(m, "ShadeRim", 0.1, 1.7, shadeCF * CFrame.new(0, -0.4, 0), P.Gold, M.Metal)
	local bulb = Kit.Ball(m, "Bulb", 0.55, shadeCF * CFrame.new(0, -0.5, 0), P.WarmLight, M.Neon)
	Kit.Light(bulb, "PointLight", { Range = 16, Brightness = 1.3, Color = P.WarmLight })
end

function Props.RecessedLight(parent: Instance, ceilingCF: CFrame)
	local m = Kit.Model(parent, "CeilingLight")
	Kit.Part(m, "Trim", Vector3.new(2.6, 0.08, 2.6), ceilingCF * CFrame.new(0, -0.04, 0), P.Ceiling, M.Metal)
	local panel = Kit.Part(m, "Panel", Vector3.new(2.2, 0.05, 2.2), ceilingCF * CFrame.new(0, -0.09, 0), Color3.fromRGB(255, 244, 225), M.Neon)
	Kit.Light(panel, "SurfaceLight", {
		Face = Enum.NormalId.Bottom,
		Range = ShopStyleConfig.Lights.InteriorRange,
		Brightness = ShopStyleConfig.Lights.InteriorBrightness,
		Angle = 110,
		Color = Color3.fromRGB(255, 240, 220),
	})
end

function Props.CeilingFan(parent: Instance, ceilingCF: CFrame)
	local m = Kit.Model(parent, "CeilingFan")
	Kit.Cyl(m, "Mount", 0.15, 0.7, ceilingCF * CFrame.new(0, -0.08, 0), P.WoodDark, M.Metal)
	Kit.Part(m, "Downrod", Vector3.new(0.18, 1.0, 0.18), ceilingCF * CFrame.new(0, -0.6, 0), P.WoodDark, M.Metal)
	Kit.Cyl(m, "Motor", 0.5, 1.2, ceilingCF * CFrame.new(0, -1.3, 0), P.WoodDark, M.Metal)
	local rotor = Kit.Model(m, "Rotor")
	local hubCF = ceilingCF * CFrame.new(0, -1.6, 0)
	Kit.Cyl(rotor, "Hub", 0.2, 0.9, hubCF, P.Gold, M.Metal)
	for i = 0, 3 do
		local angle = math.rad(i * 90)
		Kit.Part(rotor, "Blade", Vector3.new(3.0, 0.08, 0.65), hubCF * CFrame.Angles(0, angle, 0) * CFrame.new(1.9, 0, 0) * CFrame.Angles(math.rad(8), 0, 0), P.Wood, M.Wood)
	end
	Kit.Ball(m, "Globe", 0.75, ceilingCF * CFrame.new(0, -1.85, 0), P.WarmLight, M.Neon)
	makeSpinner(rotor, CFrame.new(hubCF.Position) * hubCF.Rotation, 140)
end

----------------------------------------------------------------------
-- Waiting area / reception
----------------------------------------------------------------------

-- Builds an armchair frame around an existing (gameplay) waiting Seat.
function Props.WaitingChair(parent: Instance, seat: BasePart)
	local m = Kit.Model(parent, "Armchair_" .. seat.Name)
	local c = seat.CFrame
	Kit.Part(m, "Base", Vector3.new(2.1, 0.7, 2.0), c * CFrame.new(0, -0.85, 0.05), P.WoodDark, M.Wood, SOLID)
	Kit.Part(m, "Back", Vector3.new(2.0, 2.4, 0.5), c * CFrame.new(0, 1.6, 1.2), P.Leather, M.Leather, SOLID)
	for row = 0, 1 do
		for col = -1, 1, 2 do
			Kit.Ball(m, "Tuft", 0.15, c * CFrame.new(col * 0.5, 1.2 + row * 0.8, 0.93), P.LeatherDark, M.Leather)
		end
	end
	for _, side in { -1, 1 } do
		Kit.Part(m, "Arm", Vector3.new(0.35, 0.9, 2.2), c * CFrame.new(side * 1.2, 0.85, 0.1), P.Leather, M.Leather, SOLID)
		Kit.Part(m, "ArmCap", Vector3.new(0.4, 0.12, 2.25), c * CFrame.new(side * 1.2, 1.32, 0.1), P.WoodDark, M.Wood)
	end
end

function Props.SideTable(parent: Instance, o: CFrame, seed: number)
	local m = Kit.Model(parent, "SideTable")
	Kit.Cyl(m, "Foot", 0.1, 0.9, L(o, 0, 0.05, 0), P.Metal, M.Metal)
	Kit.Cyl(m, "Stem", 1.8, 0.15, L(o, 0, 1.0, 0), P.Gold, M.Metal)
	Kit.Cyl(m, "Top", 0.12, 1.3, L(o, 0, 1.95, 0), P.WoodDark, M.Wood)
	Kit.Part(m, "Magazine", Vector3.new(0.7, 0.05, 0.9), L(o, 0.05, 2.04, 0.05) * CFrame.Angles(0, math.rad(15 + seed * 20), 0), product(seed + 1))
	Kit.Part(m, "Magazine", Vector3.new(0.7, 0.05, 0.9), L(o, -0.05, 2.09, -0.05) * CFrame.Angles(0, math.rad(-10 - seed * 10), 0), product(seed + 3))
end

-- Reception desk. o faces the customers; the stool sits behind (+Z).
function Props.ReceptionDesk(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "ReceptionDesk")
	Kit.Part(m, "Plinth", Vector3.new(9.1, 0.3, 2.4), L(o, 0, 0.15, 0.1), P.WoodDark, M.Wood, SOLID)
	Kit.Part(m, "Desk", Vector3.new(9, 3.0, 2.3), L(o, 0, 1.8, 0.1), P.Wood, M.Wood, SOLID)
	Kit.Part(m, "Top", Vector3.new(9.4, 0.18, 2.7), L(o, 0, 3.39, 0.1), P.Marble, M.Marble, SOLID)
	Kit.Part(m, "LedgeFront", Vector3.new(9.4, 0.55, 0.15), L(o, 0, 3.7, -1.2), P.WoodDark, M.Wood)
	Kit.Part(m, "Ledge", Vector3.new(9.4, 0.15, 0.9), L(o, 0, 4.03, -0.85), P.Marble, M.Marble)
	for i = -4, 4 do
		Kit.Part(m, "Slat", Vector3.new(0.45, 2.6, 0.12), L(o, i * 1.0, 1.85, -1.11), if i % 2 == 0 then P.WoodDark else P.Wood, M.Wood)
	end
	local plaque = Kit.Part(m, "Plaque", Vector3.new(3.6, 0.8, 0.06), L(o, 0, 2.4, -1.2), P.SignBoard, M.Metal)
	Kit.Text(plaque, Enum.NormalId.Front, "WALK-INS WELCOME", { Font = F.Sign, Color = P.Gold })

	-- Register (screen faces the staff side, +Z).
	Kit.Part(m, "Register", Vector3.new(1.6, 0.45, 1.2), L(o, 2.2, 3.7, 0.5), P.Metal, M.Metal)
	Kit.Part(m, "ScreenStand", Vector3.new(0.2, 0.45, 0.2), L(o, 2.2, 4.1, 0.65), P.Metal, M.Metal)
	local screen = Kit.Part(m, "Screen", Vector3.new(1.3, 0.85, 0.1), L(o, 2.2, 4.65, 0.7), P.Screen, M.Neon)
	Kit.Text(screen, Enum.NormalId.Back, "$  OPEN", { Font = F.Body, Color = Color3.new(1, 1, 1), Glow = true })
	Kit.Part(m, "CardReader", Vector3.new(0.35, 0.15, 0.6), L(o, 0.6, 4.18, -0.85) * CFrame.Angles(math.rad(-20), 0, 0), P.Metal)
	-- Service bell.
	Kit.Cyl(m, "BellBase", 0.08, 0.55, L(o, -1.8, 4.14, -0.85), P.Metal, M.Metal)
	Kit.Ball(m, "Bell", 0.42, L(o, -1.8, 4.28, -0.85), P.Gold, M.Metal)
	-- Appointment book.
	Kit.Part(m, "BookCover", Vector3.new(1.4, 0.1, 1.0), L(o, -0.6, 3.53, 0.45), P.LeatherDark, M.Leather)
	Kit.Part(m, "BookPages", Vector3.new(1.3, 0.08, 0.9), L(o, -0.6, 3.6, 0.45), P.Towel, M.SmoothPlastic)
	-- Mint bowl.
	Kit.Cyl(m, "Bowl", 0.22, 0.65, L(o, -3.3, 4.22, -0.85), P.Glass, M.Glass, { transparency = 0.4 })
	for i = 0, 2 do
		Kit.Ball(m, "Mint", 0.18, L(o, -3.4 + i * 0.12, 4.3, -0.85 + (i % 2) * 0.12), if i % 2 == 0 then P.PoleRed else P.PoleWhite)
	end
	Props.Plant(m, L(o, 3.9, 3.48, 0.4), 0.35)
	-- Stool behind the desk.
	Kit.Cyl(m, "StoolFoot", 0.1, 1.4, L(o, 0.8, 0.05, 2.7), P.Chrome, M.Metal)
	Kit.Cyl(m, "StoolPost", 2.2, 0.2, L(o, 0.8, 1.15, 2.7), P.Chrome, M.Metal)
	Kit.Cyl(m, "StoolSeat", 0.35, 1.3, L(o, 0.8, 2.4, 2.7), P.Leather, M.Leather)
end

-- Shop control podium. Returns the model (tutorial highlight target) and the body (prompt parent).
function Props.ShopControl(parent: Instance, o: CFrame): (Model, BasePart)
	local m = Kit.Model(parent, "ShopControl")
	Kit.Part(m, "BasePlate", Vector3.new(2, 0.2, 1.6), L(o, 0, 0.1, 0), P.Metal, M.Metal, SOLID)
	local body = Kit.Part(m, "Body", Vector3.new(1.0, 3.0, 0.8), L(o, 0, 1.7, 0.1), P.Metal, M.Metal, SOLID)
	Kit.Part(m, "Trim", Vector3.new(1.04, 0.15, 0.84), L(o, 0, 2.6, 0.1), P.Gold, M.Metal)
	local consoleCF = L(o, 0, 3.4, -0.05) * CFrame.Angles(math.rad(-25), 0, 0)
	Kit.Part(m, "Console", Vector3.new(2.2, 0.2, 1.5), consoleCF, P.Metal, M.Metal, SOLID)
	local screen = Kit.Part(m, "Screen", Vector3.new(1.9, 0.05, 1.2), consoleCF * CFrame.new(0, 0.12, 0), P.Screen, M.Neon)
	Kit.Text(screen, Enum.NormalId.Top, "SHOP CONTROL", { Font = F.Sign, Color = Color3.new(1, 1, 1), Glow = true })
	m.PrimaryPart = body
	return m, body
end

----------------------------------------------------------------------
-- Wall decor (o on the wall surface, -Z out into the room)
----------------------------------------------------------------------

function Props.RetailShelf(parent: Instance, o: CFrame, width: number)
	local m = Kit.Model(parent, "RetailShelf")
	local depth, height = 1.4, 7
	for _, side in { -1, 1 } do
		Kit.Part(m, "Side", Vector3.new(0.2, height, depth), L(o, side * width / 2, height / 2, -depth / 2), P.WoodDark, M.Wood, SOLID)
	end
	Kit.Part(m, "BackPanel", Vector3.new(width, height, 0.1), L(o, 0, height / 2, -0.05), P.Accent, M.Wood)
	local levels = { 0.4, 2.1, 3.8, 5.5, 7.0 }
	for _, y in levels do
		Kit.Part(m, "Shelf", Vector3.new(width, 0.15, depth), L(o, 0, y, -depth / 2), P.Wood, M.Wood, SOLID)
	end
	local index = 0
	for level = 2, 4 do
		local y = levels[level] + 0.075
		local count = math.floor(width / 1.1)
		for i = 0, count - 1 do
			index += 1
			local x = -width / 2 + 0.7 + i * ((width - 1.4) / math.max(count - 1, 1))
			if index % 2 == 0 then
				Kit.Cyl(m, "Jar", 0.6, 0.75, L(o, x, y + 0.3, -0.7), product(index))
				Kit.Cyl(m, "Lid", 0.12, 0.78, L(o, x, y + 0.66, -0.7), P.Metal, M.Metal)
			else
				Kit.Cyl(m, "Bottle", 1.1, 0.42, L(o, x, y + 0.55, -0.7), product(index))
				Kit.Cyl(m, "Cap", 0.2, 0.25, L(o, x, y + 1.2, -0.7), P.Metal, M.Metal)
			end
		end
	end
	for i = 0, 2 do
		Kit.Part(m, "Box", Vector3.new(1.3, 1.1, 1.0), L(o, -width / 2 + 1.0 + i * 2.0, 1.03, -0.7), product(i + 2), M.Cardboard)
	end
	local header = Kit.Part(m, "Header", Vector3.new(width, 0.7, 0.12), L(o, 0, height + 0.5, -0.1), P.SignBoard, M.Metal)
	Kit.Text(header, Enum.NormalId.Front, "GROOMING PRODUCTS", { Font = F.Sign, Color = P.Gold })
end

function Props.Clock(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "WallClock")
	-- Rotating 90° about Y points the cylinder's X axis along o's -Z (out of the wall).
	local face = o * CFrame.Angles(0, math.pi / 2, 0)
	Kit.CylX(m, "Rim", 0.12, 2.7, face * CFrame.new(0.06, 0, 0), P.WoodDark, M.Wood)
	Kit.CylX(m, "Face", 0.12, 2.4, face * CFrame.new(0.12, 0, 0), P.Stone, M.SmoothPlastic)
	for i = 0, 3 do
		local a = math.rad(i * 90)
		Kit.Part(m, "Mark", Vector3.new(0.12, 0.3, 0.05), o * CFrame.Angles(0, 0, a) * CFrame.new(0, 0.95, -0.2), P.Metal)
	end
	Kit.Part(m, "HourHand", Vector3.new(0.12, 0.65, 0.04), o * CFrame.Angles(0, 0, math.rad(60)) * CFrame.new(0, 0.3, -0.22), P.Metal)
	Kit.Part(m, "MinuteHand", Vector3.new(0.08, 0.95, 0.04), o * CFrame.Angles(0, 0, math.rad(-60)) * CFrame.new(0, 0.45, -0.24), P.Metal)
	Kit.Ball(m, "Pin", 0.15, o * CFrame.new(0, 0, -0.25), P.Gold, M.Metal)
end

function Props.Poster(parent: Instance, o: CFrame, width: number, height: number, title: string, subtitle: string, background: Color3)
	local m = Kit.Model(parent, "Poster")
	Kit.Frame(m, "Frame", width, height, 0.18, 0.15, L(o, 0, 0, -0.08), P.WoodDark, M.Wood)
	local canvas = Kit.Part(m, "Canvas", Vector3.new(width, height, 0.05), L(o, 0, 0, -0.06), background, M.SmoothPlastic)
	local _, gui = Kit.Text(canvas, Enum.NormalId.Front, "✂", {
		Font = F.Body,
		Color = P.Gold,
		Position = UDim2.fromScale(0.25, 0.08),
		Size = UDim2.fromScale(0.5, 0.35),
	})
	Kit.Text(canvas, Enum.NormalId.Front, title, {
		Gui = gui,
		Font = F.Sign,
		Color = P.Stone,
		Position = UDim2.fromScale(0.08, 0.46),
		Size = UDim2.fromScale(0.84, 0.26),
	})
	Kit.Text(canvas, Enum.NormalId.Front, subtitle, {
		Gui = gui,
		Font = F.Script,
		Color = P.Gold,
		Position = UDim2.fromScale(0.1, 0.74),
		Size = UDim2.fromScale(0.8, 0.14),
	})
end

export type MenuRow = { Name: string, Price: string }

-- Chalkboard price list (rows come from the owner's real services and prices).
function Props.MenuBoard(parent: Instance, o: CFrame, width: number, height: number, rows: { MenuRow }): TextLabel
	local m = Kit.Model(parent, "MenuBoard")
	Kit.Frame(m, "Frame", width, height, 0.25, 0.2, L(o, 0, 0, -0.1), P.Wood, M.Wood)
	local board = Kit.Part(m, "Board", Vector3.new(width, height, 0.08), L(o, 0, 0, -0.08), P.Chalk, M.Slate)
	local _, gui = Kit.Text(board, Enum.NormalId.Front, "SERVICES", {
		Font = F.Chalk,
		Color = P.Stone,
		Position = UDim2.fromScale(0.1, 0.04),
		Size = UDim2.fromScale(0.8, 0.16),
	})
	local names, prices = {}, {}
	for _, row in rows do
		table.insert(names, row.Name)
		table.insert(prices, row.Price)
	end
	local lineScale = math.min(0.11 * math.max(#rows, 1), 0.72)
	local nameLabel = Kit.Text(board, Enum.NormalId.Front, table.concat(names, "\n"), {
		Gui = gui,
		Font = F.Chalk,
		Color = Color3.fromRGB(235, 235, 225),
		Position = UDim2.fromScale(0.08, 0.24),
		Size = UDim2.fromScale(0.6, lineScale),
		XAlign = Enum.TextXAlignment.Left,
		YAlign = Enum.TextYAlignment.Top,
	})
	Kit.Text(board, Enum.NormalId.Front, table.concat(prices, "\n"), {
		Gui = gui,
		Font = F.Chalk,
		Color = P.Gold,
		Position = UDim2.fromScale(0.68, 0.24),
		Size = UDim2.fromScale(0.24, lineScale),
		XAlign = Enum.TextXAlignment.Right,
		YAlign = Enum.TextYAlignment.Top,
	})
	Kit.Text(board, Enum.NormalId.Front, "Cash · Card · Smiles", {
		Gui = gui,
		Font = F.Script,
		Color = P.Gold,
		Position = UDim2.fromScale(0.15, 0.86),
		Size = UDim2.fromScale(0.7, 0.09),
	})
	return nameLabel
end

function Props.NeonSign(parent: Instance, o: CFrame, width: number, height: number, text: string)
	local m = Kit.Model(parent, "NeonSign")
	local plate = Kit.Part(m, "Backplate", Vector3.new(width, height, 0.1), L(o, 0, 0, -0.3), P.SignBoard, M.Glass, { transparency = 0.35 })
	for _, x in { -width / 2 + 0.4, width / 2 - 0.4 } do
		for _, y in { -height / 2 + 0.3, height / 2 - 0.3 } do
			Kit.CylX(m, "Standoff", 0.3, 0.15, L(o, x, y, -0.15) * CFrame.Angles(0, math.pi / 2, 0), P.Chrome, M.Metal)
		end
	end
	Kit.Text(plate, Enum.NormalId.Front, text, {
		Font = F.Script,
		Color = P.Neon,
		Stroke = Color3.fromRGB(255, 200, 200),
		StrokeTransparency = 0.6,
		Glow = true,
		Pixels = 50,
	})
	Kit.Light(plate, "SurfaceLight", { Face = Enum.NormalId.Front, Range = 8, Brightness = 0.8, Angle = 120, Color = P.Neon })
end

function Props.TV(parent: Instance, o: CFrame, width: number, height: number)
	local m = Kit.Model(parent, "TV")
	Kit.Part(m, "Mount", Vector3.new(1.2, 1.2, 0.3), L(o, 0, 0, -0.15), P.Metal, M.Metal)
	Kit.Part(m, "Bezel", Vector3.new(width, height, 0.2), L(o, 0, 0, -0.4), P.Metal, M.SmoothPlastic)
	local screen = Kit.Part(m, "Screen", Vector3.new(width - 0.3, height - 0.3, 0.05), L(o, 0, 0, -0.52), P.Accent, M.Neon)
	local _, gui = Kit.Text(screen, Enum.NormalId.Front, "BARBER TV", {
		Font = F.Sign,
		Color = P.Gold,
		Glow = true,
		Position = UDim2.fromScale(0.1, 0.12),
		Size = UDim2.fromScale(0.8, 0.32),
	})
	Kit.Text(screen, Enum.NormalId.Front, "Today's look: the skin fade", {
		Gui = gui,
		Font = F.Serif,
		Color = Color3.new(1, 1, 1),
		Position = UDim2.fromScale(0.1, 0.55),
		Size = UDim2.fromScale(0.8, 0.16),
	})
	Kit.Text(screen, Enum.NormalId.Front, "●  LIVE", {
		Gui = gui,
		Font = F.Body,
		Color = P.Neon,
		Position = UDim2.fromScale(0.04, 0.82),
		Size = UDim2.fromScale(0.2, 0.1),
	})
end

function Props.CoatRack(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "CoatRack")
	Kit.Cyl(m, "Foot", 0.15, 1.4, L(o, 0, 0.08, 0), P.WoodDark, M.Wood)
	Kit.Cyl(m, "Pole", 6, 0.22, L(o, 0, 3.1, 0), P.WoodDark, M.Wood)
	Kit.Ball(m, "Finial", 0.4, L(o, 0, 6.2, 0), P.Gold, M.Metal)
	for i = 0, 3 do
		local a = math.rad(45 + i * 90)
		Kit.Part(m, "Hook", Vector3.new(0.1, 0.1, 0.6), L(o, 0, 5.7, 0) * CFrame.Angles(0, a, 0) * CFrame.new(0, 0.1, -0.3) * CFrame.Angles(math.rad(30), 0, 0), P.Gold, M.Metal)
	end
	Kit.Part(m, "Coat", Vector3.new(1.1, 2.6, 0.5), L(o, 0.15, 4.3, -0.45), P.Fabric, M.Fabric)
	Kit.Cyl(m, "HatBrim", 0.08, 1.1, L(o, -0.35, 6.0, 0.35), P.Metal, M.Fabric)
	Kit.Cyl(m, "HatCrown", 0.45, 0.65, L(o, -0.35, 6.25, 0.35), P.Metal, M.Fabric)
end

function Props.WashStation(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "WashStation")
	Kit.Part(m, "Cabinet", Vector3.new(5.6, 2.8, 1.5), L(o, 0, 1.55, -0.75), P.Wood, M.Wood, SOLID)
	Kit.Part(m, "Top", Vector3.new(5.8, 0.2, 1.7), L(o, 0, 3.05, -0.85), P.Marble, M.Marble, SOLID)
	Kit.Cyl(m, "Basin", 0.5, 1.8, L(o, -1.2, 3.2, -0.85), P.Towel, M.Marble)
	Kit.Cyl(m, "BasinInside", 0.1, 1.5, L(o, -1.2, 3.42, -0.85), Color3.fromRGB(200, 210, 215), M.Marble)
	Kit.Part(m, "FaucetPost", Vector3.new(0.15, 0.8, 0.15), L(o, -1.2, 3.55, -0.2), P.Chrome, M.Metal)
	Kit.Part(m, "FaucetSpout", Vector3.new(0.12, 0.12, 0.6), L(o, -1.2, 3.9, -0.45), P.Chrome, M.Metal)
	for i = 1, 3 do
		Kit.Cyl(m, "Shampoo", 0.9, 0.38, L(o, 0.6 + i * 0.55, 3.6, -0.5), product(i + 1))
		Kit.Cyl(m, "Pump", 0.25, 0.12, L(o, 0.6 + i * 0.55, 4.15, -0.5), P.Metal)
	end
	-- Towel shelf.
	Kit.Part(m, "Shelf", Vector3.new(5, 0.15, 0.9), L(o, 0, 6.2, -0.45), P.WoodDark, M.Wood)
	for _, x in { -2.2, 2.2 } do
		Kit.Part(m, "Bracket", Vector3.new(0.12, 0.6, 0.8), L(o, x, 5.85, -0.45), P.Metal, M.Metal)
	end
	for i = 0, 4 do
		Kit.CylX(m, "RolledTowel", 0.8, 0.5, L(o, -1.9 + i * 0.95, 6.53, -0.45) * CFrame.Angles(0, math.pi / 2, 0), if i % 2 == 0 then P.Towel else P.Accent, M.Fabric)
	end
	-- Shampoo chair, reclining toward the basin.
	local chair = L(o, -1.2, 0, -3.1)
	Kit.Part(m, "ChairBase", Vector3.new(1.6, 0.9, 1.6), chair * CFrame.new(0, 0.45, 0), P.Metal, M.Metal, SOLID)
	Kit.Part(m, "ChairSeat", Vector3.new(2.4, 0.8, 2.2), chair * CFrame.new(0, 1.3, 0), P.Leather, M.Leather, SOLID)
	Kit.Part(m, "ChairBack", Vector3.new(2.4, 2.4, 0.45), chair * CFrame.new(0, 2.5, 1.3) * CFrame.Angles(math.rad(30), 0, 0), P.Leather, M.Leather, SOLID)
	for _, side in { -1, 1 } do
		Kit.Part(m, "ChairArm", Vector3.new(0.3, 0.6, 2.0), chair * CFrame.new(side * 1.3, 1.9, 0.1), P.LeatherDark, M.Leather)
	end
end

function Props.InteriorDoor(parent: Instance, o: CFrame, label: string)
	local m = Kit.Model(parent, "Door")
	for _, x in { -1.95, 1.95 } do
		Kit.Part(m, "Jamb", Vector3.new(0.35, 8, 0.3), L(o, x, 4, -0.15), P.Stone, M.Wood)
	end
	Kit.Part(m, "Head", Vector3.new(4.25, 0.35, 0.3), L(o, 0, 8.15, -0.15), P.Stone, M.Wood)
	Kit.Part(m, "Slab", Vector3.new(3.6, 7.8, 0.15), L(o, 0, 4.0, -0.08), P.Wood, M.Wood, SOLID)
	for _, y in { 2.3, 5.6 } do
		Kit.Part(m, "Panel", Vector3.new(2.6, 2.6, 0.06), L(o, 0, y, -0.18), P.WoodDark, M.Wood)
	end
	Kit.Ball(m, "Knob", 0.25, L(o, 1.4, 3.9, -0.3), P.Gold, M.Metal)
	local plaque = Kit.Part(m, "Plaque", Vector3.new(1.8, 0.45, 0.04), L(o, 0, 7.1, -0.2), P.Gold, M.Metal)
	Kit.Text(plaque, Enum.NormalId.Front, label, { Font = F.Sign, Color = P.SignBoard })
end

function Props.Plant(parent: Instance, o: CFrame, scale: number)
	local m = Kit.Model(parent, "Plant")
	local s = scale
	Kit.Cyl(m, "Pot", 1.4 * s, 1.6 * s, L(o, 0, 0.7 * s, 0), P.Pot, M.Slate, if s >= 0.8 then SOLID else nil)
	Kit.Cyl(m, "Rim", 0.2 * s, 1.75 * s, L(o, 0, 1.35 * s, 0), P.Pot, M.Slate)
	Kit.Cyl(m, "Soil", 0.1 * s, 1.5 * s, L(o, 0, 1.42 * s, 0), P.Soil, M.Ground)
	Kit.Ball(m, "Leaves", 1.9 * s, L(o, 0, 2.3 * s, 0), P.Plant, M.Grass)
	Kit.Ball(m, "Leaves", 1.4 * s, L(o, 0.5 * s, 3.0 * s, 0.3 * s), P.PlantDark, M.Grass)
	Kit.Ball(m, "Leaves", 1.2 * s, L(o, -0.45 * s, 3.2 * s, -0.25 * s), P.Plant, M.Grass)
end

function Props.FloorLamp(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "FloorLamp")
	Kit.Cyl(m, "Foot", 0.12, 1.2, L(o, 0, 0.06, 0), P.Metal, M.Metal)
	Kit.Cyl(m, "Pole", 5.2, 0.15, L(o, 0, 2.7, 0), P.Gold, M.Metal)
	Kit.Cyl(m, "Shade", 1.1, 1.5, L(o, 0, 5.6, 0), P.Stone, M.Fabric)
	Kit.Ball(m, "Glow", 0.5, L(o, 0, 5.3, 0), P.WarmLight, M.Neon)
end

function Props.Rug(parent: Instance, o: CFrame, width: number, depth: number, color: Color3)
	local m = Kit.Model(parent, "Rug")
	Kit.Part(m, "Border", Vector3.new(width, 0.04, depth), L(o, 0, 0.02, 0), P.Gold, M.Fabric)
	Kit.Part(m, "Field", Vector3.new(width - 0.6, 0.05, depth - 0.6), L(o, 0, 0.03, 0), color, M.Fabric)
end

----------------------------------------------------------------------
-- Exterior (o on the facade, -Z out toward the street)
----------------------------------------------------------------------

-- Wall-mounted barber pole; the striped core spins on clients.
function Props.BarberPole(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "BarberPole")
	local axis = L(o, 0, 0, -1.0)
	for _, y in { 2.1, -2.1 } do
		Kit.Part(m, "Bracket", Vector3.new(0.25, 0.25, 1.0), L(o, 0, y, -0.5), P.Chrome, M.Metal)
	end
	Kit.Cyl(m, "CapTop", 0.45, 1.25, axis * CFrame.new(0, 2.15, 0), P.Chrome, M.Metal)
	Kit.Ball(m, "Finial", 0.6, axis * CFrame.new(0, 2.65, 0), P.Gold, M.Metal)
	Kit.Cyl(m, "CapBottom", 0.45, 1.25, axis * CFrame.new(0, -2.15, 0), P.Chrome, M.Metal)
	Kit.Ball(m, "Tip", 0.4, axis * CFrame.new(0, -2.55, 0), P.Chrome, M.Metal)
	Kit.Cyl(m, "Tube", 3.85, 1.05, axis, P.Glass, M.Glass, { transparency = 0.6 })

	local core = Kit.Model(m, "PoleCore")
	local stripes = { P.PoleRed, P.PoleWhite, P.PoleBlue, P.PoleWhite }
	for i = 0, 8 do
		local y = -1.75 + i * 0.44
		local cf = axis * CFrame.new(0, y, 0) * CFrame.Angles(0, math.rad(i * 40), 0) * CFrame.Angles(math.rad(28), 0, 0)
		Kit.Cyl(core, "Stripe", 0.42, 0.9, cf, stripes[(i % #stripes) + 1], M.SmoothPlastic)
	end
	makeSpinner(core, CFrame.new(axis.Position) * o.Rotation, 70)
end

function Props.Awning(parent: Instance, o: CFrame, width: number)
	local m = Kit.Model(parent, "Awning")
	local depth, drop = 3.2, 1.6
	local slope = math.atan2(drop, depth)
	local length = math.sqrt(depth * depth + drop * drop)
	local count = math.max(4, math.floor(width / 1.4 + 0.5))
	local stripe = width / count
	for i = 0, count - 1 do
		local x = -width / 2 + stripe * (i + 0.5)
		local color = if i % 2 == 0 then P.AwningA else P.AwningB
		Kit.Part(m, "Canvas", Vector3.new(stripe, 0.1, length), L(o, x, -drop / 2, -depth / 2) * CFrame.Angles(-slope, 0, 0), color, M.Fabric)
		Kit.Part(m, "Valance", Vector3.new(stripe, 0.7, 0.08), L(o, x, -drop - 0.33, -depth - 0.02), color, M.Fabric)
	end
	Kit.Part(m, "Rail", Vector3.new(width + 0.2, 0.15, 0.15), L(o, 0, 0.05, -0.08), P.Metal, M.Metal)
	for _, side in { -1, 1 } do
		Kit.Part(m, "Arm", Vector3.new(0.1, 0.1, length), L(o, side * (width / 2 - 0.25), -drop / 2 - 0.12, -depth / 2) * CFrame.Angles(-slope, 0, 0), P.Metal, M.Metal)
	end
end

function Props.Sconce(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "Sconce")
	Kit.Part(m, "Plate", Vector3.new(0.5, 0.8, 0.1), L(o, 0, 0, -0.05), P.Metal, M.Metal)
	Kit.Part(m, "Arm", Vector3.new(0.12, 0.12, 0.6), L(o, 0, 0, -0.35), P.Metal, M.Metal)
	Kit.Part(m, "Cap", Vector3.new(0.75, 0.15, 0.75), L(o, 0, 0.55, -0.8), P.Metal, M.Metal)
	Kit.Part(m, "Lantern", Vector3.new(0.6, 0.9, 0.6), L(o, 0, 0.05, -0.8), P.Glass, M.Glass, { transparency = 0.4 })
	local core = Kit.Part(m, "Core", Vector3.new(0.3, 0.5, 0.3), L(o, 0, 0.05, -0.8), P.WarmLight, M.Neon)
	Kit.Light(core, "PointLight", { Range = 12, Brightness = 1, Color = P.WarmLight })
end

function Props.Planter(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "Planter")
	Kit.Part(m, "Box", Vector3.new(2.2, 1.6, 2.2), L(o, 0, 0.8, 0), P.PotDark, M.Slate, SOLID)
	Kit.Part(m, "Rim", Vector3.new(2.4, 0.15, 2.4), L(o, 0, 1.62, 0), P.Stone, M.Concrete)
	Kit.Part(m, "Soil", Vector3.new(2.0, 0.1, 2.0), L(o, 0, 1.62, 0), P.Soil, M.Ground)
	Kit.Part(m, "Stem", Vector3.new(0.2, 1.2, 0.2), L(o, 0, 2.2, 0), P.WoodDark, M.Wood)
	Kit.Ball(m, "Topiary", 1.9, L(o, 0, 3.4, 0), P.PlantDark, M.Grass)
	Kit.Ball(m, "TopiaryTop", 1.0, L(o, 0, 4.6, 0), P.Plant, M.Grass)
end

-- Street bench; o faces the way the sitter looks.
function Props.Bench(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "Bench")
	for _, x in { -2.0, 2.0 } do
		Kit.Part(m, "Leg", Vector3.new(0.2, 1.5, 1.4), L(o, x, 0.75, 0), P.Metal, M.Metal)
		Kit.Part(m, "BackLeg", Vector3.new(0.2, 1.6, 0.2), L(o, x, 2.3, 0.62), P.Metal, M.Metal)
	end
	for i = 0, 2 do
		Kit.Part(m, "Slat", Vector3.new(4.6, 0.12, 0.38), L(o, 0, 1.52, -0.45 + i * 0.42), P.Wood, M.Wood, SOLID)
	end
	for i = 0, 1 do
		Kit.Part(m, "BackSlat", Vector3.new(4.6, 0.35, 0.1), L(o, 0, 2.15 + i * 0.55, 0.66) * CFrame.Angles(math.rad(-8), 0, 0), P.Wood, M.Wood)
	end
end

-- Chalkboard A-frame sign; o faces the readers.
function Props.AFrame(parent: Instance, o: CFrame, text: string)
	local m = Kit.Model(parent, "AFrameSign")
	local front = L(o, 0, 1.47, -0.31) * CFrame.Angles(math.rad(12), 0, 0)
	local back = L(o, 0, 1.47, 0.31) * CFrame.Angles(math.rad(-12), 0, 0)
	Kit.Part(m, "Front", Vector3.new(2.0, 3.0, 0.12), front, P.WoodDark, M.Wood, SOLID)
	Kit.Part(m, "Back", Vector3.new(2.0, 3.0, 0.12), back, P.WoodDark, M.Wood, SOLID)
	local chalk = Kit.Part(m, "Chalk", Vector3.new(1.7, 2.5, 0.02), front * CFrame.new(0, 0, -0.07), P.Chalk, M.Slate)
	Kit.Text(chalk, Enum.NormalId.Front, text, { Font = F.Chalk, Color = Color3.fromRGB(240, 240, 230) })
end

function Props.ACUnit(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "ACUnit")
	Kit.Part(m, "Body", Vector3.new(3.2, 1.8, 2.4), L(o, 0, 0.9, 0), Color3.fromRGB(150, 152, 156), M.Metal, SOLID)
	Kit.Cyl(m, "Grille", 0.1, 1.7, L(o, 0, 1.85, 0), P.Metal, M.Metal)
	for i = -1, 1 do
		Kit.Part(m, "Vent", Vector3.new(0.05, 1.2, 1.8), L(o, 1.62, 0.9, 0) * CFrame.new(0, 0, i * 0.01), P.Metal, M.Metal)
		Kit.Part(m, "Louver", Vector3.new(0.06, 0.08, 1.9), L(o, -1.62, 0.5 + (i + 1) * 0.4, 0), P.Metal, M.Metal)
	end
	Kit.Part(m, "Duct", Vector3.new(0.5, 0.5, 1.6), L(o, 0, 0.5, 2.0), Color3.fromRGB(120, 122, 126), M.Metal)
end

function Props.Dumpster(parent: Instance, o: CFrame)
	local m = Kit.Model(parent, "Dumpster")
	Kit.Part(m, "Bin", Vector3.new(6, 3.2, 3), L(o, 0, 1.9, 0), P.Dumpster, M.Metal, SOLID)
	Kit.Part(m, "Lid", Vector3.new(6.2, 0.2, 3.2), L(o, 0, 3.55, 0.05) * CFrame.Angles(math.rad(-4), 0, 0), P.Metal, M.Metal)
	for _, x in { -2.5, 2.5 } do
		for _, z in { -1.1, 1.1 } do
			Kit.Ball(m, "Wheel", 0.6, L(o, x, 0.3, z), P.Metal)
		end
	end
	Kit.Part(m, "Band", Vector3.new(6.05, 0.3, 3.05), L(o, 0, 2.6, 0), P.Metal, M.Metal)
end

return Props
