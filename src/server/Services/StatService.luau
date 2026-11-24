--!nonstrict
--[[
    StatService - the only place that combines bonuses (upgrades now; machines, uniforms
    and cars later) into final numbers: (base + sum of Add) * (1 + sum of Bonus).

    A provider is a function(player) -> { [statName] = { Add = n?, Bonus = n? } }.
    Call StatService.refresh(player) when something a provider depends on changed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local GameEvents = require(script.Parent.Parent.GameEvents)

local StatService = {}

local providers = {}

function StatService.addProvider(provider)
    table.insert(providers, provider)
end

function StatService.getAll(player)
    local add, bonus = {}, {}
    for _, provider in providers do
        for name, effect in provider(player) do
            add[name] = (add[name] or 0) + (effect.Add or 0)
            bonus[name] = (bonus[name] or 0) + (effect.Bonus or 0)
        end
    end
    local stats = {}
    for name, base in Config.Stats do
        stats[name] = (base + (add[name] or 0)) * (1 + (bonus[name] or 0))
    end
    return stats
end

function StatService.get(player, name: string): number
    local value = StatService.getAll(player)[name]
    assert(value, "Unknown stat " .. name)
    return value
end

function StatService.refresh(player)
    GameEvents.fire("StatsChanged", player)
end

return StatService
