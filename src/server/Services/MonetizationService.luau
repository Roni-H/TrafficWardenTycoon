--!nonstrict
--[[
    MonetizationService - Robux purchases (Shared/Monetization):

      Game passes   owned forever: data.Passes[id] = true, checked again on every join
                    (bought on the website too). Effects: money multiplier (player attribute
                    PassMoney, read by EconomyService.moneyMultiplier), luck and walk speed
                    (a StatService provider), offline earnings, quick-task perks
                    (GoalService reads data.Passes.ChiefOffice), pass-only cosmetics and cars
                    (Gear items with Pass = id go into data.Owned).
      Products      the ONE ProcessReceipt of the game. Every receipt is granted once
                    (data.Receipts). A product can hold several things (the Featured packs):
                    Cash (minutes of income), Boosts (Money -> EconomyService.addBoost, the
                    other kinds count down here in play time), Car, Levels, Legendary cars
                    (data.LegendaryCars, used one by one through the ForceRarity attribute
                    that ViolationService reads), Server (a money boost for everyone) and
                    Rain (minutes of income for everyone), Items (pets / auras: Gear ids,
                    put on at once when that slot is empty).
      grantRewards  the same contents for redeem codes and the parkour (no purchase).
      Free cash     FreeCash: 30 s of income every Monetization.FreeCooldownMinutes.
      Offline       on join, the staff's income for the time away (4 h at 30 %, or 8 h at
                    100 % with the pass), from data.LastSeen. CompanyService.payOffline pays
                    the staff's expected net income; the client's "while you were away" card
                    (OfflineController) asks for the report with the OfflineEarnings remote.

    StoreBuy(id) -> { ok, reason?, prompted? }. While an id is 0: Studio grants for free.
    ClientState key "Store" = { Passes, Boosts = { [kind] = { Seconds, Multiplier } },
    LegendaryCars, Income, FreeIn, TestMode }.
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
local Progression = require(Shared.Progression)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)
local Guard = require(script.Parent.Parent.Guard)

local K = Locale.token
local OFF = Monetization.Offline
local STAY = Monetization.StayOffer
local MAX_RECEIPTS = 200

local MonetizationService = {}

local passByGameId, itemByProductId = {}, {}
for _, pass in Monetization.Passes do
    if pass.PassId > 0 then
        passByGameId[pass.PassId] = pass
    end
end
for _, item in Monetization.Products do
    if item.ProductId > 0 then
        itemByProductId[item.ProductId] = item
    end
end

local lastIncome = {} -- [player] = income per minute last sent to the client

local function notify(player, message)
    Remotes.get("Notify"):FireClient(player, message)
end

local function notifyAll(message)
    Remotes.get("Notify"):FireAllClients(message)
end

local function changed(player)
    GameEvents.fire("StoreChanged", player)
end

function MonetizationService.hasPass(player, id)
    local data = DataService.get(player)
    return data ~= nil and data.Passes ~= nil and data.Passes[id] == true
end

-- Income per minute (Monetization.incomePerMinute): what cash packs and Money Rain pay.
function MonetizationService.income(player)
    local data = DataService.get(player)
    local ok, staff = pcall(function()
        return require(script.Parent.GoalService).income(player)
    end)
    return Monetization.incomePerMinute(data and data.Level or 1, if ok and type(staff) == "number" then staff else 0)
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
    -- the cosmetics and cars that come with it
    for itemId, item in Gear.byId do
        if item.Pass == id and not data.Owned[itemId] then
            data.Owned[itemId] = 1
        end
    end
    publish(player)
    StatService.refresh(player)
    GameEvents.fire("GearChanged", player)
    GameEvents.fire("QuestsChanged", player) -- ChiefOffice: a 4th quick task
    changed(player)
    if isNew and not quiet then
        notify(player, K("store.pass_thanks", { name = K("store." .. pass.Id .. ".name") }))
    end
    return true
end

-- Timed boosts ------------------------------------------------------------------------------

local function storeBoosts(data)
    data.StoreBoosts = data.StoreBoosts or {}
    local boosts = data.StoreBoosts
    -- saves from before the boost kinds: { LuckSeconds, LuckMultiplier }
    if boosts.LuckSeconds then
        if boosts.LuckSeconds > 0 then
            boosts.Luck = { Seconds = boosts.LuckSeconds, Multiplier = boosts.LuckMultiplier or 2 }
        end
        boosts.LuckSeconds, boosts.LuckMultiplier = nil, nil
    end
    return boosts
end

