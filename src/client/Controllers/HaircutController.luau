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
type ToolView = { Id: string, Name: string }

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

-- Shrinks text to fit its box (never above `max`) instead of overflowing.
local function fit(l: TextLabel | TextButton, max: number)
	l.TextScaled = true
	create("UITextSizeConstraint", { MaxTextSize = max, MinTextSize = 8 }, l)
end

local function gradient(parent: Instance, top: Color3, bottom: Color3)
	create("UIGradient", { Color = ColorSequence.new(top, bottom), Rotation = 90 }, parent)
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
		Size = UDim2.fromOffset(600, 336),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.04,
		Visible = false,
	}, gui)
	corner(panel, 14)
	gradient(panel, colors.Panel, colors.Background)
	create("UIStroke", { Color = colors.Gold, Transparency = 0.2, Thickness = 2 }, panel)
	scale = create("UIScale", {}, panel)

	-- Header band
	local header = create("Frame", { Size = UDim2.new(1, 0, 0, 44), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, panel)
	corner(header, 14)
	gradient(header, Color3.fromRGB(70, 56, 30), Color3.fromRGB(44, 38, 28))
	titleLabel = label(header, { Size = UDim2.new(1, -24, 0, 28), Position = UDim2.fromOffset(12, 8), TextXAlignment = Enum.TextXAlignment.Left }, 20, true, colors.Gold)
	fit(titleLabel, 20)

	stageLabel = label(panel, { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 50), TextXAlignment = Enum.TextXAlignment.Left, RichText = true }, 16, true, colors.Text)
	fit(stageLabel, 16)
	sectionsLabel = label(panel, { Size = UDim2.new(1, -24, 0, 18), Position = UDim2.fromOffset(12, 72), TextXAlignment = Enum.TextXAlignment.Left, RichText = true }, 14, false, colors.TextMuted)
	fit(sectionsLabel, 14)

	-- Overall progress
	local progress = create("Frame", { Size = UDim2.new(1, -24, 0, 8), Position = UDim2.fromOffset(12, 94), BackgroundColor3 = colors.PanelLight, BorderSizePixel = 0 }, panel)
	corner(progress, 4)
	progressFill = create("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0 }, progress)
	corner(progressFill, 4)
	create("UIGradient", { Color = ColorSequence.new(colors.Success, colors.Gold) }, progressFill)

	-- Tool tray (STEP badges sit above the buttons)
	trayFrame = create("Frame", { Size = UDim2.new(1, -24, 0, 78), Position = UDim2.fromOffset(12, 122), BackgroundTransparency = 1 }, panel)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 8),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, trayFrame)

	instructionLabel = label(panel, { Size = UDim2.new(1, -24, 0, 20), Position = UDim2.fromOffset(12, 208), TextXAlignment = Enum.TextXAlignment.Center }, 15, true, colors.Text)
	fit(instructionLabel, 15)

	-- Timing bar: the green zone scores, the gold strip in its middle is Perfect.
	bar = create("Frame", { Name = "TimingBar", AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 234), Size = UDim2.fromOffset(520, 28), BackgroundColor3 = colors.PanelLight, BorderSizePixel = 0 }, panel)
	corner(bar, 8)
	create("UIStroke", { Color = colors.Background, Thickness = 2 }, bar)
	zone = create("Frame", { Name = "Zone", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(0.2, 1), Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = colors.Success, BackgroundTransparency = 0.15, BorderSizePixel = 0 }, bar)
	corner(zone, 6)
	local perfect = create("Frame", { Name = "Perfect", AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromScale(HaircutConfig.Timing.PerfectFraction, 1), Position = UDim2.fromScale(0.5, 0), BackgroundColor3 = colors.Gold, BorderSizePixel = 0 }, zone)
	corner(perfect, 4)
	marker = create("Frame", { Name = "Marker", AnchorPoint = Vector2.new(0.5, 0.5), Size = UDim2.new(0, 6, 1, 12), Position = UDim2.fromScale(0, 0.5), BackgroundColor3 = colors.Text, BorderSizePixel = 0, ZIndex = 3 }, bar)
	corner(marker, 3)
	create("UIStroke", { Color = colors.Background, Thickness = 1.5 }, marker)

	feedbackLabel = label(panel, { AnchorPoint = Vector2.new(0.5, 0), Size = UDim2.fromOffset(240, 26), Position = UDim2.new(0.5, 0, 0, 204), TextTransparency = 1, ZIndex = 4 }, 22, true, colors.Success)

	-- Action row
	cutButton = button(panel, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 272), Size = UDim2.fromOffset(220, Theme.MinTouchTarget + 6) }, "✂️  CUT  [Space / A]", colors.Success)
	skipButton = button(panel, { Position = UDim2.new(1, -172, 0, 276), Size = UDim2.fromOffset(160, Theme.MinTouchTarget) }, "⏭  Skip finish  [F]", colors.Info)
	cancelButton = button(panel, { Position = UDim2.fromOffset(12, 276), Size = UDim2.fromOffset(130, Theme.MinTouchTarget) }, "✋  Stop  [Q]", colors.Danger)
	for _, b in { cutButton, skipButton, cancelButton } do
		create("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), PaddingTop = UDim.new(0, 6), PaddingBottom = UDim.new(0, 6) }, b)
		gradient(b, Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 190)) -- light-to-dark shade over the button colour
		create("UIStroke", { Color = colors.Background, Thickness = 1.5, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, b)
	end
	fit(cutButton, 18)
	fit(skipButton, 15)
	fit(cancelButton, 15)

	-- Result card
	resultPanel = create("Frame", {
		Name = "Result",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(380, 150),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = 0.04,
		Visible = false,
	}, gui)
	corner(resultPanel, 14)
	gradient(resultPanel, colors.Panel, colors.Background)
	create("UIStroke", { Color = colors.Gold, Transparency = 0.2, Thickness = 2 }, resultPanel)
	create("UIScale", {}, resultPanel)
	resultTitle = label(resultPanel, { Size = UDim2.new(1, -24, 0, 34), Position = UDim2.fromOffset(12, 12) }, 26, true, colors.Gold)
	resultBody = label(resultPanel, { Size = UDim2.new(1, -24, 1, -56), Position = UDim2.fromOffset(12, 48), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top }, 16, false, colors.Text)
	fit(resultBody, 16)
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
	feedbackLabel.Position = UDim2.new(0.5, 0, 0, 194)
	TweenService:Create(feedbackLabel, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		TextTransparency = 1,
		Position = UDim2.new(0.5, 0, 0, 180),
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
	local picking = not s.ToolSelected
	for index, b in toolButtons do
		local accent = HaircutConfig.ToolsById[s.Tray[index].Id]
		local highlighted = index == highlightIndex
		b.BackgroundColor3 = if highlighted and accent then accent.Color:Lerp(colors.Background, 0.25) else colors.PanelLight
		local stroke = b:FindFirstChild("Required")
		if stroke and stroke:IsA("UIStroke") then
			stroke.Enabled = index == requiredIndex and picking
		end
		b.Active = picking
		b.AutoButtonColor = picking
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
		then "Cut while the marker is in the green zone. Gold = Perfect!"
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
		local info = HaircutConfig.ToolsById[tool.Id]
		local accent = if info then info.Color else colors.Gold
		local b = button(trayFrame, { Size = UDim2.fromOffset(74, 78), LayoutOrder = index }, "", colors.PanelLight)
		-- Accent strip along the bottom in the tool's colour.
		local strip = create("Frame", { AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(1, 0, 0, 5), BackgroundColor3 = accent, BorderSizePixel = 0 }, b)
		corner(strip, 3)
		-- Icon on a soft circle of the tool's colour.
		local disc = create("Frame", { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 6), Size = UDim2.fromOffset(38, 38), BackgroundColor3 = accent, BackgroundTransparency = 0.55, BorderSizePixel = 0 }, b)
		corner(disc, 19)
		local icon = label(disc, { Size = UDim2.fromScale(1, 1), Text = if info then info.Icon else "?" }, 22, false, colors.Text)
		fit(icon, 24)
		-- Name always fits: shrinks rather than overflowing the button.
		local name = label(b, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, 48), Size = UDim2.new(1, -8, 0, 16), Text = tool.Name }, 13, true, colors.Text)
		fit(name, 13)
		-- Keyboard shortcut badge.
		local key = label(b, { Position = UDim2.fromOffset(4, 3), Size = UDim2.fromOffset(16, 16), Text = tostring(index), BackgroundTransparency = 0.2, BackgroundColor3 = colors.Background }, 11, true, colors.Gold)
		corner(key, 4)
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
			local badge = label(b, {
				Size = UDim2.new(1, 0, 0, 14),
				Position = UDim2.fromOffset(0, -16),
				TextXAlignment = Enum.TextXAlignment.Center,
				Text = "STEP " .. table.concat(steps, " · "),
			}, 11, true, colors.Gold)
			fit(badge, 11)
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
