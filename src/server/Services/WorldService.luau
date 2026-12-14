--!strict
-- Purely cosmetic scenery: sky/lighting, sidewalks and ring-road markings, plot dressing, the central plaza
-- (paths, benches, trees, fountain, equipment shop buildings) and the forest + hills outside the ring.
-- Built from primitives with a fixed random seed (identical every server). No Toolbox assets.
-- Layout radii come from PlotService.Layout (WorldConfig.Ring); plots face the town centre (local +Z inward).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ShopConfig = require(Shared.Config.ShopConfig)
local WorldConfig = require(Shared.Config.WorldConfig)
local PartFactory = require(Shared.Utilities.PartFactory)
local PlotService = require(script.Parent.PlotService)

local WorldService = {}

local palette = WorldConfig.Palette
local rng = Random.new(WorldConfig.Seed)
local layout = PlotService.Layout

local plotCount = ShopConfig.PlotCount
local plotTopY = ShopConfig.PlotSize.Y
local TAU = 2 * math.pi

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

-- Decorative part: anchored, no touch events; optional collision / shadow control.
local function decor(
	parent: Instance,
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material?,
	opts: { collide: boolean?, shadow: boolean?, transparency: number?, shape: Enum.PartType? }?
): any
	local o: any = opts or {}
	local part = PartFactory.Create({
		Parent = parent,
		Name = name,
		Size = size,
		CFrame = cf,
		Color = color,
		Material = material,
		Transparency = o.transparency,
		CanCollide = o.collide,
		Shape = o.shape,
	})
	part.CanTouch = false
	if o.shadow == false then
		part.CastShadow = false
	end
	return part
end

local function folder(parent: Instance, name: string): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Frame on the ground at `radius` from the town centre along `angle`, oriented like a plot there:
-- local +Z points at the centre, local X runs along the circle. Angle 0 is plot 1 (world -Z).
local function radial(angle: number, radius: number, y: number?): CFrame
	return CFrame.Angles(0, angle, 0) * CFrame.new(0, y or 0, -radius)
end

local function ringPoint(angle: number, radius: number): Vector3
	return radial(angle, radius).Position
end

