--!nonstrict
-- ProgressionService - XP and levels. The only place that changes data.Level / data.XP.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Progression = require(ReplicatedStorage.Shared.Progression)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)

local ProgressionService = {}

function ProgressionService.getLevel(player): number
    local data = DataService.get(player)
    return data and data.Level or 1
end

function ProgressionService.addXp(player, baseAmount: number)
    local data = DataService.get(player)
    if not data or data.Level >= Progression.MaxLevel then
        return
    end
    data.XP += math.floor(baseAmount * StatService.get(player, "XpGain") + 0.5)

    local before = data.Level
    local needed = Progression.xpForNext(data.Level)
    while needed and data.XP >= needed do
        data.XP -= needed
        data.Level += 1
        needed = Progression.xpForNext(data.Level)
    end
    if not needed then
        data.XP = 0
    end

    GameEvents.fire("ProgressChanged", player)
    for level = before + 1, data.Level do
        GameEvents.fire("LevelUp", player, level)
        Remotes.get("LevelUp"):FireClient(player, level)
    end
end

-- Store level skips (MonetizationService): `count` levels at once, XP towards the next one
-- is kept. Returns how many levels were gained.
function ProgressionService.addLevels(player, count: number): number
    local data = DataService.get(player)
    if not data or data.Level >= Progression.MaxLevel or count < 1 then
        return 0
    end
    local before = data.Level
    data.Level = math.min(data.Level + math.floor(count), Progression.MaxLevel)
    local needed = Progression.xpForNext(data.Level)
    data.XP = if needed then math.min(data.XP, needed - 1) else 0
    GameEvents.fire("ProgressChanged", player)
    for level = before + 1, data.Level do
        GameEvents.fire("LevelUp", player, level)
    end
    Remotes.get("LevelUp"):FireClient(player, data.Level)
    return data.Level - before
end

-- Admin command. One banner for the top level instead of one for every level on the way.
function ProgressionService.setMaxLevel(player): boolean
    local data = DataService.get(player)
    if not data or data.Level >= Progression.MaxLevel then
        return false
    end
    data.Level = Progression.MaxLevel
    data.XP = 0
    GameEvents.fire("ProgressChanged", player)
    GameEvents.fire("LevelUp", player, data.Level)
    Remotes.get("LevelUp"):FireClient(player, data.Level)
    return true
end

-- Admin command (/level n): straight to `level`. Going up runs the normal level-ups (rewards,
-- HQ checks); going down just sets it, like a promotion does, without banners.
function ProgressionService.setLevel(player, level: number): boolean
    local data = DataService.get(player)
    if not data then
        return false
    end
    level = math.clamp(math.floor(level), 1, Progression.MaxLevel)
    if level > data.Level then
        return ProgressionService.addLevels(player, level - data.Level) > 0
    end
    data.Level = level
    data.XP = 0
    GameEvents.fire("ProgressChanged", player)
    return true
end

-- Promotion (RebirthService): back to level 1. No LevelUp banners.
function ProgressionService.resetForRebirth(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    data.Level = 1
    data.XP = 0
    GameEvents.fire("ProgressChanged", player)
end

function ProgressionService.start()
    GameEvents.on("TicketIssued", function(event)
        ProgressionService.addXp(event.Player, event.Violation.Xp * (event.XpMultiplier or 1))
    end)
    GameEvents.on("LegalCarCleared", function(player)
        ProgressionService.addXp(player, Config.Progression.LegalCarXp)
    end)
    GameEvents.on("EmployeeTickets", function(player, count)
        ProgressionService.addXp(player, Config.Progression.EmployeeTicketXp * count)
    end)
end

return ProgressionService
