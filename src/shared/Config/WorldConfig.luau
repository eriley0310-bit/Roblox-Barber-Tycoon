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

	Forest = table.freeze({
		Rows = 3,
		StartZ = -48, -- first row, just behind the plots
		RowGap = 20,
		Spacing = 15,
		SideMargin = 260, -- how far past the row of plots the forest extends
		PineChance = 0.35,
	}),

	Hills = table.freeze({
		Count = 16,
		MinDiameter = 170,
		MaxDiameter = 330,
		MinZ = -380,
		MaxZ = -300,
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
	}),

	-- Fictional neighbouring businesses (no real brands).
	NeighborNames = table.freeze({
		"Maple Bakery",
		"Daily Grind Cafe",
		"Page Turner Books",
		"Green Thumb Flowers",
		"Sunny Side Diner",
		"Little Gadget Repair",
		"Cozy Paws Pet Shop",
		"Corner Scoop Ice Cream",
	}),

	WelcomeText = "Welcome to Barber's Row!",
})
