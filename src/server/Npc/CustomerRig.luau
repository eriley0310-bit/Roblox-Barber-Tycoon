--!strict
-- Customer bodies: pooled R15 rigs with colour variation, stylised sectioned hair that visibly changes
-- as it is cut, an overhead label (name / status / patience) and clip-based animation.
-- Animation ids are read at runtime from the Animate script Roblox generates for a default rig,
-- so no asset ids are hard-coded here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CustomerConfig = require(Shared.Config.CustomerConfig)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local Theme = require(Shared.Constants.Theme)
local HairStyles = require(script.Parent.HairStyles)
local CustomerDetails = require(script.Parent.CustomerDetails)

type HairPiece = { Part: BasePart, Weld: Weld, Spec: HairStyles.Piece }

type FadeList = { any } -- HaircutConfig.Fades shapes

export type HairSection = {
	Pieces: { HairPiece },
	Length: number, -- 0..1 of full length (styling can push it slightly above 1)
	-- Fade: each tile sits between the shortest cut (FadeFloor) and the longest one (FadeTop) by the share
	-- its fade shapes give it (0 = floor, 1 = top). nil = no fade, every tile is simply Length.
	Fade: FadeList?,
	FadeTop: number,
	FadeFloor: number?, -- forced floor (0) for a fade the customer walked in with
	Cut: boolean,
	Tint: Color3, -- current hair colour (washing / styling change it)
	Material: Enum.Material,
	Shine: number,
}
export type Rig = {
	Model: Model,
	Humanoid: Humanoid,
	Root: BasePart,
	Head: BasePart,
	Hair: { [string]: HairSection },
	HairColor: Color3,
	SkinColor: Color3,
	HairStyle: string,
	CutFade: string?, -- HaircutConfig.Fades key the current service leaves behind
	HairFolder: Model,
	Details: Model,
	Tracks: { [string]: AnimationTrack },
	CurrentLoop: string?,
	Seated: boolean,
	Billboard: BillboardGui,
	NameLabel: TextLabel,
	StatusLabel: TextLabel,
	PatienceBar: Frame,
	PatienceFill: Frame,
	Bubble: TextLabel,
	BubbleToken: number,
	Emitter: ParticleEmitter,
	Connections: { RBXScriptConnection },
}

export type Appearance = {
	Name: string,
	Subtitle: string,
	Skin: Color3,
	Shirt: Color3,
	Pants: Color3,
	Hair: Color3,
	Beard: boolean,
	Scale: number,
	HairStyle: string?, -- HairStyles name; random when nil
	Fade: string?, -- HaircutConfig.Fades key for the cut the customer walks in with
	Accessories: { string }?, -- e.g. { "Glasses", "Watch" }
}

local CustomerRig = {}

local COLLISION_GROUP = "Customers"

local TILE_MIN_THICK = 0.02 -- head units
local TILE_SKIN_BELOW = 0.05 -- effective length under which a tile is shaved to skin
local styleRng = Random.new()
local template: Model? = nil
local shellTemplate: MeshPart? = nil
local animations: { [string]: Animation } = {}
local pool: { Model } = {}

----------------------------------------------------------------------
-- Template + animations
----------------------------------------------------------------------

-- Animate-script child name -> our clip name.
local ANIMATION_SOURCES: { [string]: string } = {
	walk = "walk",
	idle = "idle",
	sit = "sit",
	wave = "wave",
	cheer = "cheer",
}

