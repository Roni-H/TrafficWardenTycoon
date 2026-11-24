--!nonstrict
--[[
    Progression - pure level math and "what opens at which level", shared so the client
    shows exactly what the server enforces. Everything is derived from Config.
]]

local Config = require(script.Parent.Config)
local HQCatalog = require(script.Parent.HQCatalog)

local P = Config.Progression
local C = Config.Company

local Progression = {}

Progression.MaxLevel = P.MaxLevel

-- XP needed to go from `level` to the next one, or nil at the top.
function Progression.xpForNext(level: number): number?
    if level >= P.MaxLevel then
        return nil
    end
    return P.XpBase + P.XpPerLevel * level
end

-- Player level needed to buy the tier after `currentTier` (0 = not bought yet).
function Progression.upgradeUnlockLevel(upgradeId: string, currentTier: number): number
    local upgrade = Config.Upgrades[upgradeId]
    return upgrade.UnlockLevel + upgrade.LevelStep * currentTier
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

-- Everything that opens exactly at `level`: { text }
function Progression.unlocksAt(level: number): { string }
    local unlocks = {}
    for index, stage in HQCatalog.Stages do
        if stage.UnlockLevel == level and index > 1 then
            table.insert(unlocks, "Rakennus suurenee: " .. stage.Width .. " x " .. stage.Depth)
        end
    end
    for _, id in Config.UpgradeOrder do
        local upgrade = Config.Upgrades[id]
        local tier = (level - upgrade.UnlockLevel) / upgrade.LevelStep
        if tier % 1 == 0 and tier >= 0 and tier < upgrade.MaxLevel then
            table.insert(unlocks, if tier == 0 then "Uutta: " .. upgrade.DisplayName else upgrade.DisplayName .. " " .. tier + 1)
        end
    end
    for _, area in C.Areas do
        if area.UnlockLevel == level and level > 1 then
            table.insert(unlocks, "Alue: " .. area.Name)
        end
    end
    for _, step in P.Capacity.Employees do
        if step.Level == level then
            table.insert(unlocks, "Työpisteitä enintään " .. step.Count)
        end
    end
    for _, step in P.Capacity.Vehicles do
        if step.Level == level then
            table.insert(unlocks, "Tallipaikkoja enintään " .. step.Count)
        end
    end
    for _, vehicleType in C.VehicleTypes do
        if vehicleType.UnlockLevel == level then
            table.insert(unlocks, "Ajoneuvo: " .. vehicleType.Name)
        end
    end
    for _, staffLevel in C.Levels do
        if staffLevel.UnlockLevel == level then
            table.insert(unlocks, "Työntekijätaso: " .. staffLevel.Name)
        end
    end
    for _, id in HQCatalog.ItemOrder do
        local item = HQCatalog.Items[id]
        if item.UnlockLevel == level and level > 1 then
            table.insert(unlocks, "Toimistoon: " .. item.Name)
        end
    end
    for _, layout in HQCatalog.Layouts do
        if layout.UnlockLevel == level and level > 1 then
            table.insert(unlocks, "Pohja: " .. layout.Name)
        end
    end
    for _, key in HQCatalog.StyleOrder do
        for _, option in ipairs(HQCatalog.Styles[key]) do
            if option.UnlockLevel == level and level > 1 then
                table.insert(unlocks, HQCatalog.Styles[key].Name .. ": " .. option.Name)
            end
        end
    end
    return unlocks
end

return Progression
