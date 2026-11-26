--!nonstrict
--[[
    TasksController - the Tasks window (Util/Window), opened from the HUD's tasks card:

      Next goal     the next big step (ClientState NextGoal; it used to be a bar on screen)
      Daily         4 tasks, new every day (countdown to the reset)
      Weekly        4 bigger tasks, new every week
      Achievements  career milestones, each paid once

    Every task and achievement has a pin button: pinned ones (max 3) are shown first in the
    HUD's tasks card. Data: ClientState "Tasks" (TaskService); pins: TaskAction("pin", id).
    UiBus: "ToggleTasks", state "TasksOpen".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local UiBus = require(Util:WaitForChild("UiBus"))
local Window = require(Util:WaitForChild("Window"))

local L, K = Locale.get, Locale.token

local TABS = { "Daily", "Weekly", "Achievements" }
local PURPLE, PURPLE_BG = Color3.fromRGB(160, 124, 255), Color3.fromRGB(44, 32, 88)

local TasksController = {}

local function timeLeft(seconds)
    seconds = math.max(0, math.floor(seconds))
    local days = seconds // 86400
    local hours = (seconds % 86400) // 3600
    local minutes = (seconds % 3600) // 60
    if days > 0 then
        return string.format("%dd %dh", days, hours)
    end
    return string.format("%dh %02dm", hours, minutes)
end

function TasksController.start()
    local T = Ui.Theme
    local window = Window.new({
        Name = "TasksMenu",
        Title = K("tasks.title"),
        Subtitle = K("tasks.subtitle"),
        Icon = "\u{1F4CB}",
        Accent = Color3.fromRGB(255, 196, 61),
        Size = Vector2.new(880, 680),
        OpenKey = "TasksOpen",
    })
    local scroll = Ui.scroll(window.Content)
    Ui.padding(scroll, 20, 24)

    -- Next goal card
    local goalCard = Ui.card(scroll, { LayoutOrder = 1 })
    Ui.text(goalCard, K("hud.next_goal"), 12, { Font = Enum.Font.GothamBlack, TextColor3 = T.Accent, LayoutOrder = 1 })
    local goalTitle = Ui.text(goalCard, "", 17, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 2 })
    local goalValue = Ui.text(goalCard, "", 13, { TextColor3 = T.SubText, LayoutOrder = 3 })
    local _, goalFill = Ui.bar(goalCard, 0, T.Accent, { Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 4 })

    -- Tabs
    local tabBar = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 2, Parent = scroll })
    Ui.list(tabBar, 8, Enum.FillDirection.Horizontal)
    local timer = Ui.text(tabBar, "", 12, {
        Size = UDim2.fromOffset(220, 40),
        TextColor3 = T.SubText,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
        LayoutOrder = 10,
    })
    local pages, tabButtons = {}, {}
    local current = TABS[1]
    local render
    local function showTab(id)
        current = id
        for tabId, page in pages do
            page.Visible = tabId == id
        end
        for tabId, button in tabButtons do
            local active = tabId == id
            button.BackgroundColor3 = if active then T.AmberBg else T.Tile
            button.TextColor3 = if active then T.Accent else T.SubText
        end
        if render then
            render()
        end
    end
    for index, id in TABS do
        tabButtons[id] = Ui.smallButton(tabBar, K("tasks.tab." .. id), nil, function()
            showTab(id)
        end, { LayoutOrder = index })
        local page = Ui.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 3,
            Visible = false,
            Parent = scroll,
        })
        Ui.list(page, 8)
        pages[id] = page
    end

    local pinRemote = Remotes.getFunction("TaskAction")
    local busy = false
    local function pin(id)
        if busy then
            return
        end
        busy = true
        task.spawn(function()
            local ok, result = pcall(pinRemote.InvokeServer, pinRemote, "pin", id)
            busy = false
            if not ok or type(result) ~= "table" then
                window.toast(K("reason.connection"), "bad")
            elseif result.reason then
                window.toast(result.reason, if result.ok then "good" else "bad")
            end
        end)
    end

    local function row(parent, entry, order)
        local frame = Ui.new("Frame", {
            BackgroundColor3 = if entry.Done then T.GreenBg else T.Card,
            BorderSizePixel = 0,
            Size = UDim2.new(1, 0, 0, 74),
            LayoutOrder = order,
            Parent = parent,
        })
        Ui.corner(frame, 14)
        Ui.stroke(frame, if entry.Done then T.Green:Lerp(T.Card, 0.4) elseif entry.IsPinned then T.Accent else T.CardStroke)
        Ui.padding(frame, 10, 14)
        Ui.fit(Ui.text(frame, Locale.format("{icon}  {title}", { icon = entry.Icon or (if entry.Done then "\u{2705}" else "\u{1F3AF}"), title = entry.Title }), 15, {
            Size = UDim2.new(1, -230, 0, 20),
            Font = Enum.Font.GothamBold,
            TextWrapped = false,
        }))
        Ui.text(frame, if entry.Done then "\u{2713}" else Format.number and Format.number(entry.Progress) .. " / " .. Format.number(entry.Goal) or (entry.Progress .. " / " .. entry.Goal), 14, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -170, 0, 0),
            Size = UDim2.fromOffset(120, 20),
            Font = Enum.Font.GothamBlack,
            TextColor3 = if entry.Done then T.Green else T.SubText,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextWrapped = false,
        })
        local _, fill = Ui.bar(frame, if entry.Done then 1 else entry.Progress / math.max(entry.Goal, 1), if entry.Done then T.Green else T.Accent, {
            Position = UDim2.fromOffset(0, 28),
            Size = UDim2.new(1, -170, 0, 8),
        })
        _ = fill
        local rewards = Ui.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, -170, 0, 22), Parent = frame })
        Ui.list(rewards, 6, Enum.FillDirection.Horizontal)
        if (entry.Reward or 0) > 0 then
            Ui.badge(rewards, "+" .. Format.money(entry.Reward), "good", { LayoutOrder = 1 })
        end
        if (entry.Xp or 0) > 0 then
            local xp = Ui.badge(rewards, "+" .. entry.Xp .. " XP", "none", { LayoutOrder = 2 })
            xp.TextColor3 = PURPLE
            xp.BackgroundColor3 = PURPLE_BG
        end
        local pinButton = Ui.smallButton(frame, if entry.IsPinned then "\u{1F4CC} " .. L("tasks.unpin") else "\u{1F4CC} " .. L("tasks.pin"), if entry.IsPinned then "warn" else nil, function()
            pin(entry.Id)
        end, {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0.5, 0),
            AutomaticSize = Enum.AutomaticSize.None,
            Size = UDim2.fromOffset(150, 40),
            Visible = not entry.Done,
        })
        Ui.fit(pinButton)
        if entry.Done then
            Ui.badge(frame, L("tasks.done"), "good", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0) })
        end
        return frame
    end

    function render()
        if not window.isOpen() then
            return
        end
        local tasks = ClientState.get("Tasks")
        local goal = ClientState.get("NextGoal")
        if type(goal) == "table" and goal.Title then
            goalCard.Visible = true
            Locale.bind(goalTitle, "Text", goal.Title)
            local currentValue, target = tonumber(goal.Current) or 0, math.max(tonumber(goal.Target) or 1, 1)
            local format = if goal.Money then Format.money else tostring
            goalValue.Text = format(math.floor(math.min(currentValue, target))) .. " / " .. format(target)
            goalFill.Size = UDim2.fromScale(math.clamp(currentValue / target, 0, 1), 1)
        else
            goalCard.Visible = false
        end
        if type(tasks) ~= "table" then
            return
        end
        for id, page in pages do
            Ui.clear(page)
            local list = tasks[id] or {}
            if id == "Achievements" then
                local done = 0
                for _, entry in list do
                    if entry.Done then
                        done += 1
                    end
                end
                Ui.text(page, L("tasks.achieved", { n = done, total = #list }), 13, { TextColor3 = T.SubText, Font = Enum.Font.GothamBold, LayoutOrder = 0 })
            end
            for index, entry in list do
                -- achievements: open ones first, then the finished ones
                local order = if id == "Achievements" and entry.Done then 100 + index else index
                row(page, entry, order)
            end
        end
        local now = os.time()
        timer.Text = if current == "Weekly"
            then L("tasks.new_in", { time = timeLeft((tasks.WeekEnds or now) - now) })
            elseif current == "Daily" then L("tasks.new_in", { time = timeLeft((tasks.DayEnds or now) - now) })
            else ""
    end

    ClientState.observe("Tasks", function()
        render()
    end)
    ClientState.observe("NextGoal", function()
        render()
    end)
    Locale.Changed:Connect(render)
    window.Opened:Connect(render)
    task.spawn(function()
        while true do
            task.wait(30)
            render()
        end
    end)
    showTab(current)

    UiBus.register("ToggleTasks", window.toggle)
    UiBus.register("OpenTasks", function(tab)
        window.open()
        if tab and pages[tab] then
            showTab(tab)
        end
    end)
    _ = Anim
end

return TasksController
