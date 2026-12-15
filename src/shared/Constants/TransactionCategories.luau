--!strict
-- Allowed ledger categories. EconomyService rejects anything not listed here.

return table.freeze({
	Revenue = table.freeze({
		Haircut = true,
		PremiumService = true,
		BeardGrooming = true,
		Tips = true,
		Retail = true,
		VIP = true,
		Membership = true,
		Reward = true, -- quests / achievements / recovery grants
		FurnitureSale = true, -- part refund when selling furniture in build mode
	}),
	Expense = table.freeze({
		Equipment = true,
		Furniture = true,
		Hiring = true,
		Salary = true,
		Advertising = true,
		Rent = true,
		Utilities = true,
		Maintenance = true,
		Inventory = true,
		Expansion = true,
	}),
})
