--!nonstrict
--[[
    SettingsService - per-player settings (phone wallpaper, sounds, minimap ...), saved in
    the player's data as data.Settings. The schema is Config.PlayerSettings; every value
    the client sends is validated against it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DataService = require(script.Parent.DataService)

local SCHEMA = Config.PlayerSettings
local MAX_SETS_PER_SECOND = 10
local COOLDOWN_SLACK = 1 -- the client waits the full Cooldown; network jitter must not reject it

local SettingsService = {}

local setWindows = {} -- [player] = { Start, Count }
local bursts = {} -- [player] = { [key] = { Last, Count } }, settings with a Cooldown only

local function isValid(key, value)
    local entry = SCHEMA[key]
    if not entry then
        return false
    end
    if type(entry.Default) == "boolean" then
        return type(value) == "boolean"
    end
    return type(value) == "number" and value % 1 == 0 and value >= 1 and value <= entry.Options
end

-- Call once after the player's data has loaded.
function SettingsService.setup(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    if type(data.Settings) ~= "table" then
        data.Settings = {}
    end
    for key, entry in SCHEMA do
        if not isValid(key, data.Settings[key]) then
            data.Settings[key] = entry.Default
        end
    end
end

function SettingsService.get(player, key)
    local data = DataService.get(player)
    local settings = data and data.Settings
    if settings and settings[key] ~= nil then
        return settings[key]
    end
    return SCHEMA[key] and SCHEMA[key].Default
end

function SettingsService.start()
    Remotes.getFunction("SettingsGet").OnServerInvoke = function(player)
        local data = DataService.get(player)
        return data and data.Settings and table.clone(data.Settings) or nil
    end

    Remotes.getFunction("SettingsSet").OnServerInvoke = function(player, key, value)
        local now = os.clock()
        local window = setWindows[player]
        if not window or now - window.Start >= 1 then
            window = { Start = now, Count = 0 }
            setWindows[player] = window
        end
        window.Count += 1
        if window.Count > MAX_SETS_PER_SECOND then
            return false
        end

        local data = DataService.get(player)
        if not data or not data.Settings or type(key) ~= "string" or not isValid(key, value) then
            return false
        end
        local cooldown = SCHEMA[key].Cooldown
        if cooldown then
            local playerBursts = bursts[player] or {}
            bursts[player] = playerBursts
            local burst = playerBursts[key]
            if not burst or now - burst.Last >= cooldown - COOLDOWN_SLACK then
                burst = { Last = now, Count = 0 }
                playerBursts[key] = burst
            end
            if burst.Count >= SCHEMA[key].Burst then
                return false
            end
            burst.Last = now
            burst.Count += 1
        end
        data.Settings[key] = value
        return true
    end

    Players.PlayerRemoving:Connect(function(player)
        setWindows[player] = nil
        bursts[player] = nil
    end)
end

return SettingsService
