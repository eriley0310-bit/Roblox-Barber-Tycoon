--!strict
-- STUDIO ONLY. Exposes the live server services to the Studio command bar / MCP test runs through
-- ServerStorage.BarberTestBridge (a BindableFunction, server-only, never reachable by clients).
-- Bootstrap only loads this when RunService:IsStudio(). It refuses to start anywhere else.
--
-- Usage (server command bar during Play):
--   game.ServerStorage.BarberTestBridge:Invoke("Snapshot", userId)
--   game.ServerStorage.BarberTestBridge:Invoke("SpawnCustomer", userId, "fade")
--   game.ServerStorage.BarberTestBridge:Invoke("PlayHaircut", userId, 0.9)

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Services = script.Parent.Parent.Services
local CustomerService = require(Services.CustomerService)
local DataService = require(Services.DataService)
local EconomyService = require(Services.EconomyService)
local EquipmentService = require(Services.EquipmentService)
local FurnitureService = require(Services.FurnitureService)
local HaircutService = require(Services.HaircutService)
local QueueService = require(Services.QueueService)
local ShopService = require(Services.ShopService)
local StationService = require(Services.StationService)
local TutorialService = require(Services.TutorialService)
local UnitTests = require(script.Parent.Parent.Tests.UnitTests)

local TestBridge = {}

local function playerFor(userId: any): Player
	local player = if type(userId) == "number" then Players:GetPlayerByUserId(userId) else Players:GetPlayers()[1]
	assert(player, "No such player in server")
	return player
end

local function snapshot(player: Player): { [string]: any }
	local data = DataService.GetData(player)
	local list = {}
	for _, customer in CustomerService.GetCustomers(player) do
		table.insert(list, {
			Id = customer.Id,
			Name = customer.Name,
			Category = customer.Category.Id,
			State = customer.State,
			Service = customer.ServiceId,
			Price = customer.Price,
			Waited = math.floor(customer.Waited * 10) / 10,
			Patience = if customer.Patience == math.huge then "inf" else math.floor(customer.Patience),
			Greeted = customer.Greeted,
			Station = if customer.Station then customer.Station.Id else nil,
			AwaitingBarber = customer.AwaitingBarber,
			InService = customer.InService,
			Position = tostring(customer.Rig.Root.Position),
		})
	end
	local stations = {}
	for _, station in StationService.GetStations(player) do
		table.insert(stations, {
			Id = station.Id,
			CustomerId = station.CustomerId,
			BarberId = station.BarberId,
			PromptEnabled = station.Prompt.Enabled,
		})
	end
	local session = HaircutService.GetSession(player)
	return {
		Loaded = data ~= nil,
		Cash = data and data.Cash,
		Reputation = data and data.Reputation,
		CustomersServed = data and data.CustomersServed,
		LedgerSize = data and #data.Ledger,
		TutorialStep = data and data.TutorialStep,
		ShopOpen = ShopService.IsOpen(player),
		Demand = CustomerService.GetDemand(player),
		Queue = QueueService.Count(player),
		QueueCapacity = QueueService.Capacity(player),
		Customers = list,
		Stations = stations,
		Session = if session
			then {
				Id = session.Id,
				Stage = session.StageIndex,
				Section = session.SectionIndex,
				Stages = #session.Stages,
				ToolSelected = session.ToolSelected,
				Hits = #session.Hits,
				Ended = session.Ended,
			}
			else nil,
	}
end

-- Plays the current session through HaircutService.HandleAction exactly as a client would.
local function playHaircut(player: Player, accuracy: number, skipOptional: boolean?): { [string]: any }
	local session = HaircutService.GetSession(player)
	assert(session, "No active session")
	local id = session.Id
	local steps = 0
	while not session.Ended and steps < 200 do
		steps += 1
		local stage = session.Stages[session.StageIndex]
		if not stage then
			break
		end
		if stage.Optional and skipOptional then
			HaircutService.HandleAction(player, id, "Skip", nil)
		elseif not session.ToolSelected then
			HaircutService.HandleAction(player, id, "Tool", stage.Tool)
		else
			task.wait(0.35)
			HaircutService.HandleAction(player, id, "Hit", accuracy)
		end
	end
	return { Ended = session.Ended, Steps = steps }
end

