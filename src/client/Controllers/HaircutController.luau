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
local Network = require(Shared.Network.Network)
local Theme = require(Shared.Constants.Theme)
local InputActions = require(script.Parent.Parent.Input.InputActions)

local HaircutController = {}

local colors = Theme.Colors

local SECTION_NAMES: { [string]: string } = {
	Top = "Top",
	LeftSide = "Left side",
	RightSide = "Right side",
	Back = "Back",
	Beard = "Beard",
}

local TOOL_KEYS = { Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven }

type StageView = { Hint: string, Tool: string?, ToolName: string?, Sections: { string }, Optional: boolean }
type ToolView = { Id: string, Name: string, Short: string }

type Session = {
	Id: string,
	ServiceName: string,
	CustomerName: string,
	Price: number,
	Stages: { StageView },
	Tray: { ToolView },
	SweepPeriod: number,
	ZoneWidth: number,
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
local trayFrame: Frame
local toolButtons: { TextButton } = {}
local bar: Frame
local zone: Frame
local marker: Frame
local progressFill: Frame
local cutButton: TextButton
local skipButton: TextButton
local cancelButton: TextButton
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

local function label(parent: Instance, props: { [string]: any }, size: number, bold: boolean, color: Color3): TextLabel
	local l = create("TextLabel", props, parent)
	l.BackgroundTransparency = 1
	l.Font = if bold then Theme.Fonts.Bold else Theme.Fonts.Regular
	l.TextSize = size
	l.TextColor3 = color
	return l
end

local function corner(parent: Instance, radius: number)
	create("UICorner", { CornerRadius = UDim.new(0, radius) }, parent)
end

local function button(parent: Instance, props: { [string]: any }, text: string, color: Color3): TextButton
	local b = create("TextButton", props, parent)
	b.Text = text
	b.Font = Theme.Fonts.Bold
	b.TextSize = 18
	b.TextColor3 = colors.Text
	b.BackgroundColor3 = color
	b.AutoButtonColor = true
	b.Selectable = true
	corner(b, 10)
	return b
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

	panel = create("Frame", {
		Name = "Panel",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -16),
		Size = UDim2.fromOffset(600, 314),
		BackgroundColor3 = colors.Background,
		BackgroundTransparency = 0.04,
		Visible = false,
	}, gui)
	corner(panel, 14)
	create("UIStroke", { Color = colors.Gold, Transparency = 0.4, Thickness = 1.5 }, panel)
	scale = create("UIScale", {}, panel)

	titleLabel = label(panel, { Size = UDim2.new(1, -24, 0, 26), Position = UDim2.fromOffset(12, 10), TextXAlignment = Enum.TextXAlignment.Left }, 20, true, colors.Gold)
	stageLabel = label(panel, { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 38), TextXAlignment = Enum.TextXAlignment.Left, RichText = true }, 16, true, colors.Text)
	sectionsLabel = label(panel, { Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 58), TextXAlignment = Enum.TextXAlignment.Left, RichText = true }, 14, false, colors.TextMuted)

	-- Overall progress
	local progress = create("Frame", { Size = UDim2.new(1, -24, 0, 6), Position = UDim2.fromOffset(12, 80), BackgroundColor3 = colors.PanelLight, BorderSizePixel = 0 }, panel)
	corner(progress, 3)
	progressFill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = colors.Gold, BorderSizePixel = 0 }, progress)
	corner(progressFill, 3)

	-- Tool tray
	trayFrame = create("Frame", { Size = UDim2.new(1, -24, 0, 64), Position = UDim2.fromOffset(12, 108), BackgroundTransparency = 1 }, panel)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, trayFrame)

	instructionLabel = label(panel, { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 178), TextXAlignment = Enum.TextXAlignment.Center }, 15, true, colors.Text)

	-- Timing bar
	bar = create("Frame", { Name = "TimingBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 204), Size = UDim2.fromOffset(520, 26), BackgroundColor3 = colors.PanelLight, BorderSizePixel = 0 }, panel)
	corner(bar, 8)
	zone = create("Frame", { Name = "Zone", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.2, 1), Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = colors.Gold, BackgroundTransparency = 0.25, BorderSizePixel = 0 }, bar)
	corner(zone, 6)
	marker = create("Frame", { Name = "Marker", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 6, 1, 10), Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = colors.Text, BorderSizePixel = 0, ZIndex = 3 }, bar)
	corner(marker, 3)

	feedbackLabel = label(panel, { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(240, 26), Position = UDim2.new(0.5, 0, 0, 174), TextTransparency = 1, ZIndex = 4 }, 22, true, colors.Success)

	-- Action row
	cutButton = button(panel, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 242), Size = UDim2.fromOffset(220, Theme.MinTouchTarget + 6) }, "CUT  [Space / A]", colors.Success)
	skipButton = button(panel, { Position = UDim2.new(1, -172, 0, 246), Size = UDim2.fromOffset(160, Theme.MinTouchTarget) }, "Skip finish  [F]", colors.Info)
	cancelButton = button(panel, { Position = UDim2.fromOffset(12, 246), Size = UDim2.fromOffset(130, Theme.MinTouchTarget) }, "Stop  [Q]", colors.Danger)
	skipButton.TextSize = 15
	cancelButton.TextSize = 15

	-- Result card
	resultPanel = create("Frame", {
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(380, 150),
		BackgroundColor3 = colors.Background,
		BackgroundTransparency = 0.04,
		Visible = false,
	}, gui)
	corner(resultPanel, 14)
	create("UIStroke", { Color = colors.Gold, Transparency = 0.3, Thickness = 1.5 }, resultPanel)
	create("UIScale", {}, resultPanel)
	resultTitle = label(resultPanel, { Size = UDim2.new(1, -24, 0, 34), Position = UDim2.fromOffset(12, 12) }, 26, true, colors.Gold)
	resultBody = label(resultPanel, { Size = UDim2.new(1, -24, 1, -56), Position = UDim2.fromOffset(12, 48), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top }, 16, false, colors.Text)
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
	feedbackLabel.Position = UDim2.new(0.5, 0, 0, 164)
	TweenService:Create(feedbackLabel, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		TextTransparency = 1,
		Position = UDim2.new(0.5, 0, 0, 150),
	}):Play()
