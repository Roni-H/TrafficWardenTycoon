--!nonstrict
--[[
    EconomyService - the ONLY place that changes a player's money / ticket count.
    Mirrors values into `leaderstats` so the default leaderboard and the HUD can show them
    (also the rank and level, which other services own).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Rebirth = require(ReplicatedStorage.Shared.Rebirth)

local DataService = require(script.Parent.DataService)
local Guard = require(script.Parent.Parent.Guard)
local GameEvents = require(script.Parent.Parent.GameEvents)

local EconomyService = {}

local BOOST_DRIFT = 2 -- seconds the client's end time may be off before it is sent again

-- The money boost is shown as attributes MoneyBoost (multiplier) and MoneyBoostEnds (server
-- clock, Workspace:GetServerTimeNow()). The client counts down to MoneyBoostEnds itself, so
-- the attributes replicate only when a boost starts, grows, drifts or ends - not every second.
local function publishBoost(player, boost)
    local seconds = boost and boost.MoneySeconds or 0
    if seconds > 0 then
        player:SetAttribute("MoneyBoost", boost.MoneyMultiplier)
        player:SetAttribute("MoneyBoostEnds", Workspace:GetServerTimeNow() + seconds)
    else
        player:SetAttribute("MoneyBoost", nil)
        player:SetAttribute("MoneyBoostEnds", nil)
    end
end

local function setStat(player, statName, value)
    local leaderstats = player:FindFirstChild("leaderstats")
    local stat = leaderstats and leaderstats:FindFirstChild(statName)
    if stat then
        stat.Value = value
    end
end

local function rankText(count): string
    local rank = Rebirth.rank(count)
    return rank.Icon .. " " .. rank.Id -- the player list is the same for everyone: English name
end

-- Priority sets the column order (higher = further left); IsPrimary = the stat the list sorts by.
local function stat(parent, className, name, value, priority, primary)
    local object = Instance.new(className)
    object.Name = name
    object.Value = value
    local order = Instance.new("NumberValue")
    order.Name = "Priority"
    order.Value = priority
    order.Parent = object
    if primary then
        local isPrimary = Instance.new("BoolValue")
        isPrimary.Name = "IsPrimary"
        isPrimary.Value = true
        isPrimary.Parent = object
    end
    object.Parent = parent
    return object
end

-- Call once after the player's data has loaded. Player list columns: Rank, Level, Money
-- (sorted by money), Tickets.
function EconomyService.setup(player, data)
    local leaderstats = Instance.new("Folder")
    leaderstats.Name = "leaderstats"
    stat(leaderstats, "StringValue", "Rank", rankText(data.Rebirths), 4)
    stat(leaderstats, "IntValue", "Level", data.Level or 1, 3)
    stat(leaderstats, "NumberValue", "Money", data.Money, 2, true) -- IntValue would overflow at 2^31
    stat(leaderstats, "IntValue", "Tickets", data.TotalTickets, 1)
    leaderstats.Parent = player
end

-- Every amount passes through here: NaN or inf (from a bad formula or a value a client
-- slipped in) would compare false everywhere and poison the saved balance for good.
local function whole(amount): number?
    local number = Guard.finite(amount)
    return number and math.floor(number)
end

function EconomyService.getMoney(player): number
    local data = DataService.get(player)
    return data and data.Money or 0
end

function EconomyService.addMoney(player, amount: number): boolean
    local data = DataService.get(player)
    amount = whole(amount)
    if not data or not amount or amount <= 0 then
        return false
    end
    data.Money += amount
    setStat(player, "Money", data.Money)
    GameEvents.fire("MoneyChanged", player)
    return true
end

-- Returns true and deducts the amount if the player can afford it.
function EconomyService.spend(player, amount: number): boolean
    local data = DataService.get(player)
    amount = whole(amount)
    if not data or not amount or amount < 0 or data.Money < amount then
        return false
    end
    data.Money -= amount
    setStat(player, "Money", data.Money)
    GameEvents.fire("MoneyChanged", player)
    return true
end

-- Running costs (salaries, upkeep, refunds) that must be paid even when the player can't
-- afford them: the balance may go negative (company debt). Purchases use spend() instead.
function EconomyService.charge(player, amount: number): boolean
    local data = DataService.get(player)
    amount = whole(amount)
    if not data or not amount or amount <= 0 then
        return false
    end
    data.Money -= amount
    setStat(player, "Money", data.Money)
    GameEvents.fire("MoneyChanged", player)
    return true
end

-- Timed money boost (daily reward, Starter Pack): x multiplier on ticket money while
-- MoneySeconds of play time are left.
function EconomyService.moneyMultiplier(player): number
    -- game passes (VIP, 2x Money) multiply on top of any timed boost (MonetizationService)
    local passes = player:GetAttribute("PassMoney")
    local pass = if type(passes) == "number" and passes > 0 then passes else 1
    local data = DataService.get(player)
    -- the rank from promotions (rebirth) is permanent and multiplies on top of the rest
    local rank = Rebirth.multiplier(data and data.Rebirths or 0)
    local boost = data and data.Boosts
    if boost and (boost.MoneySeconds or 0) > 0 then
        return math.max(boost.MoneyMultiplier or 1, 1) * pass * rank
    end
    return pass * rank
end

-- Promotion (RebirthService): money starts over. The rank's Cost is part of what is lost.
function EconomyService.resetForRebirth(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    data.Money = Config.Economy.StartingMoney
    setStat(player, "Money", data.Money)
    GameEvents.fire("MoneyChanged", player)
end

-- Adds play time to the money boost; a stronger boost replaces a weaker one.
function EconomyService.addBoost(player, multiplier: number, minutes: number)
    local data = DataService.get(player)
    multiplier, minutes = Guard.finite(multiplier), Guard.finite(minutes)
    if not data or not multiplier or not minutes or multiplier < 1 or minutes <= 0 then
        return
    end
    data.Boosts = data.Boosts or { MoneyMultiplier = 1, MoneySeconds = 0 }
    local boost = data.Boosts
    if (boost.MoneySeconds or 0) <= 0 or multiplier > (boost.MoneyMultiplier or 1) then
        boost.MoneyMultiplier = multiplier
        boost.MoneySeconds = minutes * 60
    else
        boost.MoneySeconds += minutes * 60
    end
    publishBoost(player, boost)
end

function EconomyService.recordTicket(player, reward: number)
    local data = DataService.get(player)
    if not data then
        return
    end
    data.TotalTickets += 1
    setStat(player, "Tickets", data.TotalTickets)
    GameEvents.fire("TicketsChanged", player)
    -- In a company party the money goes (partly) to the owner's company.
    local ok, owner, toOwner, keep = pcall(function()
        return require(script.Parent.PartyService).splitReward(player, reward)
    end)
    if ok and owner then
        EconomyService.addMoney(owner, toOwner)
        if keep > 0 then
            EconomyService.addMoney(player, keep)
        end
        GameEvents.fire("PartyEarned", owner, player, toOwner)
        return
    end
    EconomyService.addMoney(player, reward)
end

function EconomyService.start()
    -- the money boost counts down only while the player is in the game
    task.spawn(function()
        local last = os.clock()
        while true do
            task.wait(1)
            -- count the real time waited: task.wait(1) is never exactly one second
            local now = os.clock()
            local elapsed = now - last
            last = now
            local serverNow = Workspace:GetServerTimeNow()
            for _, player in Players:GetPlayers() do
                local data = DataService.get(player)
                local boost = data and data.Boosts
                if boost and (boost.MoneySeconds or 0) > 0 then
                    boost.MoneySeconds = math.max(boost.MoneySeconds - elapsed, 0)
                    local ends = player:GetAttribute("MoneyBoostEnds")
                    -- just joined (no attribute yet), ended, or drifted: send it again
                    if
                        boost.MoneySeconds <= 0
                        or type(ends) ~= "number"
                        or math.abs(ends - (serverNow + boost.MoneySeconds)) > BOOST_DRIFT
                    then
                        publishBoost(player, boost)
                    end
                end
            end
        end
    end)
    GameEvents.on("TicketIssued", function(event)
        EconomyService.recordTicket(event.Player, event.Reward)
    end)
    -- the player list's Level and Rank columns follow ProgressionService / RebirthService
    GameEvents.on("ProgressChanged", function(player)
        local data = DataService.get(player)
        if data then
            setStat(player, "Level", data.Level or 1)
        end
    end)
    GameEvents.on("Rebirth", function(player, count)
        setStat(player, "Rank", rankText(count))
    end)
end

return EconomyService