local function addBoost(player, data, kind, multiplier, minutes)
    if kind == "Money" then
        EconomyService.addBoost(player, multiplier, minutes)
        return
    end
    local boosts = storeBoosts(data)
    local boost = boosts[kind]
    -- same rule as EconomyService.addBoost: a stronger boost replaces, an equal one adds time
    if not boost or boost.Seconds <= 0 or multiplier > boost.Multiplier then
        boosts[kind] = { Seconds = minutes * 60, Multiplier = multiplier }
    else
        boost.Seconds += minutes * 60
    end
    StatService.refresh(player)
end

local function boostMultiplier(data, kind)
    local boost = data and data.StoreBoosts and data.StoreBoosts[kind]
    if type(boost) == "table" and (boost.Seconds or 0) > 0 then
        return boost.Multiplier or 1
    end
    return 1
end

-- Legendary cars: one ForceRarity at a time; ViolationService clears it when a car uses it.
local function armLegendary(player, data)
    if (data.LegendaryCars or 0) > 0 and not player:GetAttribute("ForceRarity") then
        player:SetAttribute("ForceRarity", "Legendary")
    end
end

-- Products ----------------------------------------------------------------------------------

local function payIncome(player, minutes)
    local amount = Monetization.cashFor(minutes, MonetizationService.income(player))
    if amount > 0 then
        EconomyService.addMoney(player, amount)
    end
    return amount
end

-- Gives a product's contents (also redeem codes and the parkour reward, see grantRewards).
-- Money = a flat amount; Items = Gear ids. Returns true when granted.
local function grantProduct(player, item, thanksKey)
    local data = DataService.get(player)
    if not data then
        return false
    end
    local parts = {}
    if item.Money and item.Money > 0 then
        EconomyService.addMoney(player, item.Money)
        table.insert(parts, Format.money(item.Money))
    end
    if item.Items then
        local GearService = require(script.Parent.GearService)
        for _, id in item.Items do
            if Gear.byId[id] then
                if not data.Owned[id] then
                    data.Owned[id] = 1
                    -- put it on straight away when nothing of that kind is in use yet
                    local slot = Gear.byId[id].Slot
                    local current = Gear.equippedIn(data.Equipped, slot)
                    if not current or current.None or current.Stock then
                        GearService.equip(player, id)
                    end
                end
                table.insert(parts, K("gear." .. id))
            end
        end
        GameEvents.fire("GearChanged", player)
    end
    if item.Cash then
        table.insert(parts, Format.money(payIncome(player, item.Cash)))
    end
    for _, boost in item.Boosts or {} do
        addBoost(player, data, boost.Kind, boost.Multiplier, boost.Minutes)
        table.insert(parts, K("store.thanks_boost", { kind = K("store.kind." .. boost.Kind), time = Monetization.timeToken(boost.Minutes) }))
    end
    if item.Car and Gear.byId[item.Car] then
        if not data.Owned[item.Car] then
            local GearService = require(script.Parent.GearService)
            GearService.grant(player, item.Car)
            GameEvents.fire("GearChanged", player)
        end
        table.insert(parts, K("gear." .. item.Car))
    end
    if item.Levels then
        local gained = require(script.Parent.ProgressionService).addLevels(player, item.Levels)
        if gained > 0 then
            table.insert(parts, K("store.thanks_levels", { n = gained }))
        end
    end
    if item.Legendary then
        data.LegendaryCars = (data.LegendaryCars or 0) + item.Legendary
        armLegendary(player, data)
        table.insert(parts, K("store.thanks_legendary", { n = item.Legendary }))
    end
    if item.Server then
        local boost = item.Server
        for _, other in Players:GetPlayers() do
            if DataService.get(other) then
                EconomyService.addBoost(other, boost.Multiplier, if other == player then boost.OwnMinutes else boost.Minutes)
            end
        end
        notifyAll(K("store.server_payday", { player = player.DisplayName, n = boost.Minutes }))
    end
    if item.Rain then
        for _, other in Players:GetPlayers() do
            if DataService.get(other) then
                local amount = payIncome(other, if other == player then item.Rain.OwnMinutes else item.Rain.Minutes)
                notify(other, K("store.server_rain", { player = player.DisplayName, amount = Format.money(amount) }))
            end
        end
    end
    if not item.Server and not item.Rain then
        local list = parts[1] or ""
        for index = 2, #parts do
            list = Locale.format("{a}, {b}", { a = list, b = parts[index] })
        end
        notify(player, K(thanksKey or (if item.Free then "store.free_thanks" else "store.thanks"), { list = list }))
    end
    changed(player)
    return true