local function buildTemplate()
	local description = Instance.new("HumanoidDescription")
	local rig = Players:CreateHumanoidModelFromDescription(description, Enum.HumanoidRigType.R15)
	local animate = rig:FindFirstChild("Animate")
	if animate then
		for clipName, folderName in ANIMATION_SOURCES do
			local folder = animate:FindFirstChild(folderName)
			local source = folder and folder:FindFirstChildWhichIsA("Animation")
			if source then
				local animation = Instance.new("Animation")
				animation.Name = clipName
				animation.AnimationId = source.AnimationId
				animations[clipName] = animation
			end
		end
		-- The generated Animate is a LocalScript for player characters; NPC animation runs on the server here.
		animate:Destroy()
	else
		warn("[CustomerRig] Generated rig has no Animate script; customers will not animate")
	end

	local humanoid = rig:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.BreakJointsOnDeath = false
	humanoid.RequiresNeck = false
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Dead, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Swimming, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)

	for _, part in rig:GetDescendants() do
		if part:IsA("BasePart") then
			part.CollisionGroup = COLLISION_GROUP
			part.CanTouch = false
		end
	end
	rig.Name = "Customer"
	template = rig

	-- Hair shells are copies of the head mesh (no face texture) so the hair follows the head's shape.
	local head = rig:FindFirstChild("Head")
	if head and head:IsA("MeshPart") then
		local shell = head:Clone()
		shell:ClearAllChildren()
		pcall(function()
			shell.TextureID = ""
		end)
		shell.Name = "HairShell"
		shellTemplate = shell
	else
		warn("[CustomerRig] Head is not a MeshPart; hair shells fall back to blocks")
	end
end

----------------------------------------------------------------------
-- Overhead label
----------------------------------------------------------------------

local function makeLabel(parent: Instance, name: string, size: UDim2, position: UDim2, textSize: number, color: Color3, bold: boolean): TextLabel
	local label = Instance.new("TextLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.Font = if bold then Theme.Fonts.Bold else Theme.Fonts.Regular
	label.TextSize = textSize
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.5
	label.TextScaled = false
	label.Text = ""
	label.Parent = parent
	return label
end

local function buildBillboard(head: BasePart): (BillboardGui, TextLabel, TextLabel, Frame, Frame, TextLabel)
	local gui = Instance.new("BillboardGui")
	gui.Name = "CustomerLabel"
	gui.Size = UDim2.fromOffset(190, 92)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.1, 0)
	gui.MaxDistance = 70
	gui.LightInfluence = 0
	gui.AlwaysOnTop = false
	gui.ResetOnSpawn = false
	gui.Adornee = head

	local bubble = makeLabel(gui, "Bubble", UDim2.new(1, 0, 0, 26), UDim2.fromOffset(0, 0), 15, Theme.Colors.Text, true)
	bubble.BackgroundColor3 = Theme.Colors.Background
	bubble.BackgroundTransparency = 0.15
	bubble.TextWrapped = true
	bubble.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 8)
	corner.Parent = bubble

	local nameLabel = makeLabel(gui, "Name", UDim2.new(1, 0, 0, 20), UDim2.fromOffset(0, 30), 16, Theme.Colors.Gold, true)
	local statusLabel = makeLabel(gui, "Status", UDim2.new(1, 0, 0, 18), UDim2.fromOffset(0, 50), 13, Theme.Colors.Text, false)

	local bar = Instance.new("Frame")
	bar.Name = "Patience"
	bar.AnchorPoint = Vector2.new(0.5, 0)
	bar.Position = UDim2.new(0.5, 0, 0, 72)
	bar.Size = UDim2.fromOffset(90, 7)
	bar.BackgroundColor3 = Theme.Colors.Background
	bar.BorderSizePixel = 0
	bar.Parent = gui
	local barCorner = Instance.new("UICorner")
	barCorner.CornerRadius = UDim.new(1, 0)
	barCorner.Parent = bar

	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = Theme.Colors.Success
	fill.BorderSizePixel = 0
	fill.Parent = bar
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(1, 0)
	fillCorner.Parent = fill

	gui.Parent = head
	return gui, nameLabel, statusLabel, bar, fill, bubble
end

----------------------------------------------------------------------
-- Hair
----------------------------------------------------------------------

local function lerp(a: Vector3, b: Vector3, t: number): Vector3
	return a + (b - a) * t
end

local function shaded(base: Color3, shade: number): Color3
	if shade >= 0 then
		return base:Lerp(Color3.new(1, 1, 1), shade)
	end
	return base:Lerp(Color3.new(0, 0, 0), -shade)
end

