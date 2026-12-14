--!strict
-- Thin helper over the Input Action System (InputContext / InputAction / InputBinding).
-- One InputAction per gameplay action with one binding per device key, so a single handler serves
-- keyboard, gamepad and (via on-screen buttons wired separately) touch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local InputActions = {}

local FOLDER_NAME = "ClientInputs"

local function folder(): Folder
	local existing = ReplicatedStorage:FindFirstChild(FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	-- Created by this client only; contexts made here never replicate to anyone else.
	local created = Instance.new("Folder")
	created.Name = FOLDER_NAME
	created.Parent = ReplicatedStorage
	return created
end

-- priority: higher wins. sink: consume bound keys so lower contexts (e.g. character jump) don't see them.
function InputActions.Context(name: string, priority: number, sink: boolean, enabled: boolean): InputContext
	local context = Instance.new("InputContext")
	context.Name = name
	context.Priority = priority
	context.Sink = sink
	context.Enabled = enabled
	context.Parent = folder()
	return context
end

-- Adds a Bool action with one binding per KeyCode.
function InputActions.Bool(context: InputContext, name: string, keyCodes: { Enum.KeyCode }): InputAction
	local action = Instance.new("InputAction")
	action.Name = name
	action.Type = Enum.InputActionType.Bool
	for index, keyCode in keyCodes do
		local binding = Instance.new("InputBinding")
		binding.Name = "Binding" .. index
		binding.KeyCode = keyCode
		binding.Parent = action
	end
	action.Parent = context
	return action
end

return InputActions
