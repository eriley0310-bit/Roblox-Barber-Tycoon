--!strict
-- Waiting order per shop. Each queued customer holds one waiting seat; capacity = number of seats
-- (furniture in Phase 3 adds more). First come, first served.

local CollectionService = game:GetService("CollectionService")

local ShopService = require(script.Parent.ShopService)

type Queue = {
	Seats: { BasePart }, -- ordered by WaitingIndex
	Order: { string }, -- customer ids, head first
	SeatOf: { [string]: number }, -- customer id -> seat index
	Occupant: { [number]: string }, -- seat index -> customer id
}

local QueueService = {}

local queues: { [Player]: Queue } = {}

local function register(owner: Player, shopModel: Model)
	local seats: { BasePart } = {}
	for _, inst in shopModel:GetDescendants() do
		if inst:IsA("BasePart") and CollectionService:HasTag(inst, "WaitingSeat") then
			table.insert(seats, inst)
		end
	end
	table.sort(seats, function(a, b)
		local ai = a:GetAttribute("WaitingIndex")
		local bi = b:GetAttribute("WaitingIndex")
		return (if type(ai) == "number" then ai else 0) < (if type(bi) == "number" then bi else 0)
	end)
	queues[owner] = { Seats = seats, Order = {}, SeatOf = {}, Occupant = {} }
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function QueueService.Capacity(owner: Player): number
	local queue = queues[owner]
	return if queue then #queue.Seats else 0
end

function QueueService.Count(owner: Player): number
	local queue = queues[owner]
	return if queue then #queue.Order else 0
end

function QueueService.HasRoom(owner: Player): boolean
	return QueueService.Count(owner) < QueueService.Capacity(owner)
end

-- Adds the customer to the back of the queue and gives them a free seat. Returns the seat, or nil when full.
function QueueService.Join(owner: Player, customerId: string): BasePart?
	local queue = queues[owner]
	if not queue then
		return nil
	end
	local existing = queue.SeatOf[customerId]
	if existing then
		return queue.Seats[existing]
	end
	for index, seat in queue.Seats do
		if queue.Occupant[index] == nil then
			queue.Occupant[index] = customerId
			queue.SeatOf[customerId] = index
			table.insert(queue.Order, customerId)
			return seat
		end
	end
	return nil
end

-- Removes the customer wherever they are in the queue (served, walked out or despawned).
function QueueService.Leave(owner: Player, customerId: string)
	local queue = queues[owner]
	if not queue then
		return
	end
	local index = queue.SeatOf[customerId]
	if index then
		queue.Occupant[index] = nil
		queue.SeatOf[customerId] = nil
	end
	local position = table.find(queue.Order, customerId)
	if position then
		table.remove(queue.Order, position)
	end
end

-- Re-reads the shop's waiting seats after build mode changed the furniture (only while the queue is empty).
function QueueService.Refresh(owner: Player, shopModel: Model)
	register(owner, shopModel)
end

function QueueService.Head(owner: Player): string?
	local queue = queues[owner]
	return if queue then queue.Order[1] else nil
end

function QueueService.Position(owner: Player, customerId: string): number?
	local queue = queues[owner]
	return if queue then table.find(queue.Order, customerId) else nil
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function QueueService.Init()
	ShopService.ShopReady:Connect(register)
	ShopService.ShopRemoving:Connect(function(owner: Player)
		queues[owner] = nil
	end)
end

function QueueService.Start() end

return QueueService
