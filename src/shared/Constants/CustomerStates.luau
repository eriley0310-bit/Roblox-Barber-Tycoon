--!strict
-- Customer finite state machine: the states and the only transitions allowed between them.
-- CustomerService refuses anything else and sends the customer home instead.

local S = table.freeze({
	Spawning = "Spawning",
	ApproachingShop = "ApproachingShop",
	EnteringShop = "EnteringShop",
	CheckingAvailability = "CheckingAvailability",
	RequestingService = "RequestingService",
	Waiting = "Waiting",
	MovingToStation = "MovingToStation",
	ReceivingService = "ReceivingService",
	Paying = "Paying",
	Reviewing = "Reviewing",
	Leaving = "Leaving",
	Despawning = "Despawning",
})

local transitions: { [string]: { [string]: boolean } } = {
	[S.Spawning] = { [S.ApproachingShop] = true, [S.Despawning] = true },
	[S.ApproachingShop] = { [S.EnteringShop] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.EnteringShop] = { [S.CheckingAvailability] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.CheckingAvailability] = { [S.RequestingService] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.RequestingService] = { [S.MovingToStation] = true, [S.Waiting] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.Waiting] = { [S.MovingToStation] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.MovingToStation] = { [S.ReceivingService] = true, [S.Waiting] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.ReceivingService] = { [S.Paying] = true, [S.Waiting] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.Paying] = { [S.Reviewing] = true, [S.Leaving] = true, [S.Despawning] = true },
	[S.Reviewing] = { [S.Leaving] = true, [S.Despawning] = true },
	[S.Leaving] = { [S.Despawning] = true },
	[S.Despawning] = {},
}

for _, targets in transitions do
	table.freeze(targets)
end

local function canTransition(from: string, to: string): boolean
	local targets = transitions[from]
	return targets ~= nil and targets[to] == true
end

-- Short player-facing status for the customer's overhead label.
local labels: { [string]: string } = {
	[S.Spawning] = "",
	[S.ApproachingShop] = "Heading in",
	[S.EnteringShop] = "Arriving",
	[S.CheckingAvailability] = "At the desk",
	[S.RequestingService] = "Deciding",
	[S.Waiting] = "Waiting",
	[S.MovingToStation] = "Going to chair",
	[S.ReceivingService] = "In the chair",
	[S.Paying] = "Paying",
	[S.Reviewing] = "Reviewing",
	[S.Leaving] = "Leaving",
	[S.Despawning] = "",
}

return table.freeze({
	States = S,
	Transitions = table.freeze(transitions),
	CanTransition = canTransition,
	Labels = table.freeze(labels),
})