local function orientation(rot: Vector3?): CFrame
	local r = rot or Vector3.zero
	return CFrame.fromOrientation(math.rad(r.X), math.rad(r.Y), math.rad(r.Z))
end

type FadeShape = {
	Skin: number?,
	Full: number?,
	BackSkin: number?,
	BackFull: number?,
	Min: number?,
	EarInner: number?,
	EarOuter: number?,
}

local function ramp(value: number, low: number, high: number): number
	if high <= low then
		return if value >= high then 1 else 0
	end
	return math.clamp((value - low) / (high - low), 0, 1)
end

-- Share (0..1) of the cut length one tile keeps under one fade shape.
local function shapeShare(shape: FadeShape, spec: HairStyles.Piece): number
	local share = 1
	local pos = spec.Pos
	local face = spec.Face or Vector3.zero
	if shape.Skin and shape.Full then
		-- Blend side -> back values by how much the tile faces backwards.
		local back = math.clamp((face.Z - 0.3) / 0.5, 0, 1)
		local skin = shape.Skin + ((shape.BackSkin or shape.Skin) - shape.Skin) * back
		local full = shape.Full + ((shape.BackFull or shape.Full) - shape.Full) * back
		local minShare = shape.Min or 0
		share = math.min(share, minShare + (1 - minShare) * ramp(pos.Y, skin, full))
	end
	if shape.EarInner and shape.EarOuter then
		local ear = HaircutConfig.EarPosition
		local nearest = Vector3.new(if pos.X < 0 then -ear.X else ear.X, ear.Y, ear.Z)
		share = math.min(share, ramp((pos - nearest).Magnitude, shape.EarInner, shape.EarOuter))
	end
	return share
end

local function fadeFactor(section: HairSection, spec: HairStyles.Piece): number
	local share = 1
	for _, shape in section.Fade or {} do
		share = math.min(share, shapeShare(shape, spec))
	end
	return share
end

-- Sizes, places and colours every piece of a section for its current length and fade.
local function layoutSection(rig: Rig, sectionName: string)
	local section = rig.Hair[sectionName]
	if not section then
		return
	end
	local h = rig.Head.Size
	local length = section.Length
	for _, piece in section.Pieces do
		local spec = piece.Spec
		local part = piece.Part
		local color = shaded(section.Tint, spec.Shade or 0)
		local visible = true
		local alpha = spec.Alpha or 0
		if spec.Kind == "Tile" then
			local face = spec.Face or Vector3.zAxis
			local tangent = spec.Tangent or Vector3.xAxis
			local effective = length
			if section.Fade then
				local floor = math.min(length, section.FadeFloor or length)
				local top = math.max(floor, section.FadeTop)
				effective = floor + fadeFactor(section, spec) * (top - floor)
			end
			local thick = (TILE_MIN_THICK + (spec.MaxThick or 0.08) * math.max(effective, 0)) * h.X
			visible = effective >= TILE_SKIN_BELOW
			-- Short tiles turn see-through so the scalp shows under the stubble: that gradient is the fade.
			alpha = math.clamp(1 - (effective - TILE_SKIN_BELOW) / 0.25, 0, 0.72)
			color = rig.SkinColor:Lerp(color, 0.85 + 0.15 * math.clamp(effective, 0, 1))
			local surface = spec.Pos * h + face * (thick / 2)
			part.Size = Vector3.new(spec.Size.X * h.X, spec.Size.Y * h.Y, thick)
			piece.Weld.C0 = CFrame.fromMatrix(surface, tangent, Vector3.yAxis, -face)
		else
			local pos, size
			if spec.Kind == "Shell" then
				local t = math.max(length, 0)
				pos = lerp(spec.ShortPos or spec.Pos, spec.Pos, t)
				size = lerp(spec.ShortSize or spec.Size, spec.Size, t)
				-- A very short top reads as stubble: lighter toward the skin and a little see-through.
				color = rig.SkinColor:Lerp(color, math.clamp(0.5 + t * 1.6, 0.5, 1))
				alpha = math.clamp(0.35 - t * 1.2, 0, 0.35)
			else
				visible = length >= (spec.MinLength or HairStyles.DefaultMinLength)
				pos = spec.Pos
				size = spec.Size * (0.45 + 0.55 * math.max(length, 0))
			end
			part.Size = size * h
			piece.Weld.C0 = CFrame.new(pos * h) * orientation(spec.Rot)
		end
		part.Transparency = if visible then alpha else 1
		part.Color = color
		part.Material = section.Material
		part.Reflectance = if visible then section.Shine else 0
	end
