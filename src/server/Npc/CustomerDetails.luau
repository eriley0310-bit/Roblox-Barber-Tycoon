--!strict
-- Small, blocky outfit details welded onto a customer rig: shoes, belt, collar, shirt pocket, eyebrows,
-- and optional glasses / wristwatch. Everything is sized from the rig's own (already scaled) body parts
-- and lives in one "Details" model so the pooled rig can drop it on release.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CustomerConfig = require(ReplicatedStorage.Shared.Config.CustomerConfig)

local CustomerDetails = {}

local rng = Random.new()

type Look = {
	Shirt: Color3,
	Pants: Color3,
	Hair: Color3,
	Accessories: { string }?,
}

local function darker(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(0, 0, 0), amount)
end

local function lighter(c: Color3, amount: number): Color3
	return c:Lerp(Color3.new(1, 1, 1), amount)
end

local function attach(folder: Model, bodyPart: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.CollisionGroup = "Customers"
	part.CFrame = bodyPart.CFrame * offset
	local weld = Instance.new("Weld")
	weld.Part0 = bodyPart
	weld.Part1 = part
	weld.C0 = offset
	weld.Parent = part
	part.Parent = folder
	return part
end

local function find(model: Model, name: string): BasePart?
	local part = model:FindFirstChild(name)
	return if part and part:IsA("BasePart") then part else nil
end

function CustomerDetails.Apply(model: Model, look: Look): Model
	local folder = Instance.new("Model")
	folder.Name = "Details"
	folder.Parent = model
	local palette = CustomerConfig.Appearance

	-- Shoes: chunky sneakers with a pale sole.
	local shoe = palette.ShoeColors[rng:NextInteger(1, #palette.ShoeColors)]
	for _, footName in { "LeftFoot", "RightFoot" } do
		local foot = find(model, footName)
		if foot then
			local s = foot.Size
			attach(folder, foot, "Shoe", Vector3.new(s.X + 0.08, s.Y + 0.06, s.Z + 0.14), CFrame.new(0, 0.02, -0.05), shoe)
			attach(folder, foot, "Sole", Vector3.new(s.X + 0.12, 0.1, s.Z + 0.2), CFrame.new(0, -s.Y / 2 + 0.02, -0.06), lighter(shoe, 0.75))
		end
	end

	-- Belt with a buckle at the front (-Z).
	local lower = find(model, "LowerTorso")
	if lower then
		local s = lower.Size
		attach(folder, lower, "Belt", Vector3.new(s.X + 0.06, 0.18, s.Z + 0.06), CFrame.new(0, s.Y / 2 - 0.08, 0), darker(look.Pants, 0.55))
		attach(folder, lower, "Buckle", Vector3.new(0.32, 0.16, 0.06), CFrame.new(0, s.Y / 2 - 0.08, -(s.Z / 2 + 0.05)), Color3.fromRGB(205, 175, 95), Enum.Material.Metal)
	end

	-- Collar band and chest pocket.
	local upper = find(model, "UpperTorso")
	if upper then
		local s = upper.Size
		attach(folder, upper, "Collar", Vector3.new(s.X * 0.52, 0.14, s.Z + 0.06), CFrame.new(0, s.Y / 2 - 0.05, 0), lighter(look.Shirt, 0.25))
		attach(folder, upper, "Pocket", Vector3.new(0.42, 0.4, 0.05), CFrame.new(s.X * 0.22, s.Y * 0.14, -(s.Z / 2 + 0.02)), darker(look.Shirt, 0.15))
	end

	-- Eyebrows in the hair colour (sit under any fringe).
	local head = find(model, "Head")
	if head then
		local h = head.Size
		for _, side in { -1, 1 } do
			attach(
				folder,
				head,
				"Eyebrow",
				Vector3.new(h.X * 0.17, h.Y * 0.045, 0.05),
				CFrame.new(side * h.X * 0.16, h.Y * 0.35, -(h.Z * 0.5 + 0.01)) * CFrame.Angles(0, 0, math.rad(side * -6)),
				darker(look.Hair, 0.1)
			)
		end
	end

	local accessories = look.Accessories or {}
	if head and table.find(accessories, "Glasses") then
		local h = head.Size
		local frame = Color3.fromRGB(28, 28, 32)
		local z = -(h.Z * 0.5 + 0.04)
		for _, side in { -1, 1 } do
			local lens = attach(folder, head, "Lens", Vector3.new(h.X * 0.3, h.Y * 0.2, 0.04), CFrame.new(side * h.X * 0.18, h.Y * 0.21, z), Color3.fromRGB(200, 225, 235), Enum.Material.Glass)
			lens.Transparency = 0.75 -- eyes must stay readable behind the lens
			attach(folder, head, "Rim", Vector3.new(h.X * 0.32, 0.05, 0.06), CFrame.new(side * h.X * 0.18, h.Y * 0.3, z), frame)
			attach(folder, head, "Arm", Vector3.new(0.04, 0.05, h.Z * 0.6), CFrame.new(side * h.X * 0.5, h.Y * 0.28, -h.Z * 0.2), frame)
		end
		attach(folder, head, "Bridge", Vector3.new(h.X * 0.08, 0.05, 0.05), CFrame.new(0, h.Y * 0.24, z), frame)
	end

	if table.find(accessories, "Watch") then
		local arm = find(model, "LeftLowerArm")
		if arm then
			local s = arm.Size
			attach(folder, arm, "WatchStrap", Vector3.new(s.X + 0.06, 0.16, s.Z + 0.06), CFrame.new(0, -s.Y / 2 + 0.14, 0), Color3.fromRGB(40, 32, 28))
			attach(folder, arm, "WatchFace", Vector3.new(0.06, 0.2, 0.22), CFrame.new(-(s.X / 2 + 0.05), -s.Y / 2 + 0.14, 0), Color3.fromRGB(200, 200, 205), Enum.Material.Metal)
		end
	end

	return folder
end

return CustomerDetails
