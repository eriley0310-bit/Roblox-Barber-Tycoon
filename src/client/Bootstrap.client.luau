--!strict
-- Client entry point. Same Init -> Start lifecycle as the server.

local controllersFolder = script.Parent:WaitForChild("Controllers")

local CONTROLLER_ORDER = {
	"StateController",
	"ShopController",
	"UIController",
	"PromptController",
	"HaircutController",
	"HairController",
	"TutorialController",
	"EquipmentController",
	"BuildController",
	"AmbientController",
}

type Controller = {
	Init: (() -> ())?,
	Start: (() -> ())?,
}

local loaded: { { name: string, controller: Controller } } = {}

for _, name in CONTROLLER_ORDER do
	local module = controllersFolder:WaitForChild(name)
	table.insert(loaded, { name = name, controller = require(module :: ModuleScript) :: Controller })
end

for _, entry in loaded do
	local init = entry.controller.Init
	if init then
		local ok, err = pcall(init)
		if not ok then
			warn(string.format("[Client] %s.Init failed: %s", entry.name, tostring(err)))
		end
	end
end

for _, entry in loaded do
	local start = entry.controller.Start
	if start then
		local ok, err = pcall(start)
		if not ok then
			warn(string.format("[Client] %s.Start failed: %s", entry.name, tostring(err)))
		end
	end
end
