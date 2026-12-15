--!strict
-- Maps server error codes to player-facing text. Servers return codes, never prose.

local messages: { [string]: string } = {
	NotLoaded = "Your data is still loading. Please wait a moment.",
	ShopNotReady = "Your shop isn't ready yet.",
	RateLimited = "Slow down a little!",
	InsufficientFunds = "You don't have enough cash for that.",
	NotOwner = "Only the shop owner can do that.",
	NoCustomer = "There's no customer waiting in this chair.",
	StationBusy = "Someone is already working at this station.",
	AlreadyCutting = "Finish your current haircut first.",
	TooFar = "Move closer to the station.",
	SessionInvalid = "That haircut is no longer active.",
	UnknownEquipment = "That equipment isn't sold here.",
	EquipmentMaxed = "That tool is already at the top level.",
	UnknownFurniture = "That furniture isn't sold here.",
	FurnitureShopBusy = "Close your shop and let your customers leave before rearranging.",
	FurnitureBlocked = "Something is already there.",
	FurnitureOutOfBounds = "That doesn't fit inside your shop.",
	FurnitureLimit = "You already have the most of those your shop can hold.",
	FurnitureLastOne = "Your shop needs at least one of those.",
	DuplicatePayment = "That purchase already went through.",
	InvalidRequest = "That request isn't valid.",
	Unknown = "Something went wrong. Please try again.",
}

return table.freeze({
	Get = function(code: string?): string
		if code and messages[code] then
			return messages[code]
		end
		return messages.Unknown
	end,
})
