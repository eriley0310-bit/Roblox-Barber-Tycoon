--!strict
-- Client intent layer for shop actions. The server decides; this only asks.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local ErrorMessages = require(Shared.Constants.ErrorMessages)
local Network = require(Shared.Network.Network)
local Signal = require(Shared.Utilities.Signal)

local ShopController = {}

-- Fired as (message: string) when the server refuses or the request fails.
ShopController.RequestFailed = Signal.new()

local busy = false

function ShopController.ToggleShop()
	if busy then
		return
	end
	busy = true
	local ok, result = pcall(function()
		return Network.Function("ToggleShop"):InvokeServer()
	end)
	busy = false

	if not ok or type(result) ~= "table" then
		ShopController.RequestFailed:Fire(ErrorMessages.Get("Unknown"))
		return
	end
	if result.ok ~= true then
		ShopController.RequestFailed:Fire(ErrorMessages.Get(result.error))
	end
	-- On success the server pushes a StateUpdated snapshot and a Notify toast.
end

function ShopController.Init() end
function ShopController.Start() end

return ShopController
