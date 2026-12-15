--!strict
-- Pure-logic unit tests. Run from the Studio command bar (server context, Play mode):
--   require(game.ServerScriptService.Server.Tests.UnitTests).Run()
-- These do NOT cover gameplay, DataStore I/O or UI; see docs/TESTING.md for the manual checklist.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CustomerConfig = require(Shared.Config.CustomerConfig)
local EquipmentConfig = require(Shared.Config.EquipmentConfig)
local EquipmentMath = require(Shared.Utilities.EquipmentMath)
local FurnitureConfig = require(Shared.Config.FurnitureConfig)
local FurnitureMath = require(Shared.Utilities.FurnitureMath)
local HaircutConfig = require(Shared.Config.HaircutConfig)
local TutorialConfig = require(Shared.Config.TutorialConfig)
local CustomerStates = require(Shared.Constants.CustomerStates)
local BusinessMath = require(Shared.Utilities.BusinessMath)
local DataConfig = require(Shared.Config.DataConfig)
local EconomyConfig = require(Shared.Config.EconomyConfig)
local RankConfig = require(Shared.Config.RankConfig)
local ServiceConfig = require(Shared.Config.ServiceConfig)
local ShopConfig = require(Shared.Config.ShopConfig)
local WorldConfig = require(Shared.Config.WorldConfig)
local HairStyles = require(Shared.Hair.HairStyles)
local Format = require(Shared.Utilities.Format)
local Signal = require(Shared.Utilities.Signal)
local TableUtil = require(Shared.Utilities.TableUtil)
local Validate = require(Shared.Utilities.Validate)
local DefaultData = require(script.Parent.Parent.Data.DefaultData)
local Migrations = require(script.Parent.Parent.Data.Migrations)
local PlotService = require(script.Parent.Parent.Services.PlotService) -- pure layout math only (Init not called)

local UnitTests = {}

local function expect(condition: boolean, message: string)
	if not condition then
		error(message, 2)
	end
end

