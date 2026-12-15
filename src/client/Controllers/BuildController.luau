--!strict
-- Build mode (client, Folk Stud UI). The BUILD square on the left rail (or B) opens a bottom panel with the
-- furniture catalog and shows the shop's floor grid and no-build areas. Pick an item to buy, or click a placed
-- item to move or sell it; a box snaps to the grid under the pointer (screen centre on a gamepad), lime where it
-- fits and red where it doesn't. The server owns the layout, prices and cash: this only sends intents
-- (EditFurniture) and shows the layout it answers with. Toasts come from the server's Notify.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local FurnitureConfig = require(Shared.Config.FurnitureConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local Network = require(Shared.Network.Network)
local Format = require(Shared.Utilities.Format)
local FurnitureMath = require(Shared.Utilities.FurnitureMath)
local InputActions = require(script.Parent.Parent.Input.InputActions)
local FolkStudUI = require(script.Parent.Parent.UI.FolkStudUI) :: any
local StateController = require(script.Parent.StateController) :: any
local HaircutController = require(script.Parent.HaircutController) :: any

type Placement = FurnitureConfig.Placement

local BuildController = {}

local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GOLD = Color3.fromHex("FFE600")
local ORANGE = Color3.fromHex("FF8A00")
local RED = Color3.fromHex("FF1F2A")
local LIME = Color3.fromHex("8CFF00")

local ITEM_PALETTE: { [string]: string } = { BarberStation = "blue", WaitingChair = "orange" }

-- What the player is doing in build mode.
type Placing = { Item: string, Id: string?, R: number } -- Id set when moving a placed item

local active = false
local layout: { Placement } = {}
local busyReason: string? = nil
local placing: Placing? = nil
local selectedId: string? = nil
local requesting = false
local useScreenCentre = false
local touchPoint: Vector2? = nil
local candidate: Placement? = nil
local candidateOk = false

local shopModel: Model? = nil
local shopCF = CFrame.new()

-- UI
local gui: ScreenGui
local panel: Frame -- the stud sheet the rows sit on
local panelFrame: Frame -- the whole panel (sheet and outline), bottom centre
local fitPanel: () -> () = function() end
local hintLabel: TextLabel
local warnLabel: TextLabel
local catalogRow: Frame
local placeRow: Frame
local selectRow: Frame
local sellLabel: any
local sellHolder: Instance
local placeButton: any

-- World visuals (client only)
local visuals: Folder? = nil
local floorPlane: BasePart? = nil
local ghost: BasePart? = nil
local ghostFront: BasePart? = nil
local highlight: Highlight? = nil

local context: InputContext

----------------------------------------------------------------------
-- Helpers
----------------------------------------------------------------------

local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

