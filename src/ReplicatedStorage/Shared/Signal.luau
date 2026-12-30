--!strict
-- Signal.luau
-- Implementação leve e de alta performance de Signal puro em Luau com reuso de threads.
-- Evita o overhead de BindableEvents para comunicação intra-cliente / intra-servidor.

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
	Destroy: (self: Connection) -> (),
}

export type Signal<T...> = {
	Connect: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Once: (self: Signal<T...>, fn: (T...) -> ()) -> Connection,
	Wait: (self: Signal<T...>) -> T...,
	Fire: (self: Signal<T...>, T...) -> (),
	DisconnectAll: (self: Signal<T...>) -> (),
	Destroy: (self: Signal<T...>) -> (),
}

local freeRunnerThread: thread? = nil

local function acquireRunnerThreadAndCallEventHandler(fn: (...any) -> (), ...: any)
	local acquired = freeRunnerThread
	freeRunnerThread = nil
	fn(...)
	freeRunnerThread = acquired
end

local function runEventHandlerInFreeThread(...: any)
	acquireRunnerThreadAndCallEventHandler(...)
	while true do
		acquireRunnerThreadAndCallEventHandler(coroutine.yield())
	end
end

local ConnectionMT = {}
ConnectionMT.__index = ConnectionMT

function ConnectionMT:Disconnect()
	if not self.Connected then
		return
	end
	self.Connected = false
	local sig = self._signal
	if sig and sig._head == self then
		sig._head = self._next
	elseif sig then
		local prev = sig._head
		while prev and prev._next ~= self do
			prev = prev._next
		end
		if prev then
			prev._next = self._next
		end
	end
	self._signal = nil
	self._next = nil
	self._fn = nil
end

ConnectionMT.Destroy = ConnectionMT.Disconnect

local SignalModule = {}
local SignalMT = {}
SignalMT.__index = SignalMT

function SignalModule.new<T...>(): Signal<T...>
	return (setmetatable({
		_head = nil :: any,
	}, SignalMT) :: any) :: Signal<T...>
end

function SignalMT:Connect(fn: (...any) -> ()): Connection
	local conn = setmetatable({
		Connected = true,
		_signal = self,
		_fn = fn,
		_next = self._head,
	}, ConnectionMT)
	self._head = conn
	return (conn :: any) :: Connection
end

function SignalMT:Once(fn: (...any) -> ()): Connection
	local conn: Connection
	conn = self:Connect(function(...: any)
		conn:Disconnect()
		fn(...)
	end)
	return conn
end

function SignalMT:Wait(): ...any
	local waitingThread = coroutine.running()
	local conn: Connection
	conn = self:Connect(function(...: any)
		conn:Disconnect()
		task.spawn(waitingThread, ...)
	end)
	return coroutine.yield()
end

function SignalMT:Fire(...: any)
	local item = self._head
	while item do
		if item.Connected and item._fn then
			if not freeRunnerThread then
				freeRunnerThread = coroutine.create(runEventHandlerInFreeThread)
			end
			task.spawn(freeRunnerThread :: thread, item._fn, ...)
		end
		item = item._next
	end
end

function SignalMT:DisconnectAll()
	local item = self._head
	while item do
		item.Connected = false
		item._signal = nil
		item._fn = nil
		local nextItem = item._next
		item._next = nil
		item = nextItem
	end
	self._head = nil
end

SignalMT.Destroy = SignalMT.DisconnectAll

return SignalModule
