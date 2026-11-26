--!nonstrict
--[[
    DailyService - daily login streak. One claim per UTC day. Claiming on the day after the
    last claim continues the streak, a missed day starts it again from day 1, and after
    day 7 the week starts over. Rewards: Config.Daily.Rewards (day 7 is the big one).

    StateService key "Daily" = { Day, Streak, CanClaim, Rewards (with money scaled) }.
    The window opens by itself when the player joins and can claim (remote DailyRewardOpen).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local K = Locale.token
local D = Config.Daily

local DailyService = {}

local function today()
    return math.floor(os.time() / 86400)
end

local function scaled(money, level)
    return math.floor(money * (1 + (level or 1) * D.LevelScale) / 10 + 0.5) * 10
end

-- Which day the next claim would be (1..7) and whether it can be claimed now.
local function nextDay(daily)
    local day = today()
    if daily.LastDay == day then
        return daily.Streak, false
    end
    if daily.LastDay == day - 1 and daily.Streak < #D.Rewards then
        return daily.Streak + 1, true
    end
    return 1, true
end

function DailyService.state(player)
    local data = DataService.get(player)
    if not data then
        return nil
    end
    data.Daily = data.Daily or { Streak = 0, LastDay = 0 }
    local day, canClaim = nextDay(data.Daily)
    local rewards = {}
    for index, reward in D.Rewards do
        rewards[index] = {
            Money = scaled(reward.Money or 0, data.Level),
            Xp = reward.Xp,
            Car = reward.Car,
            Boost = reward.Boost,
            Big = reward.Big,
        }
    end
    return {
        Day = day, -- the day shown as "today"
        CanClaim = canClaim,
        Streak = data.Daily.Streak,
        Rewards = rewards,
        SecondsToNext = (today() + 1) * 86400 - os.time(),
    }
end

local function claim(player)
    local data = DataService.get(player)
    if not data then
        return { ok = false, reason = K("reason.invalid") }
    end
    local day, canClaim = nextDay(data.Daily)
    if not canClaim then
        return { ok = false, reason = K("daily.already") }
    end
    local reward = D.Rewards[day]
    data.Daily.Streak = day
    data.Daily.LastDay = today()
    local money = scaled(reward.Money or 0, data.Level)
    if money > 0 then
        EconomyService.addMoney(player, money)
    end
    if reward.Xp then
        pcall(function()
            require(script.Parent.ProgressionService).addXp(player, reward.Xp)
        end)
    end
    if reward.Boost then
        EconomyService.addBoost(player, reward.Boost.Multiplier, reward.Boost.Minutes)
    end
    if reward.Car then
        local GearService = require(script.Parent.GearService)
        if not GearService.owns(player, reward.Car) then
            GearService.grant(player, reward.Car)
        end
    end
    GameEvents.fire("DailyChanged", player)
    return { ok = true, day = day, money = money, reason = K("daily.claimed", { day = day, amount = Format.money(money) }) }
end

function DailyService.setup(player)
    local state = DailyService.state(player)
    if state and state.CanClaim then
        task.delay(6, function()
            if player.Parent then
                Remotes.get("DailyRewardOpen"):FireClient(player, state)
            end
        end)
    end
end

function DailyService.start()
    Remotes.getFunction("DailyClaim").OnServerInvoke = claim
    -- a new UTC day while playing
    task.spawn(function()
        local last = today()
        while true do
            task.wait(30)
            if today() ~= last then
                last = today()
                for _, player in Players:GetPlayers() do
                    GameEvents.fire("DailyChanged", player)
                end
            end
        end
    end)
end

return DailyService
