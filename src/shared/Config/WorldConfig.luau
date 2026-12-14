--!strict
-- Scenery tuning. Everything here is cosmetic; lower Forest.Rows / Hills.Count for weaker devices.

return table.freeze({
	Seed = 20260101, -- fixed seed => identical scenery every server

	Lighting = table.freeze({
		ClockTime = 15.5, -- warm late-afternoon light
		Brightness = 2.4,
		ExposureCompensation = 0.1,
		Ambient = Color3.fromRGB(110, 115, 125),
		OutdoorAmbient = Color3.fromRGB(135, 140, 150),
		ColorShiftTop = Color3.fromRGB(255, 236, 200),
	}),

	-- Optional custom skybox ("background image"). Leave all blank to use Roblox's default sky.
	-- Fill with YOUR OWN uploaded Image asset ids, e.g. "rbxassetid://1234567890". Never guess ids.
	Sky = table.freeze({
		Bk = "",
		Dn = "",
		Ft = "",
		Lf = "",
		Rt = "",
		Up = "",
	}),

	-- Town layout: ShopConfig.PlotCount plots evenly spaced on a circle, fronts facing the centre. Inward from
	-- the plots run the outer sidewalk, the ring road, the inner sidewalk and then the central plaza.
	-- PlotService and WorldService read this; shop and customer code only ever work in plot-local space.
	Ring = table.freeze({
		PlotRadius = 140, -- town centre -> plot centre (keep >= ~125 so neighbouring plots never touch)
		SidewalkWidth = 6, -- outer (plot side) and inner (plaza side) sidewalks
		Segments = 72, -- straight pieces approximating the curved outer sidewalk and lane lines
		LaneDashSpacing = 16,
	}),

	-- Central plaza: paths, benches, trees and equipment shop buildings (scenery only for now).
	Plaza = table.freeze({
		PathWidth = 8,
		PathCount = 4, -- straight paths from the inner sidewalk to the centre
		InnerRingRadius = 20, -- circular path around the centre monument
		ShopRadius = 42, -- town centre -> each shop building's centre (shops sit between the paths)
		ShopSize = Vector3.new(24, 15, 16), -- width, height, depth
		TreeRadius = 58,
	}),

	-- Fictional barber-equipment stores in the plaza (no real brands). Buildings only; no buying code yet.
	EquipmentShops = table.freeze({
		"Clipper Depot",
		"Chair & Mirror Co.",
		"Sharp Shears Supply",
		"Fade Lab Tools",
	}),

	Forest = table.freeze({
		Rows = 3,
		StartGap = 14, -- first row's distance behind the plots' back edge
		RowGap = 20,
		Spacing = 15,
		PineChance = 0.35,
	}),

	Hills = table.freeze({
		Count = 22,
		MinDiameter = 170,
		MaxDiameter = 330,
		MinRadius = 400, -- distance from the town centre (clear of the forest ring)
		MaxRadius = 480,
	}),

	Palette = table.freeze({
		Trunk = Color3.fromRGB(110, 78, 52),
		Leaves = table.freeze({
			Color3.fromRGB(86, 150, 72),
			Color3.fromRGB(104, 168, 80),
			Color3.fromRGB(70, 132, 66),
			Color3.fromRGB(128, 178, 84),
		}),
		Pine = table.freeze({
			Color3.fromRGB(52, 104, 70),
			Color3.fromRGB(44, 92, 62),
		}),
		HillNear = Color3.fromRGB(88, 142, 90),
		HillFar = Color3.fromRGB(128, 160, 176),
		Flowers = table.freeze({
			Color3.fromRGB(235, 90, 110),
			Color3.fromRGB(250, 205, 80),
			Color3.fromRGB(245, 245, 245),
			Color3.fromRGB(170, 120, 220),
			Color3.fromRGB(255, 150, 70),
		}),
		Soil = Color3.fromRGB(80, 58, 42),
		Hedge = Color3.fromRGB(60, 118, 62),
		Sidewalk = Color3.fromRGB(196, 194, 190),
		LaneLine = Color3.fromRGB(245, 235, 190),
		LampPole = Color3.fromRGB(45, 48, 54),
		LampLight = Color3.fromRGB(255, 226, 160),
		Storefronts = table.freeze({
			Color3.fromRGB(238, 214, 190),
			Color3.fromRGB(190, 214, 226),
			Color3.fromRGB(226, 196, 196),
			Color3.fromRGB(205, 224, 196),
			Color3.fromRGB(236, 228, 178),
		}),
		Awnings = table.freeze({
			Color3.fromRGB(190, 70, 70),
			Color3.fromRGB(60, 110, 160),
			Color3.fromRGB(70, 140, 90),
			Color3.fromRGB(210, 150, 60),
		}),
		Window = Color3.fromRGB(170, 205, 225),
		Door = Color3.fromRGB(86, 60, 44),
		SignBoard = Color3.fromRGB(34, 34, 40),
		SignText = Color3.fromRGB(212, 175, 90),
		Plaza = Color3.fromRGB(214, 200, 176),
		Path = Color3.fromRGB(176, 150, 120),
		BenchWood = Color3.fromRGB(150, 104, 64),
		Water = Color3.fromRGB(90, 160, 200),
	}),

	WelcomeText = "Welcome to Barber's Circle!",
})