-- A text label in the kit's look (Heavy font, black bevel outline), shrinking to fit.
local function label(parent: Instance, props: { [string]: any }, size: number, color: Color3): TextLabel
	local l = create("TextLabel", props, parent)
	l.BackgroundTransparency = 1
	l.TextColor3 = color
	l.TextScaled = true
	if props.ZIndex == nil then
		l.ZIndex = 5
	end
	create("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 8 }, l)
	FolkStudUI.styleText(l)
	return l
end

local function cash(): number
	local state = StateController.Get()
	return if type(state) == "table" and type(state.Cash) == "number" then state.Cash else 0
end

local function findShop(): Model?
	local found = workspace:FindFirstChild("Shop_" .. Players.LocalPlayer.UserId, true)
	return if found and found:IsA("Model") then found else nil
end

-- Shop-local floor point -> world CFrame (a little above the floor).
local function floorAt(x: number, z: number, lift: number): CFrame
	return shopCF * CFrame.new(x, ShopConfig.Shop.FloorThickness + lift, z)
end

----------------------------------------------------------------------
-- World visuals: grid lines, no-build areas, the ghost box
----------------------------------------------------------------------

local function flat(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, transparency: number): BasePart
	return create("Part", {
		Name = name,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Material = Enum.Material.SmoothPlastic,
		Size = size,
		CFrame = cf,
		Color = color,
		Transparency = transparency,
	}, parent)
end

local function buildVisuals()
	local cell = FurnitureConfig.Cell
	local origin = FurnitureConfig.Origin
	local width, depth = FurnitureConfig.Columns * cell, FurnitureConfig.Rows * cell
	local cx, cz = origin.X + width / 2, origin.Z + depth / 2
	local folder = create("Folder", { Name = "BuildModeVisuals" }, workspace)
	visuals = folder

	for i = 0, FurnitureConfig.Columns do
		flat(folder, "GridX", Vector3.new(0.12, 0.05, depth), floorAt(origin.X + i * cell, cz, 0.06), WHITE, 0.45)
	end
	for i = 0, FurnitureConfig.Rows do
		flat(folder, "GridZ", Vector3.new(width, 0.05, 0.12), floorAt(cx, origin.Z + i * cell, 0.06), WHITE, 0.45)
	end
	for _, area in FurnitureConfig.Blocked do
		flat(folder, "NoBuild", Vector3.new(area.X2 - area.X1, 0.05, area.Z2 - area.Z1), floorAt((area.X1 + area.X2) / 2, (area.Z1 + area.Z2) / 2, 0.08), RED, 0.65)
	end

	-- The only thing the pointer ray can hit while placing.
	local plane = flat(folder, "Floor", Vector3.new(width, 0.1, depth), floorAt(cx, cz, 0.05), WHITE, 1)
	plane.CanQuery = true
	floorPlane = plane

	local box = flat(folder, "Ghost", Vector3.new(2, 3, 2), CFrame.new(), LIME, 0.55)
	box.Material = Enum.Material.Neon
	box.Transparency = 1
	ghost = box
	-- A strip on the side the customer faces.
	local front = flat(folder, "GhostFront", Vector3.new(1, 0.3, 0.4), CFrame.new(), WHITE, 1)
	front.Material = Enum.Material.Neon
	ghostFront = front
end

local function destroyVisuals()
	if visuals then
		visuals:Destroy()
	end
	visuals, floorPlane, ghost, ghostFront = nil, nil, nil, nil
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
end

local function itemModel(id: string): Model?
	local shop = shopModel
	local folder = shop and shop:FindFirstChild("Furniture")
	local found = folder and folder:FindFirstChild("Furniture_" .. id)
	return if found and found:IsA("Model") then found else nil
end

local function setHighlight(id: string?)
	if highlight then
		highlight:Destroy()
		highlight = nil
	end
	local model = if id then itemModel(id) else nil
	if model then
		highlight = create("Highlight", {
			FillColor = GOLD,
			FillTransparency = 0.75,
			OutlineColor = GOLD,
			DepthMode = Enum.HighlightDepthMode.Occluded,
			Adornee = model,
		}, visuals)
	end
end

----------------------------------------------------------------------
-- Panel
----------------------------------------------------------------------

local function refreshPanel()
	local p = placing
	catalogRow.Visible = p == nil and selectedId == nil
	placeRow.Visible = p ~= nil
	selectRow.Visible = p == nil and selectedId ~= nil
	warnLabel.Text = if busyReason then "Close your shop and let customers leave to make changes" else ""

	if p then
		local item = FurnitureConfig.Items[p.Item]
		hintLabel.Text = if p.Id
			then string.format("Moving the %s: pick a lime spot. R turns it.", item.Name)
			else string.format("Placing a %s for %s: pick a lime spot. R turns it.", item.Name, Format.Money(item.Price))
	elseif selectedId then
		local current = FurnitureMath.Find(layout, selectedId)
		local item = current and FurnitureConfig.Items[current.Item]
		if current and item then
			-- Fixtures (and the last station / chair) can only be moved.
			local canSell = item.Buyable and FurnitureMath.Count(layout, current.Item) > item.Min
			hintLabel.Text = if canSell
				then string.format("%s selected.", item.Name)
				else string.format("%s selected. Your shop needs it: you can move it but not sell it.", item.Name)
			sellLabel.Text = "SELL  " .. Format.Money(FurnitureMath.SellPrice(current.Item))
			sellHolder.Visible = canSell
		end
	else
		hintLabel.Text = "Buy something below, or click anything you placed (chairs, stations, desk, shelf, lamp) to move it."
	end
end

local function hideGhost()
	if ghost and ghostFront then
		ghost.Transparency = 1
		ghostFront.Transparency = 1
	end
	candidate = nil
	candidateOk = false
	if placeButton then
		placeButton.Active = false
	end
end

local function select(id: string?)
	selectedId = id
	setHighlight(id)
	refreshPanel()
end

local function startPlacing(itemId: string, id: string?, r: number)
	placing = { Item = itemId, Id = id, R = r }
	selectedId = id
	setHighlight(id)
	refreshPanel()
end

local function cancel()
	if placing then
		placing = nil
		hideGhost()
		select(nil)
	elseif selectedId then
		select(nil)
	end
end

----------------------------------------------------------------------
-- Server calls
----------------------------------------------------------------------

local function applyLayout(result: any)
	if type(result) == "table" and type(result.layout) == "table" then
		layout = FurnitureMath.Sanitize(result.layout)
	end
end

-- Edits need a closed, empty shop (the server checks too); the HUD state says whether it is.
local function updateBusy()
	local state = StateController.Get()
	local busy = type(state) == "table" and (state.ShopOpen == true or (tonumber(state.CustomersInShop) or 0) > 0)
	busyReason = if busy then "FurnitureShopBusy" else nil
end

local function fetch()
	local ok, result = pcall(function()
		return Network.Function("GetFurniture"):InvokeServer()
	end)
	if ok then
		applyLayout(result)
		refreshPanel()
	end
end

local function edit(action: string, args: { [string]: any }): boolean
	if requesting then
		return false
	end
	requesting = true
	local ok, result = pcall(function()
		return Network.Function("EditFurniture"):InvokeServer(action, args)
	end)
	requesting = false
	if not ok or type(result) ~= "table" then
		return false
	end
	applyLayout(result)
	return result.ok == true
end

local function confirm()
	local p, c = placing, candidate
	if not p or not c or not candidateOk then
		return
	end
	if p.Id then
		if edit("Move", { Id = p.Id, X = c.X, Z = c.Z, R = c.R }) then
			placing = nil
			hideGhost()
			select(nil)
		end
	else
		if edit("Buy", { Item = p.Item, X = c.X, Z = c.Z, R = c.R }) then
			-- Keep placing the same item while there is room for another (handy for rows of chairs).
			local item = FurnitureConfig.Items[p.Item]
			if FurnitureMath.Count(layout, p.Item) >= item.Max then
				placing = nil
				hideGhost()
			end
			refreshPanel()
		end
	end
end

local function sellSelected()
	local id = selectedId
	if id and edit("Sell", { Id = id }) then
		select(nil)
	end
end

local function moveSelected()
	local id = selectedId
	local current = if id then FurnitureMath.Find(layout, id) else nil
	if current then
		startPlacing(current.Item, current.Id, current.R)
	end
end

local function rotate()
	local p = placing
	if p then
		p.R = (p.R + 1) % 4
	end
end

----------------------------------------------------------------------
-- Pointer -> grid
----------------------------------------------------------------------

-- The viewport point the player is aiming with: mouse, last touch, or screen centre on a gamepad.
local function aimPoint(): Vector2?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	if useScreenCentre then
		return camera.ViewportSize / 2
	end
	if touchPoint then
		return touchPoint
	end
	return UserInputService:GetMouseLocation()
end

local function castAt(point: Vector2, include: { Instance }): RaycastResult?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ViewportPointToRay(point.X, point.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = include
	return workspace:Raycast(ray.Origin, ray.Direction * 300, params)
end

local function updateGhost()
	local p = placing
	local plane, box, front = floorPlane, ghost, ghostFront
	local point = aimPoint()
	if not p or not plane or not box or not front or not point then
		return
	end
	local hit = castAt(point, { plane })
	if not hit then
		hideGhost()
		return
	end
	local localPoint = shopCF:PointToObjectSpace(hit.Position)
	local x, z = FurnitureMath.Snap(p.Item, p.R, localPoint.X, localPoint.Z)
	local c: Placement = { Id = p.Id or "", Item = p.Item, X = x, Z = z, R = p.R }
	local item = FurnitureConfig.Items[p.Item]
	local ok = FurnitureMath.CanPlace(layout, c)
	if not p.Id then
		ok = ok and FurnitureMath.Count(layout, p.Item) < item.Max and cash() >= item.Price
	end
	candidate, candidateOk = c, ok and busyReason == nil

	local cx, cz, yaw = FurnitureMath.Center(c)
	local w, d = FurnitureMath.Footprint(p.Item, p.R)
	local cell = FurnitureConfig.Cell
	box.Size = Vector3.new(w * cell - 0.2, 3, d * cell - 0.2)
	box.CFrame = floorAt(cx, cz, 1.5)
	box.Color = if candidateOk then LIME else RED
	box.Transparency = 0.55
	-- Front strip on the side the sitter faces (local -Z), turned with the item.
	local itemDepth = item.Depth * cell
	front.Size = Vector3.new(item.Width * cell * 0.6, 0.3, 0.4)
	front.CFrame = floorAt(cx, cz, 3.1) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, 0, -itemDepth / 2 + 0.3)
	front.Transparency = 0.1
	placeButton.Active = candidateOk
end

-- Clicking or tapping a placed item selects it. Thin items (the lamp) are hard to hit from above, so a click on
-- the floor inside an item's footprint selects it too.
local function trySelect(point: Vector2)
	local shop = shopModel
	local folder = shop and shop:FindFirstChild("Furniture")
	if not folder then
		return
	end
	local hit = castAt(point, { folder })
	local inst: Instance? = hit and hit.Instance
	while inst and inst ~= folder do
		local id = inst:GetAttribute("FurnitureId")
		if type(id) == "string" then
			select(id)
			return
		end
		inst = inst.Parent
	end
	local plane = floorPlane
	local floorHit = plane and castAt(point, { plane })
	if floorHit then
		local localPoint = shopCF:PointToObjectSpace(floorHit.Position)
		local under = FurnitureMath.At(layout, localPoint.X, localPoint.Z)
		if under then
			select(under.Id)
		end
	end
end

----------------------------------------------------------------------
-- Build camera: an angled overhead view of the whole floor with the roof hidden (locally) so the room shows.
----------------------------------------------------------------------

local CAMERA_PITCH = math.rad(75) -- how steeply the build camera looks down
local savedCameraType: Enum.CameraType? = nil
local savedCameraCFrame: CFrame? = nil -- the player's view, given back on exit
local hiddenParts: { BasePart } = {}
local CEILING_PROPS = { CeilingFan = true, CeilingLight = true, Pendant = true }

local function setRoofHidden(hidden: boolean)
	for _, part in hiddenParts do
		part.LocalTransparencyModifier = 0
	end
	table.clear(hiddenParts)
	local shop = shopModel
	if not hidden or not shop then
		return
	end
	-- The roof (with its ceiling) and everything hanging from it would block the view from above.
	local covers: { Instance } = {}
	local roof = shop:FindFirstChild("Roof")
	if roof then
		table.insert(covers, roof)
	end
	for _, d in shop:GetDescendants() do
		if CEILING_PROPS[d.Name] then
			table.insert(covers, d)
		end
	end
	for _, cover in covers do
		for _, d in cover:GetDescendants() do
			if d:IsA("BasePart") then
				d.LocalTransparencyModifier = 1
				table.insert(hiddenParts, d)
			end
		end
	end
end

-- Far enough back that the floor grid fits the band between the top of the screen and the build panel, tilted
-- so the floor's centre sits in the middle of that band.
local function buildCameraCFrame(camera: Camera): CFrame
	local cell = FurnitureConfig.Cell
	local origin = FurnitureConfig.Origin
	local width, depth = FurnitureConfig.Columns * cell, FurnitureConfig.Rows * cell
	local view = camera.ViewportSize
	local inset = GuiService:GetGuiInset()
	local bandTop = inset.Y
	local bandBottom = view.Y
	if panelFrame and gui.Enabled then
		bandBottom = math.clamp(panelFrame.AbsolutePosition.Y + inset.Y, view.Y * 0.4, view.Y)
	end
	local tanV = math.tan(math.rad(camera.FieldOfView) / 2)
	local tanH = tanV * view.X / math.max(view.Y, 1)
	local band = (bandBottom - bandTop) / math.max(view.Y, 1)
	local fitWidth = (width * 0.55) / tanH
	local fitDepth = (depth * math.sin(CAMERA_PITCH) * 0.6) / (tanV * band)
	local distance = math.max(fitWidth, fitDepth)
	local centre = floorAt(origin.X + width / 2, origin.Z + depth / 2, 0).Position
	local back = shopCF:VectorToWorldSpace(Vector3.new(0, math.sin(CAMERA_PITCH), math.cos(CAMERA_PITCH)))
	local bandMiddle = (bandTop + bandBottom) / 2 / math.max(view.Y, 1) -- 0 = top of the screen, 1 = bottom
	local tilt = math.atan((1 - 2 * bandMiddle) * tanV)
	return CFrame.lookAt(centre + back * distance, centre) * CFrame.Angles(-tilt, 0, 0)
end

local function holdBuildCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		savedCameraType = savedCameraType or camera.CameraType
		savedCameraCFrame = savedCameraCFrame or camera.CFrame
		camera.CameraType = Enum.CameraType.Scriptable
	end
	camera.CFrame = buildCameraCFrame(camera)
end

local function releaseBuildCamera()
	local camera = workspace.CurrentCamera
	if camera then
		camera.CameraType = savedCameraType or Enum.CameraType.Custom
		if savedCameraCFrame then
			camera.CFrame = savedCameraCFrame
		end
	end
	savedCameraType, savedCameraCFrame = nil, nil
end

----------------------------------------------------------------------
-- Enter / exit
----------------------------------------------------------------------

local renderConnection: RBXScriptConnection? = nil

local function exit()
	if not active then
		return
	end
	active = false
	placing, selectedId, touchPoint = nil, nil, nil
	destroyVisuals()
	context.Enabled = false
	gui.Enabled = false
	FolkStudUI.sound("Close")
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	setRoofHidden(false)
	releaseBuildCamera()
end

local function enter()
	if active or HaircutController.IsActive() then
		return
	end
	local shop = findShop()
	local origin = shop and shop:GetAttribute("ShopOrigin")
	if not shop or typeof(origin) ~= "CFrame" then
		return
	end
	shopModel, shopCF = shop, origin
	active = true
	updateBusy()
	local equipment = Players.LocalPlayer.PlayerGui:FindFirstChild("FolkEquipment")
	if equipment and equipment:IsA("ScreenGui") and equipment.Enabled then
		FolkStudUI.show(equipment, false)
	end
	buildVisuals()
	gui.Enabled = true
	fitPanel()
	context.Enabled = true
	FolkStudUI.sound("Open")
	refreshPanel()
	task.spawn(fetch)
	setRoofHidden(true)
	renderConnection = RunService.RenderStepped:Connect(function()
		holdBuildCamera()
		updateGhost()
	end)
end

function BuildController.Toggle()
	if active then
		exit()
	else
		enter()
	end
end

function BuildController.IsActive(): boolean
	return active
end

----------------------------------------------------------------------
-- UI construction
----------------------------------------------------------------------

local function row(name: string): Frame
	local f = create("Frame", { Name = name, Size = UDim2.new(1, -200, 0, 72), Position = UDim2.fromOffset(16, 82), BackgroundTransparency = 1, ZIndex = 3 }, panel)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		Padding = UDim.new(0, 12),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, f)
	return f
