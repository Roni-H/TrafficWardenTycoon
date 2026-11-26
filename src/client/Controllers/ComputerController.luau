--!nonstrict
--[[
    ComputerController - the office computer: "PARKING COMPANY - MANAGEMENT SYSTEM".

    Opens anywhere: from the HUD's Store / Company buttons (UiBus "OpenComputer", sectionId)
    or when the server fires CompanyOpen (the prompt at the computer). Closes with the X
    button or UiBus "CloseComputer". UiBus state: "ComputerOpen", "ComputerSection".
    It also draws the player's own company on the monitor in the world (a local SurfaceGui
    over the static boot screen).

    Sections are ModuleScripts in Client/Computer/Sections, listed in SECTIONS below (the
    sidebar is built from that list: add or remove a line there and nothing else):
        { Id, Name, Icon, build(page, ctx) -> { render(snapshot) } }
    The shell fetches CompanyGet when ClientState says the company changed and calls render() on the visible section
    whenever the snapshot changes. ctx.action(name, args) runs a CompanyAction.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local GameClock = require(Shared:WaitForChild("GameClock"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local ComputerFolder = script.Parent.Parent:WaitForChild("Computer")
local Ui = require(ComputerFolder:WaitForChild("ComputerUi"))
local SectionsFolder = ComputerFolder:WaitForChild("Sections")
local Util = script.Parent.Parent:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token
local C = Config.Company
-- The sidebar, top to bottom. One line per section; "-" draws a divider between groups.
-- The first section is the one the computer opens on.
local SECTIONS = {
    "Dashboard",
    "Tickets",
    "-",
    "Employees",
    "Shifts",
    "Areas",
    "Vehicles",
    "-",
    -- Upgrades and Cars have windows of their own (MenuController); the Dashboard shows the money.
    "Support",
    "Settings",
}
local WINDOW_SIZE = Vector2.new(1100, 760)
local SIDEBAR_WIDTH = 224
local TITLE_HEIGHT = 60
local REFRESH_SECONDS = 0.5 -- how often an open computer checks for changes
local MONITOR_REFRESH_SECONDS = 5

-- Six offices stand in the HQ Park: only the desk computer of this player's own office
-- (or the party owner's office) counts as "mine".
local function isMyComputer(screen)
    local holder = screen:FindFirstAncestorWhichIsA("Model")
    while holder and holder:GetAttribute("PlotIndex") == nil do
        holder = holder:FindFirstAncestorWhichIsA("Model")
    end
    if not holder then
        return true
    end
    local PlotLayout = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("PlotLayout"))
    return holder:GetAttribute("PlotIndex") == PlotLayout.myPlot()
end
local ComputerController = {}

function ComputerController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local getRemote = Remotes.getFunction("CompanyGet")
    local actionRemote = Remotes.getFunction("CompanyAction")

    local gui = Ui.new("ScreenGui", {
        Name = "CompanyComputer",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 8,
        IgnoreGuiInset = true,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local dim = Ui.new("Frame", {
        Name = "Dim",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
        Active = true,
        Parent = gui,
    })

    local window = Ui.new("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(WINDOW_SIZE.X, WINDOW_SIZE.Y),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        Parent = gui,
    })
    Ui.corner(window, 18)
    Ui.stroke(window, T.CardStroke:Lerp(T.Text, 0.12), 1.5)
    local uiScale = Ui.new("UIScale", { Parent = window })

    -- Title bar: company, live status and the key numbers ----------------------------------
    local titleBar = Ui.new("Frame", {
        Name = "TitleBar",
        Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Parent = window,
    })
    Ui.corner(titleBar, 18)
    Ui.new("Frame", { -- square off the bottom corners of the title bar
        Position = UDim2.new(0, 0, 1, -18),
        Size = UDim2.new(1, 0, 0, 18),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Parent = titleBar,
    })
    Ui.new("Frame", {
        Position = UDim2.new(0, 0, 1, -1),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.CardStroke,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = titleBar,
    })
    local logo = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 16, 0.5, 0),
        Size = UDim2.fromOffset(38, 38),
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = titleBar,
    })
    Ui.corner(logo, 11)
    local logoIcon = Ui.text(logo, "", 20, {
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 2,
    })
    local titleLabel = Ui.text(titleBar, "", 16, {
        Position = UDim2.fromOffset(66, 11),
        Size = UDim2.new(0, 360, 0, 20),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 2,
    })
    Ui.text(titleBar, K("computer.system"), 11, {
        Position = UDim2.fromOffset(66, 32),
        Size = UDim2.new(0, 360, 0, 14),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Muted,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 2,
    })

    local closeButton = Ui.new("TextButton", {
        Name = "Close",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(44, 44),
        BackgroundColor3 = T.Tile,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        Text = "\u{D7}",
        TextSize = 28,
        TextColor3 = T.SubText,
        ZIndex = 2,
        Parent = titleBar,
    })
    Ui.corner(closeButton, 10)
    Ui.stroke(closeButton)
    closeButton.MouseEnter:Connect(function()
        Anim.tween(closeButton, 0.12, { BackgroundColor3 = T.Danger, TextColor3 = T.Text })
    end)
    closeButton.MouseLeave:Connect(function()
        Anim.tween(closeButton, 0.12, { BackgroundColor3 = T.Tile, TextColor3 = T.SubText })
    end)

    -- Right side of the title bar: status + stat pills, laid out right to left.
    local statusRow = Ui.new("Frame", {
        Name = "Status",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -70, 0, 0),
        Size = UDim2.new(1, -508, 1, 0),
        BackgroundTransparency = 1,
        ZIndex = 2,
        Parent = titleBar,
    })
    local statusList = Ui.list(statusRow, 8, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Right)
    statusList.VerticalAlignment = Enum.VerticalAlignment.Center
    local onlineBadge = Ui.badge(statusRow, Locale.format("\u{25CF} {text}", { text = K("computer.online") }), "good", {
        LayoutOrder = 1,
        ZIndex = 2,
    })
    -- Pill with an icon and a value ("🧾 12"). Returns the value label.
    local function statPill(icon, order, color)
        local pill = Ui.new("Frame", {
            Size = UDim2.fromOffset(0, 34),
            AutomaticSize = Enum.AutomaticSize.X,
            BackgroundColor3 = T.Card,
            BorderSizePixel = 0,
            LayoutOrder = order,
            ZIndex = 2,
            Parent = statusRow,
        })
        Ui.corner(pill, 10)
        Ui.stroke(pill)
        Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 12), Parent = pill })
        local list = Ui.list(pill, 6, Enum.FillDirection.Horizontal)
        list.VerticalAlignment = Enum.VerticalAlignment.Center
        Ui.text(pill, icon, 14, {
            Size = UDim2.fromOffset(18, 34),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
            LayoutOrder = 1,
            ZIndex = 2,
        })
        return Ui.text(pill, "", 14, {
            Size = UDim2.fromOffset(0, 34),
            AutomaticSize = Enum.AutomaticSize.X,
            Font = Enum.Font.GothamBold,
            TextColor3 = color or T.Text,
            TextWrapped = false,
            LayoutOrder = 2,
            ZIndex = 2,
        })
    end
    local clockLabel = statPill("\u{1F552}", 2, T.SubText)
    local todayLabel = statPill("\u{1F9FE}", 3)
    local balanceLabel = statPill("\u{1F4B0}", 4, T.Green)

    -- Sidebar ------------------------------------------------------------------------------
    local sidebar = Ui.new("Frame", {
        Name = "Sidebar",
        Position = UDim2.fromOffset(0, TITLE_HEIGHT),
        Size = UDim2.new(0, SIDEBAR_WIDTH, 1, -TITLE_HEIGHT),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Parent = window,
    })
    Ui.corner(sidebar, 18)
    for _, patch in { { UDim2.fromScale(0, 0), UDim2.new(1, 0, 0, 18) }, { UDim2.new(1, -18, 0, 0), UDim2.new(0, 18, 1, 0) } } do
        Ui.new("Frame", { -- only the bottom-left corner stays round
            Position = patch[1],
            Size = patch[2],
            BackgroundColor3 = T.Surface,
            BorderSizePixel = 0,
            Parent = sidebar,
        })
    end
    Ui.new("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BackgroundColor3 = T.CardStroke,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = sidebar,
    })
    local nav = Ui.new("Frame", {
        Name = "Nav",
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -1, 1, -92),
        ZIndex = 2,
        Parent = sidebar,
    })
    Ui.padding(nav, 12, 12)
    Ui.list(nav, 2)

    -- Owner card at the bottom of the sidebar: avatar, name, reputation.
    local ownerCard = Ui.new("Frame", {
        Name = "Owner",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 12, 1, -12),
        Size = UDim2.new(1, -25, 0, 72),
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = sidebar,
    })
    Ui.corner(ownerCard, 14)
    Ui.stroke(ownerCard)
    local avatar = Ui.new("ImageLabel", {
        Position = UDim2.fromOffset(10, 10),
        Size = UDim2.fromOffset(30, 30),
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = ownerCard,
    })
    Ui.corner(avatar, 15)
    task.spawn(function()
        local ok, image = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
        if ok then
            avatar.Image = image
        end
    end)
    local userLabel = Ui.text(ownerCard, "", 12, {
        Position = UDim2.fromOffset(48, 9),
        Size = UDim2.new(1, -58, 0, 16),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 2,
    })
    local reputationLabel = Ui.fit(Ui.text(ownerCard, "", 11, {
        Position = UDim2.fromOffset(48, 26),
        Size = UDim2.new(1, -58, 0, 14),
        TextColor3 = T.SubText,
        TextWrapped = false,
        ZIndex = 2,
    }))
    local reputationBar, reputationFill = Ui.bar(ownerCard, 0.5, T.Accent, {
        Position = UDim2.new(0, 10, 1, -16),
        Size = UDim2.new(1, -20, 0, 6),
        ZIndex = 2,
    })
    reputationFill.ZIndex = 2
    -- Accent bar that slides to the active section.
    local navIndicator = Ui.new("Frame", {
        Position = UDim2.fromOffset(0, 12),
        Size = UDim2.fromOffset(4, 28),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 3,
        Parent = sidebar,
    })
    Ui.corner(navIndicator, 2)

    local content = Ui.new("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(SIDEBAR_WIDTH, TITLE_HEIGHT),
        Size = UDim2.new(1, -SIDEBAR_WIDTH, 1, -TITLE_HEIGHT),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = window,
    })

    local toastLabel = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, SIDEBAR_WIDTH / 2, 1, -18),
        Size = UDim2.fromOffset(0, 42),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.Tile,
        Font = Enum.Font.GothamBold,
        Text = "",
        TextSize = 16,
        TextColor3 = T.Text,
        Visible = false,
        ZIndex = 20,
        Parent = window,
    })
    Ui.corner(toastLabel, 21)
    Ui.padding(toastLabel, 0, 22)
    local toastStroke = Ui.stroke(toastLabel)

    -- State --------------------------------------------------------------------------------
    local snapshot = nil
    local renderedVersion = {} -- [sectionId] = version last rendered
    local sections = {} -- [id] = { Module, Page, Handle, Button }
    local current = nil
    local isOpen = false
    local toastId = 0
    local monitorGuis = {}
    local updateBadges -- defined after the sections are built

    local function toast(text, tone)
        text = Locale.resolve(text)
        if text == "" then
            return
        end
        toastId += 1
        local myId = toastId
        local fg, bg = Ui.tone(tone or "none")
        toastLabel.Text = text
        toastLabel.TextColor3 = if tone then fg else T.Text
        toastLabel.BackgroundColor3 = if tone then bg else T.Tile
        toastStroke.Color = if tone then fg:Lerp(bg, 0.45) else T.CardStroke
        toastLabel.Visible = true
        Sfx.play(if tone == "bad" then "Error" elseif tone == "good" then "Success" else "Notify")
        toastLabel.Position = UDim2.new(0.5, SIDEBAR_WIDTH / 2, 1, 30)
        Anim.tween(toastLabel, 0.35, { Position = UDim2.new(0.5, SIDEBAR_WIDTH / 2, 1, -18) }, Enum.EasingStyle.Back)
        task.delay(2.6, function()
            if toastId == myId then
                toastLabel.Visible = false
            end
        end)
    end

    local function clockText(clock)
        return string.format("%s %02d:%02d", L("weekday.short." .. clock.Weekday), clock.Hour, clock.Minute)
    end

    -- The player's company on the monitor in the world.
    local function updateMonitors()
        if not snapshot then
            return
        end
        for screen, refs in monitorGuis do
            refs.Logo.BackgroundColor3 = C.LogoColors[snapshot.LogoColor] or C.LogoColors[1]
            refs.Icon.Text = C.LogoIcons[snapshot.LogoIcon] or C.LogoIcons[1]
            refs.Name.Text = Locale.upper(snapshot.Name)
            local open = 0
            for _, complaint in snapshot.Complaints do
                if complaint.Status == "Open" then
                    open += 1
                end
            end
            refs.Stats.Text = L("computer.monitor", {
                amount = Format.money(snapshot.Balance),
                n = snapshot.Today.Tickets,
                open = open,
            })
        end
    end

    local function applySnapshot(newSnapshot)
        if not newSnapshot then
            return
        end
        snapshot = newSnapshot
        logo.BackgroundColor3 = C.LogoColors[snapshot.LogoColor] or C.LogoColors[1]
        logoIcon.Text = C.LogoIcons[snapshot.LogoIcon] or C.LogoIcons[1]
        titleLabel.Text = snapshot.Name
        todayLabel.Text = tostring(snapshot.Today.Tickets)
        balanceLabel.Text = Format.money(snapshot.Balance)
        balanceLabel.TextColor3 = if snapshot.Balance < 0 then T.Red else T.Green
        reputationLabel.Text = L("computer.reputation", { n = snapshot.Reputation })
        reputationFill.Size = UDim2.fromScale(snapshot.Reputation / 100, 1)
        updateMonitors()
        if updateBadges then
            updateBadges()
        end

        if current and current.Handle.render and renderedVersion[current.Id] ~= snapshot.Version then
            renderedVersion[current.Id] = snapshot.Version
            local ok, err = pcall(current.Handle.render, snapshot)
            if not ok then
                warn("[Computer] render " .. current.Id .. " failed: " .. tostring(err))
            end
        end
    end

    local stale = true -- the server has a newer company than `snapshot`
    ClientState.observe("Company", function()
        stale = true
    end)

    local function fetch()
        stale = false
        local ok, result = pcall(getRemote.InvokeServer, getRemote)
        if ok and result then
            applySnapshot(result)
        else
            stale = true
        end
        return ok and result
    end

    local function action(name, args)
        local ok, result = pcall(actionRemote.InvokeServer, actionRemote, name, args or {})
        if not ok or type(result) ~= "table" then
            toast(K("reason.connection"), "bad")
            return { ok = false }
        end
        if result.reason then
            toast(result.reason, if result.ok then "good" else "bad")
        end
        if result.snapshot then
            applySnapshot(result.snapshot)
        end
        return result
    end

    local function paintNav()
        for _, entry in sections do
            local active = current == entry
            entry.Button.BackgroundColor3 = if active then T.AmberBg else T.Tile
            entry.Button.BackgroundTransparency = if active then 0.35 else 1
            entry.Label.TextColor3 = if active then T.Text else T.SubText
            entry.Label.Font = if active then Enum.Font.GothamBold else Enum.Font.GothamMedium
            entry.Icon.TextTransparency = if active then 0 else 0.25
        end
        if current then
            local scale = math.max(uiScale.Scale, 0.01)
            local y = (current.Button.AbsolutePosition.Y - sidebar.AbsolutePosition.Y) / scale + 10
            if navIndicator.Visible then
                Anim.tween(navIndicator, 0.25, { Position = UDim2.fromOffset(0, y) }, Enum.EasingStyle.Quint)
            else
                navIndicator.Position = UDim2.fromOffset(0, y)
                navIndicator.Visible = true
            end
        end
    end

    local function openSection(id, args)
        local entry = sections[id]
        if not entry then
            return
        end
        if current then
            current.Page.Visible = false
        end
        current = entry
        UiBus.set("ComputerSection", id)
        entry.Page.Visible = true
        entry.Page.Position = UDim2.fromOffset(0, 16)
        Anim.tween(entry.Page, 0.28, { Position = UDim2.fromOffset(0, 0) })
        paintNav()
        if entry.Handle.onShow then
            entry.Handle.onShow(args)
        end
        if snapshot and entry.Handle.render then
            renderedVersion[id] = snapshot.Version
            local ok, err = pcall(entry.Handle.render, snapshot)
            if not ok then
                warn("[Computer] render " .. id .. " failed: " .. tostring(err))
            end
        end
    end

    local ctx = {
        Ui = Ui,
        Config = Config,
        Format = Format,
        Player = player,
        action = action,
        open = openSection,
        toast = toast,
        clockText = clockText,
        getSnapshot = function()
            return snapshot
        end,
        -- Force the visible section to redraw (e.g. after a local selection change).
        rerender = function()
            if current and snapshot and current.Handle.render then
                current.Handle.render(snapshot)
            end
        end,
    }

    local firstSection = nil
    for index, id in SECTIONS do
        if id == "-" then
            local gap = Ui.new("Frame", {
                Name = "Divider",
                LayoutOrder = index,
                Size = UDim2.new(1, 0, 0, 9),
                BackgroundTransparency = 1,
                Parent = nav,
            })
            Ui.new("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 8, 0.5, 0),
                Size = UDim2.new(1, -16, 0, 1),
                BackgroundColor3 = T.CardStroke,
                BackgroundTransparency = 0.4,
                BorderSizePixel = 0,
                ZIndex = 2,
                Parent = gap,
            })
            continue
        end
        local module = SectionsFolder:FindFirstChild(id)
        if not module then
            warn("[Computer] missing section " .. id)
            continue
        end
        local section = require(module)
        local page = Ui.new("Frame", {
            Name = id,
            Size = UDim2.fromScale(1, 1),
            BackgroundTransparency = 1,
            Visible = false,
            Parent = content,
        })
        local ok, handle = pcall(section.build, page, ctx)
        if not ok then
            warn("[Computer] section " .. id .. " failed to build: " .. tostring(handle))
            handle = nil
        end

        local button = Ui.new("TextButton", {
            Name = id,
            LayoutOrder = index,
            Size = UDim2.new(1, 0, 0, 48),
            BackgroundColor3 = T.Tile,
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            ZIndex = 2,
            Parent = nav,
        })
        Ui.corner(button, 12)
        local icon = Ui.text(button, section.Icon, 21, {
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(0, 30, 1, 0),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
            ZIndex = 2,
        })
        local label = Ui.fit(Ui.text(button, section.Name, 16, {
            Position = UDim2.fromOffset(50, 0),
            Size = UDim2.new(1, -88, 1, 0),
            Font = Enum.Font.GothamMedium,
            TextColor3 = T.SubText,
            TextWrapped = false,
            ZIndex = 2,
        }))
        local badge = Ui.badge(button, "", "bad", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Visible = false,
            ZIndex = 2,
        })
        button.Activated:Connect(function()
            openSection(id)
        end)
        button.MouseEnter:Connect(function()
            if sections[id] ~= current then
                button.BackgroundColor3 = T.Tile
                Anim.tween(button, 0.12, { BackgroundTransparency = 0.4 })
            end
        end)
        button.MouseLeave:Connect(function()
            if sections[id] ~= current then
                Anim.tween(button, 0.12, { BackgroundTransparency = 1 })
            end
        end)
        sections[id] = { Id = id, Module = section, Page = page, Handle = handle or {}, Button = button, Label = label, Icon = icon, Badge = badge }
        firstSection = firstSection or id
    end

    -- Red counter on Support when complaints are waiting.
    function updateBadges()
        local support = sections.Support
        if not support or not snapshot then
            return
        end
        local open = 0
        for _, complaint in snapshot.Complaints do
            if complaint.Status == "Open" then
                open += 1
            end
        end
        support.Badge.Visible = open > 0
        support.Badge.Text = tostring(open)
    end

    Locale.Changed:Connect(function()
        table.clear(renderedVersion)
        applySnapshot(snapshot)
    end)

    -- Open / close -------------------------------------------------------------------------
    local function rescale()
        local camera = Workspace.CurrentCamera
        if camera then
            local viewport = camera.ViewportSize
            uiScale.Scale = math.clamp(
                math.min((viewport.X - 40) / WINDOW_SIZE.X, (viewport.Y - 40) / WINDOW_SIZE.Y),
                0.4,
                1.25
            )
        end
    end

    -- Boot screen shown for a moment every time the computer opens.
    local boot = Ui.new("Frame", {
        Name = "Boot",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 40,
        Parent = window,
    })
    Ui.corner(boot, 18)
    local bootLogo = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0.5, -60),
        Size = UDim2.fromOffset(84, 84),
        BorderSizePixel = 0,
        ZIndex = 41,
        Parent = boot,
    })
    Ui.corner(bootLogo, 22)
    local bootIcon = Ui.text(bootLogo, "", 42, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, ZIndex = 42 })
    local bootTitle = Ui.text(boot, "", 22, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.5, 0),
        Size = UDim2.fromOffset(600, 28),
        Font = Enum.Font.GothamBlack,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 41,
    })
    local bootStatus = Ui.text(boot, "", 12, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.5, 34),
        Size = UDim2.fromOffset(600, 16),
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 41,
    })
    local bootBar, bootFill = Ui.bar(boot, 0, T.Accent, {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0.5, 64),
        Size = UDim2.fromOffset(260, 6),
        ZIndex = 41,
    })
    bootFill.ZIndex = 42

    local function playBoot()
        if not Anim.enabled() then
            boot.Visible = false
            return
        end
        local data = snapshot
        bootLogo.BackgroundColor3 = if data then C.LogoColors[data.LogoColor] or C.LogoColors[1] else C.LogoColors[1]
        bootIcon.Text = if data then C.LogoIcons[data.LogoIcon] or C.LogoIcons[1] else C.LogoIcons[1]
        bootTitle.Text = Locale.upper(if data then data.Name else C.DefaultName) .. " OS"
        bootStatus.Text = L("computer.signing_in", { name = player.DisplayName }) .. " \u{2026}"
        bootFill.Size = UDim2.fromScale(0, 1)
        boot.Visible = true
        boot.BackgroundTransparency = 0
        Anim.pop(bootLogo)
        Anim.tween(bootFill, 0.7, { Size = UDim2.fromScale(1, 1) }, Enum.EasingStyle.Quad)
        task.delay(0.75, function()
            bootStatus.Text = "\u{2713} " .. L("computer.ready")
            task.wait(0.15)
            boot.Visible = false
        end)
    end

    -- Squish + click on every button in the window (sections add theirs later too).
    local function hookButton(object)
        if object:IsA("GuiButton") then
            task.defer(function()
                local sound = object:GetAttribute("PressSound")
                Anim.press(object, if sound == "None" then false else sound or "Click")
            end)
        end
    end
    for _, object in window:GetDescendants() do
        hookButton(object)
    end
    window.DescendantAdded:Connect(hookButton)

    local openToken = 0
    local booted = false
    local function setOpen(open)
        if open == isOpen then
            return
        end
        isOpen = open
        UiBus.set("ComputerOpen", open)
        Sfx.play("Swipe")
        gui.Enabled = open
        if not open then
            return
        end
        rescale()
        Locale.bind(userLabel, "Text", K("computer.owner", { name = player.DisplayName }))
        local target = uiScale.Scale
        uiScale.Scale = target * 0.94
        Anim.tween(uiScale, 0.35, { Scale = target }, Enum.EasingStyle.Back)
        dim.BackgroundTransparency = 1
        Anim.tween(dim, 0.3, { BackgroundTransparency = 0.4 })
        if not booted then -- the boot screen only the first time: the HUD opens this often
            booted = true
            playBoot()
        end
        if not current then
            openSection(firstSection)
        end
        task.delay(0.05, paintNav) -- layout is ready one frame after the GUI is enabled
        table.clear(renderedVersion)
        fetch()

        openToken += 1
        local myToken = openToken
        task.spawn(function()
            while isOpen and myToken == openToken do
                task.wait(REFRESH_SECONDS)
                if stale then
                    fetch()
                end
            end
        end)
    end

    closeButton.Activated:Connect(function()
        setOpen(false)
    end)
    ctx.close = function()
        setOpen(false)
    end
    Remotes.get("CompanyOpen").OnClientEvent:Connect(function()
        setOpen(true)
    end)
    -- The HUD's Store / Company buttons: open anywhere, straight on a section.
    UiBus.register("OpenComputer", function(sectionId)
        setOpen(true)
        if type(sectionId) == "string" and sections[sectionId] and current ~= sections[sectionId] then
            openSection(sectionId)
            task.delay(0.05, paintNav)
        end
    end)
    UiBus.register("CloseComputer", function()
        setOpen(false)
    end)
    UiBus.observe("TabletOpen", function(value)
        if value == true then
            setOpen(false)
        end
    end)
    Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(rescale)

    -- Monitors in the world -----------------------------------------------------------------
    local function addMonitor(screen)
        if not screen:IsA("BasePart") or monitorGuis[screen] then
            return
        end
        if not isMyComputer(screen) then
            -- someone else's office: wait until it might become ours (party co-owner)
            return
        end
        local boot = screen:FindFirstChild("BootScreen")
        local face = if boot then boot.Face else Enum.NormalId.Front
        if boot then
            boot.Enabled = false
        end
        local surface = Ui.new("SurfaceGui", {
            Name = "CompanyMonitor",
            Adornee = screen,
            Face = face,
            SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
            PixelsPerStud = 80,
            LightInfluence = 0,
            Parent = gui.Parent,
        })
        local background = Ui.new("Frame", {
            Size = UDim2.fromScale(1, 1),
            BackgroundColor3 = T.Background,
            BorderSizePixel = 0,
            Parent = surface,
        })
        local logoFrame = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0.1, 0),
            Size = UDim2.fromOffset(56, 56),
            BorderSizePixel = 0,
            Parent = background,
        })
        Ui.corner(logoFrame, 12)
        local icon = Ui.text(logoFrame, "", 30, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
        local nameLabel = Ui.text(background, C.DefaultName, 26, {
            Position = UDim2.new(0, 10, 0.42, 0),
            Size = UDim2.new(1, -20, 0, 32),
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextScaled = true,
        })
        Ui.text(background, Locale.format("{a}  \u{b7}  \u{25CF} {b}", { a = K("computer.system"), b = K("computer.online") }), 13, {
            Position = UDim2.new(0, 10, 0.58, 0),
            Size = UDim2.new(1, -20, 0, 18),
            TextColor3 = T.Green,
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        local stats = Ui.text(background, "", 13, {
            Position = UDim2.new(0, 10, 0.72, 0),
            Size = UDim2.new(1, -20, 0, 18),
            TextColor3 = T.SubText,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        local clockText2 = Ui.text(background, "", 12, {
            Position = UDim2.new(0, 10, 0.85, 0),
            Size = UDim2.new(1, -20, 0, 16),
            TextColor3 = T.Muted,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        monitorGuis[screen] = { Gui = surface, Logo = logoFrame, Icon = icon, Name = nameLabel, Stats = stats, Clock = clockText2 }
        screen.AncestryChanged:Connect(function()
            if not screen:IsDescendantOf(Workspace) and monitorGuis[screen] then
                monitorGuis[screen].Gui:Destroy()
                monitorGuis[screen] = nil
            end
        end)
        updateMonitors()
    end
    for _, screen in CollectionService:GetTagged(C.ComputerTag) do
        addMonitor(screen)
    end
    CollectionService:GetInstanceAddedSignal(C.ComputerTag):Connect(addMonitor)

    -- Clocks tick locally from the shared game clock.
    task.spawn(function()
        while gui.Parent do
            local text = GameClock.text()
            clockLabel.Text = text
            for _, refs in monitorGuis do
                refs.Clock.Text = text
            end
            task.wait(0.25)
        end
    end)

    -- Keep the world monitor fresh even while the computer UI is closed.
    task.spawn(function()
        task.wait(3)
        while gui.Parent do
            if stale and not isOpen and next(monitorGuis) then
                fetch()
            end
            task.wait(MONITOR_REFRESH_SECONDS)
        end
    end)
end

return ComputerController
