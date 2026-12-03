--!nonstrict
--[[
    GoalService - what the HUD shows the player to aim for (phase 8, "always a next thing"):

      Quests   three small tasks at a time, four with the ChiefOffice pass (write tickets, earn money, spot legal cars,
               a streak of correct calls). Done -> money + XP, a new one replaces it.
               QuestSkip(id) swaps one (once a minute, every 30 s with the pass).
      NextGoal the next big purchase: a desk, the first employee, a patrol car, the next
               area... with its price, so the HUD can show "$147 / $1,100".
      Income   money per real minute from the staff (estimate for "+$X/min").

    All three are ClientState keys (StateService GETTERS below are added by GoalService).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Monetization = require(Shared.Monetization)
local Gear = require(Shared.Gear)
local HQCatalog = require(Shared.HQCatalog)
local HQLayout = require(Shared.HQLayout)
local Locale = require(Shared.Locale)
local Onboarding = require(Shared.Onboarding)
local PlotLayout = require(Shared.PlotLayout)
local Progression = require(Shared.Progression)
local Remotes = require(Shared.Remotes)
local Secrets = require(Shared.Secrets)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local K = Locale.token
local C = Config.Company

local GoalService = {}

local random = Random.new()
local lastMoney = {} -- [player] = number
local skipAt = {} -- [player] = os.clock()
-- Quick task count and skip cooldown: Monetization.Quests, or the ChiefOffice game pass.
local CHIEF = Monetization.byId.ChiefOffice

local KINDS = {
    { Kind = "Tickets", Goals = { 3, 5, 8 }, Reward = 60, Xp = 25 },
    { Kind = "Earn", Goals = { 200, 400, 800 }, Reward = 80, Xp = 25 },
    { Kind = "Legal", Goals = { 1, 2, 3 }, Reward = 70, Xp = 30, MinLevel = 1 },
    { Kind = "Streak", Goals = { 3, 4, 5 }, Reward = 90, Xp = 35, MinLevel = 2 },
}

local function company()
    return require(script.Parent.CompanyService)
end
local function progression()
    return require(script.Parent.ProgressionService)
end

local function levelOf(data)
    return data and data.Level or 1
end

local function newQuest(data, avoidKind)
    local level = levelOf(data)
    local pool = {}
    for _, kind in KINDS do
        if level >= (kind.MinLevel or 1) and kind.Kind ~= avoidKind then
            local taken = false
            for _, quest in data.Quests do
                if quest.Kind == kind.Kind and not quest.Done then
                    taken = true
                end
            end
            if not taken then
                table.insert(pool, kind)
            end
        end
    end
    if #pool == 0 then
        pool = KINDS
    end
    local kind = pool[random:NextInteger(1, #pool)]
    local scale = 1 + (level - 1) * 0.12
    local goal = kind.Goals[random:NextInteger(1, #kind.Goals)]
    if kind.Kind == "Earn" then
        goal = math.floor(goal * scale / 50 + 0.5) * 50
    end
    data.QuestSerial = (data.QuestSerial or 0) + 1
    return {
        Id = "q" .. data.QuestSerial,
        Kind = kind.Kind,
        Goal = goal,
        Progress = 0,
        Reward = math.floor(kind.Reward * scale * (if kind.Kind == "Earn" then 1 else goal / kind.Goals[1]) + 0.5),
        Xp = math.floor(kind.Xp * (1 + (level - 1) * 0.05) + 0.5),
        Done = false,
    }
end

local function hasChief(data)
    return data.Passes ~= nil and data.Passes.ChiefOffice == true
end

local function questCount(data)
    return if hasChief(data) then CHIEF.Quests else Monetization.Quests.Count
end

local function skipCooldown(data)
    return if hasChief(data) then CHIEF.SkipSeconds else Monetization.Quests.SkipSeconds
end

local function ensureQuests(data)
    data.Quests = data.Quests or {}
    while #data.Quests < questCount(data) do
        table.insert(data.Quests, newQuest(data))
    end
end

-- Public form for the HUD: adds the title token.
local function questsFor(player)
    local data = DataService.get(player)
    if not data then
        return nil
    end
    ensureQuests(data)
    local list = {}
    for _, quest in data.Quests do
        local title = K("quest." .. quest.Kind, {
            n = quest.Goal,
            amount = if quest.Kind == "Earn" then "$" .. quest.Goal else quest.Goal,
        })
        table.insert(list, {
            Id = quest.Id,
            Title = title,
            Progress = math.min(quest.Progress, quest.Goal),
            Goal = quest.Goal,
            Reward = quest.Reward,
            Xp = quest.Xp,
            Done = quest.Done,
        })
    end
    return list
end
GoalService.questsFor = questsFor

local function changed(player)
    GameEvents.fire("QuestsChanged", player)
end

local function complete(player, data, quest)
    quest.Done = true
    EconomyService.addMoney(player, quest.Reward)
    pcall(function()
        progression().addXp(player, quest.Xp)
    end)
    Remotes.get("Notify"):FireClient(player, K("quest.done", { amount = "$" .. quest.Reward, xp = quest.Xp }))
    GameEvents.fire("QuestCompleted", player)
    changed(player)
    task.delay(2.5, function()
        local fresh = DataService.get(player)
        if not fresh then
            return
        end
        for index, other in fresh.Quests do
            if other == quest then
                fresh.Quests[index] = newQuest(fresh, quest.Kind)
                changed(player)
                break
            end
        end
    end)
end

local function bump(player, kind, amount)
    local data = DataService.get(player)
    if not data then
        return
    end
    ensureQuests(data)
    local any = false
    for _, quest in data.Quests do
        if not quest.Done and quest.Kind == kind then
            quest.Progress += amount
            any = true
            if quest.Progress >= quest.Goal then
                complete(player, data, quest)
            end
        end
    end
    if any then
        changed(player)
    end
end

local function resetStreak(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    for _, quest in data.Quests or {} do
        if quest.Kind == "Streak" and not quest.Done and quest.Progress > 0 then
            quest.Progress = 0
            changed(player)
        end
    end
end

-- Next goal --------------------------------------------------------------------------------

local function workstationCount(data)
    return HQLayout.count(data.HQ, "Workstation")
end

-- Levels 5-9 (Config.Juice.SafeCountdownGoal): instead of a plain "Reach level N", the goal
-- bar counts down to uncle's safe (Shared/Secrets), a reason to keep levelling. nil when off,
-- already open, at a party owner's office or before SafeCountdownFrom.
local function safeCountdown(player, data, level)
    local J = Config.Juice
    if not J.SafeCountdownGoal or level < (J.SafeCountdownFrom or 5) or PlotLayout.hqPlotOf(player) ~= PlotLayout.plotOf(player) then
        return nil
    end
    if Secrets.status("Safe", level, data.Secrets) ~= "Locked" then
        return nil
    end
    local safeLevel = Secrets.BY_ID.Safe.Level
    return { Title = K("goal.safe_countdown", { level = safeLevel }), Current = level, Target = safeLevel, Money = false }
end

function GoalService.nextGoal(player)
    local data = DataService.get(player)
    if not data then
        return nil
    end
    local money = data.Money or EconomyService.getMoney(player)
    local level = levelOf(data)
    local summary = company().summary(player)
    local staff = summary and summary.Staff and #summary.Staff or 0
    if workstationCount(data) == 0 then
        -- the first desk is free: just walk onto the green pad in the office
        return { Title = K("goal.desk_free"), Current = 0, Target = 1, Money = false }
    end
    if staff == 0 then
        -- the first warden is free too (blue pad behind the desk)
        return { Title = K("goal.hire_free"), Current = 0, Target = 1, Money = false }
    end
    -- the uncle's office: the next repair at the toolbox is the first thing to save for
    -- (Shared/Onboarding; the guide's Fixup step is the first one)
    local fixup = Onboarding.nextFixup(level, data.HQ.Fixups)
    if fixup and PlotLayout.hqPlotOf(player) == PlotLayout.plotOf(player) then
        return { Title = K("goal.fixup", { name = K("fixup." .. fixup.Id) }), Current = money, Target = fixup.Cost, Money = true }
    end
    -- one of uncle's secrets can be opened now (Shared/Secrets): go back to the office
    if Config.Secrets.Goal and PlotLayout.hqPlotOf(player) == PlotLayout.plotOf(player) then
        local id = Secrets.nextId(data.Secrets)
        if id and Secrets.status(id, level, data.Secrets) == "Ready" then
            return { Title = K("goal.secret." .. id), Current = 0, Target = 1, Money = false }
        end
    end
    -- only a car bought with money counts (a pass / Starter Pack / daily car is a bonus, the
    -- first patrol car is still the goal), the same rule as the guide (TutorialService)
    local ownsCar = false
    for _, car in Gear.Cars do
        if car.Cost > 0 and not car.Pass and not car.Exclusive and data.Owned[car.Id] then
            ownsCar = true
        end
    end
    if not ownsCar then
        local car = Gear.Cars[1]
        if level < car.Level then
            -- something to save for from the first minutes: early tickets pay more than the
            -- small upgrades cost, so the money bar shows the car's price before it unlocks
            return { Title = K("goal.save_car", { level = car.Level }), Current = money, Target = car.Cost, Money = true }
        end
        return { Title = K("goal.car"), Current = money, Target = car.Cost, Money = true }
    end
    for _, area in C.Areas do
        local state = summary and nil
        local unlocked = company().unlockedAreas(player)[area.Id]
        if not unlocked then
            if level < area.UnlockLevel then
                local countdown = area.UnlockLevel > Secrets.BY_ID.Safe.Level and safeCountdown(player, data, level)
                if countdown then
                    return countdown
                end
                return { Title = K("goal.level_area", { level = area.UnlockLevel, area = K("area." .. area.Id) }), Current = level, Target = area.UnlockLevel, Money = false }
            end
            return { Title = K("goal.area", { area = K("area." .. area.Id) }), Current = money, Target = area.UnlockCost, Money = true }
        end
        _ = state
    end
    if staff < workstationCount(data) then
        return { Title = K("goal.hire"), Current = money, Target = Progression.hireFee(1, staff), Money = true }
    end
    local countdown = safeCountdown(player, data, level)
    if countdown then
        return countdown
    end
    local nextLevel = math.min(level + 1, Config.Progression.MaxLevel)
    return { Title = K("goal.level", { level = nextLevel }), Current = level, Target = nextLevel, Money = false }
end

-- Money per real minute from staff on duty (an estimate: average ticket value).
function GoalService.income(player)
    local summary = company().summary(player)
    if not summary or not summary.Staff then
        return 0
    end
    local onDuty = 0
    for _, member in summary.Staff do
        if member.OnDuty then
            onDuty += 1
        end
    end
    if onDuty == 0 then
        return 0
    end
    local average = 0
    for _, violation in Config.Violations.Types do
        average += violation.Reward
    end
    average /= #Config.Violations.Types
    local hourSeconds = C.DayLengthMinutes * 60 / 24
    local perHour = onDuty * (C.BaseTicketsPerHour * average - C.Levels[1].Salary)
    return math.max(math.floor(perHour * 60 / hourSeconds + 0.5), 0)
end

function GoalService.start()
    GameEvents.on("TicketIssued", function(event)
        bump(event.Player, "Tickets", 1)
        bump(event.Player, "Streak", 1)
    end)
    GameEvents.on("LegalCarCleared", function(player)
        bump(player, "Legal", 1)
        bump(player, "Streak", 1)
    end)
    GameEvents.on("TicketRejected", function(player)
        resetStreak(player)
    end)
    GameEvents.on("MoneyChanged", function(player)
        local money = EconomyService.getMoney(player)
        local before = lastMoney[player]
        lastMoney[player] = money
        if before and money > before then
            bump(player, "Earn", money - before)
        end
        GameEvents.fire("GoalChanged", player)
    end)
    for _, event in { "CompanyChanged", "HQChanged", "ProgressChanged", "GearChanged", "SecretsChanged" } do
        GameEvents.on(event, function(player)
            GameEvents.fire("GoalChanged", player)
        end)
    end
    Players.PlayerRemoving:Connect(function(player)
        lastMoney[player] = nil
        skipAt[player] = nil
    end)

    Remotes.getFunction("QuestSkip").OnServerInvoke = function(player, id)
        local data = DataService.get(player)
        if not data or type(id) ~= "string" then
            return { ok = false, reason = K("reason.invalid") }
        end
        local now = os.clock()
        local cooldown = skipCooldown(data)
        if skipAt[player] and now - skipAt[player] < cooldown then
            return { ok = false, reason = K("quest.skip_wait", { s = math.ceil(cooldown - (now - skipAt[player])) }) }
        end
        for index, quest in data.Quests or {} do
            if quest.Id == id and not quest.Done then
                skipAt[player] = now
                data.Quests[index] = newQuest(data, quest.Kind)
                changed(player)
                return { ok = true }
            end
        end
        return { ok = false, reason = K("reason.invalid") }
    end
end

return GoalService
