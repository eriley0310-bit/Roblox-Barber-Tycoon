--!strict
-- Haircut minigame (client). The server owns the session; this shows the stage plan, lets the player
-- pick a tool and time each cut, and sends intents (tool id / hit accuracy / skip / cancel).
-- Inputs: keyboard (1-7 tools, Space cut, F finish-skip, Q cancel), gamepad (D-pad/bumpers choose,
-- X pick, A cut, Y skip, B cancel), mouse and touch via the on-screen buttons.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local BusinessMath = require(Shared.Utilities.BusinessMath)
local Format = require(Shared.Utilities.Format)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local Network = require(Shared.Network.Network)
local InputActions = require(script.Parent.Parent.Input.InputActions)
local FolkStudUI = require(script.Parent.Parent.UI.FolkStudUI) :: any

local HaircutController = {}

-- Folk Stud text colours: white text with a black outline on the white sheet, burning accents.
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local GOLD = Color3.fromHex("FFE600")
local ORANGE = Color3.fromHex("FF8A00")
local LIME = Color3.fromHex("8CFF00")
local RED = Color3.fromHex("FF1F2A")

local SECTION_NAMES: { [string]: string } = {
	Top = "Top",
	LeftSide = "Left side",
	RightSide = "Right side",
	Back = "Back",
	Beard = "Beard",
}

local TOOL_KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven }

type StageView = {
	Hint: string,
	Tool: string?,
	ToolName: string?,
	Sections: { string },
	Optional: boolean,
	ZoneWidth: number?, -- this stage's timing (scaled by the tool's equipment level)
	SweepPeriod: number?,
}
type ToolView = { Id: string, Name: string }

type Session = {
	Id: string,
	ServiceName: string,
	CustomerName: string,
	Price: number,
	Stages: { StageView },
	Tray: { ToolView },
	SweepPeriod: number, -- the current stage's timing
	ZoneWidth: number,
	BaseSweepPeriod: number, -- the session's timing, for a stage that sends none
	BaseZoneWidth: number,
	MinHitInterval: number,
	Head: BasePart?,
	StageIndex: number,
	SectionIndex: number,
	ToolSelected: boolean,
	AwaitingSince: number?,
	LastHitAt: number,
	ZoneCenter: number,
	SweepStart: number,
	TotalHits: number,
	DoneHits: number,
}

local session: Session? = nil
local highlightIndex = 1

-- UI references (built in Start)
local gui: ScreenGui
local panel: Frame
local scale: UIScale
local titleLabel: TextLabel
local stageLabel: TextLabel
local sectionsLabel: TextLabel
local instructionLabel: TextLabel
local feedbackLabel: TextLabel
local feedbackStroke: UIStroke
local trayFrame: Frame
local toolButtons: { any } = {} -- kit buttons (untyped)
local bar: Frame
local zone: Frame
local marker: Frame
local progressFill: Frame
local cutButton: any -- kit buttons
local skipButton: any
local cancelButton: any
local resultPanel: Frame
local resultTitle: TextLabel
local resultBody: TextLabel

local context: InputContext
local renderConnection: RBXScriptConnection? = nil
local savedCameraType: Enum.CameraType? = nil
local resultToken = 0

----------------------------------------------------------------------
-- UI construction
----------------------------------------------------------------------

local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

-- A text label in the kit's look: Heavy font and the black bevel outline.
local function label(parent: Instance, props: { [string]: any }, size: number, color: Color3): TextLabel
	local l = create("TextLabel", props, parent)
	l.BackgroundTransparency = 1
	l.TextSize = size
	l.TextColor3 = color
	if props.ZIndex == nil then
		l.ZIndex = 5
	end
	FolkStudUI.styleText(l)
	return l
end

local function corner(parent: Instance, radius: number)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

-- Shrinks text to fit its box (never above `max`) instead of overflowing.
local function fit(l: TextLabel | TextButton, max: number)
	l.TextScaled = true
	create("UITextSizeConstraint", { MaxTextSize = max, MinTextSize = 8 }, l)
