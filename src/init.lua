--!strict
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local IS_SERVER = RunService:IsServer()
local TIMEOUT = 10

local Networking = {}

local Events = {}
Events.__index = Events

local Functions = {}
Functions.__index = Functions

export type NetEvent = typeof(setmetatable({} :: { Name: string, Remote: RemoteEvent | UnreliableRemoteEvent }, Events))
export type NetFunction = typeof(setmetatable(
	{} :: { Name: string, Remote: RemoteFunction, Timeout: number },
	Functions
))

local cache: { [string]: any } = {}

local function getRemote(className: string, prefix: string, name: string): Instance
	local full = prefix .. "/" .. name
	if IS_SERVER then
		local r = script:FindFirstChild(full)
		if not r then
			r = Instance.new(className)
			r.Name = full
			r.Parent = script
		end
		return r
	else
		local r = script:WaitForChild(full, TIMEOUT)
		if not r then
			error("Failed to find " .. className .. ": " .. full, 3)
		end
		return r
	end
end

function Events:Connect(handler: (...any) -> (), validate: ((player: Player, ...any) -> boolean)?): RBXScriptConnection
	if IS_SERVER then
		if validate then
			return self.Remote.OnServerEvent:Connect(function(player: Player, ...)
				if validate(player, ...) then
					handler(player, ...)
				end
			end)
		end
		return self.Remote.OnServerEvent:Connect(handler)
	else
		return self.Remote.OnClientEvent:Connect(handler)
	end
end

function Events:Once(handler: (...any) -> ()): RBXScriptConnection
	if IS_SERVER then
		return self.Remote.OnServerEvent:Once(handler)
	else
		return self.Remote.OnClientEvent:Once(handler)
	end
end

function Events:Wait(): ...any
	if IS_SERVER then
		return self.Remote.OnServerEvent:Wait()
	else
		return self.Remote.OnClientEvent:Wait()
	end
end

function Events:Fire(...: any)
	assert(
		not IS_SERVER,
		"Fire is client only,. use FireClient/FireAll on the server. how could you even mess this up this badly?"
	)
	self.Remote:FireServer(...)
end

function Events:FireClient(player: Player, ...: any)
	assert(IS_SERVER, "FireClient is server only.")
	self.Remote:FireClient(player, ...)
end

function Events:FireAll(...: any)
	assert(IS_SERVER, "FireAll is server only.")
	self.Remote:FireAllClients(...)
end

function Events:FireExcept(except: Player, ...: any)
	assert(IS_SERVER, "FireExcept is server only.")
	for _, plr in Players:GetPlayers() do
		if plr ~= except then
			self.Remote:FireClient(plr, ...)
		end
	end
end

function Events:Destroy()
	cache[self.Remote.Name] = nil
	self.Remote:Destroy()
end

local function makeEvent(className: string, prefix: string, name: string): NetEvent
	local key = prefix .. "/" .. name
	local existing = cache[key]
	if existing then
		return existing
	end
	local obj = setmetatable({ Name = name, Remote = getRemote(className, prefix, name) :: any }, Events)
	cache[key] = obj
	return obj
end

function Networking:RemoteEvent(name: string): NetEvent
	return makeEvent("RemoteEvent", "r", name)
end

function Networking:UnreliableRemoteEvent(name: string): NetEvent
	return makeEvent("UnreliableRemoteEvent", "u", name)
end

function Functions:Handle(handler: (player: Player, ...any) -> ...any)
	assert(IS_SERVER, "Handle is server only.")
	self.Remote.OnServerInvoke = handler
end

function Functions:Invoke(...: any): ...any
	assert(not IS_SERVER, "Invoke is client only.")

	local remote = self.Remote
	local args = table.pack(...)
	local caller = coroutine.running()
	local finished = false

	task.delay(self.Timeout, function()
		if finished then
			return
		end
		finished = true
		task.spawn(caller, nil)
	end)

	task.spawn(function()
		local res = table.pack(pcall(remote.InvokeServer, remote, table.unpack(args, 1, args.n)))
		if finished then
			return
		end
		finished = true
		task.spawn(caller, res)
	end)

	local res = coroutine.yield()
	if res == nil then
		error("Invoke timed out: " .. self.Name, 2)
	end
	if not res[1] then
		error(res[2], 2)
	end
	return table.unpack(res, 2, res.n)
end

function Functions:Destroy()
	cache[self.Remote.Name] = nil
	self.Remote:Destroy()
end

function Networking:RemoteFunction(name: string): NetFunction
	local key = "f/" .. name
	local existing = cache[key]
	if existing then
		return existing
	end
	local obj = setmetatable({
		Name = name,
		Remote = getRemote("RemoteFunction", "f", name) :: any,
		Timeout = TIMEOUT,
	}, Functions)
	cache[key] = obj
	return obj
end

function Networking:Clean()
	assert(IS_SERVER, "Clean is server-only.")
	table.clear(cache)
	script:ClearAllChildren()
end

return Networking
