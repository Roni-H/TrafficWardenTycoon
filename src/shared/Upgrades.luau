--!nonstrict
--[[
    Pure upgrade math, shared so the client shop UI shows exactly what the server charges.
]]

local Config = require(script.Parent.Config)

local Upgrades = {}

-- Cost of buying the NEXT level, or nil if the upgrade is unknown / already maxed.
function Upgrades.getCost(upgradeId: string, currentLevel: number): number?
    local definition = Config.Upgrades[upgradeId]
    if not definition or currentLevel >= definition.MaxLevel then
        return nil
    end
    return math.floor(definition.BaseCost * definition.CostGrowth ^ currentLevel)
end

return Upgrades
