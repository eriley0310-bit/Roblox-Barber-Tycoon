--!strict
-- Purely cosmetic, client-side motion: spins "Spinner"-tagged models (barber pole stripes, ceiling
-- fans) around their WorldPivot's vertical axis. Only models near the camera are animated.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local AmbientController = {}

local MAX_DISTANCE = 160

type Spinner = { Base: CFrame, Speed: number, Angle: number }

local spinners: { [Model]: Spinner } = {}

local function add(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local degrees = instance:GetAttribute("SpinSpeed")
	spinners[instance] = {
		Base = instance:GetPivot(),
		Speed = math.rad(if type(degrees) == "number" then degrees else 90),
		Angle = 0,
	}
end

local function remove(instance: Instance)
	if instance:IsA("Model") then
		spinners[instance] = nil
	end
end

function AmbientController.Start()
	CollectionService:GetInstanceAddedSignal("Spinner"):Connect(add)
	CollectionService:GetInstanceRemovedSignal("Spinner"):Connect(remove)
	for _, instance in CollectionService:GetTagged("Spinner") do
		add(instance)
	end

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		for model, spinner in spinners do
			if not model.Parent then
				spinners[model] = nil
			elseif (spinner.Base.Position - eye).Magnitude <= MAX_DISTANCE then
				spinner.Angle = (spinner.Angle + spinner.Speed * dt) % (math.pi * 2)
				model:PivotTo(spinner.Base * CFrame.Angles(0, spinner.Angle, 0))
			end
		end
	end)
end

return AmbientController
