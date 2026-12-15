--!strict
-- Interactive haircut sessions. The server owns the session: it hands the client the stage plan,
-- validates every tool pick and hit (ownership, order, timing, distance, rate), applies the visible
-- hair change, then computes satisfaction, payment and tip itself. Payment is granted exactly once
-- per session (session flag + EconomyService idempotency key).
--
-- Trust boundary: the client reports how accurate each timing hit was (0..1). That value only
-- shifts satisfaction/tips within bounds; prices and payments never come from the client, and hits
-- faster than Timing.MinHitInterval are rejected, so a cheat gains at most a better tip.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CustomerConfig = require(Shared.Config.CustomerConfig)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local NetworkConfig = require(Shared.Config.NetworkConfig)
local ServiceConfig = require(Shared.Config.ServiceConfig)
local ErrorMessages = require(Shared.Constants.ErrorMessages)
local Network = require(Shared.Network.Network)
local BusinessMath = require(Shared.Utilities.BusinessMath)
local Format = require(Shared.Utilities.Format)
local Signal = require(Shared.Utilities.Signal)
local Validate = require(Shared.Utilities.Validate)
local EquipmentMath = require(Shared.Utilities.EquipmentMath)

local CustomerService = require(script.Parent.CustomerService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local EquipmentService = require(script.Parent.EquipmentService)
local RateLimiter = require(script.Parent.RateLimiter)
local ReputationService = require(script.Parent.ReputationService)
local ShopService = require(script.Parent.ShopService)
local StationService = require(script.Parent.StationService)

type Session = {
	Id: string,
	Player: Player,
	BarberId: string,
	Customer: CustomerService.Customer,
	Station: StationService.Station,
	Service: ServiceConfig.Service,
	Stages: { HaircutConfig.Stage },
	StageIndex: number,
	SectionIndex: number,
	ToolSelected: boolean,
	Hits: { number },
	WrongTools: number,
	OptionalDone: boolean,
	EquipmentQuality: number, -- average quality of the tools this cut uses, fixed at the start
	StartedAt: number,
	LastHitAt: number,
	Ended: boolean,
	Character: Model?,
	SavedWalkSpeed: number?,
	SavedJumpHeight: number?,
	SavedJumpPower: number?,
}

export type Result = {
	Completed: boolean,
	Reason: string?,
	Paid: number?,
	Tip: number?,
	Stars: number?,
	Satisfaction: number?,
	Accuracy: number?,
	Review: string?,
}

local HaircutService = {}

-- (player, result: Result, customer) after a paid, completed haircut. TutorialService listens.
HaircutService.Completed = Signal.new()

local sessions: { [Player]: Session } = {}
local rng = Random.new()

local VALID_ACTIONS = { Tool = true, Hit = true, Skip = true, Cancel = true }

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function notify(player: Player, text: string, kind: string)
	Network.Event("Notify"):FireClient(player, text, kind)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function humanoidOf(character: Model?): Humanoid?
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function distanceToStation(player: Player, station: StationService.Station): number
	local root = rootOf(player)
	if not root then
		return math.huge
	end
	return (root.Position - station.BarberSpot.Position).Magnitude
end

-- Stages for this customer: beard steps are dropped if they somehow have no beard.
local function planStages(serviceId: string, customer: CustomerService.Customer): { HaircutConfig.Stage }
	local plan: { HaircutConfig.Stage } = {}
	for _, stage in HaircutConfig.Stages[serviceId] or {} do
		local sections: { string } = {}
		for _, section in stage.Sections do
			if CustomerService.HasHairSection(customer, section) then
				table.insert(sections, section)
			end
		end
		if #sections > 0 then
			table.insert(plan, { Tool = stage.Tool, Sections = sections, Optional = stage.Optional })
		end
	end
	return plan
end

local function lockBarber(session: Session)
	local character = session.Player.Character
	local humanoid = humanoidOf(character)
	session.Character = character
	if humanoid then
		session.SavedWalkSpeed = humanoid.WalkSpeed
		session.SavedJumpHeight = humanoid.JumpHeight
		session.SavedJumpPower = humanoid.JumpPower
		humanoid.WalkSpeed = 0
		humanoid.JumpHeight = 0
		humanoid.JumpPower = 0
	end
	if character then
		local spot = session.Station.BarberSpot.Position
		local seat = session.Station.SeatPoint.Position
		local standAt = spot + Vector3.new(0, 3, 0)
		character:PivotTo(CFrame.lookAt(standAt, Vector3.new(seat.X, standAt.Y, seat.Z)))
	end
end

local function unlockBarber(session: Session)
	local character = session.Character
	if not character or character ~= session.Player.Character then
		return -- respawned: the new character already has default movement
	end
	local humanoid = humanoidOf(character)
	if humanoid then
		humanoid.WalkSpeed = session.SavedWalkSpeed or 16
		humanoid.JumpHeight = session.SavedJumpHeight or 7.2
		humanoid.JumpPower = session.SavedJumpPower or 50
	end
end

-- Each stage carries its own timing: the service's difficulty, scaled by the level of that stage's tool.
local function stagePayload(player: Player, stages: { HaircutConfig.Stage }, difficulty: number): { any }
	local list = {}
	for _, stage in stages do
		local tool = HaircutConfig.ToolsById[stage.Tool]
		local zoneWidth, sweepPeriod = EquipmentMath.Timing(
			HaircutConfig.Timing.ZoneWidth[difficulty],
			HaircutConfig.Timing.SweepPeriod[difficulty],
			EquipmentService.GetLevel(player, stage.Tool)
		)
		table.insert(list, {
			ZoneWidth = zoneWidth,
			SweepPeriod = sweepPeriod,
			Hint = tool.Hint,
			Tool = tool.Id, -- shown to the player: the challenge is the timing, not guessing the tool
			ToolName = tool.Name,
			Sections = table.clone(stage.Sections),
			Optional = stage.Optional == true,
		})
	end
	return list
end

local function equipmentQuality(player: Player, stages: { HaircutConfig.Stage }): number
	local total = 0
	for _, stage in stages do
		total += EquipmentMath.Quality(EquipmentService.GetLevel(player, stage.Tool))
	end
	return if #stages > 0 then total / #stages else EquipmentMath.Quality(1)
end

local function sendUpdate(session: Session, kind: string, extra: { [string]: any }?)
	local update: { [string]: any } = {
		Kind = kind,
		StageIndex = session.StageIndex,
		SectionIndex = session.SectionIndex,
		ToolSelected = session.ToolSelected,
	}
	if extra then
		for key, value in extra do
			update[key] = value
		end
	end
	Network.Event("HaircutUpdate"):FireClient(session.Player, session.Id, update)
end

local function endSession(session: Session, result: Result, notifyClient: boolean)
	sessions[session.Player] = nil
	StationService.ReleaseBarber(session.Station, session.BarberId)
	unlockBarber(session)
	if notifyClient and session.Player.Parent == Players then
		Network.Event("HaircutEnded"):FireClient(session.Player, session.Id, result)
	end
end

local function cancel(session: Session, reason: string, notifyClient: boolean)
	if session.Ended then
		return
	end
	session.Ended = true
	CustomerService.CancelService(session.Customer)
	endSession(session, { Completed = false, Reason = reason }, notifyClient)
end

local function composeReview(satisfaction: number, customer: CustomerService.Customer, priceRatio: number): string
	local reviews = CustomerConfig.Reviews
	local line = "Thanks!"
	for _, band in reviews.Bands do
		if satisfaction >= band.MinSatisfaction then
			line = band.Lines[rng:NextInteger(1, #band.Lines)]
			break
		end
	end
	local reason: string? = nil
	if customer.Patience < math.huge and customer.Waited > customer.Patience * 0.6 then
		reason = reviews.Reasons.LongWait
	elseif priceRatio > 1.3 then
		reason = reviews.Reasons.Expensive
	elseif priceRatio < 0.85 and satisfaction >= 60 then
		reason = reviews.Reasons.Bargain
	elseif customer.Greeted and satisfaction >= 65 then
		reason = reviews.Reasons.Greeted
	end
	return if reason then line .. " " .. reason else line
end

----------------------------------------------------------------------
-- Completion (payment happens here, exactly once)
----------------------------------------------------------------------

local function complete(session: Session)
	if session.Ended then
		return
	end
	session.Ended = true -- set before anything else so no second completion can start

	local player = session.Player
	local customer = session.Customer
	local cfg = HaircutConfig.Session

	local accuracy = 0
	for _, hit in session.Hits do
		accuracy += hit
	end
	accuracy = if #session.Hits > 0 then accuracy / #session.Hits else 0
	accuracy = math.clamp(accuracy - session.WrongTools * cfg.WrongToolPenalty, 0, 1)
	local elapsed = os.clock() - session.StartedAt
	if elapsed < session.Service.BaseDuration * cfg.MinDurationFraction then
		accuracy = math.min(accuracy, cfg.TooFastAccuracyCap)
	end

	local price = customer.Price
	local priceRatio = price / math.max(customer.BasePrice, 1)
	local breakdown = BusinessMath.Satisfaction({
		Accuracy = accuracy,
		EquipmentQuality = session.EquipmentQuality,
		OptionalDone = session.OptionalDone,
		Expectation = customer.Category.Expectation,
		SatisfactionPotential = session.Service.SatisfactionPotential,
		Waited = customer.Waited,
		Patience = customer.Patience,
		PriceRatio = priceRatio,
		PriceSensitivity = customer.Category.PriceSensitivity,
		Greeted = customer.Greeted,
	})
	local satisfaction = breakdown.Total
	local stars = BusinessMath.Stars(satisfaction)
	local tip = BusinessMath.Tip(price, satisfaction, customer.Category, rng:NextNumber(), rng:NextNumber())

	local paid = 0
	local okPay, payErr = EconomyService.Earn(player, price, session.Service.RevenueCategory or "Haircut", session.Service.Name .. " for " .. customer.Name, "svc:" .. session.Id)
	if okPay then
		paid = price
	else
		warn("[HaircutService] Payment failed for " .. session.Id .. ": " .. tostring(payErr))
	end
	local tipped = 0
	if okPay and tip > 0 then
		local okTip = EconomyService.Earn(player, tip, "Tips", "Tip from " .. customer.Name, "tip:" .. session.Id)
		if okTip then
			tipped = tip
		end
	end
	if okPay then
		EconomyService.RecordCustomerServed(player)
		ReputationService.ApplyVisit(player, satisfaction)
	end

	local review = composeReview(satisfaction, customer, priceRatio)
	CustomerService.CompleteService(customer, {
		Satisfaction = satisfaction,
		Stars = stars,
		Review = review,
		Paid = paid,
		Tip = tipped,
	})

	local result: Result = {
		Completed = true,
		Paid = paid,
		Tip = tipped,
		Stars = stars,
		Satisfaction = math.floor(satisfaction + 0.5),
		Accuracy = math.floor(accuracy * 100 + 0.5),
		Review = review,
	}
	endSession(session, result, true)

	local summary = string.format("+%s", Format.Money(paid))
	if tipped > 0 then
		summary ..= string.format(" (+%s tip)", Format.Money(tipped))
	end
	notify(player, string.format("%s  %.1f stars from %s", summary, stars, customer.Name), "success")
	HaircutService.Completed:Fire(player, result, customer)
end

----------------------------------------------------------------------
-- Start / actions
----------------------------------------------------------------------

-- Starts a session for the owner at a station. Returns (ok, errorCode).
function HaircutService.RequestStart(player: Player, station: StationService.Station): (boolean, string?)
	if sessions[player] then
		return false, "AlreadyCutting"
	end
	if station.Owner ~= player then
		return false, "NotOwner"
	end
	if not DataService.IsLoaded(player) then
		return false, "NotLoaded"
	end
	local customer = CustomerService.GetSeatedAt(station)
	if not customer then
		return false, "NoCustomer"
	end
	if customer.InService then
		return false, "StationBusy"
	end
	if distanceToStation(player, station) > HaircutConfig.Session.StartDistance then
		return false, "TooFar"
	end
	local barberId = "player:" .. player.UserId
	if not StationService.ClaimBarber(station, barberId) then
		return false, "StationBusy"
	end
	local service = ServiceConfig.ById[customer.ServiceId]
	local stages = planStages(customer.ServiceId, customer)
	if not service or #stages == 0 then
		StationService.ReleaseBarber(station, barberId)
		return false, "Unknown"
	end

	local session: Session = {
		Id = "H-" .. HttpService:GenerateGUID(false),
		Player = player,
		BarberId = barberId,
		Customer = customer,
		Station = station,
		Service = service,
		Stages = stages,
		StageIndex = 1,
		SectionIndex = 1,
		ToolSelected = false,
		Hits = {},
		WrongTools = 0,
		OptionalDone = false,
		EquipmentQuality = equipmentQuality(player, stages),
		StartedAt = os.clock(),
		LastHitAt = 0,
		Ended = false,
		Character = nil,
		SavedWalkSpeed = nil,
		SavedJumpHeight = nil,
		SavedJumpPower = nil,
	}
	sessions[player] = session
	CustomerService.BeginService(customer)
	lockBarber(session)

	local difficulty = math.clamp(service.Difficulty, 1, 5)
	local tray = {}
	for _, toolId in HaircutConfig.TrayOrder do
		local tool = HaircutConfig.ToolsById[toolId]
		table.insert(tray, { Id = tool.Id, Name = tool.Name })
	end
	Network.Event("HaircutStarted"):FireClient(player, session.Id, {
		ServiceName = service.Name,
		CustomerName = customer.Name,
		CategoryName = customer.Category.Name,
		Price = customer.Price,
		Stages = stagePayload(player, stages, difficulty),
		Tray = tray,
		-- Fallbacks only: each stage has its own timing.
		SweepPeriod = HaircutConfig.Timing.SweepPeriod[difficulty],
		ZoneWidth = HaircutConfig.Timing.ZoneWidth[difficulty],
		MinHitInterval = HaircutConfig.Timing.MinHitInterval,
		CustomerModel = customer.Rig.Model,
		Head = customer.Rig.Head,
	})
	return true, nil
end

-- Handles one client action. Public so the Studio test bridge drives the exact same validated path.
function HaircutService.HandleAction(player: Player, sessionId: any, action: any, value: any)
	local limit = NetworkConfig.RateLimits.HaircutAction
	if not RateLimiter.Allow(player, "HaircutAction", limit.Max, limit.Window) then
		return
	end
	if not Validate.IsNonEmptyString(sessionId, 64) or type(action) ~= "string" or not VALID_ACTIONS[action] then
		return
	end
	local session = sessions[player]
	if not session or session.Id ~= sessionId or session.Ended then
		return
	end
	if not session.Customer.Alive or session.Customer.Station ~= session.Station then
		cancel(session, "CustomerLeft", true)
		return
	end
	if distanceToStation(player, session.Station) > HaircutConfig.Session.MaxBarberDistance then
		cancel(session, "TooFar", true)
		notify(player, ErrorMessages.Get("TooFar"), "error")
		return
	end

	if action == "Cancel" then
		cancel(session, "Cancelled", true)
		return
	end

	local stage = session.Stages[session.StageIndex]
	if not stage then
		return
	end

	if action == "Skip" then
		if stage.Optional then
			complete(session)
		end
		return
	end

	if action == "Tool" then
		if type(value) ~= "string" or not HaircutConfig.ToolsById[value] or session.ToolSelected then
			return
		end
		if value == stage.Tool then
			session.ToolSelected = true
			sendUpdate(session, "ToolOk", { Tool = value })
		else
			session.WrongTools += 1
			sendUpdate(session, "WrongTool", { Tool = value, Expected = stage.Tool })
		end
		return
	end

	-- action == "Hit"
	if not session.ToolSelected or not Validate.IsFiniteNumber(value) then
		return
	end
	local now = os.clock()
	if now - session.LastHitAt < HaircutConfig.Timing.MinHitInterval then
		return
	end
	session.LastHitAt = now
	local accuracy = math.clamp(value :: number, 0, 1)
	table.insert(session.Hits, accuracy)

	local section = stage.Sections[session.SectionIndex]
	CustomerService.ApplyTool(session.Customer, section, stage.Tool)

	session.SectionIndex += 1
	if session.SectionIndex > #stage.Sections then
		if stage.Optional then
			session.OptionalDone = true
		end
		session.StageIndex += 1
		session.SectionIndex = 1
		session.ToolSelected = false
	end
	if session.StageIndex > #session.Stages then
		complete(session)
		return
	end
	sendUpdate(session, "Hit", { Accuracy = accuracy, Section = section })
end

function HaircutService.GetSession(player: Player): Session?
	return sessions[player]
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function HaircutService.Init()
	StationService.StartRequested:Connect(function(player: Player, station: StationService.Station)
		local ok, code = HaircutService.RequestStart(player, station)
		if not ok then
			notify(player, ErrorMessages.Get(code), "error")
		end
	end)

	-- Customer gone mid-session (walkout can't happen in service, but removal can).
	CustomerService.CustomerLeft:Connect(function(owner: Player, customer: CustomerService.Customer)
		local session = sessions[owner]
		if session and session.Customer == customer then
			cancel(session, "CustomerLeft", true)
		end
	end)

	ShopService.ShopRemoving:Connect(function(owner: Player)
		local session = sessions[owner]
		if session then
			cancel(session, "ShopClosed", false)
		end
	end)
end

function HaircutService.Start()
	Network.Event("HaircutAction").OnServerEvent:Connect(HaircutService.HandleAction)

	-- Respawn / reset mid-cut cancels the session (the customer keeps waiting).
	local function watch(player: Player)
		player.CharacterRemoving:Connect(function()
			local session = sessions[player]
			if session then
				cancel(session, "Respawned", true)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end

	-- Abandoned sessions time out.
	task.spawn(function()
		while true do
			task.wait(2)
			local now = os.clock()
			for _, session in sessions do
				if session.Ended then
					continue
				end
				if now - session.StartedAt > HaircutConfig.Session.MaxSessionSeconds then
					cancel(session, "TimedOut", true)
				elseif not session.Customer.Alive or session.Customer.Station ~= session.Station then
					cancel(session, "CustomerLeft", true)
				end
			end
		end
	end)
end

return HaircutService
