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
    Stats = StatService.getAll,
    Shift = ShiftService.get,
    Company = CompanyService.summary,
    HQ = HQService.getState,
}

local TRIGGERS = {
    MoneyChanged = { "Money" },
    TicketsChanged = { "TotalTickets" },
    ProgressChanged = { "Level", "XP" },
    UpgradesChanged = { "Upgrades" },
    StatsChanged = { "Stats" },
    ShiftChanged = { "Shift" },
    CompanyChanged = { "Company" },
    HQChanged = { "HQ" },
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

local function collect(player, keys)
    local patch = {}
    for key in keys do
        patch[key] = GETTERS[key](player)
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
