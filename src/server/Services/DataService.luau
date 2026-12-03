--!nonstrict
--[[
    DataService - loads / saves player data with DataStores.

    - Data is only ever modified on the server, through the other services.
    - Session lock: the saved data carries Lock = { Id, At }. Only the server holding the
      lock may save, so two servers can never overwrite each other. A lock older than
      Config.Data.LockTimeoutSeconds (crashed server) may be taken over.
    - If loading fails, the player plays with default data but is NOT saved, so a
      DataStore outage can never overwrite real progress with an empty profile.
    - Studio uses its own store, so playtests never touch real players' data. Saving in
      Studio needs "Enable Studio Access to API Services".
]]

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Locale = require(ReplicatedStorage.Shared.Locale)

local D = Config.Data
local SERVER_ID = HttpService:GenerateGUID(false) -- game.JobId is empty in Studio
local LOCKED_MESSAGE = Locale.get("kick.locked") -- the player's language is not known yet
local RELEASE_RETRIES = 3

local DataService = {}

local store = DataStoreService:GetDataStore(D.StoreName .. (if RunService:IsStudio() then "_Studio" else ""))
local profiles = {} -- [Player] = PlayerData
local saveAllowed = {} -- [Player] = true only while this server holds the lock
local saving = {} -- [Player] = true during a save
local releasing = {} -- [userId] = true while the final save runs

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
        Version = D.Version,
        Money = Config.Economy.StartingMoney,
        TotalTickets = 0,
        Upgrades = {},
        -- v2
        Level = 1,
        XP = 0,
        Owned = {}, -- [itemId] = count
        Equipped = {}, -- [slot] = itemId
        -- Fixups: [Config.Intro.Fixups id] = true, the uncle's office repairs (Shared/Onboarding)
        HQ = { Layout = 1, Style = {}, Items = {}, NextId = 1, Fixups = {} },
        Secrets = {}, -- [secretId] = true once opened (SecretService), kept through promotions
        Tutorial = { Step = 1, Count = 0, V = 5, Graduated = false }, -- see TutorialService
        Quests = {}, -- see GoalService
        QuestSerial = 0,
        Visits = 0, -- joins so far (TutorialService: "Welcome" vs "Welcome back")
        Daily = { Streak = 0, LastDay = 0 }, -- see DailyService
        Boosts = { MoneyMultiplier = 1, MoneySeconds = 0 }, -- timed money boost (play time)
        StarterPack = { Granted = false }, -- see StarterPackService
        -- Robux store (MonetizationService)
        Passes = {}, -- [passId] = true
        StoreBoosts = {}, -- [kind] = { Seconds, Multiplier } (Staff, Walk, Luck, Xp)
        LegendaryCars = 0, -- bought Legendary cars still to come
        FreeCashAt = 0, -- os.time() when the free cash can be claimed again
        StayOfferDay = 0, -- UTC day (os.time() // 86400) the "don't go yet" boost was taken
        -- Sky Runner parkour (ParkourService): climbs, best time in seconds, last repeat reward
        Parkour = { Runs = 0, Best = 0, RewardAt = 0 },
        RedeemedCodes = {}, -- [CODE] = os.time() (CodeService)
        Rebirths = 0, -- promotions done, 0 = Rookie (RebirthService, Shared/Rebirth)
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

-- Old saves -> current version. v1 -> v2 only added fields, which reconcile fills in.
local function migrate(data)
    reconcile(data, defaultData())
    data.Version = D.Version
end

local function storeKey(player)
    return "Player_" .. player.UserId
end

local function lockedByOther(saved)
    local lock = type(saved) == "table" and saved.Lock
    return type(lock) == "table" and lock.Id ~= SERVER_ID and os.time() - (lock.At or 0) < D.LockTimeoutSeconds
end

-- Takes the lock and returns the data: "ok", data | "locked" | "error", message
local function tryLoad(player)
    local locked = false
    local ok, result = pcall(function()
        return (store:UpdateAsync(storeKey(player), function(saved)
            locked = lockedByOther(saved)
            if locked then
                return nil -- cancels the write
            end
            local data = if type(saved) == "table" then saved else defaultData()
            migrate(data)
            data.Lock = { Id = SERVER_ID, At = os.time() }
            return data
        end))
    end)
    if not ok then
        return "error", tostring(result)
    elseif locked then
        return "locked", nil
    end
    return "ok", result
end

local function write(player, data, unlock)
    local lost = false
    local ok, err = pcall(function()
        store:UpdateAsync(storeKey(player), function(saved)
            -- A missing lock also means another server took the data over and released it.
            local lock = type(saved) == "table" and saved.Lock
            lost = type(saved) == "table" and not (type(lock) == "table" and lock.Id == SERVER_ID)
            if lost then
                return nil
            end
            data.Lock = if unlock then nil else { Id = SERVER_ID, At = os.time() }
            return data
        end)
    end)
    if not ok then
        warn(string.format("[DataService] Save failed for %s: %s", player.Name, tostring(err)))
    elseif lost then
        warn("[DataService] Lost the session lock of " .. player.Name)
        saveAllowed[player] = nil
        if player.Parent then
            player:Kick(LOCKED_MESSAGE)
        end
    end
    return ok and not lost
end

-- Returns the player's data, or nil if they left (or were kicked) while it was loading.
function DataService.load(player)
    while releasing[player.UserId] do
        task.wait(0.1)
    end

    local data
    local errors, lockWaits = 0, 0
    while true do
        local status, result = tryLoad(player)
        if status == "ok" then
            data = result
            break
        elseif status == "locked" then
            lockWaits += 1
            if lockWaits > D.LockRetries then
                player:Kick(LOCKED_MESSAGE)
                return nil
            end
            task.wait(D.LockRetrySeconds)
        else
            errors += 1
            warn(string.format("[DataService] Load failed for %s (attempt %d): %s", player.Name, errors, result))
            -- Retrying can't help when API access is switched off.
            if string.find(result, "API access is not enabled") or errors >= D.LoadRetries then
                break
            end
            task.wait(errors)
        end
        if player.Parent == nil then
            return nil
        end
    end

    if player.Parent == nil then
        if data then
            write(player, data, true) -- left while loading: give the lock back
        end
        return nil
    end
    if data then
        data.Lock = nil
        saveAllowed[player] = true
    else
        warn("[DataService] Using temporary data for " .. player.Name .. " - progress will NOT be saved")
        data = defaultData()
    end
    profiles[player] = data
    return data
end

function DataService.get(player)
    return profiles[player]
end

function DataService.save(player): boolean
    if not profiles[player] or not saveAllowed[player] or saving[player] or releasing[player.UserId] then
        return false
    end
    saving[player] = true
    local ok = write(player, deepCopy(profiles[player]), false)
    saving[player] = nil
    return ok
end

function DataService.release(player)
    if not profiles[player] or releasing[player.UserId] then
        return
    end
    releasing[player.UserId] = true
    while saving[player] do
        task.wait() -- an older autosave must not land after the final save
    end
    for attempt = 1, RELEASE_RETRIES do
        if not saveAllowed[player] or write(player, deepCopy(profiles[player]), true) then
            break
        end
        task.wait(attempt)
    end
    profiles[player] = nil
    saveAllowed[player] = nil
    releasing[player.UserId] = nil
end

function DataService.init()
    Players.PlayerRemoving:Connect(DataService.release)

    task.spawn(function()
        while true do
            task.wait(D.AutosaveSeconds)
            for _, player in Players:GetPlayers() do
                task.spawn(DataService.save, player)
            end
        end
    end)

    game:BindToClose(function()
        for player in table.clone(profiles) do
            task.spawn(DataService.release, player)
        end
        while next(profiles) do
            task.wait()
        end
    end)
end

return DataService
