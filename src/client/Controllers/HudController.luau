--!nonstrict
--[[
    HudController - everything that is always on screen, in one style (big dark rounded cards):

      top-left   LeftStack: cash card (+income/min), level card (XP bar), tasks card
                 (three quests with progress, rewards and a SKIP button)
      top-centre NextGoal bar (the next big purchase) and the level-up banner
      right edge SideBar: one column of Kit.navButton buttons SideButton_<Id> (Shop, Store,
                 Cars, Company, Phone, Property, Car) right under the top bar's row.
                 They only call UiBus actions, so the controllers that own the windows
                 stay in charge.
      phones     (isPhone) compact HUD: the tasks button and the money pill in one row with
                 the level pill under them (Pills) instead of the cards, the tasks button opening
                 the Tasks window (no tasks card), one column of wide low navy side buttons
                 (caption beside the icon) out at the screen's real right edge, above the
                 jump button (Company is in the top bar's "..." menu and the settings gear in
                 the top bar's row on phones) and a smaller level-up toast.
      toasts    UiBus.call("Toast", token, tone): quick feedback for what the player just did.
                 It goes to the notification bar (NotificationController) like the server's
                 Notify messages, so every message shows in one place.

    Reads ClientState; never changes game state itself (SKIP asks the server).
    Publishes for other controllers (gui pixels, already scaled):
      UiBus "HudLeftBottom"  bottom Y of the left stack
      UiBus "HudLeftRight"   right X of the left stack (phones: of the pills)
      UiBus "HudTopBottom"   bottom Y of the NextGoal bar (0 while it is hidden)
      UiBus "HudPhone"       true while the compact phone HUD is on (TopBarController)
      UiBus "HudSide*", "HudRideBelow"  where the side buttons are (RideController, guide)
      UiBus "HudRightWidth"  the right edge the side buttons + ride buttons take (guide)
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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
local SafeArea = require(Util:WaitForChild("SafeArea"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

local BANNER_SECONDS = 4.5 -- the level-up toast above the minimap

local MARGIN = 14
local STACK_WIDTH = 256
local GOAL_SIZE = Vector2.new(440, 66)
local GOAL_TOP = 10
local SIDE_BUTTON = 64
local SIDE_PHONE = Vector2.new(116, 40) -- phones: wide low buttons, the caption beside the icon
local SIDE_PHONE_MIN = 34 -- phones: the column's buttons get no shorter than this
local SIDE_GAP = 8
local SIDE_GAP_PHONE = 10 -- phones: room between the buttons, so a finger hits the right one
local SIDE_EDGE_PHONE = 12 -- phones: the column's gap to the screen's real right edge
-- phones: the column ends this far above the bottom, clear of Roblox's small jump button
-- (TouchGui: 70 px at UDim2.new(1, -95, 1, -90), so its top is 90 px up) with a finger's gap
local JUMP_RESERVE_PHONE = 90 + 18
local RIDE_RESERVE = 150 -- the ride buttons under the side column (RideController)
local RIDE_WIDTH = 54 + 8 -- the ride buttons' column (RideController BUTTON + 10) and its gap
local PILL = 44 -- phones: height of the money / level pills and the tasks button
local SAVING_ROW_UNTIL = 10 -- below this level the tasks card shows the money goal on top
local LEVELUP_PHONE_SCALE = 0.75 -- phones: the level-up toast is smaller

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
    -- PhoneHidden: on the phone HUD Company is in the top bar's "..." menu (TopBarController)
    { Id = "Company", Icon = "\u{1F3E2}", Color = Color3.fromRGB(104, 168, 255), Key = Enum.KeyCode.C, OwnKey = true, PhoneHidden = true },
    -- the Settings window (SettingsController); PhoneHidden: on the phone HUD it is a gear
    -- in the top bar's row
    { Id = "Phone", Icon = "\u{2699}\u{FE0F}", Color = Color3.fromRGB(255, 196, 61), Key = Config.Phone.ToggleKey, OpenState = "SettingsOpen", PhoneHidden = true },
    { Id = "Property", Icon = "\u{1F3E0}", Color = Color3.fromRGB(255, 140, 90), Key = Enum.KeyCode.T, VisibleState = "PropertyInRange", OpenState = "TabletOpen" },
    -- PhoneHidden: on the phone HUD the Car button sits with the ride buttons at the bottom right
    { Id = "Car", Icon = "\u{1F693}", Color = Color3.fromRGB(255, 107, 107), Key = Enum.KeyCode.V, VisibleState = "HasCar", PhoneHidden = true },
    -- (no Map button: the minimap says how to open the big map, M or a click; the phone HUD
    -- has no map button at all)
}

-- Phones in landscape are only ~340 px tall: below this height the HUD goes compact (one
-- task row, no minimap). Same value as MapController's COMPACT_HEIGHT.
local COMPACT_HEIGHT = Kit.CompactHeight

-- Phones get the compact HUD: small pills instead of the big cards and smaller icon-only
-- buttons, so the middle of the screen stays free. A short screen (a phone held sideways, a
-- tiny window) or a touch-only device with a phone-sized short side; tablets keep the full HUD.
local PHONE_SHORT_SIDE = 600
local function isPhone(viewport)
    if viewport.Y < COMPACT_HEIGHT then
        return true
    end
    return UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled and math.min(viewport.X, viewport.Y) < PHONE_SHORT_SIDE
end

-- 950 -> "950", 12500 -> "12.5K": the XP numbers in the narrow phone level pill
local function shortNumber(value)
    local text = string.gsub(Format.money(value), "%$", "")
    return text
end

local HudController = {}

function HudController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme

    local gui = Ui.new("ScreenGui", {
        Name = "Hud",
        ResetOnSpawn = false,
        -- phones: the side column reaches past the safe area to the real screen edge
        ClipToDeviceSafeArea = false,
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

    -- Quick feedback (UiBus "Toast") goes to the notification bar like every other message
    -- (NotificationController), so there is one place on screen for messages.
    local TONE_ICONS = { good = "✅", bad = "⚠️", warn = "⚠️" }
    local function showToast(message, tone)
        if tone == "bad" then
            Sfx.play("Error")
        end
        UiBus.call("Notify", message, { Tone = if tone and tone ~= "none" then tone else nil, Icon = TONE_ICONS[tone], Quiet = tone == "bad" })
    end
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

    -- Phones: the same tasks, money and level as small pieces shown instead of the cards
    -- (rescale below): the tasks button in front of the money pill, the level pill under the
    -- two (as wide as the row). The tasks button opens the Tasks window.
    local pills = Ui.new("Frame", {
        Name = "Pills",
        Size = UDim2.fromOffset(0, 0),
        AutomaticSize = Enum.AutomaticSize.XY,
        BackgroundTransparency = 1,
        Visible = false,
        LayoutOrder = 0,
        Parent = stack,
    })
    Ui.list(pills, 6)
    local PILL_GAP = 6
    local pillRow = Ui.new("Frame", {
        Name = "Row",
        Size = UDim2.fromOffset(0, PILL),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundTransparency = 1,
        LayoutOrder = 1,
        Parent = pills,
    })
    Ui.list(pillRow, PILL_GAP, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center

    -- Phone look: every piece on the same navy surface with a blue rim (Kit.PhoneTint); the
    -- coloured coin / badge / icons tell them apart.
    local PILL_WIDTH = 150 -- the money pill
    local LEVEL_WIDTH = PILL + PILL_GAP + PILL_WIDTH -- the level pill: as wide as the row above
    local function pill(name, order, padRight, parent, width)
        local frame = Ui.new("Frame", {
            Name = name,
            Size = UDim2.fromOffset(width, PILL),
            BackgroundTransparency = 0.04,
            LayoutOrder = order,
            Parent = parent,
        })
        Kit.surface(frame, Kit.PhoneTint, PILL / 2)
        Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, padRight), Parent = frame })
        Ui.list(frame, 8, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center
        return frame
    end

    local function roundChip(parent, top, bottom, rim)
        local chip = Ui.new("Frame", {
            Name = "Icon",
            Size = UDim2.fromOffset(PILL - 8, PILL - 8),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            LayoutOrder = 1,
            Parent = parent,
        })
        Ui.corner(chip, (PILL - 8) / 2)
        Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(top, bottom), Parent = chip })
        Ui.stroke(chip, rim, 2)
        return chip
    end

    -- money pill: coin, the amount and a green "+" (the Robux store, like the Shop button)
    local cashPill = pill("CashPill", 2, 6, pillRow, PILL_WIDTH)
    local pillCoin = roundChip(cashPill, Color3.fromRGB(126, 246, 172), Color3.fromRGB(30, 160, 90), Color3.fromRGB(176, 255, 208))
    Ui.text(pillCoin, "$", 19, {
        Size = UDim2.fromScale(1, 1),
        Font = Kit.Font.Display,
        TextColor3 = ON_GREEN,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    -- (the amount takes what the coin and the "+" leave; long amounts shrink)
    local pillMoney = Ui.fit(Ui.text(cashPill, "...", 19, {
        Name = "Money",
        Size = UDim2.fromOffset(PILL_WIDTH - 4 - (PILL - 8) - 8 - 8 - 32 - 6, PILL - 14),
        Font = Kit.Font.Display,
        TextWrapped = false,
        LayoutOrder = 2,
    }))
    local plus = Ui.new("TextButton", {
        Name = "Add",
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = Color3.fromRGB(52, 200, 110),
        AutoButtonColor = false,
        Font = Kit.Font.Display,
        Text = "+",
        TextSize = 24,
        TextColor3 = WHITE,
        LayoutOrder = 3,
        Parent = cashPill,
    })
    Ui.corner(plus, 16)
    Ui.stroke(plus, Color3.fromRGB(176, 255, 208), 1.5)
    Anim.press(plus, "Click")
    plus.Activated:Connect(function()
        UiBus.call("ToggleStore")
    end)

    -- level pill: badge with the level, "x/y XP" over a thin XP bar
    local levelPill = pill("LevelPill", 2, 14, pills, LEVEL_WIDTH)
    local pillBadge = roundChip(levelPill, PURPLE:Lerp(WHITE, 0.15), PURPLE_DEEP, PURPLE:Lerp(WHITE, 0.4))
    local pillLevel = Ui.fit(Ui.text(pillBadge, "1", 17, {
        Name = "Number",
        Position = UDim2.fromOffset(3, 3),
        Size = UDim2.new(1, -6, 1, -6),
        Font = Kit.Font.Display,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    }))
    local xpColumn = Ui.new("Frame", {
        Name = "Xp",
        Size = UDim2.fromOffset(LEVEL_WIDTH - 4 - (PILL - 8) - 8 - 14, PILL - 8),
        BackgroundTransparency = 1,
        LayoutOrder = 2,
        Parent = levelPill,
    })
    Ui.list(xpColumn, 4).VerticalAlignment = Enum.VerticalAlignment.Center
    local pillXp = Ui.fit(Ui.text(xpColumn, "", 13, {
        Name = "Numbers",
        Size = UDim2.new(1, 0, 0, 15),
        Font = Kit.Font.Display,
        TextWrapped = false,
        LayoutOrder = 1,
    }))
    local _, pillXpFill = Ui.progress(xpColumn, 0, WHITE, {
        Name = "XpBar",
        Size = UDim2.new(1, 0, 0, 7),
        BackgroundColor3 = INSET,
        LayoutOrder = 2,
    })
    Ui.new("UIGradient", { Color = ColorSequence.new(PURPLE_DEEP:Lerp(PURPLE, 0.5), PURPLE:Lerp(WHITE, 0.35)), Parent = pillXpFill })

    -- tasks button: a clipboard with the number of tasks, in front of the money; a tap opens
    -- the Tasks window (TasksController)
    local tasksPill = Ui.new("TextButton", {
        Name = "TasksPill",
        Size = UDim2.fromOffset(PILL, PILL),
        BackgroundTransparency = 0.04,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        LayoutOrder = 1,
        Parent = pillRow,
    })
    local tasksPillStroke = Kit.surface(tasksPill, Kit.PhoneTint, 14)
    Ui.text(tasksPill, "\u{1F4CB}", 25, {
        Name = "Icon",
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local tasksPillCount = Kit.badge(tasksPill, { BackgroundColor3 = T.Accent, TextColor3 = T.OnAccent, Visible = true })
    Anim.press(tasksPill, "Click")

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
    local phone = false -- the compact phone HUD (pills); set by rescale()
    local function renderQuests(quests)
        if type(quests) ~= "table" then
            quests = {}
        end
        local total = #quests
        if compactTasks and #quests > 1 then
            quests = { quests[1] }
        end
        -- phones: no tasks card (the tasks button opens the Tasks window), no folding
        local folded = tasksFolded and not phone
        tasksCard.Visible = total > 0 and not phone -- phones: the tasks button opens the window
        tasksPill.Visible = total > 0
        tasksPillCount.Text = tostring(total)
        tasksCount.Text = tostring(total)
        tasksCount.Visible = folded
        tasksChevron.Text = if folded then ">" else "v"
        -- phones: no folding, the list is open whenever the card shows
        tasksChevron.Visible = not phone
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
            entry.Frame.Visible = not folded
            local mark = if quest.Saving then "\u{1F3AF}" elseif quest.Pinned then "\u{1F4CC}" else nil
            setText(entry.Title, if mark then Locale.format(mark .. " {t}", { t = quest.Title }) else quest.Title)
            local goal = math.max(tonumber(quest.Goal) or 1, 1)
            local progress = math.clamp(tonumber(quest.Progress) or 0, 0, goal)
            local done = quest.Done == true
            local wasDone = entry.Done and not isNew
            entry.Done = done

            entry.Count.Text = if done then "\u{2713}"
                elseif quest.Saving then Format.money(math.floor(progress)) .. " / " .. Format.money(goal)
                else string.format("%d/%d", progress, goal)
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
                if isNew and not folded then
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
        -- the first minutes: what to save up for (GoalService NextGoal, a money goal such as the
        -- first patrol car) sits on top, so early money has a target
        local goal = ClientState.get("NextGoal")
        local level = ClientState.get("Level") or 1
        if type(goal) == "table" and goal.Money == true and goal.Title and level < SAVING_ROW_UNTIL then
            table.insert(list, 1, { Id = "SavingGoal", Title = goal.Title, Goal = goal.Target, Progress = goal.Current, Saving = true, Pinned = true })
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
    ClientState.observe("NextGoal", renderAllTasks)
    ClientState.observe("Level", renderAllTasks)
    ClientState.observe("Tasks", renderAllTasks)
    Anim.press(tasksToggle, "Click")
    tasksToggle.Activated:Connect(function()
        tasksFolded = not tasksFolded
        tasksFoldChosen = true
        renderAllTasks()
    end)
    -- phones: the tasks button opens the full Tasks window (TasksController) right away; a
    -- drop-down here would cover the screen
    tasksPill.Activated:Connect(function()
        UiBus.call("ToggleTasks")
    end)
    UiBus.observe("TasksOpen", function(open)
        tasksPillStroke.Color = if open then T.Accent else Kit.PhoneTint:Lerp(T.Card, 0.5)
    end)

    local lastMoney = nil
    ClientState.observe("Money", function(money)
        Anim.countTo(moneyLabel, money, Format.money)
        Anim.countTo(pillMoney, money, Format.money)
        -- money coming in: the amount flashes green and the coin pops
        if type(money) == "number" and lastMoney and money > lastMoney and Anim.enabled() then
            local label = if phone then pillMoney else moneyLabel
            label.TextColor3 = T.Green
            Anim.tween(label, 0.7, { TextColor3 = T.Text }, Enum.EasingStyle.Quad)
            local coin = Anim.scaleOf(if phone then pillCoin else cashChip)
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
        local fraction = if needed then math.clamp(xp / needed, 0, 1) else 1
        Anim.tween(xpFill, 0.3, { Size = UDim2.fromScale(fraction, 1) })
        pillLevel.Text = tostring(level)
        pillXp.Text = if needed then string.format("%s/%s XP", shortNumber(xp), shortNumber(needed)) else L("level.max")
        Anim.tween(pillXpFill, 0.3, { Size = UDim2.fromScale(fraction, 1) })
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
        -- no minimap (phones): at the left edge just under the HUD pills (money, level,
        -- tasks), so it never covers the money or the middle; kept on the screen when the
        -- tasks card is open
        toast.AnchorPoint = Vector2.new(0, 0)
        local y = (UiBus.get("HudLeftBottom") or 180) + 8
        local lowest = gui.AbsoluteSize.Y - toast.Size.Y.Offset * levelHudScale - 8
        return UDim2.fromOffset(MARGIN, math.floor(math.max(math.min(y, lowest), MARGIN)))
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
        UiBus.set("LevelToastShowing", true) -- the city event card steps aside (EventController)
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
        Anim.pop(if phone then pillBadge else levelBadge)
        Sfx.play("LevelUp")
        task.delay(BANNER_SECONDS, function()
            if bannerId ~= myId then
                return
            end
            local out = Anim.tween(levelScale, 0.2, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
            local function hide()
                if bannerId == myId then
                    toast.Visible = false
                    UiBus.set("LevelToastShowing", false)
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
            UiBus.call("ToggleCompany")
        end,
        Phone = function()
            UiBus.call("ToggleSettings")
        end,
        Property = function()
            UiBus.call("ToggleTablet")
        end,
        Car = function()
            UiBus.call("CallCar")
        end,
    }

    -- the company window (the computer's dashboard); also the phone's "..." menu (TopBar)
    UiBus.register("ToggleCompany", function()
        local section = UiBus.get("ComputerSection")
        if UiBus.get("ComputerOpen") and section ~= "Shop" and section ~= "Cars" then
            UiBus.call("CloseComputer")
        else
            UiBus.call("OpenComputer", "Dashboard")
        end
    end)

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
        button.Visible = spec.VisibleState == nil and not (spec.PhoneHidden and phone)
        local entry = { Button = button, Stroke = nav.Stroke, Alert = nav.Badge, Spec = spec, Nav = nav, Open = false }
        sideButtons[spec.Id] = entry

        if spec.VisibleState then
            UiBus.observe(spec.VisibleState, function(value)
                local show = value == true and not (spec.PhoneHidden and phone)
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
        local onPhone = isPhone(viewport)
        local gap = if onPhone then SIDE_GAP_PHONE else SIDE_GAP
        local scale = if onPhone then 1 else hudScale
        -- Right under the top-right buttons (TopBarController) and the boost timer, with the
        -- same gap as between the buttons: the two rows read as one "L".
        local top = (UiBus.get("TopBarBottom") or 100) + gap * scale
        -- phones: out at the screen's real right edge, in the room the HUD's safe area leaves
        -- beside the rounded corners, but clear of the notch when the phone is turned so that
        -- it is on the right (SafeArea; a negative gap = right of the HUD's own edge)
        local edge = if onPhone then SafeArea.rightGap(SIDE_EDGE_PHONE) else MARGIN
        local available
        if onPhone then
            -- phones: always above the jump button (also a phone-sized window with a
            -- keyboard: the simulator reports one)
            available = screenHeight - top - JUMP_RESERVE_PHONE
        elseif touch then
            -- Also under the minimap (MapController publishes where it ends; 0 on phones,
            -- which have no minimap), and clear of Roblox's jump button in the bottom-right
            -- corner (70 px on small screens, 120 px on big ones).
            top = math.max(top, (UiBus.get("MinimapBottom") or 0) + 10)
            -- (phones: just above the small 70 px button, whose top is 90 px from the bottom)
            local small = math.min(viewport.X, viewport.Y) <= 500
            local jumpReserve = if small then 110 else 230
            available = screenHeight - top - jumpReserve
        else
            available = screenHeight - top - 24
        end
        local width, height = SIDE_BUTTON, SIDE_BUTTON
        local function rowsFor(space)
            return math.clamp(math.floor((space / scale + gap) / (height + gap)), 1, count)
        end
        local rideBelow, rows
        if onPhone then
            -- Phones: one column of wide, low navy buttons (icon with the caption beside it)
            -- down the right edge, well apart; they get lower to fit the screen (never below
            -- SIDE_PHONE_MIN) and only then does a second column start. The ride buttons sit
            -- at the bottom right on phones (RideController), next to the jump button.
            height = math.clamp(math.floor((available / scale + gap) / count - gap), SIDE_PHONE_MIN, SIDE_PHONE.Y)
            width = SIDE_PHONE.X
            rows = rowsFor(available)
            rideBelow = false
        elseif touch then
            -- Tablets: the ride buttons are at the left (RideController), the column has the
            -- right edge to itself.
            rideBelow = true
            rows = rowsFor(available)
        else
            -- The ride buttons (RideController) hang under the column when the whole column
            -- still fits in one row with them; otherwise they stand beside the column's foot.
            rideBelow = rowsFor(available - RIDE_RESERVE * scale) >= count
            rows = rowsFor(if rideBelow then available - RIDE_RESERVE * scale else available)
        end
        for _, entry in sideButtons do
            entry.Nav.setPhone(onPhone, width, height, true, onPhone)
        end
        local columns = math.ceil(count / rows)
        local barWidth, barHeight = columns * (width + gap) - gap, rows * (height + gap) - gap
        sideScale.Scale = scale
        sideGrid.CellSize = UDim2.fromOffset(width, height)
        sideGrid.CellPadding = UDim2.fromOffset(gap, gap)
        sideGrid.FillDirectionMaxCells = rows
        sideBar.Size = UDim2.fromOffset(barWidth, barHeight)
        sideBar.Position = UDim2.new(1, -edge, 0, math.floor(top))
        -- how much of the right edge the side buttons take (TutorialController keeps its card
        -- clear of it on small screens)
        local sideWidth = math.max(math.ceil(barWidth * scale + edge), 0)
        UiBus.set("HudSideWidth", sideWidth)
        -- where the column ends, and the middle of its right-hand row of buttons (from the
        -- right edge): the ride buttons hang under the last button there
        UiBus.set("HudSideBottom", math.ceil(top + (math.min(rows, count) * (height + gap) - gap) * scale))
        UiBus.set("HudSideColumnX", math.ceil(edge + width * scale / 2))
        UiBus.set("HudSideScale", scale)
        UiBus.set("HudRideBelow", rideBelow)
        -- all of the right edge, also the ride buttons when they stand beside the column
        -- (TutorialController keeps its card clear of them)
        UiBus.set("HudRightWidth", if rideBelow or onPhone then sideWidth else sideWidth + math.ceil(RIDE_WIDTH * scale))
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
    SafeArea.Changed:Connect(function()
        layoutSide()
    end)

    local function publish()
        UiBus.set("HudLeftBottom", math.ceil(MARGIN + stack.AbsoluteSize.Y))
        -- phones: only the pills take the corner unless the tasks card is open
        local width = if phone and not tasksCard.Visible then pills.AbsoluteSize.X else stack.AbsoluteSize.X
        UiBus.set("HudLeftRight", math.ceil(MARGIN + width))
        UiBus.set("HudTopBottom", if goalBar.Visible then math.ceil(GOAL_TOP + goalBar.AbsoluteSize.Y) else 0)
    end
    stack:GetPropertyChangedSignal("AbsoluteSize"):Connect(publish)
    pills:GetPropertyChangedSignal("AbsoluteSize"):Connect(publish)
    tasksCard:GetPropertyChangedSignal("Visible"):Connect(publish)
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
        local isPhoneNow = isPhone(viewport)
        -- phones: the pills are designed at their real size (touch targets stay 40 px)
        stackScale.Scale = if isPhoneNow then 1 else hudScale
        goalScale.Scale = hudScale
        levelHudScale = if isPhoneNow then LEVELUP_PHONE_SCALE else hudScale
        Kit.textScale(stack, stackScale.Scale)
        local compact = viewport.Y < COMPACT_HEIGHT
        UiBus.set("CompactTouch", compact and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled)
        local changed = false
        if compact ~= compactTasks then
            compactTasks = compact
            if not tasksFoldChosen then
                tasksFolded = compact -- short screens start with the rows folded away
            end
            changed = true
        end
        if isPhoneNow ~= phone then
            phone = isPhoneNow
            cashCard.Visible = not phone
            levelCard.Visible = not phone
            pills.Visible = phone
            for _, entry in sideButtons do
                local spec = entry.Spec
                if spec.PhoneHidden then
                    entry.Button.Visible = (spec.VisibleState == nil or UiBus.get(spec.VisibleState) == true) and not phone
                end
            end
            changed = true
        end
        -- TopBarController sizes its row the same way
        UiBus.set("HudPhone", phone)
        if changed then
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
