--!nonstrict
--[[
    MonetizationService - Robux purchases (Shared/Monetization):

      Game passes   owned forever: data.Passes[id] = true, checked again on every join
                    (bought on the website too). Effects: money multiplier (player attribute
                    PassMoney, read by EconomyService.moneyMultiplier), luck and walk speed
                    (a StatService provider), offline earnings, pass-only cosmetics (Gear
                    items with Pass = id go into data.Owned).
      Products      the ONE ProcessReceipt of the game. Every receipt is granted once
                    (data.Receipts). Cash scales with the level; money boosts use
                    EconomyService.addBoost; luck boosts count down here (play time); a rare
                    spawn makes the next car near the player Legendary (attribute ForceRarity,
                    ViolationService).
      Offline       on join, the staff's income for the time away (2 h at 25 %, or 8 h at
                    100 % with the pass), from data.LastSeen.

    StoreBuy(id) -> { ok, reason?, prompted? }. While an id is 0: Studio grants for free.
    ClientState key "Store" = { Passes, LuckSeconds, LuckMultiplier, TestMode }.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Format = require(Shared.Format)
local Gear = require(Shared.Gear)
local Locale = require(Shared.Locale)
local Monetization = require(Shared.Monetization)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)

local K = Locale.token
local OFF = Monetization.Offline
local MAX_RECEIPTS = 200

local MonetizationService = {}

local passByGameId, itemByProductId = {}, {}
for _, pass in Monetization.Passes do
    if pass.PassId > 0 then
        passByGameId[pass.PassId] = pass
    end
end
for _, list in { Monetization.Cash, Monetization.Boosts } do
    for _, item in list do
        if item.ProductId > 0 then
            itemByProductId[item.ProductId] = item
        end
    end
end

local function notify(player, message)
    Remotes.get("Notify"):FireClient(player, message)
end

local function changed(player)
    GameEvents.fire("StoreChanged", player)
end

function MonetizationService.hasPass(player, id)
    local data = DataService.get(player)
    return data ~= nil and data.Passes ~= nil and data.Passes[id] == true
end

-- Player attributes the rest of the game reads (no require cycles).
local function publish(player)
    local money = 1
    for _, pass in Monetization.Passes do
        if MonetizationService.hasPass(player, pass.Id) and pass.Money then
            money *= pass.Money
        end
        player:SetAttribute("Pass_" .. pass.Id, MonetizationService.hasPass(player, pass.Id) or nil)
    end
    player:SetAttribute("PassMoney", if money ~= 1 then money else nil)
end

local function grantPass(player, id, quiet)
    local data = DataService.get(player)
    local pass = Monetization.byId[id]
    if not data or not pass or not pass.IsPass then
        return false
    end
    data.Passes = data.Passes or {}
    local isNew = not data.Passes[id]
    data.Passes[id] = true
    -- the cosmetics that come with it
    for itemId, item in Gear.byId do
        if item.Pass == id and not data.Owned[itemId] then
            data.Owned[itemId] = 1
        end
    end
    publish(player)
    StatService.refresh(player)
    GameEvents.fire("GearChanged", player)
    changed(player)
    if isNew and not quiet then
        notify(player, K("store.pass_thanks", { name = K("store." .. id .. ".name") }))
    end
    return true
end

local function luckBoost(data)
    local boost = data and data.StoreBoosts
    if boost and (boost.LuckSeconds or 0) > 0 then
        return boost.LuckMultiplier or 1
    end
    return 1
end

-- Gives a product's contents. Returns true when granted.
local function grantProduct(player, item)
    local data = DataService.get(player)
    if not data then
        return false
    end
    if item.Money then
        local amount = Monetization.cashFor(item, data.Level)
        EconomyService.addMoney(player, amount)
        notify(player, K("store.cash_thanks", { amount = Format.money(amount) }))
    elseif item.Kind == "Money" then
        EconomyService.addBoost(player, item.Multiplier, item.Minutes)
        notify(player, K("store.boost_thanks", { name = K("store." .. item.Id .. ".name"), n = item.Minutes }))
    elseif item.Kind == "Luck" then
        data.StoreBoosts = data.StoreBoosts or {}
        local boost = data.StoreBoosts
        if (boost.LuckSeconds or 0) <= 0 or item.Multiplier > (boost.LuckMultiplier or 1) then
            boost.LuckMultiplier = item.Multiplier
            boost.LuckSeconds = item.Minutes * 60
        else
            boost.LuckSeconds += item.Minutes * 60
        end
        player:SetAttribute("LuckBoost", boost.LuckMultiplier)
        StatService.refresh(player)
        notify(player, K("store.boost_thanks", { name = K("store." .. item.Id .. ".name"), n = item.Minutes }))
    elseif item.Kind == "Rare" then
        player:SetAttribute("ForceRarity", item.Rarity)
        notify(player, K("store.rare_thanks", { rarity = K("rarity." .. item.Rarity) }))
    end
    changed(player)
    return true
end

local function processReceipt(receipt)
    local player = Players:GetPlayerByUserId(receipt.PlayerId)
    local data = player and DataService.get(player)
    if not data then
        return Enum.ProductPurchaseDecision.NotProcessedYet -- Roblox tries again later
    end
    data.Receipts = data.Receipts or {}
    if data.Receipts[receipt.PurchaseId] then
        return Enum.ProductPurchaseDecision.PurchaseGranted
    end
    local item = itemByProductId[receipt.ProductId]
    if not item then
        warn("[Monetization] unknown product " .. tostring(receipt.ProductId))
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end
    local ok, granted = pcall(grantProduct, player, item)
    if not ok or not granted then
        return Enum.ProductPurchaseDecision.NotProcessedYet
    end
    data.Receipts[receipt.PurchaseId] = os.time()
    -- keep the list short: drop the oldest
    local count = 0
    for _ in data.Receipts do
        count += 1
    end
    if count > MAX_RECEIPTS then
        local oldestId, oldestTime = nil, math.huge
        for id, time in data.Receipts do
            if type(time) == "number" and time < oldestTime then
                oldestId, oldestTime = id, time
            end
        end
        if oldestId then
            data.Receipts[oldestId] = nil
        end
    end
    return Enum.ProductPurchaseDecision.PurchaseGranted
