--!strict
-- Trove.luau
-- Biblioteca padrão de gerenciamento e limpeza de ciclo de vida (inspirada em Sleitnick/Trove).
-- Garante zero memory leaks ao destruir personagens, UIs, conexões, threads e efeitos VFX.

local RunService = game:GetService("RunService")

export type CleanupItem = Instance | RBXScriptConnection | thread | () -> () | { Destroy: (any) -> () } | { Disconnect: (any) -> () } | { Clean: (any) -> () }

export type Trove = {
	Add: <T>(self: Trove, object: T, cleanupMethod: string?) -> T,
	Clone: <T>(self: Trove, instance: T & Instance) -> T,
	Connect: (self: Trove, signal: RBXScriptSignal, fn: (...any) -> ()) -> RBXScriptConnection,
	BindToRenderStep: (self: Trove, name: string, priority: number, fn: (dt: number) -> ()) -> (),
	AttachToInstance: (self: Trove, instance: Instance) -> RBXScriptConnection,
	Extend: (self: Trove) -> Trove,
	Remove: (self: Trove, object: any) -> boolean,
	Clean: (self: Trove) -> (),
	Destroy: (self: Trove) -> (),
}

type Entry = {
	obj: any,
	method: string?,
}

local TroveModule = {}
local TroveMT = {}
TroveMT.__index = TroveMT

local function cleanupEntry(entry: Entry)
	local obj = entry.obj
	local method = entry.method

	if method == "RenderStep" and typeof(obj) == "string" then
		pcall(RunService.UnbindFromRenderStep, RunService, obj)
		return
	end

	local t = typeof(obj)
	if t == "RBXScriptConnection" then
		(obj :: RBXScriptConnection):Disconnect()
	elseif t == "Instance" then
		(obj :: Instance):Destroy()
	elseif t == "function" then
		pcall(obj)
	elseif t == "thread" then
		if coroutine.running() ~= obj then
			pcall(task.cancel, obj)
		end
	elseif t == "table" then
		if method and typeof(obj[method]) == "function" then
			pcall(obj[method], obj)
		elseif typeof(obj.Destroy) == "function" then
			pcall(obj.Destroy, obj)
		elseif typeof(obj.Disconnect) == "function" then
			pcall(obj.Disconnect, obj)
		elseif typeof(obj.Clean) == "function" then
			pcall(obj.Clean, obj)
		end
	end
end

function TroveModule.new(): Trove
	local self = setmetatable({
		_entries = {} :: { Entry },
		_cleaning = false,
	}, TroveMT)
	return (self :: any) :: Trove
end

function TroveMT:Add(object: any, cleanupMethod: string?): any
	if self._cleaning then
		cleanupEntry({ obj = object, method = cleanupMethod })
		return object
	end
	table.insert(self._entries, { obj = object, method = cleanupMethod })
	return object
end

function TroveMT:Clone(instance: Instance): Instance
	return self:Add(instance:Clone())
end

function TroveMT:Connect(signal: RBXScriptSignal, fn: (...any) -> ()): RBXScriptConnection
	return self:Add(signal:Connect(fn))
end

function TroveMT:BindToRenderStep(name: string, priority: number, fn: (dt: number) -> ())
	RunService:BindToRenderStep(name, priority, fn)
	self:Add(name, "RenderStep")
end

function TroveMT:AttachToInstance(instance: Instance): RBXScriptConnection
	return self:Connect(instance.Destroying, function()
		self:Destroy()
	end)
end

function TroveMT:Extend(): Trove
	return self:Add(TroveModule.new())
end

function TroveMT:Remove(object: any): boolean
	for i = #self._entries, 1, -1 do
		if self._entries[i].obj == object then
			local entry = table.remove(self._entries, i)
			if entry then
				cleanupEntry(entry)
			end
			return true
		end
	end
	return false
end

function TroveMT:Clean()
	if self._cleaning then
		return
	end
	self._cleaning = true
	for i = #self._entries, 1, -1 do
		cleanupEntry(self._entries[i])
	end
	table.clear(self._entries)
	self._cleaning = false
end

function TroveMT:Destroy()
	self:Clean()
end

return TroveModule
