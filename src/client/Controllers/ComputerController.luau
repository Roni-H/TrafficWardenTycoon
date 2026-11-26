--!nonstrict
--[[
    ComputerController - the office computer: "PARKING COMPANY - MANAGEMENT SYSTEM".

    Opens when the server fires CompanyOpen (the prompt at the computer) and closes with
    the X button or when the player walks away. It also draws the player's own company
    on the monitor in the world (a local SurfaceGui over the static boot screen).

    Sections are ModuleScripts in Client/Computer/Sections, listed in SECTION_ORDER:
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

local L, K = Locale.get, Locale.token
local C = Config.Company
local SECTION_ORDER = {
    "Dashboard",
    "Tickets",
    "Employees",
    "Finance",
    "Shop",
    "Office",
    "Areas",
    "Vehicles",
    "Support",
    "Shifts",
    "Settings",
}
local WINDOW_SIZE = Vector2.new(1040, 640)
local SIDEBAR_WIDTH = 210
local TITLE_HEIGHT = 48
local REFRESH_SECONDS = 0.5 -- how often an open computer checks for changes
local MONITOR_REFRESH_SECONDS = 5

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
        BackgroundTransparency = 0.45,
        BorderSizePixel = 0,
        Active = true,
        Parent = gui,
    })

    local window = Ui.new("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(WINDOW_SIZE.X, WINDOW_SIZE.Y),
        BackgroundColor3 = Color3.fromRGB(10, 12, 18),
        BorderSizePixel = 0,
        Parent = gui,
    })
    Ui.corner(window, 14)
    Ui.stroke(window, Color3.fromRGB(60, 66, 82), 2)
    local uiScale = Ui.new("UIScale", { Parent = window })

    -- Title bar ----------------------------------------------------------------------------
    local titleBar = Ui.new("Frame", {
        Name = "TitleBar",
        Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
        BackgroundColor3 = Color3.fromRGB(16, 20, 30),
        BorderSizePixel = 0,
        Parent = window,
    })
    Ui.corner(titleBar, 14)
    Ui.new("Frame", { -- square off the bottom corners of the title bar
        Position = UDim2.new(0, 0, 1, -14),
        Size = UDim2.new(1, 0, 0, 14),
        BackgroundColor3 = Color3.fromRGB(16, 20, 30),
        BorderSizePixel = 0,
        Parent = titleBar,
    })
    Ui.new("Frame", {
        Position = UDim2.new(0, 0, 1, -1),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.CardStroke,
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = titleBar,
    })
    local logo = Ui.new("Frame", {
        Position = UDim2.fromOffset(14, 9),
        Size = UDim2.fromOffset(30, 30),
        BorderSizePixel = 0,
        ZIndex = 2,
        Parent = titleBar,
    })
    Ui.corner(logo, 8)
    local logoIcon = Ui.text(logo, "", 16, {
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        ZIndex = 2,
    })
    local titleLabel = Ui.text(titleBar, "", 15, {
        Position = UDim2.fromOffset(54, 0),
        Size = UDim2.new(0, 480, 1, 0),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 2,
    })
    local onlineBadge = Ui.badge(titleBar, Locale.format("\u{25CF} {text}", { text = K("computer.online") }), "good", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -330, 0.5, 0),
        ZIndex = 2,
    })
    local clockLabel = Ui.text(titleBar, "", 13, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -190, 0, 0),
        Size = UDim2.new(0, 130, 1, 0),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextColor3 = T.SubText,
        ZIndex = 2,
    })
    local balanceLabel = Ui.text(titleBar, "", 15, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -56, 0, 0),
        Size = UDim2.new(0, 130, 1, 0),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        ZIndex = 2,
    })
    local closeButton = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, 0),
        Size = UDim2.fromOffset(32, 32),
        BackgroundColor3 = T.Tile,
        AutoButtonColor = true,
        Font = Enum.Font.GothamBold,
        Text = "\u{D7}",
        TextSize = 14,
        TextColor3 = T.Text,
        ZIndex = 2,
        Parent = titleBar,
    })
    Ui.corner(closeButton, 8)

    -- Sidebar ------------------------------------------------------------------------------
    local sidebar = Ui.new("Frame", {
        Name = "Sidebar",
        Position = UDim2.fromOffset(0, TITLE_HEIGHT),
        Size = UDim2.new(0, SIDEBAR_WIDTH, 1, -TITLE_HEIGHT),
        BackgroundTransparency = 1,
        Parent = window,
    })
    Ui.new("Frame", {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 1, 1, 0),
        BackgroundColor3 = T.CardStroke,
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    local nav = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, -1, 1, -70),
        Parent = sidebar,
    })
    Ui.padding(nav, 12, 10)
    Ui.list(nav, 4)
    local avatar = Ui.new("ImageLabel", {
        Position = UDim2.new(0, 14, 1, -64),
        Size = UDim2.fromOffset(22, 22),
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        Parent = sidebar,
    })
    Ui.corner(avatar, 11)
    task.spawn(function()
        local ok, image = pcall(Players.GetUserThumbnailAsync, Players, player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size48x48)
        if ok then
            avatar.Image = image
        end
    end)
    local userLabel = Ui.text(sidebar, "", 11, {
        Position = UDim2.new(0, 42, 1, -61),
        Size = UDim2.new(1, -56, 0, 16),
        TextColor3 = T.SubText,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    -- Accent bar that slides to the active section.
    local navIndicator = Ui.new("Frame", {
        Position = UDim2.fromOffset(4, 12),
        Size = UDim2.fromOffset(4, 24),
        BackgroundColor3 = T.Blue,
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 3,
        Parent = sidebar,
    })
    Ui.corner(navIndicator, 2)
    local reputationLabel = Ui.text(sidebar, "", 11, {
        Position = UDim2.new(0, 14, 1, -40),
        Size = UDim2.new(1, -28, 0, 16),
        Font = Enum.Font.GothamBold,
    })
    local _, reputationFill = Ui.bar(sidebar, 0.5, T.Blue, {
        Position = UDim2.new(0, 14, 1, -20),
        Size = UDim2.new(1, -28, 0, 6),
    })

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
        Position = UDim2.new(0.5, SIDEBAR_WIDTH / 2, 1, -16),
        Size = UDim2.fromOffset(0, 34),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.Tile,
        Font = Enum.Font.GothamBold,
        Text = "",
        TextSize = 13,
        TextColor3 = T.Text,
        Visible = false,
        ZIndex = 20,
        Parent = window,
    })
    Ui.corner(toastLabel, 10)
    Ui.padding(toastLabel, 0, 16)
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
        toastStroke.Color = if tone then fg else T.CardStroke
        toastLabel.Visible = true
        Sfx.play(if tone == "bad" then "Error" elseif tone == "good" then "Success" else "Notify")
        toastLabel.Position = UDim2.new(0.5, SIDEBAR_WIDTH / 2, 1, 30)
        Anim.tween(toastLabel, 0.35, { Position = UDim2.new(0.5, SIDEBAR_WIDTH / 2, 1, -16) }, Enum.EasingStyle.Back)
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
        titleLabel.Text = Locale.upper(snapshot.Name) .. "  \u{2013}  " .. L("computer.system")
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
        for id, entry in sections do
            local active = current == entry
            entry.Button.BackgroundColor3 = if active then T.BlueBg else Color3.fromRGB(10, 12, 18)
            entry.Button.BackgroundTransparency = if active then 0 else 1
            entry.Label.TextColor3 = if active then T.Blue else T.SubText
            entry.Label.Font = if active then Enum.Font.GothamBold else Enum.Font.GothamMedium
        end
        if current then
            local scale = math.max(uiScale.Scale, 0.01)
            local y = (current.Button.AbsolutePosition.Y - sidebar.AbsolutePosition.Y) / scale + 8
            if navIndicator.Visible then
                Anim.tween(navIndicator, 0.25, { Position = UDim2.fromOffset(4, y) }, Enum.EasingStyle.Quint)
            else
                navIndicator.Position = UDim2.fromOffset(4, y)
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

    for index, id in SECTION_ORDER do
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
            Size = UDim2.new(1, 0, 0, 40),
            BackgroundTransparency = 1,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            Parent = nav,
        })
        Ui.corner(button, 10)
        Ui.text(button, section.Icon, 16, {
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(0, 26, 1, 0),
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        local label = Ui.fit(Ui.text(button, section.Name, 14, {
            Position = UDim2.fromOffset(44, 0),
            Size = UDim2.new(1, -50, 1, 0),
            Font = Enum.Font.GothamMedium,
            TextColor3 = T.SubText,
            TextWrapped = false,
        }))
        local badge = Ui.badge(button, "", "bad", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, -8, 0.5, 0),
            Visible = false,
        })
        button.Activated:Connect(function()
            openSection(id)
        end)
        button.MouseEnter:Connect(function()
            if sections[id] ~= current then
                button.BackgroundColor3 = T.Tile
                Anim.tween(button, 0.12, { BackgroundTransparency = 0.5 })
            end
        end)
        button.MouseLeave:Connect(function()
            if sections[id] ~= current then
                Anim.tween(button, 0.12, { BackgroundTransparency = 1 })
            end
        end)
        sections[id] = { Id = id, Module = section, Page = page, Handle = handle or {}, Button = button, Label = label, Badge = badge }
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
        BackgroundColor3 = Color3.fromRGB(8, 10, 16),
        BorderSizePixel = 0,
        Visible = false,
        ZIndex = 40,
        Parent = window,
    })
    Ui.corner(boot, 14)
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
    local bootBar, bootFill = Ui.bar(boot, 0, T.Blue, {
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
    local function setOpen(open)
        if open == isOpen then
            return
        end
        isOpen = open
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
        Anim.tween(dim, 0.3, { BackgroundTransparency = 0.45 })
        playBoot()
        if not current then
            openSection("Dashboard")
        end
        task.delay(0.05, paintNav) -- layout is ready one frame after the GUI is enabled
        table.clear(renderedVersion)
        fetch()

        openToken += 1
        local myToken = openToken
        task.spawn(function()
            while isOpen and myToken == openToken do
                task.wait(REFRESH_SECONDS)
                -- Walked away from the computer: close.
                local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                local near = false
                for _, screen in CollectionService:GetTagged(C.ComputerTag) do
                    if root and screen:IsA("BasePart") and (screen.Position - root.Position).Magnitude <= C.UseDistance + 8 then
                        near = true
                    end
                end
                if not near then
                    setOpen(false)
                    break
                end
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
    Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(rescale)

    -- Monitors in the world -----------------------------------------------------------------
    local function addMonitor(screen)
        if not screen:IsA("BasePart") or monitorGuis[screen] then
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
            BackgroundColor3 = Color3.fromRGB(12, 16, 24),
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
