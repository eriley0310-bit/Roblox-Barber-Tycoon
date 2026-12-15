--!strict
-- Server entry point. Loads services in dependency order, then runs Init (wiring, no cross-service
-- calls that need other services started) followed by Start (begin work).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Network = require(ReplicatedStorage.Shared.Network.Network)

-- Dependency order: a service may only require services listed above it.
local SERVICE_ORDER = {
	"DataService",
	"EconomyService",
	"PlotService",
	"WorldService",
	"ShopService",
	"ReputationService",
	"EquipmentService",
	"StationService",
	"QueueService",
	"CustomerService",
	"HaircutService",
	"TutorialService",
	"FurnitureService",
}

type Service = {
	Init: (() -> ())?,
	Start: (() -> ())?,
}

Network.Init()

local servicesFolder = script.Parent:WaitForChild("Services")
local loaded: { { name: string, service: Service } } = {}

for _, name in SERVICE_ORDER do
	local module = servicesFolder:FindFirstChild(name)
	assert(module and module:IsA("ModuleScript"), "Missing service module: " .. name)
	table.insert(loaded, { name = name, service = require(module) :: Service })
end

for _, entry in loaded do
	local init = entry.service.Init
	if init then
		local ok, err = pcall(init)
		if not ok then
			error(string.format("[Bootstrap] %s.Init failed: %s", entry.name, tostring(err)))
		end
	end
end

for _, entry in loaded do
	local start = entry.service.Start
	if start then
		local ok, err = pcall(start)
		if not ok then
			error(string.format("[Bootstrap] %s.Start failed: %s", entry.name, tostring(err)))
		end
	end
end

-- Studio-only hook so tests can drive the live services (command-bar code runs in a separate VM).
if RunService:IsStudio() then
	local bridge = script.Parent:FindFirstChild("Dev") and script.Parent.Dev:FindFirstChild("TestBridge")
	if bridge and bridge:IsA("ModuleScript") then
		(require(bridge) :: any).Init()
	end
end

print("[Bootstrap] Barber Shop Tycoon server started")