end

-- The same contents outside a purchase: { Money?, Cash? (income minutes), Boosts?, Items?,
-- Car?, Levels?, Legendary? }. thanksKey: the notification ({list} = what was given).
function MonetizationService.grantRewards(player, rewards, thanksKey)
    return grantProduct(player, rewards, thanksKey)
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
        if not ok then
            warn("[Monetization] " .. tostring(granted))
        end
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

-- What the staff earned while the player was away. The report waits for the client's card.
local offlineReports = {} -- [player] = { Seconds, Amount, Staff, Capped, Hours, Percent, Pass }
local function payOffline(player, seconds)
    local data = DataService.get(player)
    if not seconds then
        if not data or not data.LastSeen then
            return
        end
        seconds = os.time() - data.LastSeen
    end
    if seconds < OFF.MinMinutes * 60 then
        return
    end
    local pass = MonetizationService.hasPass(player, "OfflineEarnings")
    local hours = if pass then OFF.PassHours else OFF.FreeHours
    local share = if pass then OFF.PassShare else OFF.FreeShare
    local paid = math.min(seconds, hours * 3600)
    local ok, amount, staff = pcall(function()
        return require(script.Parent.CompanyService).payOffline(player, paid, share)
    end)
    if not ok or type(amount) ~= "number" or amount <= 0 then
        return
    end
    offlineReports[player] = {
        Seconds = math.floor(seconds),
        Amount = amount,
        Staff = staff,
        Capped = seconds > paid,
        Hours = hours,
        Percent = math.floor(share * 100 + 0.5),
        Pass = pass,
    }
    player:SetAttribute("OfflineReport", os.clock()) -- the card asks for it
end

local function freeIn(data)
    return math.max((data.FreeCashAt or 0) - os.time(), 0)
end

function MonetizationService.state(player)
    local data = DataService.get(player)
    local boosts = {}
    if data then
        for kind, boost in storeBoosts(data) do
            if type(boost) == "table" and (boost.Seconds or 0) > 0 then
                boosts[kind] = { Seconds = boost.Seconds, Multiplier = boost.Multiplier }
            end
        end
    end
    local income = MonetizationService.income(player)
    lastIncome[player] = income
    return {
        Passes = data and data.Passes and table.clone(data.Passes) or {},
        Boosts = boosts,
        LegendaryCars = data and data.LegendaryCars or 0,
        Income = income,
        FreeIn = if data then freeIn(data) else 0,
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
        local effects = {}
        local bonus = {
            Luck = luck + boostMultiplier(data, "Luck") - 1,
            WalkSpeed = walk + boostMultiplier(data, "Walk") - 1,
            EmployeeOutput = boostMultiplier(data, "Staff") - 1,
            XpGain = boostMultiplier(data, "Xp") - 1,
        }
        for stat, value in bonus do
            if value ~= 0 then
                effects[stat] = { Bonus = value }
            end
        end
        return effects
    end)
end

-- "Don't go yet!" -------------------------------------------------------------------------
local joinedAt = {} -- [player] = os.clock() of the join (the offer needs some play first)

local function today()
    return os.time() // 86400
end

-- The offer as the client shows it. Available: not taken today and played long enough
-- (in Studio after 10 s, so it can be tested).
local function stayOffer(player)
    local data = DataService.get(player)
    if not data then
        return { Available = false }
    end
    local minPlay = if RunService:IsStudio() then 10 else STAY.MinPlayMinutes * 60
    local played = os.clock() - (joinedAt[player] or os.clock())
    return {
        Available = (data.StayOfferDay or 0) ~= today() and played >= minPlay,
        -- what the boost adds: income per minute x minutes x the extra multiplier
        Worth = Monetization.cashFor(STAY.Minutes * (STAY.Multiplier - 1), MonetizationService.income(player)),
        Minutes = STAY.Minutes,
        Multiplier = STAY.Multiplier,
    }
end

local function claimStayOffer(player)
    local data = DataService.get(player)
    if not data or not stayOffer(player).Available then
        return { ok = false }
    end
    data.StayOfferDay = today()
    EconomyService.addBoost(player, STAY.Multiplier, STAY.Minutes)
    return { ok = true }
end

