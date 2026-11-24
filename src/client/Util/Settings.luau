--!nonstrict
--[[
    Settings - the local player's settings (Config.PlayerSettings), loaded from and saved
    to the server (SettingsService). Starts with the defaults and fires Changed for every
    key once the saved values arrive.

        Settings.get("Sounds")            -> value
        Settings.set("Wallpaper", 3)      -- updates locally at once, saves in the background
        Settings.Changed:Connect(function(key, value) ... end)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local changedEvent = Instance.new("BindableEvent")

local Settings = {
    Changed = changedEvent.Event,
    Loaded = false,
}

local values = {}
for key, entry in Config.PlayerSettings do
    values[key] = entry.Default
end

function Settings.get(key)
    return values[key]
end

function Settings.set(key, value)
    if values[key] == value or Config.PlayerSettings[key] == nil then
        return
    end
    values[key] = value
    changedEvent:Fire(key, value)
    task.spawn(function()
        local remote = Remotes.getFunction("SettingsSet")
        pcall(remote.InvokeServer, remote, key, value)
    end)
end

-- Fetch the saved settings (the server returns nil until the player's data has loaded).
task.spawn(function()
    local remote = Remotes.getFunction("SettingsGet")
    for _ = 1, 30 do
        local ok, saved = pcall(remote.InvokeServer, remote)
        if ok and type(saved) == "table" then
            for key, value in saved do
                if Config.PlayerSettings[key] ~= nil and values[key] ~= value then
                    values[key] = value
                    changedEvent:Fire(key, value)
                end
            end
            Settings.Loaded = true
            return
        end
        task.wait(1)
    end
end)

return Settings
