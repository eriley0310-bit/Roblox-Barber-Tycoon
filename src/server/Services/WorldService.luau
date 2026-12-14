--!strict
-- Purely cosmetic scenery: sky/lighting, forest + hills backdrop, street details, neighbouring storefronts.
-- Built from primitives with a fixed random seed (identical every server). No Toolbox assets.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ShopConfig = require(Shared.Config.ShopConfig)
local WorldConfig = require(Shared.Config.WorldConfig)
local PartFactory = require(Shared.Utilities.PartFactory)

local WorldService = {}

local palette = WorldConfig.Palette
local rng = Random.new(WorldConfig.Seed)

-- Layout values shared with PlotService (same formulas).
local plotCount = ShopConfig.PlotCount
local pitch = ShopConfig.PlotSize.X + ShopConfig.PlotGap
local rowWidth = plotCount * pitch
local plotFrontZ = ShopConfig.PlotSize.Z / 2
local streetZ = plotFrontZ + 6 + ShopConfig.StreetDepth / 2
local streetHalfWidth = (rowWidth + 160) / 2
local plotTopY = ShopConfig.PlotSize.Y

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

local function plotCenterX(index: number): number
	return (index - (plotCount + 1) / 2) * pitch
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

local function buildForest(parent: Instance)
	local cfg = WorldConfig.Forest
	local halfWidth = rowWidth / 2 + cfg.SideMargin
	for row = 1, cfg.Rows do
		local z = cfg.StartZ - (row - 1) * cfg.RowGap
		local x = -halfWidth
		while x < halfWidth do
			local position = Vector3.new(x + rng:NextNumber(-4, 4), 0, z + rng:NextNumber(-5, 5))
			local scale = rng:NextNumber(1.0, 1.7) * (1 + (row - 1) * 0.18) -- farther rows look bigger
			local shadow = row == 1
			if rng:NextNumber() < cfg.PineChance then
				makePineTree(parent, position, scale, shadow)
			else
				makeRoundTree(parent, position, scale, shadow)
			end
			x += cfg.Spacing * rng:NextNumber(0.8, 1.3)
		end
	end
end

local function buildHills(parent: Instance)
	local cfg = WorldConfig.Hills
	local halfWidth = rowWidth / 2 + WorldConfig.Forest.SideMargin + 120
	for i = 1, cfg.Count do
		local t = (i - 0.5) / cfg.Count
		local x = -halfWidth + t * halfWidth * 2 + rng:NextNumber(-30, 30)
		local diameter = rng:NextNumber(cfg.MinDiameter, cfg.MaxDiameter)
		local z = rng:NextNumber(cfg.MinZ, cfg.MaxZ)
		-- Farther hills fade toward a hazy blue, like real distance.
		local distance = math.clamp((cfg.MinZ - z) / (cfg.MinZ - cfg.MaxZ) + rng:NextNumber(-0.2, 0.2), 0, 1)
		local color = palette.HillNear:Lerp(palette.HillFar, 1 - distance)
		decor(
			parent,
			"Hill",
			Vector3.new(diameter, diameter, diameter),
			CFrame.new(x, -diameter * 0.18, z),
			color,
			Enum.Material.Grass,
			{ collide = false, shadow = false, shape = Enum.PartType.Ball }
		)
	end
end

----------------------------------------------------------------------
-- Street details
----------------------------------------------------------------------

local function buildStreetDetails(parent: Instance)
	local span = streetHalfWidth

	-- Sidewalks on both sides of the street.
	decor(parent, "SidewalkPlots", Vector3.new(span * 2, 0.4, 6), CFrame.new(0, 0.2, plotFrontZ + 3), palette.Sidewalk, Enum.Material.Concrete, { shadow = false })
	decor(parent, "SidewalkFar", Vector3.new(span * 2, 0.4, 6), CFrame.new(0, 0.2, streetZ + ShopConfig.StreetDepth / 2 + 3), palette.Sidewalk, Enum.Material.Concrete, { shadow = false })

	-- Lane markings: dashed centre line + solid edge lines.
	local x = -span + 8
	while x < span do
		decor(parent, "LaneDash", Vector3.new(7, 0.05, 0.5), CFrame.new(x, 0.225, streetZ), palette.LaneLine, nil, { collide = false, shadow = false })
		x += 16
	end
	for _, side in { -1, 1 } do
		decor(parent, "EdgeLine", Vector3.new(span * 2, 0.05, 0.4), CFrame.new(0, 0.225, streetZ + side * (ShopConfig.StreetDepth / 2 - 1.5)), palette.LaneLine, nil, { collide = false, shadow = false })
	end
end

local function buildLamp(parent: Instance, x: number, z: number)
	local model = Instance.new("Model")
	model.Name = "StreetLamp"
	decor(model, "Base", Vector3.new(1.6, 1, 1.6), CFrame.new(x, 0.9, z), palette.LampPole, Enum.Material.Metal, { shadow = false })
	decor(model, "Pole", Vector3.new(0.6, 13, 0.6), CFrame.new(x, 7, z), palette.LampPole, Enum.Material.Metal, { shadow = false })
	decor(model, "Arm", Vector3.new(0.4, 0.4, 3.2), CFrame.new(x, 13.4, z + 1.4), palette.LampPole, Enum.Material.Metal, { collide = false, shadow = false })
	local head = decor(model, "Lamp", Vector3.new(1.6, 0.6, 2), CFrame.new(x, 13.1, z + 3), palette.LampLight, Enum.Material.Neon, { collide = false, shadow = false })
	local light = Instance.new("PointLight")
	light.Color = palette.LampLight
	light.Brightness = 0.8
	light.Range = 24
	light.Shadows = false
	light.Parent = head
	model.Parent = parent