end

local function build()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = create("ScreenGui", {
		Name = "HaircutUI",
		ResetOnSpawn = false,
		DisplayOrder = 20,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		Enabled = true,
	}, playerGui)

	-- The kit's white studded sheet, anchored to the bottom of the screen.
	local sheet
	panel, sheet = FolkStudUI.panel(gui, "Panel", 680, 360)
	panel.AnchorPoint = Vector2.new(0.5, 1)
	panel.Position = UDim2.new(0.5, 0, 1, -22)
	panel.Visible = false
	scale = create("UIScale", {}, panel)

	titleLabel = label(sheet, { Size = UDim2.new(1, -32, 0, 30), Position = UDim2.fromOffset(16, 10), TextXAlignment = Enum.TextXAlignment.Left }, 26, WHITE)
	fit(titleLabel, 26)
	create("UIGradient", { Rotation = 90, Color = ColorSequence.new(GOLD, ORANGE) }, titleLabel)

	stageLabel = label(sheet, { Size = UDim2.new(1, -32, 0, 24), Position = UDim2.fromOffset(16, 44), TextXAlignment = Enum.TextXAlignment.Left, RichText = true }, 20, WHITE)
	fit(stageLabel, 20)
	sectionsLabel = label(sheet, { Size = UDim2.new(1, -32, 0, 20), Position = UDim2.fromOffset(16, 70), TextXAlignment = Enum.TextXAlignment.Left, RichText = true }, 17, WHITE)
	fit(sectionsLabel, 17)

	-- Overall progress: the kit's white track with a lime fill.
	local _progress
	_progress, progressFill = FolkStudUI.track(sheet, "Progress", 16, 98, 608, 14)

	-- Tool tray (STEP badges sit above the tiles)
	trayFrame = create("Frame", { Size = UDim2.new(1, -32, 0, 80), Position = UDim2.fromOffset(16, 136), BackgroundTransparency = 1, ZIndex = 3 }, sheet)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 18), -- room for the needed-tool halo
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, trayFrame)

	instructionLabel = label(sheet, { Size = UDim2.new(1, -32, 0, 24), Position = UDim2.fromOffset(16, 222), TextXAlignment = Enum.TextXAlignment.Center }, 20, WHITE)
	fit(instructionLabel, 20)

	-- Timing bar: white track, the lime zone scores, the gold strip in its middle is Perfect.
	bar = create("Frame", { Name = "TimingBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 254), Size = UDim2.fromOffset(600, 34), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3 }, sheet)
	corner(bar, 17)
	create("UIStroke", { Color = BLACK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, bar)
	zone = create("Frame", { Name = "Zone", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.2, 1), Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3 }, bar)
	corner(zone, 10)
	create("UIGradient", { Rotation = 90, Color = ColorSequence.new(FolkStudUI.COLOR.lime[1], FolkStudUI.COLOR.lime[2]) }, zone)
	create("UIStroke", { Color = BLACK, Thickness = 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, zone)
	local perfect = create("Frame", { Name = "Perfect", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(HaircutConfig.Timing.PerfectFraction, 1), Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 3 }, zone)
	corner(perfect, 6)
	create("UIGradient", { Rotation = 90, Color = ColorSequence.new(GOLD, ORANGE) }, perfect)
	marker = create("Frame", { Name = "Marker", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 10, 1, 18), Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = WHITE, BorderSizePixel = 0, ZIndex = 4 }, bar)
	corner(marker, 5)
	create("UIStroke", { Color = BLACK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, marker)

	feedbackLabel = label(sheet, { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(260, 34), Position = UDim2.new(0.5, 0, 0, 214), TextTransparency = 1, ZIndex = 8 }, 30, LIME)
	feedbackStroke = feedbackLabel:FindFirstChildOfClass("UIStroke") :: UIStroke
	feedbackStroke.Transparency = 1

	-- Action row: the kit's chunky studded buttons.
	cutButton = FolkStudUI.pressButton(sheet, "Cut", "CUT  [Space]", 220, 302, 240, 48, FolkStudUI.COLOR.lime, 24)
	skipButton = FolkStudUI.pressButton(sheet, "Skip", "SKIP  [F]", 510, 306, 154, 42, FolkStudUI.COLOR.blue, 20)
	cancelButton = FolkStudUI.pressButton(sheet, "Stop", "STOP  [Q]", 16, 306, 154, 42, FolkStudUI.COLOR.red, 20)

	-- Result card on its own sheet.
	local resultSheet
	resultPanel, resultSheet = FolkStudUI.panel(gui, "Result", 420, 176)
	resultPanel.AnchorPoint = Vector2.new(0.5, 0.5)
	resultPanel.Position = UDim2.fromScale(0.5, 0.42)
	resultPanel.Visible = false
	create("UIScale", {}, resultPanel)
	resultTitle = label(resultSheet, { Size = UDim2.new(1, -32, 0, 46), Position = UDim2.fromOffset(16, 10) }, 40, GOLD)
	resultBody = label(resultSheet, { Size = UDim2.new(1, -32, 1, -72), Position = UDim2.fromOffset(16, 60), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top }, 22, WHITE)
	fit(resultBody, 22)
end

local function updateScale()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	local value = math.clamp(math.min(viewport.X / 660, viewport.Y / 520), 0.55, 1)
	scale.Scale = value
	local resultScale = resultPanel:FindFirstChildOfClass("UIScale")
	if resultScale then
		resultScale.Scale = value
	end
end

----------------------------------------------------------------------
-- Rendering
----------------------------------------------------------------------

local function flash(text: string, color: Color3)
	feedbackLabel.Text = text
	feedbackLabel.TextColor3 = color
	feedbackLabel.TextTransparency = 0
	feedbackStroke.Transparency = 0
	feedbackLabel.Position = UDim2.new(0.5, 0, 0, 204)
	local info = TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(feedbackLabel, info, { TextTransparency = 1, Position = UDim2.new(0.5, 0, 0, 188) }):Play()
	TweenService:Create(feedbackStroke, info, { Transparency = 1 }):Play()
end

local function newZone(s: Session)
	-- Each stage has its own timing (the tool's equipment level); fall back to the session's.
	local stage = s.Stages[s.StageIndex]
	if stage then
		s.ZoneWidth = math.clamp(tonumber(stage.ZoneWidth) or s.BaseZoneWidth, 0.05, 0.6)
		s.SweepPeriod = math.max(tonumber(stage.SweepPeriod) or s.BaseSweepPeriod, 0.3)
	end
	local half = s.ZoneWidth / 2
	s.ZoneCenter = Random.new():NextNumber(half + 0.05, 1 - half - 0.05)
	s.SweepStart = os.clock()
	zone.Size = UDim2.fromScale(s.ZoneWidth, 1)
	zone.Position = UDim2.fromScale(s.ZoneCenter, 0)
end

local function markerPosition(s: Session): number
	local phase = ((os.clock() - s.SweepStart) / s.SweepPeriod) % 1
	return if phase < 0.5 then phase * 2 else 2 - phase * 2
end

-- Tray slot and display name of the tool the current step needs.
local function requiredTool(s: Session): (number?, string?)
	local stage = s.Stages[s.StageIndex]
	if not stage or not stage.Tool then
		return nil, nil
	end
	for index, tool in s.Tray do
		if tool.Id == stage.Tool then
			return index, tool.Name
		end
	end
	return nil, stage.ToolName
end

local function toolName(s: Session, id: string): string
	for _, tool in s.Tray do
		if tool.Id == id then
			return tool.Name
		end
	end
	return id
end

local function refreshTray(s: Session)
	local requiredIndex = requiredTool(s)
	local picking = not s.ToolSelected
	for index, b in toolButtons do
		-- Pulsing yellow halo around the tool the step needs, a white ring on the gamepad highlight, dimmed while cutting.
		local required = index == requiredIndex and picking
		b.Parent.Need.Visible = required
		b.Face.Highlight.Enabled = index == highlightIndex and picking
		b.Dim.Visible = not picking
		b.Active = picking
	end
	trayFrame.Visible = true
end

local function render()
	local s = session
	if not s then
		return
	end
	local stage = s.Stages[s.StageIndex]
	titleLabel.Text = string.format("%s for %s  ·  %s", s.ServiceName, s.CustomerName, Format.Money(s.Price))
	if stage then
		local _, needName = requiredTool(s)
		stageLabel.Text = string.format(
			'Step %d of %d: <font color="#FFE600">Use the %s</font>  ·  %s%s',
			s.StageIndex,
			#s.Stages,
			needName or "?",
			stage.Hint,
			if stage.Optional then " (optional)" else ""
		)
		local parts = {}
		for index, section in stage.Sections do
			local name = SECTION_NAMES[section] or section
			if index < s.SectionIndex then
				table.insert(parts, '<font color="#8CFF00">' .. name .. " ✓</font>")
			elseif index == s.SectionIndex then
				table.insert(parts, '<font color="#FFE600"><b>' .. name .. "</b></font>")
			else
				table.insert(parts, name)
			end
		end
		sectionsLabel.Text = table.concat(parts, "  ·  ")
		skipButton.Visible = stage.Optional
	end
	local needIndex, needName = requiredTool(s)
	instructionLabel.Text = if s.ToolSelected
		then "Cut while the marker is in the green zone. Gold = Perfect!"
		elseif needIndex then string.format("Pick the %s  [%d]", needName or "?", needIndex)
		else "Pick the right tool for this step"
	bar.Visible = s.ToolSelected
	cutButton.Visible = s.ToolSelected
	local done = if s.TotalHits > 0 then math.min(s.DoneHits / s.TotalHits, 1) else 0
	progressFill.Size = UDim2.fromScale(done, 1)
	progressFill.Visible = done > 0
	refreshTray(s)
end

local function buildTray(s: Session)
	for _, b in toolButtons do
		b.Parent:Destroy()
	end
	table.clear(toolButtons)
	for index, tool in s.Tray do
		local info = HaircutConfig.ToolsById[tool.Id]
		local pal = FolkStudUI.COLOR[info and info.Palette or "blue"] or FolkStudUI.COLOR.blue
		local b = FolkStudUI.layoutButton(trayFrame, "Tool" .. index, "", 74, 74, pal, 14)
		b.Parent.LayoutOrder = index
		local z = b.ZIndex
		-- Halo for the tool the step needs: a yellow band outside the tile's own black outline, edged in black, so it
		-- stands out against every tile colour and the white sheet. It pulses gently.
		local need = create("Frame", { Name = "Need", AnchorPoint = Vector2.new(0.5, 0.5), Position = b.Position, Size = UDim2.fromOffset(74 + 20, 74 + 20), BackgroundColor3 = GOLD, BorderSizePixel = 0, ZIndex = z - 1, Visible = false }, b.Parent)
		corner(need, 20)
		create("UIStroke", { Color = BLACK, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, need)
		local pulse = create("UIScale", {}, need)
		TweenService:Create(pulse, TweenInfo.new(0.55, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1.06 }):Play()
		-- Icon kept small enough to clear the key number and the name.
		FolkStudUI.glyph(b, "Icon", if info then info.Icon else "?", 37, 24, 22, z + 1)
		-- Name always fits: shrinks rather than overflowing the tile.
		local name = label(b, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 46), Size = UDim2.new(1, -8, 0, 18), Text = tool.Name, ZIndex = z + 2 }, 15, WHITE)
		fit(name, 15)
		-- Keyboard shortcut.
		label(b, { Position = UDim2.fromOffset(4, 2), Size = UDim2.fromOffset(18, 18), Text = tostring(index), ZIndex = z + 2 }, 15, GOLD)
		create("UIStroke", { Name = "Highlight", Color = WHITE, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false }, b.Face)
		local dim = create("Frame", { Name = "Dim", Size = UDim2.fromScale(1, 1), BackgroundColor3 = BLACK, BackgroundTransparency = 0.5, BorderSizePixel = 0, ZIndex = z + 3, Visible = false }, b)
		corner(dim, 14)
		-- Which steps use this tool, e.g. "STEP 1 · 3".
		local steps = {}
		for stageIndex, stage in s.Stages do
			if stage.Tool == tool.Id then
				table.insert(steps, tostring(stageIndex))
			end
		end
		if #steps > 0 then
			local badge = label(b.Parent, {
				Size = UDim2.new(1, 0, 0, 16),
				Position = UDim2.fromOffset(0, -19),
				TextXAlignment = Enum.TextXAlignment.Center,
				Text = "STEP " .. table.concat(steps, " · "),
			}, 14, GOLD)
			fit(badge, 14)
		end
		b.Activated:Connect(function()
			highlightIndex = index
			HaircutController.PickTool(index)
		end)
		table.insert(toolButtons, b)
	end
end

----------------------------------------------------------------------
-- Camera
----------------------------------------------------------------------

local function focusCamera(head: BasePart?)
	local camera = workspace.CurrentCamera
	if not camera or not head then
		return
	end
	savedCameraType = camera.CameraType
	camera.CameraType = Enum.CameraType.Scriptable
	local headCF = head.CFrame
	local look = Vector3.new(headCF.LookVector.X, 0, headCF.LookVector.Z).Unit
	local right = Vector3.new(headCF.RightVector.X, 0, headCF.RightVector.Z).Unit
	local target = head.Position + Vector3.new(0, 0.35, 0) -- middle of head + hair

	-- Three-quarter view from the front-side (the chair back blocks the view from behind). Use whichever
	-- side has more room, and pull in before a wall or mirror.
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { head.Parent :: Instance, Players.LocalPlayer.Character :: Instance }
	local best, bestRoom = target, -1
	for _, side in { 1, -1 } do
		local offset = right * side * 4.2 + look * 2.2 + Vector3.new(0, 0.6, 0)
		local hit = workspace:Raycast(target, offset, params)
		local room = if hit then (hit.Position - target).Magnitude - 0.5 else offset.Magnitude
		if room > bestRoom then
			best, bestRoom = target + offset.Unit * math.max(room, 2), room
		end
	end

	-- Tilt down so the head sits in the middle of the screen space above the haircut panel.
	local viewport = camera.ViewportSize
	local covered = math.clamp((panel.AbsoluteSize.Y + 16) / math.max(viewport.Y, 1), 0, 0.7)
	local headY = (1 - covered) / 2 -- fraction of screen height from the top
	local tilt = math.atan((1 - 2 * headY) * math.tan(math.rad(camera.FieldOfView / 2)))
	TweenService:Create(camera, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.lookAt(best, target) * CFrame.Angles(-tilt, 0, 0),
	}):Play()
end

local function restoreCamera()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	camera.CameraType = savedCameraType or Enum.CameraType.Custom
	local character = Players.LocalPlayer.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		camera.CameraSubject = humanoid
	end
	savedCameraType = nil
end

----------------------------------------------------------------------
-- Session flow
----------------------------------------------------------------------

local function send(action: string, value: any)
	local s = session
	if s then
		Network.Event("HaircutAction"):FireServer(s.Id, action, value)
	end
end

function HaircutController.PickTool(index: number)
	local s = session
	if not s or s.ToolSelected or s.AwaitingSince then
		return
	end
	local tool = s.Tray[index]
	if not tool then
		return
	end
	s.AwaitingSince = os.clock()
	send("Tool", tool.Id)
end

function HaircutController.Cut()
	local s = session
	if not s or not s.ToolSelected or s.AwaitingSince then
		return
	end
	local now = os.clock()
	if now - s.LastHitAt < s.MinHitInterval then
		return
	end
	local distance = math.abs(markerPosition(s) - s.ZoneCenter)
	local accuracy = BusinessMath.HitAccuracy(distance, s.ZoneWidth)
	if accuracy >= 1 then
		flash("PERFECT!", GOLD)
	elseif accuracy >= 0.7 then
		flash("Great", LIME)
	elseif accuracy >= 0.35 then
		flash("Good", WHITE)
	else
		flash("Sloppy...", RED)
	end
	s.LastHitAt = now
	s.AwaitingSince = now
	send("Hit", accuracy)
end

function HaircutController.Skip()
	local s = session
	local stage = s and s.Stages[s.StageIndex]
	if s and stage and stage.Optional then
		send("Skip", nil)
	end
end

function HaircutController.Cancel()
	if session then
		send("Cancel", nil)
	end
end

local function close()
	session = nil
	panel.Visible = false
	context.Enabled = false
	if renderConnection then
		renderConnection:Disconnect()
		renderConnection = nil
	end
	restoreCamera()
end

local function showResult(result: any)
	resultToken += 1
	local token = resultToken
	local stars = if type(result.Stars) == "number" then result.Stars else 0
	local starText = string.rep("★", math.floor(stars)) .. (if stars % 1 >= 0.5 then "½" else "") .. string.rep("☆", 5 - math.ceil(stars))
	resultTitle.Text = starText
	local lines = {
		string.format("Paid %s%s", Format.Money(result.Paid or 0), if (result.Tip or 0) > 0 then "  +  " .. Format.Money(result.Tip) .. " tip" else ""),
		string.format("Accuracy %d%%  ·  Satisfaction %d", result.Accuracy or 0, result.Satisfaction or 0),
	}
	if type(result.Review) == "string" then
		table.insert(lines, '"' .. string.sub(result.Review, 1, 120) .. '"')
	end
	resultBody.Text = table.concat(lines, "\n")
	resultPanel.Visible = true
	task.delay(4.5, function()
		if resultToken == token then
			resultPanel.Visible = false
		end
	end)
end

local function onStarted(sessionId: any, payload: any)
	if type(sessionId) ~= "string" or type(payload) ~= "table" or type(payload.Stages) ~= "table" or type(payload.Tray) ~= "table" then
		return
	end
	local totalHits = 0
	for _, stage in payload.Stages do
		if not stage.Optional then
			totalHits += #stage.Sections
		end
	end
	local s: Session = {
		Id = sessionId,
		ServiceName = tostring(payload.ServiceName),
		CustomerName = tostring(payload.CustomerName),
		Price = tonumber(payload.Price) or 0,
		Stages = payload.Stages,
		Tray = payload.Tray,
		SweepPeriod = math.max(tonumber(payload.SweepPeriod) or 1.4, 0.3),
		ZoneWidth = math.clamp(tonumber(payload.ZoneWidth) or 0.2, 0.05, 0.6),
		BaseSweepPeriod = math.max(tonumber(payload.SweepPeriod) or 1.4, 0.3),
		BaseZoneWidth = math.clamp(tonumber(payload.ZoneWidth) or 0.2, 0.05, 0.6),
		MinHitInterval = tonumber(payload.MinHitInterval) or 0.3,
		Head = if typeof(payload.Head) == "Instance" and payload.Head:IsA("BasePart") then payload.Head else nil,
		StageIndex = 1,
		SectionIndex = 1,
		ToolSelected = false,
		AwaitingSince = nil,
		LastHitAt = 0,
		ZoneCenter = 0.5,
		SweepStart = os.clock(),
		TotalHits = math.max(totalHits, 1),
		DoneHits = 0,
	}
	session = s
	highlightIndex = requiredTool(s) or 1
	buildTray(s)
	newZone(s)
	panel.Visible = true
	context.Enabled = true
	focusCamera(s.Head)
	render()

	if renderConnection then
		renderConnection:Disconnect()
	end
	renderConnection = RunService.RenderStepped:Connect(function()
		local current = session
		if not current then
			return
		end
		marker.Position = UDim2.fromScale(markerPosition(current), 0.5)
		-- Never wait forever for a lost server reply.
		if current.AwaitingSince and os.clock() - current.AwaitingSince > 1.5 then
			current.AwaitingSince = nil
		end
	end)
end

local function onUpdate(sessionId: any, update: any)
	local s = session
	if not s or sessionId ~= s.Id or type(update) ~= "table" then
		return
	end
	s.AwaitingSince = nil
	if update.Kind == "WrongTool" then
		local hint = if type(update.Expected) == "string" then "Not that one. Use the " .. toolName(s, update.Expected) .. "." else "Not the right tool for this step."
		flash("Wrong tool", RED)
		instructionLabel.Text = hint
		return
	end
	-- The progress bar counts required stages only (optional ones can be skipped).
	local hitStage = s.Stages[s.StageIndex]
	if update.Kind == "Hit" and hitStage and not hitStage.Optional then
		s.DoneHits += 1
	end
	local previousStage = s.StageIndex
	s.StageIndex = tonumber(update.StageIndex) or s.StageIndex
	s.SectionIndex = tonumber(update.SectionIndex) or s.SectionIndex
	s.ToolSelected = update.ToolSelected == true
	if update.Kind == "Hit" or s.StageIndex ~= previousStage then
		newZone(s)
	end
	if s.StageIndex ~= previousStage then
		-- The gamepad selection starts on the tool the new step needs.
		highlightIndex = requiredTool(s) or highlightIndex
	end
	render()
end

local function onEnded(sessionId: any, result: any)
	local s = session
	if not s or sessionId ~= s.Id then
		return
	end
	close()
	if type(result) == "table" and result.Completed then
		showResult(result)
	end
end

----------------------------------------------------------------------
-- Lifecycle
----------------------------------------------------------------------

local function moveHighlight(delta: number)
	local s = session
	if not s or s.ToolSelected then
		return
	end
	highlightIndex = ((highlightIndex - 1 + delta) % #s.Tray) + 1
	refreshTray(s)
end

function HaircutController.Init() end

function HaircutController.Start()
	build()
	updateScale()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	-- High priority + Sink: while cutting, Space / gamepad buttons don't also jump or move the camera.
	context = InputActions.Context("HaircutContext", 2000, true, false)
	InputActions.Bool(context, "Cut", { Enum.KeyCode.Space, Enum.KeyCode.ButtonA }).Pressed:Connect(HaircutController.Cut)
	InputActions.Bool(context, "Skip", { Enum.KeyCode.F, Enum.KeyCode.ButtonY }).Pressed:Connect(HaircutController.Skip)
	InputActions.Bool(context, "Cancel", { Enum.KeyCode.Q, Enum.KeyCode.ButtonB }).Pressed:Connect(HaircutController.Cancel)
	InputActions.Bool(context, "ToolPrev", { Enum.KeyCode.DPadLeft, Enum.KeyCode.ButtonL1 }).Pressed:Connect(function()
		moveHighlight(-1)
	end)
	InputActions.Bool(context, "ToolNext", { Enum.KeyCode.DPadRight, Enum.KeyCode.ButtonR1 }).Pressed:Connect(function()
		moveHighlight(1)
	end)
	InputActions.Bool(context, "ToolPick", { Enum.KeyCode.ButtonX }).Pressed:Connect(function()
		HaircutController.PickTool(highlightIndex)
	end)
	for index, keyCode in TOOL_KEYS do
		InputActions.Bool(context, "Tool" .. index, { keyCode }).Pressed:Connect(function()
			highlightIndex = index
			HaircutController.PickTool(index)
		end)
	end

	cutButton.Activated:Connect(HaircutController.Cut)
	skipButton.Activated:Connect(HaircutController.Skip)
	cancelButton.Activated:Connect(HaircutController.Cancel)

	Network.Event("HaircutStarted").OnClientEvent:Connect(onStarted)
	Network.Event("HaircutUpdate").OnClientEvent:Connect(onUpdate)
	Network.Event("HaircutEnded").OnClientEvent:Connect(onEnded)

	Players.LocalPlayer.CharacterAdded:Connect(function()
		if session then
			close()
		end
	end)
end

function HaircutController.IsActive(): boolean
	return session ~= nil
end

return HaircutController