end

local function build(playerGui: PlayerGui)
	gui = create("ScreenGui", {
		Name = "BuildUI",
		ResetOnSpawn = false,
		DisplayOrder = 30,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		Enabled = false,
	}, playerGui)

	local frame, sheet = FolkStudUI.panel(gui, "Panel", 760, 170)
	frame.AnchorPoint = Vector2.new(0.5, 1)
	frame.Position = UDim2.new(0.5, 0, 1, -22)
	panelFrame = frame
	local scale = create("UIScale", {}, frame)
	-- Centred, but kept clear of the shop card in the bottom-left corner (on a phone it would overlap), shrinking
	-- the panel if the space to the card's right is too narrow.
	fitPanel = function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local view = gui.AbsoluteSize
		local s = math.clamp(math.min(camera.ViewportSize.X / 820, camera.ViewportSize.Y / 520), 0.5, 1)
		local left = 0
		local hud = Players.LocalPlayer.PlayerGui:FindFirstChild("MainHUD")
		local card = hud and hud:FindFirstChild("ShopPanel")
		if card and card:IsA("GuiObject") and card.Visible then
			left = card.AbsolutePosition.X + card.AbsoluteSize.X + 8 - gui.AbsolutePosition.X
		end
		s = math.min(s, (view.X - left - 8) / 760)
		scale.Scale = s
		frame.Position = UDim2.new(0, math.max(view.X / 2, left + 760 * s / 2), 1, -22)
	end
	fitPanel()
	if workspace.CurrentCamera then
		workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fitPanel)
	end
	-- A ScreenGui reports a placeholder size until it is enabled and laid out: fit again once the real one is in.
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitPanel)
	panel = sheet -- everything else goes on the sheet

	local title = label(sheet, { Size = UDim2.fromOffset(220, 34), Position = UDim2.fromOffset(16, 8), TextXAlignment = Enum.TextXAlignment.Left, Text = "BUILD MODE" }, 30, WHITE)
	create("UIGradient", { Rotation = 90, Color = ColorSequence.new(GOLD, ORANGE) }, title)
	warnLabel = label(sheet, { Size = UDim2.new(1, -420, 0, 24), Position = UDim2.fromOffset(240, 14), TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, 18, RED)
	hintLabel = label(sheet, { Size = UDim2.new(1, -200, 0, 24), Position = UDim2.fromOffset(16, 46), TextXAlignment = Enum.TextXAlignment.Left, Text = "" }, 19, WHITE)

	-- Catalog: one tile per item with its icon, name and price.
	catalogRow = row("Catalog")
	for order, itemId in FurnitureConfig.Catalog do
		local item = FurnitureConfig.Items[itemId]
		local b = FolkStudUI.layoutButton(catalogRow, "Buy" .. itemId, "", 250, 64, FolkStudUI.COLOR[ITEM_PALETTE[itemId] or "blue"], 14)
		b.Parent.LayoutOrder = order
		FolkStudUI.glyph(b, "Icon", item.Icon, 34, 30, 30, b.ZIndex + 1)
		label(b, { Size = UDim2.fromOffset(180, 26), Position = UDim2.fromOffset(62, 6), TextXAlignment = Enum.TextXAlignment.Left, Text = item.Name, ZIndex = b.ZIndex + 2 }, 20, WHITE)
		label(b, { Size = UDim2.fromOffset(180, 24), Position = UDim2.fromOffset(62, 32), TextXAlignment = Enum.TextXAlignment.Left, Text = Format.Money(item.Price), ZIndex = b.ZIndex + 2 }, 20, GOLD)
		b.Activated:Connect(function()
			startPlacing(itemId, nil, 0)
		end)
	end

	-- While placing: PLACE (touch / gamepad; a mouse click also places), ROTATE, CANCEL.
	placeRow = row("Placing")
	placeButton = FolkStudUI.layoutButton(placeRow, "Place", "PLACE", 160, 56, FolkStudUI.COLOR.lime, 22)
	placeButton.Activated:Connect(confirm)
	local rotateButton = FolkStudUI.layoutButton(placeRow, "Rotate", "TURN  [R]", 160, 56, FolkStudUI.COLOR.blue, 22)
	rotateButton.Activated:Connect(rotate)
	local cancelButton = FolkStudUI.layoutButton(placeRow, "Cancel", "CANCEL  [Q]", 180, 56, FolkStudUI.COLOR.red, 22)
	cancelButton.Activated:Connect(cancel)

	-- A placed item is selected: MOVE, SELL (part refund), CANCEL.
	selectRow = row("Selected")
	local moveButton = FolkStudUI.layoutButton(selectRow, "Move", "MOVE", 160, 56, FolkStudUI.COLOR.blue, 22)
	moveButton.Activated:Connect(moveSelected)
	local sellButton
	sellButton, sellLabel = FolkStudUI.layoutButton(selectRow, "Sell", "SELL", 200, 56, FolkStudUI.COLOR.orange, 22)
	sellButton.Activated:Connect(sellSelected)
	sellHolder = sellButton.Parent
	local backButton = FolkStudUI.layoutButton(selectRow, "Back", "BACK  [Q]", 160, 56, FolkStudUI.COLOR.red, 22)
	backButton.Activated:Connect(cancel)

	local done = FolkStudUI.pressButton(sheet, "Done", "DONE  [B]", 760 - 16 - 160, 90, 160, 56, FolkStudUI.COLOR.lime, 22)
	done.Activated:Connect(exit)
end

-- The rail's BUILD square (built by EquipmentController): an icon, and it toggles build mode.
local function wireRail(playerGui: PlayerGui)
	task.spawn(function()
		local hud = playerGui:WaitForChild("FolkHud", 20)
		local tile = hud and hud:FindFirstChild("TileBUILD", true)
		if not tile or not tile:IsA("GuiButton") then
			return
		end
		FolkStudUI.glyph(tile, "Icon", "🔨", 56, 40, 52, tile.ZIndex + 1)
		tile.Activated:Connect(BuildController.Toggle)
		-- The equipment store opening ends build mode.
		local store = playerGui:WaitForChild("FolkEquipment", 20)
		if store and store:IsA("ScreenGui") then
			store:GetPropertyChangedSignal("Enabled"):Connect(function()
				if store.Enabled then
					exit()
				end
			end)
		end
	end)
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

function BuildController.Init() end

function BuildController.Start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	build(playerGui)
	wireRail(playerGui)

	-- B toggles build mode from anywhere (outside a haircut).
	local toggleContext = InputActions.Context("BuildToggleContext", 500, false, true)
	InputActions.Bool(toggleContext, "ToggleBuild", { Enum.KeyCode.B }).Pressed:Connect(BuildController.Toggle)

	-- While building: sink these so they don't also jump or move the camera.
	context = InputActions.Context("BuildContext", 1500, true, false)
	InputActions.Bool(context, "Rotate", { Enum.KeyCode.R, Enum.KeyCode.ButtonY }).Pressed:Connect(rotate)
	InputActions.Bool(context, "Cancel", { Enum.KeyCode.Q, Enum.KeyCode.ButtonB }).Pressed:Connect(cancel)
	InputActions.Bool(context, "Place", { Enum.KeyCode.Return, Enum.KeyCode.ButtonA }).Pressed:Connect(function()
		if placing then
			confirm()
		else
			local point = aimPoint()
			if point then
				trySelect(point)
			end
		end
	end)

	-- Pointer: where the player aims, and clicks / taps in the world (GUI clicks are already handled).
	UserInputService.InputChanged:Connect(function(input, processed)
		if input.UserInputType == Enum.UserInputType.MouseMovement then
			useScreenCentre, touchPoint = false, nil
		elseif input.UserInputType == Enum.UserInputType.Touch then
			-- A dragged finger moves the box (touch positions leave out the top bar inset; the ray needs it).
			if active and not processed then
				useScreenCentre = false
				touchPoint = Vector2.new(input.Position.X, input.Position.Y) + GuiService:GetGuiInset()
			end
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 then
			useScreenCentre = true
		end
	end)
	UserInputService.InputBegan:Connect(function(input, processed)
		if not active or processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton1 then
			useScreenCentre, touchPoint = false, nil
			if placing then
				confirm()
			else
				trySelect(UserInputService:GetMouseLocation())
			end
		elseif input.UserInputType == Enum.UserInputType.Touch then
			useScreenCentre = false
			local inset = GuiService:GetGuiInset()
			local point = Vector2.new(input.Position.X, input.Position.Y) + inset
			touchPoint = point
			if not placing then
				trySelect(point)
			end
		elseif input.UserInputType == Enum.UserInputType.Gamepad1 then
			useScreenCentre = true
		end
	end)

	-- Leave build mode if the character resets or a haircut starts.
	Players.LocalPlayer.CharacterAdded:Connect(exit)
	StateController.Changed:Connect(function()
		if not active then
			return
		end
		if HaircutController.IsActive() then
			exit()
			return
		end
		updateBusy()
		refreshPanel()
	end)
end

return BuildController
