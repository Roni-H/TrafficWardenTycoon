--!nonstrict
--[[
    StateService - sends each player their own state (Client/Util/ClientState). HUD, phone
    and computer all read that one copy. Only changed keys are sent, batched, and a key whose
    value is identical to what the client already has is dropped (many triggers, e.g. every
    money change or a leaderboard refresh, leave most of their keys as they were).

    To add a key: add a getter to GETTERS and the event that changes it to TRIGGERS.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)

local CompanyService = require(script.Parent.CompanyService)
local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local HQService = require(script.Parent.HQService)
local ShiftService = require(script.Parent.ShiftService)
local StatService = require(script.Parent.StatService)

local FLUSH_SECONDS = 0.1

-- Co-owners see (and run) the party owner's office and company.
local function hqOwner(player)
    local ok, owner = pcall(function()
        return require(script.Parent.PartyService).hqOwner(player)
    end)
    return if ok and owner and owner.Parent and DataService.get(owner) then owner else player
end

local function fromData(key)
    return function(player)
        return DataService.get(player)[key]
    end
end

local GETTERS = {
    Money = fromData("Money"),
    TotalTickets = fromData("TotalTickets"),
    Level = fromData("Level"),
    XP = fromData("XP"),
    Upgrades = fromData("Upgrades"),
    Owned = fromData("Owned"),
    Equipped = fromData("Equipped"),
    Tutorial = fromData("Tutorial"),
    Secrets = fromData("Secrets"),
    Quests = function(player)
        return require(script.Parent.GoalService).questsFor(player)
    end,
    Store = function(player)
        return require(script.Parent.MonetizationService).state(player)
    end,
    Tasks = function(player)
        return require(script.Parent.TaskService).viewFor(player)
    end,
    NextGoal = function(player)
        return require(script.Parent.GoalService).nextGoal(player) or false
    end,
    Income = function(player)
        return require(script.Parent.GoalService).income(player)
    end,
    Visit = function(player)
        return require(script.Parent.TutorialService).visitInfo(player)
    end,
    Stats = StatService.getAll,
    Shift = ShiftService.get,
    Company = function(player)
        return CompanyService.summary(hqOwner(player))
    end,
    HQ = function(player)
        return HQService.getState(hqOwner(player))
    end,
    -- The office this player sees as "mine": level / upgrades / name of the HQ owner.
    HQView = function(player)
        local owner = hqOwner(player)
        local data = DataService.get(owner)
        return {
            OwnerId = owner.UserId,
            Plot = owner:GetAttribute("Plot") or 0,
            Level = data and data.Level or 1,
            Upgrades = data and data.Upgrades or {},
            CompanyName = data and data.Company and data.Company.Name or "",
            Shared = owner ~= player,
        }
    end,
    Party = function(player)
        return require(script.Parent.PartyService).state(player)
    end,
    Daily = function(player)
        return require(script.Parent.DailyService).state(player)
    end,
    Leaderboard = function()
        return require(script.Parent.LeaderboardService).state()
    end,
    StarterPack = function(player)
        return require(script.Parent.StarterPackService).state(player)
    end,
}

local TRIGGERS = {
    MoneyChanged = { "Money" },
    TicketsChanged = { "TotalTickets" },
    ProgressChanged = { "Level", "XP", "HQView" },
    UpgradesChanged = { "Upgrades", "HQView" },
    PartyChanged = { "Party", "HQ", "HQView", "Company", "NextGoal" },
    GearChanged = { "Owned", "Equipped" },
    TutorialChanged = { "Tutorial" },
    QuestsChanged = { "Quests" },
    TasksChanged = { "Tasks" },
    StoreChanged = { "Store" },
    GoalChanged = { "NextGoal", "Income" },
    StatsChanged = { "Stats" },
    ShiftChanged = { "Shift" },
    CompanyChanged = { "Company" },
    HQChanged = { "HQ", "NextGoal" }, -- an office repair changes the next goal (GoalService)
    SecretsChanged = { "Secrets" },
    DailyChanged = { "Daily" },
    LeaderboardChanged = { "Leaderboard" },
    StarterPackChanged = { "StarterPack" },
}

local StateService = {}

local dirty = {} -- [player] = { [key] = true }, present only once the player is set up
local sent = {} -- [player] = { [key] = deep copy of the value the client has }

-- Call once after every other service has set the player up.
function StateService.setup(player)
    if player.Parent == nil then
        return
    end
    dirty[player] = {}
    sent[player] = {}
    for key in GETTERS do
        dirty[player][key] = true
    end
end

-- Mark keys to be re-sent to a player (used for party members).
function StateService.markDirty(player, keys)
    local pending = dirty[player]
    if pending then
        for _, key in keys do
            pending[key] = true
        end
    end
end

local function collect(player, keys)
    local patch = {}
    for key in keys do
        local ok, value = pcall(GETTERS[key], player)
        if ok then
            patch[key] = value
        else
            warn("[StateService] " .. key .. ": " .. tostring(value))
        end
    end
    return patch
end

-- Getters may hand out live data tables (e.g. data.Upgrades), so the remembered value must
-- be a copy, or the next comparison would compare the table with itself.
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

local function deepEqual(a, b)
    if a == b then
        return true
    end
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    for k, v in a do
        if not deepEqual(v, b[k]) then
            return false
        end
    end
    for k in b do
        if a[k] == nil then
            return false
        end
    end
    return true
end

-- Drops keys the client already has and remembers the rest as sent.
local function onlyChanged(player, patch)
    local known = sent[player]
    if not known then
        return patch
    end
    for key, value in patch do
        if deepEqual(known[key], value) then
            patch[key] = nil
        else
            known[key] = deepCopy(value)
        end
    end
    return patch
end

function StateService.start()
    local update = Remotes.get("StateUpdate")

    for event, keys in TRIGGERS do
        GameEvents.on(event, function(player)
            local pending = dirty[player]
            if pending then
                for _, key in keys do
                    pending[key] = true
                end
            end
        end)
    end

    Remotes.getFunction("StateGet").OnServerInvoke = function(player)
        if not dirty[player] or not DataService.get(player) then
            return nil
        end
        -- The client keeps an update that beat this reply over the reply's own value
        -- (ClientState), so we no longer know exactly what it holds: forget the baseline and
        -- let the next change of every key go through.
        sent[player] = {}
        return collect(player, GETTERS)
    end

    Players.PlayerRemoving:Connect(function(player)
        dirty[player] = nil
        sent[player] = nil
    end)

    task.spawn(function()
        while true do
            task.wait(FLUSH_SECONDS)
            for player, keys in dirty do
                if next(keys) and DataService.get(player) then
                    dirty[player] = {}
                    local patch = onlyChanged(player, collect(player, keys))
                    if next(patch) then
                        update:FireClient(player, patch)
                    end
                end
            end
        end
    end)
end

return StateService
