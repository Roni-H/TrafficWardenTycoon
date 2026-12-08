--!nonstrict
--[[
    StarterPackService - the Starter Pack, a Robux game pass (Config.StarterPack.GamePassId).
    Contents: Money, the exclusive StarterRacer car and a 4x money boost for 60 minutes of
    play time. Granted once per player (data.StarterPack.Granted), also when the pass was
    bought on the website (checked on join).

    StateService key "StarterPack" = { Owned, PassId, Price }. The offer window opens once
    per session for players who don't have it (remote StarterPackOpen), after the intro.
    While the pass id is 0, StarterPackBuy grants the pack in Studio only (testing).
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local Guard = require(script.Parent.Parent.Guard)

local K = Locale.token
local S = Config.StarterPack

local StarterPackService = {}

function StarterPackService.state(player)
    local data = DataService.get(player)
    return {
        Owned = data ~= nil and data.StarterPack ~= nil and data.StarterPack.Granted == true,
        PassId = S.GamePassId,
        Price = S.PriceRobux,
        Money = S.Money,
        Car = S.Car,
        Boost = S.Boost,
        TestMode = S.GamePassId == 0 and RunService:IsStudio(),
    }
end

local function grant(player)
    local data = DataService.get(player)
    if not data then
        return false
    end
    data.StarterPack = data.StarterPack or {}
    if data.StarterPack.Granted then
        return false
    end
    data.StarterPack.Granted = true
    EconomyService.addMoney(player, S.Money)
    EconomyService.addBoost(player, S.Boost.Multiplier, S.Boost.Minutes)
    local GearService = require(script.Parent.GearService)
    if not GearService.owns(player, S.Car) then
        GearService.grant(player, S.Car)
    end
    GameEvents.fire("StarterPackChanged", player)
    Remotes.get("Notify"):FireClient(player, K("starter.thanks", { amount = Format.money(S.Money) }))
    return true
end

function StarterPackService.setup(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    if S.GamePassId > 0 and not (data.StarterPack and data.StarterPack.Granted) then
        local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, S.GamePassId)
        if ok and owns then
            grant(player)
            return
        end
    end
    -- no pass yet: the offer opens by itself only in Studio (live it would say 'Coming soon')
    local onSale = S.GamePassId > 0 or RunService:IsStudio()
    if onSale and not (data.StarterPack and data.StarterPack.Granted) then
        -- the client shows it once the intro is over
        Remotes.get("StarterPackOpen"):FireClient(player)
    end
end

function StarterPackService.start()
    Remotes.getFunction("StarterPackBuy").OnServerInvoke = function(player)
        if StarterPackService.state(player).Owned then
            return { ok = false, reason = K("starter.owned") }
        end
        if S.GamePassId > 0 then
            MarketplaceService:PromptGamePassPurchase(player, S.GamePassId)
            return { ok = true, prompted = true }
        end
        if RunService:IsStudio() then
            grant(player)
            return { ok = true }
        end
        return { ok = false, reason = K("starter.soon") }
    end
    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
        -- A cheat can fire this event itself with purchased = true: ask Roblox before granting.
        if purchased and passId == S.GamePassId and S.GamePassId > 0 and Guard.ownsPass(player, passId) then
            grant(player)
        end
    end)
end

return StarterPackService
