--!strict
-- Interactive tutorial. PlayerData.TutorialStep indexes Steps; #Steps + 1 means finished.
-- A step whose system is not built yet has Available = false: the tutorial pauses there (card hidden)
-- and resumes automatically once a later milestone flips it on.

export type Step = {
	Id: string,
	Title: string,
	Text: string,
	Available: boolean,
	AutoAdvanceSeconds: number?, -- informational steps advance on their own
}

local steps: { Step } = {
	{
		Id = "OpenShop",
		Title = "Open for business",
		Text = "Open your shop at the Shop Control podium by the door, or with the Open Shop button.",
		Available = true,
	},
	{
		Id = "GreetCustomer",
		Title = "Welcome your first customer",
		Text = "A customer is waiting at the front desk. Walk up to them and Greet them.",
		Available = true,
	},
	{
		Id = "CompleteHaircut",
		Title = "Give your first haircut",
		Text = "Your customer is in the barber chair. Go to the station and Start Haircut.",
		Available = true,
	},
	{
		Id = "ReceivePayment",
		Title = "Get paid",
		Text = "Nice work! Customers pay at the desk, and happier customers tip more.",
		Available = true,
		AutoAdvanceSeconds = 7,
	},
	{
		Id = "BuyUpgrade",
		Title = "Upgrade your equipment",
		Text = "Open the Equipment Store and buy your first upgrade.",
		Available = false, -- M2
	},
	{
		Id = "LaunchAd",
		Title = "Advertise",
		Text = "Launch your first advertising campaign to bring in more customers.",
		Available = false, -- M5
	},
	{
		Id = "HireEmployee",
		Title = "Hire help",
		Text = "When you can afford it, hire your first barber.",
		Available = false, -- M4
	},
}

local indexById: { [string]: number } = {}
for index, step in steps do
	indexById[step.Id] = index
	table.freeze(step)
end

return table.freeze({
	Steps = steps,
	IndexById = indexById,
})