local tests: { { name: string, run: () -> () } } = {
	{
		name = "EquipmentConfig covers every tray tool; higher levels are easier and cost more",
		run = function()
			for _, toolId in HaircutConfig.TrayOrder do
				local item = EquipmentConfig.Items[toolId]
				expect(item ~= nil, "no equipment for " .. toolId)
				expect(#item.Names == EquipmentConfig.MaxLevel and #item.Prices == EquipmentConfig.MaxLevel, toolId .. " level count")
				expect(item.Prices[1] == 0, toolId .. " starter must be free")
				for level = 2, EquipmentConfig.MaxLevel do
					expect(item.Prices[level] > item.Prices[level - 1], toolId .. " prices must rise")
				end
			end
			local levels = EquipmentConfig.Levels
			expect(levels[1].ZoneScale == 1 and levels[1].SweepScale == 1, "level 1 is the unscaled base")
			for level = 2, EquipmentConfig.MaxLevel do
				expect(levels[level].ZoneScale > levels[level - 1].ZoneScale, "zone grows at level " .. level)
				expect(levels[level].SweepScale > levels[level - 1].SweepScale, "sweep slows at level " .. level)
				expect(levels[level].Quality > levels[level - 1].Quality and levels[level].Quality <= 1, "quality at level " .. level)
			end
			-- The widest zone must still fit the client's clamp (0.6) on the easiest difficulty.
			local widest = EquipmentMath.Timing(HaircutConfig.Timing.ZoneWidth[1], 1, EquipmentConfig.MaxLevel)
			expect(widest <= 0.6, "level " .. EquipmentConfig.MaxLevel .. " zone too wide: " .. widest)
		end,
	},
	{
		name = "EquipmentMath levels, next upgrade and timing",
		run = function()
			local owned = { "chair_basic", "clippers_basic" }
			expect(EquipmentMath.LevelOf(owned, "Clippers") == 1, "starter is level 1")
			local level, price = EquipmentMath.NextUpgrade(owned, "Clippers")
			expect(level == 2 and price == EquipmentConfig.Items.Clippers.Prices[2], "next is level 2")
			table.insert(owned, EquipmentMath.ItemId("Clippers", 2))
			expect(EquipmentMath.ItemId("Clippers", 2) == "clippers_2", "item id")
			expect(EquipmentMath.LevelOf(owned, "Clippers") == 2, "level 2 owned")
			expect(EquipmentMath.LevelOf(owned, "Razor") == 1, "other tools unchanged")
			table.insert(owned, "clippers_3")
			expect(EquipmentMath.NextUpgrade(owned, "Clippers") == nil, "maxed has no next")
			expect(EquipmentMath.NextUpgrade(owned, "Nope") == nil, "unknown tool")
			expect(EquipmentMath.Levels(owned).Clippers == 3, "Levels map")
			local zone1, sweep1 = EquipmentMath.Timing(0.2, 1.5, 1)
			local zone3, sweep3 = EquipmentMath.Timing(0.2, 1.5, 3)
			expect(zone1 == 0.2 and sweep1 == 1.5, "level 1 unscaled")
			expect(zone3 > zone1 and sweep3 > sweep1, "level 3 easier")
			expect(EquipmentMath.Quality(99) == EquipmentConfig.Levels[EquipmentConfig.MaxLevel].Quality, "level clamps")
		end,
	},
	{
		name = "Format.Money formats with commas and sign",
		run = function()
			expect(Format.Money(0) == "$0", "zero")
			expect(Format.Money(500) == "$500", "500")
			expect(Format.Money(1234567) == "$1,234,567", "millions")
			expect(Format.Money(-1500) == "-$1,500", "negative")
		end,
	},
	{
		name = "Format.Stars converts reputation to stars",
		run = function()
			expect(Format.Stars(40) == "2.0", "40 -> 2.0")
			expect(Format.Stars(100) == "5.0", "100 -> 5.0")
			expect(Format.Stars(500) == "5.0", "clamped high")
			expect(Format.Stars(-5) == "0.0", "clamped low")
		end,
	},
	{
		name = "Validate.IsMoneyAmount rejects bad amounts",
		run = function()
			local max = EconomyConfig.MaxSingleTransaction
			expect(Validate.IsMoneyAmount(1, max), "1 ok")
			expect(Validate.IsMoneyAmount(max, max), "max ok")
			expect(not Validate.IsMoneyAmount(0, max), "zero rejected")
			expect(not Validate.IsMoneyAmount(-5, max), "negative rejected")
			expect(not Validate.IsMoneyAmount(1.5, max), "fraction rejected")
			expect(not Validate.IsMoneyAmount(max + 1, max), "over max rejected")
			expect(not Validate.IsMoneyAmount(0 / 0, max), "NaN rejected")
			expect(not Validate.IsMoneyAmount(math.huge, max), "inf rejected")
			expect(not Validate.IsMoneyAmount("10", max), "string rejected")
			expect(not Validate.IsMoneyAmount(nil, max), "nil rejected")
		end,
	},
	{
		name = "TableUtil.Reconcile fills missing keys without overwriting",
		run = function()
			local target: any = { Cash = 10, Nested = { A = 1 } }
			local template: any = { Cash = 500, Nested = { A = 9, B = 2 }, NewField = "x", List = { "a" } }
			TableUtil.Reconcile(target, template)
			expect(target.Cash == 10, "existing value preserved")
			expect(target.Nested.A == 1, "nested existing preserved")
			expect(target.Nested.B == 2, "nested missing filled")
			expect(target.NewField == "x", "top-level missing filled")
			expect(target.List[1] == "a" and target.List ~= template.List, "arrays copied, not shared")
		end,
	},
	{
		name = "TableUtil.DeepCopy produces independent tables",
		run = function()
			local original = { A = { B = 1 } }
			local copy = TableUtil.DeepCopy(original)
			copy.A.B = 2
			expect(original.A.B == 1, "original untouched")
		end,
	},
	{
		name = "Signal fires handlers and supports disconnect",
		run = function()
			local signal = Signal.new()
			local total = 0
			local disconnect = signal:Connect(function(n: number)
				total += n
			end)
			signal:Fire(2)
			disconnect()
			signal:Fire(5)
			expect(total == 2, "handler ran once then disconnected")
		end,
	},
	{
		name = "Migrations.Run rejects newer and unmigratable saves",
		run = function()
			expect(not pcall(Migrations.Run, { SchemaVersion = 99 }, 1), "newer schema must error")
			expect(not pcall(Migrations.Run, { SchemaVersion = 1 }, 2), "missing migration must error")
			expect(pcall(Migrations.Run, { SchemaVersion = 1 }, 1), "current schema is a no-op")
		end,
	},
	{
		name = "DefaultData matches configured starting values",
		run = function()
			local data = DefaultData.new()
			expect(data.Cash == EconomyConfig.StartingCash, "starting cash")
			expect(data.SchemaVersion == DataConfig.SchemaVersion, "schema version")
			expect(#data.OwnedEquipment > 0, "starting equipment")
			for _, serviceId in data.UnlockedServices do
				expect(data.ServicePrices[serviceId] ~= nil, "price for " .. serviceId)
			end
			local second = DefaultData.new()
			second.Cash = 1
			expect(data.Cash ~= 1, "records are independent")
		end,
	},
	{
		name = "Service and rank configs are internally consistent",
		run = function()
			for _, serviceId in ServiceConfig.StartingServices do
				expect(ServiceConfig.ById[serviceId] ~= nil, "unknown starting service " .. serviceId)
			end
			local previous = -1
			for index, rank in RankConfig.Ranks do
				expect(rank.MinLifetimeRevenue >= previous, "rank thresholds must not decrease at " .. index)
				previous = rank.MinLifetimeRevenue
			end
			expect(#RankConfig.Ranks == 10, "ten ranks")
		end,
	},
	{
		name = "Every service has a valid haircut stage plan",
		run = function()
			for _, service in ServiceConfig.Services do
				local stages = HaircutConfig.Stages[service.Id]
				expect(stages ~= nil and #stages > 0, "no stages for " .. service.Id)
				local required = 0
				for _, stage in stages do
					expect(HaircutConfig.ToolsById[stage.Tool] ~= nil, "unknown tool " .. stage.Tool .. " in " .. service.Id)
					expect(#stage.Sections > 0, "empty stage in " .. service.Id)
					if not stage.Optional then
						required += 1
					end
				end
				expect(required > 0, "only optional stages in " .. service.Id)
				expect(service.Difficulty >= 1 and service.Difficulty <= 5, "difficulty range " .. service.Id)
			end
			for _, toolId in HaircutConfig.TrayOrder do
				expect(HaircutConfig.ToolsById[toolId] ~= nil, "tray tool " .. toolId)
			end
		end,
	},
	{
		name = "Satisfaction weights sum to 1 and customer categories are sane",
		run = function()
			local w = HaircutConfig.SatisfactionWeights
			expect(math.abs(w.Quality + w.Wait + w.Price + w.Greeting - 1) < 1e-6, "weights sum to 1")
			for _, category in CustomerConfig.Categories do
				expect(category.Budget.Min <= category.Budget.Max, "budget range " .. category.Id)
				expect(category.Patience.Min > 0 and category.Patience.Min <= category.Patience.Max, "patience range " .. category.Id)
				expect(category.TipChance >= 0 and category.TipChance <= 1, "tip chance " .. category.Id)
				for serviceId in category.PreferredServices do
					expect(ServiceConfig.ById[serviceId] ~= nil, "preferred service " .. serviceId .. " in " .. category.Id)
				end
			end
			local zeroRep = false
			for _, category in CustomerConfig.Categories do
				zeroRep = zeroRep or category.MinReputation == 0
			end
			expect(zeroRep, "a new shop must attract at least one category")
		end,
	},
	{
		name = "BusinessMath demand, interval and accuracy are bounded",
		run = function()
			local d = CustomerConfig.Demand
			local low = BusinessMath.CustomerDemand({ Reputation = 0, PriceRatio = 5 })
			local high = BusinessMath.CustomerDemand({ Reputation = 100, PriceRatio = 0.1, Marketing = 1e9, Event = 1e9, Location = 1e9 })
			expect(low > 0 and low < high, "demand rises with reputation and lower prices")
			expect(BusinessMath.CustomerDemand({ Reputation = 0 / 0, PriceRatio = 0 / 0 }) >= 0, "NaN inputs are safe")
			expect(BusinessMath.SpawnInterval(0, 0.5) == d.MaxSpawnInterval, "no demand -> max interval")
			expect(BusinessMath.SpawnInterval(1e6, 0) == d.MinSpawnInterval, "huge demand -> min interval")
			expect(BusinessMath.HitAccuracy(0, 0.2) == 1, "centre is perfect")
			expect(BusinessMath.HitAccuracy(1, 0.2) == 0, "far miss is zero")
			local mid = BusinessMath.HitAccuracy(0.15, 0.2)
			expect(mid > 0 and mid < 1, "partial accuracy just outside the zone")
		end,
	},
	{
		name = "BusinessMath satisfaction, stars, tips and reputation are bounded",
		run = function()
			local base = {
				Accuracy = 1, EquipmentQuality = 1, OptionalDone = true, Expectation = 0.5, SatisfactionPotential = 100,
				Waited = 0, Patience = 100, PriceRatio = 1, PriceSensitivity = 1, Greeted = true,
			}
			local best = BusinessMath.Satisfaction(base)
			expect(best.Total <= 100 and best.Total >= 95, "perfect visit is near 100")
			local worst = BusinessMath.Satisfaction({
				Accuracy = 0, EquipmentQuality = 0, OptionalDone = false, Expectation = 1, SatisfactionPotential = 100,
				Waited = 1000, Patience = 10, PriceRatio = 10, PriceSensitivity = 3, Greeted = false,
			})
			expect(worst.Total >= 0 and worst.Total < 15, "terrible visit is near 0")
			local ungreeted = table.clone(base)
			ungreeted.Greeted = false
			expect(BusinessMath.Satisfaction(ungreeted).Total < best.Total, "greeting matters")
			expect(BusinessMath.Stars(0) == 1 and BusinessMath.Stars(100) == 5 and BusinessMath.Stars(50) == 3, "star mapping")
			local category = CustomerConfig.ById.regular
			expect(BusinessMath.Tip(20, 100, category, 1, 0.5) == 0, "roll above chance -> no tip")
			expect(BusinessMath.Tip(20, 100, category, 0, 1) >= 1, "roll below chance -> tip")
			expect(BusinessMath.Tip(20, 0, category, 0, 1) == 0, "unhappy customers never tip")
			local cfg = HaircutConfig.Reputation
			expect(BusinessMath.ReputationDelta(100) <= cfg.MaxGainPerVisit, "gain capped")
			expect(BusinessMath.ReputationDelta(0) >= -cfg.MaxLossPerVisit, "loss capped")
			expect(BusinessMath.ReputationDelta(100) > 0 and BusinessMath.ReputationDelta(0) < 0, "sign")
		end,
	},
	{
		name = "Customer state machine only allows the designed flow",
		run = function()
			local S = CustomerStates.States
			local can = CustomerStates.CanTransition
			expect(can(S.Spawning, S.ApproachingShop), "spawn -> approach")
			expect(can(S.ReceivingService, S.Paying), "service -> pay")
			expect(not can(S.Spawning, S.Paying), "cannot pay without service")
			expect(not can(S.Waiting, S.Paying), "cannot pay from the queue")
			expect(not can(S.Leaving, S.Waiting), "leaving is final")
			expect(not can(S.Despawning, S.Spawning), "despawn is terminal")
			for name in S do
				expect(CustomerStates.Transitions[name] ~= nil, "transitions for " .. name)
				expect(CustomerStates.Labels[name] ~= nil, "label for " .. name)
			end
		end,
	},
	{
		name = "Tutorial config ids are unique and the first steps are playable",
		run = function()
			local seen: { [string]: boolean } = {}
			for index, step in TutorialConfig.Steps do
				expect(not seen[step.Id], "duplicate step " .. step.Id)
				seen[step.Id] = true
				expect(TutorialConfig.IndexById[step.Id] == index, "index for " .. step.Id)
			end
			for _, id in { "OpenShop", "GreetCustomer", "CompleteHaircut", "ReceivePayment" } do
				expect(TutorialConfig.Steps[TutorialConfig.IndexById[id]].Available, id .. " available")
			end
		end,
	},
	{
		name = "Hair strands cover every section, grow outward and fade by position",
		run = function()
			local hairRoots = 0
			for _, section in HairStyles.Sections do
				local count = #HairStyles.Roots[section]
				expect(count > 30, section .. " has roots (" .. count .. ")")
				if section ~= "Beard" then
					hairRoots += count
				end
			end
			expect(hairRoots >= 450 and hairRoots <= 700, "about 500-650 hair strands per head, got " .. hairRoots)
			for _, style in HairStyles.Styles do
				for _, section in HairStyles.Sections do
					for _, strand in HairStyles.Strands(style, section, 42) do
						expect(#strand.Points >= 2 and strand.Length > 0 and strand.Width > 0, style.Name .. " strand has size")
						for _, point in strand.Points do
							-- Outside the head (superellipsoid, exponent 4): strands never grow into it.
							local inside = (2 * math.abs(point.X)) ^ 4 + (2 * math.abs(point.Y)) ^ 4 + (2 * math.abs(point.Z)) ^ 4
							expect(inside >= 1, style.Name .. " " .. section .. " strand stays outside the head")
						end
					end
				end
			end
			-- After clippers (0.35) then razor (0.04) with a mid fade: skin low on the side, clipper length up high.
			local state = { Length = 0.04, Fades = { "MidFade" }, FadeTop = 0.35, FadeFloor = nil }
			local side = Vector3.new(1, 0, 0)
			expect(math.abs(HairStyles.Effective(state, Vector3.new(0.5, -0.24, 0), side) - 0.04) < 1e-6, "fade bottom is the razor length")
			expect(math.abs(HairStyles.Effective(state, Vector3.new(0.5, 0.25, 0), side) - 0.35) < 1e-6, "fade top is the clipper length")
			expect(HairStyles.Effective({ Length = 0.6, FadeTop = 1 }, Vector3.zero, side) == 0.6, "no fade = plain length")
		end,
	},
	{
		name = "Plots sit evenly on the ring, face the centre and never overlap",
		run = function()
			local count = ShopConfig.PlotCount
			local size = ShopConfig.PlotSize
			local radius = WorldConfig.Ring.PlotRadius
			for i = 1, count do
				local cf = PlotService.GetPlotCFrame(i)
				local flat = Vector3.new(cf.Position.X, 0, cf.Position.Z)
				expect(math.abs(flat.Magnitude - radius) < 1e-3, "plot " .. i .. " radius")
				-- Local +Z (the shop front) points at the town centre.
				expect(cf.LookVector:Dot(flat.Unit) > 0.999, "plot " .. i .. " faces the centre")
				local nextCF = PlotService.GetPlotCFrame(i % count + 1)
				expect(math.abs((nextCF.Position - cf.Position).Magnitude - 2 * radius * math.sin(math.pi / count)) < 1e-3, "even spacing " .. i)
				-- No corner of this plot may fall inside the next plot's footprint.
				for _, corner in { Vector3.new(-1, 0, -1), Vector3.new(-1, 0, 1), Vector3.new(1, 0, -1), Vector3.new(1, 0, 1) } do
					local world = cf:PointToWorldSpace(corner * size / 2)
					local inNext = nextCF:PointToObjectSpace(world)
					expect(math.abs(inNext.X) > size.X / 2 + 2 or math.abs(inNext.Z) > size.Z / 2 + 2, "plot " .. i .. " overlaps next")
				end
			end
			expect(PlotService.Layout.PlazaRadius > WorldConfig.Plaza.ShopRadius + WorldConfig.Plaza.ShopSize.Z, "plaza fits its shops")
		end,
	},
	{
		name = "Default furniture layout is valid and matches the old fixed positions",
		run = function()
			local layout = FurnitureMath.Sanitize({})
			expect(#layout == #FurnitureConfig.DefaultLayout, "empty save gives the default layout")
			for _, p in layout do
				local others = {}
				for _, o in layout do
					if o.Id ~= p.Id then
						table.insert(others, o)
					end
				end
				expect(FurnitureMath.CanPlace(others, p), "default " .. p.Id .. " fits")
			end
			-- The starter station keeps its chair at shop-local (-10, -8), the chairs at x 17, z -4 / 0 / 4.
			local x, z, yaw = FurnitureMath.Center(layout[1])
			expect(x == -10 and z == -8 and yaw == 0, "station centre")
			for i, wantZ in { -4, 0, 4 } do
				local cx, cz = FurnitureMath.Center(layout[i + 1])
				expect(cx == 17 and cz == wantZ, "waiting chair " .. i)
			end
			-- Fixtures keep their old spots: desk at (8, 8) with its customer spot (6, 4.5) inside the footprint,
			-- the shelf against the left wall facing the room, the lamp by the chairs.
			local byItem = {}
			for _, p in layout do
				byItem[p.Item] = p
			end
			local dx, dz = FurnitureMath.Center(byItem.ReceptionDesk)
			expect(dx == 8 and dz + 1 == 8, "desk at (8, 8)")
			expect(math.abs((dx - 2) - 6) < 1e-6 and math.abs((dz - 2.5) - 4.5) < 1e-6, "check-in spot at (6, 4.5)")
			local sx, sz, syaw = FurnitureMath.Center(byItem.ProductShelf)
			local back = CFrame.new(sx, 0, sz) * CFrame.Angles(0, syaw, 0) * CFrame.new(0, 0, 1)
			expect(math.abs(back.Position.X - -19) < 1e-6 and sz == 3, "shelf back on the left wall")
			expect(back.LookVector:Dot(Vector3.new(1, 0, 0)) > 0.999, "shelf faces into the room")
			local lx, lz = FurnitureMath.Center(byItem.FloorLamp)
			expect(lx == 18 and lz == -7, "lamp by the chairs")
			-- A save from before the fixtures were furniture keeps its own items and gets the fixtures added.
			local old = FurnitureMath.Sanitize({
				{ Id = "F1", Item = "BarberStation", X = 2, Z = 0, R = 0 },
				{ Id = "F2", Item = "WaitingChair", X = 17, Z = 4, R = 1 },
				{ Id = "F5", Item = "WaitingChair", X = 12, Z = 4, R = 2 },
			})
			expect(#old == 6 and FurnitureMath.Find(old, "F5") ~= nil, "old save keeps its items")
			expect(FurnitureMath.Count(old, "ReceptionDesk") == 1 and FurnitureMath.Count(old, "ProductShelf") == 1 and FurnitureMath.Count(old, "FloorLamp") == 1, "fixtures added")
			for _, item in FurnitureConfig.Items do
				expect(item.Min >= 1 and item.Max >= item.Min, item.Id .. " limits")
				expect(if item.Buyable then item.Price > 0 else item.Min == 1 and item.Max == 1, item.Id .. " price or fixture")
				expect(not item.Buyable or table.find(FurnitureConfig.Catalog, item.Id) ~= nil, item.Id .. " buyable items are in the catalog")
				expect(FurnitureMath.Count(FurnitureConfig.DefaultLayout, item.Id) >= item.Min, item.Id .. " default meets the minimum")
			end
		end,
	},
	{
		name = "Furniture placement rejects overlaps, blocked areas, bad cells and junk saves",
		run = function()
			local layout = FurnitureMath.Sanitize({})
			local function try(item: string, x: any, z: any, r: any): (boolean, string?)
				return FurnitureMath.CanPlace(layout, { Id = "T", Item = item, X = x, Z = z, R = r })
			end
			expect(not try("WaitingChair", 3, 1, 0), "overlapping the station")
			expect(select(2, try("WaitingChair", 9, 12, 0)) == "FurnitureBlocked", "on the entrance")
			expect(select(2, try("WaitingChair", 18, 0, 0)) == "FurnitureOutOfBounds", "past the right wall")
			expect(select(2, try("WaitingChair", -1, 0, 0)) == "FurnitureOutOfBounds", "negative cell")
			expect(select(2, try("WaitingChair", 1.5, 0, 0)) == "FurnitureOutOfBounds", "half cell")
			expect(select(2, try("WaitingChair", 0 / 0, 0, 0)) == "FurnitureOutOfBounds", "NaN")
			expect(select(2, try("WaitingChair", 4, 8, 5)) == "FurnitureOutOfBounds", "bad rotation")
			expect(select(2, try("Sofa", 4, 8, 0)) == "UnknownFurniture", "unknown item")
			expect(try("WaitingChair", 8, 6, 0), "free spot in the middle")
			-- Turning swaps the footprint: a station on its side is 6 wide and 5 deep.
			local w, d = FurnitureMath.Footprint("BarberStation", 1)
			expect(w == 6 and d == 5, "rotated footprint")
			-- Snap centres the footprint on the pointer and clamps to the grid.
			local sx, sz = FurnitureMath.Snap("WaitingChair", 0, 17, -4)
			expect(sx == 17 and sz == 4, "snap to the default chair cell")
			local cx, cz = FurnitureMath.Snap("BarberStation", 0, 500, 500)
			expect(cx == FurnitureConfig.Columns - 5 and cz == FurnitureConfig.Rows - 6, "snap clamps")
			-- Junk saves: bad entries dropped, overlaps dropped, missing minimum -> default layout.
			local cleaned = FurnitureMath.Sanitize({
				{ Id = "F1", Item = "BarberStation", X = 2, Z = 0, R = 0 },
				{ Id = "F2", Item = "WaitingChair", X = 17, Z = 4, R = 1 },
				{ Id = "F3", Item = "WaitingChair", X = 17, Z = 4, R = 1 }, -- overlaps F2
				{ Id = "F4", Item = "Sofa", X = 8, Z = 6, R = 0 },
				"junk",
			})
			-- F1 and F2 survive, F3 / Sofa / junk are dropped, and the three fixtures come back at their defaults.
			expect(#cleaned == 5, "kept only the valid entries plus the fixtures")
			-- No station: the chair is kept and the default station comes back with the fixtures.
			local noStation = FurnitureMath.Sanitize({ { Id = "F2", Item = "WaitingChair", X = 17, Z = 4, R = 1 } })
			expect(#noStation == 5 and FurnitureMath.Count(noStation, "BarberStation") == 1, "no station -> station restored")
			expect(FurnitureMath.NextId(layout) == "F5", "next id")
			-- The default station covers cells 2..6 x 0..5: its middle is found, a free floor point is not.
			local hitStation = FurnitureMath.At(layout, -19 + 4 * 2 + 1, -14 + 3 * 2)
			expect(hitStation ~= nil and hitStation.Id == "F1", "point inside the station")
			expect(FurnitureMath.At(layout, -19 + 8 * 2 + 1, -14 + 6 * 2 + 1) == nil, "free floor point")
			expect(select(2, try("ReceptionDesk", 1, 1, 0)) ~= nil, "desk can't go on the station")
			expect(FurnitureMath.SellPrice("WaitingChair") == math.floor(FurnitureConfig.Items.WaitingChair.Price * FurnitureConfig.SellFraction), "sell price")
		end,
	},
}

function UnitTests.Run(): (number, number)
	local passed, failed = 0, 0
	for _, test in tests do
		local ok, err = pcall(test.run)
		if ok then
			passed += 1
			print("  PASS  " .. test.name)
		else
			failed += 1
			warn("  FAIL  " .. test.name .. " -> " .. tostring(err))
		end
	end
	print(string.format("[UnitTests] %d passed, %d failed", passed, failed))
	return passed, failed
end

return UnitTests
