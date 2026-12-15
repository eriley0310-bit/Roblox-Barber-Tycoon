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
local UISounds = require(script.Parent.Parent.UI.UISounds)
local FolkStudUI = require(script.Parent.Parent.UI.FolkStudUI) :: any
local ShopController = require(script.Parent.ShopController)
local StateController = require(script.Parent.StateController)

local UIController = {}


local function create(className: string, props: { [string]: any }, parent: Instance?): any
	local instance: any = Instance.new(className)
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

-- UI elements populated in Start()
local scales: { UIScale } = {}
local cashLabel: TextLabel
local reputationLabel: TextLabel
local rankLabel: TextLabel
local statusLabel: TextLabel
local customersLabel: TextLabel
local todayLabel: TextLabel
local todaySpentLabel: TextLabel
local toggleButton: TextButton
local toggleLabel: TextLabel
local toastFrame: Frame
local toastPop: UIScale
local toastIcon: Frame
local toastGradient: UIGradient
local toastLabel: TextLabel
local cashTween: NumberValue
local toastToken = 0
local hasState = false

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

	reputationLabel.Text = Format.Stars(state.Reputation)
	rankLabel.Text = state.RankName

	local open: boolean = state.ShopOpen
	local statusPal = if open then FolkStudUI.COLOR.lime else FolkStudUI.COLOR.red
	statusLabel.Text = if open then "SHOP OPEN" else "SHOP CLOSED"
	local gradient = statusLabel:FindFirstChildOfClass("UIGradient")
	if gradient then
		gradient.Color = ColorSequence.new(statusPal[1], statusPal[2])
	end
	customersLabel.Text = string.format("Customers: %d", state.CustomersInShop or 0)
	todayLabel.Text = "+" .. Format.Money(state.DailyRevenue or 0)
	todaySpentLabel.Text = "-" .. Format.Money(state.DailyExpenses or 0)

	-- The button shows what it will do: open (lime) while closed, close (red) while open.
	toggleLabel.Text = if open then "CLOSE SHOP  [O]" else "OPEN SHOP  [O]"
	FolkStudUI.setButtonColor(toggleButton, if open then FolkStudUI.COLOR.red else FolkStudUI.COLOR.lime)
end

