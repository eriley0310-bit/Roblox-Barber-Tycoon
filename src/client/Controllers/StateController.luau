--!strict
-- Client-side mirror of the server-authoritative HUD state. Read-only: the client never edits it.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local Network = require(Shared.Network.Network)
local Signal = require(Shared.Utilities.Signal)

local StateController = {}

local current: any = nil

-- Fired as (state) whenever a new snapshot arrives.
StateController.Changed = Signal.new()

local function isValidState(state: any): boolean
	return type(state) == "table"
		and type(state.Cash) == "number"
		and type(state.Reputation) == "number"
		and type(state.RankName) == "string"
		and type(state.ShopOpen) == "boolean"
end

local function apply(state: any)
	if isValidState(state) then
		current = state
		StateController.Changed:Fire(state)
	end
end

function StateController.Get(): any
	return current
end

function StateController.Init() end

function StateController.Start()
	Network.Event("StateUpdated").OnClientEvent:Connect(apply)

	-- The server pushes on load, but we may have connected afterwards: ask until we get a snapshot.
	task.spawn(function()
		for _ = 1, 15 do
			if current ~= nil then
				return
			end
			local ok, result = pcall(function()
				return Network.Function("GetState"):InvokeServer()
			end)
			if ok and type(result) == "table" and result.ok then
				apply(result.state)
				return
			end
			task.wait(1)
		end
	end)
end

return StateController
