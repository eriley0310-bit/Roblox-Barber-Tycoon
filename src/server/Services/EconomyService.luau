--!strict
-- The only module allowed to change cash. Every change is validated, ledgered and idempotent-aware.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local EconomyConfig = require(Shared.Config.EconomyConfig)
local TransactionCategories = require(Shared.Constants.TransactionCategories)
local Types = require(Shared.Types.Types)
local Signal = require(Shared.Utilities.Signal)
local Validate = require(Shared.Utilities.Validate)
local DataService = require(script.Parent.DataService)

type PlayerData = Types.PlayerData

local EconomyService = {}

-- Fired as (player: Player) after any balance change.
EconomyService.BalanceChanged = Signal.new()

local usedKeys: { [Player]: { count: number, keys: { [string]: boolean } } } = {}

----------------------------------------------------------------------
-- Internals
----------------------------------------------------------------------

local function rollDaily(data: PlayerData)
	local today = os.date("!%Y-%m-%d") :: string
	if data.Daily.Day ~= today then
		data.Daily = { Day = today, Revenue = 0, Expenses = 0, CustomersServed = 0 }
	end
end

local function claimKey(player: Player, key: string?): boolean
	if key == nil then
		return true
	end
	local bucket = usedKeys[player]
	if not bucket then
		bucket = { count = 0, keys = {} }
		usedKeys[player] = bucket
	end
	if bucket.keys[key] then
		return false
	end
	if bucket.count >= EconomyConfig.MaxIdempotencyKeys then
		bucket.keys = {}
		bucket.count = 0
	end
	bucket.keys[key] = true
	bucket.count += 1
	return true
end

local function record(data: PlayerData, kind: string, amount: number, category: string, reason: string): string
	local id = "TX-" .. HttpService:GenerateGUID(false)
	table.insert(data.Ledger, {
		Id = id,
		Time = os.time(),
		Kind = kind,
		Amount = amount,
		Category = category,
		Reason = reason,
		Balance = data.Cash,
	})
	while #data.Ledger > EconomyConfig.MaxLedgerEntries do
		table.remove(data.Ledger, 1)
	end
	return id
end

local function validateCommon(player: Player, amount: any, categories: { [string]: boolean }, category: any): (PlayerData?, string?)
	local data = DataService.GetData(player)
	if not data then
		return nil, "NotLoaded"
	end
	if not Validate.IsMoneyAmount(amount, EconomyConfig.MaxSingleTransaction) then
		return nil, "InvalidAmount"
	end
	if type(category) ~= "string" or not categories[category] then
		return nil, "InvalidCategory"
	end
	return data, nil
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function EconomyService.GetCash(player: Player): number?
	local data = DataService.GetData(player)
	return if data then data.Cash else nil
end

function EconomyService.CanAfford(player: Player, amount: number): boolean
	local data = DataService.GetData(player)
	return data ~= nil and Validate.IsMoneyAmount(amount, EconomyConfig.MaxSingleTransaction) and data.Cash >= amount
end

-- Returns the (rolled-over) daily stats for the HUD / dashboards.
function EconomyService.GetDaily(player: Player): Types.DailyStats?
	local data = DataService.GetData(player)
	if not data then
		return nil
	end
	rollDaily(data)
	return data.Daily
end

-- Deducts money. Returns (true, transactionId) or (false, errorCode).
-- idempotencyKey (optional): a repeat of the same key is rejected as "DuplicatePayment".
function EconomyService.Spend(player: Player, amount: number, category: string, reason: string, idempotencyKey: string?): (boolean, string)
	local data, err = validateCommon(player, amount, TransactionCategories.Expense, category)
	if not data then
		return false, err :: string
	end
	if data.Cash < amount then
		return false, "InsufficientFunds"
	end
	if not claimKey(player, idempotencyKey) then
		return false, "DuplicatePayment"
	end

	rollDaily(data)
	data.Cash -= amount
	data.LifetimeExpenses += amount
	data.Daily.Expenses += amount
	data.ExpensesByCategory[category] = (data.ExpensesByCategory[category] or 0) + amount
	local id = record(data, "Expense", amount, category, reason)

	DataService.MarkDirty(player)
	EconomyService.BalanceChanged:Fire(player)
	return true, id
end

-- Adds money. Returns (true, transactionId) or (false, errorCode).
function EconomyService.Earn(player: Player, amount: number, category: string, reason: string, idempotencyKey: string?): (boolean, string)
	local data, err = validateCommon(player, amount, TransactionCategories.Revenue, category)
	if not data then
		return false, err :: string
	end
	if not claimKey(player, idempotencyKey) then
		return false, "DuplicatePayment"
	end

	rollDaily(data)
	data.Cash += amount
	data.LifetimeRevenue += amount
	data.Daily.Revenue += amount
	data.RevenueByCategory[category] = (data.RevenueByCategory[category] or 0) + amount
	local id = record(data, "Revenue", amount, category, reason)

	DataService.MarkDirty(player)
	EconomyService.BalanceChanged:Fire(player)
	return true, id
end

-- Counts one completed customer visit (lifetime + today). Called once per paid service.
function EconomyService.RecordCustomerServed(player: Player)
	local data = DataService.GetData(player)
	if not data then
		return
	end
	rollDaily(data)
	data.CustomersServed += 1
	data.Daily.CustomersServed += 1
	DataService.MarkDirty(player)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function EconomyService.Init()
	DataService.OnProfileReleasing(function(player)
		usedKeys[player] = nil
	end)
end

function EconomyService.Start() end

return EconomyService