end

local function newZone(s: Session)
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
	for index, b in toolButtons do
		local highlighted = index == highlightIndex
		b.BackgroundColor3 = if highlighted then colors.Gold else colors.PanelLight
		b.TextColor3 = if highlighted then colors.Background else colors.Text
		local stroke = b:FindFirstChild("Required")
		if stroke and stroke:IsA("UIStroke") then
			stroke.Enabled = index == requiredIndex and not s.ToolSelected
		end
	end
	local picking = not s.ToolSelected
	trayFrame.Visible = true
	for _, b in toolButtons do
		b.Active = picking
		b.AutoButtonColor = picking
	end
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
			'Step %d of %d: <font color="#D4AF5A">Use the %s</font>  ·  %s%s',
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
				table.insert(parts, '<font color="#56B06E">' .. name .. " ✓</font>")
			elseif index == s.SectionIndex then
				table.insert(parts, '<font color="#D4AF5A"><b>' .. name .. "</b></font>")
			else
				table.insert(parts, name)
			end
		end
		sectionsLabel.Text = table.concat(parts, "  ·  ")
		skipButton.Visible = stage.Optional
	end
	local needIndex, needName = requiredTool(s)
	instructionLabel.Text = if s.ToolSelected
		then "Cut when the marker is inside the gold zone!"
		elseif needIndex then string.format("Pick the %s  [%d]", needName or "?", needIndex)
		else "Pick the right tool for this step"
	bar.Visible = s.ToolSelected
	cutButton.Visible = s.ToolSelected
	progressFill.Size = UDim2.fromScale(if s.TotalHits > 0 then s.DoneHits / s.TotalHits else 0, 1)
	refreshTray(s)
end

local function buildTray(s: Session)
	for _, b in toolButtons do
		b:Destroy()
	end
	table.clear(toolButtons)
	for index, tool in s.Tray do
		local b = button(trayFrame, { Size = UDim2.fromOffset(70, 62), LayoutOrder = index }, "", colors.PanelLight)
		b.RichText = true
		b.TextSize = 13
		b.Text = string.format('<font size="20"><b>%s</b></font>\n%s  [%d]', tool.Short, tool.Name, index)
		-- Gold outline on the tool the current step needs (toggled in refreshTray).
		create("UIStroke", { Name = "Required", Color = colors.Gold, Thickness = 3, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Enabled = false }, b)
		-- Which steps use this tool, e.g. "STEP 1 · 3".
		local steps = {}
		for stageIndex, stage in s.Stages do
			if stage.Tool == tool.Id then
				table.insert(steps, tostring(stageIndex))
			end
		end
		if #steps > 0 then
			label(b, {
				Size = UDim2.new(1, 0, 0, 14),
				Position = UDim2.fromOffset(0, -16),
				TextXAlignment = Enum.TextXAlignment.Center,
			}, 11, true, colors.Gold).Text = "STEP " .. table.concat(steps, " · ")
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
	local eye = head.Position - look * 3.6 + right * 2.6 + Vector3.new(0, 2.2, 0)
	TweenService:Create(camera, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		CFrame = CFrame.lookAt(eye, head.Position + Vector3.new(0, 0.3, 0)),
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
		flash("PERFECT!", colors.Gold)
	elseif accuracy >= 0.7 then
		flash("Great", colors.Success)
	elseif accuracy >= 0.35 then
		flash("Good", colors.Text)
	else
		flash("Sloppy...", colors.Danger)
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
	highlightIndex = 1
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
		flash("Wrong tool", colors.Danger)
		instructionLabel.Text = hint
		return
	end
	if update.Kind == "Hit" then
		s.DoneHits += 1
	end
	local previousStage = s.StageIndex
	s.StageIndex = tonumber(update.StageIndex) or s.StageIndex
	s.SectionIndex = tonumber(update.SectionIndex) or s.SectionIndex
	s.ToolSelected = update.ToolSelected == true
	if update.Kind == "Hit" or s.StageIndex ~= previousStage then
		newZone(s)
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
