--!strict
-- Player persistence: session-locked DataStore profiles with retry, autosave and shutdown saves.
-- Gameplay services must only touch data through GetData() and must call MarkDirty() after changes.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local DataConfig = require(Shared.Config.DataConfig)
local Types = require(Shared.Types.Types)
local TableUtil = require(Shared.Utilities.TableUtil)
local DefaultData = require(script.Parent.Parent.Data.DefaultData)
local Migrations = require(script.Parent.Parent.Data.Migrations)

type PlayerData = Types.PlayerData

type Profile = {
	Player: Player,
	Data: PlayerData,
	Persistent: boolean, -- false only for the Studio in-memory fallback
	Dirty: boolean,
	Version: number, -- bumped on every MarkDirty, so a save never clears newer changes
	Saving: boolean,
	Released: boolean,
}

local DataService = {}

local profiles: { [Player]: Profile } = {}
local loadedCallbacks: { (player: Player, data: PlayerData) -> () } = {}
local releasingCallbacks: { (player: Player) -> () } = {}
-- Final saves still in flight. BindToClose waits on this, because a player who left just before shutdown is
-- already gone from `profiles` while their save runs.
local releasesInFlight = 0
local store: DataStore? = nil

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function keyFor(userId: number): string
	return DataConfig.KeyPrefix .. tostring(userId)
end

local function isLockedByOther(record: any): boolean
	local lock = record and record.SessionLock
	if type(lock) ~= "table" then
		return false
	end
	return lock.JobId ~= game.JobId and (os.time() - (lock.Time or 0)) < DataConfig.SessionLockTimeout
end

-- Runs fn with exponential backoff. Returns true if fn eventually succeeded.
local function withRetry(label: string, fn: () -> ()): boolean
	for attempt = 1, DataConfig.MaxRetries do
		local ok, err = pcall(fn)
		if ok then
			return true
		end
		warn(string.format("[DataService] %s failed (attempt %d/%d): %s", label, attempt, DataConfig.MaxRetries, tostring(err)))
		if attempt < DataConfig.MaxRetries then
			task.wait(DataConfig.RetryBaseDelay * 2 ^ (attempt - 1))
		end
	end
	return false
end

local function isFiniteNonNegative(value: any): boolean
	return type(value) == "number" and value == value and value >= 0 and value < math.huge
end

-- Structural sanity check run after migration + reconcile. A failing save is never overwritten.
local function isValidData(data: any): boolean
	if type(data) ~= "table" then
		return false
	end
	return isFiniteNonNegative(data.Cash)
		and isFiniteNonNegative(data.LifetimeRevenue)
		and isFiniteNonNegative(data.LifetimeExpenses)
		and isFiniteNonNegative(data.Reputation)
		and type(data.RankIndex) == "number"
		and type(data.Ledger) == "table"
		and type(data.Daily) == "table"
		and type(data.OwnedEquipment) == "table"
end

----------------------------------------------------------------------
-- Load
----------------------------------------------------------------------

-- Returns the processed PlayerData, or nil when the player must not play (load failed).
local function loadData(player: Player): PlayerData?
	local key = keyFor(player.UserId)
	local lockWaits = 0

	while player.Parent == Players do
		local stored: any = nil
		local locked = false

		local ok = withRetry("load " .. key, function()
			locked = false
			stored = nil
			local dataStore = store :: DataStore
			dataStore:UpdateAsync(key, function(old: any)
				if old ~= nil and type(old) ~= "table" then
					error("Corrupt record (not a table)")
				end
				if isLockedByOther(old) then
					locked = true
					return nil -- cancel the write
				end
				local record: any = old or {}
				record.SessionLock = { JobId = game.JobId, Time = os.time() }
				stored = record.Data
				return record
			end)
		end)

		if ok and locked then
			lockWaits += 1
			if lockWaits > DataConfig.MaxLockWaits then
				warn("[DataService] Session lock never released for " .. key)
				return nil
			end
			task.wait(DataConfig.LockRetryDelay)
		elseif ok then
			local processOk, result = pcall(function(): PlayerData
				local fresh = DefaultData.new()
				if stored == nil then
					return fresh
				end
				local data: any = TableUtil.DeepCopy(stored)
				Migrations.Run(data, DataConfig.SchemaVersion)
				TableUtil.Reconcile(data, fresh :: any)
				if not isValidData(data) then
					error("Save failed validation")
				end
				return data :: PlayerData
			end)
			if not processOk then
				-- Do not fall back to defaults: that would overwrite a recoverable save.
				warn(string.format("[DataService] Could not process save for %s: %s", key, tostring(result)))
				-- Release the lock we just took so a fixed server can read it.
				task.spawn(function()
					pcall(function()
						(store :: DataStore):UpdateAsync(key, function(old: any)
							if type(old) ~= "table" then
								return nil
							end
							old.SessionLock = nil
							return old
						end)
					end)
				end)
				return nil
			end
			return result :: PlayerData
		else
			return nil
		end
	end
	return nil
end

----------------------------------------------------------------------
-- Save / release
----------------------------------------------------------------------

