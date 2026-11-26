--!nonstrict
--[[
    PhoneController - the warden's work phone. Not a normal phone for calls and messages:
    a work device running the city's parking-control system.

    This file is the shell: phone body, home screen (widget, app grid, dock), status bar,
    notification banners, navigation and animations. Each app is a ModuleScript in
    Client/Phone/Apps that returns
        { Id, Name, Icon, Color, Title, Badge = { Text, Tone }?, build(page, ctx) -> { onShow(args)? } }
    and is listed in DOCK or GRID below. Names, titles and messages are Locale tokens.

    Open/close: Config.Phone.ToggleKey (P) or the phone button on the right edge.
    The server opens it too (PhoneOpenCase) when the warden presses "Inspect" at a car.
    Wallpaper, size, sounds and animations follow the player's settings (Settings app).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local GameClock = require(Shared:WaitForChild("GameClock"))
local Locale = require(Shared:WaitForChild("Locale"))
local Progression = require(Shared:WaitForChild("Progression"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local PhoneFolder = Client:WaitForChild("Phone")
local Ui = require(PhoneFolder:WaitForChild("Ui"))
local State = require(PhoneFolder:WaitForChild("PhoneState"))
local AppsFolder = PhoneFolder:WaitForChild("Apps")
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Settings = require(Util:WaitForChild("Settings"))
local Sfx = require(Util:WaitForChild("Sfx"))
local Waypoint = require(Util:WaitForChild("Waypoint"))

-- Dock (always at the bottom of the home screen) and the app grid above it.
local DOCK = { "ParkingControl", "Camera", "Map", "Ticket" }
local GRID = { "PlateLookup", "Payments", "Permits", "History", "Printer", "Shift", "Settings" }

local PHONE_SIZE = Vector2.new(300, 620)
local BEZEL = 10
local STATUS_HEIGHT = 34
local HEADER_HEIGHT = 40
local HOME_BAR_HEIGHT = 26
local OPEN_POSITION = UDim2.new(1, -84, 0.5, 0)
local CLOSED_POSITION = UDim2.new(1, 420, 0.5, 0)
local PHONE_SIZES = { 0.85, 1, 1.15 } -- PhoneSize setting

-- Wallpapers (Wallpaper setting), named by the text wallpaper.<Id>. Dark = dark text on a light wallpaper.
local WALLPAPERS = {
    { Id = "Morning", Dark = true, Colors = { Color3.fromRGB(238, 242, 252), Color3.fromRGB(196, 208, 242), Color3.fromRGB(140, 160, 226) } },
    { Id = "Night", Dark = false, Colors = { Color3.fromRGB(14, 20, 44), Color3.fromRGB(40, 52, 112), Color3.fromRGB(96, 70, 164) } },
    { Id = "Aurora", Dark = false, Colors = { Color3.fromRGB(8, 30, 36), Color3.fromRGB(18, 110, 96), Color3.fromRGB(120, 204, 140) } },
    { Id = "Sunset", Dark = false, Colors = { Color3.fromRGB(255, 186, 120), Color3.fromRGB(232, 104, 112), Color3.fromRGB(104, 56, 136) } },
    { Id = "Graphite", Dark = false, Colors = { Color3.fromRGB(52, 54, 62), Color3.fromRGB(30, 32, 38), Color3.fromRGB(14, 14, 16) } },
    { Id = "Control", Dark = false, Colors = { Color3.fromRGB(64, 140, 255), Color3.fromRGB(30, 70, 160), Color3.fromRGB(12, 20, 46) } },
}

local DARK_TEXT = Color3.fromRGB(18, 22, 40)
local L, K = Locale.get, Locale.token
local TONE_ICONS = { good = "\u{2713}", bad = "!", warn = "!", info = "i", none = "i" }

local PhoneController = {}

function PhoneController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme

    local gui = Ui.new("ScreenGui", {
        Name = "WorkPhone",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 5,
        Parent = player:WaitForChild("PlayerGui"),
    })

    -- Toggle button on the right edge ---------------------------------------------------
    local toggleButton = Ui.new("TextButton", {
        Name = "PhoneButton",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(58, 58),
        BackgroundColor3 = Color3.fromRGB(24, 24, 28),
        AutoButtonColor = true,
        Font = Enum.Font.GothamBold,
        Text = "\u{1F4F1}",
        TextSize = 26,
        TextColor3 = Color3.new(1, 1, 1),
        Parent = gui,
    })
    Ui.corner(toggleButton, 16)
    Ui.stroke(toggleButton, Color3.fromRGB(80, 80, 88), 1.5)
    Ui.text(toggleButton, Config.Phone.ToggleKey.Name, 10, {
        Position = UDim2.new(0, 0, 1, -15),
        Size = UDim2.new(1, -7, 0, 12),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = T.SubText,
        Visible = UserInputService.KeyboardEnabled,
    })
    Anim.press(toggleButton, false)

    -- Phone body -------------------------------------------------------------------------
    local holder = Ui.new("Frame", {
        Name = "Phone",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = CLOSED_POSITION,
        Size = UDim2.fromOffset(PHONE_SIZE.X, PHONE_SIZE.Y),
        BackgroundTransparency = 1,
        Visible = false,
        Parent = gui,
    })
    local uiScale = Ui.new("UIScale", { Name = "PhoneScale", Parent = holder })

    local body = Ui.new("Frame", {
        Name = "Body",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(26, 26, 30),
        BorderSizePixel = 0,
        Parent = holder,
    })
    Ui.corner(body, 46)
    Ui.stroke(body, Color3.fromRGB(92, 92, 100), 2)
    Ui.new("UIGradient", {
        Rotation = 35,
        Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(150, 150, 160)),
        Parent = body,
    })
    -- Side buttons (volume / power) for a bit of realism.
    for _, spec in { { -3, 120, 46 }, { -3, 176, 46 }, { PHONE_SIZE.X - 1, 150, 70 } } do
        local key = Ui.new("Frame", {
            Position = UDim2.fromOffset(spec[1], spec[2]),
            Size = UDim2.fromOffset(4, spec[3]),
            BackgroundColor3 = Color3.fromRGB(60, 60, 66),
            BorderSizePixel = 0,
            ZIndex = 0,
            Parent = holder,
        })
        Ui.corner(key, 2)
    end

    -- CanvasGroup so the rounded corners clip everything inside the screen.
    local screen = Ui.new("CanvasGroup", {
        Name = "Screen",
        Position = UDim2.fromOffset(BEZEL, BEZEL),
        Size = UDim2.new(1, -BEZEL * 2, 1, -BEZEL * 2),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        Parent = body,
    })
    Ui.corner(screen, 36)

    local notch = Ui.new("Frame", {
        Name = "Notch",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, BEZEL + 7),
        Size = UDim2.fromOffset(92, 24),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        ZIndex = 5,
        Parent = body,
    })
    Ui.corner(notch, 12)
    local lens = Ui.new("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, 0),
        Size = UDim2.fromOffset(9, 9),
        BackgroundColor3 = Color3.fromRGB(28, 34, 52),
        BorderSizePixel = 0,
        ZIndex = 6,
        Parent = notch,
    })
    Ui.corner(lens, 5)

    -- Home screen ------------------------------------------------------------------------
    local home = Ui.new("Frame", {
        Name = "Home",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = screen,
    })
    local homeScale = Ui.new("UIScale", { Parent = home })
    local wallpaperGradient = Ui.new("UIGradient", { Rotation = 90, Parent = home })

    local clockLabel = Ui.text(home, "00:00", 56, {
        Position = UDim2.fromOffset(22, 44),
        Size = UDim2.new(1, -44, 0, 62),
        Font = Enum.Font.GothamBold,
    })
    local dateLabel = Ui.text(home, "", 15, {
        Position = UDim2.fromOffset(24, 104),
        Size = UDim2.new(1, -48, 0, 20),
        Font = Enum.Font.GothamBold,
    })
    local subtitleLabel = Ui.text(home, K("phone.subtitle"), 10, {
        Position = UDim2.fromOffset(24, 125),
        Size = UDim2.new(1, -48, 0, 14),
        Font = Enum.Font.GothamBold,
    })

    -- Shift widget (frosted card).
    local widget = Ui.new("TextButton", {
        Name = "Widget",
        Position = UDim2.fromOffset(16, 150),
        Size = UDim2.new(1, -32, 0, 66),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.55,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        Parent = home,
    })
    Ui.corner(widget, 18)
    local widgetTitle = Ui.text(widget, Locale.format("\u{23F1}\u{FE0F}  {text}", { text = K("phone.widget.title") }), 10, {
        Position = UDim2.fromOffset(14, 9),
        Size = UDim2.new(1, -28, 0, 14),
        Font = Enum.Font.GothamBold,
    })
    local widgetMain = Ui.text(widget, "", 15, {
        Position = UDim2.fromOffset(14, 25),
        Size = UDim2.new(1, -28, 0, 20),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    })
    local widgetSub = Ui.text(widget, "", 11, {
        Position = UDim2.fromOffset(14, 45),
        Size = UDim2.new(1, -28, 0, 14),
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })

    local appGrid = Ui.new("Frame", {
        Name = "AppGrid",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 232),
        Size = UDim2.fromOffset(256, 180),
        BackgroundTransparency = 1,
        Parent = home,
    })
    Ui.new("UIGridLayout", {
        CellSize = UDim2.fromOffset(58, 78),
        CellPadding = UDim2.fromOffset(8, 8),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = appGrid,
    })

    local dock = Ui.new("Frame", {
        Name = "Dock",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -(HOME_BAR_HEIGHT + 8)),
        Size = UDim2.new(1, -24, 0, 76),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
        Parent = home,
    })
    Ui.corner(dock, 26)
    Ui.new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, 12),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = dock,
    })

    -- App layer: shared header + one page per app ----------------------------------------
    local appLayer = Ui.new("Frame", {
        Name = "AppLayer",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        Visible = false,
        Parent = screen,
    })
    local openScale = Ui.new("UIScale", { Name = "OpenScale", Parent = appLayer })
    local header = Ui.new("Frame", {
        Name = "Header",
        Position = UDim2.fromOffset(0, STATUS_HEIGHT),
        Size = UDim2.new(1, 0, 0, HEADER_HEIGHT),
        BackgroundTransparency = 1,
        Parent = appLayer,
    })
    Ui.new("Frame", {
        Position = UDim2.new(0, 0, 1, -1),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.CardStroke,
        BorderSizePixel = 0,
        Parent = header,
    })
    local backButton = Ui.new("TextButton", {
        Position = UDim2.fromOffset(6, 2),
        Size = UDim2.fromOffset(34, 34),
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        Text = "\u{2039}",
        TextSize = 30,
        TextColor3 = T.Text,
        Parent = header,
    })
    local titleLabel = Ui.text(header, "", 14, {
        Position = UDim2.fromOffset(40, 0),
        Size = UDim2.new(1, -130, 1, 0),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local headerBadge = Ui.badge(header, "", "good", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Visible = false,
    })

    local pagesFrame = Ui.new("Frame", {
        Name = "Pages",
        Position = UDim2.fromOffset(0, STATUS_HEIGHT + HEADER_HEIGHT),
        Size = UDim2.new(1, 0, 1, -(STATUS_HEIGHT + HEADER_HEIGHT + HOME_BAR_HEIGHT)),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = appLayer,
    })

    -- Status bar (drawn: signal bars + battery) ------------------------------------------
    local statusTime = Ui.text(screen, "00:00", 13, {
        Position = UDim2.fromOffset(28, 7),
        Size = UDim2.fromOffset(60, 20),
        Font = Enum.Font.GothamBold,
        ZIndex = 4,
    })
    local statusRight = Ui.new("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 9),
        Size = UDim2.fromOffset(72, 16),
        BackgroundTransparency = 1,
        ZIndex = 4,
        Parent = screen,
    })
    local chromeParts = {} -- things recoloured for light / dark backgrounds
    for i = 1, 4 do
        local bar = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0, 1),
            Position = UDim2.fromOffset((i - 1) * 4, 13),
            Size = UDim2.fromOffset(3, 3 + i * 2),
            BorderSizePixel = 0,
            ZIndex = 4,
            Parent = statusRight,
        })
        Ui.corner(bar, 1)
        table.insert(chromeParts, bar)
    end
    local network = Ui.text(statusRight, "5G", 11, {
        Position = UDim2.fromOffset(19, 0),
        Size = UDim2.fromOffset(20, 14),
        Font = Enum.Font.GothamBold,
        ZIndex = 4,
    })
    local battery = Ui.new("Frame", {
        Position = UDim2.fromOffset(44, 2),
        Size = UDim2.fromOffset(23, 11),
        BackgroundTransparency = 1,
        ZIndex = 4,
        Parent = statusRight,
    })
    Ui.corner(battery, 3)
    local batteryStroke = Ui.stroke(battery, Color3.new(1, 1, 1), 1)
    local batteryFill = Ui.new("Frame", {
        Position = UDim2.fromOffset(2, 2),
        Size = UDim2.new(0.87, -4, 1, -4),
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = battery,
    })
    Ui.corner(batteryFill, 1)
    local nub = Ui.new("Frame", {
        Position = UDim2.fromOffset(68, 5),
        Size = UDim2.fromOffset(2, 5),
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = statusRight,
    })
    table.insert(chromeParts, batteryFill)
    table.insert(chromeParts, nub)

    local homeBar = Ui.new("TextButton", {
        Name = "HomeBar",
        Position = UDim2.new(0, 0, 1, -HOME_BAR_HEIGHT),
        Size = UDim2.new(1, 0, 0, HOME_BAR_HEIGHT),
        BackgroundTransparency = 1,
        Text = "",
        ZIndex = 4,
        Parent = screen,
    })
    homeBar:SetAttribute("AnimPress", true) -- no squish for the home bar
    local homePill = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -7),
        Size = UDim2.fromOffset(108, 5),
        BorderSizePixel = 0,
        ZIndex = 4,
        Parent = homeBar,
    })
    Ui.corner(homePill, 3)

    -- Notification banner (slides down from the top) + fallback pill ---------------------
    local banner = Ui.new("TextButton", {
        Name = "Banner",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, -80),
        Size = UDim2.new(1, -20, 0, 58),
        BackgroundColor3 = Color3.fromRGB(32, 32, 36),
        BackgroundTransparency = 0.05,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        ZIndex = 10,
        Parent = screen,
    })
    banner:SetAttribute("AnimPress", true)
    Ui.corner(banner, 18)
    local bannerStroke = Ui.stroke(banner, Color3.fromRGB(70, 70, 78), 1)
    local bannerIcon = Ui.new("Frame", {
        Position = UDim2.fromOffset(11, 11),
        Size = UDim2.fromOffset(36, 36),
        BorderSizePixel = 0,
        ZIndex = 11,
        Parent = banner,
    })
    Ui.corner(bannerIcon, 10)
    local bannerGlyph = Ui.text(bannerIcon, "", 18, {
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 12,
    })
    local bannerTitle = Ui.text(banner, "", 11, {
        Position = UDim2.fromOffset(56, 10),
        Size = UDim2.new(1, -66, 0, 14),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextWrapped = false,
        ZIndex = 11,
    })
    local bannerText = Ui.text(banner, "", 12, {
        Position = UDim2.fromOffset(56, 25),
        Size = UDim2.new(1, -66, 0, 28),
        Font = Enum.Font.GothamBold,
        TextYAlignment = Enum.TextYAlignment.Top,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 11,
    })

    -- Behaviour --------------------------------------------------------------------------
    local isOpen = false
    local current = nil -- entry in `pages`
    local pages = {}
    local icons = {} -- [appId] = icon button on the home screen
    local bannerId = 0
    local layerToken = 0

    local function wallpaper()
        return WALLPAPERS[Settings.get("Wallpaper")] or WALLPAPERS[1]
    end

    local function setChrome(onHome)
        local paper = wallpaper()
        local dark = onHome and paper.Dark
        local color = if dark then DARK_TEXT else T.Text
        statusTime.TextColor3 = color
        network.TextColor3 = color
        batteryStroke.Color = color
        for _, part in chromeParts do
            part.BackgroundColor3 = color
        end
        homePill.BackgroundColor3 = if dark then DARK_TEXT else Color3.fromRGB(220, 220, 226)
    end

    local function applyWallpaper()
        local paper = wallpaper()
        wallpaperGradient.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, paper.Colors[1]),
            ColorSequenceKeypoint.new(0.55, paper.Colors[2]),
            ColorSequenceKeypoint.new(1, paper.Colors[3]),
        })
        local textColor = if paper.Dark then DARK_TEXT else Color3.new(1, 1, 1)
        clockLabel.TextColor3 = textColor
        dateLabel.TextColor3 = textColor
        subtitleLabel.TextColor3 = if paper.Dark then Color3.fromRGB(78, 90, 128) else Color3.fromRGB(210, 216, 236)
        widget.BackgroundColor3 = if paper.Dark then Color3.new(1, 1, 1) else Color3.new(0, 0, 0)
        widget.BackgroundTransparency = if paper.Dark then 0.45 else 0.6
        dock.BackgroundColor3 = widget.BackgroundColor3
        dock.BackgroundTransparency = if paper.Dark then 0.55 else 0.65
        for _, label in { widgetTitle, widgetMain, widgetSub } do
            label.TextColor3 = textColor
        end
        widgetTitle.TextTransparency = 0.3
        widgetSub.TextTransparency = 0.25
        for _, icon in icons do
            local name = icon:FindFirstChild("AppName")
            if name then
                name.TextColor3 = textColor
            end
        end
        setChrome(current == nil)
    end

    -- notify(message, tone, title?, glyph?, iconColor?, silent?) - silent when the caller
    -- already played its own sound (e.g. the camera shutter).
    local function notify(message, tone, title, glyph, color, silent)
        bannerId += 1
        local myId = bannerId
        tone = tone or "info"
        if silent then
            -- no sound
        elseif tone == "bad" then
            Sfx.play("Error")
        elseif tone == "good" or tone == "info" then
            Sfx.play("Notify")
        end
        local fg = Ui.tone(tone)
        bannerTitle.Text = Locale.upper(title or (current and current.App.Name) or K("phone.name"))
        bannerText.Text = Locale.resolve(message)
        bannerIcon.BackgroundColor3 = color or fg
        bannerGlyph.Text = glyph or TONE_ICONS[tone] or "i"
        bannerGlyph.TextColor3 = if color then Color3.new(1, 1, 1) else Color3.fromRGB(16, 16, 20)
        bannerStroke.Color = fg:Lerp(Color3.fromRGB(32, 32, 36), 0.6)
        if Settings.get("Banners") == false then
            -- Minimal mode: a short pill at the bottom instead of a banner.
            banner.Size = UDim2.new(1, -60, 0, 34)
            banner.Position = UDim2.new(0.5, 0, 1, -(HOME_BAR_HEIGHT + 44))
            bannerIcon.Visible = false
            bannerTitle.Visible = false
            bannerText.Position = UDim2.fromOffset(12, 0)
            bannerText.Size = UDim2.new(1, -24, 1, 0)
            bannerText.TextYAlignment = Enum.TextYAlignment.Center
            banner.Visible = true
            task.delay(2.4, function()
                if bannerId == myId then
                    banner.Visible = false
                end
            end)
            return
        end
        banner.Size = UDim2.new(1, -20, 0, 58)
        bannerIcon.Visible = true
        bannerTitle.Visible = true
        bannerText.Position = UDim2.fromOffset(56, 25)
        bannerText.Size = UDim2.new(1, -66, 0, 28)
        bannerText.TextYAlignment = Enum.TextYAlignment.Top
        banner.Visible = true
        banner.Position = UDim2.new(0.5, 0, 0, -70)
        Anim.tween(banner, 0.4, { Position = UDim2.new(0.5, 0, 0, 36) }, Enum.EasingStyle.Back)
        task.delay(2.8, function()
            if bannerId ~= myId then
                return
            end
            local tween = Anim.tween(banner, 0.25, { Position = UDim2.new(0.5, 0, 0, -70) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
            local function hide()
                if bannerId == myId then
                    banner.Visible = false
                end
            end
            if tween then
                tween.Completed:Once(hide)
            else
                hide()
            end
        end)
    end
    banner.Activated:Connect(function()
        bannerId += 1
        banner.Visible = false
    end)

    local function toast(message, tone)
        notify(message, tone)
    end

    local function flashScreen()
        local flash = Ui.new("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BackgroundTransparency = 0.15,
            BorderSizePixel = 0,
            ZIndex = 20,
            Parent = gui,
        })
        local tween = Anim.tween(flash, 0.35, { BackgroundTransparency = 1 })
        if tween then
            tween.Completed:Once(function()
                flash:Destroy()
            end)
        else
            flash:Destroy()
        end
    end

    local function popIcons()
        local index = 0
        for _, id in GRID do
            if icons[id] then
                index += 1
                Anim.pop(icons[id], index * 0.025)
            end
        end
        for _, id in DOCK do
            if icons[id] then
                index += 1
                Anim.pop(icons[id], index * 0.025)
            end
        end
    end

    -- skipShow: the caller (openApp) runs the app's onShow itself.
    local function setOpen(open, skipShow)
        if open == isOpen then
            return
        end
        isOpen = open
        Sfx.play("Swipe")
        if open then
            holder.Visible = true
            holder.Rotation = 6
            Anim.tween(holder, 0.45, { Position = OPEN_POSITION, Rotation = 0 }, Enum.EasingStyle.Back)
            if current == nil then
                popIcons()
            elseif not skipShow and current.Handle.onShow then
                task.spawn(current.Handle.onShow)
            end
        else
            local tween = Anim.tween(holder, 0.28, { Position = CLOSED_POSITION, Rotation = 4 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
            local function hide()
                if not isOpen then
                    holder.Visible = false
                end
            end
            if tween then
                tween.Completed:Once(hide)
            else
                holder.Position = CLOSED_POSITION
                hide()
            end
        end
    end

    -- Where on the screen (0..1) an app's icon is, so the app can zoom out of it.
    local function iconAnchor(id)
        local icon = icons[id]
        local size = screen.AbsoluteSize
        if not icon or size.X <= 0 or not home.Visible then
            return Vector2.new(0.5, 0.5)
        end
        local center = icon.AbsolutePosition + icon.AbsoluteSize / 2 - screen.AbsolutePosition
        return Vector2.new(math.clamp(center.X / size.X, 0, 1), math.clamp(center.Y / size.Y, 0, 1))
    end

    local function goHome()
        if not current then
            return
        end
        local leaving = current
        current = nil
        layerToken += 1
        local myToken = layerToken
        home.Visible = true
        setChrome(true)
        Anim.tween(homeScale, 0.3, { Scale = 1 })
        local anchor = iconAnchor(leaving.App.Id)
        appLayer.AnchorPoint = anchor
        appLayer.Position = UDim2.fromScale(anchor.X, anchor.Y)
        local tween = Anim.tween(openScale, 0.26, { Scale = 0.1 }, Enum.EasingStyle.Quint, Enum.EasingDirection.In)
        local function finish()
            if layerToken == myToken then
                appLayer.Visible = false
                leaving.Page.Visible = false
                openScale.Scale = 1
            end
        end
        if tween then
            tween.Completed:Once(finish)
        else
            finish()
        end
    end

    local function openApp(id, args)
        local entry = pages[id]
        if not entry then
            return
        end
        local fromHome = current == nil
        if current and current ~= entry then
            current.Page.Visible = false
        end
        current = entry
        layerToken += 1

        Locale.bind(titleLabel, "Text", entry.App.Title)
        local badge = entry.App.Badge
        headerBadge.Visible = badge ~= nil
        if badge then
            Locale.bind(headerBadge, "Text", badge.Text)
            Ui.setTone(headerBadge, badge.Tone)
        end
        entry.Page.Visible = true
        appLayer.Visible = true
        setChrome(false)

        if fromHome and isOpen then
            -- Zoom the app out of its icon.
            local anchor = iconAnchor(id)
            appLayer.AnchorPoint = anchor
            appLayer.Position = UDim2.fromScale(anchor.X, anchor.Y)
            openScale.Scale = if Anim.enabled() then 0.1 else 1
            Anim.tween(openScale, 0.34, { Scale = 1 }, Enum.EasingStyle.Quint)
            Anim.tween(homeScale, 0.34, { Scale = 1.08 })
        else
            appLayer.AnchorPoint = Vector2.zero
            appLayer.Position = UDim2.fromScale(0, 0)
            openScale.Scale = 1
            entry.Page.Position = UDim2.fromOffset(18, 0)
            Anim.tween(entry.Page, 0.22, { Position = UDim2.fromOffset(0, 0) })
        end
        task.delay(if Anim.enabled() then 0.34 else 0, function()
            if current == entry then
                home.Visible = false
            end
        end)

        setOpen(true, true)
        if entry.Handle.onShow then
            task.spawn(entry.Handle.onShow, args)
        end
    end

    local ctx = {
        Ui = Ui,
        State = State,
        Config = Config,
        Format = Format,
        stat = ClientState.stat,
        Player = player,
        Settings = Settings,
        Sfx = Sfx,
        Anim = Anim,
        Waypoint = Waypoint,
        Wallpapers = WALLPAPERS,
        PhoneSizes = PHONE_SIZES,
        openApp = openApp,
        goHome = goHome,
        toast = toast,
        notify = notify,
        flash = flashScreen,
        isOpen = function()
            return isOpen
        end,
    }

    -- Build every app: a page and an icon (grid with a name, dock without).
    local function buildIcon(app, id, inDock, order)
        local icon = Ui.new("TextButton", {
            Name = id,
            LayoutOrder = order,
            BackgroundTransparency = 1,
            Size = UDim2.fromOffset(52, if inDock then 52 else 78),
            Text = "",
            Parent = if inDock then dock else appGrid,
        })
        local square = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 2),
            Size = UDim2.fromOffset(52, 52),
            BackgroundColor3 = app.Color,
            BorderSizePixel = 0,
            Parent = icon,
        })
        Ui.corner(square, 15)
        Ui.new("UIGradient", {
            Rotation = 90,
            Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(190, 190, 196)),
            Parent = square,
        })
        Ui.text(square, app.Icon, 25, {
            Size = UDim2.fromScale(1, 1),
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        if not inDock then
            Ui.fit(Ui.text(icon, app.Name, 11, {
                Name = "AppName",
                Position = UDim2.new(0, -6, 0, 57),
                Size = UDim2.new(1, 12, 0, 15),
                Font = Enum.Font.GothamMedium,
                TextXAlignment = Enum.TextXAlignment.Center,
                TextWrapped = false,
            }))
        end
        Anim.press(icon, "Click")
        icon.Activated:Connect(function()
            openApp(id)
        end)
        icons[id] = icon
    end

    local order = 0
    for _, list in { GRID, DOCK } do
        local inDock = list == DOCK
        for index, id in list do
            local module = AppsFolder:FindFirstChild(id)
            if not module then
                warn("[Phone] missing app module " .. id)
                continue
            end
            local app = require(module)
            local page = Ui.new("Frame", {
                Name = id,
                Size = UDim2.fromScale(1, 1),
                BackgroundTransparency = 1,
                Visible = false,
                Parent = pagesFrame,
            })
            local ok, handle = pcall(app.build, page, ctx)
            if not ok then
                warn("[Phone] app " .. id .. " failed to build: " .. tostring(handle))
                handle = nil
            end
            pages[id] = { App = app, Page = page, Handle = handle or {} }
            order += 1
            buildIcon(app, id, inDock, index)
        end
    end

    -- Squish + click sound on every button inside the phone (also ones apps add later).
    -- An app can set the attribute PressSound right after creating a button: a sound name
    -- from Config.Sounds, or "None" when it plays its own sound.
    local function hookButton(object)
        if object:IsA("GuiButton") and not object:IsDescendantOf(home) then
            task.defer(function()
                local sound = object:GetAttribute("PressSound")
                Anim.press(object, if sound == "None" then false else sound or "Click")
            end)
        end
    end
    for _, object in screen:GetDescendants() do
        hookButton(object)
    end
    screen.DescendantAdded:Connect(hookButton)

    backButton.Activated:Connect(goHome)
    homeBar.Activated:Connect(function()
        if current then
            Sfx.play("Click")
            goHome()
        else
            setOpen(false)
        end
    end)
    toggleButton.Activated:Connect(function()
        setOpen(not isOpen)
    end)
    widget.Activated:Connect(function()
        Sfx.play("Click")
        openApp("Shift")
    end)
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if not gameProcessed and input.KeyCode == Config.Phone.ToggleKey then
            setOpen(not isOpen)
        end
    end)

    -- "Inspect" at a car: open the phone straight on that vehicle.
    Remotes.get("PhoneOpenCase").OnClientEvent:Connect(function(plate)
        if type(plate) ~= "string" then
            return
        end
        -- Look the car up first so the dashboard's onShow refreshes the right vehicle.
        local record = State.lookup(plate)
        openApp("ParkingControl")
        if record then
            notify(K("phone.vehicle_selected", { plate = plate }), "info", K("app.ParkingControl.name"), "\u{1F17F}\u{FE0F}", Color3.fromRGB(34, 34, 40))
        else
            toast(K("phone.no_info"), "bad")
        end
    end)

    -- The HUD plays the sound; the phone shows it as a notification too.
    Remotes.get("LevelUp").OnClientEvent:Connect(function(level)
        local unlocks = Progression.unlocksAt(level)
        notify(L("level.n", { level = level }) .. ": " .. table.concat(unlocks, ", "), "good", K("level.up"), "\u{2B50}", Color3.fromRGB(240, 170, 40), true)
    end)

    -- Shift widget on the home screen.
    local function updateWidget()
        local session = State.Session
        widgetMain.Text = L("phone.widget.main", { n = session.Tickets, amount = Format.money(session.Earned) })
        local record = State.Record
        widgetSub.Text = if record
            then L("phone.widget.selected", { plate = record.Plate, place = record.Location })
            else L("phone.widget.sub", { n = session.Inspections, goal = Config.Phone.DailyGoal })
    end
    State.Changed:Connect(updateWidget)
    updateWidget()

    -- Fit the phone to the screen (small phones / tablets) x the PhoneSize setting.
    local function rescale()
        local camera = Workspace.CurrentCamera
        if not camera then
            return
        end
        local viewport = camera.ViewportSize
        local byHeight = (viewport.Y - 30) / PHONE_SIZE.Y
        local byWidth = (viewport.X - 100) / PHONE_SIZE.X
        local fit = math.clamp(math.min(byHeight, byWidth), 0.45, 1.15)
        local preference = PHONE_SIZES[Settings.get("PhoneSize")] or 1
        uiScale.Scale = math.min(fit * preference, byHeight)
    end
    local function watchCamera()
        rescale()
        if Workspace.CurrentCamera then
            Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(rescale)
        end
    end
    Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
    watchCamera()

    Settings.Changed:Connect(function(key)
        if key == "Wallpaper" then
            applyWallpaper()
        elseif key == "PhoneSize" then
            rescale()
        end
    end)
    applyWallpaper()
    home.Visible = true
    setChrome(true)

    -- Clock.
    task.spawn(function()
        while gui.Parent do
            local time = GameClock.time(GameClock.now())
            clockLabel.Text = time
            statusTime.Text = time
            dateLabel.Text = L("weekday.long." .. GameClock.now().Weekday)
            task.wait(0.25) -- a game minute is half a second
        end
    end)
end

return PhoneController
