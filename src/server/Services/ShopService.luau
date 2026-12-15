--!strict
-- Owns each player's physical shop: generation, ownership checks, open/close state and HUD snapshots.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local NetworkConfig = require(Shared.Config.NetworkConfig)
local RankConfig = require(Shared.Config.RankConfig)
local ServiceConfig = require(Shared.Config.ServiceConfig)
local ShopStyleConfig = require(Shared.Config.ShopStyleConfig)
local Theme = require(Shared.Constants.Theme)
local Network = require(Shared.Network.Network)
local Types = require(Shared.Types.Types)
local Format = require(Shared.Utilities.Format)
local FurnitureMath = require(Shared.Utilities.FurnitureMath)
local RateLimiter = require(script.Parent.RateLimiter)
local Signal = require(Shared.Utilities.Signal)

local ShopBuilder = require(script.Parent.Parent.Builders.ShopBuilder)
local ShopProps = require(script.Parent.Parent.Builders.ShopProps)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local PlotService = require(script.Parent.PlotService)

-- World-space navigation anchors for NPCs (see ShopConfig.Markers).
export type ShopMarkers = ShopBuilder.ShopMarkers

type ShopRuntime = {
	Owner: Player,
	Plot: PlotService.Plot,
	Model: Model,
	Open: boolean,
	CustomersInShop: number,
	OpenSign: BasePart,
	OpenLabel: TextLabel,
	Prompt: ProximityPrompt,
	Markers: ShopMarkers,
	Connections: { RBXScriptConnection },
}

local ShopService = {}

-- Fired as (player: Player, isOpen: boolean). CustomerService listens to this.
ShopService.OpenChanged = Signal.new()
-- Fired as (player: Player, shopModel: Model) once a shop is built and registered.
ShopService.ShopReady = Signal.new()
-- Fired as (player: Player, shopModel: Model) right before a shop is destroyed. Handlers must not yield.
ShopService.ShopRemoving = Signal.new()

local shops: { [Player]: ShopRuntime } = {}

----------------------------------------------------------------------
-- Notifications / state replication
----------------------------------------------------------------------

local function notify(player: Player, text: string, kind: string)
	Network.Event("Notify"):FireClient(player, text, kind)
end

local function buildState(player: Player): Types.HudState?
	local data = DataService.GetData(player)
	local runtime = shops[player]
	local daily = EconomyService.GetDaily(player)
	if not data or not runtime or not daily then
		return nil
	end
	local rank = RankConfig.Ranks[data.RankIndex] or RankConfig.Ranks[1]
	return {
		Cash = data.Cash,
		Reputation = data.Reputation,
		RankName = rank.Name,
		ShopOpen = runtime.Open,
		CustomersInShop = runtime.CustomersInShop,
		DailyRevenue = daily.Revenue,
		DailyExpenses = daily.Expenses,
	}
end

function ShopService.PushState(player: Player)
	local state = buildState(player)
	if state then
		Network.Event("StateUpdated"):FireClient(player, state)
	end
end

----------------------------------------------------------------------
-- Shop generation (procedural, see server/Builders)
----------------------------------------------------------------------

-- Price list rows for the in-shop menu board, from the owner's saved services and prices.
local function menuRows(player: Player): { ShopProps.MenuRow }
	local rows: { ShopProps.MenuRow } = {}
	local data = DataService.GetData(player)
	if not data then
		return rows
	end
	for _, serviceId in data.UnlockedServices do
		local service = ServiceConfig.ById[serviceId]
		if service then
			local price = data.ServicePrices[serviceId] or service.BasePrice
			table.insert(rows, { Name = service.Name, Price = Format.Money(price) })
		end
	end
	return rows
end

local function buildShop(player: Player, plot: PlotService.Plot): ShopRuntime
	-- The saved furniture layout, cleaned (bad entries dropped, defaults for a never-edited shop) and kept that way.
	local data = DataService.GetData(player)
	local layout = FurnitureMath.Sanitize(if data then data.FurniturePlacements else nil)
	if data then
		data.FurniturePlacements = layout
	end
	local built = ShopBuilder.Build(player, plot, menuRows(player), layout)
	return {
		Owner = player,
		Plot = plot,
		Model = built.Model,
		Open = false,
		CustomersInShop = 0,
		OpenSign = built.OpenSign,
		OpenLabel = built.OpenLabel,
		Prompt = built.Prompt,
		Markers = built.Markers,
		Connections = {},
	}
end
local function applyOpenVisuals(runtime: ShopRuntime)
	local open = runtime.Open
	runtime.OpenSign.Color = if open then Theme.Colors.Success else ShopStyleConfig.Palette.AwningA
	runtime.OpenLabel.Text = if open then "OPEN" else "CLOSED"
	runtime.Prompt.ActionText = if open then "Close Shop" else "Open Shop"
	runtime.Model:SetAttribute("ShopOpen", open)
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function ShopService.IsOpen(player: Player): boolean
	local runtime = shops[player]
	return runtime ~= nil and runtime.Open
end

function ShopService.GetShopModel(player: Player): Model?
	local runtime = shops[player]
	return if runtime then runtime.Model else nil
end

