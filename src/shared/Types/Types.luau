--!strict
-- Shared type definitions. Keep these in sync with docs/ARCHITECTURE.md (data schema).

export type LedgerEntry = {
	Id: string,
	Time: number,
	Kind: string, -- "Revenue" | "Expense"
	Amount: number,
	Category: string,
	Reason: string,
	Balance: number, -- cash after this transaction
}

export type DailyStats = {
	Day: string, -- UTC date "YYYY-MM-DD"
	Revenue: number,
	Expenses: number,
	CustomersServed: number,
}

export type PlayerData = {
	SchemaVersion: number,
	FirstJoin: number,
	LastSave: number,

	-- Economy
	Cash: number,
	LifetimeRevenue: number,
	LifetimeExpenses: number,
	CustomersServed: number,
	RevenueByCategory: { [string]: number },
	ExpensesByCategory: { [string]: number },
	Daily: DailyStats,
	Ledger: { LedgerEntry },

	-- Progression
	Reputation: number,
	RankIndex: number,
	Achievements: { [string]: boolean },
	TutorialStep: number,

	-- Business state (containers reserved now so schema v1 does not need migrating in later phases)
	OwnedEquipment: { string },
	FurnitureInventory: { [string]: number },
	FurniturePlacements: { any },
	Employees: { any },
	UnlockedServices: { string },
	ServicePrices: { [string]: number },
	Campaigns: { any },
	RetailInventory: { [string]: number },
	Expansions: { string },
	OwnedLocations: { string },

	Settings: { [string]: any },
}

-- Snapshot replicated to the client HUD. Read-only on the client.
export type HudState = {
	Cash: number,
	Reputation: number,
	RankName: string,
	ShopOpen: boolean,
	CustomersInShop: number,
	DailyRevenue: number,
	DailyExpenses: number,
}

return {}
