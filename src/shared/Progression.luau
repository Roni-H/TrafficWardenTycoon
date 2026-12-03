--!nonstrict
--[[
    Progression - pure level math and "what opens at which level", shared so the client
    shows exactly what the server enforces. Everything is derived from Config.
]]

local Config = require(script.Parent.Config)
local HQCatalog = require(script.Parent.HQCatalog)
local Locale = require(script.Parent.Locale)
local Gear = require(script.Parent.Gear)

local L = Locale.get
local P = Config.Progression
local C = Config.Company

local Progression = {}

Progression.MaxLevel = P.MaxLevel

-- XP needed to go from `level` to the next one, or nil at the top.
function Progression.xpForNext(level: number): number?
    if level >= P.MaxLevel then
        return nil
    end
    local early = P.EarlyXp and P.EarlyXp[level]
    if early then
        return early
    end
    return P.XpBase + P.XpPerLevel * level
end

-- Player level needed to buy the tier after `currentTier` (0 = not bought yet).
function Progression.upgradeUnlockLevel(upgradeId: string, currentTier: number): number
    local upgrade = Config.Upgrades[upgradeId]
    return upgrade.UnlockLevel + upgrade.LevelStep * currentTier
end

-- What hiring one more warden of staff level `staffLevel` costs when the company already
-- has `owned` wardens (office + field): Config.Company.HireCost, HireCostGrowth x more for
-- every warden after the first (the guide's first warden is free: CompanyService quickHire).
-- Rounded to 50 so the prices read well.
function Progression.hireFee(staffLevel: number, owned: number): number
    local level = C.Levels[staffLevel] or C.Levels[1]
    local fee = C.HireCost * (level.HireFeeScale or 1) * C.HireCostGrowth ^ math.max(owned - 1, 0)
    return math.floor(fee / 50 + 0.5) * 50
end

-- kind: "Employees" | "Vehicles" - how many the company may have at this level.
function Progression.capacity(kind: string, level: number): number
    local count = 0
    for _, step in P.Capacity[kind] do
        if level >= step.Level then
            count = step.Count
        end
    end
    return count
end

-- Level where the first one becomes possible.
function Progression.firstCapacityLevel(kind: string): number
    return P.Capacity[kind][1].Level
end

-- Everything that opens exactly at `level`: { text in the current language }
function Progression.unlocksAt(level: number): { string }
    local unlocks = {}
    for index, stage in HQCatalog.Stages do
        if stage.UnlockLevel == level and index > 1 then
            table.insert(unlocks, L("unlock.building", { w = stage.Width, d = stage.Depth }))
        end
    end
    for index, floor in HQCatalog.Floors do
        if floor.UnlockLevel == level and index > 1 then
            table.insert(unlocks, L("unlock.floor", { n = index }))
        end
    end
    for _, step in HQCatalog.Tower do
        if step.Level == level then
            table.insert(unlocks, L("unlock.tower", { name = L("hq.ext." .. step.Id) }))
        end
    end
    for _, id in Config.UpgradeOrder do
        local upgrade = Config.Upgrades[id]
        local tier = (level - upgrade.UnlockLevel) / upgrade.LevelStep
        if tier % 1 == 0 and tier >= 0 and tier < upgrade.MaxLevel then
            local name = L("upgrade." .. id .. ".name")
            table.insert(unlocks, if tier == 0 then L("unlock.new", { name = name }) else name .. " " .. tier + 1)
        end
    end
    for _, area in C.Areas do
        if area.UnlockLevel == level and level > 1 then
            table.insert(unlocks, L("unlock.area", { name = L("area." .. area.Id) }))
        end
    end
    for _, violation in Config.Violations.Types do
        if violation.UnlockLevel == level and level > 1 then
            table.insert(unlocks, L("unlock.violation", { name = L("violation." .. violation.Id) }))
        end
    end
    for _, list in { Gear.Cars, Gear.Uniforms } do
        for _, item in list do
            if item.Level == level and not item.Starter and not item.Vip then
                table.insert(unlocks, L("unlock.new", { name = L("gear." .. item.Id) }))
            end
        end
    end
    for _, entry in {
        { Config.Vip.UnlockLevel, "extra.Vip" },
        { Config.Extras.Clamp.UnlockLevel, "extra.Clamp" },
        { Config.Extras.Tow.UnlockLevel, "extra.Tow" },
    } do
        if entry[1] == level then
            table.insert(unlocks, L("unlock.new", { name = L(entry[2]) }))
        end
    end
    for _, eventType in Config.Events.Types do
        if eventType.UnlockLevel == level then
            table.insert(unlocks, L("unlock.new", { name = L("event." .. eventType.Id .. ".name") }))
        end
    end
    for _, step in P.Capacity.Employees do
        if step.Level == level then
            table.insert(unlocks, L("unlock.workstations", { n = step.Count }))
        end
    end
    for _, step in P.Capacity.Field or {} do
        if step.Level == level and level > 1 then
            table.insert(unlocks, L("unlock.field", { n = step.Count }))
        end
    end
    for _, step in P.Capacity.Vehicles do
        if step.Level == level then
            table.insert(unlocks, L("unlock.garage", { n = step.Count }))
        end
    end
    for _, vehicleType in C.VehicleTypes do
        if vehicleType.UnlockLevel == level then
            table.insert(unlocks, L("unlock.vehicle", { name = vehicleType.Name }))
        end
    end
    for index, staffLevel in C.Levels do
        if staffLevel.UnlockLevel == level then
            table.insert(unlocks, L("unlock.staff", { name = L("staff." .. index) }))
        end
    end
    for _, id in HQCatalog.ItemOrder do
        local item = HQCatalog.Items[id]
        if item.UnlockLevel == level and level > 1 then
            table.insert(unlocks, L("unlock.item", { name = L("hq.item." .. id) }))
        end
    end
    for _, layout in HQCatalog.Layouts do
        if layout.UnlockLevel == level and level > 1 then
            table.insert(unlocks, L("unlock.layout", { name = L("hq.layout." .. layout.Id) }))
        end
    end
    for _, key in HQCatalog.StyleOrder do
        for _, option in ipairs(HQCatalog.Styles[key]) do
            if option.UnlockLevel == level and level > 1 then
                table.insert(unlocks, L("hq.style." .. key) .. ": " .. L("hq.look." .. option.Id))
            end
        end
    end
    return unlocks
end

return Progression