-- Navigation anchors. The reception spot follows the welcome desk, which build mode can move.
function ShopService.GetMarkers(player: Player): ShopMarkers?
	local runtime = shops[player]
	if not runtime then
		return nil
	end
	local furniture = runtime.Model:FindFirstChild("Furniture")
	if furniture then
		for _, item in furniture:GetChildren() do
			local spot = if item:GetAttribute("Item") == "ReceptionDesk" then item:FindFirstChild("ReceptionSpot") else nil
			if spot and spot:IsA("BasePart") then
				runtime.Markers.ReceptionSpot = spot.CFrame
				break
			end
		end
	end
	return runtime.Markers
end

-- Players whose shop is currently built (loaded owners).
function ShopService.GetOwners(): { Player }
	local owners: { Player } = {}
	for player in shops do
		table.insert(owners, player)
	end
	return owners
end

-- True only if `shopModel` is a shop currently registered to `player`.
function ShopService.OwnsShop(player: Player, shopModel: Instance): boolean
	local runtime = shops[player]
	return runtime ~= nil and runtime.Model == shopModel and shopModel:GetAttribute("OwnerUserId") == player.UserId
end

-- Closing stops NEW customers (CustomerService checks IsOpen); existing customers finish.
function ShopService.SetOpen(player: Player, open: boolean): boolean
	local runtime = shops[player]
	if not runtime then
		return false
	end
	if runtime.Open == open then
		return true
	end
	runtime.Open = open
	applyOpenVisuals(runtime)
	ShopService.OpenChanged:Fire(player, open)
	ShopService.PushState(player)
	if open then
		notify(player, "Your shop is now open for business!", "success")
	else
		notify(player, "Shop closed. Current customers will finish their appointments.", "info")
	end
	return true
end

function ShopService.GetCustomerCount(player: Player): number
	local runtime = shops[player]
	return if runtime then runtime.CustomersInShop else 0
end

-- Hook for CustomerService (Phase 2): keeps the HUD customer count server-authoritative.
function ShopService.SetCustomerCount(player: Player, count: number)
	local runtime = shops[player]
	if runtime and type(count) == "number" and count >= 0 then
		runtime.CustomersInShop = math.floor(count)
		ShopService.PushState(player)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function teleportToPlot(player: Player, plot: PlotService.Plot, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10)
	if root and character.Parent and shops[player] then
		character:PivotTo(PlotService.GetSpawnCFrame(plot))
	end
end

local function onProfileLoaded(player: Player, _data: Types.PlayerData)
	if shops[player] then
		return
	end
	local plot = PlotService.Assign(player)
	if not plot then
		player:Kick("All barber shop plots are taken on this server. Please join another server.")
		return
	end

	local runtime = buildShop(player, plot)
	shops[player] = runtime
	applyOpenVisuals(runtime)

	table.insert(runtime.Connections, runtime.Prompt.Triggered:Connect(function(triggeringPlayer: Player)
		if triggeringPlayer ~= runtime.Owner then
			notify(triggeringPlayer, "Only the shop owner can do that.", "error")
			return
		end
		local limit = NetworkConfig.RateLimits.ToggleShopPrompt
		if not RateLimiter.Allow(triggeringPlayer, "ToggleShopPrompt", limit.Max, limit.Window) then
			return
		end
		ShopService.SetOpen(triggeringPlayer, not runtime.Open)
	end))

	table.insert(runtime.Connections, player.CharacterAdded:Connect(function(character)
		teleportToPlot(player, plot, character)
	end))
	if player.Character then
		task.spawn(teleportToPlot, player, plot, player.Character)
	end

	ShopService.ShopReady:Fire(player, runtime.Model)
	ShopService.PushState(player)
end

local function onProfileReleasing(player: Player)
	local runtime = shops[player]
	if not runtime then
		return
	end
	-- Let dependants (stations, customers, haircut sessions) clean up while the model still exists.
	ShopService.ShopRemoving:Fire(player, runtime.Model)
	shops[player] = nil
	for _, connection in runtime.Connections do
		connection:Disconnect()
	end
	runtime.Model:Destroy()
	PlotService.Release(player)
end

function ShopService.Init()
	DataService.OnProfileReleasing(onProfileReleasing)
end

function ShopService.Start()
	DataService.OnProfileLoaded(onProfileLoaded)

	EconomyService.BalanceChanged:Connect(function(player: Player)
		ShopService.PushState(player)
	end)

	Network.Function("GetState").OnServerInvoke = function(player: Player)
		local limit = NetworkConfig.RateLimits.GetState
		if not RateLimiter.Allow(player, "GetState", limit.Max, limit.Window) then
			return { ok = false, error = "RateLimited" }
		end
		local state = buildState(player)
		if not state then
			return { ok = false, error = "NotLoaded" }
		end
		return { ok = true, state = state }
	end

	-- Takes no arguments on purpose: a player can only ever toggle their own shop.
	Network.Function("ToggleShop").OnServerInvoke = function(player: Player)
		local limit = NetworkConfig.RateLimits.ToggleShop
		if not RateLimiter.Allow(player, "ToggleShop", limit.Max, limit.Window) then
			return { ok = false, error = "RateLimited" }
		end
		local runtime = shops[player]
		if not runtime or not DataService.IsLoaded(player) then
			return { ok = false, error = "ShopNotReady" }
		end
		ShopService.SetOpen(player, not runtime.Open)
		return { ok = true, shopOpen = runtime.Open }
	end
end

return ShopService
