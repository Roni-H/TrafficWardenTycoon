--!nonstrict
--[[
    Pure upgrade math, shared so the client shop UI shows exactly what the server charges.
]]

local Config = require(script.Parent.Config)

local Upgrades = {}

-- Cost of buying the NEXT tier, or nil if the upgrade is unknown / already maxed.
function Upgrades.getCost(upgradeId: string, currentTier: number): number?
    local definition = Config.Upgrades[upgradeId]
    if not definition or currentTier >= definition.MaxLevel then
        return nil
    end
    return math.floor(definition.BaseCost * definition.CostGrowth ^ currentTier)
end

-- "+20 % palkkio per sakko" at a given tier.
function Upgrades.effectText(upgradeId: string, tier: number): string
    local definition = Config.Upgrades[upgradeId]
    local amount = definition.PerLevel * tier
    if definition.Kind == "Bonus" then
        return string.format("%+d %% %s", math.round(amount * 100), definition.Effect)
    end
    return string.format("%+g %s", amount, definition.Effect)
end

return Upgrades