end

local function buildFlowerBed(parent: Instance, center: Vector3)
	local model = Instance.new("Model")
	model.Name = "FlowerBed"
	decor(model, "Soil", Vector3.new(10, 0.6, 2.6), CFrame.new(center), palette.Soil, Enum.Material.Ground, { shadow = false })
	for i = 1, 7 do
		local offset = Vector3.new(rng:NextNumber(-4.4, 4.4), 0.55, rng:NextNumber(-0.9, 0.9))
		local isBush = i % 3 == 0
		local d = if isBush then 1.6 else 0.9
		local color = if isBush then palette.Hedge else pick(palette.Flowers)
		decor(model, if isBush then "Bush" else "Flower", Vector3.new(d, d, d), CFrame.new(center + offset + Vector3.new(0, d / 2, 0)), color, Enum.Material.Grass, { collide = false, shadow = false, shape = Enum.PartType.Ball })
	end
	model.Parent = parent
end

-- Hedges, flower beds and street trees that frame each plot.
local function buildPlotDressing(parent: Instance)
	local plotDepth = ShopConfig.PlotSize.Z
	for i = 1, plotCount do
		local cx = plotCenterX(i)
		-- Back hedge for privacy / a tidy edge.
		decor(parent, "BackHedge", Vector3.new(ShopConfig.PlotSize.X, 3, 2), CFrame.new(cx, 1.5, -plotDepth / 2 - 1), palette.Hedge, Enum.Material.Grass, { shadow = false })
		-- Flower beds flanking the shop entrance.
		for _, side in { -1, 1 } do
			buildFlowerBed(parent, Vector3.new(cx + side * 16, plotTopY + 0.3, 13.5))
		end
	end

	-- Between-plot hedges, small street trees and (every other gap) lamps.
	for k = 0, plotCount do
		local gx = (k - plotCount / 2) * pitch
		if k > 0 and k < plotCount then
			decor(parent, "SideHedge", Vector3.new(ShopConfig.PlotGap - 2, 3, plotDepth - 14), CFrame.new(gx, 1.5, -2), palette.Hedge, Enum.Material.Grass, { shadow = false })
		end
		makeRoundTree(parent, Vector3.new(gx, 0, plotFrontZ - 6), 0.85, true)
		if k % 2 == 0 then
			buildLamp(parent, gx, plotFrontZ + 5)
		end
	end
end

----------------------------------------------------------------------
-- Neighbouring storefronts + welcome sign
----------------------------------------------------------------------

local function buildNeighbors(parent: Instance)
	local frontZ = streetZ + ShopConfig.StreetDepth / 2 + 6 -- far-side building line (after sidewalk)
	local x = -rowWidth / 2 - 20
	local index = 0
	while x < rowWidth / 2 + 20 do
		index += 1
		local width = rng:NextNumber(26, 44)
		local height = rng:NextNumber(15, 24)
		local depth = 30
		local cx = x + width / 2
		local model = Instance.new("Model")
		model.Name = "Neighbor" .. index

		local bodyColor = pick(palette.Storefronts)
		decor(model, "Body", Vector3.new(width, height, depth), CFrame.new(cx, height / 2, frontZ + depth / 2), bodyColor, Enum.Material.Brick, { shadow = true })
		decor(model, "Roof", Vector3.new(width + 1, 1, depth + 1), CFrame.new(cx, height + 0.5, frontZ + depth / 2), bodyColor:Lerp(Color3.new(0, 0, 0), 0.35), Enum.Material.Slate, { shadow = false })

		-- Features sit just in front of the street-facing (-Z) wall.
		local faceZ = frontZ - 0.15
		for _, side in { -1, 1 } do
			decor(model, "Window", Vector3.new(width * 0.26, 5, 0.3), CFrame.new(cx + side * width * 0.3, 6, faceZ), palette.Window, Enum.Material.Glass, { collide = false, shadow = false, transparency = 0.25 })
		end
		decor(model, "Door", Vector3.new(4, 8, 0.3), CFrame.new(cx, 4, faceZ), palette.Door, Enum.Material.Wood, { collide = false, shadow = false })
		decor(model, "Awning", Vector3.new(width * 0.9, 0.5, 4.5), CFrame.new(cx, 9.8, faceZ - 2.2), pick(palette.Awnings), Enum.Material.Fabric, { collide = false, shadow = false })

		local sign = decor(model, "Sign", Vector3.new(width * 0.62, 2.2, 0.4), CFrame.new(cx, 12.6, faceZ - 0.1), palette.SignBoard, nil, { collide = false, shadow = false })
		local names = WorldConfig.NeighborNames
		PartFactory.AddSignText(sign, Enum.NormalId.Front, names[(index - 1) % #names + 1], palette.SignText)

		model.Parent = parent
		x += width + rng:NextNumber(2, 6)
	end

	-- Welcome sign on the far sidewalk, facing the street.
	local signZ = streetZ + ShopConfig.StreetDepth / 2 + 3
	local welcome = Instance.new("Model")
	welcome.Name = "WelcomeSign"
	for _, side in { -1, 1 } do
		decor(welcome, "Post", Vector3.new(0.8, 8, 0.8), CFrame.new(side * 10, 4, signZ), palette.Door, Enum.Material.Wood, { shadow = false })
	end
	local board = decor(welcome, "Board", Vector3.new(22, 4, 0.6), CFrame.new(0, 7, signZ), palette.SignBoard, Enum.Material.Wood, { shadow = false })
	PartFactory.AddSignText(board, Enum.NormalId.Front, WorldConfig.WelcomeText, palette.SignText)
	welcome.Parent = parent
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
	buildNeighbors(folder(scenery, "Neighbors"))
end

function WorldService.Start() end

return WorldService
