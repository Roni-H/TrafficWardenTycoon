--!nonstrict
--[[
    StateService - sends each player their own state (Client/Util/ClientState). HUD, phone
    and computer all read that one copy. Only changed keys are sent, batched.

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
    HQChanged = { "HQ" },
    DailyChanged = { "Daily" },
    LeaderboardChanged = { "Leaderboard" },
    StarterPackChanged = { "StarterPack" },
}

local StateService = {}

local dirty = {} -- [player] = { [key] = true }, present only once the player is set up

-- Call once after every other service has set the player up.
function StateService.setup(player)
    if player.Parent == nil then
        return
    end
    dirty[player] = {}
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
        return collect(player, GETTERS)
    end

    Players.PlayerRemoving:Connect(function(player)
        dirty[player] = nil
    end)

    task.spawn(function()
        while true do
            task.wait(FLUSH_SECONDS)
            for player, keys in dirty do
                if next(keys) and DataService.get(player) then
                    dirty[player] = {}
                    update:FireClient(player, collect(player, keys))
                end
            end
        end
    end)
end

return StateService
