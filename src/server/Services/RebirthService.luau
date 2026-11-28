--!nonstrict
--[[
    RebirthService - promotion (rebirth): Rookie -> Officer -> Sergeant -> Chief.

    At the top level (Progression.MaxLevel) with the next rank's Cost in money, the player can
    start over: money, level, XP, gear upgrades and the company (districts, employees,
    vehicles) reset, each through the service that owns it. The office, cosmetics, patrol
    cars, Robux purchases, achievements and parkour stay. The new rank multiplies all ticket
    and employee money for good (EconomyService.moneyMultiplier). Rules: Config.Rebirth,
    math: Shared/Rebirth. The only place that changes data.Rebirths.

    Remote: Rebirth() -> { ok, reason?, rank? }. Player attribute Rebirths = the count, for the
    client's window and the top bar button.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Locale = require(Shared.Locale)
local Rebirth = require(Shared.Rebirth)
local Remotes = require(Shared.Remotes)

local CompanyService = require(script.Parent.CompanyService)
local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local ProgressionService = require(script.Parent.ProgressionService)
local UpgradeService = require(script.Parent.UpgradeService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local K = Locale.token

local RebirthService = {}

local lastCall = {} -- [player] = os.clock()

-- Call once after the player's data has loaded.
function RebirthService.setup(player)
    local data = DataService.get(player)
    if data then
        player:SetAttribute("Rebirths", data.Rebirths or 0)
    end
end

function RebirthService.getCount(player): number
    local data = DataService.get(player)
    return data and data.Rebirths or 0
end

local function rebirth(player)
    local now = os.clock()
    if lastCall[player] and now - lastCall[player] < Config.Rebirth.CooldownSeconds then
        return { ok = false, reason = K("reason.wait") }
    end
    lastCall[player] = now

    local data = DataService.get(player)
    if not data then
        return { ok = false, reason = K("reason.invalid") }
    end
    local blockKey, blockArgs = Rebirth.blocker(data.Level, data.Money, data.Rebirths)
    if blockKey then
        return { ok = false, reason = K(blockKey, blockArgs) }
    end

    data.Rebirths = (data.Rebirths or 0) + 1
    local rank = Rebirth.rank(data.Rebirths)
    EconomyService.resetForRebirth(player)
    ProgressionService.resetForRebirth(player)
    UpgradeService.resetForRebirth(player)
    CompanyService.resetForRebirth(player)
    player:SetAttribute("Rebirths", data.Rebirths)
    GameEvents.fire("Rebirth", player, data.Rebirths)
    -- next goal / income estimate / office view follow the new level
    GameEvents.fire("GoalChanged", player)
    GameEvents.fire("HQChanged", player)

    local notify = Remotes.get("Notify")
    local announce = K("rebirth.announce", { player = player.DisplayName, rank = K("rank." .. rank.Id) })
    for _, other in Players:GetPlayers() do
        if other ~= player then
            notify:FireClient(other, announce)
        end
    end
    -- Back to the own plot with a fresh character: the districts just closed again.
    task.defer(function()
        if player.Parent then
            player:LoadCharacter()
        end
    end)
    return { ok = true, rank = data.Rebirths }
end

function RebirthService.start()
    Remotes.getFunction("Rebirth").OnServerInvoke = function(player)
        local ok, result = pcall(rebirth, player)
        if not ok then
            warn("[RebirthService] " .. tostring(result))
            return { ok = false, reason = K("reason.invalid") }
        end
        return result
    end

    Players.PlayerRemoving:Connect(function(player)
        lastCall[player] = nil
    end)
end

return RebirthService
