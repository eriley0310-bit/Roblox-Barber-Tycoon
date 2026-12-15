--!strict
-- Per-remote rate limits: at most Max calls per Window seconds, per player.

return table.freeze({
	RateLimits = table.freeze({
		GetState = table.freeze({ Max = 10, Window = 10 }),
		ToggleShop = table.freeze({ Max = 6, Window = 5 }),
		ToggleShopPrompt = table.freeze({ Max = 6, Window = 5 }),
		HaircutAction = table.freeze({ Max = 25, Window = 3 }),
		StationPrompt = table.freeze({ Max = 4, Window = 2 }),
		GreetPrompt = table.freeze({ Max = 6, Window = 3 }),
		GetEquipment = table.freeze({ Max = 10, Window = 10 }),
		BuyEquipment = table.freeze({ Max = 6, Window = 5 }),
		GetFurniture = table.freeze({ Max = 10, Window = 10 }),
		EditFurniture = table.freeze({ Max = 8, Window = 5 }),
	}),
})
