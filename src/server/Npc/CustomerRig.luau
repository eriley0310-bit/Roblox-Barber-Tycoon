--!strict
-- Customer bodies: pooled R15 rigs with colour variation, sectioned hair state that changes as it is cut,
-- an overhead label (name / status / patience) and clip-based animation.
-- Hair strands are NOT built here: each section's state is published as model attributes
-- (Hair<Field>_<Section>) and every client builds the strands itself (HairController + Shared.Hair.HairStyles).
-- Animation ids are read at runtime from the Animate script Roblox generates for a default rig,
-- so no asset ids are hard-coded here.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CustomerConfig = require(Shared.Config.CustomerConfig)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local Theme = require(Shared.Constants.Theme)
local HairStyles = require(Shared.Hair.HairStyles)
local CustomerDetails = require(script.Parent.CustomerDetails)

-- HairStyles.SectionState plus how the section looks right now.
export type HairSection = {
	Length: number, -- 0..1 of full length (styling can push it slightly above 1)
	-- Fades: each strand sits between the shortest cut (FadeFloor) and the longest one (FadeTop) by the share
	-- its fade shapes give it (0 = floor, 1 = top). nil = no fade, every strand is simply Length.
	Fades: { string }?,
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

local styleRng = Random.new()
local template: Model? = nil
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

-- Publishes one section's state for the clients (HairController reads these attributes).
local function publish(rig: Rig, sectionName: string)
	local model = rig.Model
	local section = rig.Hair[sectionName]
	local function set(field: string, value: any)
		model:SetAttribute("Hair" .. field .. "_" .. sectionName, value)
	end
	if not section then
		for _, field in { "Len", "Fades", "FadeTop", "FadeFloor", "Tint", "Mat", "Shine" } do
			set(field, nil)
		end
		return
	end
	set("Fades", if section.Fades then table.concat(section.Fades, ",") else "")
	set("FadeTop", section.FadeTop)
	set("FadeFloor", section.FadeFloor)
	set("Tint", section.Tint)
	set("Mat", section.Material.Name)
	set("Shine", section.Shine)
	set("Len", section.Length) -- last: clients treat Len as "this section exists"
end

local function addSection(rig: Rig, sectionName: string, color: Color3, fades: { string }?)
	rig.Hair[sectionName] = {
		Length = 1,
		Fades = fades,
		FadeTop = 1,
		FadeFloor = if fades then 0 else nil, -- an existing fade is already down to skin at its bottom
		Cut = false,
		Tint = color,
		Material = Enum.Material.SmoothPlastic,
		Shine = 0,
	}
	publish(rig, sectionName)
end

-- Fade that applies to a section (sides and back only), or nil.
local function fadeNames(fadeName: string?, sectionName: string): { string }?
	if not fadeName or sectionName == "Top" or sectionName == "Beard" or not HaircutConfig.Fades[fadeName] then
		return nil
	end
	return { fadeName }
end

-- Both fades apply (the lower share wins per strand): cutting never grows hair back.
local function combineFades(a: { string }?, b: { string }?): { string }?
	if not a then
		return b
	elseif not b then
		return a
	end
	local out = table.clone(a)
	for _, name in b do
		if not table.find(out, name) then
			table.insert(out, name)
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
	model:SetAttribute("HairStyle", style.Name)
	model:SetAttribute("HairSeed", styleRng:NextInteger(1, 1000000)) -- same strands on every client
	model:SetAttribute("SkinColor", appearance.Skin)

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
		addSection(rig, sectionName, appearance.Hair, fadeNames(appearance.Fade, sectionName))
	end
	model:SetAttribute("Fade", appearance.Fade)
	if appearance.Beard then
		addSection(rig, "Beard", appearance.Hair)
	else
		publish(rig, "Beard") -- clears a pooled body's old beard
	end
	CollectionService:AddTag(model, HairStyles.Tag) -- after the attributes: clients may build hair now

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
	CollectionService:RemoveTag(rig.Model, HairStyles.Tag) -- clients drop their strands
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
		section.Fades = combineFades(section.Fades, fadeNames(rig.CutFade, sectionName))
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
	publish(rig, sectionName)
end

-- The fade a haircut leaves behind (HaircutConfig.ServiceFades), set when the customer picks a service.
function CustomerRig.SetCutFade(rig: Rig, fadeName: string?)
	rig.CutFade = fadeName
end

return CustomerRig
