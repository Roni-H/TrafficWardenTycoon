--!nonstrict
--[[
    Pure upgrade math, shared so the client shop UI shows exactly what the server charges.
]]

local Config = require(script.Parent.Config)
local Locale = require(script.Parent.Locale)

local Upgrades = {}

-- Cost of buying the NEXT tier, or nil if the upgrade is unknown / already maxed.
function Upgrades.getCost(upgradeId: string, currentTier: number): number?
    local definition = Config.Upgrades[upgradeId]
    if not definition or currentTier >= definition.MaxLevel then
        return nil
    end
    return math.floor(definition.BaseCost * definition.CostGrowth ^ currentTier)
end

-- "+20% ticket reward" at a given tier.
function Upgrades.effectText(upgradeId: string, tier: number): string
    local definition = Config.Upgrades[upgradeId]
    local amount = definition.PerLevel * tier
    local text = if definition.Kind == "Bonus"
        then Locale.get("common.percent", { n = string.format("%+d", math.round(amount * 100)) })
        else string.format("%+g", amount)
    return Locale.get("upgrade." .. upgradeId .. ".effect", { amount = text })
end

return Upgrades