end
local function newHairPart(rig: Rig, spec: HairStyles.Piece): BasePart
	local part: BasePart
	if spec.Kind == "Shell" and shellTemplate then
		part = shellTemplate:Clone()
	elseif spec.Kind == "Wedge" then
		part = Instance.new("WedgePart")
	elseif spec.Kind == "Ball" then
		local ball = Instance.new("Part")
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Parent = ball
		part = ball
	else
		part = Instance.new("Part")
	end
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.CollisionGroup = COLLISION_GROUP
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = rig.Head.CFrame
	return part
end

local function addSection(rig: Rig, sectionName: string, specs: { HairStyles.Piece }, color: Color3, fade: FadeList?)
	local section: HairSection = {
		Pieces = {},
		Length = 1,
		Fade = fade,
		FadeTop = 1,
		FadeFloor = if fade then 0 else nil, -- an existing fade is already down to skin at its bottom
		Cut = false,
		Tint = color,
		Material = Enum.Material.SmoothPlastic,
		Shine = 0,
	}
	for index, spec in specs do
		local part = newHairPart(rig, spec)
		part.Name = string.format("Hair_%s_%d", sectionName, index)
		local weld = Instance.new("Weld")
		weld.Part0 = rig.Head
		weld.Part1 = part
		weld.Parent = part
		part.Parent = rig.HairFolder
		table.insert(section.Pieces, { Part = part, Weld = weld, Spec = spec })
	end
	rig.Hair[sectionName] = section
	layoutSection(rig, sectionName)
end

-- Fade shapes that apply to a section (sides and back only), or nil.
local function fadeShapes(fadeName: string?, sectionName: string): FadeList?
	if not fadeName or sectionName == "Top" or sectionName == "Beard" then
		return nil
	end
	local shape = HaircutConfig.Fades[fadeName]
	return if shape then { shape :: FadeShape } else nil
end

-- Both fades apply (the lower share wins per tile): cutting never grows hair back.
local function combineFades(a: FadeList?, b: FadeList?): FadeList?
	if not a then
		return b
	elseif not b then
		return a
	end
	local out = table.clone(a)
	for _, shape in b do
		if not table.find(out, shape) then
			table.insert(out, shape)
		end
	end
	return out
end
----------------------------------------------------------------------
-- Animation
----------------------------------------------------------------------

local function getTrack(rig: Rig, clipName: string): AnimationTrack?
	local cached = rig.Tracks[clipName]
	if cached then
		return cached
	end
	local animation = animations[clipName]
	local animator = rig.Humanoid:FindFirstChildOfClass("Animator")
	if not animation or not animator then
		return nil
	end
	local ok, track = pcall(function()
		return animator:LoadAnimation(animation)
	end)
	if not ok then
		return nil
	end
	local loaded = track :: AnimationTrack
	loaded.Looped = clipName == "walk" or clipName == "idle" or clipName == "sit"
	loaded.Priority = if clipName == "wave" or clipName == "cheer" then Enum.AnimationPriority.Action else Enum.AnimationPriority.Core
	rig.Tracks[clipName] = loaded
	return loaded
end

-- Switches the looping base animation ("walk" | "idle" | "sit").
function CustomerRig.SetLoop(rig: Rig, clipName: string)
	if rig.CurrentLoop == clipName then
		return
	end
	if rig.CurrentLoop then
		local current = rig.Tracks[rig.CurrentLoop]
		if current then
			current:Stop(0.2)
		end
	end
	rig.CurrentLoop = clipName
	local track = getTrack(rig, clipName)
	if track then
		track:Play(0.2)
	end
