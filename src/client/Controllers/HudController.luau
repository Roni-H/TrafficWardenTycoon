--!nonstrict
--[[
    HudController - everything that is always on screen, in one style (big dark rounded cards):

      top-left   LeftStack: cash card (+income/min), level card (XP bar), tasks card
                 (three quests with progress, rewards and a SKIP button)
      top-centre NextGoal bar (the next big purchase) and the level-up banner
      right edge SideBar: one column of Kit.navButton buttons SideButton_<Id> (Shop, Store,
                 Cars, Company, Phone, Property, Car, Map) right under the top bar's row.
                 They only call UiBus actions, so the controllers that own the windows
                 stay in charge. Phones get icon-only buttons and a folded tasks card.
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
local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

local BANNER_SECONDS = 4.5 -- the level-up toast above the minimap
local TOAST_SECONDS = 3
local MAX_TOASTS = 3
local TOAST_HEIGHT = 46
local TOAST_GAP = 8

local MARGIN = 14
local STACK_WIDTH = 256
local GOAL_SIZE = Vector2.new(440, 66)
local GOAL_TOP = 10
local SIDE_BUTTON = 64
local SIDE_COMPACT = 48 -- phones: icon-only buttons
local SIDE_GAP = 8
local RIDE_RESERVE = 150 -- the ride buttons under the side column (RideController)

local PURPLE = Color3.fromRGB(160, 124, 255)
local PURPLE_DEEP = Color3.fromRGB(108, 72, 224)
local PURPLE_BG = Color3.fromRGB(44, 32, 88)
local ON_GREEN = Color3.fromRGB(6, 48, 28)
local WHITE = Color3.new(1, 1, 1)
local INSET = Color3.fromRGB(12, 14, 20) -- progress bar tracks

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
local COMPACT_HEIGHT = Kit.CompactHeight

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

    local function card(parent, name, height, order, tint)
        local frame = Ui.new("Frame", {
            Name = name,
            Size = UDim2.new(1, 0, 0, height),
            BackgroundTransparency = 0.04,
            LayoutOrder = order,
            Parent = parent,
        })
        Kit.surface(frame, tint, 16)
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
            GroupTransparency = 1,
            Parent = toastHolder,
        })
        Kit.surface(frame, fg, TOAST_HEIGHT / 2, 0.72)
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
    Ui.list(stack, 6)
    local stackScale = Ui.new("UIScale", { Parent = stack })

    -- Cash card: coin, big amount, "+$X/min" and the ticket count under it.
    local cashCard = card(stack, "Cash", 60, 1, T.Green)
    local cashChip = Ui.new("Frame", {
        Name = "Icon",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 9, 0.5, 0),
        Size = UDim2.fromOffset(42, 42),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        Parent = cashCard,
    })
    Ui.corner(cashChip, 21)
    Ui.new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Color3.fromRGB(126, 246, 172), Color3.fromRGB(30, 160, 90)),
        Parent = cashChip,
    })
    Ui.stroke(cashChip, Color3.fromRGB(176, 255, 208), 2)
    Ui.text(cashChip, "$", 26, {
        Size = UDim2.fromScale(1, 1),
        Font = Kit.Font.Display,
        TextColor3 = ON_GREEN,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local moneyLabel = Ui.fit(Ui.text(cashCard, "...", 28, {
        Name = "Money",
        Position = UDim2.fromOffset(62, 3),
        Size = UDim2.new(1, -74, 0, 32),
        Font = Kit.Font.Display,
        TextWrapped = false,
    }))
    local cashRow = Ui.new("Frame", {
        Name = "Row",
        Position = UDim2.fromOffset(62, 35),
        Size = UDim2.new(1, -74, 0, 18),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = cashCard,
    })
    Ui.list(cashRow, 10, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center
    local incomeLabel = Ui.text(cashRow, "", 15, {
        Name = "Income",
        Size = UDim2.fromOffset(0, 18),
        AutomaticSize = Enum.AutomaticSize.X,
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Green,
        TextWrapped = false,
        Visible = false,
        LayoutOrder = 1,
    })
    local ticketLabel = Ui.text(cashRow, "", 15, {
        Name = "Tickets",
        Size = UDim2.fromOffset(0, 18),
        AutomaticSize = Enum.AutomaticSize.X,
        Font = Enum.Font.GothamBold,
        TextColor3 = Kit.Ink.Caption,
        TextWrapped = false,
        LayoutOrder = 2,
    })

    -- Level card: round badge, "LEVEL n", XP bar.
    local levelCard = card(stack, "Level", 48, 2, PURPLE)
    local levelBadge = Ui.new("Frame", {
        Name = "LevelChip",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 12, 0.5, 0),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        Parent = levelCard,
    })
    Ui.corner(levelBadge, 18)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(PURPLE:Lerp(WHITE, 0.15), PURPLE_DEEP), Parent = levelBadge })
    Ui.stroke(levelBadge, PURPLE:Lerp(WHITE, 0.4), 2)
    local levelNumber = Ui.fit(Ui.text(levelBadge, "1", 19, {
        Name = "Number",
        Position = UDim2.fromOffset(4, 4),
        Size = UDim2.new(1, -8, 1, -8),
        Font = Kit.Font.Display,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    }))
    local levelLabel = Ui.fit(Ui.text(levelCard, "", 16, {
        Name = "Title",
        Position = UDim2.fromOffset(62, 5),
        Size = UDim2.new(0.5, -36, 0, 20),
        Font = Kit.Font.Display,
        TextWrapped = false,
    }))
    local xpLabel = Ui.fit(Ui.text(levelCard, "", 14, {
        Name = "Xp",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 6),
        Size = UDim2.new(0.5, -40, 0, 18),
        Font = Enum.Font.GothamBold,
        TextColor3 = Kit.Ink.Caption,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    }))
    local _, xpFill = Ui.progress(levelCard, 0, WHITE, {
        Name = "XpBar",
        Position = UDim2.fromOffset(62, 29),
        Size = UDim2.new(1, -74, 0, 10),
        BackgroundColor3 = INSET,
    })
    Ui.new("UIGradient", { Color = ColorSequence.new(PURPLE_DEEP:Lerp(PURPLE, 0.5), PURPLE:Lerp(WHITE, 0.35)), Parent = xpFill })

    -- Tasks card: up to three quests. The header folds the rows away (phones start folded).
    local tasksCard = card(stack, "Tasks", 0, 3, T.Accent)
    tasksCard.AutomaticSize = Enum.AutomaticSize.Y
    tasksCard.Visible = false
    Ui.padding(tasksCard, 6, 8)
    Ui.list(tasksCard, 6)
    local tasksHeader = Ui.new("Frame", { Name = "Header", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 44), LayoutOrder = 0, Parent = tasksCard })
    local tasksToggle = Ui.new("TextButton", {
        Name = "Collapse",
        Size = UDim2.new(1, -124, 1, 0),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        Parent = tasksHeader,
    })
    Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 6), Parent = tasksToggle })
    Ui.list(tasksToggle, 6, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center
    -- "v" (open) or ">" (folded): plain letters, so no special glyph is needed
    local tasksChevron = Ui.text(tasksToggle, "v", 18, {
        Name = "Chevron",
        Size = UDim2.fromOffset(16, 18),
        Font = Kit.Font.Display,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        LayoutOrder = 1,
    })
    Ui.text(tasksToggle, K("hud.tasks"), 16, {
        Name = "Title",
        Size = UDim2.fromOffset(0, 20),
        AutomaticSize = Enum.AutomaticSize.X,
        Font = Kit.Font.Display,
        TextWrapped = false,
        LayoutOrder = 2,
    })
    local tasksCount = Ui.text(tasksToggle, "", 14, {
        Name = "Count",
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.AmberBg,
        BackgroundTransparency = 0,
        Font = Kit.Font.Display,
        TextColor3 = T.Accent,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        Visible = false,
        LayoutOrder = 3,
    })
    Ui.corner(tasksCount, 11)
    Ui.padding(tasksCount, 0, 8)
    -- Daily / weekly tasks and achievements (TasksController); pinned ones show first here.
    local allTasks = Ui.new("TextButton", {
        Name = "AllTasks",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 0, 0.5, 0),
        Size = UDim2.fromOffset(120, 40),
        BackgroundColor3 = T.AmberBg,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Kit.Font.Display,
        Text = K("hud.all_tasks"),
        TextSize = 14,
        TextColor3 = T.Accent,
        Parent = tasksHeader,
    })
    Ui.corner(allTasks, 12)
    local allStroke = Ui.stroke(allTasks, T.Accent:Lerp(T.Card, 0.5), 1.5)
    Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = allTasks })
    Ui.fit(allTasks)
    Anim.press(allTasks, "Click")
    allTasks.MouseEnter:Connect(function()
        allStroke.Color = T.Accent
    end)
    allTasks.MouseLeave:Connect(function()
        allStroke.Color = T.Accent:Lerp(T.Card, 0.5)
    end)
    allTasks.Activated:Connect(function()
        UiBus.call("ToggleTasks")
    end)

    local function rewardText(parent, color, order)
        return Ui.text(parent, "", 15, {
            Font = Kit.Font.Display,
            TextColor3 = color,
            Size = UDim2.fromOffset(0, 18),
            AutomaticSize = Enum.AutomaticSize.X,
            TextWrapped = false,
            LayoutOrder = order,
        })
    end

    local taskRows = {}
    local function makeTaskRow(index)
        local frame = Ui.new("Frame", {
            Name = "Task" .. index,
            Size = UDim2.new(1, 0, 0, 64),
            BackgroundColor3 = T.Tile,
            BackgroundTransparency = 0.15,
            BorderSizePixel = 0,
            LayoutOrder = index,
            Parent = tasksCard,
        })
        Ui.corner(frame, 12)
        local stroke = Ui.stroke(frame, T.CardStroke)
        local entry = { Frame = frame, Stroke = stroke }
        entry.Title = Ui.fit(Ui.text(frame, "", 15, {
            Name = "Title",
            Position = UDim2.fromOffset(10, 8),
            Size = UDim2.new(1, -112, 0, 18),
            Font = Enum.Font.GothamBold,
            TextWrapped = false,
        }))
        entry.Count = Ui.text(frame, "", 15, {
            Name = "Count",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -54, 0, 8),
            Size = UDim2.fromOffset(46, 18),
            Font = Kit.Font.Display,
            TextColor3 = Kit.Ink.Caption,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextWrapped = false,
        })
        Ui.fit(entry.Count)
        local chips = Ui.new("Frame", {
            Name = "Rewards",
            Position = UDim2.fromOffset(10, 30),
            Size = UDim2.new(1, -64, 0, 18),
            BackgroundTransparency = 1,
            ClipsDescendants = true,
            Parent = frame,
        })
        Ui.list(chips, 10, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center
        entry.Money = rewardText(chips, T.Green, 1)
        entry.Xp = rewardText(chips, PURPLE:Lerp(WHITE, 0.2), 2)
        local _, fill = Ui.progress(frame, 0, T.Accent, {
            AnchorPoint = Vector2.new(0.5, 1),
            Position = UDim2.new(0.5, 0, 1, -6),
            Size = UDim2.new(1, -20, 0, 5),
            BackgroundColor3 = INSET,
        })
        entry.Fill = fill
        -- Skip: a quiet square button; ">>" needs no translation
        local skip = Ui.new("TextButton", {
            Name = "Skip",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -8, 0, 8),
            Size = UDim2.fromOffset(40, 40),
            BackgroundColor3 = T.Card,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Font = Kit.Font.Display,
            Text = ">>",
            TextSize = 16,
            TextColor3 = Kit.Ink.Caption,
            Parent = frame,
        })
        Ui.corner(skip, 12)
        local skipStroke = Ui.stroke(skip, T.CardStroke, 1.5)
        skip.MouseEnter:Connect(function()
            skip.BackgroundColor3 = T.TileHover
            skip.TextColor3 = T.Text
            skipStroke.Color = T.Accent:Lerp(T.Card, 0.4)
        end)
        skip.MouseLeave:Connect(function()
            skip.BackgroundColor3 = T.Card
            skip.TextColor3 = Kit.Ink.Caption
            skipStroke.Color = T.CardStroke
        end)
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

    local tasksFolded = false -- rows hidden, only the header shows
    local tasksFoldChosen = false -- the player folded / unfolded by hand: keep it that way
    local compactTasks = false -- short screens show one task row (the rest are in ALL TASKS)
    local function renderQuests(quests)
        if type(quests) ~= "table" then
            quests = {}
        end
        local total = #quests
        if compactTasks and #quests > 1 then
            quests = { quests[1] }
        end
        tasksCard.Visible = total > 0
        tasksCount.Text = tostring(total)
        tasksCount.Visible = tasksFolded
        tasksChevron.Text = if tasksFolded then ">" else "v"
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
            entry.Frame.Visible = not tasksFolded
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
                if isNew and not tasksFolded then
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
    Anim.press(tasksToggle, "Click")
    tasksToggle.Activated:Connect(function()
        tasksFolded = not tasksFolded
        tasksFoldChosen = true
        renderAllTasks()
    end)

    local lastMoney = nil
    ClientState.observe("Money", function(money)
        Anim.countTo(moneyLabel, money, Format.money)
        -- money coming in: the amount flashes green and the coin pops
        if type(money) == "number" and lastMoney and money > lastMoney and Anim.enabled() then
            moneyLabel.TextColor3 = T.Green
            Anim.tween(moneyLabel, 0.7, { TextColor3 = T.Text }, Enum.EasingStyle.Quad)
            local coin = Anim.scaleOf(cashChip)
            coin.Scale = 1.18
            Anim.tween(coin, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
        end
        lastMoney = if type(money) == "number" then money else lastMoney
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

    -- Level-up toast: a small, punchy card just above the minimap (bottom left; on a phone,
    -- where the minimap sits top right, just under it). A gold star badge pops in with the new
    -- level, a shine sweeps across, sparkles fly, and one line says what it opened. It stays
    -- a few seconds and never covers the middle of the screen.
    local TOAST_WIDTH = 236
    local toast = Ui.new("Frame", {
        Name = "LevelUp",
        Size = UDim2.fromOffset(TOAST_WIDTH, 58),
        BackgroundColor3 = Color3.fromRGB(32, 24, 64),
        BackgroundTransparency = 0.04,
        Visible = false,
        ZIndex = 5,
        Parent = gui,
    })
    Ui.corner(toast, 16)
    local toastStroke = Ui.stroke(toast, PURPLE, 2)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 160, 210)), Parent = toast })
    local levelScale = Ui.new("UIScale", { Parent = toast })
    local levelHudScale = 1 -- the HUD scale for small screens (rescale), the pop goes up to it
    -- the shine: a soft white band that sweeps over the card once
    local shineClip = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 8, Parent = toast })
    Ui.corner(shineClip, 16)
    local shine = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(-0.3, 0.5),
        Size = UDim2.new(0, 46, 2, 0),
        Rotation = 20,
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.55,
        BorderSizePixel = 0,
        ZIndex = 8,
        Parent = shineClip,
    })
    Ui.new("UIGradient", {
        Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.2), NumberSequenceKeypoint.new(1, 1) }),
        Parent = shine,
    })
    -- the star badge with the level number
    local star = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(30, 29),
        Size = UDim2.fromOffset(46, 46),
        BackgroundColor3 = Color3.new(1, 1, 1),
        ZIndex = 6,
        Parent = toast,
    })
    Ui.corner(star, 23)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 226, 110), Color3.fromRGB(240, 150, 20)), Parent = star })
    Ui.stroke(star, Color3.fromRGB(255, 246, 200), 2)
    local starScale = Ui.new("UIScale", { Parent = star })
    local starNumber = Ui.text(star, "", 22, {
        Size = UDim2.fromScale(1, 1),
        Font = Kit.Font.Display,
        TextColor3 = Color3.fromRGB(70, 36, 0),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 7,
    })
    Ui.fit(starNumber)
    local toastTitle = Ui.text(toast, "", 19, {
        Position = UDim2.fromOffset(60, 7),
        Size = UDim2.new(1, -68, 0, 24),
        Font = Kit.Font.Display,
        TextColor3 = Kit.Ink.Gold,
        TextWrapped = false,
        ZIndex = 6,
    })
    Ui.fit(toastTitle)
    local toastUnlock = Ui.text(toast, "", 12, {
        Position = UDim2.fromOffset(60, 31),
        Size = UDim2.new(1, -68, 0, 18),
        Font = Enum.Font.GothamBold,
        TextColor3 = Kit.Ink.Caption,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 6,
    })

    -- above the minimap (computer) / under it (phone: it sits top right)
    local function toastPosition()
        local playerGui = player:FindFirstChild("PlayerGui")
        local minimapGui = playerGui and playerGui:FindFirstChild("Minimap")
        local frame = minimapGui and minimapGui:FindFirstChild("Frame")
        if frame and frame.Visible and frame.AbsoluteSize.X > 0 then
            local position, size = frame.AbsolutePosition, frame.AbsoluteSize
            -- (both ScreenGuis sit under the top bar: the same coordinates)
            local touchLayout = position.Y < Workspace.CurrentCamera.ViewportSize.Y / 2
            if touchLayout then
                toast.AnchorPoint = Vector2.new(1, 0)
                return UDim2.fromOffset(position.X + size.X, position.Y + size.Y + 30)
            end
            toast.AnchorPoint = Vector2.new(0, 1)
            return UDim2.fromOffset(position.X, position.Y - 10)
        end
        toast.AnchorPoint = Vector2.new(0, 1)
        return UDim2.new(0, 16, 1, -260)
    end

    local bannerId = 0
    Remotes.get("LevelUp").OnClientEvent:Connect(function(level)
        bannerId += 1
        local myId = bannerId
        Locale.bind(toastTitle, "Text", Locale.format("{text}!", { text = Locale.upper(L("level.up")) }))
        starNumber.Text = tostring(level)
        local unlocks = Progression.unlocksAt(level)
        local first = unlocks[1]
        if first then
            toastUnlock.Text = if #unlocks > 1 then string.format("%s  +%d", first, #unlocks - 1) else first
        else
            toastUnlock.Text = L("level.n", { level = level })
        end
        local target = toastPosition()
        toast.Position = target
        toast.Visible = true
        -- pop: the card grows in with an overshoot, the star a beat later and bigger
        levelScale.Scale = 0.4 * levelHudScale
        starScale.Scale = 0.2
        Anim.tween(levelScale, 0.35, { Scale = levelHudScale }, Enum.EasingStyle.Back)
        task.delay(0.12, function()
            if bannerId == myId then
                Anim.tween(starScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Elastic)
                Kit.burst(star, 18)
            end
        end)
        shine.Position = UDim2.fromScale(-0.3, 0.5)
        task.delay(0.3, function()
            if bannerId == myId then
                Anim.tween(shine, 0.7, { Position = UDim2.fromScale(1.3, 0.5) }, Enum.EasingStyle.Quad)
            end
        end)
        -- the frame pulses gold a couple of times
        toastStroke.Color = Color3.fromRGB(255, 214, 60)
        task.delay(1.1, function()
            if bannerId == myId then
                Anim.tween(toastStroke, 0.6, { Color = PURPLE })
            end
        end)
        Anim.pop(levelBadge)
        Sfx.play("LevelUp")
        task.delay(BANNER_SECONDS, function()
            if bannerId ~= myId then
                return
            end
            local out = Anim.tween(levelScale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
            local function hide()
                if bannerId == myId then
                    toast.Visible = false
                end
            end
            if out then
                out.Completed:Once(hide)
            else
                hide()
            end
        end)
    end)

    -- SideBar (right edge) -----------------------------------------------------------------
    local sideBar = Ui.new("Frame", {
        Name = "SideBar",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -MARGIN, 0, 100),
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

    local sideButtons = {} -- [id] = { Button, Stroke, Alert, Spec, Nav, Open }
    local layoutSide -- defined below

    local function paintSide(entry)
        entry.Nav.setOpen(entry.Open)
    end

    -- One look for all navigation (Kit.navButton, shared with the top bar).
    for index, spec in SIDE_BUTTONS do
        local nav = Kit.navButton(sideBar, {
            Name = "SideButton_" .. spec.Id,
            Icon = spec.Icon,
            Text = K("side." .. spec.Id),
            Color = spec.Color,
            Key = spec.Key.Name,
            Order = index,
            Size = SIDE_BUTTON,
            OnClick = sideActions[spec.Id],
        })
        local button = nav.Button
        button.Visible = spec.VisibleState == nil
        local entry = { Button = button, Stroke = nav.Stroke, Alert = nav.Badge, Spec = spec, Nav = nav, Open = false }
        sideButtons[spec.Id] = entry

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
        -- Phones: icon-only buttons at full size (a label would be unreadably small).
        local compact = viewport.Y < COMPACT_HEIGHT
        local size = if compact then SIDE_COMPACT else SIDE_BUTTON
        local scale = if compact then 1 else hudScale
        for _, entry in sideButtons do
            entry.Nav.setCompact(compact, size)
        end
        -- Right under the top-right buttons (TopBarController) and the boost timer, with the
        -- same gap as between the buttons: the two rows read as one "L".
        local top = (UiBus.get("TopBarBottom") or 100) + SIDE_GAP * scale
        local available
        if touch then
            -- Also under the minimap (MapController publishes where it ends; 0 on phones,
            -- which have no minimap), and clear of Roblox's jump button in the bottom-right
            -- corner (70 px on small screens, 120 px on big ones).
            top = math.max(top, (UiBus.get("MinimapBottom") or 0) + 10)
            local jumpReserve = if math.min(viewport.X, viewport.Y) <= 500 then 110 else 230
            available = screenHeight - top - jumpReserve
        else
            available = screenHeight - top - 24
        end
        -- room under the column for the ride buttons (RideController sits them there)
        available -= RIDE_RESERVE * scale
        local cell = size + SIDE_GAP
        local rows = math.clamp(math.floor((available / scale + SIDE_GAP) / cell), 1, count)
        local columns = math.ceil(count / rows)
        sideScale.Scale = scale
        sideGrid.CellSize = UDim2.fromOffset(size, size)
        sideGrid.FillDirectionMaxCells = rows
        sideBar.Size = UDim2.fromOffset(columns * cell - SIDE_GAP, rows * cell - SIDE_GAP)
        sideBar.Position = UDim2.new(1, -MARGIN, 0, math.floor(top))
        -- how much of the right edge the side buttons take (TutorialController keeps its card
        -- clear of it on small screens)
        UiBus.set("HudSideWidth", math.ceil((columns * cell - SIDE_GAP) * scale + MARGIN))
        -- where the column ends, and the middle of its right-hand row of buttons (from the
        -- right edge): the ride buttons hang under the last button there
        UiBus.set("HudSideBottom", math.ceil(top + (math.min(rows, count) * cell - SIDE_GAP) * scale))
        UiBus.set("HudSideColumnX", math.ceil(MARGIN + size * scale / 2))
        UiBus.set("HudSideScale", scale)
    end
    -- the HUD's height is only known a moment after it is made (and changes with the window)
    gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
        layoutSide()
    end)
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
        hudScale = Kit.hudScale(viewport)
        stackScale.Scale = hudScale
        goalScale.Scale = hudScale
        toastScale.Scale = hudScale
        levelHudScale = hudScale
        Kit.textScale(stack, hudScale)
        local compact = viewport.Y < COMPACT_HEIGHT
        UiBus.set("CompactTouch", compact and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
        if compact ~= compactTasks then
            compactTasks = compact
            if not tasksFoldChosen then
                tasksFolded = compact -- phones start with the rows folded away
            end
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