end

-- What the staff earned while the player was away.
local function payOffline(player)
    local data = DataService.get(player)
    if not data or not data.LastSeen then
        return
    end
    local minutes = (os.time() - data.LastSeen) / 60
    if minutes < OFF.MinMinutes then
        return
    end
    local pass = MonetizationService.hasPass(player, "OfflineEarnings")
    minutes = math.min(minutes, (if pass then OFF.PassHours else OFF.FreeHours) * 60)
    local ok, perMinute = pcall(function()
        return require(script.Parent.GoalService).income(player)
    end)
    if not ok or type(perMinute) ~= "number" or perMinute <= 0 then
        return
    end
    local amount = math.floor(perMinute * minutes * (if pass then OFF.PassShare else OFF.FreeShare))
    if amount > 0 then
        EconomyService.addMoney(player, amount)
        notify(player, K(if pass then "store.offline_pass" else "store.offline_free", {
            amount = Format.money(amount),
            time = string.format("%dh %02dm", minutes // 60, math.floor(minutes % 60)),
        }))
    end
end

function MonetizationService.state(player)
    local data = DataService.get(player)
    local boost = data and data.StoreBoosts or {}
    return {
        Passes = data and data.Passes and table.clone(data.Passes) or {},
        LuckSeconds = boost.LuckSeconds or 0,
        LuckMultiplier = boost.LuckMultiplier or 1,
        TestMode = RunService:IsStudio(),
    }
end

function MonetizationService.init()
    StatService.addProvider(function(player)
        local data = DataService.get(player)
        local luck, walk = 0, 0
        for _, pass in Monetization.Passes do
            if MonetizationService.hasPass(player, pass.Id) then
                luck += pass.Luck or 0
                walk += pass.WalkSpeed or 0
            end
        end
        luck += luckBoost(data) - 1
        local effects = {}
        if luck ~= 0 then
            effects.Luck = { Bonus = luck }
        end
        if walk ~= 0 then
            effects.WalkSpeed = { Bonus = walk }
        end
        return effects
    end)
end

function MonetizationService.setup(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    data.Passes = data.Passes or {}
    publish(player)
    -- owned passes get their cosmetics again (new items in an update), quietly
    for id in data.Passes do
        grantPass(player, id, true)
    end
    task.spawn(function()
        for _, pass in Monetization.Passes do
            if pass.PassId > 0 and not data.Passes[pass.Id] then
                local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, pass.PassId)
                if ok and owns then
                    grantPass(player, pass.Id)
                end
            end
        end
    end)
    if (data.StoreBoosts and data.StoreBoosts.LuckSeconds or 0) > 0 then
        player:SetAttribute("LuckBoost", data.StoreBoosts.LuckMultiplier)
    end
    -- the company and its staff are set up by now; pay what they earned meanwhile
    task.delay(6, function()
        if player.Parent then
            payOffline(player)
            data.LastSeen = os.time()
        end
    end)
end

function MonetizationService.start()
    MarketplaceService.ProcessReceipt = processReceipt

    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, purchased)
        local pass = passByGameId[gamePassId]
        if purchased and pass then
            grantPass(player, pass.Id)
        end
    end)

    Remotes.getFunction("StoreBuy").OnServerInvoke = function(player, id)
        local item = type(id) == "string" and Monetization.byId[id]
        if not item or not DataService.get(player) then
            return { ok = false, reason = K("reason.invalid") }
        end
        if item.IsPass then
            if MonetizationService.hasPass(player, item.Id) then
                return { ok = false, reason = K("store.owned") }
            end
            if item.PassId > 0 then
                MarketplaceService:PromptGamePassPurchase(player, item.PassId)
                return { ok = true, prompted = true }
            end
            if RunService:IsStudio() then
                grantPass(player, item.Id)
                return { ok = true }
            end
            return { ok = false, reason = K("store.soon") }
        end
        if item.ProductId > 0 then
            MarketplaceService:PromptProductPurchase(player, item.ProductId)
            return { ok = true, prompted = true }
        end
        if RunService:IsStudio() then
            grantProduct(player, item)
            return { ok = true }
        end
        return { ok = false, reason = K("store.soon") }
    end

    -- luck boosts count down while the player plays; LastSeen is kept fresh for offline pay
    task.spawn(function()
        local tick = 0
        while true do
            task.wait(1)
            tick += 1
            for _, player in Players:GetPlayers() do
                local data = DataService.get(player)
                local boost = data and data.StoreBoosts
                if boost and (boost.LuckSeconds or 0) > 0 then
                    boost.LuckSeconds = math.max(boost.LuckSeconds - 1, 0)
                    if boost.LuckSeconds == 0 then
                        player:SetAttribute("LuckBoost", nil)
                        StatService.refresh(player)
                        changed(player)
                    elseif boost.LuckSeconds % 15 == 0 then
                        changed(player)
                    end
                end
                if data and tick % 30 == 0 then
                    data.LastSeen = os.time()
                end
            end
        end
    end)
    Players.PlayerRemoving:Connect(function(player)
        local data = DataService.get(player)
        if data then
            data.LastSeen = os.time()
        end
    end)
end

return MonetizationService
