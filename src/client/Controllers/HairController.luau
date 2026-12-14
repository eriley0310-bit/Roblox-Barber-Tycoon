--!strict
-- Builds customers' hair locally as individual strands (Shared.Hair.HairStyles), only for customers near
-- the camera. The server publishes each section's cut/fade/colour state as model attributes
-- (Hair<Field>_<Section>, see CustomerRig); strands are rebuilt or re-laid out when those change.
-- A thin cap (a copy of the head mesh) under the top keeps the crown from looking see-through.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local HairStyles = require(Shared.Hair.HairStyles)

local HairController = {}

local BUILD_DISTANCE = 90 -- studs from the camera
local DROP_DISTANCE = 110 -- hysteresis: built hair is kept until this far
local CHECK_INTERVAL = 0.3
local STUBBLE = 0.04 -- shortest visible strand (head units)

type BuiltStrand = { Parts: { BasePart }, Welds: { Weld }, Strand: HairStyles.Strand } -- one part per polyline piece
type BuiltSection = { Strands: { BuiltStrand }, Cap: { Part: BasePart, Weld: Weld }? }
type Entry = {
	Model: Model,
	Folder: Model?, -- nil while not built (too far away)
	Sections: { [string]: BuiltSection },
	Dirty: { [string]: boolean },
	Connection: RBXScriptConnection,
}

local entries: { [Model]: Entry } = {}

----------------------------------------------------------------------
-- State
----------------------------------------------------------------------

type State = HairStyles.SectionState & { Tint: Color3, Material: Enum.Material, Shine: number }

local function readState(model: Model, sectionName: string): State?
	local function get(field: string): any
		return model:GetAttribute("Hair" .. field .. "_" .. sectionName)
	end
	local length = get("Len")
	if type(length) ~= "number" then
		return nil
	end
	local fadesText = get("Fades")
	local fades = if type(fadesText) == "string" and fadesText ~= "" then string.split(fadesText, ",") else nil
	local tint = get("Tint")
	local materialName = get("Mat")
	local material = Enum.Material.SmoothPlastic
	if type(materialName) == "string" then
		pcall(function()
			material = (Enum.Material :: any)[materialName]
		end)
	end
	return {
		Length = length,
		Fades = fades,
		FadeTop = tonumber(get("FadeTop")) or 1,
		FadeFloor = tonumber(get("FadeFloor")),
		Tint = if typeof(tint) == "Color3" then tint else Color3.new(0.2, 0.15, 0.1),
		Material = material,
		Shine = tonumber(get("Shine")) or 0,
	}
end

local function shaded(base: Color3, shade: number): Color3
	return if shade >= 0 then base:Lerp(Color3.new(1, 1, 1), shade) else base:Lerp(Color3.new(0, 0, 0), -shade)
end

----------------------------------------------------------------------
-- Layout
----------------------------------------------------------------------

local function newPart(head: BasePart, folder: Instance, part: BasePart): (BasePart, Weld)
	part.Anchored = false
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Massless = true
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.CFrame = head.CFrame
	local weld = Instance.new("Weld")
	weld.Part0 = head
	weld.Part1 = part
	weld.Parent = part
	part.Parent = folder
	return part, weld
end

local function layoutSection(entry: Entry, sectionName: string, state: State)
	local built = entry.Sections[sectionName]
	local head = entry.Model:FindFirstChild("Head")
	if not built or not head or not head:IsA("BasePart") then
		return
	end
	local h = head.Size
	local skin = entry.Model:GetAttribute("SkinColor")
	local skinColor = if typeof(skin) == "Color3" then skin else Color3.fromRGB(205, 160, 125)

	for _, item in built.Strands do
		local s = item.Strand
		local effective = HairStyles.Effective(state, s.Pos, s.Normal)
		local visible = effective >= HairStyles.SkinBelow
		-- Cutting trims from the tip: keep this much of the polyline (never less than stubble).
		local keep = math.max(s.Length * math.max(effective, 0), STUBBLE)
		local alpha = if visible then math.clamp(1 - (effective - HairStyles.SkinBelow) / 0.25, 0, 0.72) else 1
		local color = skinColor:Lerp(shaded(state.Tint, s.Shade), 0.85 + 0.15 * math.clamp(effective, 0, 1))
		-- Short hair lies close and dense: widen short strands so a short cut reads as an even layer.
		local width = s.Width * (1 + 1.1 * (1 - math.clamp(effective / 0.6, 0, 1)))
		local done = 0
		for i, part in item.Parts do
			local a, b = s.Points[i], s.Points[i + 1]
			local full = (b - a).Magnitude
			local length = math.clamp(keep - done, 0, full)
			done += full
			if length <= 1e-4 then
				part.Transparency = 1
				continue
			end
			local dir = (b - a).Unit
			local centre = (a + dir * (length / 2)) * h
			-- Width lies across the head; fall back when the piece points straight out.
			local up = if math.abs(dir:Dot(s.Normal)) > 0.97 then (if math.abs(dir.X) < 0.9 then Vector3.xAxis else Vector3.zAxis) else s.Normal
			part.Size = Vector3.new(width * h.X, HairStyles.Thickness * h.X, (length + 0.012) * h.X) -- slight overlap closes the gap at a bend
			item.Welds[i].C0 = CFrame.lookAt(centre, centre + dir, up)
			part.Transparency = alpha
			part.Color = color
			part.Material = state.Material
			part.Reflectance = if visible then state.Shine else 0
		end
	end

	local cap = built.Cap
	if cap then
		-- Head-mesh copy over the crown: thin and stubbly when buzzed, solid hair colour otherwise.
		local t = math.clamp(state.Length, 0, 1)
		cap.Part.Size = Vector3.new(1.04, 0.29 + 0.03 * t, 1.05) * h
		cap.Weld.C0 = CFrame.new(Vector3.new(0, 0.37 + 0.01 * t, 0.02) * h) * CFrame.Angles(math.rad(10), 0, 0)
		cap.Part.Color = skinColor:Lerp(shaded(state.Tint, -0.06), math.clamp(0.5 + t * 1.6, 0.5, 1))
		cap.Part.Transparency = math.clamp(0.35 - t * 1.2, 0, 0.35)
		cap.Part.Material = state.Material
	end