-- Folk Stud toast: a white sheet that pops in under the top bar. Text colour by kind: lime (success), red
-- (error), white (info); success also shows the star.
function UIController.Toast(message: string, kind: string?)
	toastToken += 1
	local token = toastToken
	if kind == "success" then
		UISounds.Play("Success")
	elseif kind == "error" then
		UISounds.Play("Error")
	end
	local pal = if kind == "success" then FolkStudUI.COLOR.lime elseif kind == "error" then FolkStudUI.COLOR.red else nil
	toastLabel.Text = message
	toastGradient.Color = if pal then ColorSequence.new(pal[1], pal[2]) else ColorSequence.new(Color3.new(1, 1, 1))
	toastIcon.Visible = kind == "success"

	toastFrame.Visible = true
	toastPop.Scale = 0.6
	TweenService:Create(toastPop, TweenInfo.new(0.32, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = 1 }):Play()

	task.delay(3.2, function()
		if token ~= toastToken then
			return
		end
		local out = TweenService:Create(toastPop, TweenInfo.new(0.18, Enum.EasingStyle.Back, Enum.EasingDirection.In), { Scale = 0 })
		out:Play()
		out.Completed:Wait()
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

	-- Top bar: the Folk Stud white sheet as a bar; lime money, the star with gold reputation, purple rank ---
	local topBar, row = FolkStudUI.sheet(gui, "TopBar", 20, 4)
	topBar.AnchorPoint = Vector2.new(0.5, 0)
	topBar.Position = UDim2.new(0.5, 0, 0, 10)
	table.insert(scales, create("UIScale", {}, topBar))

	local cashHolder
	cashHolder, cashLabel = FolkStudUI.label(row, "Cash", "$0", 40, FolkStudUI.COLOR.lime[1], FolkStudUI.COLOR.lime[2])
	cashHolder.LayoutOrder = 1
	create("Frame", { Name = "Gap1", LayoutOrder = 2, Size = UDim2.fromOffset(6, 1), BackgroundTransparency = 1 }, row)
	FolkStudUI.icon(row, "ReputationIcon", FolkStudUI.ART.star, 38).LayoutOrder = 3
	local repHolder
	repHolder, reputationLabel = FolkStudUI.label(row, "Reputation", "0.0", 32, FolkStudUI.COLOR.gold[1], FolkStudUI.COLOR.gold[2])
	repHolder.LayoutOrder = 4
	create("Frame", { Name = "Gap2", LayoutOrder = 5, Size = UDim2.fromOffset(6, 1), BackgroundTransparency = 1 }, row)
	local rankHolder
	rankHolder, rankLabel = FolkStudUI.label(row, "Rank", "", 26, FolkStudUI.COLOR.hudPurple[1], FolkStudUI.COLOR.hudPurple[2])
	rankHolder.LayoutOrder = 6

	cashTween.Changed:Connect(function(value: number)
		cashLabel.Text = Format.Money(value)
	end)

	-- Shop status panel: the same white Folk Stud sheet, stacked; a chunky kit button opens / closes ---
	local panel, stack = FolkStudUI.sheet(gui, "ShopPanel", 14, 8, true)
	panel.AnchorPoint = Vector2.new(0, 1)
	panel.Position = UDim2.new(0, 16, 1, -22)
	local panelScale = create("UIScale", {}, panel)
	panelScale.Name = "PanelScale"
	table.insert(scales, panelScale)

	local statusHolder
	statusHolder, statusLabel = FolkStudUI.label(stack, "Status", "SHOP CLOSED", 30, FolkStudUI.COLOR.red[1], FolkStudUI.COLOR.red[2])
	statusHolder.LayoutOrder = 1
	local customersHolder
	customersHolder, customersLabel = FolkStudUI.label(stack, "Customers", "Customers: 0", 18)
	customersHolder.LayoutOrder = 2

	local todayRow = create("Frame", { Name = "Today", LayoutOrder = 3, AutomaticSize = Enum.AutomaticSize.XY, Size = UDim2.new(), BackgroundTransparency = 1 }, stack)
	create("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, SortOrder = Enum.SortOrder.LayoutOrder, Padding = UDim.new(0, 8) }, todayRow)
	FolkStudUI.label(todayRow, "Caption", "Today", 18).LayoutOrder = 1
	local earnedHolder, spentHolder
	earnedHolder, todayLabel = FolkStudUI.label(todayRow, "Earned", "+$0", 18, FolkStudUI.COLOR.lime[1], FolkStudUI.COLOR.lime[2])
	earnedHolder.LayoutOrder = 2
	spentHolder, todaySpentLabel = FolkStudUI.label(todayRow, "Spent", "-$0", 18, FolkStudUI.COLOR.red[1], FolkStudUI.COLOR.red[2])
	spentHolder.LayoutOrder = 3

	create("Frame", { Name = "Gap", LayoutOrder = 4, Size = UDim2.fromOffset(1, 4), BackgroundTransparency = 1 }, stack)
	toggleButton, toggleLabel = FolkStudUI.layoutButton(stack, "ToggleShopButton", "OPEN SHOP  [O]", 250, Theme.MinTouchTarget + 10, FolkStudUI.COLOR.lime, 24)
	;(toggleButton.Parent :: Frame).LayoutOrder = 5
	toggleButton.Selectable = true
	toggleButton.Activated:Connect(function()
		ShopController.ToggleShop()
	end)

	-- Toast ---------------------------------------------------------
	-- Own ScreenGui above every menu (the Folk Stud windows use DisplayOrder 40), so purchase messages show.
	local toastGui = create("ScreenGui", {
		Name = "ToastUI",
		ResetOnSpawn = false,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		DisplayOrder = 60,
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
	}, playerGui)
	-- toastFrame keeps the screen-fit scale; the sheet inside it pops with its own UIScale.
	toastFrame = create("Frame", {
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 86),
		AutomaticSize = Enum.AutomaticSize.XY,
		Size = UDim2.new(),
		BackgroundTransparency = 1,
		Visible = false,
	}, toastGui)
	table.insert(scales, create("UIScale", {}, toastFrame))
	local toastSheet, toastRow = FolkStudUI.sheet(toastFrame, "Sheet", 18, 4)
	toastPop = create("UIScale", { Name = "Pop" }, toastSheet)
	toastIcon = FolkStudUI.icon(toastRow, "Icon", FolkStudUI.ART.star, 34)
	toastIcon.LayoutOrder = 1
	local toastHolder
	toastHolder, toastLabel = FolkStudUI.label(toastRow, "Message", "", 24, Color3.new(1, 1, 1))
	toastHolder.LayoutOrder = 2
	toastGradient = toastLabel:FindFirstChildOfClass("UIGradient") :: UIGradient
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