local commands: { [string]: (...any) -> any } = {
	Snapshot = function(userId)
		return snapshot(playerFor(userId))
	end,
	SetOpen = function(userId, open)
		return ShopService.SetOpen(playerFor(userId), open == true)
	end,
	SpawnCustomer = function(userId, serviceId, categoryId)
		local customer = CustomerService.SpawnFor(playerFor(userId), { ServiceId = serviceId, CategoryId = categoryId })
		return if customer then customer.Id else nil
	end,
	Greet = function(userId)
		local player = playerFor(userId)
		for _, customer in CustomerService.GetCustomers(player) do
			if not customer.Greeted and CustomerService.Greet(player, customer) then
				return customer.Id
			end
		end
		return nil
	end,
	-- Ownership check: another player (by UserId) tries to greet this owner's customers.
	GreetAs = function(ownerUserId, otherUserId)
		local owner = playerFor(ownerUserId)
		local other = Players:GetPlayerByUserId(otherUserId)
		local results = {}
		for _, customer in CustomerService.GetCustomers(owner) do
			table.insert(results, if other then CustomerService.Greet(other, customer) else "no other player")
		end
		return results
	end,
	-- Starts a haircut at the first station with a seated customer (teleports the player there first).
	StartHaircut = function(userId)
		local player = playerFor(userId)
		for _, station in StationService.GetStations(player) do
			if CustomerService.GetSeatedAt(station) then
				local character = player.Character
				if character then
					character:PivotTo(station.BarberSpot.CFrame + Vector3.new(0, 3, 0))
				end
				return table.pack(HaircutService.RequestStart(player, station))
			end
		end
		return { false, "NoSeatedCustomer" }
	end,
	PlayHaircut = function(userId, accuracy, skipOptional)
		return playHaircut(playerFor(userId), if type(accuracy) == "number" then accuracy else 1, skipOptional)
	end,
	SendAction = function(userId, sessionId, action, value)
		HaircutService.HandleAction(playerFor(userId), sessionId, action, value)
		return snapshot(playerFor(userId)).Session
	end,
	Walkout = function(userId)
		for _, customer in CustomerService.GetCustomers(playerFor(userId)) do
			CustomerService.ForceWalkout(customer)
		end
		return true
	end,
	-- Shortens every current customer's patience so the real walkout path runs in seconds.
	SetPatience = function(userId, seconds)
		assert(type(seconds) == "number" and seconds > 0, "bad args")
		for _, customer in CustomerService.GetCustomers(playerFor(userId)) do
			customer.Patience = customer.Waited + seconds
		end
		return true
	end,
	SetTutorialStep = function(userId, step)
		local player = playerFor(userId)
		local data = DataService.GetData(player)
		assert(data and type(step) == "number", "bad args")
		data.TutorialStep = step
		TutorialService.Push(player)
		return true
	end,
	Earn = function(userId, amount, key)
		return table.pack(EconomyService.Earn(playerFor(userId), amount, "Reward", "test", key))
	end,
	Spend = function(userId, amount, key)
		return table.pack(EconomyService.Spend(playerFor(userId), amount, "Equipment", "test", key))
	end,
	Equipment = function(userId)
		return EquipmentService.GetLevels(playerFor(userId))
	end,
	BuyEquipment = function(userId, toolId)
		return table.pack(EquipmentService.Purchase(playerFor(userId), toolId))
	end,
	-- Removes every bought upgrade (back to starter gear). No refund: pair with Earn to restore cash.
	ResetEquipment = function(userId)
		local player = playerFor(userId)
		local data = DataService.GetData(player)
		assert(data, "not loaded")
		for i = #data.OwnedEquipment, 1, -1 do
			if string.match(data.OwnedEquipment[i], "_%d+$") then
				table.remove(data.OwnedEquipment, i)
			end
		end
		DataService.MarkDirty(player)
		return EquipmentService.GetLevels(player)
	end,
	Furniture = function(userId)
		local player = playerFor(userId)
		return {
			Layout = FurnitureService.GetLayout(player),
			Busy = FurnitureService.BusyReason(player),
			Stations = #StationService.GetStations(player),
			Seats = QueueService.Capacity(player),
		}
	end,
	-- action "Buy" { Item, X, Z, R } | "Move" { Id, X, Z, R } | "Sell" { Id }, the same path as the remote.
	EditFurniture = function(userId, action, args)
		return table.pack(FurnitureService.Edit(playerFor(userId), action, args))
	end,
	UnitTests = function()
		return table.pack(UnitTests.Run())
	end,
}

function TestBridge.Init()
	if not RunService:IsStudio() then
		return
	end
	local existing = ServerStorage:FindFirstChild("BarberTestBridge")
	if existing then
		existing:Destroy()
	end
	local bridge = Instance.new("BindableFunction")
	bridge.Name = "BarberTestBridge"
	bridge.OnInvoke = function(command: string, ...: any)
		local handler = commands[command]
		if not handler then
			error("Unknown command " .. tostring(command))
		end
		return handler(...)
	end
	bridge.Parent = ServerStorage
end

return TestBridge
