--!strict
-- Sole writer of PlayerData.Reputation. Changes per visit are bounded (BusinessMath.ReputationDelta)
-- so no single visit can make or break a shop. Reviews / ratings history arrive in M6.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local EconomyConfig = require(Shared.Config.EconomyConfig)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local BusinessMath = require(Shared.Utilities.BusinessMath)
local Signal = require(Shared.Utilities.Signal)
local DataService = require(script.Parent.DataService)
local ShopService = require(script.Parent.ShopService)

local ReputationService = {}

-- (player: Player, newReputation: number, delta: number)
ReputationService.Changed = Signal.new()

local function apply(player: Player, delta: number): number
	local data = DataService.GetData(player)
	if not data or delta ~= delta then
		return 0
	end
	local before = data.Reputation
	data.Reputation = math.clamp(before + delta, 0, EconomyConfig.MaxReputation)
	local applied = data.Reputation - before
	if applied ~= 0 then
		DataService.MarkDirty(player)
		ShopService.PushState(player)
		ReputationService.Changed:Fire(player, data.Reputation, applied)
	end
	return applied
end

-- A finished, paid visit. Returns the reputation change applied.
function ReputationService.ApplyVisit(player: Player, satisfaction: number): number
	return apply(player, BusinessMath.ReputationDelta(satisfaction))
end

-- A customer gave up waiting.
function ReputationService.ApplyWalkout(player: Player): number
	return apply(player, -HaircutConfig.Reputation.WalkoutPenalty)
end

function ReputationService.Get(player: Player): number?
	local data = DataService.GetData(player)
	return if data then data.Reputation else nil
end

function ReputationService.Init() end
function ReputationService.Start() end

return ReputationService
