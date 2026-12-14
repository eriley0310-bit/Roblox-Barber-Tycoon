--!strict
-- Tutorial card + world highlight. All progress is server-side (TutorialService); this only shows
-- the step the server sends, and highlights its target (shop podium, customer or barber chair).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local Network = require(Shared.Network.Network)
local Theme = require(Shared.Constants.Theme)

local TutorialController = {}

local colors = Theme.Colors

local gui: ScreenGui
local card: Frame
local stepLabel: TextLabel
local titleLabel: TextLabel
local bodyLabel: TextLabel
local highlight: Highlight
local lastStepId: string? = nil

local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function build()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui = create("ScreenGui", {
		Name = "TutorialUI",
		ResetOnSpawn = false,
		DisplayOrder = 10,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
	}, playerGui)

	card = create("Frame", {
		Name = "Card",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(320, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = colors.Background,
		BackgroundTransparency = 0.08,
		Visible = false,
	}, gui)
	create("UICorner", { CornerRadius = UDim.new(0, 12) }, card)
	create("UIStroke", { Color = colors.Gold, Thickness = 1.5, Transparency = 0.3 }, card)
	create("UIPadding", {
		PaddingTop = UDim.new(0, 10),
		PaddingBottom = UDim.new(0, 12),
		PaddingLeft = UDim.new(0, 12),
		PaddingRight = UDim.new(0, 12),
	}, card)
	create("UIListLayout", { Padding = UDim.new(0, 4), SortOrder = Enum.SortOrder.LayoutOrder }, card)
	create("UISizeConstraint", { MaxSize = Vector2.new(320, math.huge) }, card)
	local scale: UIScale = create("UIScale", {}, card)

	local function label(order: number, size: number, bold: boolean, color: Color3): TextLabel
		return create("TextLabel", {
			LayoutOrder = order,
			Size = UDim2.new(1, 0, 0, 0),
			AutomaticSize = Enum.AutomaticSize.Y,
			BackgroundTransparency = 1,
			Font = if bold then Theme.Fonts.Bold else Theme.Fonts.Regular,
			TextSize = size,
			TextColor3 = color,
			TextWrapped = true,
			TextXAlignment = Enum.TextXAlignment.Left,
		}, card)
	end
	stepLabel = label(1, 13, true, colors.TextMuted)
	titleLabel = label(2, 19, true, colors.Gold)
	bodyLabel = label(3, 15, false, colors.Text)

	highlight = create("Highlight", {
		Name = "TutorialHighlight",
		FillColor = colors.Gold,
		FillTransparency = 0.75,
		OutlineColor = colors.Gold,
		OutlineTransparency = 0,
		DepthMode = Enum.HighlightDepthMode.AlwaysOnTop,
		Enabled = false,
	}, gui)

	local function updateScale()
		local camera = workspace.CurrentCamera
		if camera then
			scale.Scale = math.clamp(camera.ViewportSize.X / 900, 0.7, 1)
		end
	end
	updateScale()
	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end
end

local function show(state: any)
	if type(state) ~= "table" then
		card.Visible = false
		highlight.Enabled = false
		highlight.Adornee = nil
		lastStepId = nil
		return
	end
	stepLabel.Text = string.format("TUTORIAL  %d / %d", tonumber(state.Index) or 0, tonumber(state.Total) or 0)
	titleLabel.Text = tostring(state.Title or "")
	bodyLabel.Text = tostring(state.Text or "")
	local target = state.Target
	if typeof(target) == "Instance" then
		highlight.Adornee = target
		highlight.Enabled = true
	else
		highlight.Adornee = nil
		highlight.Enabled = false
	end
	if not card.Visible or lastStepId ~= state.Id then
		card.Visible = true
		card.Position = UDim2.new(1, 40, 0, 12)
		TweenService:Create(card, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
			Position = UDim2.new(1, -12, 0, 12),
		}):Play()
	end
	lastStepId = state.Id
end

function TutorialController.Start()
	build()
	Network.Event("TutorialUpdated").OnClientEvent:Connect(show)
	-- Catch up if the server pushed before this UI existed.
	task.spawn(function()
		for _ = 1, 10 do
			local ok, response = pcall(function()
				return Network.Function("GetTutorial"):InvokeServer()
			end)
			if ok and type(response) == "table" then
				if response.ok then
					if lastStepId == nil then
						show(response.state)
					end
					return
				end
			end
			task.wait(1)
		end
	end)
end

return TutorialController
