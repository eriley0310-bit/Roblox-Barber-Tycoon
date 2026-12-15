--!strict
-- Owns equipment upgrades. The client only asks to buy a tool's next level; the server checks the tool, the
-- level order and the price (from EquipmentConfig, never from the client), charges through EconomyService and
-- records the item in PlayerData.OwnedEquipment. HaircutService reads levels from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local EquipmentConfig = require(Shared.Config.EquipmentConfig)
local NetworkConfig = require(Shared.Config.NetworkConfig)
local ErrorMessages = require(Shared.Constants.ErrorMessages)
local Network = require(Shared.Network.Network)
local EquipmentMath = require(Shared.Utilities.EquipmentMath)
local Format = require(Shared.Utilities.Format)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local RateLimiter = require(script.Parent.RateLimiter)

local EquipmentService = {}

local function notify(player: Player, text: string, kind: string)
	Network.Event("Notify"):FireClient(player, text, kind)
end

-- Level of one tool (1 when the data is not loaded: starter gear).
function EquipmentService.GetLevel(player: Player, toolId: string): number
	local data = DataService.GetData(player)
	return if data then EquipmentMath.LevelOf(data.OwnedEquipment, toolId) else 1
end

function EquipmentService.GetLevels(player: Player): { [string]: number }?
	local data = DataService.GetData(player)
	return if data then EquipmentMath.Levels(data.OwnedEquipment) else nil
end

-- Buys the next level of a tool. Returns (ok, errorCode). Public so the Studio test bridge uses the same path.
function EquipmentService.Purchase(player: Player, toolId: any): (boolean, string?)
	if type(toolId) ~= "string" or not EquipmentConfig.Items[toolId] then
		return false, "UnknownEquipment"
	end
	local data = DataService.GetData(player)
	if not data then
		return false, "NotLoaded"
	end
	local level, price = EquipmentMath.NextUpgrade(data.OwnedEquipment, toolId)
	if not level or not price then
		return false, "EquipmentMaxed"
	end
	local itemId = EquipmentMath.ItemId(toolId, level)
	local name = EquipmentConfig.Items[toolId].Names[level]
	local ok, code = EconomyService.Spend(player, price, "Equipment", "Bought " .. name, "equip:" .. itemId)
	if not ok then
		return false, code
	end
	table.insert(data.OwnedEquipment, itemId)
	DataService.MarkDirty(player)
	notify(player, string.format("Bought %s for %s!", name, Format.Money(price)), "success")
	return true, nil
end

function EquipmentService.Init()
	Network.Function("GetEquipment").OnServerInvoke = function(player: Player)
		local limit = NetworkConfig.RateLimits.GetEquipment
		if not RateLimiter.Allow(player, "GetEquipment", limit.Max, limit.Window) then
			return { ok = false, error = "RateLimited" }
		end
		local levels = EquipmentService.GetLevels(player)
		if not levels then
			return { ok = false, error = "NotLoaded" }
		end
		return { ok = true, levels = levels }
	end

	Network.Function("BuyEquipment").OnServerInvoke = function(player: Player, toolId: any)
		local limit = NetworkConfig.RateLimits.BuyEquipment
		if not RateLimiter.Allow(player, "BuyEquipment", limit.Max, limit.Window) then
			return { ok = false, error = "RateLimited" }
		end
		local ok, code = EquipmentService.Purchase(player, toolId)
		if not ok then
			notify(player, ErrorMessages.Get(code), "error")
		end
		return { ok = ok, error = code, levels = EquipmentService.GetLevels(player) }
	end
end

function EquipmentService.Start() end

return EquipmentService
