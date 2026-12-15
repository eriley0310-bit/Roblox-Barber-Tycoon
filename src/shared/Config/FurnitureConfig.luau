--!strict
-- Build mode: the placeable furniture and the floor grid it snaps to.
-- Grid cells are 2x2 studs over the shop's inner floor. Cell (0, 0) is the back-left corner (shop-local
-- x = -19, z = -14); columns grow toward +X (right), rows toward +Z (the street). Rotation R is in quarter turns.

export type Item = {
	Id: string,
	Name: string,
	Icon: string, -- emoji until the game has art
	Desc: string,
	Price: number, -- 0 for fixtures that come with the shop
	Buyable: boolean, -- listed in the build-mode catalog; fixtures (Min = Max = 1) can only be moved
	Width: number, -- footprint in cells at R = 0 (X)
	Depth: number, -- footprint in cells at R = 0 (Z)
	Min: number, -- the shop always keeps at least this many (selling the last one is refused)
	Max: number,
}

-- A blocked floor area in shop-local studs: fixed fixtures and walkways nothing may be placed on.
export type Area = { Name: string, X1: number, Z1: number, X2: number, Z2: number }

export type Placement = { Id: string, Item: string, X: number, Z: number, R: number }

local items: { [string]: Item } = {
	BarberStation = table.freeze({
		Id = "BarberStation",
		Name = "Barber Station",
		Icon = "💈",
		Desc = "Chair, mirror and tool cart. Seats one more customer.",
		Price = 600,
		Buyable = true,
		Width = 5,
		Depth = 6,
		Min = 1,
		Max = 4,
	}),
	WaitingChair = table.freeze({
		Id = "WaitingChair",
		Name = "Waiting Chair",
		Icon = "🪑",
		Desc = "One more customer can wait in line.",
		Price = 90,
		Buyable = true,
		Width = 2,
		Depth = 2,
		Min = 1,
		Max = 8,
	}),
	-- Fixtures every shop has exactly one of: they can be moved and turned, not bought or sold.
	ReceptionDesk = table.freeze({
		Id = "ReceptionDesk",
		Name = "Welcome Desk",
		Icon = "🛎️",
		Desc = "Customers check in here. Its footprint includes the spot where they stand.",
		Price = 0,
		Buyable = false,
		Width = 5,
		Depth = 5,
		Min = 1,
		Max = 1,
	}),
	ProductShelf = table.freeze({
		Id = "ProductShelf",
		Name = "Grooming Products Shelf",
		Icon = "🧴",
		Desc = "Shelf of grooming products.",
		Price = 0,
		Buyable = false,
		Width = 3,
		Depth = 1,
		Min = 1,
		Max = 1,
	}),
	FloorLamp = table.freeze({
		Id = "FloorLamp",
		Name = "Floor Lamp",
		Icon = "💡",
		Desc = "Warm light for the waiting area.",
		Price = 0,
		Buyable = false,
		Width = 1,
		Depth = 1,
		Min = 1,
		Max = 1,
	}),
}

return table.freeze({
	Cell = 2,
	Origin = Vector3.new(-19, 0, -14), -- shop-local corner of cell (0, 0)
	Columns = 19,
	Rows = 14,
	SellFraction = 0.5, -- selling refunds this share of the price
	-- Order of the catalog in build mode.
	Catalog = table.freeze({ "BarberStation", "WaitingChair" }),
	Items = table.freeze(items),

	Blocked = table.freeze({
		-- The walkway from the door; the desk keeps its own customer spot inside its footprint.
		table.freeze({ Name = "Entrance", X1 = -5, Z1 = 2, X2 = 3, Z2 = 14 }),
		table.freeze({ Name = "Shop control", X1 = -9, Z1 = 10, X2 = -5, Z2 = 14 }),
		table.freeze({ Name = "Staff door", X1 = 6, Z1 = -14, X2 = 11, Z2 = -10 }),
		table.freeze({ Name = "Wash station", X1 = 12, Z1 = -14, X2 = 19, Z2 = -10 }),
		table.freeze({ Name = "Coat rack", X1 = -19, Z1 = 11, X2 = -16, Z2 = 14 }),
		table.freeze({ Name = "Plants", X1 = 16, Z1 = 8, X2 = 19, Z2 = 14 }),
	}) :: { Area },

	-- The starter shop: one station on the left, three waiting chairs along the right wall facing the room, the
	-- welcome desk right of the door, the products shelf on the left wall and the lamp by the chairs.
	DefaultLayout = table.freeze({
		table.freeze({ Id = "F1", Item = "BarberStation", X = 2, Z = 0, R = 0 }),
		table.freeze({ Id = "F2", Item = "WaitingChair", X = 17, Z = 4, R = 1 }),
		table.freeze({ Id = "F3", Item = "WaitingChair", X = 17, Z = 6, R = 1 }),
		table.freeze({ Id = "F4", Item = "WaitingChair", X = 17, Z = 8, R = 1 }),
		table.freeze({ Id = "D1", Item = "ReceptionDesk", X = 11, Z = 8, R = 0 }),
		table.freeze({ Id = "D2", Item = "ProductShelf", X = 0, Z = 7, R = 3 }),
		table.freeze({ Id = "D3", Item = "FloorLamp", X = 18, Z = 3, R = 0 }),
	}) :: { Placement },
})
