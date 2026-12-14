--!strict
-- Builds a fresh PlayerData record from config. Starting values live in the Config modules.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local DataConfig = require(Shared.Config.DataConfig)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local ServiceConfig = require(Shared.Config.ServiceConfig)
local Types = require(Shared.Types.Types)

local DefaultData = {}

function DefaultData.new(): Types.PlayerData
	local prices: { [string]: number } = {}
	for _, serviceId in ServiceConfig.StartingServices do
		prices[serviceId] = ServiceConfig.ById[serviceId].BasePrice
	end

	return {
		SchemaVersion = DataConfig.SchemaVersion,
		FirstJoin = os.time(),
		LastSave = 0,

		Cash = EconomyConfig.StartingCash,
		LifetimeRevenue = 0,
		LifetimeExpenses = 0,
		CustomersServed = 0,
		RevenueByCategory = {},
		ExpensesByCategory = {},
		Daily = {
			Day = os.date("!%Y-%m-%d") :: string,
			Revenue = 0,
			Expenses = 0,
			CustomersServed = 0,
		},
		Ledger = {},

		Reputation = EconomyConfig.StartingReputation,
		RankIndex = 1,
		Achievements = {},
		TutorialStep = 1,

		OwnedEquipment = table.clone(ShopConfig.StartingEquipment) :: { string },
		FurnitureInventory = {},
		FurniturePlacements = {},
		Employees = {},
		UnlockedServices = table.clone(ServiceConfig.StartingServices) :: { string },
		ServicePrices = prices,
		Campaigns = {},
		RetailInventory = {},
		Expansions = {},
		OwnedLocations = { "starter_shop" },

		Settings = {
			MusicVolume = 0.5,
			SfxVolume = 0.8,
		},
	}
end

return DefaultData
