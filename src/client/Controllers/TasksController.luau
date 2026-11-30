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
    local Kit = Ui.Kit -- Computer/ShopKit
    local window = Window.new({
        Name = "TasksMenu",
        Title = K("tasks.title"),
        Subtitle = K("tasks.subtitle"),
        Icon = "\u{1F4CB}",
        Art = "clipboard",
        Accent = Color3.fromRGB(255, 196, 61),
        Header = Color3.fromRGB(255, 160, 36),
        Size = Vector2.new(880, 680),
        OpenKey = "TasksOpen",
    })
    local scroll = Ui.scroll(window.Content)
    Ui.padding(scroll, 20, 24)

    -- Next goal card
    -- bright shop look (Computer/ShopKit "Bright theme")
    local B = Kit.Bright
    local goalCard = Kit.panel(scroll, { Name = "Goal", LayoutOrder = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y })
    Ui.padding(goalCard, 12, 16)
    Ui.list(goalCard, 6)
    Ui.text(goalCard, K("hud.next_goal"), 14, { Font = Enum.Font.GothamBlack, TextColor3 = B.PanelSub, LayoutOrder = 1 })
    local goalTitle = Ui.fit(Ui.text(goalCard, "", 20, { Font = Kit.Font.Display, TextColor3 = B.PanelInk, TextWrapped = false, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 2 }))
    local goalValue = Ui.text(goalCard, "", 15, { TextColor3 = B.PanelSub, Font = Enum.Font.GothamBold, LayoutOrder = 3 })
    local _, goalFill = Kit.meter(goalCard, 0, B.Orange, { LayoutOrder = 4 })

    -- Tabs
    local pages = {}
    local current = TABS[1]
    local render
    local tabs = Kit.tabs(scroll, {
        Ids = TABS,
        Accent = T.Accent,
        Order = 2,
        Text = function(id)
            return K("tasks.tab." .. id)
        end,
        OnSelect = function(id)
            current = id
            for tabId, page in pages do
                page.Visible = tabId == id
            end
            Kit.slideIn(pages[id])
            if render then
                render()
            end
        end,
    })
    local tabBar = tabs.Frame
    local timer = Ui.text(tabBar, "", 14, {
        Size = UDim2.fromOffset(240, 40),
        TextColor3 = B.Soft,
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
        LayoutOrder = 10,
    })
    local function showTab(id)
        tabs.select(id)
    end
    for _, id in TABS do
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
        -- done = green, pinned = orange, the rest cyan
        local frame = Kit.brightCard(parent, if entry.Done then B.Green elseif entry.IsPinned then B.Orange else B.Cyan, {
            Size = UDim2.new(1, 0, 0, 80),
            LayoutOrder = order,
        })
        Ui.padding(frame, 10, 14)
        Kit.fitText(Kit.title(frame, Locale.format("{icon}  {title}", { icon = entry.Icon or (if entry.Done then "\u{2705}" else "\u{1F3AF}"), title = entry.Title }), 17, {
            Size = UDim2.new(1, -300, 0, 22),
        }), 12)
        Kit.title(frame, if entry.Done then "\u{2713}" else Format.number and Format.number(entry.Progress) .. " / " .. Format.number(entry.Goal) or (entry.Progress .. " / " .. entry.Goal), 15, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -170, 0, 0),
            Size = UDim2.fromOffset(120, 22),
            TextXAlignment = Enum.TextXAlignment.Right,
        })
        Kit.meter(frame, if entry.Done then 1 else entry.Progress / math.max(entry.Goal, 1), B.Yellow, {
            Position = UDim2.fromOffset(0, 27),
            Size = UDim2.new(1, -170, 0, 11),
        })
        local rewards = Ui.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 40), Size = UDim2.new(1, -170, 0, 24), Parent = frame })
        Ui.list(rewards, 8, Enum.FillDirection.Horizontal)
        if (entry.Reward or 0) > 0 then
            Kit.ribbon(rewards, "+" .. Format.money(entry.Reward), B.GreenDeep, { LayoutOrder = 1, Rotation = 0, Size = UDim2.fromOffset(0, 24) })
        end
        if (entry.Xp or 0) > 0 then
            Kit.ribbon(rewards, "+" .. entry.Xp .. " XP", B.Purple, { LayoutOrder = 2, Rotation = 0, Size = UDim2.fromOffset(0, 24) })
        end
        local pinButton = Kit.chunky(frame, if entry.IsPinned then "\u{1F4CC} " .. L("tasks.unpin") else "\u{1F4CC} " .. L("tasks.pin"), if entry.IsPinned then B.Red else B.Blue, function()
            pin(entry.Id)
        end, {
            Name = "Pin",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0.5, 0),
            Size = UDim2.fromOffset(150, 46),
            TextSize = 17,
            Visible = not entry.Done,
        })
        _ = pinButton
        if entry.Done then
            Kit.ribbon(frame, L("tasks.done"), B.GreenDeep, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Rotation = -4 })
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
                Kit.note(page, L("tasks.achieved", { n = done, total = #list }), 15, { LayoutOrder = 0 })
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
