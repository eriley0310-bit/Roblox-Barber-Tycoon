--!strict
-- NPC movement: PathfindingService with a bounded number of recomputes, then a direct walk, then a
-- final snap to the target so an NPC can never stay stuck forever. Every wait checks isCancelled.

local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CustomerConfig = require(ReplicatedStorage.Shared.Config.CustomerConfig)

local NpcMover = {}

local movement = CustomerConfig.Movement
local POLL = 0.1

local AGENT_PARAMS = {
	AgentRadius = movement.AgentRadius,
	AgentHeight = movement.AgentHeight,
	AgentCanJump = false,
	AgentCanClimb = false,
	WaypointSpacing = 4,
}

local function horizontalDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Walks straight to `target`. True once within `arrive` studs; false on timeout, stuck or cancel.
local function walkTo(humanoid: Humanoid, root: BasePart, target: Vector3, arrive: number, isCancelled: () -> boolean): boolean
	local distance = horizontalDistance(root.Position, target)
	local speed = math.max(humanoid.WalkSpeed, 1)
	local deadline = os.clock() + distance / speed + movement.WaypointTimeoutPadding
	local lastProgressAt = os.clock()
	local best = distance

	humanoid:MoveTo(target)
	while true do
		if isCancelled() then
			return false
		end
		local now = os.clock()
		local current = horizontalDistance(root.Position, target)
		if current <= arrive then
			return true
		end
		if current < best - 0.25 then
			best = current
			lastProgressAt = now
		end
		if now > deadline or now - lastProgressAt > movement.StuckSeconds then
			return false
		end
		-- Humanoid:MoveTo times out after 8 s on its own; re-issue it on long legs.
		humanoid:MoveTo(target)
		task.wait(POLL)
	end
end

local function followPath(humanoid: Humanoid, root: BasePart, target: Vector3, isCancelled: () -> boolean): boolean
	local path = PathfindingService:CreatePath(AGENT_PARAMS)
	local ok = pcall(function()
		path:ComputeAsync(root.Position, target)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		return false
	end

	local waypoints = path:GetWaypoints()
	local currentIndex = 1
	local blocked = false
	local connection = path.Blocked:Connect(function(blockedIndex: number)
		if blockedIndex >= currentIndex then
			blocked = true
		end
	end)

	local success = true
	for index = 2, #waypoints do
		currentIndex = index
		if blocked or isCancelled() then
			success = false
			break
		end
		local isLast = index == #waypoints
		if not walkTo(humanoid, root, waypoints[index].Position, if isLast then movement.ArriveDistance else 2, isCancelled) then
			success = false
			break
		end
	end
	connection:Disconnect()
	return success
end

-- Moves the NPC to `target` (a floor position). Returns false only when cancelled.
-- Fallbacks: recompute the path, walk directly, then snap to the target (logged).
function NpcMover.MoveTo(humanoid: Humanoid, root: BasePart, target: Vector3, isCancelled: () -> boolean): boolean
	local model = root:FindFirstAncestorOfClass("Model")
	-- Debug trail, visible in the Properties panel while playtesting.
	local function phase(name: string)
		if model then
			model:SetAttribute("MovePhase", name)
		end
	end
	if horizontalDistance(root.Position, target) <= movement.ArriveDistance then
		phase("arrived")
		return true
	end
	for attempt = 0, movement.PathRetries do
		if isCancelled() then
			phase("cancelled")
			return false
		end
		phase("path " .. attempt)
		if followPath(humanoid, root, target, isCancelled) then
			phase("arrived")
			return true
		end
		if horizontalDistance(root.Position, target) <= movement.ArriveDistance then
			phase("arrived")
			return true
		end
	end
	if isCancelled() then
		phase("cancelled")
		return false
	end
	phase("direct")
	if walkTo(humanoid, root, target, movement.ArriveDistance, isCancelled) then
		phase("arrived")
		return true
	end
	if isCancelled() then
		phase("cancelled")
		return false
	end
	phase("snapped")
	warn(string.format("[NpcMover] %s could not reach %s; snapped there", if model then model.Name else "?", tostring(target)))
	if model then
		model:PivotTo(CFrame.new(target + Vector3.new(0, movement.StandingRootHeight, 0)) * root.CFrame.Rotation)
	end
	return true
end

-- Turns the NPC to face a world point (horizontal only).
function NpcMover.Face(root: BasePart, point: Vector3)
	local position = root.Position
	local look = Vector3.new(point.X, position.Y, point.Z)
	if (look - position).Magnitude > 0.05 then
		local model = root:FindFirstAncestorOfClass("Model")
		if model then
			model:PivotTo(CFrame.lookAt(position, look))
		end
	end
end

return NpcMover