end

local function destroySection(entry: Entry, sectionName: string)
	local built = entry.Sections[sectionName]
	if not built then
		return
	end
	for _, item in built.Strands do
		for _, part in item.Parts do
			part:Destroy()
		end
	end
	if built.Cap then
		built.Cap.Part:Destroy()
	end
	entry.Sections[sectionName] = nil
end

local function buildSection(entry: Entry, sectionName: string)
	destroySection(entry, sectionName)
	local model, folder = entry.Model, entry.Folder
	local head = model:FindFirstChild("Head")
	local styleName = model:GetAttribute("HairStyle")
	local style = if type(styleName) == "string" then HairStyles.ByName(styleName) else nil
	local state = readState(model, sectionName)
	if not folder or not head or not head:IsA("BasePart") or not style or not state then
		return
	end
	local seed = tonumber(model:GetAttribute("HairSeed")) or 1
	local built: BuiltSection = { Strands = {} }
	for index, strand in HairStyles.Strands(style, sectionName, seed) do
		local item: BuiltStrand = { Parts = {}, Welds = {}, Strand = strand }
		for _ = 2, #strand.Points do
			local part, weld = newPart(head, folder, Instance.new("Part"))
			part.Name = sectionName .. index
			table.insert(item.Parts, part)
			table.insert(item.Welds, weld)
		end
		table.insert(built.Strands, item)
	end
	if sectionName == "Top" and head:IsA("MeshPart") then
		local copy = head:Clone()
		copy:ClearAllChildren()
		pcall(function()
			copy.TextureID = "" -- no face on the cap
		end)
		copy.Name = "HairCap"
		local part, weld = newPart(head, folder, copy)
		built.Cap = { Part = part, Weld = weld }
	end
	entry.Sections[sectionName] = built
	layoutSection(entry, sectionName, state)
end

local function build(entry: Entry)
	if entry.Folder then
		return
	end
	local folder = Instance.new("Model")
	folder.Name = "ClientHair"
	folder.Parent = entry.Model
	entry.Folder = folder
	for _, sectionName in HairStyles.Sections do
		buildSection(entry, sectionName)
	end
	table.clear(entry.Dirty)
end

local function unbuild(entry: Entry)
	for sectionName in entry.Sections do
		destroySection(entry, sectionName)
	end
	if entry.Folder then
		entry.Folder:Destroy()
		entry.Folder = nil
	end
end

----------------------------------------------------------------------
-- Tracking
----------------------------------------------------------------------

local function track(instance: Instance)
	if not instance:IsA("Model") or entries[instance] then
		return
	end
	local model = instance
	local entry: Entry
	entry = {
		Model = model,
		Folder = nil,
		Sections = {},
		Dirty = {},
		Connection = model.AttributeChanged:Connect(function(name: string)
			local sectionName = string.match(name, "^Hair%a+_(%a+)$")
			if sectionName then
				entry.Dirty[sectionName] = true
			elseif name == "HairStyle" or name == "HairSeed" then
				for _, section in HairStyles.Sections do
					entry.Dirty[section] = true
				end
			end
		end),
	}
	entries[model] = entry
end

local function untrack(instance: Instance)
	local entry = entries[instance :: Model]
	if entry then
		entry.Connection:Disconnect()
		unbuild(entry)
		entries[instance :: Model] = nil
	end
end

-- Builds / drops hair by distance from the camera.
local function updateDistances()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for model, entry in entries do
		local head = model:FindFirstChild("Head")
		local inWorld = model:IsDescendantOf(workspace) and head ~= nil and head:IsA("BasePart")
		local distance = if inWorld then (((head :: any) :: BasePart).Position - eye).Magnitude else math.huge
		if not entry.Folder and distance <= BUILD_DISTANCE then
			build(entry)
		elseif entry.Folder and distance > DROP_DISTANCE then
			unbuild(entry)
		end
	end
end

-- Applies attribute changes (cuts, washes, styling) to built hair.
local function flushDirty()
	for _, entry in entries do
		if entry.Folder and next(entry.Dirty) then
			for sectionName in entry.Dirty do
				local state = readState(entry.Model, sectionName)
				if not state then
					destroySection(entry, sectionName)
				elseif entry.Sections[sectionName] then
					layoutSection(entry, sectionName, state)
				else
					buildSection(entry, sectionName)
				end
			end
			table.clear(entry.Dirty)
		end
	end
end

function HairController.Init() end

function HairController.Start()
	for _, instance in CollectionService:GetTagged(HairStyles.Tag) do
		track(instance)
	end
	CollectionService:GetInstanceAddedSignal(HairStyles.Tag):Connect(track)
	CollectionService:GetInstanceRemovedSignal(HairStyles.Tag):Connect(untrack)

	local elapsed = CHECK_INTERVAL
	RunService.Heartbeat:Connect(function(dt: number)
		flushDirty()
		elapsed += dt
		if elapsed >= CHECK_INTERVAL then
			elapsed = 0
			updateDistances()
		end
	end)
end

return HairController
