--!nonstrict
--[[
    ClientState - the local copy of this player's state, sent by the server's StateService.
    HUD, phone and computer read it here, so they always agree.

        ClientState.get("Money")                  -> value (nil until loaded)
        ClientState.observe("Money", function(value) ... end)   -- now (if loaded) and on change
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ClientState = {}

local values = {}
local observers = {} -- [key] = { callback }

local function set(key, value)
    values[key] = value
    for _, callback in observers[key] or {} do
        task.spawn(callback, value)
    end
end

function ClientState.get(key: string)
    return values[key]
end

-- A combined stat (see StatService), or its base value before the state has loaded.
function ClientState.stat(name: string): number
    return (values.Stats or Config.Stats)[name]
end

function ClientState.observe(key: string, callback)
    observers[key] = observers[key] or {}
    table.insert(observers[key], callback)
    if values[key] ~= nil then
        task.spawn(callback, values[key])
    end
end

Remotes.get("StateUpdate").OnClientEvent:Connect(function(patch)
    for key, value in patch do
        set(key, value)
    end
end)

-- The first update may have been sent before this script ran.
task.spawn(function()
    local remote = Remotes.getFunction("StateGet")
    while next(values) == nil do
        local ok, full = pcall(remote.InvokeServer, remote)
        if ok and full then
            for key, value in full do
                if values[key] == nil then -- never overwrite a newer update
                    set(key, value)
                end
            end
            return
        end
        task.wait(1)
    end
end)

return ClientState
