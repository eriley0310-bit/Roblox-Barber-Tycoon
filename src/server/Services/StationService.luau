--!strict
-- Barber stations of every shop: discovery, customer reservations and barber claims.
-- Reservations are check-and-set without yielding, so two customers (or two barbers) can never
-- hold the same station. Also owns each station's owner-only "Start Haircut" prompt.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local NetworkConfig = require(Shared.Config.NetworkConfig)
local Signal = require(Shared.Utilities.Signal)
local RateLimiter = require(script.Parent.RateLimiter)
local ShopService = require(script.Parent.ShopService)

export type Station = {
	Id: string,
	Owner: Player,
	Model: Model,
	SeatPoint: BasePart,
	BarberSpot: BasePart,
	Approach: BasePart,
	Prompt: ProximityPrompt,
	CustomerId: string?, -- reservation holder
	BarberId: string?, -- "player:<UserId>" now; employee ids in Phase 4
	Removed: boolean,
}

local StationService = {}

-- (owner: Player, station: Station) whenever a reservation is released (a customer may now be seated).
StationService.StationFreed = Signal.new()
-- (player: Player, station: Station) when the owner triggers "Start Haircut". HaircutService handles it.
StationService.StartRequested = Signal.new()
-- (owner: Player, station: Station, customerId: string?) when a station disappears while in use.
StationService.StationRemoved = Signal.new()

local byOwner: { [Player]: { Station } } = {}
local connections: { [Player]: { RBXScriptConnection } } = {}

local function makePrompt(owner: Player, spot: BasePart, stationId: string): ProximityPrompt
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "StartHaircutPrompt"
	prompt.ActionText = "Start Haircut"
	prompt.ObjectText = stationId
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Enabled = false
	prompt:SetAttribute("OwnerUserId", owner.UserId)
	CollectionService:AddTag(prompt, "OwnerOnlyPrompt")
	prompt.Parent = spot
	return prompt
end

local function register(owner: Player, shopModel: Model)
	local list: { Station } = {}
	local conns: { RBXScriptConnection } = {}
	for _, inst in shopModel:GetDescendants() do
		if inst:IsA("Model") and CollectionService:HasTag(inst, "BarberStation") then
			local seatPoint = inst:FindFirstChild("SeatPoint")
			local barberSpot = inst:FindFirstChild("BarberSpot")
			local approach = inst:FindFirstChild("CustomerApproach")
			if seatPoint and seatPoint:IsA("BasePart") and barberSpot and barberSpot:IsA("BasePart") and approach and approach:IsA("BasePart") then
				local id = inst:GetAttribute("StationId")
				local stationId = if type(id) == "string" then id else inst.Name
				local station: Station = {
					Id = stationId,
					Owner = owner,
					Model = inst,
					SeatPoint = seatPoint,
					BarberSpot = barberSpot,
					Approach = approach,
					Prompt = makePrompt(owner, barberSpot, stationId),
					CustomerId = nil,
					BarberId = nil,
					Removed = false,
				}
				table.insert(list, station)
				table.insert(conns, station.Prompt.Triggered:Connect(function(triggeringPlayer: Player)
					if triggeringPlayer ~= owner then
						return
					end
					local limit = NetworkConfig.RateLimits.StationPrompt
					if not RateLimiter.Allow(triggeringPlayer, "StationPrompt", limit.Max, limit.Window) then
						return
					end
					StationService.StartRequested:Fire(triggeringPlayer, station)
				end))
			else
				warn("[StationService] Station " .. inst:GetFullName() .. " is missing navigation markers")
			end
		end
	end
	table.sort(list, function(a, b)
		return a.Id < b.Id
	end)
	byOwner[owner] = list
	connections[owner] = conns
end

local function unregister(owner: Player)
	local list = byOwner[owner]
	byOwner[owner] = nil
	for _, conn in connections[owner] or {} do
		conn:Disconnect()
	end
	connections[owner] = nil
	-- Whole shop going away: mark stations dead but don't fire StationRemoved (CustomerService
	-- despawns that shop's customers itself). StationRemoved is for single stations (build mode).
	if list then
		for _, station in list do
			station.Removed = true
		end
	end
end

-- Re-reads the shop's stations after build mode changed the furniture. Only called while no customer holds a
-- station (FurnitureService requires an empty, closed shop), so nothing is reserved or claimed.
function StationService.Refresh(owner: Player, shopModel: Model)
	for _, station in byOwner[owner] or {} do
		station.Prompt:Destroy()
	end
	unregister(owner)
	register(owner, shopModel)
end

-- True when a customer holds or a barber works at any of the owner's stations.
function StationService.AnyInUse(owner: Player): boolean
	for _, station in byOwner[owner] or {} do
		if station.CustomerId ~= nil or station.BarberId ~= nil then
			return true
		end
	end
	return false
end

-- Removes one station from service (build mode, Phase 3). Its customer is re-queued or sent home.
function StationService.RemoveStation(owner: Player, stationId: string)
	local list = byOwner[owner]
	if not list then
		return
	end
	for index, station in list do
		if station.Id == stationId then
			table.remove(list, index)
			station.Removed = true
			station.Prompt:Destroy()
			if station.CustomerId then
				StationService.StationRemoved:Fire(owner, station, station.CustomerId)
			end
			return
		end
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function StationService.GetStations(owner: Player): { Station }
	return byOwner[owner] or {}
end

function StationService.Get(owner: Player, stationId: string): Station?
	for _, station in StationService.GetStations(owner) do
		if station.Id == stationId then
			return station
		end
	end
	return nil
end

-- First station with no customer reserved, or nil.
function StationService.FindFree(owner: Player): Station?
	for _, station in StationService.GetStations(owner) do
		if station.CustomerId == nil and not station.Removed then
			return station
		end
	end
	return nil
end

function StationService.CountFree(owner: Player): number
	local count = 0
	for _, station in StationService.GetStations(owner) do
		if station.CustomerId == nil and not station.Removed then
			count += 1
		end
	end
	return count
end

-- Atomically reserves the station for a customer. False if already taken or removed.
function StationService.Reserve(station: Station, customerId: string): boolean
	if station.Removed or station.CustomerId ~= nil then
		return false
	end
	station.CustomerId = customerId
	return true
end

-- Releases a reservation, but only for the customer that holds it.
function StationService.Release(station: Station, customerId: string): boolean
	if station.CustomerId ~= customerId then
		return false
	end
	station.CustomerId = nil
	station.Prompt.Enabled = false
	if not station.Removed then
		StationService.StationFreed:Fire(station.Owner, station)
	end
	return true
end

-- Atomically claims the station's working position for a barber (player or employee).
function StationService.ClaimBarber(station: Station, barberId: string): boolean
	if station.Removed or (station.BarberId ~= nil and station.BarberId ~= barberId) then
		return false
	end
	station.BarberId = barberId
	return true
end

function StationService.ReleaseBarber(station: Station, barberId: string)
	if station.BarberId == barberId then
		station.BarberId = nil
	end
end

-- Shows or hides the owner's "Start Haircut" prompt (CustomerService turns it on once seated).
function StationService.SetPromptEnabled(station: Station, enabled: boolean, objectText: string?)
	if station.Removed then
		return
	end
	station.Prompt.Enabled = enabled
	if objectText then
		station.Prompt.ObjectText = objectText
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function StationService.Init()
	ShopService.ShopReady:Connect(register)
	ShopService.ShopRemoving:Connect(function(owner: Player)
		unregister(owner)
	end)
end

function StationService.Start() end

return StationService
