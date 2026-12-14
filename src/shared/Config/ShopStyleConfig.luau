--!strict
-- Look of the generated barbershop: palette, fonts and light budget. Geometry lives in
-- server/Builders (ShopBuilder + ShopProps); gameplay anchors stay in ShopConfig.
-- Fonts are Enum.Font names (strings) so a missing font falls back safely instead of erroring.

return table.freeze({
	Palette = table.freeze({
		-- Facade
		Brick = Color3.fromRGB(150, 70, 56),
		BrickDark = Color3.fromRGB(112, 50, 42),
		Stone = Color3.fromRGB(226, 218, 200),
		Metal = Color3.fromRGB(36, 38, 44),
		Chrome = Color3.fromRGB(205, 208, 214),
		Gold = Color3.fromRGB(212, 175, 90),
		Glass = Color3.fromRGB(165, 200, 215),
		Mirror = Color3.fromRGB(200, 222, 232),
		AwningA = Color3.fromRGB(170, 36, 44),
		AwningB = Color3.fromRGB(242, 238, 228),
		Roof = Color3.fromRGB(72, 74, 80),
		SignBoard = Color3.fromRGB(26, 28, 34),
		Dumpster = Color3.fromRGB(46, 92, 64),

		-- Interior
		Plaster = Color3.fromRGB(234, 228, 214),
		Accent = Color3.fromRGB(36, 50, 74),
		Ceiling = Color3.fromRGB(242, 240, 234),
		Wood = Color3.fromRGB(98, 66, 44),
		WoodDark = Color3.fromRGB(62, 40, 28),
		FloorLight = Color3.fromRGB(232, 228, 220),
		FloorDark = Color3.fromRGB(34, 34, 38),
		Marble = Color3.fromRGB(238, 236, 230),
		Leather = Color3.fromRGB(128, 28, 32),
		LeatherDark = Color3.fromRGB(36, 32, 32),
		Fabric = Color3.fromRGB(58, 78, 104),
		Rug = Color3.fromRGB(110, 36, 40),
		Towel = Color3.fromRGB(245, 245, 240),
		Chalk = Color3.fromRGB(38, 46, 42),
		Screen = Color3.fromRGB(70, 140, 220),

		-- Plants
		Plant = Color3.fromRGB(64, 124, 66),
		PlantDark = Color3.fromRGB(42, 92, 50),
		Pot = Color3.fromRGB(176, 96, 64),
		PotDark = Color3.fromRGB(46, 46, 52),
		Soil = Color3.fromRGB(70, 50, 36),

		-- Light / signage
		WarmLight = Color3.fromRGB(255, 214, 160),
		Neon = Color3.fromRGB(255, 96, 96),
		PoleRed = Color3.fromRGB(200, 30, 40),
		PoleBlue = Color3.fromRGB(30, 60, 160),
		PoleWhite = Color3.fromRGB(245, 245, 245),
	}),

	-- Colours for grooming products on shelves and counters.
	Products = table.freeze({
		Color3.fromRGB(180, 60, 50),
		Color3.fromRGB(60, 90, 140),
		Color3.fromRGB(220, 180, 80),
		Color3.fromRGB(40, 40, 44),
		Color3.fromRGB(90, 140, 90),
		Color3.fromRGB(230, 230, 225),
	}),

	Fonts = table.freeze({
		Sign = "Oswald",
		Script = "Fondamento",
		Serif = "Merriweather",
		Body = "GothamBold",
		Chalk = "PermanentMarker",
	}),

	Floor = table.freeze({
		TileSize = 2.5, -- checkerboard tiles (only the dark ones are parts)
	}),

	-- Every light is shadowless to keep 8 shops affordable on mobile.
	Lights = table.freeze({
		Shadows = false,
		InteriorRange = 18,
		InteriorBrightness = 1.2,
	}),
})
