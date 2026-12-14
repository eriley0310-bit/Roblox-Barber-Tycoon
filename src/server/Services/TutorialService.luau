--!strict
-- Interactive tutorial driven by real gameplay events. Progress is PlayerData.TutorialStep (saved).
-- Pushes the current step (with a world target to highlight) to the client; hides itself when the
-- current step belongs to a system that isn't built yet (TutorialConfig Available = false).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local NetworkConfig = require(Shared.Config.NetworkConfig)
local TutorialConfig = require(Shared.Config.TutorialConfig)
local Network = require(Shared.Network.Network)

local CustomerService = require(script.Parent.CustomerService)
local DataService = require(script.Parent.DataService)
local HaircutService = require(script.Parent.HaircutService)
local RateLimiter = require(script.Parent.RateLimiter)
local ShopService = require(script.Parent.ShopService)
local StationService = require(script.Parent.StationService)

local TutorialService = {}

local Index = TutorialConfig.IndexById
local autoAdvanceToken: { [Player]: number } = {}

local function currentStep(player: Player): number?
	local data = DataService.GetData(player)
	return if data then data.TutorialStep else nil
end

-- What the client should highlight for the current step.
local function targetFor(player: Player, stepId: string): Instance?
	if stepId == "OpenShop" then
		local shop = ShopService.GetShopModel(player)
		return if shop then shop:FindFirstChild("ShopControl") else nil
	elseif stepId == "GreetCustomer" then
		for _, customer in CustomerService.GetCustomers(player) do
			if customer.Tutorial then
				return customer.Rig.Model
			end
		end
	elseif stepId == "CompleteHaircut" then
		for _, customer in CustomerService.GetCustomers(player) do
			if customer.Tutorial and customer.Station then
				return customer.Station.Model
			end
		end
		local stations = StationService.GetStations(player)
		return if stations[1] then stations[1].Model else nil
	end
	return nil
end

-- The client-facing view of the current step, or nil when the tutorial is hidden / finished.
local function buildState(player: Player): { [string]: any }?
	local stepIndex = currentStep(player)
	if not stepIndex then
		return nil
	end
	local step = TutorialConfig.Steps[stepIndex]
	if not step or not step.Available then
		return nil
	end
	local available = 0
	for _, s in TutorialConfig.Steps do
		if s.Available then
			available += 1
		end
	end
	return {
		Id = step.Id,
		Index = stepIndex,
		Total = available,
		Title = step.Title,
		Text = step.Text,
		Target = targetFor(player, step.Id),
	}
end

function TutorialService.Push(player: Player)
	if DataService.IsLoaded(player) then
		Network.Event("TutorialUpdated"):FireClient(player, buildState(player))
	end
end

local function setStep(player: Player, stepIndex: number)
	local data = DataService.GetData(player)
	if not data or data.TutorialStep == stepIndex then
		return
	end
	data.TutorialStep = stepIndex
	DataService.MarkDirty(player)
	TutorialService.Push(player)

	local step = TutorialConfig.Steps[stepIndex]
	if step and step.Available and step.AutoAdvanceSeconds then
		local token = (autoAdvanceToken[player] or 0) + 1
		autoAdvanceToken[player] = token
		task.delay(step.AutoAdvanceSeconds, function()
			if autoAdvanceToken[player] == token and currentStep(player) == stepIndex then
				setStep(player, stepIndex + 1)
			end
		end)
	end
end

-- Moves on only if the player is exactly at `fromId` (events can't skip ahead or go backwards).
local function advanceFrom(player: Player, fromId: string)
	local from = Index[fromId]
	if currentStep(player) == from then
		setStep(player, from + 1)
	end
end

function TutorialService.Init()
	DataService.OnProfileReleasing(function(player: Player)
		autoAdvanceToken[player] = nil
	end)

	-- Connected in Init: a player already in the server can load before Start runs.
	ShopService.ShopReady:Connect(function(player: Player)
		-- Resume an interrupted informational step.
		local step = currentStep(player)
		if step == Index.ReceivePayment then
			setStep(player, Index.ReceivePayment + 1)
		else
			TutorialService.Push(player)
		end
	end)
end

function TutorialService.Start()
	-- Late-joining client UI asks for the current step.
	Network.Function("GetTutorial").OnServerInvoke = function(player: Player)
		local limit = NetworkConfig.RateLimits.GetState
		if not RateLimiter.Allow(player, "GetTutorial", limit.Max, limit.Window) then
			return { ok = false, error = "RateLimited" }
		end
		if not DataService.IsLoaded(player) then
			return { ok = false, error = "NotLoaded" }
		end
		return { ok = true, state = buildState(player) }
	end

	ShopService.OpenChanged:Connect(function(player: Player, open: boolean)
		if open then
			advanceFrom(player, "OpenShop")
		end
	end)

	CustomerService.CustomerArrived:Connect(function(owner: Player)
		if currentStep(owner) == Index.GreetCustomer then
			TutorialService.Push(owner) -- target is now the customer at the desk
		end
	end)

	CustomerService.CustomerGreeted:Connect(function(owner: Player)
		advanceFrom(owner, "GreetCustomer")
	end)

	CustomerService.CustomerSeated:Connect(function(owner: Player)
		if currentStep(owner) == Index.CompleteHaircut then
			TutorialService.Push(owner) -- target is now the occupied station
		end
	end)

	HaircutService.Completed:Connect(function(player: Player)
		-- A player who skipped the greeting still completes the haircut step.
		local step = currentStep(player)
		if step == Index.GreetCustomer or step == Index.CompleteHaircut then
			setStep(player, Index.ReceivePayment)
		end
	end)
end

return TutorialService
