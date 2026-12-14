--!strict
-- Builds the street + plots and hands out one plot per player.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ShopConfig = require(Shared.Config.ShopConfig)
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

function PlotService.Init()
	local count = ShopConfig.PlotCount
	local pitch = ShopConfig.PlotSize.X + ShopConfig.PlotGap
	local rowWidth = count * pitch
	local colors = ShopConfig.Colors

	local world = Instance.new("Folder")
	world.Name = "World"
	world.Parent = workspace

	PartFactory.Create({
		Parent = world,
		Name = "Ground",
		Size = Vector3.new(rowWidth + 1000, 2, 760), -- large enough for the forest and hills behind the plots
		CFrame = CFrame.new(0, -1, -20),
		Color = colors.Ground,
		Material = Enum.Material.Grass,
	})

	local streetZ = PLOT_FRONT_Z + 6 + ShopConfig.StreetDepth / 2
	PartFactory.Create({
		Parent = world,
		Name = "Street",
		Size = Vector3.new(rowWidth + 160, 0.2, ShopConfig.StreetDepth),
		CFrame = CFrame.new(0, 0.1, streetZ),
		Color = colors.Street,
		Material = Enum.Material.Asphalt,
	})

	local spawn = Instance.new("SpawnLocation")
	spawn.Name = "StreetSpawn"
	spawn.Anchored = true
	spawn.Neutral = true
	spawn.Duration = 0
	spawn.Size = Vector3.new(12, 0.4, 12)
	spawn.CFrame = CFrame.new(0, 0.4, streetZ)
	spawn.Color = colors.Street
	spawn.Transparency = 1
	spawn.Parent = world

	local plotsFolder = Instance.new("Folder")
	plotsFolder.Name = "Plots"
	plotsFolder.Parent = workspace

	for i = 1, count do
		local x = (i - (count + 1) / 2) * pitch
		local model = Instance.new("Model")
		model.Name = "Plot_" .. i
		model:SetAttribute("PlotId", i)
		model:SetAttribute("OwnerUserId", 0)

		local base = PartFactory.Create({
			Parent = model,
			Name = "Base",
			Size = ShopConfig.PlotSize,
			CFrame = CFrame.new(x, ShopConfig.PlotSize.Y / 2, 0),
			Color = colors.PlotBase,
			Material = Enum.Material.Concrete,
		}) :: Part
		model.PrimaryPart = base
		model.Parent = plotsFolder

		table.insert(plots, { Id = i, Model = model, Base = base, Owner = nil })
	end
end

function PlotService.Start() end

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

-- Where a newly spawned owner is placed: street-side, in front of their shop and facing its door (-Z).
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
