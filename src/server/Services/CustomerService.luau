--!strict
-- Customer simulation: demand-driven arrivals, a validated finite state machine (CustomerStates),
-- pathfinding movement, waiting queue and the hand-off to HaircutService. Customers are transient
-- and never saved. Every customer runs one "brain" thread; bumping Customer.Token cancels it.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CustomerConfig = require(Shared.Config.CustomerConfig)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local NetworkConfig = require(Shared.Config.NetworkConfig)
local ServiceConfig = require(Shared.Config.ServiceConfig)
local TutorialConfig = require(Shared.Config.TutorialConfig)
local CustomerStates = require(Shared.Constants.CustomerStates)
local BusinessMath = require(Shared.Utilities.BusinessMath)
local Format = require(Shared.Utilities.Format)
local Signal = require(Shared.Utilities.Signal)

local CustomerRig = require(script.Parent.Parent.Npc.CustomerRig)
local NpcMover = require(script.Parent.Parent.Npc.NpcMover)
local DataService = require(script.Parent.DataService)
local QueueService = require(script.Parent.QueueService)
local RateLimiter = require(script.Parent.RateLimiter)
local ReputationService = require(script.Parent.ReputationService)
local ShopService = require(script.Parent.ShopService)
local StationService = require(script.Parent.StationService)

local States = CustomerStates.States
local Movement = CustomerConfig.Movement
local Timing = CustomerConfig.Timing

export type Outcome = {
	Satisfaction: number,
	Stars: number,
	Review: string,
	Paid: number,
	Tip: number,
}

export type Customer = {
	Id: string,
	Owner: Player,
	Category: CustomerConfig.Category,
	Name: string,
	ServiceId: string,
	Price: number, -- price quoted when they asked (server-side), paid on completion
	BasePrice: number,
	Budget: number,
	Patience: number, -- seconds
	Waited: number, -- seconds of waiting so far
	Greeted: boolean,
	Tutorial: boolean,
	PreferredBarber: string?, -- reserved for Phase 4 (employees)
	State: string,
	Rig: CustomerRig.Rig,
	Station: StationService.Station?,
	QueueSeat: BasePart?,
	AwaitingBarber: boolean,
	InService: boolean,
	Outcome: Outcome?,
	Token: number,
	Alive: boolean,
	GreetPrompt: ProximityPrompt,
	SpawnedAt: number,
}

export type SpawnOptions = {
	ServiceId: string?,
	CategoryId: string?,
	Tutorial: boolean?,
}

local CustomerService = {}

-- (owner, customer) customer reached the front desk
CustomerService.CustomerArrived = Signal.new()
-- (owner, customer) owner greeted the customer
CustomerService.CustomerGreeted = Signal.new()
-- (owner, customer, station) customer is sitting in a barber chair, ready for service
CustomerService.CustomerSeated = Signal.new()
-- (owner, customer, reason: "Served" | "Walkout" | "TooBusy" | "Closed" | "Removed")
CustomerService.CustomerLeft = Signal.new()

local customers: { [string]: Customer } = {}
local byOwner: { [Player]: { [string]: Customer } } = {}
local nextSpawnAt: { [Player]: number } = {}
local demandModifiers: { [string]: (owner: Player) -> number } = {}
local rng = Random.new()
local folder: Folder

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function countFor(owner: Player): number
	local count = 0
	for _ in byOwner[owner] or {} do
		count += 1
	end
	return count
end

local function totalCount(): number
	local count = 0
	for _ in customers do
		count += 1
	end
	return count
end

