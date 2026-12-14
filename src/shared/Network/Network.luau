--!strict
-- Creates (server) and resolves (client) all remotes declared in Constants/Remotes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Remotes = require(script.Parent.Parent.Constants.Remotes)

local FOLDER_NAME = "Remotes"

local Network = {}

function Network.Init()
	assert(RunService:IsServer(), "Network.Init must run on the server")
	if ReplicatedStorage:FindFirstChild(FOLDER_NAME) then
		return
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	for name in Remotes.Events do
		local remote = Instance.new("RemoteEvent")
		remote.Name = name
		remote.Parent = folder
	end
	for name in Remotes.Functions do
		local remote = Instance.new("RemoteFunction")
		remote.Name = name
		remote.Parent = folder
	end
	folder.Parent = ReplicatedStorage
end

local function getFolder(): Instance
	if RunService:IsServer() then
		return ReplicatedStorage:FindFirstChild(FOLDER_NAME) :: Instance
	end
	return ReplicatedStorage:WaitForChild(FOLDER_NAME)
end

function Network.Event(name: string): RemoteEvent
	assert(Remotes.Events[name], "Unknown RemoteEvent: " .. name)
	return getFolder():WaitForChild(name) :: RemoteEvent
end

function Network.Function(name: string): RemoteFunction
	assert(Remotes.Functions[name], "Unknown RemoteFunction: " .. name)
	return getFolder():WaitForChild(name) :: RemoteFunction
end

return Network
