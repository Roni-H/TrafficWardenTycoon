--!nonstrict
--[[
    DataService - loads / saves player data with DataStores.

    - Data is only ever modified on the server, through the other services.
    - If loading fails, the player plays with default data but is NOT saved, so a
      DataStore outage can never overwrite real progress with an empty profile.
    - In Studio, enable "Enable Studio Access to API Services" (Game Settings > Security)
      to test saving. Without it, loads fail gracefully and saving is skipped.

    TODO (see docs/ROADMAP.md): session locking (e.g. ProfileStore) before public launch.
]]

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local DataService = {}

local store = DataStoreService:GetDataStore(Config.Data.StoreName)
local profiles = {} -- [Player] = PlayerData
local saveAllowed = {} -- [Player] = true only when the load succeeded

local function deepCopy(value)
    if type(value) ~= "table" then
        return value
    end
    local copy = {}
    for k, v in value do
        copy[k] = deepCopy(v)
    end
    return copy
end

local function defaultData()
    return {
        Version = Config.Data.Version,
        Money = Config.Economy.StartingMoney,
        TotalTickets = 0,
        Upgrades = {},
    }
end

-- Fill in fields that were added to the template after the player last saved.
local function reconcile(target, template)
    for key, value in template do
        if target[key] == nil then
            target[key] = deepCopy(value)
        elseif type(value) == "table" and type(target[key]) == "table" then
            reconcile(target[key], value)
        end
    end
end

local function storeKey(player)
    return "Player_" .. player.UserId
end

-- Returns the player's data, or nil if they left while it was loading.
function DataService.load(player)
    local data
    local loaded = false

    for attempt = 1, Config.Data.LoadRetries do
        local ok, result = pcall(function()
            return store:GetAsync(storeKey(player))
        end)
        if ok then
            loaded = true
            data = result
            break
        end
        warn(
            string.format(
                "[DataService] Load failed for %s (attempt %d): %s",
                player.Name,
                attempt,
                tostring(result)
            )
        )
        task.wait(attempt)
    end

    if loaded then
        if type(data) ~= "table" then
            data = defaultData()
        else
            reconcile(data, defaultData())
        end
        saveAllowed[player] = true
    else
        warn("[DataService] Using temporary data for " .. player.Name .. " - progress will NOT be saved")
        data = defaultData()
        saveAllowed[player] = nil
    end

    if player.Parent == nil then
        saveAllowed[player] = nil
        return nil
    end

    profiles[player] = data
    return data
end

function DataService.get(player)
    return profiles[player]
end

function DataService.save(player): boolean
    local data = profiles[player]
    if not data or not saveAllowed[player] then
        return false
    end
    local ok, err = pcall(function()
        store:SetAsync(storeKey(player), data)
    end)
    if not ok then
        warn(string.format("[DataService] Save failed for %s: %s", player.Name, tostring(err)))
    end
    return ok
end

function DataService.release(player)
    DataService.save(player)
    profiles[player] = nil
    saveAllowed[player] = nil
end

function DataService.init()
    Players.PlayerRemoving:Connect(DataService.release)

    task.spawn(function()
        while true do
            task.wait(Config.Data.AutosaveSeconds)
            for _, player in Players:GetPlayers() do
                task.spawn(DataService.save, player)
            end
        end
    end)

    game:BindToClose(function()
        local pending = 0
        for _, player in Players:GetPlayers() do
            pending += 1
            task.spawn(function()
                DataService.save(player)
                pending -= 1
            end)
        end
        while pending > 0 do
            task.wait()
        end
    end)
end

return DataService
