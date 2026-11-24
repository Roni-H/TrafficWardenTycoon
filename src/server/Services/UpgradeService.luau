--!nonstrict
--[[
    UpgradeService - owns upgrade levels and their effects.

    The client asks to buy with Remotes "PurchaseUpgrade"(upgradeId). The server checks
    everything; the client is never trusted.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)
local Upgrades = require(Shared.Upgrades)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local UpgradeService = {}

function UpgradeService.getLevel(player, upgradeId: string): number
    local data = DataService.get(player)
    return data and data.Upgrades[upgradeId] or 0
end

-- 1.0 at level 0, +PerLevel for every BetterPen level.
function UpgradeService.getRewardMultiplier(player): number
    return 1 + Config.Upgrades.BetterPen.PerLevel * UpgradeService.getLevel(player, "BetterPen")
end

function UpgradeService.applyToCharacter(player, character)
    local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
    if humanoid then
        humanoid.WalkSpeed = Config.Player.BaseWalkSpeed
            + Config.Upgrades.Sneakers.PerLevel * UpgradeService.getLevel(player, "Sneakers")
    end
end

function UpgradeService.purchase(player, upgradeId): (boolean, string)
    local definition = Config.Upgrades[upgradeId]
    if not definition then
        return false, "Unknown upgrade"
    end

    local data = DataService.get(player)
    if not data then
        return false, "Data not loaded yet"
    end

    local level = UpgradeService.getLevel(player, upgradeId)
    local cost = Upgrades.getCost(upgradeId, level)
    if not cost then
        return false, definition.DisplayName .. " is already maxed"
    end
    if not EconomyService.spend(player, cost) then
        return false, "Not enough money"
    end

    data.Upgrades[upgradeId] = level + 1
    if upgradeId == "Sneakers" and player.Character then
        UpgradeService.applyToCharacter(player, player.Character)
    end
    return true, string.format("%s upgraded to level %d", definition.DisplayName, level + 1)
end

function UpgradeService.init()
    local notify = Remotes.get("Notify")
    Remotes.get("PurchaseUpgrade").OnServerEvent:Connect(function(player, upgradeId)
        if typeof(upgradeId) ~= "string" then
            return
        end
        local _, message = UpgradeService.purchase(player, upgradeId)
        notify:FireClient(player, message)
    end)
end

return UpgradeService
