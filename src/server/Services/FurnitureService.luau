--!strict
-- Build mode (server). Owns PlayerData.FurniturePlacements: the client only sends intents (buy an item at a
-- cell, move or sell a placed item); the server checks the grid, blocked areas, overlaps and item limits
-- (FurnitureMath), charges or refunds through EconomyService, rebuilds that one item and re-reads the shop's
-- stations and waiting seats. Edits are only allowed while the shop is closed and empty, so no customer ever
-- holds a station or seat that changes.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FurnitureConfig = require(Shared.Config.FurnitureConfig)
local NetworkConfig = require(Shared.Config.NetworkConfig)
local ErrorMessages = require(Shared.Constants.ErrorMessages)
local Network = require(Shared.Network.Network)
local Format = require(Shared.Utilities.Format)
local FurnitureMath = require(Shared.Utilities.FurnitureMath)

local ShopBuilder = require(script.Parent.Parent.Builders.ShopBuilder)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local QueueService = require(script.Parent.QueueService)
local RateLimiter = require(script.Parent.RateLimiter)
local ShopService = require(script.Parent.ShopService)
local StationService = require(script.Parent.StationService)

type Placement = FurnitureConfig.Placement

local FurnitureService = {}

local function notify(player: Player, text: string, kind: string)
	Network.Event("Notify"):FireClient(player, text, kind)
end

function FurnitureService.GetLayout(player: Player): { Placement }?
	local data = DataService.GetData(player)
	return if data then data.FurniturePlacements :: { Placement } else nil
end

-- Why the shop can't be edited right now, or nil.
function FurnitureService.BusyReason(player: Player): string?
	if ShopService.IsOpen(player) or ShopService.GetCustomerCount(player) > 0 or StationService.AnyInUse(player) then
		return "FurnitureShopBusy"
	end
	return nil
end

local function itemModel(shopModel: Model, id: string): Instance?
	local folder = shopModel:FindFirstChild("Furniture")
	return if folder then folder:FindFirstChild("Furniture_" .. id) else nil
end

-- Stations and waiting seats are found by tag, so re-read them after any change.
local function refresh(player: Player, shopModel: Model)
	StationService.Refresh(player, shopModel)
	QueueService.Refresh(player, shopModel)
end

local function readCell(args: any): (number, number, number)
	return tonumber(args.X) or -1, tonumber(args.Z) or -1, tonumber(args.R) or 0
end

-- One build-mode edit. action: "Buy" { Item, X, Z, R } | "Move" { Id, X, Z, R } | "Sell" { Id }.
-- Returns (ok, errorCode). Public so the Studio test bridge takes the same path.
function FurnitureService.Edit(player: Player, action: any, args: any): (boolean, string?)
	if type(args) ~= "table" then
		return false, "InvalidRequest"
	end
	local data = DataService.GetData(player)
	local shopModel = ShopService.GetShopModel(player)
	if not data or not shopModel then
		return false, "NotLoaded"
	end
	local busy = FurnitureService.BusyReason(player)
	if busy then
		return false, busy
	end
	local layout = data.FurniturePlacements :: { Placement }

	if action == "Buy" then
		local item = if type(args.Item) == "string" then FurnitureConfig.Items[args.Item] else nil
		if not item or not item.Buyable then
			return false, "UnknownFurniture"
		end
		if FurnitureMath.Count(layout, item.Id) >= item.Max then
			return false, "FurnitureLimit"
		end
		local x, z, r = readCell(args)
		local placement: Placement = { Id = FurnitureMath.NextId(layout), Item = item.Id, X = x, Z = z, R = r }
		local ok, code = FurnitureMath.CanPlace(layout, placement)
		if not ok then
			return false, code
		end
		local paid, payCode = EconomyService.Spend(player, item.Price, "Furniture", "Bought " .. item.Name, "furn:buy:" .. HttpService:GenerateGUID(false))
		if not paid then
			return false, payCode
		end
		table.insert(layout, placement)
		DataService.MarkDirty(player)
		ShopBuilder.BuildItem(shopModel, placement, #layout)
		refresh(player, shopModel)
		notify(player, string.format("Bought a %s for %s!", item.Name, Format.Money(item.Price)), "success")
		return true, nil
	elseif action == "Move" then
		local current, index = FurnitureMath.Find(layout, if type(args.Id) == "string" then args.Id else "")
		if not current or not index then
			return false, "UnknownFurniture"
		end
		local x, z, r = readCell(args)
		local moved: Placement = { Id = current.Id, Item = current.Item, X = x, Z = z, R = r }
		local ok, code = FurnitureMath.CanPlace(layout, moved)
		if not ok then
			return false, code
		end
		local old = itemModel(shopModel, current.Id)
		if old then
			old:Destroy()
		end
		layout[index] = moved
		DataService.MarkDirty(player)
		ShopBuilder.BuildItem(shopModel, moved, index)
		refresh(player, shopModel)
		return true, nil
	elseif action == "Sell" then
		local current, index = FurnitureMath.Find(layout, if type(args.Id) == "string" then args.Id else "")
		if not current or not index then
			return false, "UnknownFurniture"
		end
		local item = FurnitureConfig.Items[current.Item]
		if FurnitureMath.Count(layout, current.Item) <= item.Min then
			return false, "FurnitureLastOne"
		end
		local refund = FurnitureMath.SellPrice(current.Item)
		table.remove(layout, index)
		DataService.MarkDirty(player)
		local old = itemModel(shopModel, current.Id)
		if old then
			old:Destroy()
		end
		refresh(player, shopModel)
		if refund > 0 then
			EconomyService.Earn(player, refund, "FurnitureSale", "Sold " .. item.Name, "furn:sell:" .. HttpService:GenerateGUID(false))
		end
		notify(player, string.format("Sold a %s for %s.", item.Name, Format.Money(refund)), "info")
		return true, nil
	end
	return false, "InvalidRequest"
end

function FurnitureService.Init()
	Network.Function("GetFurniture").OnServerInvoke = function(player: Player)
		local limit = NetworkConfig.RateLimits.GetFurniture
		if not RateLimiter.Allow(player, "GetFurniture", limit.Max, limit.Window) then
			return { ok = false, error = "RateLimited" }
		end
		local layout = FurnitureService.GetLayout(player)
		if not layout then
			return { ok = false, error = "NotLoaded" }
		end
		return { ok = true, layout = layout, busy = FurnitureService.BusyReason(player) }
	end

	Network.Function("EditFurniture").OnServerInvoke = function(player: Player, action: any, args: any)
		local limit = NetworkConfig.RateLimits.EditFurniture
		if not RateLimiter.Allow(player, "EditFurniture", limit.Max, limit.Window) then
			return { ok = false, error = "RateLimited" }
		end
		local ok, code = FurnitureService.Edit(player, action, args)
		if not ok and code then
			notify(player, ErrorMessages.Get(code), "error")
		end
		return { ok = ok, error = code, layout = FurnitureService.GetLayout(player) }
	end
end

function FurnitureService.Start() end

return FurnitureService