local function saveProfile(profile: Profile, release: boolean): boolean
	if not profile.Persistent then
		return true
	end
	-- A queued autosave must not write after the final save: it would lock the record to this server again.
	if not release and profile.Released then
		return false
	end
	-- Serialize saves per profile.
	while profile.Saving do
		if not release then
			return false
		end
		task.wait()
	end
	profile.Saving = true

	local savedVersion = profile.Version
	profile.Data.LastSave = os.time()
	local snapshot = TableUtil.DeepCopy(profile.Data)
	local key = keyFor(profile.Player.UserId)
	local lostLock = false

	local ok = withRetry("save " .. key, function()
		lostLock = false
		local dataStore = store :: DataStore
		dataStore:UpdateAsync(key, function(old: any)
			if isLockedByOther(old) then
				lostLock = true
				return nil
			end
			return {
				Data = snapshot,
				SessionLock = if release then nil else { JobId = game.JobId, Time = os.time() },
			}
		end)
	end)

	profile.Saving = false

	if ok and lostLock then
		warn("[DataService] Lost session lock for " .. key .. "; refusing to overwrite newer data")
		profile.Persistent = false
		profile.Released = true
		if profile.Player.Parent == Players then
			profile.Player:Kick("Your session was opened on another server. Please rejoin.")
		end
		return false
	end

	if ok and profile.Version == savedVersion then
		profile.Dirty = false
	end
	return ok
end

local function releaseProfile(player: Player)
	local profile = profiles[player]
	if not profile or profile.Released then
		return
	end
	profile.Released = true
	profiles[player] = nil
	releasesInFlight += 1

	for _, callback in releasingCallbacks do
		local ok, err = pcall(callback, player)
		if not ok then
			warn("[DataService] Releasing callback failed: " .. tostring(err))
		end
	end

	profile.Released = false -- allow the final save below to run
	local ok, err = pcall(saveProfile, profile, true)
	if not ok then
		warn("[DataService] Final save failed: " .. tostring(err))
	end
	profile.Released = true
	releasesInFlight -= 1
end

----------------------------------------------------------------------
-- Player lifecycle
----------------------------------------------------------------------

local function onPlayerAdded(player: Player)
	if profiles[player] then
		return
	end

	local data: PlayerData? = nil
	local persistent = true

	if store then
		data = loadData(player)
	end
	if data == nil and RunService:IsStudio() and DataConfig.StudioFallbackInMemory and player.Parent == Players then
		warn("[DataService] Using in-memory data (Studio fallback). Enable Studio API access to test saving.")
		data = DefaultData.new()
		persistent = false
	end

	if player.Parent ~= Players then
		-- Left while loading: hand the lock back without touching the data.
		if data and persistent then
			task.spawn(function()
				pcall(function()
					(store :: DataStore):UpdateAsync(keyFor(player.UserId), function(old: any)
						if type(old) ~= "table" then
							return nil
						end
						old.SessionLock = nil
						return old
					end)
				end)
			end)
		end
		return
	end

	if data == nil then
		player:Kick("We couldn't load your barber shop data. Your progress is safe - please rejoin in a moment.")
		return
	end

	local profile: Profile = {
		Player = player,
		Data = data,
		Persistent = persistent,
		Dirty = false,
		Version = 0,
		Saving = false,
		Released = false,
	}
	profiles[player] = profile

	for _, callback in loadedCallbacks do
		task.spawn(callback, player, profile.Data)
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

-- Returns the player's data only once it is safely loaded; otherwise nil.
function DataService.GetData(player: Player): PlayerData?
	local profile = profiles[player]
	if profile and not profile.Released then
		return profile.Data
	end
	return nil
end

function DataService.IsLoaded(player: Player): boolean
	return DataService.GetData(player) ~= nil
end

function DataService.MarkDirty(player: Player)
	local profile = profiles[player]
	if profile then
		profile.Dirty = true
		profile.Version += 1
	end
end

-- Registers a callback fired once per player when their data is ready (also for already-loaded players).
function DataService.OnProfileLoaded(callback: (player: Player, data: PlayerData) -> ())
	table.insert(loadedCallbacks, callback)
	for player, profile in profiles do
		if not profile.Released then
			task.spawn(callback, player, profile.Data)
		end
	end
end

-- Fired just before the final save so services can flush state and clean up.
function DataService.OnProfileReleasing(callback: (player: Player) -> ())
	table.insert(releasingCallbacks, callback)
end

function DataService.SaveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	return saveProfile(profile, false)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function DataService.Init()
	local ok, result = pcall(function()
		return DataStoreService:GetDataStore(DataConfig.StoreName)
	end)
	if ok then
		store = result
	else
		warn("[DataService] DataStore unavailable: " .. tostring(result))
	end
end

function DataService.Start()
	Players.PlayerAdded:Connect(function(player)
		task.spawn(onPlayerAdded, player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	Players.PlayerRemoving:Connect(function(player)
		task.spawn(releaseProfile, player)
	end)

	-- Autosave sweeps, budget-aware.
	task.spawn(function()
		while true do
			task.wait(DataConfig.AutosaveInterval)
			local pending: { Profile } = {}
			for _, profile in profiles do
				if profile.Dirty and profile.Persistent and not profile.Released then
					table.insert(pending, profile)
				end
			end
			for _, profile in pending do
				local budgetOk, budget = pcall(function()
					return DataStoreService:GetRequestBudgetForRequestType(Enum.DataStoreRequestType.UpdateAsync)
				end)
				if budgetOk and budget < DataConfig.MinRequestBudget then
					break -- try again next sweep
				end
				task.spawn(saveProfile, profile, false)
				task.wait(DataConfig.AutosaveStagger)
			end
		end
	end)

	game:BindToClose(function()
		local all: { Player } = {}
		for player in profiles do
			table.insert(all, player)
		end
		for _, player in all do
			task.spawn(releaseProfile, player)
		end
		-- Also waits for releases PlayerRemoving started before shutdown (the last player to leave).
		local startedAt = os.clock()
		while releasesInFlight > 0 and os.clock() - startedAt < DataConfig.ShutdownTimeout do
			task.wait(0.1)
		end
	end)
end

return DataService