local function pick<T>(list: { T }): T
	return list[rng:NextInteger(1, #list)]
end

local function serviceName(serviceId: string): string
	local service = ServiceConfig.ById[serviceId]
	return if service then service.Name else serviceId
end

local function statusText(customer: Customer): string
	if customer.State == States.RequestingService or customer.State == States.Waiting or customer.State == States.MovingToStation then
		return string.format("Wants: %s (%s)", serviceName(customer.ServiceId), Format.Money(customer.Price))
	end
	if customer.State == States.ReceivingService then
		return if customer.InService then "Getting a " .. serviceName(customer.ServiceId) else "Ready for: " .. serviceName(customer.ServiceId)
	end
	return CustomerStates.Labels[customer.State] or ""
end

local function refreshStatus(customer: Customer)
	CustomerRig.SetStatus(customer.Rig, statusText(customer))
end

-- Validated FSM transition. Invalid requests are refused (and logged); callers then send the customer home.
local function setState(customer: Customer, to: string): boolean
	if customer.State == to then
		return true
	end
	if not CustomerStates.CanTransition(customer.State, to) then
		warn(string.format("[CustomerService] Refused transition %s -> %s for %s", customer.State, to, customer.Id))
		return false
	end
	customer.State = to
	customer.Rig.Model:SetAttribute("State", to)
	refreshStatus(customer)
	return true
end

local function updateCount(owner: Player)
	ShopService.SetCustomerCount(owner, countFor(owner))
end

-- Price the owner currently charges for a service (server data), falling back to the base price.
local function priceOf(owner: Player, serviceId: string): number
	local service = ServiceConfig.ById[serviceId]
	local data = DataService.GetData(owner)
	local price = data and data.ServicePrices[serviceId]
	if type(price) == "number" and price >= 1 then
		return math.floor(price)
	end
	return if service then service.BasePrice else 1
end

local function floorPoint(cf: CFrame): Vector3
	return cf.Position
end

----------------------------------------------------------------------
-- Seating
----------------------------------------------------------------------

-- Places the customer seated on a surface (CFrame at the seat top, facing the way they should look).
local function sitAt(customer: Customer, surface: CFrame)
	local rig = customer.Rig
	rig.Seated = true
	rig.Humanoid:MoveTo(rig.Root.Position)
	rig.Root.Anchored = true
	rig.Model:PivotTo(surface * CFrame.new(0, Movement.SeatedRootHeight, 0))
	CustomerRig.SetLoop(rig, "sit")
end

local function standAt(customer: Customer, floor: Vector3)
	local rig = customer.Rig
	if not rig.Seated then
		return
	end
	rig.Seated = false
	local look = rig.Root.CFrame.LookVector
	rig.Model:PivotTo(CFrame.lookAt(floor + Vector3.new(0, Movement.StandingRootHeight, 0), floor + Vector3.new(look.X, Movement.StandingRootHeight, look.Z)))
	rig.Root.Anchored = false
	CustomerRig.SetLoop(rig, "idle")
end

local function seatSurface(seat: BasePart): CFrame
	return seat.CFrame * CFrame.new(0, seat.Size.Y / 2, 0)
end

-- Floor point just in front of a seat (where you stand before sitting down).
local function inFrontOf(surface: CFrame, distance: number): Vector3
	local look = surface.LookVector
	local position = surface.Position + Vector3.new(look.X, 0, look.Z).Unit * distance
	return Vector3.new(position.X, surface.Position.Y, position.Z)
end

local function chairSurface(station: StationService.Station): CFrame
	-- SeatPoint sits 0.1 above the chair cushion.
	return station.SeatPoint.CFrame * CFrame.new(0, -0.1, 0)
end

----------------------------------------------------------------------
-- Despawn / leaving
----------------------------------------------------------------------

local function releaseHolds(customer: Customer)
	local station = customer.Station
	if station then
		customer.Station = nil
		StationService.Release(station, customer.Id)
	end
	if customer.QueueSeat then
		customer.QueueSeat = nil
	end
	QueueService.Leave(customer.Owner, customer.Id)
	customer.AwaitingBarber = false
	customer.GreetPrompt.Enabled = false
end

local function despawn(customer: Customer, reason: string)
	if not customer.Alive then
		return
	end
	customer.Alive = false
	customer.Token += 1
	releaseHolds(customer)
	customer.State = States.Despawning
	customers[customer.Id] = nil
	local list = byOwner[customer.Owner]
	if list then
		list[customer.Id] = nil
	end
	CustomerRig.Release(customer.Rig)
	updateCount(customer.Owner)
	CustomerService.CustomerLeft:Fire(customer.Owner, customer, reason)
end

local walkHome: (customer: Customer, token: number, reason: string) -> ()

-- Ends the visit early (walkout, too busy, shop gone...). Cancels the current brain thread.
local function sendHome(customer: Customer, reason: string, line: string?)
	if not customer.Alive or customer.State == States.Leaving or customer.State == States.Despawning then
		return
	end
	customer.Token += 1
	local token = customer.Token
	-- Where to stand up, decided before the holds (station / waiting seat) are released.
	local standPoint: Vector3? = nil
	if customer.Rig.Seated then
		if customer.Station then
			standPoint = customer.Station.Approach.Position
		elseif customer.QueueSeat then
			standPoint = inFrontOf(seatSurface(customer.QueueSeat), 2.2)
		else
			local root = customer.Rig.Root.Position
			standPoint = Vector3.new(root.X, root.Y - Movement.SeatedRootHeight - 1, root.Z)
		end
	end
	releaseHolds(customer)
	customer.InService = false
	if standPoint then
		standAt(customer, standPoint)
	end
	if not setState(customer, States.Leaving) then
		despawn(customer, reason)
		return
	end
	CustomerRig.SetPatience(customer.Rig, nil)
	if line then
		CustomerRig.Say(customer.Rig, line, 4)
	end
	task.spawn(walkHome, customer, token, reason)
end

walkHome = function(customer: Customer, token: number, reason: string)
	local function cancelled(): boolean
		return not customer.Alive or customer.Token ~= token
	end
	local markers = ShopService.GetMarkers(customer.Owner)
	if markers then
		local rig = customer.Rig
		-- Inside the shop? Leave through the door first.
		local exitPoint = floorPoint(markers.EntranceOutside)
		if NpcMover.MoveTo(rig.Humanoid, rig.Root, exitPoint, cancelled) then
			NpcMover.MoveTo(rig.Humanoid, rig.Root, floorPoint(pick(markers.SidewalkPoints)), cancelled)
		end
	end
	if cancelled() then
		return
	end
	task.wait(Timing.DespawnAfterLeaving)
	if not cancelled() then
		despawn(customer, reason)
	end
end

----------------------------------------------------------------------
-- Visit flow ("brain")
----------------------------------------------------------------------

local function waitUntil(condition: () -> boolean, alive: () -> boolean, timeout: number?): boolean
	local deadline = if timeout then os.clock() + timeout else math.huge
	while alive() do
		if condition() then
			return true
		end
		if os.clock() > deadline then
			return false
		end
		task.wait(0.25)
	end
	return false
end

-- From "needs a chair" to the end of the visit. Used by the normal flow and after a station vanished.
local function queueAndServe(customer: Customer, token: number)
	local owner = customer.Owner
	local rig = customer.Rig
	local function alive(): boolean
		return customer.Alive and customer.Token == token
	end
	local function cancelled(): boolean
		return not alive()
	end

	-- 1. A chair, either now (nobody queued ahead) or after waiting.
	if not customer.Station then
		local free = if QueueService.Count(owner) == 0 then StationService.FindFree(owner) else nil
		if free and StationService.Reserve(free, customer.Id) then
			customer.Station = free
		else
			local seat = QueueService.Join(owner, customer.Id)
			if not seat then
				sendHome(customer, "TooBusy", "Too busy here. Maybe next time.")
				return
			end
			customer.QueueSeat = seat
			if not setState(customer, States.Waiting) then
				sendHome(customer, "Removed")
				return
			end
			local surface = seatSurface(seat)
			if not NpcMover.MoveTo(rig.Humanoid, rig.Root, inFrontOf(surface, 2.2), cancelled) then
				return
			end
			-- The chair may have freed up while walking over; the dispatcher may already have assigned one.
			if not customer.Station then
				sitAt(customer, surface)
				if not waitUntil(function()
					return customer.Station ~= nil
				end, alive) then
					return
				end
				standAt(customer, inFrontOf(surface, 2.2))
			end
			customer.QueueSeat = nil
		end
	end

	local station = customer.Station :: StationService.Station
	if not alive() then
		return
	end

	-- 2. Walk to the chair and sit down.
	if not setState(customer, States.MovingToStation) then
		sendHome(customer, "Removed")
		return
	end
	if not NpcMover.MoveTo(rig.Humanoid, rig.Root, station.Approach.Position, cancelled) then
		return
	end
	if station.Removed or customer.Station ~= station then
		return -- StationRemoved handler takes over
	end
	sitAt(customer, chairSurface(station))
	if not setState(customer, States.ReceivingService) then
		sendHome(customer, "Removed")
		return
	end
	customer.AwaitingBarber = true
	refreshStatus(customer)
	StationService.SetPromptEnabled(station, true, string.format("%s - %s", customer.Name, serviceName(customer.ServiceId)))
	CustomerService.CustomerSeated:Fire(owner, customer, station)

	-- 3. Wait for HaircutService (player or, later, an employee) to finish the service.
	if not waitUntil(function()
		return customer.Outcome ~= nil
	end, alive) then
		return
	end
	local outcome = customer.Outcome :: Outcome

	-- 4. Pay at the desk (money was already granted exactly once by HaircutService), review, leave.
	customer.AwaitingBarber = false
	standAt(customer, station.Approach.Position)
	customer.Station = nil
	StationService.Release(station, customer.Id)
	if not setState(customer, States.Paying) then
		sendHome(customer, "Served")
		return
	end
	local markers = ShopService.GetMarkers(owner)
	if markers then
		if not NpcMover.MoveTo(rig.Humanoid, rig.Root, floorPoint(markers.ReceptionSpot), cancelled) then
			return
		end
	end
	local paidText = Format.Money(outcome.Paid)
	if outcome.Tip > 0 then
		paidText ..= " + " .. Format.Money(outcome.Tip) .. " tip"
	end
	CustomerRig.Say(rig, paidText, Timing.PayPause + 0.5)
	task.wait(Timing.PayPause)
	if not alive() then
		return
	end

	if not setState(customer, States.Reviewing) then
		sendHome(customer, "Served")
		return
	end
	local starText = string.rep("★", math.floor(outcome.Stars)) .. (if outcome.Stars % 1 >= 0.5 then "½" else "")
	CustomerRig.Say(rig, starText .. "  " .. outcome.Review, Timing.ReviewSeconds + 1)
	if outcome.Stars >= 4 then
		CustomerRig.PlayGesture(rig, "cheer")
	end
	task.wait(Timing.ReviewSeconds)
	if not alive() then
		return
	end
	sendHome(customer, "Served")
end

local function runVisit(customer: Customer, token: number)
	local owner = customer.Owner
	local rig = customer.Rig
	local function alive(): boolean
		return customer.Alive and customer.Token == token
	end
	local function cancelled(): boolean
		return not alive()
	end
	local markers = ShopService.GetMarkers(owner)
	if not markers then
		despawn(customer, "Removed")
		return
	end

	-- Approach the door from the sidewalk.
	if not setState(customer, States.ApproachingShop) then
		despawn(customer, "Removed")
		return
	end
	if not NpcMover.MoveTo(rig.Humanoid, rig.Root, floorPoint(markers.EntranceOutside), cancelled) then
		return
	end

	-- Closing the shop stops NEW customers from entering (customers already inside finish).
	if not ShopService.IsOpen(owner) and not customer.Tutorial then
		sendHome(customer, "Closed", "Oh, they're closed.")
		return
	end
	-- Demand above capacity: no free chair and no free waiting seat means they don't come in.
	if StationService.CountFree(owner) == 0 and not QueueService.HasRoom(owner) then
		sendHome(customer, "TooBusy", "Packed in there. Another time.")
		return
	end
	if not setState(customer, States.EnteringShop) then
		sendHome(customer, "Removed")
		return
	end
	if not NpcMover.MoveTo(rig.Humanoid, rig.Root, floorPoint(markers.EntranceInside), cancelled) then
		return
	end

	-- Front desk: linger briefly so the owner can greet them.
	if not setState(customer, States.CheckingAvailability) then
		sendHome(customer, "Removed")
		return
	end
	if not NpcMover.MoveTo(rig.Humanoid, rig.Root, floorPoint(markers.ReceptionSpot), cancelled) then
		return
	end
	NpcMover.Face(rig.Root, (markers.ReceptionSpot * CFrame.new(0, 0, -4)).Position)
	CustomerRig.SetPatience(rig, if customer.Tutorial then nil else 1)
	CustomerService.CustomerArrived:Fire(owner, customer)
	local window = if customer.Tutorial then Timing.TutorialGreetWindow else Timing.GreetWindow
	waitUntil(function()
		return customer.Greeted
	end, alive, window)
	if not alive() then
		return
	end

	-- Ask for their service (chosen at spawn from what the shop offers within their budget).
	if not setState(customer, States.RequestingService) then
		sendHome(customer, "Removed")
		return
	end
	CustomerRig.Say(rig, string.format("Could I get a %s?", serviceName(customer.ServiceId)), 3)
	task.wait(Timing.RequestPause)
	if not alive() then
		return
	end
	queueAndServe(customer, token)
end

----------------------------------------------------------------------
-- Creation
----------------------------------------------------------------------

local function eligibleCategories(reputation: number): { CustomerConfig.Category }
	local list: { CustomerConfig.Category } = {}
	for _, category in CustomerConfig.Categories do
		if reputation >= category.MinReputation then
			table.insert(list, category)
		end
	end
	return list
end

local function weightedPick<T>(items: { T }, weightOf: (T) -> number): T?
	local total = 0
	for _, item in items do
		total += math.max(weightOf(item), 0)
	end
	if total <= 0 then
		return items[1]
	end
	local roll = rng:NextNumber() * total
	for _, item in items do
		roll -= math.max(weightOf(item), 0)
		if roll <= 0 then
			return item
		end
	end
	return items[#items]
end

-- Picks a service the shop offers, preferring the category's favourites, within budget when possible.
local function chooseService(owner: Player, category: CustomerConfig.Category, budget: number): (string?, number)
	local data = DataService.GetData(owner)
	if not data or #data.UnlockedServices == 0 then
		return nil, 0
	end
	local affordable: { string } = {}
	local cheapestId: string? = nil
	local cheapestPrice = math.huge
	for _, serviceId in data.UnlockedServices do
		if ServiceConfig.ById[serviceId] then
			local price = priceOf(owner, serviceId)
			if price <= budget then
				table.insert(affordable, serviceId)
			end
			if price < cheapestPrice then
				cheapestPrice = price
				cheapestId = serviceId
			end
		end
	end
	if #affordable == 0 then
		-- Recovery path: they still take the cheapest option rather than nobody ever buying.
		return cheapestId, cheapestPrice
	end
	local chosen = weightedPick(affordable, function(serviceId: string): number
		return 1 + (category.PreferredServices[serviceId] or 0)
	end) :: string
	return chosen, priceOf(owner, chosen)
end

-- Weighted pick of the fade a new customer arrives with; nil for "None".
local function pickArrivalFade(weights: { [string]: number }): string?
	local total = 0
	for _, weight in weights do
		total += weight
	end
	local roll = rng:NextNumber() * total
	for name, weight in weights do
		roll -= weight
		if roll <= 0 then
			return if name == "None" then nil else name
		end
	end
	return nil
end

local function rangeRoll(range: CustomerConfig.Range): number
	return rng:NextNumber(range.Min, range.Max)
end

function CustomerService.SpawnFor(owner: Player, options: SpawnOptions?): Customer?
	local opts: SpawnOptions = options or {}
	local data = DataService.GetData(owner)
	local markers = ShopService.GetMarkers(owner)
	if not data or not markers then
		return nil
	end
	local limits = CustomerConfig.Limits
	local shopLimit = math.min(#StationService.GetStations(owner) + QueueService.Capacity(owner) + limits.ExtraCustomersPerShop, limits.MaxCustomersPerShop)
	if countFor(owner) >= shopLimit or totalCount() >= limits.MaxCustomersPerServer then
		return nil
	end

	local category: CustomerConfig.Category
	if opts.CategoryId and CustomerConfig.ById[opts.CategoryId] then
		category = CustomerConfig.ById[opts.CategoryId]
	elseif opts.Tutorial then
		category = CustomerConfig.ById.regular
	else
		category = weightedPick(eligibleCategories(data.Reputation), function(c: CustomerConfig.Category): number
			return c.Weight
		end) or CustomerConfig.ById.regular
	end

	local budget = math.floor(rangeRoll(category.Budget))
	local serviceId: string?
	local price: number
	if opts.ServiceId and table.find(data.UnlockedServices, opts.ServiceId) then
		serviceId = opts.ServiceId
		price = priceOf(owner, opts.ServiceId)
	elseif opts.Tutorial and table.find(data.UnlockedServices, "basic_haircut") then
		serviceId = "basic_haircut"
		price = priceOf(owner, "basic_haircut")
	else
		serviceId, price = chooseService(owner, category, budget)
	end
	if not serviceId then
		return nil
	end
	local service = ServiceConfig.ById[serviceId]
	local appearanceCfg = CustomerConfig.Appearance
	local wantsBeard = string.sub(serviceId, 1, 5) == "beard" or serviceId == "vip_package"
	local name = pick(CustomerConfig.Names)

	local accessories = {}
	if rng:NextNumber() < appearanceCfg.GlassesChance then
		table.insert(accessories, "Glasses")
	end
	if rng:NextNumber() < appearanceCfg.WatchChance then
		table.insert(accessories, "Watch")
	end

	local rig = CustomerRig.Acquire({
		Name = name,
		Subtitle = category.Name,
		Skin = pick(appearanceCfg.SkinTones),
		Shirt = pick(appearanceCfg.ShirtColors),
		Pants = pick(appearanceCfg.PantsColors),
		Hair = pick(appearanceCfg.HairColors),
		Beard = wantsBeard or rng:NextNumber() < appearanceCfg.BeardChance,
		Scale = rangeRoll(appearanceCfg.ScaleRange),
		Accessories = accessories,
		Fade = pickArrivalFade(appearanceCfg.ArrivalFades),
	})
	CustomerRig.SetCutFade(rig, HaircutConfig.ServiceFades[serviceId])
	rig.Humanoid.WalkSpeed = category.WalkSpeed

	local id = "C-" .. HttpService:GenerateGUID(false)
	rig.Model:SetAttribute("CustomerId", id)
	rig.Model:SetAttribute("OwnerUserId", owner.UserId)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "GreetPrompt"
	prompt.ActionText = "Greet"
	prompt.ObjectText = name
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt:SetAttribute("OwnerUserId", owner.UserId)
	CollectionService:AddTag(prompt, "OwnerOnlyPrompt")
	prompt.Parent = rig.Root

	local customer: Customer = {
		Id = id,
		Owner = owner,
		Category = category,
		Name = name,
		ServiceId = serviceId,
		Price = math.max(1, math.floor(price)),
		BasePrice = service.BasePrice,
		Budget = math.max(budget, math.floor(price)),
		Patience = if opts.Tutorial then math.huge else rangeRoll(category.Patience),
		Waited = 0,
		Greeted = false,
		Tutorial = opts.Tutorial == true,
		PreferredBarber = nil,
		State = States.Spawning,
		Rig = rig,
		Station = nil,
		QueueSeat = nil,
		AwaitingBarber = false,
		InService = false,
		Outcome = nil,
		Token = 0,
		Alive = true,
		GreetPrompt = prompt,
		SpawnedAt = os.clock(),
	}

	prompt.Triggered:Connect(function(player: Player)
		local limit = NetworkConfig.RateLimits.GreetPrompt
		if not RateLimiter.Allow(player, "GreetPrompt", limit.Max, limit.Window) then
			return
		end
		CustomerService.Greet(player, customer)
	end)

	customers[id] = customer
	local list = byOwner[owner]
	if not list then
		list = {}
		byOwner[owner] = list
	end
	list[id] = customer

	local spawnCF = pick(markers.SidewalkPoints)
	rig.Model:PivotTo(spawnCF * CFrame.new(0, Movement.StandingRootHeight, 0))
	rig.Model.Parent = folder
	pcall(function()
		rig.Root:SetNetworkOwner(nil) -- server simulates NPCs: no client can push them around
	end)
	CustomerRig.SetPatience(rig, nil)
	CustomerRig.SetLoop(rig, "idle")
	prompt.Enabled = true
	updateCount(owner)

	task.spawn(function()
		local startToken = customer.Token
		local ok, err = xpcall(runVisit, debug.traceback, customer, startToken)
		if not ok then
			warn("[CustomerService] visit failed for " .. customer.Name .. ": " .. tostring(err))
			despawn(customer, "Removed")
		elseif customer.Alive and customer.Token == startToken and customer.State ~= States.Leaving then
			warn(string.format("[CustomerService] visit for %s ended early in state %s (token %d)", customer.Name, customer.State, customer.Token))
		end
	end)
	return customer
end

----------------------------------------------------------------------
-- Scheduler: arrivals, patience, queue dispatch
----------------------------------------------------------------------

local function averagePriceRatio(owner: Player): number
	local data = DataService.GetData(owner)
	if not data then
		return 1
	end
	local total, count = 0, 0
	for _, serviceId in data.UnlockedServices do
		local service = ServiceConfig.ById[serviceId]
		if service then
			total += priceOf(owner, serviceId) / service.BasePrice
			count += 1
		end
	end
	return if count > 0 then total / count else 1
end

-- Customers per minute this shop currently attracts (before capacity limits).
function CustomerService.GetDemand(owner: Player): number
	local data = DataService.GetData(owner)
	if not data then
		return 0
	end
	local function modifier(name: string): number?
		local fn = demandModifiers[name]
		if not fn then
			return nil
		end
		local ok, value = pcall(fn, owner)
		return if ok and type(value) == "number" then value else nil
	end
	return BusinessMath.CustomerDemand({
		Reputation = data.Reputation,
		PriceRatio = averagePriceRatio(owner),
		Marketing = modifier("Marketing"),
		Location = modifier("Location"),
		Event = modifier("Event"),
	})
end

-- Later systems (MarketingService, locations, events) plug their multiplier in here.
function CustomerService.RegisterDemandModifier(name: string, provider: (owner: Player) -> number)
	demandModifiers[name] = provider
end

local function tutorialActive(owner: Player): boolean
	local data = DataService.GetData(owner)
	if not data then
		return false
	end
	local step = data.TutorialStep
	return step == TutorialConfig.IndexById.GreetCustomer or step == TutorialConfig.IndexById.CompleteHaircut
end

local function scheduleTick()
	local now = os.clock()
	for _, owner in ShopService.GetOwners() do
		if ShopService.IsOpen(owner) then
			if tutorialActive(owner) then
				-- The tutorial uses one patient, scripted first customer and no random arrivals.
				if countFor(owner) == 0 then
					CustomerService.SpawnFor(owner, { Tutorial = true })
				end
			else
				local due = nextSpawnAt[owner]
				if due == nil then
					nextSpawnAt[owner] = now + CustomerConfig.Demand.MinSpawnInterval
				elseif now >= due then
					CustomerService.SpawnFor(owner)
					nextSpawnAt[owner] = now + BusinessMath.SpawnInterval(CustomerService.GetDemand(owner), rng:NextNumber())
				end
			end
		end
	end
end

-- Gives free chairs to the head of the queue (FIFO).
local function dispatch(owner: Player)
	while true do
		local headId = QueueService.Head(owner)
		if not headId then
			return
		end
		local head = customers[headId]
		if not head or not head.Alive then
			QueueService.Leave(owner, headId)
			continue
		end
		if head.State ~= States.Waiting or head.Station ~= nil then
			return
		end
		local station = StationService.FindFree(owner)
		if not station or not StationService.Reserve(station, head.Id) then
			return
		end
		QueueService.Leave(owner, head.Id)
		head.Station = station
	end
end

local WAITING_STATES = {
	[States.CheckingAvailability] = true,
	[States.RequestingService] = true,
	[States.Waiting] = true,
	[States.MovingToStation] = true,
}

local function patienceTick(dt: number)
	for _, customer in customers do
		if customer.Alive and not customer.Tutorial then
			local waiting = WAITING_STATES[customer.State] == true
			local seatedWaiting = customer.State == States.ReceivingService and customer.AwaitingBarber and not customer.InService
			if waiting or seatedWaiting then
				local rate = if seatedWaiting then Timing.SeatedPatienceRate else 1
				customer.Waited += dt * rate
				local left = 1 - customer.Waited / customer.Patience
				CustomerRig.SetPatience(customer.Rig, left)
				if left <= 0 then
					ReputationService.ApplyWalkout(customer.Owner)
					sendHome(customer, "Walkout", pick(CustomerConfig.Reviews.WalkoutLines))
				end
			end
		end
	end
	for owner in byOwner do
		dispatch(owner)
	end
end

----------------------------------------------------------------------
-- Public API (HaircutService / TutorialService / dev tools)
----------------------------------------------------------------------

function CustomerService.Get(customerId: string): Customer?
	return customers[customerId]
end

function CustomerService.GetCustomers(owner: Player): { Customer }
	local list: { Customer } = {}
	for _, customer in byOwner[owner] or {} do
		table.insert(list, customer)
	end
	table.sort(list, function(a, b)
		return a.SpawnedAt < b.SpawnedAt
	end)
	return list
end

-- The customer sitting in this chair and waiting for a barber, if any.
function CustomerService.GetSeatedAt(station: StationService.Station): Customer?
	local id = station.CustomerId
	local customer = if id then customers[id] else nil
	if customer and customer.Alive and customer.AwaitingBarber and customer.Station == station then
		return customer
	end
	return nil
end

-- The owner welcomes a customer (once). Only the shop owner may greet.
function CustomerService.Greet(player: Player, customer: Customer): boolean
	if player ~= customer.Owner or not customer.Alive or customer.Greeted then
		return false
	end
	if customer.State == States.Leaving or customer.State == States.Despawning then
		return false
	end
	customer.Greeted = true
	customer.GreetPrompt.Enabled = false
	CustomerRig.PlayGesture(customer.Rig, "wave")
	CustomerRig.Say(customer.Rig, "Hey, thanks!", 2.5)
	CustomerService.CustomerGreeted:Fire(customer.Owner, customer)
	return true
end

function CustomerService.BeginService(customer: Customer)
	customer.InService = true
	CustomerRig.SetPatience(customer.Rig, nil)
	if customer.Station then
		StationService.SetPromptEnabled(customer.Station, false)
	end
	refreshStatus(customer)
end

-- Service stopped without finishing: the customer keeps waiting in the chair.
function CustomerService.CancelService(customer: Customer)
	if not customer.Alive then
		return
	end
	customer.InService = false
	if customer.AwaitingBarber and customer.Station then
		StationService.SetPromptEnabled(customer.Station, true)
	end
	refreshStatus(customer)
end

-- Service finished and paid: the brain thread walks them to the desk, reviews and leaves.
function CustomerService.CompleteService(customer: Customer, outcome: Outcome)
	if not customer.Alive or customer.Outcome ~= nil then
		return
	end
	customer.InService = false
	customer.Outcome = outcome
end

function CustomerService.ApplyTool(customer: Customer, sectionName: string, toolId: string)
	if customer.Alive then
		CustomerRig.ApplyTool(customer.Rig, sectionName, toolId)
	end
end

function CustomerService.HasHairSection(customer: Customer, sectionName: string): boolean
	return CustomerRig.HasSection(customer.Rig, sectionName)
end

-- Dev / test: make a customer walk out now.
function CustomerService.ForceWalkout(customer: Customer)
	sendHome(customer, "Walkout", "I can't wait any longer.")
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function setupCollisionGroups()
	PhysicsService:RegisterCollisionGroup("Customers")
	PhysicsService:RegisterCollisionGroup("Players")
	PhysicsService:CollisionGroupSetCollidable("Customers", "Customers", false)
	PhysicsService:CollisionGroupSetCollidable("Customers", "Players", false)

	local function tag(part: Instance)
		if part:IsA("BasePart") then
			part.CollisionGroup = "Players"
		end
	end
	local function onCharacter(character: Model)
		for _, part in character:GetDescendants() do
			tag(part)
		end
		character.DescendantAdded:Connect(tag)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(onCharacter)
		if player.Character then
			onCharacter(player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
end

function CustomerService.Init()
	setupCollisionGroups()
	CustomerRig.Init()

	folder = Instance.new("Folder")
	folder.Name = "Customers"
	folder.Parent = workspace

	-- Owner left / shop destroyed: remove their customers at once (no walking through a deleted shop).
	ShopService.ShopRemoving:Connect(function(owner: Player)
		for _, customer in CustomerService.GetCustomers(owner) do
			despawn(customer, "Removed")
		end
		byOwner[owner] = nil
		nextSpawnAt[owner] = nil
	end)

	ShopService.OpenChanged:Connect(function(owner: Player, open: boolean)
		if open then
			nextSpawnAt[owner] = os.clock() + CustomerConfig.Demand.MinSpawnInterval * 0.5
		end
	end)

	-- A free chair: seat the next queued customer.
	StationService.StationFreed:Connect(function(owner: Player)
		dispatch(owner)
	end)

	-- A chair vanished while reserved: back to the queue if there's room, otherwise home.
	StationService.StationRemoved:Connect(function(_owner: Player, station: StationService.Station, customerId: string?)
		local customer = if customerId then customers[customerId] else nil
		if not customer or not customer.Alive or customer.Station ~= station then
			return
		end
		customer.Station = nil
		customer.AwaitingBarber = false
		customer.InService = false
		if customer.Rig.Seated then
			standAt(customer, station.Approach.Position)
		end
		if customer.Outcome == nil and QueueService.HasRoom(customer.Owner) and setState(customer, States.Waiting) then
			customer.Token += 1
			task.spawn(queueAndServe, customer, customer.Token)
		else
			sendHome(customer, "Removed")
		end
	end)
end

function CustomerService.Start()
	task.spawn(function()
		while true do
			task.wait(1)
			local ok, err = pcall(scheduleTick)
			if not ok then
				warn("[CustomerService] schedule tick failed: " .. tostring(err))
			end
		end
	end)
	task.spawn(function()
		local tick = Timing.PatienceTick
		while true do
			task.wait(tick)
			local ok, err = pcall(patienceTick, tick)
			if not ok then
				warn("[CustomerService] patience tick failed: " .. tostring(err))
			end
		end
	end)
end

return CustomerService
