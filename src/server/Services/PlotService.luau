--!strict
-- Builds the ground, ring road and plots, and hands out one plot per player.
-- Plots sit evenly around a circle (WorldConfig.Ring), each facing the town centre: a plot's local +Z
-- (the shop front) points inward. Everything built on a plot works in plot-local space, so the shop,
-- NPC markers and owner spawn follow the plot's rotation automatically.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ShopConfig = require(Shared.Config.ShopConfig)
local WorldConfig = require(Shared.Config.WorldConfig)
local PartFactory = require(Shared.Utilities.PartFactory)

export type Plot = {
	Id: number,
	Model: Model,
	Base: Part,
	Owner: Player?,
}

local PlotService = {}

local plots: { Plot } = {}
local byPlayer: { [Player]: Plot } = {}

local PLOT_FRONT_Z = ShopConfig.PlotSize.Z / 2
local ring = WorldConfig.Ring

-- Radii (studs from the town centre) shared with WorldService. Ground top is Y = 0.
local plotFront = ring.PlotRadius - PLOT_FRONT_Z
local roadOuter = plotFront - ring.SidewalkWidth
local roadInner = roadOuter - ShopConfig.StreetDepth
PlotService.Layout = table.freeze({
	PlotRadius = ring.PlotRadius,
	PlotFrontRadius = plotFront, -- inner (front) edge of the plots, at the plot centre line
	PlotBackRadius = ring.PlotRadius + PLOT_FRONT_Z,
	RoadOuterRadius = roadOuter,
	RoadInnerRadius = roadInner,
	PlazaRadius = roadInner - ring.SidewalkWidth, -- paved plaza inside the inner sidewalk
	RoadTop = 0.2,
	SidewalkTop = 0.3,
})

-- Flat cylinder (Roblox cylinders run along X, so roll it upright). Top face at topY.
local function disc(parent: Instance, name: string, radius: number, topY: number, thickness: number, color: Color3, material: Enum.Material): BasePart
	local part = PartFactory.Create({
		Parent = parent,
		Name = name,
		Size = Vector3.new(thickness, radius * 2, radius * 2),
		CFrame = CFrame.new(0, topY - thickness / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Color = color,
		Material = material,
		Shape = Enum.PartType.Cylinder,
	})
	return part
end

-- World CFrame of plot `index`'s base centre (Y = half the base height), facing the town centre.
function PlotService.GetPlotCFrame(index: number): CFrame
	local angle = (index - 1) * (2 * math.pi / ShopConfig.PlotCount)
	return CFrame.Angles(0, angle, 0) * CFrame.new(0, ShopConfig.PlotSize.Y / 2, -ring.PlotRadius)
end

function PlotService.Init()
	local count = ShopConfig.PlotCount
	local colors = ShopConfig.Colors
	local layout = PlotService.Layout

	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace

	local groundSize = (WorldConfig.Hills.MaxRadius + 280) * 2 -- covers the forest and the hills' bases
	PartFactory.Create({
		Parent = world,
		Name = "Ground",
		Size = Vector3.new(groundSize, 2, groundSize),
		CFrame = CFrame.new(0, -1, 0),
		Color = colors.Ground,
		Material = Enum.Material.Grass,
	})

	-- Ring road: one asphalt disc out to the road's outer edge; the inner sidewalk and plaza are laid on top
	-- of its middle by WorldService, leaving a ring of road visible.
	disc(world, "Street", layout.RoadOuterRadius, layout.RoadTop, layout.RoadTop, colors.Street, Enum.Material.Asphalt)

	-- Neutral spawn on the plaza's south path; ShopService teleports owners to their plot once it is built.
	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "StreetSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(12, 0.4, 12)
	spawn.CFrame = CFrame.new(0, 0.2, WorldConfig.Plaza.InnerRingRadius + 12)
	spawn.Transparency = 1
	spawn.CanCollide = false
	spawn.Parent = world

	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = workspace

	for i = 1, count do
		local model = Instance.new("Model")
		model.Name = "Plot_" .. i
		model:SetAttribute("PlotId", i)
		model:SetAttribute("OwnerUserId", 0)

		local base = PartFactory.Create({
			Parent = model,
			Name = "Base",
			Size = ShopConfig.PlotSize,
			CFrame = PlotService.GetPlotCFrame(i),
			Color = colors.PlotBase,
			Material = Enum.Material.Concrete,
		}) :: Part
		model.PrimaryPart = base
		model.Parent = plotsFolder

		table.insert(plots, { Id = i, Model = model, Base = base, Owner = nil })
	end
end

function PlotService.Start()
	-- Players.MaxPlayers can only be set in Game Settings; a higher cap means extra players get kicked.
	if Players.MaxPlayers > ShopConfig.PlotCount then
		warn(`[PlotService] Players.MaxPlayers ({Players.MaxPlayers}) > PlotCount ({ShopConfig.PlotCount}); set it to {ShopConfig.PlotCount} in Game Settings.`)
	end
end

-- Assigns the first free plot to the player (or returns their existing one). nil = server full.
function PlotService.Assign(player: Player): Plot?
	local existing = byPlayer[player]
	if existing then
		return existing
	end
	for _, plot in plots do
		if plot.Owner == nil then
			plot.Owner = player
			byPlayer[player] = plot
			plot.Model:SetAttribute("OwnerUserId", player.UserId)
			return plot
		end
	end
	return nil
end

function PlotService.Release(player: Player)
	local plot = byPlayer[player]
	if not plot then
		return
	end
	byPlayer[player] = nil
	plot.Owner = nil
	plot.Model:SetAttribute("OwnerUserId", 0)
end

function PlotService.GetPlot(player: Player): Plot?
	return byPlayer[player]
end

function PlotService.IsOwner(player: Player, plot: Plot): boolean
	return plot.Owner == player
end

-- Where a newly spawned owner is placed: on the plot in front of their shop, facing its door (-Z).
function PlotService.GetSpawnCFrame(plot: Plot): CFrame
	return plot.Base.CFrame * CFrame.new(0, plot.Base.Size.Y / 2 + 4, PLOT_FRONT_Z - 8)
end

-- True when a world position lies inside the plot's footprint (used by building in Phase 3).
function PlotService.ContainsPoint(plot: Plot, position: Vector3): boolean
	local localPos = plot.Base.CFrame:PointToObjectSpace(position)
	local half = plot.Base.Size / 2
	return math.abs(localPos.X) <= half.X and math.abs(localPos.Z) <= half.Z
end

return PlotService
