--!nonstrict
--[[
    TaskService - the bigger goals next to GoalService's three quick tasks:

      Daily        4 tasks, new ones every UTC day
      Weekly       4 bigger tasks, new ones every week (Monday 00:00 UTC)
      Achievements fixed milestones for the whole career (tickets, money, level, rare cars,
                   staff ...), each paid once
      Pinned       up to 3 task / achievement ids the player pinned: the HUD shows them first

    Progress comes from GameEvents; a finished task pays at once (money + XP) and says so in
    the notification bar. Saved in data.Tasks = { Day, Week, Daily, Weekly, Records,
    Achieved, Pinned }. ClientState key "Tasks" (StateService) is the public view.
    TaskAction("pin", id) toggles a pin.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local K = Locale.token

local TaskService = {}

local MAX_PINS = 3
local DAY = 86400
local WEEK = 7 * DAY
local WEEK_SHIFT = 3 * DAY -- 1 Jan 1970 was a Thursday: weeks start on Monday

local random = Random.new()
local lastMoney = {} -- [player] = number

-- Goal and money at level 1; both grow with the level when the tasks are made.
local DAILY = {
    { Kind = "Tickets", Goal = 15, Reward = 450, Xp = 120 },
    { Kind = "Earn", Goal = 2250, Reward = 400, Xp = 100 },
    { Kind = "Legal", Goal = 5, Reward = 350, Xp = 90 },
    { Kind = "Streak", Goal = 6, Reward = 450, Xp = 120 },
    { Kind = "Rare", Goal = 6, Reward = 600, Xp = 150 },
    { Kind = "Quests", Goal = 4, Reward = 550, Xp = 140 },
}
local WEEKLY = {
    { Kind = "Tickets", Goal = 120, Reward = 5250, Xp = 1200 },
    { Kind = "Earn", Goal = 22500, Reward = 4500, Xp = 1000 },
    { Kind = "Legal", Goal = 35, Reward = 3750, Xp = 900 },
    { Kind = "Streak", Goal = 15, Reward = 5250, Xp = 1200 },
    { Kind = "Rare", Goal = 40, Reward = 7500, Xp = 1500 },
    { Kind = "Quests", Goal = 25, Reward = 6000, Xp = 1400 },
}

-- Stat: a number in data.Tasks.Records, or "Level" / "Staff". Rarity: best tier index found.
local ACHIEVEMENTS = {
    { Id = "Tickets1", Stat = "Tickets", Goal = 10, Reward = 200, Icon = "\u{1F9FE}" },
    { Id = "Tickets2", Stat = "Tickets", Goal = 100, Reward = 1000, Icon = "\u{1F9FE}" },
    { Id = "Tickets3", Stat = "Tickets", Goal = 1000, Reward = 10000, Icon = "\u{1F9FE}" },
    { Id = "Tickets4", Stat = "Tickets", Goal = 10000, Reward = 100000, Icon = "\u{1F9FE}" },
    { Id = "Earn1", Stat = "Earned", Goal = 10000, Reward = 500, Icon = "\u{1F4B0}" },
    { Id = "Earn2", Stat = "Earned", Goal = 100000, Reward = 4000, Icon = "\u{1F4B0}" },
    { Id = "Earn3", Stat = "Earned", Goal = 1000000, Reward = 30000, Icon = "\u{1F4B0}" },
    { Id = "Legal1", Stat = "Legal", Goal = 25, Reward = 400, Icon = "\u{2705}" },
    { Id = "Legal2", Stat = "Legal", Goal = 250, Reward = 4000, Icon = "\u{2705}" },
    { Id = "Quests1", Stat = "Quests", Goal = 10, Reward = 500, Icon = "\u{1F3AF}" },
    { Id = "Quests2", Stat = "Quests", Goal = 100, Reward = 5000, Icon = "\u{1F3AF}" },
    { Id = "Level1", Stat = "Level", Goal = 5, Reward = 300, Icon = "\u{2B50}" },
    { Id = "Level2", Stat = "Level", Goal = 10, Reward = 1000, Icon = "\u{2B50}" },
    { Id = "Level3", Stat = "Level", Goal = 25, Reward = 8000, Icon = "\u{2B50}" },
    { Id = "Level4", Stat = "Level", Goal = 50, Reward = 50000, Icon = "\u{1F451}" },
    { Id = "Rare1", Stat = "BestRarity", Goal = 3, Reward = 1000, Icon = "\u{1F48E}", Rarity = "Rare" },
    { Id = "Rare2", Stat = "BestRarity", Goal = 5, Reward = 10000, Icon = "\u{1F31F}", Rarity = "Legendary" },
    { Id = "Rare3", Stat = "BestRarity", Goal = 6, Reward = 50000, Icon = "\u{1F3CE}\u{FE0F}", Rarity = "Exotic" },
    { Id = "Rare4", Stat = "BestRarity", Goal = 7, Reward = 250000, Icon = "\u{1F308}", Rarity = "Impossible" },
    { Id = "Staff1", Stat = "Staff", Goal = 1, Reward = 200, Icon = "\u{1F465}" },
    { Id = "Staff2", Stat = "Staff", Goal = 5, Reward = 3000, Icon = "\u{1F465}" },
    { Id = "Staff3", Stat = "Staff", Goal = 10, Reward = 15000, Icon = "\u{1F465}" },
    -- climb the Sky Runner tower (ParkourService also gives its exclusive pet and looks)
    { Id = "SkyRunner", Stat = "Parkour", Goal = 1, Reward = 5000, Icon = "\u{1F3D9}\u{FE0F}" },
}
local achievementsById = {}
for _, achievement in ACHIEVEMENTS do
    achievementsById[achievement.Id] = achievement
end

local function company()
    return require(script.Parent.CompanyService)
end
local function progression()
    return require(script.Parent.ProgressionService)
end

local function currentDay()
    return math.floor(os.time() / DAY)
end
local function currentWeek()
    return math.floor((os.time() + WEEK_SHIFT) / WEEK)
end

local function pick(pool, count, level, prefix)
    local list = table.clone(pool)
    for i = #list, 2, -1 do
        local j = random:NextInteger(1, i)
        list[i], list[j] = list[j], list[i]
    end
    local scale = 1 + (level - 1) * 0.08
    local tasks = {}
    for index = 1, math.min(count, #list) do
        local template = list[index]
        local goal = template.Goal
        if template.Kind == "Earn" then
            goal = math.floor(goal * scale / 100 + 0.5) * 100
        elseif template.Kind == "Tickets" or template.Kind == "Legal" then
            goal = math.floor(goal * (1 + (level - 1) * 0.02) + 0.5)
        end
        table.insert(tasks, {
            Id = prefix .. index,
            Kind = template.Kind,
            Goal = goal,
            Progress = 0,
            Reward = math.floor(template.Reward * scale / 10 + 0.5) * 10,
            Xp = math.floor(template.Xp * (1 + (level - 1) * 0.04) + 0.5),
            Done = false,
        })
    end
    return tasks
end

-- The player's task data, with new daily / weekly tasks when the day / week changed.
local function stateOf(player)
    local data = DataService.get(player)
    if not data then
        return nil
    end
    local tasks = data.Tasks
    if type(tasks) ~= "table" then
        tasks = { Records = {}, Achieved = {}, Pinned = {} }
        data.Tasks = tasks
    end
    tasks.Records = tasks.Records or {}
    tasks.Achieved = tasks.Achieved or {}
    tasks.Pinned = tasks.Pinned or {}
    local level = data.Level or 1
    local day, week = currentDay(), currentWeek()
    if tasks.Day ~= day or type(tasks.Daily) ~= "table" then
        tasks.Day = day
        tasks.Daily = pick(DAILY, 4, level, "d" .. day .. "_")
    end
    if tasks.Week ~= week or type(tasks.Weekly) ~= "table" then
        tasks.Week = week
        tasks.Weekly = pick(WEEKLY, 4, level, "w" .. week .. "_")
    end
    return tasks, data
end

-- Changes are gathered and sent at most twice a second (money comes in many small steps),
-- and the achievements are checked in the same go.
local FLUSH_SECONDS = 0.5
local pendingFlush = {} -- [player] = true
local checkAchievements

local function changed(player)
    if pendingFlush[player] then
        return
    end
    pendingFlush[player] = true
    task.delay(FLUSH_SECONDS, function()
        pendingFlush[player] = nil
        if player.Parent then
            checkAchievements(player)
            GameEvents.fire("TasksChanged", player)
        end
    end)
end

local function statValue(player, tasks, data, stat)
    if stat == "Level" then
        return data.Level or 1
    elseif stat == "Staff" then
        local ok, count = pcall(function()
            return company().employeeCount(player)
        end)
        return if ok then count else 0
    elseif stat == "Parkour" then
        return type(data.Parkour) == "table" and data.Parkour.Runs or 0
    end
    return tasks.Records[stat] or 0
end

local function pay(player, reward, xp, message)
    if reward > 0 then
        EconomyService.addMoney(player, reward)
    end
    if xp and xp > 0 then
        pcall(function()
            progression().addXp(player, xp)
        end)
    end
    Remotes.get("Notify"):FireClient(player, message)
end

function checkAchievements(player)
    local tasks, data = stateOf(player)
    if not tasks then
        return
    end
    for _, achievement in ACHIEVEMENTS do
        if not tasks.Achieved[achievement.Id] and statValue(player, tasks, data, achievement.Stat) >= achievement.Goal then
            tasks.Achieved[achievement.Id] = os.time()
            pay(player, achievement.Reward, 0, K("task.achieved", {
                name = K("ach." .. achievement.Stat, { n = achievement.Goal, rarity = if achievement.Rarity then K("rarity." .. achievement.Rarity) else "" }),
                amount = "$" .. achievement.Reward,
            }))
            changed(player)
        end
    end
end

-- kind: task kind; record: Records key (or nil); amount: how much
local function progress(player, kind, amount, record)
    local tasks = stateOf(player)
    if not tasks then
        return
    end
    if record then
        tasks.Records[record] = (tasks.Records[record] or 0) + amount
    end
    for _, list in { tasks.Daily, tasks.Weekly } do
        for _, task in list do
            if task.Kind == kind and not task.Done then
                task.Progress = math.min(task.Progress + amount, task.Goal)
                if task.Progress >= task.Goal then
                    task.Done = true
                    local weekly = list == tasks.Weekly
                    pay(player, task.Reward, task.Xp, K(if weekly then "task.weekly_done" else "task.daily_done", { amount = "$" .. task.Reward, xp = task.Xp }))
                    progress(player, "_", 1, "TasksDone")
                end
            end
        end
    end
    changed(player) -- also checks the achievements
end

local function resetStreaks(player)
    local tasks = stateOf(player)
    if not tasks then
        return
    end
    for _, list in { tasks.Daily, tasks.Weekly } do
        for _, task in list do
            if task.Kind == "Streak" and not task.Done and task.Progress > 0 then
                task.Progress = 0
            end
        end
    end
    changed(player)
end

local function title(task)
    return K("task." .. task.Kind, { n = task.Goal, amount = if task.Kind == "Earn" then "$" .. task.Goal else task.Goal })
end

-- Public view (ClientState "Tasks").
function TaskService.viewFor(player)
    local tasks, data = stateOf(player)
    if not tasks then
        return nil
    end
    local view = { Daily = {}, Weekly = {}, Achievements = {}, Pinned = {}, DayEnds = (currentDay() + 1) * DAY, WeekEnds = (currentWeek() + 1) * WEEK - WEEK_SHIFT }
    local byId = {}
    for _, pair in { { tasks.Daily, view.Daily }, { tasks.Weekly, view.Weekly } } do
        for _, task in pair[1] do
            local entry = { Id = task.Id, Title = title(task), Progress = task.Progress, Goal = task.Goal, Reward = task.Reward, Xp = task.Xp, Done = task.Done, Weekly = pair[2] == view.Weekly }
            table.insert(pair[2], entry)
            byId[task.Id] = entry
        end
    end
    for _, achievement in ACHIEVEMENTS do
        local entry = {
            Id = achievement.Id,
            Icon = achievement.Icon,
            Title = K("ach." .. achievement.Stat, { n = achievement.Goal, rarity = if achievement.Rarity then K("rarity." .. achievement.Rarity) else "" }),
            Progress = math.min(statValue(player, tasks, data, achievement.Stat), achievement.Goal),
            Goal = achievement.Goal,
            Reward = achievement.Reward,
            Xp = 0,
            Done = tasks.Achieved[achievement.Id] ~= nil,
            Achievement = true,
        }
        table.insert(view.Achievements, entry)
        byId[achievement.Id] = entry
    end
    -- pins that no longer exist (yesterday's tasks) drop out
    local kept = {}
    for _, id in tasks.Pinned do
        if byId[id] then
            table.insert(kept, id)
            local pinned = table.clone(byId[id])
            pinned.Pinned = true
            table.insert(view.Pinned, pinned)
        end
    end
    tasks.Pinned = kept
    for _, entry in byId do
        entry.IsPinned = table.find(kept, entry.Id) ~= nil
    end
    return view
end

function TaskService.start()
    GameEvents.on("TicketIssued", function(event)
        local player = event.Player
        progress(player, "Tickets", 1, "Tickets")
        progress(player, "Streak", 1)
        if (event.Rarity or 1) >= 2 then
            progress(player, "Rare", 1, "RareCars")
        end
        local tasks = stateOf(player)
        if tasks and (event.Rarity or 1) > (tasks.Records.BestRarity or 0) then
            tasks.Records.BestRarity = event.Rarity
            changed(player)
        end
    end)
    GameEvents.on("LegalCarCleared", function(player)
        progress(player, "Legal", 1, "Legal")
        progress(player, "Streak", 1)
    end)
    GameEvents.on("TicketRejected", function(player)
        resetStreaks(player)
    end)
    GameEvents.on("QuestCompleted", function(player)
        progress(player, "Quests", 1, "Quests")
    end)
    GameEvents.on("ParkourFinished", function(player)
        changed(player) -- the SkyRunner achievement
    end)
    GameEvents.on("MoneyChanged", function(player)
        if typeof(player) ~= "Instance" then
            return
        end
        local money = EconomyService.getMoney(player)
        local before = lastMoney[player]
        lastMoney[player] = money
        if before and money > before then
            progress(player, "Earn", money - before, "Earned")
        end
    end)
    for _, name in { "ProgressChanged", "CompanyChanged" } do
        GameEvents.on(name, function(player)
            if typeof(player) == "Instance" then
                changed(player) -- level / staff achievements, batched
            end
        end)
    end
    Players.PlayerRemoving:Connect(function(player)
        lastMoney[player] = nil
        pendingFlush[player] = nil
    end)

    Remotes.getFunction("TaskAction").OnServerInvoke = function(player, action, id)
        local tasks = stateOf(player)
        if not tasks or action ~= "pin" or type(id) ~= "string" then
            return { ok = false, reason = K("reason.invalid") }
        end
        local index = table.find(tasks.Pinned, id)
        if index then
            table.remove(tasks.Pinned, index)
            changed(player)
            return { ok = true, reason = K("task.unpinned") }
        end
        local exists = achievementsById[id] ~= nil
        for _, list in { tasks.Daily, tasks.Weekly } do
            for _, task in list do
                if task.Id == id then
                    exists = true
                end
            end
        end
        if not exists then
            return { ok = false, reason = K("reason.invalid") }
        end
        if #tasks.Pinned >= MAX_PINS then
            table.remove(tasks.Pinned, 1) -- the oldest pin makes room
        end
        table.insert(tasks.Pinned, id)
        changed(player)
        return { ok = true, reason = K("task.pinned") }
    end

    -- a new day starts while people play: refresh their tasks
    task.spawn(function()
        local day = currentDay()
        while true do
            task.wait(30)
            if currentDay() ~= day then
                day = currentDay()
                for _, player in Players:GetPlayers() do
                    changed(player)
                end
            end
        end
    end)
end

return TaskService
