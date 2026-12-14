--!strict
-- Persistence tuning. Bump SchemaVersion and add a migration in server/Data/Migrations.luau
-- whenever the stored shape changes incompatibly.

return table.freeze({
	StoreName = "BarberShopTycoon_PlayerData_v1",
	KeyPrefix = "Player_",
	SchemaVersion = 1,

	AutosaveInterval = 120, -- seconds between autosave sweeps
	AutosaveStagger = 0.5, -- seconds between individual player saves in a sweep
	MinRequestBudget = 5, -- skip autosaves when UpdateAsync budget is below this

	MaxRetries = 5,
	RetryBaseDelay = 1, -- exponential backoff: 1, 2, 4, 8...

	SessionLockTimeout = 300, -- seconds before another server may steal a stale lock
	MaxLockWaits = 6,
	LockRetryDelay = 5,

	ShutdownTimeout = 25, -- BindToClose gives ~30s; stay under it

	-- In Studio without "Enable Studio Access to API Services", fall back to in-memory
	-- data so the game stays testable. Never used in live servers.
	StudioFallbackInMemory = true,
})
