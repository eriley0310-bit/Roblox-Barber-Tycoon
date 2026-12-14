--!strict
-- Primitive building kit for procedurally generated props (no Toolbox models, no asset ids).
-- Defaults favour performance: decor parts don't collide, aren't queried or touched, and only
-- large solid parts cast shadows. Pass opts.collide = true for anything players or NPCs bump into.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ShopStyleConfig = require(ReplicatedStorage.Shared.Config.ShopStyleConfig)

export type Opts = {
	collide: boolean?,
	shadow: boolean?,
	shape: Enum.PartType?,
	transparency: number?,
	reflectance: number?,
	class: string?,
}

export type TextStyle = {
	Font: string?,
	Color: Color3?,
	Stroke: Color3?,
	StrokeTransparency: number?,
	Glow: boolean?,
	Position: UDim2?,
	Size: UDim2?,
	XAlign: Enum.TextXAlignment?,
	YAlign: Enum.TextYAlignment?,
	LineHeight: number?,
	Pixels: number?,
	Gui: SurfaceGui?,
}

local Kit = {}

Kit.SOLID = table.freeze({ collide = true }) :: Opts

local VERTICAL = CFrame.Angles(0, 0, math.pi / 2) -- cylinders run along X; this stands them up

function Kit.Part(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): any
	local o: Opts = opts or {}
	local part: any = Instance.new(o.class or "Part")
	part.Name = name
	part.Anchored = true
	if o.shape then
		part.Shape = o.shape
	end
	part.Size = size
	part.CFrame = cf
	part.Color = color
	part.Material = material or Enum.Material.SmoothPlastic
	part.Transparency = o.transparency or 0
	part.Reflectance = o.reflectance or 0
	local collide = o.collide == true
	part.CanCollide = collide
	part.CanQuery = collide
	part.CanTouch = false
	part.CastShadow = if o.shadow ~= nil then o.shadow else (collide and size.Magnitude > 4)
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

local function withShape(opts: Opts?, shape: Enum.PartType): Opts
	local merged: Opts = {}
	if opts then
		for key, value in opts :: any do
			(merged :: any)[key] = value
		end
	end
	merged.shape = shape
	return merged
end

-- Upright cylinder centred on cf (length is the height).
function Kit.Cyl(parent: Instance, name: string, length: number, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): any
	return Kit.Part(parent, name, Vector3.new(length, diameter, diameter), cf * VERTICAL, color, material, withShape(opts, Enum.PartType.Cylinder))
end

-- Cylinder lying along cf's X axis.
function Kit.CylX(parent: Instance, name: string, length: number, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): any
	return Kit.Part(parent, name, Vector3.new(length, diameter, diameter), cf, color, material, withShape(opts, Enum.PartType.Cylinder))
end

function Kit.Ball(parent: Instance, name: string, diameter: number, cf: CFrame, color: Color3, material: Enum.Material?, opts: Opts?): any
	return Kit.Part(parent, name, Vector3.new(diameter, diameter, diameter), cf, color, material, withShape(opts, Enum.PartType.Ball))
end

function Kit.Model(parent: Instance, name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	model.Parent = parent
	return model
end

-- Four bars framing a width x height opening in cf's XY plane.
function Kit.Frame(parent: Instance, name: string, width: number, height: number, bar: number, depth: number, cf: CFrame, color: Color3, material: Enum.Material?)
	Kit.Part(parent, name, Vector3.new(width + bar * 2, bar, depth), cf * CFrame.new(0, height / 2 + bar / 2, 0), color, material)
	Kit.Part(parent, name, Vector3.new(width + bar * 2, bar, depth), cf * CFrame.new(0, -height / 2 - bar / 2, 0), color, material)
	Kit.Part(parent, name, Vector3.new(bar, height, depth), cf * CFrame.new(-width / 2 - bar / 2, 0, 0), color, material)
	Kit.Part(parent, name, Vector3.new(bar, height, depth), cf * CFrame.new(width / 2 + bar / 2, 0, 0), color, material)
end

function Kit.Light(part: BasePart, className: string, props: { [string]: any }): Instance
	local light: any = Instance.new(className)
	light.Shadows = ShopStyleConfig.Lights.Shadows
	for key, value in props do
		light[key] = value
	end
	light.Parent = part
	return light
end

function Kit.Font(name: string?): Enum.Font
	if name then
		local ok, font = pcall(function()
			return (Enum.Font :: any)[name]
		end)
		if ok and font then
			return font
		end
	end
	return Enum.Font.GothamBold
end

-- Adds a text label on one face of a part. Pass style.Gui to add more labels to the same face.
function Kit.Text(part: BasePart, face: Enum.NormalId, text: string, style: TextStyle?): (TextLabel, SurfaceGui)
	local s: TextStyle = style or {}
	local gui = s.Gui
	if not gui then
		local created = Instance.new("SurfaceGui")
		created.Face = face
		created.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		created.PixelsPerStud = s.Pixels or 40
		created.LightInfluence = if s.Glow then 0 else 1
		if s.Glow then
			created.Brightness = 2
		end
		created.MaxDistance = 300
		created.Parent = part
		gui = created
	end
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = s.Size or UDim2.fromScale(1, 1)
	label.Position = s.Position or UDim2.new()
	label.TextScaled = true
	label.TextWrapped = true
	label.Font = Kit.Font(s.Font)
	label.TextColor3 = s.Color or Color3.new(1, 1, 1)
	label.TextXAlignment = s.XAlign or Enum.TextXAlignment.Center
	label.TextYAlignment = s.YAlign or Enum.TextYAlignment.Center
	label.LineHeight = s.LineHeight or 1
	if s.Stroke then
		label.TextStrokeColor3 = s.Stroke
		label.TextStrokeTransparency = s.StrokeTransparency or 0.5
	end
	label.Text = text
	label.Parent = gui
	return label, gui :: SurfaceGui
end

return Kit