end

-- One-shot gesture ("wave" | "cheer").
function CustomerRig.PlayGesture(rig: Rig, clipName: string)
	local track = getTrack(rig, clipName)
	if track then
		track:Play(0.15)
	end
end

----------------------------------------------------------------------
-- Public API
----------------------------------------------------------------------

function CustomerRig.Init()
	buildTemplate()
end

function CustomerRig.Acquire(appearance: Appearance): Rig
	local model: Model
	local pooled = table.remove(pool)
	if pooled then
		model = pooled
	else
		model = (template :: Model):Clone()
	end
	model.Name = "Customer_" .. appearance.Name

	local humanoid = model:FindFirstChildOfClass("Humanoid") :: Humanoid
	local root = model:FindFirstChild("HumanoidRootPart") :: BasePart
	local head = model:FindFirstChild("Head") :: BasePart
	root.Anchored = false

	local bodyColors = model:FindFirstChildOfClass("BodyColors")
	if bodyColors then
		bodyColors.HeadColor3 = appearance.Skin
		bodyColors.LeftArmColor3 = appearance.Skin
		bodyColors.RightArmColor3 = appearance.Skin
		bodyColors.TorsoColor3 = appearance.Shirt
		bodyColors.LeftLegColor3 = appearance.Pants
		bodyColors.RightLegColor3 = appearance.Pants
	end
	-- Short sleeves: upper arms take the shirt colour.
	for _, partName in { "LeftUpperArm", "RightUpperArm" } do
		local part = model:FindFirstChild(partName)
		if part and part:IsA("BasePart") then
			part.Color = appearance.Shirt
		end
	end
	model:ScaleTo(appearance.Scale)

	local gui, nameLabel, statusLabel, bar, fill, bubble = buildBillboard(head)
	nameLabel.Text = appearance.Name
	statusLabel.Text = appearance.Subtitle

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Clippings"
	emitter.Rate = 0
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(2, 5)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Acceleration = Vector3.new(0, -22, 0)
	emitter.Size = NumberSequence.new(0.14)
	emitter.LightEmission = 0
	emitter.Color = ColorSequence.new(appearance.Hair)
	emitter.Parent = head

	local style = (appearance.HairStyle and HairStyles.ByName(appearance.HairStyle)) or HairStyles.Pick(styleRng)
	local hairFolder = Instance.new("Model")
	hairFolder.Name = "Hair"
	hairFolder.Parent = model
	model:SetAttribute("HairStyle", style.Name)

	local rig: Rig = {
		Model = model,
		Humanoid = humanoid,
		Root = root,
		Head = head,
		Hair = {},
		HairColor = appearance.Hair,
		SkinColor = appearance.Skin,
		HairStyle = style.Name,
		CutFade = nil,
		HairFolder = hairFolder,
		Details = CustomerDetails.Apply(model, appearance),
		Tracks = {},
		CurrentLoop = nil,
		Seated = false,
		Billboard = gui,
		NameLabel = nameLabel,
		StatusLabel = statusLabel,
		PatienceBar = bar,
		PatienceFill = fill,
		Bubble = bubble,
		BubbleToken = 0,
		Emitter = emitter,
		Connections = {},
	}

	for _, sectionName in { "Top", "LeftSide", "RightSide", "Back" } do
		addSection(rig, sectionName, style.Sections[sectionName], appearance.Hair, fadeShapes(appearance.Fade, sectionName))
	end
	model:SetAttribute("Fade", appearance.Fade)
	if appearance.Beard then
		addSection(rig, "Beard", HairStyles.Beard, appearance.Hair)
	end

	table.insert(rig.Connections, humanoid.Running:Connect(function(speed: number)
		if rig.Seated then
			return
		end
		CustomerRig.SetLoop(rig, if speed > 0.5 then "walk" else "idle")
	end))

	return rig
end