-- Flat upright cylinder centred on the town centre, top face at topY.
local function disc(parent: Instance, name: string, radius: number, topY: number, thickness: number, color: Color3, material: Enum.Material?)
	decor(
		parent,
		name,
		Vector3.new(thickness, radius * 2, radius * 2),
		CFrame.new(0, topY - thickness / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		color,
		material,
		{ shadow = false, shape = Enum.PartType.Cylinder }
	)
end

-- A circle of straight pieces (sidewalk band or painted line) between two radii.
local function ringBand(parent: Instance, name: string, innerRadius: number, outerRadius: number, topY: number, thickness: number, color: Color3, material: Enum.Material?, collide: boolean?)
	local segments = WorldConfig.Ring.Segments
	local length = 2 * outerRadius * math.tan(math.pi / segments) + 0.05 -- no gaps on the outer edge
	local mid = (innerRadius + outerRadius) / 2
	for k = 0, segments - 1 do
		decor(
			parent,
			name,
			Vector3.new(length, thickness, outerRadius - innerRadius),
			radial(k / segments * TAU, mid, topY - thickness / 2),
			color,
			material,
			{ collide = collide, shadow = false }
		)
	end
end

----------------------------------------------------------------------
-- Sky, lighting, clouds
----------------------------------------------------------------------

local function ensure(parent: Instance, className: string, name: string): any
	local existing = parent:FindFirstChildOfClass(className)
	if existing then
		return existing
	end
	local instance: any = Instance.new(className)
	instance.Name = name
	instance.Parent = parent
	return instance
end

local function setupAtmosphere()
	local L = WorldConfig.Lighting
	Lighting.ClockTime = L.ClockTime
	Lighting.Brightness = L.Brightness
	Lighting.ExposureCompensation = L.ExposureCompensation
	Lighting.Ambient = L.Ambient
	Lighting.OutdoorAmbient = L.OutdoorAmbient
	Lighting.ColorShift_Top = L.ColorShiftTop
	Lighting.GlobalShadows = true
	Lighting.GeographicLatitude = 35

	local sky = ensure(Lighting, "Sky", "Sky")
	sky.StarCount = 0
	sky.SunAngularSize = 14
	local textures = WorldConfig.Sky
	-- Only override Roblox's default skybox when the developer supplied their own image ids.
	if textures.Bk ~= "" and textures.Dn ~= "" and textures.Ft ~= "" and textures.Lf ~= "" and textures.Rt ~= "" and textures.Up ~= "" then
		sky.SkyboxBk = textures.Bk
		sky.SkyboxDn = textures.Dn
		sky.SkyboxFt = textures.Ft
		sky.SkyboxLf = textures.Lf
		sky.SkyboxRt = textures.Rt
		sky.SkyboxUp = textures.Up
	end

	local atmosphere = ensure(Lighting, "Atmosphere", "Atmosphere")
	atmosphere.Density = 0.3
	atmosphere.Offset = 0.25
	atmosphere.Color = Color3.fromRGB(199, 215, 235)
	atmosphere.Decay = Color3.fromRGB(106, 112, 125)
	atmosphere.Glare = 0.2
	atmosphere.Haze = 1.4

	local bloom = ensure(Lighting, "BloomEffect", "Bloom")
	bloom.Intensity = 0.25
	bloom.Size = 24
	bloom.Threshold = 1.6

	local sunRays = ensure(Lighting, "SunRaysEffect", "SunRays")
	sunRays.Intensity = 0.06
	sunRays.Spread = 0.6

	local color = ensure(Lighting, "ColorCorrectionEffect", "WarmGrade")
	color.Saturation = 0.12
	color.Contrast = 0.05
	color.TintColor = Color3.fromRGB(255, 248, 238)

	local clouds = ensure(workspace.Terrain, "Clouds", "Clouds")
	clouds.Cover = 0.55
	clouds.Density = 0.6
	clouds.Color = Color3.fromRGB(255, 255, 255)
end

----------------------------------------------------------------------
-- Trees, forest, hills
----------------------------------------------------------------------

local function makeRoundTree(parent: Instance, position: Vector3, scale: number, shadow: boolean)
	local model = Instance.new("Model")
	model.Name = "Tree"
	local trunkH = 6 * scale
	decor(model, "Trunk", Vector3.new(1.4 * scale, trunkH, 1.4 * scale), CFrame.new(position + Vector3.new(0, trunkH / 2, 0)), palette.Trunk, Enum.Material.Wood, { shadow = shadow })

	local leaf = pick(palette.Leaves)
	local top = position + Vector3.new(0, trunkH + 2.5 * scale, 0)
	local d = 9 * scale
	decor(model, "Canopy", Vector3.new(d, d, d), CFrame.new(top), leaf, Enum.Material.Grass, { collide = false, shadow = shadow, shape = Enum.PartType.Ball })
	local d2 = 6 * scale
	decor(model, "CanopyLeft", Vector3.new(d2, d2, d2), CFrame.new(top + Vector3.new(-3 * scale, -1.5 * scale, 1 * scale)), leaf, Enum.Material.Grass, { collide = false, shadow = false, shape = Enum.PartType.Ball })
	decor(model, "CanopyRight", Vector3.new(d2, d2, d2), CFrame.new(top + Vector3.new(3 * scale, -1 * scale, -1 * scale)), leaf, Enum.Material.Grass, { collide = false, shadow = false, shape = Enum.PartType.Ball })
	model.Parent = parent
end

-- Tiered "pine": stacked, shrinking discs on a trunk.
local function makePineTree(parent: Instance, position: Vector3, scale: number, shadow: boolean)
	local model = Instance.new("Model")
	model.Name = "Pine"
	local trunkH = 5 * scale
	decor(model, "Trunk", Vector3.new(1.2 * scale, trunkH, 1.2 * scale), CFrame.new(position + Vector3.new(0, trunkH / 2, 0)), palette.Trunk, Enum.Material.Wood, { shadow = shadow })

	local color = pick(palette.Pine)
	for tier = 1, 4 do
		local diameter = (11 - (tier - 1) * 2.6) * scale
		local height = 3 * scale
		local y = trunkH * 0.6 + (tier - 1) * 2.4 * scale + height / 2
		decor(
			model,
			"Tier" .. tier,
			Vector3.new(height, diameter, diameter),
			CFrame.new(position + Vector3.new(0, y, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			Enum.Material.Grass,
			{ collide = false, shadow = shadow and tier == 1, shape = Enum.PartType.Cylinder }
		)
	end
	model.Parent = parent
end


-- Rows of trees on circles behind the plots, all the way round.
local function buildForest(parent: Instance)
	local cfg = WorldConfig.Forest
	for row = 1, cfg.Rows do
		local radius = layout.PlotBackRadius + cfg.StartGap + (row - 1) * cfg.RowGap
		local count = math.floor(TAU * radius / cfg.Spacing)
		for k = 0, count - 1 do
			local angle = (k + rng:NextNumber(-0.3, 0.3)) / count * TAU
			local position = ringPoint(angle, radius + rng:NextNumber(-5, 5))
			local scale = rng:NextNumber(1.0, 1.7) * (1 + (row - 1) * 0.18) -- farther rows look bigger
			local shadow = row == 1
			if rng:NextNumber() < cfg.PineChance then
				makePineTree(parent, position, scale, shadow)
			else
				makeRoundTree(parent, position, scale, shadow)
			end
		end
	end
end

local function buildHills(parent: Instance)
	local cfg = WorldConfig.Hills
	for i = 1, cfg.Count do
		local angle = (i - 1 + rng:NextNumber(-0.25, 0.25)) / cfg.Count * TAU
		local radius = rng:NextNumber(cfg.MinRadius, cfg.MaxRadius)
		local diameter = rng:NextNumber(cfg.MinDiameter, cfg.MaxDiameter)
		-- Farther hills fade toward a hazy blue, like real distance.
		local nearness = math.clamp((cfg.MaxRadius - radius) / (cfg.MaxRadius - cfg.MinRadius) + rng:NextNumber(-0.2, 0.2), 0, 1)
		local color = palette.HillNear:Lerp(palette.HillFar, 1 - nearness)
		local center = ringPoint(angle, radius)
		decor(
			parent,
			"Hill",
			Vector3.new(diameter, diameter, diameter),
			CFrame.new(center.X, -diameter * 0.18, center.Z),
			color,
			Enum.Material.Grass,
			{ collide = false, shadow = false, shape = Enum.PartType.Ball }
		)
	end
end

----------------------------------------------------------------------
-- Ring road: sidewalks, lane markings, crossings
----------------------------------------------------------------------

local function buildStreetDetails(parent: Instance)
	local inner, outer = layout.RoadInnerRadius, layout.RoadOuterRadius
	local sidewalkTop = layout.SidewalkTop
	local paintY = layout.RoadTop + 0.025

	-- Outer sidewalk (plot side). It runs a little under the plot bases so the straight plot fronts
	-- meet it without grass gaps.
	ringBand(parent, "SidewalkOuter", outer - 0.5, layout.PlotFrontRadius + 5, sidewalkTop, sidewalkTop, palette.Sidewalk, Enum.Material.Concrete)

	-- Inner sidewalk + plaza paving are discs laid over the middle of the road disc.
	disc(parent, "SidewalkInner", inner, sidewalkTop, sidewalkTop, palette.Sidewalk, Enum.Material.Concrete)
	disc(parent, "PlazaPaving", layout.PlazaRadius, sidewalkTop + 0.05, sidewalkTop + 0.05, palette.Plaza, Enum.Material.Pavement)

	-- Lane markings: dashed centre line + solid edge lines.
	local mid = (inner + outer) / 2
	local dashes = math.floor(TAU * mid / WorldConfig.Ring.LaneDashSpacing)
	local plaza = WorldConfig.Plaza
	local pathStep = TAU / plaza.PathCount
	local crossingHalfAngle = (plaza.PathWidth / 2 + 4) / mid
	for k = 0, dashes - 1 do
		local angle = k / dashes * TAU
		local fromPath = math.abs((angle + pathStep / 2) % pathStep - pathStep / 2)
		if fromPath < crossingHalfAngle then
			continue -- leave room for the zebra crossing
		end
		decor(parent, "LaneDash", Vector3.new(7, 0.05, 0.5), radial(angle, mid, paintY), palette.LaneLine, nil, { collide = false, shadow = false })
	end
	ringBand(parent, "EdgeLine", outer - 1.7, outer - 1.3, paintY, 0.05, palette.LaneLine, nil, false)
	ringBand(parent, "EdgeLine", inner + 1.3, inner + 1.7, paintY, 0.05, palette.LaneLine, nil, false)

	-- Zebra crossings where the plaza paths meet the road.
	for p = 0, plaza.PathCount - 1 do
		local angle = p / plaza.PathCount * TAU
		for offset = -plaza.PathWidth / 2, plaza.PathWidth / 2, 2 do
			decor(parent, "Crossing", Vector3.new(1.1, 0.05, outer - inner - 4), radial(angle, mid, paintY + 0.01) * CFrame.new(offset, 0, 0), palette.Sidewalk, nil, { collide = false, shadow = false })
		end
	end
end

-- Street lamp standing on the surface at `cf`; its arm reaches over local +Z.
local function buildLamp(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "StreetLamp"
	decor(model, "Base", Vector3.new(1.6, 1, 1.6), cf * CFrame.new(0, 0.5, 0), palette.LampPole, Enum.Material.Metal, { shadow = false })
	decor(model, "Pole", Vector3.new(0.6, 13, 0.6), cf * CFrame.new(0, 6.6, 0), palette.LampPole, Enum.Material.Metal, { shadow = false })
	decor(model, "Arm", Vector3.new(0.4, 0.4, 3.2), cf * CFrame.new(0, 13, 1.4), palette.LampPole, Enum.Material.Metal, { collide = false, shadow = false })
	local head = decor(model, "Lamp", Vector3.new(1.6, 0.6, 2), cf * CFrame.new(0, 12.7, 3), palette.LampLight, Enum.Material.Neon, { collide = false, shadow = false })
	local light = Instance.new("PointLight")
	light.Color = palette.LampLight
	light.Brightness = 0.8
	light.Range = 24
	light.Shadows = false
	light.Parent = head
	model.Parent = parent
end

-- Flower bed centred at `cf`, long along local X.
local function buildFlowerBed(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "FlowerBed"
	decor(model, "Soil", Vector3.new(10, 0.6, 2.6), cf, palette.Soil, Enum.Material.Ground, { shadow = false })
	for i = 1, 7 do
		local isBush = i % 3 == 0
		local d = if isBush then 1.6 else 0.9
		local color = if isBush then palette.Hedge else pick(palette.Flowers)
		local offset = CFrame.new(rng:NextNumber(-4.4, 4.4), 0.55 + d / 2, rng:NextNumber(-0.9, 0.9))
		decor(model, if isBush then "Bush" else "Flower", Vector3.new(d, d, d), cf * offset, color, Enum.Material.Grass, { collide = false, shadow = false, shape = Enum.PartType.Ball })
	end
	model.Parent = parent
end

-- Hedges, flower beds, trees and lamps around each plot.
local function buildPlotDressing(parent: Instance)
	local plotSize = ShopConfig.PlotSize
	local step = TAU / plotCount
	for i = 1, plotCount do
		local plotCF = PlotService.GetPlotCFrame(i)
		-- Back hedge for privacy / a tidy edge.
		decor(parent, "BackHedge", Vector3.new(plotSize.X, 3, 2), plotCF * CFrame.new(0, 1.3, -plotSize.Z / 2 - 1), palette.Hedge, Enum.Material.Grass, { shadow = false })
		-- Flower beds flanking the shop entrance.
		for _, side in { -1, 1 } do
			buildFlowerBed(parent, plotCF * CFrame.new(side * 16, plotTopY / 2 + 0.3, 13.5))
		end

		-- In the wedge between this plot and the next: a radial hedge, a tree by the sidewalk and a lamp.
		local gap = (i - 0.5) * step
		local hedgeStart = layout.PlotFrontRadius + 12
		local hedgeLength = layout.PlotBackRadius - hedgeStart
		decor(parent, "SideHedge", Vector3.new(3, 3, hedgeLength), radial(gap, hedgeStart + hedgeLength / 2, 1.5), palette.Hedge, Enum.Material.Grass, { shadow = false })
		makeRoundTree(parent, ringPoint(gap, layout.PlotFrontRadius + 4), 0.85, true)
		buildLamp(parent, radial(gap, layout.RoadOuterRadius + 2.5, layout.SidewalkTop))
		-- Inner-sidewalk lamp facing each shop across the road (arm reaches outward).
		buildLamp(parent, radial((i - 1) * step, layout.RoadInnerRadius - 2.5, layout.SidewalkTop) * CFrame.Angles(0, math.pi, 0))
	end
end

----------------------------------------------------------------------
-- Central plaza
----------------------------------------------------------------------

-- Plain wooden bench (not a Seat) at `cf`, sitters would face local -Z.
local function buildBench(parent: Instance, cf: CFrame)
	local model = Instance.new("Model")
	model.Name = "Bench"
	decor(model, "Seat", Vector3.new(5, 0.4, 1.6), cf * CFrame.new(0, 1.6, 0), palette.BenchWood, Enum.Material.Wood, { shadow = false })
	decor(model, "Back", Vector3.new(5, 1.4, 0.3), cf * CFrame.new(0, 2.6, 0.75) * CFrame.Angles(math.rad(-10), 0, 0), palette.BenchWood, Enum.Material.Wood, { shadow = false })
	for _, side in { -1, 1 } do
		decor(model, "Leg", Vector3.new(0.3, 1.5, 1.4), cf * CFrame.new(side * 2.1, 0.75, 0), palette.LampPole, Enum.Material.Metal, { shadow = false })
	end
	model.Parent = parent
end

-- Small storefront; its door, windows, awning and sign face local -Z.
local function buildStorefront(parent: Instance, name: string, cf: CFrame, size: Vector3)
	local width, height, depth = size.X, size.Y, size.Z
	local model = Instance.new("Model")
	model.Name = "EquipmentShop"
	model:SetAttribute("EquipmentShop", name) -- hook for the future equipment shop code

	local bodyColor = pick(palette.Storefronts)
	decor(model, "Body", size, cf * CFrame.new(0, height / 2, 0), bodyColor, Enum.Material.Brick, { shadow = true })
	decor(model, "Roof", Vector3.new(width + 1, 1, depth + 1), cf * CFrame.new(0, height + 0.5, 0), bodyColor:Lerp(Color3.new(0, 0, 0), 0.35), Enum.Material.Slate, { shadow = false })

	local face = cf * CFrame.new(0, 0, -depth / 2 - 0.15)
	for _, side in { -1, 1 } do
		decor(model, "Window", Vector3.new(width * 0.26, 5, 0.3), face * CFrame.new(side * width * 0.3, 6, 0), palette.Window, Enum.Material.Glass, { collide = false, shadow = false, transparency = 0.25 })
	end
	decor(model, "Door", Vector3.new(4, 8, 0.3), face * CFrame.new(0, 4, 0), palette.Door, Enum.Material.Wood, { collide = false, shadow = false })
	decor(model, "Awning", Vector3.new(width * 0.9, 0.5, 4.5), face * CFrame.new(0, 9.8, -2.2), pick(palette.Awnings), Enum.Material.Fabric, { collide = false, shadow = false })
	local sign = decor(model, "Sign", Vector3.new(width * 0.8, 2.2, 0.4), face * CFrame.new(0, 12.6, -0.1), palette.SignBoard, nil, { collide = false, shadow = false })
	PartFactory.AddSignText(sign, Enum.NormalId.Front, name, palette.SignText)
	model.Parent = parent
end

local function buildPlaza(parent: Instance)
	local cfg = WorldConfig.Plaza
	local pathTop = layout.SidewalkTop + 0.1
	local ringOuter = cfg.InnerRingRadius + cfg.PathWidth / 2

	-- Circular path around the centre, then the monument lawn inside it.
	disc(parent, "RingPath", ringOuter, pathTop, pathTop, palette.Path, Enum.Material.Cobblestone)
	disc(parent, "CentreLawn", ringOuter - cfg.PathWidth, pathTop + 0.05, pathTop + 0.05, ShopConfig.Colors.Ground, Enum.Material.Grass)

	-- Straight paths from the inner sidewalk to the ring path, with benches either side.
	local pathLength = layout.PlazaRadius - ringOuter + 0.5
	for p = 0, cfg.PathCount - 1 do
		local angle = p / cfg.PathCount * TAU
		decor(parent, "Path", Vector3.new(cfg.PathWidth, pathTop, pathLength), radial(angle, ringOuter + pathLength / 2 - 0.5, pathTop / 2), palette.Path, Enum.Material.Cobblestone, { shadow = false })
		for _, radius in { ringOuter + 10, layout.PlazaRadius - 12 } do
			for _, side in { -1, 1 } do
				-- Benches sit beside the path and face it.
				buildBench(parent, radial(angle, radius, pathTop) * CFrame.new(side * (cfg.PathWidth / 2 + 2), 0, 0) * CFrame.Angles(0, side * math.pi / 2, 0))
			end
		end
	end

	-- Fountain with the welcome pillar in the middle.
	local base = pathTop + 0.05
	disc(parent, "FountainRim", 8, base + 1.2, 1.2, palette.Sidewalk, Enum.Material.Marble)
	disc(parent, "FountainWater", 7.2, base + 1.25, 0.2, palette.Water, Enum.Material.Glass)
	decor(parent, "Column", Vector3.new(2, 7, 2), CFrame.new(0, base + 4.5, 0), palette.Sidewalk, Enum.Material.Marble, { shadow = false })
	local pillar = decor(parent, "WelcomeSign", Vector3.new(6, 3, 6), CFrame.new(0, base + 9.5, 0), palette.SignBoard, Enum.Material.Marble)
	for _, face in { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right } do
		PartFactory.AddSignText(pillar, face, WorldConfig.WelcomeText, palette.SignText)
	end
	decor(parent, "PillarCap", Vector3.new(6.6, 0.8, 6.6), CFrame.new(0, base + 11.4, 0), palette.SignText, Enum.Material.Metal, { shadow = false })

	-- Equipment shop buildings between the paths, storefronts facing the ring road.
	local shops = WorldConfig.EquipmentShops
	local between = TAU / cfg.PathCount
	for k, name in shops do
		local angle = (k - 0.5) * between
		buildStorefront(parent, name, radial(angle, cfg.ShopRadius, layout.SidewalkTop + 0.05), cfg.ShopSize)
	end

	-- Trees on the plaza edge and flower beds around the ring path, both between paths and shops.
	for k = 0, cfg.PathCount * 2 - 1 do
		local angle = (k + 0.5) * between / 2
		makeRoundTree(parent, ringPoint(angle, cfg.TreeRadius) + Vector3.new(0, pathTop, 0), 0.9, true)
	end
	for k = 0, cfg.PathCount - 1 do
		local angle = (k + 0.5) * between
		buildFlowerBed(parent, radial(angle, ringOuter + 3, pathTop + 0.3))
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

-- The default Baseplate template sits at the same height as our ground (z-fighting) and its
-- SpawnLocation would drop players on top of a plot, so remove both.
local function removeTemplateClutter()
	local baseplate = workspace:FindFirstChild("Baseplate")
	if baseplate and baseplate:IsA("BasePart") then
		baseplate:Destroy()
	end
	local templateSpawn = workspace:FindFirstChild("SpawnLocation")
	if templateSpawn and templateSpawn:IsA("SpawnLocation") then
		templateSpawn:Destroy()
	end
end

function WorldService.Init()
	removeTemplateClutter()
	setupAtmosphere()

	local world = workspace:FindFirstChild("World") or Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace

	local scenery = folder(world, "Scenery")
	buildHills(folder(scenery, "Hills"))
	buildForest(folder(scenery, "Forest"))
	buildStreetDetails(folder(scenery, "Street"))
	buildPlotDressing(folder(scenery, "PlotDressing"))
	buildPlaza(folder(scenery, "Plaza"))
end

function WorldService.Start() end

return WorldService
