--!nonstrict
--[[
    PhoneController - the warden's work phone. Not a normal phone for calls and messages:
    a work device running the city's parking-control system.

    This file is the shell: phone body, home screen (widget, app grid, dock), status bar,
    notification banners, navigation and animations. Each app is a ModuleScript in
    Client/Phone/Apps that returns
        { Id, Name, Icon, Color, Title, Badge = { Text, Tone }?, build(page, ctx) -> { onShow(args)? } }
    and is listed in DOCK or GRID below. Names, titles and messages are Locale tokens.

    Not reachable in the game any more: the HUD's gear and P open the Settings window
    (SettingsController). UiBus "TogglePhone" still opens it, but nothing calls it.
    Nothing else opens it: messages are HUD toasts and inspecting a car has its own panel.
    UiBus state "PhoneOpen" tells the other controllers.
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
local UiBus = require(Util:WaitForChild("UiBus"))

-- Dock (always at the bottom of the home screen) and the app grid above it.
-- Only four big apps: car inspection has its own panel now (InspectController), so the old
-- inspection apps (ParkingControl, Camera, Ticket, Payments, Permits, Printer, PlateLookup)
-- are no longer listed. Their modules stay in Phone/Apps.
local DOCK = {}
local GRID = { "Map", "History", "Shift", "Settings" }

local PHONE_SIZE = Vector2.new(320, 664)
local BEZEL = 9
local STATUS_HEIGHT = 38
local HEADER_HEIGHT = 50
local HOME_BAR_HEIGHT = 24
local MAX_SCALE = 1.3 -- the phone may grow to this on big screens (text stays readable)
local OPEN_POSITION = UDim2.new(1, -124, 0.5, 0) -- left of the HUD's SideBar
local CLOSED_POSITION = UDim2.new(1, 460, 0.5, 0)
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

    -- Soft drop shadow: two dark layers behind the body.
    for index, spec in { { 10, 0.82 }, { 4, 0.7 } } do
        local shadow = Ui.new("Frame", {
            Name = "Shadow" .. index,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.5, spec[1]),
            Size = UDim2.new(1, spec[1], 1, spec[1]),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BackgroundTransparency = spec[2],
            BorderSizePixel = 0,
            ZIndex = 0,
            Parent = holder,
        })
        Ui.corner(shadow, 52)
    end

    local body = Ui.new("Frame", {
        Name = "Body",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.fromRGB(30, 32, 40),
        BorderSizePixel = 0,
        Parent = holder,
    })
    Ui.corner(body, 48)
    Ui.stroke(body, Color3.fromRGB(96, 102, 118), 2)
    Ui.new("UIGradient", {
        Rotation = 35,
        Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(130, 134, 148)),
        Parent = body,
    })
    -- Side buttons (volume / power) for a bit of realism.
    for _, spec in { { -3, 124, 46 }, { -3, 180, 46 }, { PHONE_SIZE.X - 1, 156, 72 } } do
        local key = Ui.new("Frame", {
            Position = UDim2.fromOffset(spec[1], spec[2]),
            Size = UDim2.fromOffset(4, spec[3]),
            BackgroundColor3 = Color3.fromRGB(64, 68, 80),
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
    Ui.corner(screen, 40)

    local notch = Ui.new("Frame", {
        Name = "Notch",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, BEZEL + 8),
        Size = UDim2.fromOffset(88, 24),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BorderSizePixel = 0,
        ZIndex = 5,
        Parent = body,
    })
    Ui.corner(notch, 12)
    local lens = Ui.new("Frame", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -9, 0.5, 0),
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

    -- Lock-screen style: weekday, big clock, what this device is.
    local dateLabel = Ui.text(home, "", 15, {
        Position = UDim2.fromOffset(20, 52),
        Size = UDim2.new(1, -40, 0, 20),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local clockLabel = Ui.text(home, "00:00", 64, {
        Position = UDim2.fromOffset(20, 70),
        Size = UDim2.new(1, -40, 0, 66),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local subtitleLabel = Ui.fit(Ui.text(home, K("phone.subtitle"), 11, {
        Position = UDim2.fromOffset(20, 138),
        Size = UDim2.new(1, -40, 0, 14),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    }))

    -- Shift widget (frosted card): tickets, earnings and progress to the daily goal.
    local widget = Ui.new("TextButton", {
        Name = "Widget",
        Position = UDim2.fromOffset(14, 166),
        Size = UDim2.new(1, -28, 0, 92),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.55,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        Parent = home,
    })
    Ui.corner(widget, 22)
    local widgetStroke = Ui.stroke(widget, Color3.new(1, 1, 1), 1)
    widgetStroke.Transparency = 0.82
    local widgetDot = Ui.new("Frame", {
        Position = UDim2.fromOffset(16, 16),
        Size = UDim2.fromOffset(8, 8),
        BackgroundColor3 = T.Green,
        BorderSizePixel = 0,
        Parent = widget,
    })
    Ui.corner(widgetDot, 4)
    local widgetTitle = Ui.fit(Ui.text(widget, K("phone.widget.title"), 11, {
        Position = UDim2.fromOffset(30, 12),
        Size = UDim2.new(1, -62, 0, 16),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    }))
    local widgetArrow = Ui.text(widget, "\u{203A}", 20, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -14, 0, 8),
        Size = UDim2.fromOffset(14, 22),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
    })
    local widgetMain = Ui.fit(Ui.text(widget, "", 17, {
        Position = UDim2.fromOffset(16, 31),
        Size = UDim2.new(1, -32, 0, 22),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    }))
    local widgetSub = Ui.text(widget, "", 12, {
        Position = UDim2.fromOffset(16, 54),
        Size = UDim2.new(1, -32, 0, 16),
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local widgetBar, widgetFill = Ui.progress(widget, 0, T.Accent, {
        Position = UDim2.new(0, 16, 1, -16),
        Size = UDim2.new(1, -32, 0, 5),
        BackgroundColor3 = Color3.new(0.5, 0.5, 0.5),
        BackgroundTransparency = 0.6,
    })

    local appGrid = Ui.new("Frame", {
        Name = "AppGrid",
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 276),
        Size = UDim2.fromOffset(278, 262),
        BackgroundTransparency = 1,
        Parent = home,
    })
    Ui.new("UIGridLayout", {
        CellSize = UDim2.fromOffset(132, 124),
        CellPadding = UDim2.fromOffset(14, 14),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = appGrid,
    })

    local dock = Ui.new("Frame", {
        Name = "Dock",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -(HOME_BAR_HEIGHT + 6)),
        Size = UDim2.new(1, -20, 0, 92),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BackgroundTransparency = 0.6,
        BorderSizePixel = 0,
        Parent = home,
    })
    Ui.corner(dock, 28)
    dock.Visible = #DOCK > 0
    local dockStroke = Ui.stroke(dock, Color3.new(1, 1, 1), 1)
    dockStroke.Transparency = 0.82
    Ui.new("UIListLayout", {
        FillDirection = Enum.FillDirection.Horizontal,
        HorizontalAlignment = Enum.HorizontalAlignment.Center,
        VerticalAlignment = Enum.VerticalAlignment.Center,
        Padding = UDim.new(0, 8),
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
    -- Status bar + header share one slightly raised surface.
    Ui.new("Frame", {
        Name = "TopSurface",
        Size = UDim2.new(1, 0, 0, STATUS_HEIGHT + HEADER_HEIGHT),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Parent = appLayer,
    })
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
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        Parent = header,
    })
    local backButton = Ui.new("TextButton", {
        Name = "Back",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 10, 0.5, 0),
        Size = UDim2.fromOffset(40, 40),
        BackgroundColor3 = T.Tile,
        AutoButtonColor = true,
        Font = Enum.Font.GothamBold,
        Text = "\u{2039}",
        TextSize = 30,
        TextColor3 = T.Text,
        Parent = header,
    })
    Ui.corner(backButton, 20)
    Ui.stroke(backButton)
    local titleLabel = Ui.fit(Ui.text(header, "", 18, {
        Position = UDim2.fromOffset(56, 0),
        Size = UDim2.new(1, -156, 1, 0),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    }))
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

    -- Status bar (drawn: game clock, signal bars + battery) ------------------------------
    local statusTime = Ui.text(screen, "00:00", 14, {
        Position = UDim2.fromOffset(28, 9),
        Size = UDim2.fromOffset(60, 20),
        Font = Enum.Font.GothamBold,
        ZIndex = 4,
    })
    local statusRight = Ui.new("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -22, 0, 11),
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
        Position = UDim2.new(0.5, 0, 1, -8),
        Size = UDim2.fromOffset(112, 5),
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
        Size = UDim2.new(1, -20, 0, 64),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.03,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        ZIndex = 10,
        Parent = screen,
    })
    banner:SetAttribute("AnimPress", true)
    Ui.corner(banner, 20)
    local bannerStroke = Ui.stroke(banner, T.CardStroke, 1)
    local bannerIcon = Ui.new("Frame", {
        Position = UDim2.fromOffset(12, 12),
        Size = UDim2.fromOffset(40, 40),
        BorderSizePixel = 0,
        ZIndex = 11,
        Parent = banner,
    })
    Ui.corner(bannerIcon, 12)
    local bannerGlyph = Ui.text(bannerIcon, "", 20, {
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 12,
    })
    local bannerTitle = Ui.text(banner, "", 11, {
        Position = UDim2.fromOffset(62, 11),
        Size = UDim2.new(1, -74, 0, 14),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 11,
    })
    local bannerText = Ui.text(banner, "", 13, {
        Position = UDim2.fromOffset(62, 26),
        Size = UDim2.new(1, -74, 0, 32),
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
        homePill.BackgroundColor3 = if dark then DARK_TEXT else Color3.fromRGB(226, 228, 236)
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
        widget.BackgroundTransparency = if paper.Dark then 0.4 else 0.55
        dock.BackgroundColor3 = widget.BackgroundColor3
        dock.BackgroundTransparency = if paper.Dark then 0.5 else 0.6
        widgetStroke.Color = if paper.Dark then DARK_TEXT else Color3.new(1, 1, 1)
        dockStroke.Color = widgetStroke.Color
        for _, label in { widgetTitle, widgetMain, widgetSub, widgetArrow } do
            label.TextColor3 = textColor
        end
        widgetTitle.TextTransparency = 0.25
        widgetSub.TextTransparency = 0.2
        widgetArrow.TextTransparency = 0.5
        widgetFill.BackgroundColor3 = if paper.Dark then T.AccentDeep else T.Accent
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
        bannerGlyph.TextColor3 = if color then Color3.new(1, 1, 1) else T.OnAccent
        bannerStroke.Color = fg:Lerp(T.Card, 0.55)
        if Settings.get("Banners") == false then
            -- Minimal mode: a short pill at the bottom instead of a banner.
            banner.Size = UDim2.new(1, -48, 0, 38)
            banner.Position = UDim2.new(0.5, 0, 1, -(HOME_BAR_HEIGHT + 50))
            bannerIcon.Visible = false
            bannerTitle.Visible = false
            bannerText.Position = UDim2.fromOffset(14, 0)
            bannerText.Size = UDim2.new(1, -28, 1, 0)
            bannerText.TextYAlignment = Enum.TextYAlignment.Center
            banner.Visible = true
            task.delay(2.4, function()
                if bannerId == myId then
                    banner.Visible = false
                end
            end)
            return
        end
        banner.Size = UDim2.new(1, -20, 0, 64)
        bannerIcon.Visible = true
        bannerTitle.Visible = true
        bannerText.Position = UDim2.fromOffset(62, 26)
        bannerText.Size = UDim2.new(1, -74, 0, 32)
        bannerText.TextYAlignment = Enum.TextYAlignment.Top
        banner.Visible = true
        banner.Position = UDim2.new(0.5, 0, 0, -76)
        Anim.tween(banner, 0.4, { Position = UDim2.new(0.5, 0, 0, 40) }, Enum.EasingStyle.Back)
        task.delay(2.8, function()
            if bannerId ~= myId then
                return
            end
            local tween = Anim.tween(banner, 0.25, { Position = UDim2.new(0.5, 0, 0, -76) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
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
        UiBus.set("PhoneOpen", open)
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
            Size = if inDock then UDim2.fromOffset(62, 76) else UDim2.fromOffset(132, 124),
            Text = "",
            Parent = if inDock then dock else appGrid,
        })
        local square = Ui.new("Frame", {
            Name = "Square",
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 2),
            Size = if inDock then UDim2.fromOffset(54, 54) else UDim2.fromOffset(92, 92),
            BackgroundColor3 = app.Color,
            BorderSizePixel = 0,
            Parent = icon,
        })
        Ui.corner(square, if inDock then 16 else 26)
        local edge = Ui.stroke(square, Color3.new(1, 1, 1), 1)
        edge.Transparency = 0.8
        Ui.new("UIGradient", {
            Rotation = 90,
            Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(176, 178, 188)),
            Parent = square,
        })
        Ui.text(square, app.Icon, if inDock then 27 else 48, {
            Size = UDim2.fromScale(1, 1),
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        Ui.fit(Ui.text(icon, app.Name, if inDock then 11 else 16, {
            Name = "AppName",
            Position = if inDock then UDim2.new(0, -4, 0, 60) else UDim2.new(0, 0, 0, 100),
            Size = if inDock then UDim2.new(1, 8, 0, 15) else UDim2.new(1, 0, 0, 22),
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        }))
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
    UiBus.register("TogglePhone", function()
        setOpen(not isOpen)
    end)
    -- A full-screen window opening puts the phone away.
    for _, key in { "ComputerOpen", "TabletOpen", "InspectOpen", "MapOpen" } do
        UiBus.observe(key, function(value)
            if value == true then
                setOpen(false)
            end
        end)
    end
    widget.Activated:Connect(function()
        Sfx.play("Click")
        openApp("Shift")
    end)
    -- (Config.Phone.ToggleKey opens the Settings window now: SettingsController. Nothing
    -- opens the phone any more; it is kept until the team decides what to do with it.)

    -- PhoneOpenCase (old inspect flow) and LevelUp are deliberately not handled here: the
    -- phone never opens or shows a banner by itself. Messages are toasts in the HUD.

    -- Shift widget on the home screen.
    local function updateWidget()
        local session = State.Session
        widgetMain.Text = L("phone.widget.main", { n = session.Tickets, amount = Format.money(session.Earned) })
        Anim.tween(widgetFill, 0.3, { Size = UDim2.fromScale(math.clamp(session.Tickets / math.max(Config.Phone.DailyGoal, 1), 0, 1), 1) })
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
        local byHeight = (viewport.Y - 36) / PHONE_SIZE.Y
        local byWidth = (viewport.X - 140) / PHONE_SIZE.X
        local fit = math.clamp(math.min(byHeight, byWidth), 0.45, MAX_SCALE)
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
