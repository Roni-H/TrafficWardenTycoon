--!nonstrict
--[[
    Rebirth - rank math shared by RebirthService and the client, so the window shows exactly
    what the server enforces. `count` = how many rebirths the player has done (data.Rebirths):
    0 = Rookie, 1 = Officer, ... Everything comes from Config.Rebirth.
]]

local Config = require(script.Parent.Config)
local Format = require(script.Parent.Format)

local R = Config.Rebirth

local Rebirth = {}

Rebirth.Ranks = R.Ranks
Rebirth.RequiredLevel = Config.Progression.MaxLevel

local function clampCount(count): number
    return math.clamp(math.floor(tonumber(count) or 0), 0, #R.Ranks - 1)
end

-- The rank the player has now.
function Rebirth.rank(count)
    return R.Ranks[clampCount(count) + 1]
end

-- The rank a rebirth would give, or nil at the top.
function Rebirth.nextRank(count)
    return R.Ranks[clampCount(count) + 2]
end

-- Permanent money multiplier of the current rank.
function Rebirth.multiplier(count): number
    return Rebirth.rank(count).Multiplier or 1
end

-- nil when the player may rebirth now, else (localeKey, args) saying why not.
function Rebirth.blocker(level: number, money: number, count)
    local nextRank = Rebirth.nextRank(count)
    if not nextRank then
        return "rebirth.max", nil
    end
    if (level or 1) < Rebirth.RequiredLevel then
        return "rebirth.need_level", { level = Rebirth.RequiredLevel }
    end
    if (money or 0) < nextRank.Cost then
        return "rebirth.need_money", { money = Format.money(nextRank.Cost) }
    end
    return nil, nil
end

return Rebirth
