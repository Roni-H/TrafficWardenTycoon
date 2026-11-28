--!nonstrict
--[[
    HudController - everything that is always on screen, in one style (big dark rounded cards):

      top-left   LeftStack: cash card (+income/min), level card (XP bar), tasks card
                 (three quests with progress, rewards and a SKIP button)
      top-centre NextGoal bar (the next big purchase) and the level-up banner
      right edge SideBar: big square buttons SideButton_<Id> (Store, Company, Phone,
                 Property, Car, Map). They only call UiBus actions, so the controllers
                 that own the windows stay in charge.
      bottom     Toasts (ScreenGui HudToasts): quick feedback for what the player just did,
                 max 3, 3 s each (UiBus.call("Toast", token, tone)). Server messages (the
                 Notify remote) go to the notification bar (NotificationController).

    Reads ClientState; never changes game state itself (SKIP asks the server).
    Publishes for other controllers (gui pixels, already scaled):
      UiBus "HudLeftBottom"  bottom Y of the left stack
      UiBus "HudTopBottom"   bottom Y of the NextGoal bar (0 while it is hidden)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local Gear = require(Shared:WaitForChild("Gear"))
local Locale = require(Shared:WaitForChild("Locale"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Upgrades = require(Shared:WaitForChild("Upgrades"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

local BANNER_SECONDS = 6
local TOAST_SECONDS = 3
local MAX_TOASTS = 3
local TOAST_HEIGHT = 46
local TOAST_GAP = 8

local MARGIN = 16
local STACK_WIDTH = 280
local GOAL_SIZE = Vector2.new(440, 66)
local GOAL_TOP = 10
local SIDE_BUTTON = 84
local SIDE_GAP = 10

local PURPLE = Color3.fromRGB(160, 124, 255)
local PURPLE_DEEP = Color3.fromRGB(108, 72, 224)
local PURPLE_BG = Color3.fromRGB(44, 32, 88)
local ON_GREEN = Color3.fromRGB(6, 48, 28)

-- Right-edge buttons, top to bottom. Key = the badge letter (the key itself is handled by
-- the controller that owns the window, except OwnKey ones which are handled here).
local SIDE_BUTTONS = {
    { Id = "Shop", Icon = "\u{1F6D2}", Color = Color3.fromRGB(255, 205, 60), Key = Enum.KeyCode.H, OwnKey = true, OpenState = "StoreOpen" },
    { Id = "Store", Icon = "\u{2B06}\u{FE0F}", Color = Color3.fromRGB(62, 218, 134), Key = Enum.KeyCode.B, OwnKey = true, OpenState = "UpgradesOpen" },
    { Id = "Cars", Icon = "\u{1F3CE}\u{FE0F}", Color = Color3.fromRGB(255, 110, 200), Key = Enum.KeyCode.G, OwnKey = true, OpenState = "CarsOpen" },
    { Id = "Company", Icon = "\u{1F3E2}", Color = Color3.fromRGB(104, 168, 255), Key = Enum.KeyCode.C, OwnKey = true },
    { Id = "Phone", Icon = "\u{1F4F1}", Color = Color3.fromRGB(255, 196, 61), Key = Config.Phone.ToggleKey, OpenState = "PhoneOpen" },
    { Id = "Property", Icon = "\u{1F3E0}", Color = Color3.fromRGB(255, 140, 90), Key = Enum.KeyCode.T, VisibleState = "PropertyInRange", OpenState = "TabletOpen" },
    { Id = "Car", Icon = "\u{1F693}", Color = Color3.fromRGB(255, 107, 107), Key = Enum.KeyCode.V, VisibleState = "HasCar" },
    -- Map button only on phones (CompactTouch): there the minimap is hidden to free the
    -- screen; everywhere else the minimap says how to open the big map (M or a click)
    { Id = "Map", Icon = "\u{1F5FA}\u{FE0F}", Color = Color3.fromRGB(90, 200, 255), Key = Enum.KeyCode.M, VisibleState = "CompactTouch" },
}

-- Phones in landscape are only ~340 px tall: below this height the HUD goes compact (one
-- task row, no minimap). Same value as MapController's COMPACT_HEIGHT.
local COMPACT_HEIGHT = 500

local HudController = {}

function HudController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme

    local gui = Ui.new("ScreenGui", {
        Name = "Hud",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        Parent = player:WaitForChild("PlayerGui"),
    })

    local function setText(label, value)
        if type(value) == "table" then
            Locale.bind(label, "Text", value)
        else
            label.Text = tostring(value or "")
        end
    end

    local function card(parent, name, height, order)
        local frame = Ui.new("Frame", {
            Name = name,
            Size = UDim2.new(1, 0, 0, height),
            BackgroundColor3 = T.Card,
            BackgroundTransparency = 0.04,
            BorderSizePixel = 0,
            LayoutOrder = order,
            Parent = parent,
        })
        Ui.corner(frame, 18)
        Ui.stroke(frame, T.CardStroke, 1.5)
        Ui.sheen(frame, 0.12)
        return frame
    end

    -- Toasts (bottom-centre, newest at the bottom) -------------------------------------------
    -- Own ScreenGui above the computer / tablet / map, so a message is never hidden.
    local toastGui = Ui.new("ScreenGui", {
        Name = "HudToasts",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 20,
        Parent = player.PlayerGui,
    })
    local toastHolder = Ui.new("Frame", {
        Name = "Toasts",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -104),
        Size = UDim2.fromOffset(0, 0),
        BackgroundTransparency = 1,
        Parent = toastGui,
    })
    local toastScale = Ui.new("UIScale", { Parent = toastHolder })
    local toasts = {} -- oldest first: { Frame, Text, Token }
    local TONE_GLYPHS = { good = "\u{2713}", bad = "!", warn = "!", info = "i" }

    local function layoutToasts()
        for index, item in toasts do
            local slot = #toasts - index
            Anim.tween(item.Frame, 0.25, { Position = UDim2.fromOffset(0, -slot * (TOAST_HEIGHT + TOAST_GAP)) })
        end
    end

    local function dismissToast(item)
        local index = table.find(toasts, item)
        if not index then
            return
        end
        table.remove(toasts, index)
        local frame = item.Frame
        local tween = Anim.tween(frame, 0.22, {
            GroupTransparency = 1,
            Position = frame.Position + UDim2.fromOffset(0, -16),
        }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        if tween then
            tween.Completed:Once(function()
                frame:Destroy()
            end)
        else
            frame:Destroy()
        end
        layoutToasts()
    end

    local function armToast(item)
        item.Token += 1
        local token = item.Token
        task.delay(TOAST_SECONDS, function()
            if item.Token == token then
                dismissToast(item)
            end
        end)
    end

    local function showToast(message, tone)
        local text = Locale.resolve(message)
        if type(text) ~= "string" or text == "" then
            return
        end
        -- The same message again: keep the one on screen a little longer instead of stacking.
        local newest = toasts[#toasts]
        if newest and newest.Text == text then
            armToast(newest)
            return
        end
        local fg = if tone and tone ~= "none" then Ui.tone(tone) else T.Accent
        local textWidth = math.min(math.ceil(TextService:GetTextSize(text, 16, Enum.Font.GothamBold, Vector2.new(4000, TOAST_HEIGHT)).X) + 4, 560)
        local frame = Ui.new("CanvasGroup", {
            Name = "Toast",
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.fromOffset(0, 36),
            Size = UDim2.fromOffset(9 + 28 + 10 + textWidth + 20, TOAST_HEIGHT),
            BackgroundColor3 = T.Card,
            BorderSizePixel = 0,
            GroupTransparency = 1,
            Parent = toastHolder,
        })
        Ui.corner(frame, TOAST_HEIGHT / 2)
        Ui.stroke(frame, fg:Lerp(T.Card, 0.45), 1.5)
        Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 9), PaddingRight = UDim.new(0, 20), Parent = frame })
        local list = Ui.list(frame, 10, Enum.FillDirection.Horizontal)
        list.VerticalAlignment = Enum.VerticalAlignment.Center
        local chip, glyph = Ui.chip(frame, TONE_GLYPHS[tone] or "i", 28, fg, { LayoutOrder = 1 })
        chip:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
        glyph.TextColor3 = T.OnAccent
        glyph.Font = Enum.Font.GothamBlack
        Ui.text(frame, text, 16, {
            Name = "Message",
            Size = UDim2.fromOffset(textWidth, TOAST_HEIGHT),
            Font = Enum.Font.GothamBold,
            TextWrapped = false,
            TextTruncate = Enum.TextTruncate.AtEnd,
            LayoutOrder = 2,
        })

        local item = { Frame = frame, Text = text, Token = 0 }
        table.insert(toasts, item)
        while #toasts > MAX_TOASTS do
            dismissToast(toasts[1])
        end
        Anim.tween(frame, 0.2, { GroupTransparency = 0 }, Enum.EasingStyle.Quad)
        layoutToasts()
        if tone == "bad" then
            Sfx.play("Error")
        end
        armToast(item)
    end

    -- Messages never open the phone or any window. Server messages are in the notification
    -- bar (NotificationController); toasts are for quick feedback.
    UiBus.register("Toast", showToast)

    -- Left stack ---------------------------------------------------------------------------
    local stack = Ui.new("Frame", {
        Name = "LeftStack",
        Position = UDim2.fromOffset(MARGIN, MARGIN),
        Size = UDim2.fromOffset(STACK_WIDTH, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Parent = gui,
    })
    Ui.list(stack, 8)
    local stackScale = Ui.new("UIScale", { Parent = stack })

    -- Cash card: green $ chip, big amount, "+$X/min" under it.
    local cashCard = card(stack, "Cash", 76, 1)
    local cashChip = Ui.new("Frame", {
        Name = "Icon",
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.fromOffset(52, 52),
        BackgroundColor3 = T.Green,
        BorderSizePixel = 0,
        Parent = cashCard,
    })
    Ui.corner(cashChip, 16)
    Ui.new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Color3.fromRGB(110, 240, 160), Color3.fromRGB(34, 170, 98)),
        Parent = cashChip,
    })
    Ui.text(cashChip, "$", 32, {
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBlack,
        TextColor3 = ON_GREEN,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local moneyLabel = Ui.fit(Ui.text(cashCard, "...", 30, {
        Name = "Money",
        Position = UDim2.fromOffset(76, 9),
        Size = UDim2.new(1, -88, 0, 34),
        Font = Enum.Font.GothamBlack,
        TextWrapped = false,
    }))
    local incomeLabel = Ui.fit(Ui.text(cashCard, "", 14, {
        Name = "Income",
        Position = UDim2.fromOffset(76, 45),
        Size = UDim2.new(0.5, -20, 0, 18),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Green,
        TextWrapped = false,
        Visible = false,
    }))
    local ticketLabel = Ui.fit(Ui.text(cashCard, "", 13, {
        Name = "Tickets",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 45),
        Size = UDim2.new(0.5, -60, 0, 18),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    }))

    -- Level card: round badge, "LEVEL n", XP bar.
    local levelCard = card(stack, "Level", 64, 2)
    local levelBadge = Ui.new("Frame", {
        Name = "LevelChip",
        Position = UDim2.fromOffset(12, 10),
        Size = UDim2.fromOffset(44, 44),
        BackgroundColor3 = PURPLE,
        BorderSizePixel = 0,
        Parent = levelCard,
    })
    Ui.corner(levelBadge, 22)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(PURPLE, PURPLE_DEEP), Parent = levelBadge })
    Ui.stroke(levelBadge, PURPLE:Lerp(Color3.new(1, 1, 1), 0.35), 2)
    local levelNumber = Ui.fit(Ui.text(levelBadge, "1", 22, {
        Name = "Number",
        Position = UDim2.fromOffset(5, 5),
        Size = UDim2.new(1, -10, 1, -10),
        Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    }))
    local levelLabel = Ui.fit(Ui.text(levelCard, "", 15, {
        Name = "Title",
        Position = UDim2.fromOffset(68, 10),
        Size = UDim2.new(0.5, -40, 0, 20),
        Font = Enum.Font.GothamBlack,
        TextWrapped = false,
    }))
    local xpLabel = Ui.fit(Ui.text(levelCard, "", 13, {
        Name = "Xp",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 11),
        Size = UDim2.new(0.5, -40, 0, 18),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    }))
    local _, xpFill = Ui.progress(levelCard, 0, PURPLE, {
        Name = "XpBar",
        Position = UDim2.fromOffset(68, 38),
        Size = UDim2.new(1, -82, 0, 10),
    })

    -- Tasks card: up to three quests.
    local tasksCard = card(stack, "Tasks", 0, 3)
    tasksCard.AutomaticSize = Enum.AutomaticSize.Y
    tasksCard.Visible = false
    Ui.padding(tasksCard, 12, 12)
    Ui.list(tasksCard, 8)
    local tasksHeader = Ui.new("Frame", { Name = "Header", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 26), LayoutOrder = 0, Parent = tasksCard })
    Ui.text(tasksHeader, K("hud.tasks"), 13, {
        Size = UDim2.new(1, -110, 1, 0),
        Font = Enum.Font.GothamBlack,
        TextColor3 = T.SubText,
        TextWrapped = false,
    })
    -- Daily / weekly tasks and achievements (TasksController); pinned ones show first here.
    local allTasks = Ui.new("TextButton", {
        Name = "AllTasks",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(104, 26),
        BackgroundColor3 = T.AmberBg,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Font = Enum.Font.GothamBlack,
        Text = K("hud.all_tasks"),
        TextSize = 12,
        TextColor3 = T.Accent,
        Parent = tasksHeader,
    })
    Ui.corner(allTasks, 9)
    Ui.stroke(allTasks, T.Accent:Lerp(T.Card, 0.5), 1.5)
    Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = allTasks })
    Ui.fit(allTasks)
    Anim.press(allTasks, "Click")
    allTasks.Activated:Connect(function()
        UiBus.call("ToggleTasks")
    end)

    local function pill(parent, fg, bg, order)
        local label = Ui.new("TextLabel", {
            BackgroundColor3 = bg,
            BorderSizePixel = 0,
            Font = Enum.Font.GothamBold,
            Text = "",
            TextSize = 13,
            TextColor3 = fg,
            Size = UDim2.fromOffset(0, 24),
            AutomaticSize = Enum.AutomaticSize.X,
            LayoutOrder = order,
            Parent = parent,
        })
        Ui.corner(label, 8)
        Ui.padding(label, 0, 8)
        return label
    end

    local taskRows = {}
    local function makeTaskRow(index)
        local frame = Ui.new("Frame", {
            Name = "Task" .. index,
            Size = UDim2.new(1, 0, 0, 84),
            BackgroundColor3 = T.Tile,
            BorderSizePixel = 0,
            LayoutOrder = index,
            Parent = tasksCard,
        })
        Ui.corner(frame, 12)
        local stroke = Ui.stroke(frame, T.CardStroke)
        Ui.padding(frame, 10, 10)
        local entry = { Frame = frame, Stroke = stroke }
        entry.Title = Ui.fit(Ui.text(frame, "", 14, {
            Name = "Title",
            Size = UDim2.new(1, -66, 0, 18),
            Font = Enum.Font.GothamBold,
            TextWrapped = false,
        }))
        entry.Count = Ui.text(frame, "", 14, {
            Name = "Count",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.fromOffset(64, 18),
            Font = Enum.Font.GothamBlack,
            TextColor3 = T.SubText,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextWrapped = false,
        })
        local _, fill = Ui.progress(frame, 0, T.Accent, {
            Position = UDim2.fromOffset(0, 25),
            Size = UDim2.new(1, 0, 0, 7),
            BackgroundColor3 = T.Card,
        })
        entry.Fill = fill
        local chips = Ui.new("Frame", {
            Name = "Rewards",
            Position = UDim2.fromOffset(0, 38),
            Size = UDim2.new(1, -78, 0, 26),
            BackgroundTransparency = 1,
            ClipsDescendants = true,
            Parent = frame,
        })
        local chipList = Ui.list(chips, 6, Enum.FillDirection.Horizontal)
        chipList.VerticalAlignment = Enum.VerticalAlignment.Center
        entry.Money = pill(chips, T.Green, T.GreenBg, 1)
        entry.Xp = pill(chips, PURPLE, PURPLE_BG, 2)
        local skip = Ui.new("TextButton", {
            Name = "Skip",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, 0, 0, 36),
            Size = UDim2.fromOffset(72, 28),
            BackgroundColor3 = T.Card,
            BorderSizePixel = 0,
            AutoButtonColor = true,
            Font = Enum.Font.GothamBlack,
            Text = K("hud.skip"),
            TextSize = 12,
            TextColor3 = T.Text,
            Parent = frame,
        })
        Ui.corner(skip, 9)
        Ui.stroke(skip, T.CardStroke:Lerp(T.Text, 0.2), 1.5)
        Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = skip })
        Ui.fit(skip)
        Anim.press(skip, "Click")
        entry.Skip = skip
        skip.Activated:Connect(function()
            local id = entry.Id
            if not id or entry.Busy or entry.Done then
                return
            end
            entry.Busy = true
            skip.TextTransparency = 0.5
            task.spawn(function()
                local remote = Remotes.getFunction("QuestSkip")
                local ok, result = pcall(remote.InvokeServer, remote, id)
                entry.Busy = false
                skip.TextTransparency = 0
                if not ok or type(result) ~= "table" then
                    showToast(K("reason.connection"), "bad")
                elseif result.reason then
                    showToast(result.reason, if result.ok then "good" else "bad")
                end
            end)
        end)
        taskRows[index] = entry
        return entry
    end

    local compactTasks = false -- short screens show one task row (the rest are in ALL TASKS)
    local function renderQuests(quests)
        if type(quests) ~= "table" then
            quests = {}
        end
        if compactTasks and #quests > 1 then
            quests = { quests[1] }
        end
        tasksCard.Visible = #quests > 0
        for index = 1, math.max(#quests, #taskRows) do
            local quest = quests[index]
            local entry = taskRows[index]
            if type(quest) ~= "table" then
                if entry then
                    entry.Frame.Visible = false
                    entry.Id = nil
                end
                continue
            end
            entry = entry or makeTaskRow(index)
            local isNew = entry.Id ~= quest.Id
            entry.Id = quest.Id
            entry.Frame.Visible = true
            setText(entry.Title, if quest.Pinned then Locale.format("\u{1F4CC} {t}", { t = quest.Title }) else quest.Title)
            local goal = math.max(tonumber(quest.Goal) or 1, 1)
            local progress = math.clamp(tonumber(quest.Progress) or 0, 0, goal)
            local done = quest.Done == true
            local wasDone = entry.Done and not isNew
            entry.Done = done

            entry.Count.Text = if done then "\u{2713}" else string.format("%d/%d", progress, goal)
            entry.Count.TextColor3 = if done then T.Green else T.SubText
            local fraction = if done then 1 else progress / goal
            if isNew then
                entry.Fill.Size = UDim2.fromScale(fraction, 1)
            else
                Anim.tween(entry.Fill, 0.3, { Size = UDim2.fromScale(fraction, 1) })
            end
            entry.Fill.BackgroundColor3 = if done then T.Green else T.Accent

            local reward, xp = tonumber(quest.Reward) or 0, tonumber(quest.Xp) or 0
            entry.Money.Visible = reward > 0
            entry.Money.Text = "+" .. Format.money(reward)
            entry.Xp.Visible = xp > 0
            entry.Xp.Text = string.format("+%d XP", xp)
            entry.Skip.Visible = not done and not quest.Pinned

            if done and not wasDone then
                -- Green flash: the server swaps the quest for a new one a moment later.
                entry.Frame.BackgroundColor3 = T.Green
                Anim.tween(entry.Frame, 0.5, { BackgroundColor3 = T.GreenBg })
                entry.Stroke.Color = T.Green
                Anim.pop(entry.Frame)
                Sfx.play("Success")
            elseif not done then
                entry.Frame.BackgroundColor3 = T.Tile
                entry.Stroke.Color = T.CardStroke
                if isNew then
                    Anim.pop(entry.Frame)
                end
            end
        end
    end
    -- pinned daily / weekly tasks and achievements first, then the three quick tasks
    local function renderAllTasks()
        local list = {}
        local tasks = ClientState.get("Tasks")
        if type(tasks) == "table" and type(tasks.Pinned) == "table" then
            for _, pinned in tasks.Pinned do
                table.insert(list, pinned)
            end
        end
        local quests = ClientState.get("Quests")
        if type(quests) == "table" then
            for _, quest in quests do
                table.insert(list, quest)
            end
        end
        -- three rows fit above the minimap: pins first, quick tasks fill the rest. The
        -- Chief's Office pass has a 4th quick task: shown where the screen is tall enough.
        local camera = Workspace.CurrentCamera
        local rows = if player:GetAttribute("Pass_ChiefOffice") and camera and camera.ViewportSize.Y >= 900 then 4 else 3
        while #list > rows do
            table.remove(list)
        end
        renderQuests(list)
    end
    ClientState.observe("Quests", renderAllTasks)
    ClientState.observe("Tasks", renderAllTasks)

    ClientState.observe("Money", function(money)
        Anim.countTo(moneyLabel, money, Format.money)
    end)
    ClientState.observe("Income", function(income)
        local show = type(income) == "number" and income > 0
        incomeLabel.Visible = show
        if show then
            setText(incomeLabel, K("hud.per_min", { amount = Format.money(math.floor(income + 0.5)) }))
        end
    end)
    ClientState.observe("TotalTickets", function(tickets)
        ticketLabel.Text = "\u{1F9FE} " .. tostring(tickets)
    end)

    local function showLevel()
        local level, xp = ClientState.get("Level"), ClientState.get("XP")
        if not level or not xp then
            return
        end
        local needed = Progression.xpForNext(level)
        levelNumber.Text = tostring(level)
        levelLabel.Text = Locale.upper(L("level.n", { level = level }))
        xpLabel.Text = if needed then string.format("%d/%d XP", xp, needed) else L("level.max")
        Anim.tween(xpFill, 0.3, { Size = UDim2.fromScale(if needed then math.clamp(xp / needed, 0, 1) else 1, 1) })
    end
    ClientState.observe("Level", showLevel)
    ClientState.observe("XP", showLevel)
    Locale.Changed:Connect(showLevel)

    -- NEXT GOAL bar (top-centre) --------------------------------------------------------------
    local goalBar = Ui.new("Frame", {
        Name = "NextGoal",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, GOAL_TOP),
        Size = UDim2.fromOffset(GOAL_SIZE.X, GOAL_SIZE.Y),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.04,
        BorderSizePixel = 0,
        Visible = false,
        Parent = gui,
    })
    Ui.corner(goalBar, 18)
    local goalStroke = Ui.stroke(goalBar, T.Accent:Lerp(T.Card, 0.45), 1.5)
    Ui.sheen(goalBar, 0.12)
    local goalScale = Ui.new("UIScale", { Parent = goalBar })
    local goalChip, goalGlyph = Ui.chip(goalBar, "\u{1F3AF}", 42, T.AmberBg, { Position = UDim2.fromOffset(12, 12) })
    Ui.text(goalBar, K("hud.next_goal"), 11, {
        Name = "Caption",
        Position = UDim2.fromOffset(66, 9),
        Size = UDim2.new(1, -230, 0, 14),
        Font = Enum.Font.GothamBlack,
        TextColor3 = T.Accent,
        TextWrapped = false,
    })
    local goalTitle = Ui.fit(Ui.text(goalBar, "", 17, {
        Name = "Title",
        Position = UDim2.fromOffset(66, 23),
        Size = UDim2.new(1, -236, 0, 22),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    }))
    local goalValue = Ui.fit(Ui.text(goalBar, "", 15, {
        Name = "Value",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 16),
        Size = UDim2.fromOffset(150, 22),
        Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    }))
    local _, goalFill = Ui.progress(goalBar, 0, T.Accent, {
        Position = UDim2.fromOffset(66, 49),
        Size = UDim2.new(1, -80, 0, 8),
    })

    local function renderGoal(goal)
        -- The next goal lives in the Tasks window now (TasksController); the bar stays hidden.
        local show = false and type(goal) == "table" and goal.Title ~= nil
        goalBar.Visible = show
        if not show then
            return
        end
        setText(goalTitle, goal.Title)
        local current, target = tonumber(goal.Current) or 0, math.max(tonumber(goal.Target) or 1, 1)
        local format = if goal.Money then Format.money else tostring
        goalValue.Text = format(math.floor(math.min(current, target))) .. " / " .. format(target)
        local reached = current >= target
        goalValue.TextColor3 = if reached then T.Green else T.Text
        goalFill.BackgroundColor3 = if reached then T.Green else T.Accent
        goalStroke.Color = (if reached then T.Green else T.Accent):Lerp(T.Card, 0.45)
        goalChip.BackgroundColor3 = if reached then T.GreenBg else T.AmberBg
        goalGlyph.Text = if reached then "\u{2705}" else "\u{1F3AF}"
        Anim.tween(goalFill, 0.3, { Size = UDim2.fromScale(math.clamp(current / target, 0, 1), 1) })
    end
    -- A non-table value (e.g. false) hides the bar; a nil is never sent by StateUpdate.
    ClientState.observe("NextGoal", renderGoal)

    -- Level-up banner: the new level and what it opened -----------------------------------
    -- compact card under the round top-right buttons (TopBarController) and left of the side
    -- buttons, worked out when it shows: the side bar grows extra columns on short screens.
    -- While the guide points at a side button its hand sits left of that button, so the card
    -- moves past it.
    local POINTER_ROOM = 190
    local function bannerPosition()
        local right = (UiBus.get("HudSideWidth") or 104) + 24 -- the key badges stick out a little
        local spotlight = player.PlayerGui:FindFirstChild("TutorialSpotlight")
        if spotlight and spotlight.Enabled then
            right += POINTER_ROOM
        end
        return UDim2.new(1, -right, 0, (UiBus.get("TopBarBottom") or 100) + 16)
    end
    local banner = Ui.new("Frame", {
        Name = "LevelUp",
        AnchorPoint = Vector2.new(1, 0),
        Position = bannerPosition(),
        Size = UDim2.fromOffset(290, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.03,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 5,
        Parent = gui,
    })
    Ui.corner(banner, 22)
    Ui.stroke(banner, PURPLE, 2.5)
    Ui.sheen(banner, 0.14)
    Ui.padding(banner, 12, 16)
    Ui.list(banner, 3, nil, Enum.HorizontalAlignment.Center)
    local bannerCaption = Ui.text(banner, K("level.up"), 12, {
        Name = "Caption",
        Font = Enum.Font.GothamBlack,
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.new(1, 0, 0, 18),
        LayoutOrder = 1,
        ZIndex = 5,
    })
    local title = Ui.text(banner, "", 26, {
        Name = "Title",
        Font = Enum.Font.GothamBlack,
        TextColor3 = PURPLE,
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.new(1, 0, 0, 30),
        LayoutOrder = 2,
        ZIndex = 5,
    })
    local list = Ui.text(banner, "", 13, {
        Name = "Unlocks",
        TextXAlignment = Enum.TextXAlignment.Center,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        ZIndex = 5,
    })

    local bannerId = 0
    Remotes.get("LevelUp").OnClientEvent:Connect(function(level)
        bannerId += 1
        local myId = bannerId
        Locale.bind(bannerCaption, "Text", Locale.format("\u{2B50}  {text}", { text = K("level.up") }))
        title.Text = Locale.upper(L("level.n", { level = level }))
        local unlocks = Progression.unlocksAt(level)
        -- at most three lines: the card stays small
        local shown = {}
        for index = 1, math.min(#unlocks, 3) do
            shown[index] = unlocks[index]
        end
        if #unlocks > 3 then
            table.insert(shown, "+" .. (#unlocks - 3))
        end
        list.Text = table.concat(shown, "\n")
        list.Visible = #unlocks > 0
        banner.Visible = true
        local target = bannerPosition()
        banner.Position = target + UDim2.fromOffset(320, 0)
        Anim.tween(banner, 0.35, { Position = target }, Enum.EasingStyle.Back)
        Anim.pop(levelBadge)
        Sfx.play("Success")
        task.delay(BANNER_SECONDS, function()
            if bannerId == myId then
                banner.Visible = false
            end
        end)
    end)

    -- SideBar (right edge) -----------------------------------------------------------------
    local sideBar = Ui.new("Frame", {
        Name = "SideBar",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(SIDE_BUTTON, SIDE_BUTTON),
        BackgroundTransparency = 1,
        Parent = gui,
    })
    local sideScale = Ui.new("UIScale", { Parent = sideBar })
    local sideGrid = Ui.new("UIGridLayout", {
        CellSize = UDim2.fromOffset(SIDE_BUTTON, SIDE_BUTTON),
        CellPadding = UDim2.fromOffset(SIDE_GAP, SIDE_GAP),
        FillDirection = Enum.FillDirection.Vertical,
        StartCorner = Enum.StartCorner.TopRight,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = sideBar,
    })

    local sideActions = {
        Shop = function()
            UiBus.call("ToggleStore") -- the Robux store (StoreController)
        end,
        Store = function()
            UiBus.call("ToggleUpgrades")
        end,
        Cars = function()
            UiBus.call("ToggleCars")
        end,
        Company = function()
            local section = UiBus.get("ComputerSection")
            if UiBus.get("ComputerOpen") and section ~= "Shop" and section ~= "Cars" then
                UiBus.call("CloseComputer")
            else
                UiBus.call("OpenComputer", "Dashboard")
            end
        end,
        Phone = function()
            UiBus.call("TogglePhone")
        end,
        Property = function()
            UiBus.call("ToggleTablet")
        end,
        Car = function()
            UiBus.call("CallCar")
        end,
        Map = function()
            UiBus.call("ToggleMap")
        end,
    }

    local sideButtons = {} -- [id] = { Button, Stroke, Alert, Spec, Hover, Open }
    local layoutSide -- defined below

    local function paintSide(entry)
        local color = entry.Spec.Color
        local lit = entry.Hover or entry.Open
        Anim.tween(entry.Button, 0.12, { BackgroundColor3 = if entry.Open then color:Lerp(T.Card, 0.72) elseif entry.Hover then T.TileHover else T.Card })
        entry.Stroke.Color = if lit then color else color:Lerp(T.Card, 0.5)
    end

    for index, spec in SIDE_BUTTONS do
        local button = Ui.new("TextButton", {
            Name = "SideButton_" .. spec.Id,
            LayoutOrder = index,
            BackgroundColor3 = T.Card,
            BackgroundTransparency = 0.04,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            Visible = spec.VisibleState == nil,
            Parent = sideBar,
        })
        Ui.corner(button, 20)
        local stroke = Ui.stroke(button, spec.Color:Lerp(T.Card, 0.5), 2)
        Ui.sheen(button, 0.16)
        Ui.text(button, spec.Icon, 38, {
            Name = "Icon",
            Position = UDim2.fromOffset(0, 8),
            Size = UDim2.new(1, 0, 0, 46),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        Ui.fit(Ui.text(button, K("side." .. spec.Id), 12, {
            Name = "Label",
            Position = UDim2.new(0, 5, 1, -26),
            Size = UDim2.new(1, -10, 0, 18),
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        }))
        local key = Ui.text(button, spec.Key.Name, 12, {
            Name = "Key",
            Position = UDim2.fromOffset(-5, -5),
            Size = UDim2.fromOffset(24, 22),
            BackgroundColor3 = T.Text,
            BackgroundTransparency = 0,
            Font = Enum.Font.GothamBlack,
            TextColor3 = T.Background,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
            Visible = UserInputService.KeyboardEnabled,
            ZIndex = 2,
        })
        Ui.corner(key, 7)
        local alert = Ui.text(button, "!", 14, {
            Name = "Alert",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, 6, 0, -6),
            Size = UDim2.fromOffset(24, 24),
            BackgroundColor3 = T.Danger,
            BackgroundTransparency = 0,
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
            Visible = false,
            ZIndex = 2,
        })
        Ui.corner(alert, 12)
        Ui.stroke(alert, Color3.new(1, 1, 1), 1.5)

        local entry = { Button = button, Stroke = stroke, Alert = alert, Spec = spec, Hover = false, Open = false }
        sideButtons[spec.Id] = entry
        Anim.press(button, "Click")
        button.MouseEnter:Connect(function()
            entry.Hover = true
            paintSide(entry)
        end)
        button.MouseLeave:Connect(function()
            entry.Hover = false
            paintSide(entry)
        end)
        button.Activated:Connect(sideActions[spec.Id])

        if spec.VisibleState then
            UiBus.observe(spec.VisibleState, function(value)
                local show = value == true
                if button.Visible ~= show then
                    button.Visible = show
                    if show then
                        Anim.pop(button)
                    end
                    if layoutSide then
                        layoutSide()
                    end
                end
            end)
        end
        if spec.OpenState then
            UiBus.observe(spec.OpenState, function(value)
                entry.Open = value == true
                paintSide(entry)
            end)
        end
    end
    -- Store and Company light up with the computer's section.
    local function paintComputer()
        local open, section = UiBus.get("ComputerOpen") == true, UiBus.get("ComputerSection")
        sideButtons.Company.Open = open and section ~= "Shop" and section ~= "Cars"
        paintSide(sideButtons.Company)
    end
    UiBus.observe("ComputerOpen", paintComputer)
    UiBus.observe("ComputerSection", paintComputer)

    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if gameProcessed or UserInputService:GetFocusedTextBox() then
            return
        end
        for _, spec in SIDE_BUTTONS do
            if spec.OwnKey and input.KeyCode == spec.Key then
                Sfx.play("Click")
                sideActions[spec.Id]()
            end
        end
    end)

    -- Red "!" on Store while something new is affordable (and unlocked) in the shop.
    local function updateStoreAlert()
        local money, level = ClientState.get("Money"), ClientState.get("Level")
        local affordable = false
        if type(money) == "number" and type(level) == "number" then
            local tiers = ClientState.get("Upgrades")
            if type(tiers) == "table" then
                for _, id in Config.UpgradeOrder do
                    local tier = tiers[id] or 0
                    local ok, cost = pcall(Upgrades.getCost, id, tier)
                    if ok and cost and money >= cost and level >= Progression.upgradeUnlockLevel(id, tier) then
                        affordable = true
                        break
                    end
                end
            end
            local owned = ClientState.get("Owned")
            if not affordable and type(owned) == "table" then
                for _, group in { Gear.Uniforms } do
                    for _, item in group do
                        if not owned[item.Id] and (item.Cost or 0) > 0 and money >= item.Cost and level >= (item.Level or 1) then
                            affordable = true
                        end
                    end
                end
            end
        end
        local alert = sideButtons.Store.Alert
        if affordable and not alert.Visible then
            alert.Visible = true
            Anim.pop(alert)
        elseif not affordable then
            alert.Visible = false
        end
        -- Cars: a new patrol car can be bought
        local carReady = false
        local owned = ClientState.get("Owned")
        if type(money) == "number" and type(level) == "number" and type(owned) == "table" then
            for _, car in Gear.Cars do
                if not owned[car.Id] and money >= car.Cost and level >= car.Level then
                    carReady = true
                end
            end
        end
        local carAlert = sideButtons.Cars.Alert
        if carReady and not carAlert.Visible then
            carAlert.Visible = true
            Anim.pop(carAlert)
        elseif not carReady then
            carAlert.Visible = false
        end
    end
    for _, key in { "Money", "Level", "Upgrades", "Owned" } do
        ClientState.observe(key, function()
            pcall(updateStoreAlert)
        end)
    end

    -- Scaling and layout ---------------------------------------------------------------------
    local hudScale = 1
    function layoutSide()
        local camera = Workspace.CurrentCamera
        local viewport = if camera then camera.ViewportSize else Vector2.new(1280, 720)
        -- the HUD's own height: the screen minus Roblox's top bar inset
        local screenHeight = if gui.AbsoluteSize.Y > 0 then gui.AbsoluteSize.Y else viewport.Y
        local count = 0
        for _, entry in sideButtons do
            if entry.Button.Visible then
                count += 1
            end
        end
        count = math.max(count, 1)
        local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
        -- Never under the round top-right buttons (TopBarController) or the boost timer:
        -- the key badges stick out 6 px above each button, so keep a gap below the bar.
        local reserved = (UiBus.get("TopBarBottom") or 100) + 16
        local top, available
        if touch then
            -- Under the top bar and the minimap (MapController publishes where it ends; 0 on
            -- phones, which have no minimap), and clear of Roblox's jump button in the
            -- bottom-right corner (70 px on small screens, 120 px on big ones).
            top = math.max(reserved, (UiBus.get("MinimapBottom") or 0) + 10)
            local jumpReserve = if math.min(viewport.X, viewport.Y) <= 500 then 110 else 230
            available = screenHeight - top - jumpReserve
        else
            top = reserved
            available = screenHeight - top - 24
        end
        local scale = if touch then hudScale * 0.85 else hudScale
        local cell = SIDE_BUTTON + SIDE_GAP
        local rows = math.clamp(math.floor((available / scale + SIDE_GAP) / cell), 1, count)
        local columns = math.ceil(count / rows)
        sideScale.Scale = scale
        sideGrid.FillDirectionMaxCells = rows
        sideBar.Size = UDim2.fromOffset(columns * cell - SIDE_GAP, rows * cell - SIDE_GAP)
        sideBar.AnchorPoint = Vector2.new(1, 0)
        if touch then
            sideBar.Position = UDim2.new(1, -12, 0, top)
        else
            -- centred in the space below the top bar when it fits, else right under it
            local height = (rows * cell - SIDE_GAP) * scale
            local centred = (screenHeight - height) / 2
            sideBar.Position = UDim2.new(1, -14, 0, math.floor(math.max(top, centred)))
        end
        -- how much of the right edge the side buttons take (TutorialController keeps its card
        -- clear of it on small screens)
        UiBus.set("HudSideWidth", math.ceil((columns * cell - SIDE_GAP) * scale + 14))
    end
    UiBus.observe("TopBarBottom", function()
        layoutSide()
    end)
    UiBus.observe("MinimapBottom", function()
        layoutSide()
    end)

    local function publish()
        UiBus.set("HudLeftBottom", math.ceil(MARGIN + stack.AbsoluteSize.Y))
        UiBus.set("HudLeftRight", math.ceil(MARGIN + stack.AbsoluteSize.X))
        UiBus.set("HudTopBottom", if goalBar.Visible then math.ceil(GOAL_TOP + goalBar.AbsoluteSize.Y) else 0)
    end
    stack:GetPropertyChangedSignal("AbsoluteSize"):Connect(publish)
    goalBar:GetPropertyChangedSignal("AbsoluteSize"):Connect(publish)
    goalBar:GetPropertyChangedSignal("Visible"):Connect(publish)

    -- Small screens: shrink the HUD so it never crowds the view.
    local function rescale()
        local camera = Workspace.CurrentCamera
        if not camera then
            return
        end
        local viewport = camera.ViewportSize
        hudScale = math.clamp(math.min(viewport.Y / 760, viewport.X / 1180), 0.6, 1.1)
        stackScale.Scale = hudScale
        goalScale.Scale = hudScale
        toastScale.Scale = hudScale
        local compact = viewport.Y < COMPACT_HEIGHT
        UiBus.set("CompactTouch", compact and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
        if compact ~= compactTasks then
            compactTasks = compact
            renderAllTasks()
        end
        layoutSide()
        publish()
    end
    local function watchCamera()
        rescale()
        if Workspace.CurrentCamera then
            Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
        end
    end
    Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
    watchCamera()
end

return HudController
