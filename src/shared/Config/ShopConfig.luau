--!strict
-- Physical layout + starting loadout. Local coordinates are relative to the shop centre;
-- +Z is the street-facing front, -Z the back wall.

return table.freeze({
	PlotCount = 8, -- max simultaneous shop owners per server (set Players.MaxPlayers <= this)
	PlotSize = Vector3.new(64, 0.4, 70),
	StreetDepth = 28, -- ring road width; the town layout itself lives in WorldConfig.Ring

	Shop = table.freeze({
		Size = Vector3.new(40, 14, 30), -- width (X), wall height (Y), depth (Z)
		CenterOffset = Vector3.new(0, 0, -5), -- relative to plot centre
		WallThickness = 1,
		DoorWidth = 8,
		DoorHeight = 10,
		FloorThickness = 0.2,
	}),

	-- Phase 1 ships one station; Phase 3 (expansions) appends more entries.
	Stations = table.freeze({
		table.freeze({ Id = "Station1", X = -10 }),
	}),
	WaitingSeatX = 17,
	WaitingSeatZ = table.freeze({ -4, 0, 4 }),

	-- Navigation anchors for NPCs, in shop-local studs (Y is ignored; markers sit on the floor).
	-- SidewalkPoints are on the public sidewalk in front of the plot, where customers appear and leave.
	Markers = table.freeze({
		EntranceOutside = Vector3.new(0, 0, 19),
		EntranceInside = Vector3.new(0, 0, 10.5),
		ReceptionSpot = Vector3.new(6, 0, 4.5), -- in front of the reception desk, facing it (+Z)
		SidewalkPoints = table.freeze({ Vector3.new(-24, 0, 43), Vector3.new(24, 0, 43) }),
	}),

	StartingEquipment = table.freeze({
		"chair_basic",
		"mirror_basic",
		"workstation_basic",
		"clippers_basic",
	}),

	Colors = table.freeze({
		Ground = Color3.fromRGB(96, 140, 86),
		Street = Color3.fromRGB(58, 58, 62),
		PlotBase = Color3.fromRGB(150, 150, 156),
		Floor = Color3.fromRGB(150, 112, 74),
		Wall = Color3.fromRGB(226, 218, 204),
		AccentWall = Color3.fromRGB(70, 74, 86),
		Counter = Color3.fromRGB(92, 64, 44),
		Chair = Color3.fromRGB(150, 40, 40),
		ChairBase = Color3.fromRGB(40, 40, 44),
		Mirror = Color3.fromRGB(190, 220, 235),
		Bench = Color3.fromRGB(60, 80, 110),
		Podium = Color3.fromRGB(40, 40, 46),
		Sign = Color3.fromRGB(28, 28, 32),
		SignText = Color3.fromRGB(212, 175, 90),
	}),
})