-- Returns the body to the pool (or destroys it when the pool is full).
function CustomerRig.Release(rig: Rig)
	for _, connection in rig.Connections do
		connection:Disconnect()
	end
	for _, track in rig.Tracks do
		track:Stop(0)
		track:Destroy()
	end
	table.clear(rig.Tracks)
	rig.HairFolder:Destroy()
	rig.Details:Destroy()
	table.clear(rig.Hair)
	rig.Billboard:Destroy()
	rig.Emitter:Destroy()
	for _, child in rig.Root:GetChildren() do
		if child:IsA("ProximityPrompt") then
			child:Destroy()
		end
	end

	local model = rig.Model
	model.Parent = nil
	rig.Root.Anchored = false
	if #pool < CustomerConfig.Limits.RigPoolSize then
		model:ScaleTo(1)
		table.insert(pool, model)
	else
		model:Destroy()
	end
end

function CustomerRig.SetStatus(rig: Rig, text: string)
	rig.StatusLabel.Text = text
end

-- patience01: 1 = full patience left, 0 = about to walk out. nil hides the bar.
function CustomerRig.SetPatience(rig: Rig, patience01: number?)
	if patience01 == nil then
		rig.PatienceBar.Visible = false
		return
	end
	rig.PatienceBar.Visible = true
	local value = math.clamp(patience01, 0, 1)
	rig.PatienceFill.Size = UDim2.fromScale(value, 1)
	rig.PatienceFill.BackgroundColor3 = if value > 0.5 then Theme.Colors.Success elseif value > 0.25 then Theme.Colors.Gold else Theme.Colors.Danger
end

-- Temporary speech bubble above the name.
function CustomerRig.Say(rig: Rig, text: string, seconds: number)
	rig.BubbleToken += 1
	local token = rig.BubbleToken
	rig.Bubble.Text = text
	rig.Bubble.Visible = true
	task.delay(seconds, function()
		if rig.BubbleToken == token and rig.Bubble.Parent then
			rig.Bubble.Visible = false
		end
	end)
end

function CustomerRig.HasSection(rig: Rig, sectionName: string): boolean
	return rig.Hair[sectionName] ~= nil
end

-- Applies one tool pass to a hair section: cutting tools shorten it, styling tools change its look.
function CustomerRig.ApplyTool(rig: Rig, sectionName: string, toolId: string)
	local tool = HaircutConfig.ToolsById[toolId]
	local section = rig.Hair[sectionName]
	if not tool or not section then
		return
	end
	if tool.CutLength then
		-- Each pass takes the section down to the tool's length (never lengthens it) and applies the
		-- service's fade shape on top of whatever fade the customer walked in with.
		if not section.Cut then
			-- The first pass sets the top of the fade; later, shorter passes only lower its bottom.
			section.Cut = true
			section.FadeTop = math.min(section.FadeTop, tool.CutLength)
		end
		section.Length = math.min(section.Length, tool.CutLength)
		section.Fade = combineFades(section.Fade, fadeShapes(rig.CutFade, sectionName))
		section.Tint, section.Material, section.Shine = rig.HairColor, Enum.Material.SmoothPlastic, 0
		rig.Emitter.Color = ColorSequence.new(rig.HairColor)
		rig.Emitter:Emit(12)
	elseif tool.Effect == "Wash" then
		section.Tint, section.Material, section.Shine = rig.HairColor:Lerp(Color3.new(1, 1, 1), 0.7), Enum.Material.Sand, 0 -- lather
	elseif tool.Effect == "Volume" then
		section.Tint, section.Material, section.Shine = rig.HairColor, Enum.Material.SmoothPlastic, 0
		section.Length = math.min(section.Length * 1.15, 1.15)
	elseif tool.Effect == "Style" then
		section.Tint, section.Material, section.Shine = rig.HairColor:Lerp(Color3.new(1, 1, 1), 0.1), Enum.Material.SmoothPlastic, 0.08 -- product shine
	end
	layoutSection(rig, sectionName)
end

-- The fade a haircut leaves behind (HaircutConfig.ServiceFades), set when the customer picks a service.
function CustomerRig.SetCutFade(rig: Rig, fadeName: string?)
	rig.CutFade = fadeName
end

return CustomerRig
