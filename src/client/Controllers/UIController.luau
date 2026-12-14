--!strict
-- Main HUD: cash, reputation, rank, shop status and the open/close control.
-- Responsive (UIScale), touch-sized buttons, keyboard (O) and controller (Y) shortcut.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local Format = require(Shared.Utilities.Format)
local Network = require(Shared.Network.Network)
local Theme = require(Shared.Constants.Theme)

local InputActions = require(script.Parent.Parent.Input.InputActions)
local ShopController = require(script.Parent.ShopController)
local StateController = require(script.Parent.StateController)

local UIController = {}

local colors = Theme.Colors

local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function styleLabel(label: any, size: number, bold: boolean, color: Color3)
	label.BackgroundTransparency = 1
	label.Font = if bold then Theme.Fonts.Bold else Theme.Fonts.Regular
	label.TextSize = size
	label.TextColor3 = color
end

-- UI elements populated in Start()
local scales: { UIScale } = {}
local cashLabel: TextLabel
local reputationLabel: TextLabel
local rankLabel: TextLabel
local statusLabel: TextLabel
local customersLabel: TextLabel
local todayLabel: TextLabel
local toggleButton: TextButton
local toastFrame: Frame
local toastLabel: TextLabel
local cashTween: NumberValue
local toastToken = 0
local hasState = false

local function addPanelStyle(frame: any)
	create("UICorner", { CornerRadius = Theme.CornerRadius }, frame)
	create("UIStroke", { Color = colors.Gold, Transparency = 0.6, Thickness = 1 }, frame)
end

local function makeChip(parent: Instance, caption: string, valueColor: Color3, order: number): TextLabel
	local chip = create("Frame", {
		Name = caption .. "Chip",
		BackgroundTransparency = 1,
		Size = UDim2.new(0, 170, 1, 0),
		LayoutOrder = order,
	}, parent)

	local captionLabel = create("TextLabel", {
		Name = "Caption",
		Size = UDim2.new(1, 0, 0, 16),
		Position = UDim2.new(0, 0, 0, 8),
		Text = string.upper(caption),
		TextXAlignment = Enum.TextXAlignment.Center,
	}, chip)
	styleLabel(captionLabel, 12, false, colors.TextMuted)

	local valueLabel = create("TextLabel", {
		Name = "Value",
		Size = UDim2.new(1, 0, 0, 28),
		Position = UDim2.new(0, 0, 0, 24),
		Text = "...",
		TextXAlignment = Enum.TextXAlignment.Center,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, chip)
	styleLabel(valueLabel, 22, true, valueColor)
	return valueLabel
end

local function updateScale()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local viewport = camera.ViewportSize
	-- 1.0 on desktop; shrink on phones. Never below 0.6.
	local scale = math.clamp(math.min(viewport.X / 900, viewport.Y / 560), 0.6, 1)
	for _, uiScale in scales do
		uiScale.Scale = scale
	end
end

local function render(state: any)
	if not hasState then
		hasState = true
		cashTween.Value = state.Cash
	else
		TweenService:Create(cashTween, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = state.Cash }):Play()
	end
	cashLabel.Text = Format.Money(cashTween.Value)

	reputationLabel.Text = "★ " .. Format.Stars(state.Reputation)
	rankLabel.Text = state.RankName

	local open: boolean = state.ShopOpen
	statusLabel.Text = if open then "● SHOP OPEN" else "● SHOP CLOSED"
	statusLabel.TextColor3 = if open then colors.Success else colors.Danger
	customersLabel.Text = string.format("Customers in shop: %d", state.CustomersInShop or 0)
	todayLabel.Text = string.format("Today: +%s  /  -%s", Format.Money(state.DailyRevenue or 0), Format.Money(state.DailyExpenses or 0))

	toggleButton.Text = if open then "Close Shop  [O]" else "Open Shop  [O]"
	toggleButton.BackgroundColor3 = if open then colors.Danger else colors.Success
end

function UIController.Toast(message: string, kind: string?)
	toastToken += 1
	local token = toastToken
	toastLabel.Text = message
	toastLabel.TextColor3 = if kind == "error" then colors.Danger elseif kind == "success" then colors.Success else colors.Text

	toastFrame.Visible = true
	toastFrame.Position = UDim2.new(0.5, 0, 0, 62)
	toastFrame.BackgroundTransparency = 1
	toastLabel.TextTransparency = 1
	local info = TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(toastFrame, info, { BackgroundTransparency = 0.05, Position = UDim2.new(0.5, 0, 0, 84) }):Play()
	TweenService:Create(toastLabel, info, { TextTransparency = 0 }):Play()

	task.delay(3.5, function()
		if token ~= toastToken then
			return
		end
		local out = TweenInfo.new(0.3)
		TweenService:Create(toastFrame, out, { BackgroundTransparency = 1 }):Play()
		TweenService:Create(toastLabel, out, { TextTransparency = 1 }):Play()
		task.wait(0.3)
		if token == toastToken then
			toastFrame.Visible = false
		end
	end)
end

