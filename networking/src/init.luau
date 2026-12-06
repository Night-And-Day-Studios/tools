--!strict
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local IS_SERVER = RunService:IsServer()
local TIMEOUT = 10

--[=[
	@class Networking

	Networking is a small wrapper for remote events, unreliables, and remote functions!

	```lua
	local Networking = require(ReplicatedStorage.Packages.Networking)

	-- Server
	local hello = Networking:RemoteEvent("hello")
	hello:Connect(function(player, message)
		print(player.Name, "says", message)
	end)

	-- Client
	Networking:RemoteEvent("hello"):Fire("hi!")
	```
]=]
local Networking = {}

--[=[
	@class Events

	A named RemoteEvent or UnreliableRemoteEvent. Created with
	[Networking:RemoteEvent] or [Networking:UnreliableRemoteEvent].
]=]
local Events = {}
Events.__index = Events

--[=[
	@class Functions

	A named RemoteFunction with a built-in timeout. Created with
	[Networking:RemoteFunction].
]=]
local Functions = {}
Functions.__index = Functions

--[=[
	@type NetEvent Events
	@within Networking

	An event object returned by [Networking:RemoteEvent] and
	[Networking:UnreliableRemoteEvent].
]=]
export type NetEvent = typeof(setmetatable({} :: { Name: string, Remote: RemoteEvent | UnreliableRemoteEvent }, Events))

--[=[
	@type NetFunction Functions
	@within Networking

	A function object returned by [Networking:RemoteFunction].
]=]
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

--[=[
	Listens for the event. On the server the handler receives the sending
	player first, on the client it receives only the arguments.

	An optional `validate` function (server only) runs before the handler.
	If it returns `false`, the handler is skipped.

	```lua
	hello:Connect(function(player, message)
		print(player, message)
	end, function(player, message)
		return typeof(message) == "string"
	end)
	```

	@within Events
	@param handler (...any) -> () -- Called when the event fires
	@param validate ((player: Player, ...any) -> boolean)? -- Server only. Return false to reject the call
	@return RBXScriptConnection
]=]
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

--[=[
	Like [Events:Connect], but disconnects after the first time the event
	fires.

	@within Events
	@param handler (...any) -> ()
	@return RBXScriptConnection
]=]
function Events:Once(handler: (...any) -> ()): RBXScriptConnection
	if IS_SERVER then
		return self.Remote.OnServerEvent:Once(handler)
	else
		return self.Remote.OnClientEvent:Once(handler)
	end
end

--[=[
	Yields until the event fires, then returns its arguments. On the server
	the first value returned is the player.

	@within Events
	@yields
	@return ...any
]=]
function Events:Wait(): ...any
	if IS_SERVER then
		return self.Remote.OnServerEvent:Wait()
	else
		return self.Remote.OnClientEvent:Wait()
	end
end

--[=[
	Fires the event to the server.

	@within Events
	@client
	@param ... any -- Arguments sent to the server
	@error "Fire is client only" -- Called on the server
]=]
function Events:Fire(...: any)
	assert(not IS_SERVER, "Fire is client only. Use FireClient/FireAll on the server.")
	self.Remote:FireServer(...)
end

--[=[
	Fires the event to a single client.

	@within Events
	@server
	@param player Player -- The player to send to
	@param ... any -- Arguments sent to the client
	@error "FireClient is server only" -- Called on the client
]=]
function Events:FireClient(player: Player, ...: any)
	assert(IS_SERVER, "FireClient is server only.")
	self.Remote:FireClient(player, ...)
end

--[=[
	Fires the event to every connected client.

	@within Events
	@server
	@param ... any -- Arguments sent to the clients
	@error "FireAll is server only" -- Called on the client
]=]
function Events:FireAll(...: any)
	assert(IS_SERVER, "FireAll is server only.")
	self.Remote:FireAllClients(...)
end

--[=[
	Fires the event to every client except one.

	@within Events
	@server
	@param except Player -- The player to skip
	@param ... any -- Arguments sent to the clients
	@error "FireExcept is server only" -- Called on the client
]=]
function Events:FireExcept(except: Player, ...: any)
	assert(IS_SERVER, "FireExcept is server only.")
	for _, plr in Players:GetPlayers() do
		if plr ~= except then
			self.Remote:FireClient(plr, ...)
		end
	end
end

--[=[
	Destroys the underlying remote and removes it from the cache.

	@within Events
]=]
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

--[=[
	Gets a RemoteEvent ( or creates it when unavaliable ) 

	```lua
	local hello = Networking:RemoteEvent("hello")
	```

	@within Networking
	@param name string -- Unique name of the event
	@return NetEvent
	@yields
]=]
function Networking:RemoteEvent(name: string): NetEvent
	return makeEvent("RemoteEvent", "r", name)
end

--[=[
	Gets or creates an UnreliableRemoteEvent with the given name. Use it for
	frequent, non-critical data such as positions, where dropped messages
	are acceptable. Otherwise it behaves like [Networking:RemoteEvent].

	@within Networking
	@param name string -- Unique name of the event
	@return NetEvent
	@yields
]=]
function Networking:UnreliableRemoteEvent(name: string): NetEvent
	return makeEvent("UnreliableRemoteEvent", "u", name)
end

--[=[
	Sets the function that answers invocations from clients. Only one
	handler can be active at a time, and setting a new one replaces the old.

	```lua
	local getCoins = Networking:RemoteFunction("getCoins")
	getCoins:Handle(function(player)
		return 100
	end)
	```

	@within Functions
	@server
	@param handler (player: Player, ...any) -> ...any -- Returns the values sent back to the client
	@error "Handle is server only" -- Called on the client
]=]
function Functions:Handle(handler: (player: Player, ...any) -> ...any)
	assert(IS_SERVER, "Handle is server only.")
	self.Remote.OnServerInvoke = handler
end

--[=[
	Invokes the server and yields until it returns. Errors if the server
	handler errors, or if no answer arrives within `Timeout` seconds.

	```lua
	local coins = Networking:RemoteFunction("getCoins"):Invoke()
	```

	@within Functions
	@client
	@yields
	@param ... any -- Arguments sent to the server handler
	@return ...any -- Values returned by the server handler
	@error "Invoke is client only" -- Called on the server
	@error "Invoke timed out" -- No response within the timeout
]=]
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

--[=[
	Destroys the underlying remote and removes it from the cache.

	@within Functions
]=]
function Functions:Destroy()
	cache[self.Remote.Name] = nil
	self.Remote:Destroy()
end

--[=[
	Gets or creates a RemoteFunction with the given name. The returned
	object has a `Timeout` field (default 10 seconds) that controls how long
	[Functions:Invoke] waits.

	@within Networking
	@param name string -- Unique name of the function
	@return NetFunction
	@yields
]=]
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

--[=[
	Destroys every remote and clears the cache. Existing event and function
	objects become invalid afterwards.

	@within Networking
	@server
	@error "Clean is server-only" -- Called on the client
]=]
function Networking:Clean()
	assert(IS_SERVER, "Clean is server-only.")
	table.clear(cache)
	script:ClearAllChildren()
end

return Networking
