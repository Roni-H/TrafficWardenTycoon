--!nonstrict
--[[
    UpgradeService - owns upgrade tiers and their effects. Bought on the company computer
    (CompanyService action "buyUpgrade", which takes the money and books the cost).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Progression = require(Shared.Progression)
local Upgrades = require(Shared.Upgrades)

local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)

local K = Locale.token

local UpgradeService = {}

function UpgradeService.getTier(player, upgradeId: string): number
    local data = DataService.get(player)
    return data and data.Upgrades[upgradeId] or 0
end

function UpgradeService.applyToCharacter(player, character)
    local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
    if humanoid then
        local walk = StatService.get(player, "WalkSpeed")
        humanoid.WalkSpeed = walk
        -- a riding client sets WalkSpeed itself (RideController) and goes back to this after
        humanoid:SetAttribute("BaseWalkSpeed", walk)
    end
end

-- What the next tier costs: { Name, Cost } | nil, reason (Name and reason are Locale tokens)
function UpgradeService.getOffer(player, upgradeId)
    local definition = type(upgradeId) == "string" and Config.Upgrades[upgradeId]
    local data = DataService.get(player)
    if not definition or not data then
        return nil, K("reason.invalid")
    end
    local tier = UpgradeService.getTier(player, upgradeId)
    local cost = Upgrades.getCost(upgradeId, tier)
    if not cost then
        return nil, K("reason.upgrade_max", { name = K("upgrade." .. upgradeId .. ".name") })
    end
    local needed = Progression.upgradeUnlockLevel(upgradeId, tier)
    if data.Level < needed then
        return nil, K("level.unlocks_at", { level = needed })
    end
    return { Name = K("upgrade." .. upgradeId .. ".name"), Cost = cost }, nil
end

-- Call after the offer has been paid.
function UpgradeService.grant(player, upgradeId: string)
    local data = DataService.get(player)
    data.Upgrades[upgradeId] = UpgradeService.getTier(player, upgradeId) + 1
    GameEvents.fire("UpgradesChanged", player)
    StatService.refresh(player)
end

-- Promotion (RebirthService): every gear upgrade back to tier 0. StatsChanged re-applies
-- the walk speed to the character.
function UpgradeService.resetForRebirth(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    data.Upgrades = {}
    GameEvents.fire("UpgradesChanged", player)
    StatService.refresh(player)
end

function UpgradeService.init()
    StatService.addProvider(function(player)
        local effects = {}
        for id, definition in Config.Upgrades do
            local effect = effects[definition.Stat] or {}
            effects[definition.Stat] = effect
            effect[definition.Kind] = (effect[definition.Kind] or 0)
                + definition.PerLevel * UpgradeService.getTier(player, id)
        end
        return effects
    end)
    GameEvents.on("StatsChanged", function(player)
        if player.Character then
            task.spawn(UpgradeService.applyToCharacter, player, player.Character)
        end
    end)
end

return UpgradeService
