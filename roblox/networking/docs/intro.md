# Introduction

Networking is a small wrapper for remote events, unreliables, and remote functions!

## Installation

Add to your `wally.toml`:

```toml
[dependencies]
Networking = "be0olej/networking@0.1.0"
```

Then run `wally install`.

## Quick start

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