--!strict
-- Single source of truth for every RemoteEvent / RemoteFunction name.
-- Network.Init() (server) creates them; Network.Event/Function resolve them on both sides.

return table.freeze({
	Events = table.freeze({
		StateUpdated = "StateUpdated", -- server -> client: HUD snapshot
		Notify = "Notify", -- server -> client: toast message (text, kind)
		HaircutStarted = "HaircutStarted", -- server -> client: (sessionId, payload) minigame begins
		HaircutUpdate = "HaircutUpdate", -- server -> client: (sessionId, update) stage/section progress
		HaircutEnded = "HaircutEnded", -- server -> client: (sessionId, result) finished or cancelled
		HaircutAction = "HaircutAction", -- client -> server: (sessionId, action, value) tool pick / hit / skip / cancel
		TutorialUpdated = "TutorialUpdated", -- server -> client: (tutorialState) current step or nil
	}),
	Functions = table.freeze({
		GetState = "GetState", -- client -> server: request HUD snapshot
		ToggleShop = "ToggleShop", -- client -> server: open/close the caller's own shop
		GetTutorial = "GetTutorial", -- client -> server: current tutorial step (or nil)
		GetEquipment = "GetEquipment", -- client -> server: level of every tool
		BuyEquipment = "BuyEquipment", -- client -> server: (toolId) buy that tool's next level
		GetFurniture = "GetFurniture", -- client -> server: the caller's furniture layout
		EditFurniture = "EditFurniture", -- client -> server: (action, args) Buy / Move / Sell one item
	}),
})
