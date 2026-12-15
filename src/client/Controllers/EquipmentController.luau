--!strict
-- Equipment store UI (Folk Stud UI). A GEAR square on the left rail opens the store; each tool row shows its
-- level and a BUY button for the next one. The server owns levels, prices and cash: this only asks and shows
-- what it answers (toasts come from the server's Notify).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared") :: any
local EquipmentConfig = require(Shared.Config.EquipmentConfig)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local Network = require(Shared.Network.Network)
local Format = require(Shared.Utilities.Format)
local FolkStudUI = require(script.Parent.Parent.UI.FolkStudUI) :: any
local UISounds = require(script.Parent.Parent.UI.UISounds)

FolkStudUI.sound = UISounds.Play

local StateController = require(script.Parent.StateController) :: any

local EquipmentController = {}

local SECTIONS = {
	{ Name = "Cutting", Tools = { "Clippers", "Trimmers", "Scissors", "Razor" } },
	{ Name = "Styling", Tools = { "Comb", "Dryer", "Shampoo" } },
}

local ROW_COLORS: { [string]: string } = {
	Clippers = "blue",
	Trimmers = "purple",
	Scissors = "orange",
	Razor = "crimson",
	Comb = "pink",
	Dryer = "hudBlue",
	Shampoo = "green",
}

local levels: { [string]: number } = {}
local store: ScreenGui? = nil
local buyingSince: number? = nil -- os.clock() of the BUY request in flight
local BUY_TIMEOUT = 10 -- a request the server never answers stops blocking new BUY clicks after this
local latestRequest = 0 -- replies to older requests are dropped, so a slow one can't undo newer levels

local function cash(): number
	local state = StateController.Get()
	return if type(state) == "table" and type(state.Cash) == "number" then state.Cash else 0
end

-- What a tool's row shows at a given level.
local function rowView(toolId: string, level: number): { [string]: any }
	local item = EquipmentConfig.Items[toolId]
	local maxLevel = EquipmentConfig.MaxLevel
	local maxed = level >= maxLevel
	local view: { [string]: any } = {
		id = toolId,
		level = level,
		maxLevel = maxLevel,
		name = item.Names[level],
		maxed = maxed,
	}
	if maxed then
		view.desc = "Top gear: widest zone, slowest bar"
	else
		local nextTier = EquipmentConfig.Levels[level + 1]
		view.nextTier = string.upper(nextTier.Name)
		view.price = Format.Money(item.Prices[level + 1])
		view.affordable = cash() >= item.Prices[level + 1]
		view.desc = string.format(
			"%s: zone +%d%%, bar %d%% slower",
			nextTier.Name,
			math.floor((nextTier.ZoneScale - 1) * 100 + 0.5),
			math.floor((nextTier.SweepScale - 1) * 100 + 0.5)
		)
	end
	return view
end

local function refreshRows()
	local gui = store
	if not gui then
		return
	end
	for toolId in EquipmentConfig.Items do
		FolkStudUI.setEquip(gui, toolId, rowView(toolId, levels[toolId] or 1))
	end
end

local function applyLevels(result: any)
	if type(result) ~= "table" or type(result.levels) ~= "table" then
		return
	end
	for toolId in EquipmentConfig.Items do
		local level = tonumber(result.levels[toolId])
		if level then
			levels[toolId] = math.clamp(math.floor(level), 1, EquipmentConfig.MaxLevel)
		end
	end
	refreshRows()
end

local function request(remote: string, ...: any)
	latestRequest += 1
	local id = latestRequest
	local args = table.pack(...)
	local ok, result = pcall(function()
		return Network.Function(remote):InvokeServer(table.unpack(args, 1, args.n))
	end)
	if ok and id == latestRequest then
		applyLevels(result)
	end
end

local function fetch()
	request("GetEquipment")
end

local function buy(toolId: any)
	local since = buyingSince
	if type(toolId) ~= "string" or (since and os.clock() - since < BUY_TIMEOUT) then
		return
	end
	local started = os.clock()
	buyingSince = started
	request("BuyEquipment", toolId)
	if buyingSince == started then
		buyingSince = nil
	end
end

-- The rail sits centred on the left edge. On a short (phone) screen that runs into the shop card in the
-- bottom-left corner, so the rail is lifted to end just above the card.
local function keepRailAboveShopCard(playerGui: PlayerGui, hud: ScreenGui)
	local found = hud:FindFirstChild("Root")
	if not found or not found:IsA("GuiObject") then
		return
	end
	local root = found :: GuiObject
	task.spawn(function()
		local mainHud = playerGui:WaitForChild("MainHUD", 20)
		local panel = mainHud and mainHud:WaitForChild("ShopPanel", 20)
		if not panel or not panel:IsA("GuiObject") then
			return
		end
		local card = panel :: GuiObject
		local function fit()
			local cardTop = card.AbsolutePosition.Y - hud.AbsolutePosition.Y
			local height = root.AbsoluteSize.Y
			if not card.Visible or hud.AbsoluteSize.Y / 2 + height / 2 <= cardTop - 8 then
				root.Position = UDim2.new(0, 22, 0.5, 0)
			else
				root.Position = UDim2.new(0, 22, 0, math.max(height / 2 + 8, cardTop - 8 - height / 2))
			end
		end
		fit()
		for _, signal in {
			card:GetPropertyChangedSignal("AbsolutePosition"),
			card:GetPropertyChangedSignal("AbsoluteSize"),
			card:GetPropertyChangedSignal("Visible"),
			root:GetPropertyChangedSignal("AbsoluteSize"),
			hud:GetPropertyChangedSignal("AbsoluteSize"),
		} do
			signal:Connect(fit)
		end
	end)
end

local function build(playerGui: PlayerGui)
	local sections = {}
	for _, section in SECTIONS do
		local items = {}
		for _, toolId in section.Tools do
			local view = rowView(toolId, 1)
			view.icon = HaircutConfig.ToolsById[toolId].Icon
			view.color = FolkStudUI.COLOR[ROW_COLORS[toolId]]
			table.insert(items, view)
		end
		table.insert(sections, {
			name = section.Name,
			icon = if section.Name == "Cutting" then FolkStudUI.ART.shop else FolkStudUI.ART.star,
			color = if section.Name == "Cutting" then FolkStudUI.COLOR.blue else FolkStudUI.COLOR.pink,
			items = items,
		})
	end

	local gui = FolkStudUI.equipment(playerGui, { title = "Equipment", icon = FolkStudUI.ART.shop, sections = sections })
	gui.Enabled = false
	store = gui

	local hud = FolkStudUI.hud(playerGui, {
		name = "FolkHud",
		buttons = {
			{ label = "GEAR", icon = FolkStudUI.ART.shop, opens = "FolkEquipment", color = FolkStudUI.COLOR.hudShop },
			-- Build mode is not a kit window (no blur, the shop stays in view): BuildController wires this square.
			{ label = "BUILD", opens = "Build", color = FolkStudUI.COLOR.hudPurple },
		},
	})

	FolkStudUI.live(gui, { buy = buy })
	FolkStudUI.hudLive(hud, { FolkEquipment = gui }) -- also runs M.live on the rail
	keepRailAboveShopCard(playerGui, hud)

	-- Fresh levels and affordability every time the store opens.
	gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if gui.Enabled then
			task.spawn(fetch)
		end
	end)
end

function EquipmentController.Init() end

function EquipmentController.Start()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") :: PlayerGui
	build(playerGui)
	task.spawn(fetch)
	-- Cash changed: the affordable rows' outlines glint.
	StateController.Changed:Connect(function()
		if store and store.Enabled then
			refreshRows()
		end
	end)
end

return EquipmentController