local function build()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = create("ScreenGui", {
		Name = "MainHUD",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 10,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
	}, playerGui)

	cashTween = create("NumberValue", { Name = "CashTween", Value = 0 }, gui)

	-- Top bar -------------------------------------------------------
	local topBar = create("Frame", {
		Name = "TopBar",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.new(0, 540, 0, 56),
		BackgroundColor3 = colors.Background,
		BackgroundTransparency = 0.05,
	}, gui)
	addPanelStyle(topBar)
	create("UIListLayout", {
		FillDirection = Enum.FillDirection.Horizontal,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		VerticalAlignment = Enum.VerticalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, topBar)
	table.insert(scales, create("UIScale", {}, topBar))

	cashLabel = makeChip(topBar, "Cash", colors.Gold, 1)
	reputationLabel = makeChip(topBar, "Reputation", colors.Text, 2)
	rankLabel = makeChip(topBar, "Rank", colors.Text, 3)
	rankLabel.TextSize = 16

	cashTween.Changed:Connect(function(value: number)
		cashLabel.Text = Format.Money(value)
	end)

	-- Shop status panel --------------------------------------------
	local panel = create("Frame", {
		Name = "ShopPanel",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -16),
		Size = UDim2.new(0, 270, 0, 150),
		BackgroundColor3 = colors.Background,
		BackgroundTransparency = 0.05,
	}, gui)
	addPanelStyle(panel)
	create("UIPadding", {
		PaddingTop = UDim.new(0, Theme.Padding),
		PaddingBottom = UDim.new(0, Theme.Padding),
		PaddingLeft = UDim.new(0, Theme.Padding),
		PaddingRight = UDim.new(0, Theme.Padding),
	}, panel)
	create("UIListLayout", {
		SortOrder = Enum.SortOrder.LayoutOrder,
		Padding = UDim.new(0, 6),
	}, panel)
	local panelScale = create("UIScale", {}, panel)
	panelScale.Name = "PanelScale"
	table.insert(scales, panelScale)
	-- Anchor the scaled panel to its bottom-left corner.
	panel.AnchorPoint = Vector2.new(0, 1)

	statusLabel = create("TextLabel", { Size = UDim2.new(1, 0, 0, 22), Text = "● SHOP CLOSED", TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 1 }, panel)
	styleLabel(statusLabel, 18, true, colors.Danger)

	customersLabel = create("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Text = "Customers in shop: 0", TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 2 }, panel)
	styleLabel(customersLabel, 14, false, colors.Text)

	todayLabel = create("TextLabel", { Size = UDim2.new(1, 0, 0, 18), Text = "Today: +$0  /  -$0", TextXAlignment = Enum.TextXAlignment.Left, LayoutOrder = 3 }, panel)
	styleLabel(todayLabel, 14, false, colors.TextMuted)

	toggleButton = create("TextButton", {
		Name = "ToggleShopButton",
		Size = UDim2.new(1, 0, 0, Theme.MinTouchTarget + 4),
		Text = "Open Shop  [O]",
		AutoButtonColor = true,
		Selectable = true,
		BackgroundColor3 = colors.Success,
		LayoutOrder = 4,
	}, panel)
	styleLabel(toggleButton, 18, true, colors.Text)
	toggleButton.BackgroundTransparency = 0
	create("UICorner", { CornerRadius = UDim.new(0, 10) }, toggleButton)
	toggleButton.Activated:Connect(function()
		ShopController.ToggleShop()
	end)

	-- Toast ---------------------------------------------------------
	toastFrame = create("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 84),
		Size = UDim2.new(0, 460, 0, 44),
		BackgroundColor3 = colors.Background,
		BackgroundTransparency = 1,
		Visible = false,
	}, gui)
	addPanelStyle(toastFrame)
	table.insert(scales, create("UIScale", {}, toastFrame))
	toastLabel = create("TextLabel", { Size = UDim2.fromScale(1, 1), Text = "", TextTransparency = 1, TextWrapped = true }, toastFrame)
	styleLabel(toastLabel, 16, true, colors.Text)
end

function UIController.Init() end

function UIController.Start()
	build()
	updateScale()

	local camera = workspace.CurrentCamera
	if camera then
		camera:GetPropertyChangedSignal("ViewportSize"):Connect(updateScale)
	end

	StateController.Changed:Connect(render)
	local existing = StateController.Get()
	if existing then
		render(existing)
	end

	ShopController.RequestFailed:Connect(function(message: string)
		UIController.Toast(message, "error")
	end)

	Network.Event("Notify").OnClientEvent:Connect(function(text: any, kind: any)
		if type(text) == "string" and #text <= 200 then
			UIController.Toast(text, if type(kind) == "string" then kind else "info")
		end
	end)

	-- Input Action System. Low priority, so the haircut context (which binds ButtonY to Skip) wins while cutting.
	local hudContext = InputActions.Context("HudContext", 100, false, true)
	InputActions.Bool(hudContext, "ToggleShop", { Enum.KeyCode.O, Enum.KeyCode.ButtonY }).Pressed:Connect(function()
		ShopController.ToggleShop()
	end)
end

return UIController
