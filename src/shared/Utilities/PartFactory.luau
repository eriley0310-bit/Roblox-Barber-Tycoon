--!strict
-- Small helper for building primitive-based placeholder models (no Toolbox assets needed).

export type PartProps = {
	Parent: Instance?,
	Name: string,
	Size: Vector3,
	CFrame: CFrame,
	Color: Color3,
	Material: Enum.Material?,
	Transparency: number?,
	CanCollide: boolean?,
	ClassName: string?, -- "Part" (default), "Seat", ...
	Shape: Enum.PartType?,
}

local PartFactory = {}

function PartFactory.Create(props: PartProps): any
	local part: any = Instance.new(props.ClassName or "Part")
	part.Name = props.Name
	part.Anchored = true
	part.Size = props.Size
	part.CFrame = props.CFrame
	part.Color = props.Color
	part.Material = props.Material or Enum.Material.SmoothPlastic
	part.Transparency = props.Transparency or 0
	part.CanCollide = if props.CanCollide == nil then true else props.CanCollide
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	if props.Shape then
		part.Shape = props.Shape
	end
	part.Parent = props.Parent
	return part
end

-- Invisible, non-colliding marker used as a navigation / interaction anchor.
function PartFactory.Marker(parent: Instance, name: string, cframe: CFrame): any
	return PartFactory.Create({
		Parent = parent,
		Name = name,
		Size = Vector3.new(1, 0.2, 1),
		CFrame = cframe,
		Color = Color3.new(1, 1, 1),
		Transparency = 1,
		CanCollide = false,
	})
end

-- Adds a SurfaceGui with a single scaled TextLabel to one face of a part.
function PartFactory.AddSignText(part: BasePart, face: Enum.NormalId, text: string, textColor: Color3): TextLabel
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.LightInfluence = 0
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextScaled = true
	label.Font = Enum.Font.GothamBold
	label.TextColor3 = textColor
	label.Text = text
	label.Parent = gui
	return label
end

return PartFactory
