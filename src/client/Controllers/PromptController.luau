--!strict
-- Hides other owners' interaction prompts. Prompts tagged "OwnerOnlyPrompt" carry an OwnerUserId
-- attribute; for every other player this client disables them locally (MaxActivationDistance = 0).
-- This is presentation only: the server re-checks ownership on every trigger.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")

local PromptController = {}

local TAG = "OwnerOnlyPrompt"
local localUserId = Players.LocalPlayer.UserId

local function apply(instance: Instance)
	if not instance:IsA("ProximityPrompt") then
		return
	end
	local prompt = instance
	local function refresh()
		local owner = prompt:GetAttribute("OwnerUserId")
		if owner ~= nil and owner ~= localUserId then
			if prompt:GetAttribute("OriginalDistance") == nil and prompt.MaxActivationDistance > 0 then
				prompt:SetAttribute("OriginalDistance", prompt.MaxActivationDistance)
			end
			prompt.MaxActivationDistance = 0
		end
	end
	refresh()
	prompt:GetAttributeChangedSignal("OwnerUserId"):Connect(refresh)
	-- The server may re-set the distance when it updates the prompt; keep it hidden.
	prompt:GetPropertyChangedSignal("MaxActivationDistance"):Connect(function()
		local owner = prompt:GetAttribute("OwnerUserId")
		if owner ~= nil and owner ~= localUserId and prompt.MaxActivationDistance ~= 0 then
			prompt.MaxActivationDistance = 0
		end
	end)
end

function PromptController.Start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(apply)
	for _, instance in CollectionService:GetTagged(TAG) do
		apply(instance)
	end
end

return PromptController
