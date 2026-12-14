--!strict
-- Minimal signal. Handlers run in their own thread so one failing handler cannot break others.

local Signal = {}
Signal.__index = Signal

export type Signal = typeof(setmetatable(
	{} :: { _handlers: { [number]: (...any) -> () }, _nextId: number },
	Signal
))

function Signal.new(): Signal
	return setmetatable({ _handlers = {}, _nextId = 0 }, Signal)
end

-- Returns a disconnect function.
function Signal.Connect(self: Signal, handler: (...any) -> ()): () -> ()
	self._nextId += 1
	local id = self._nextId
	self._handlers[id] = handler
	return function()
		self._handlers[id] = nil
	end
end

function Signal.Fire(self: Signal, ...: any)
	for _, handler in self._handlers do
		task.spawn(handler, ...)
	end
end

function Signal.DisconnectAll(self: Signal)
	table.clear(self._handlers)
end

return Signal