function MonetizationService.setup(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    joinedAt[player] = os.clock()
    data.Passes = data.Passes or {}
    storeBoosts(data)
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
    armLegendary(player, data)
    -- a Legendary car used the ForceRarity: count it and arm the next one
    player:GetAttributeChangedSignal("ForceRarity"):Connect(function()
        local fresh = DataService.get(player)
        if fresh and player:GetAttribute("ForceRarity") == nil and (fresh.LegendaryCars or 0) > 0 then
            fresh.LegendaryCars -= 1
            armLegendary(player, fresh)
            changed(player)
        end
    end)
    StatService.refresh(player)
    -- the company and its staff are set up by now; pay what they earned meanwhile
    task.delay(6, function()
        if player.Parent then
            payOffline(player)
            data.LastSeen = os.time()
        end
    end)
    -- Studio-only test hook: the Player attribute DevOfflineHours = n pays n hours away now
    if game:GetService("RunService"):IsStudio() then
        player:GetAttributeChangedSignal("DevOfflineHours"):Connect(function()
            local hours = tonumber(player:GetAttribute("DevOfflineHours"))
            if hours and hours > 0 then
                payOffline(player, hours * 3600)
            end
        end)
    end
end

local function buyReason(player, item)
    local data = DataService.get(player)
    if item.IsPass and MonetizationService.hasPass(player, item.Id) then
        return K("store.owned")
    end
    if Monetization.itemsOwned(item, data.Owned) then
        return K("store.owned")
    end
    -- a level skip and nothing else is no use at the top level
    if item.Levels and not item.Cash and data.Level >= Progression.MaxLevel then
        return K("store.max_level")
    end
    if item.Free and freeIn(data) > 0 then
        local seconds = freeIn(data)
        return K("store.free_wait", { time = string.format("%d:%02d", seconds // 60, seconds % 60) })
    end
    return nil
end

function MonetizationService.start()
    MarketplaceService.ProcessReceipt = processReceipt

    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, gamePassId, purchased)
        local pass = passByGameId[gamePassId]
        -- A cheat can fire this event itself with purchased = true: ask Roblox before granting.
        if purchased and pass and Guard.ownsPass(player, gamePassId) then
            grantPass(player, pass.Id)
        end
    end)

    Remotes.getFunction("StoreBuy").OnServerInvoke = function(player, id)
        local item = type(id) == "string" and Monetization.byId[id]
        local data = DataService.get(player)
        if not item or not data then
            return { ok = false, reason = K("reason.invalid") }
        end
        local reason = buyReason(player, item)
        if reason then
            return { ok = false, reason = reason }
        end
        if item.Free then
            data.FreeCashAt = os.time() + Monetization.FreeCooldownMinutes * 60
            grantProduct(player, item)
            return { ok = true }
        end
        if item.IsPass then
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

    GameEvents.on("LevelUp", function(player)
        changed(player) -- cash packs grow with the level
    end)

    -- store boosts count down while the player plays; LastSeen is kept fresh for offline pay
    task.spawn(function()
        local tick = 0
        while true do
            task.wait(1)
            tick += 1
            for _, player in Players:GetPlayers() do
                local data = DataService.get(player)
                if not data then
                    continue
                end
                local ended, any = false, false
                for kind, boost in storeBoosts(data) do
                    if type(boost) == "table" and (boost.Seconds or 0) > 0 then
                        any = true
                        boost.Seconds = math.max(boost.Seconds - 1, 0)
                        if boost.Seconds == 0 then
                            data.StoreBoosts[kind] = nil
                            ended = true
                        end
                    end
                end
                if ended then
                    StatService.refresh(player)
                    changed(player)
                elseif any and tick % 30 == 0 then
                    changed(player) -- the client counts down between updates
                end
                if tick % 30 == 0 then
                    data.LastSeen = os.time()
                    -- staff hired / sent home: cash packs show the new amounts
                    if not any and lastIncome[player] ~= MonetizationService.income(player) then
                        changed(player)
                    end
                end
            end
        end
    end)
    -- "While you were away": handed to the client's card once
    Remotes.getFunction("OfflineEarnings").OnServerInvoke = function(player)
        local report = offlineReports[player]
        offlineReports[player] = nil
        return report
    end
    Remotes.getFunction("StayOffer").OnServerInvoke = function(player, action)
        if action == "claim" then
            return claimStayOffer(player)
        end
        return stayOffer(player)
    end
    Players.PlayerRemoving:Connect(function(player)
        lastIncome[player] = nil
        offlineReports[player] = nil
        joinedAt[player] = nil
        local data = DataService.get(player)
        if data then
            data.LastSeen = os.time()
        end
    end)
end

return MonetizationService
