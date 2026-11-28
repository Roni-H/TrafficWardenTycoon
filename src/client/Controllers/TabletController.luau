--!nonstrict
--[[
    TabletController - the property tablet.

    The office building (size, floor plan, style and the way into build mode) is managed
    from a tablet instead of the office computer. The tablet only works on the property:
    its button appears when the player is within Config.HQ.ActionRange of the lot (the
    same range the server checks for building actions) and it closes when they walk away.

    Open/close: the tablet button on the right edge or the T key.
    The content is the Computer/Sections/Office module, drawn with the computer's Ui.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))

local Client = script.Parent.Parent
local ComputerFolder = Client:WaitForChild("Computer")
local Ui = require(ComputerFolder:WaitForChild("ComputerUi"))
local OfficeSection = require(ComputerFolder:WaitForChild("Sections"):WaitForChild("Office"))
local Util = Client:WaitForChild("Util")
local UiBus = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("UiBus"))
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))

local L, K = Locale.get, Locale.token

local TOGGLE_KEY = Enum.KeyCode.T
local TABLET_SIZE = Vector2.new(900, 600)
local BEZEL = 22
local CHECK_SECONDS = 0.25

local TabletController = {}

local isOpen = false
local inRange = false

-- Centre of the lot, the same point HQService measures from.
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local function lotCentre()
    local stages = HQCatalog.Stages
    return PlotLayout.myPoint(Vector3.new(0, 0, -stages[#stages].Depth / 2))
end

local function playerInRange(player)
    local character = player.Character
    local root = character and character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    -- Small margin inside the server range so actions never fail at the edge.
    return (root.Position - lotCentre()).Magnitude <= Config.HQ.ActionRange - 4
end

function TabletController.isOpen()
    return isOpen
end

function TabletController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme

    local gui = Ui.new("ScreenGui", {
        Name = "PropertyTablet",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 9,
        IgnoreGuiInset = true,
        Parent = player:WaitForChild("PlayerGui"),
    })

    -- Launcher on the right edge, above the phone button --------------------------------
    local launcher = Ui.new("TextButton", {
        Name = "TabletButton",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, 80, 0.5, -74),
        Size = UDim2.fromOffset(56, 56),
        BackgroundColor3 = T.Surface,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        Parent = gui,
    })
    Ui.corner(launcher, 16)
    local launcherStroke = Ui.stroke(launcher, T.Accent, 2)
    Ui.text(launcher, "\u{1F3E2}", 24, {
        Size = UDim2.new(1, 0, 1, -14),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(Ui.text(launcher, K("tablet.button"), 10, {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 2, 1, -5),
        Size = UDim2.new(1, -4, 0, 12),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    }))
    local keyCap = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(2, 2),
        Size = UDim2.fromOffset(18, 18),
        BackgroundColor3 = T.Accent,
        Font = Enum.Font.GothamBlack,
        Text = "T",
        TextSize = 11,
        TextColor3 = T.OnAccent,
        Parent = launcher,
    })
    Ui.corner(keyCap, 9)
    -- key hints only make sense with a keyboard
    keyCap.Visible = UserInputService.KeyboardEnabled
    launcher.MouseEnter:Connect(function()
        Anim.tween(launcher, 0.12, { BackgroundColor3 = T.Tile })
    end)
    launcher.MouseLeave:Connect(function()
        Anim.tween(launcher, 0.12, { BackgroundColor3 = T.Surface })
    end)

    -- The tablet ------------------------------------------------------------------------
    local dim = Ui.new("TextButton", {
        Name = "Dim",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        Visible = false,
        Parent = gui,
    })

    local device = Ui.new("Frame", {
        Name = "Tablet",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 1.6),
        Size = UDim2.fromOffset(TABLET_SIZE.X, TABLET_SIZE.Y),
        BackgroundColor3 = Color3.fromRGB(24, 26, 31),
        BorderSizePixel = 0,
        Visible = false,
        Parent = gui,
    })
    Ui.corner(device, 34)
    Ui.stroke(device, Color3.fromRGB(70, 74, 84), 2)
    Ui.new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 204, 212)),
        Parent = device,
    })
    local uiScale = Ui.new("UIScale", { Parent = device })
    -- camera dot on the bezel
    local camera = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, BEZEL / 2),
        Size = UDim2.fromOffset(7, 7),
        BackgroundColor3 = Color3.fromRGB(8, 9, 12),
        BorderSizePixel = 0,
        Parent = device,
    })
    Ui.corner(camera, 4)

    local screen = Ui.new("Frame", {
        Name = "Screen",
        Position = UDim2.fromOffset(BEZEL, BEZEL),
        Size = UDim2.new(1, -BEZEL * 2, 1, -BEZEL * 2),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = device,
    })
    Ui.corner(screen, 16)

    -- Top bar: icon, title, building stage chip, close
    local topBar = Ui.new("Frame", {
        Name = "TopBar",
        Size = UDim2.new(1, 0, 0, 58),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Parent = screen,
    })
    Ui.new("Frame", {
        Position = UDim2.new(0, 0, 1, -1),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.CardStroke,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        Parent = topBar,
    })
    local badge = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 16, 0.5, 0),
        Size = UDim2.fromOffset(36, 36),
        BackgroundColor3 = T.Accent,
        BorderSizePixel = 0,
        Parent = topBar,
    })
    Ui.corner(badge, 10)
    Ui.text(badge, "\u{1F3E2}", 19, {
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.text(topBar, K("tablet.title"), 16, {
        Position = UDim2.fromOffset(64, 10),
        Size = UDim2.new(0, 420, 0, 20),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    })
    Ui.text(topBar, K("tablet.subtitle"), 11, {
        Position = UDim2.fromOffset(64, 31),
        Size = UDim2.new(0, 420, 0, 14),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Muted,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local stageBadge = Ui.badge(topBar, "", "warn", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -62, 0.5, 0),
    })
    local closeButton = Ui.new("TextButton", {
        Name = "Close",
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(34, 34),
        BackgroundColor3 = T.Tile,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        Text = "\u{D7}",
        TextSize = 21,
        TextColor3 = T.SubText,
        Parent = topBar,
    })
    Ui.corner(closeButton, 10)
    Ui.stroke(closeButton)
    closeButton.MouseEnter:Connect(function()
        Anim.tween(closeButton, 0.12, { BackgroundColor3 = T.Danger, TextColor3 = T.Text })
    end)
    closeButton.MouseLeave:Connect(function()
        Anim.tween(closeButton, 0.12, { BackgroundColor3 = T.Tile, TextColor3 = T.SubText })
    end)

    local content = Ui.new("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(0, 58),
        Size = UDim2.new(1, 0, 1, -58),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = screen,
    })

    -- Toast at the bottom of the screen
    local toastLabel = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -16),
        Size = UDim2.fromOffset(0, 40),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.Tile,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = T.Text,
        Visible = false,
        ZIndex = 20,
        Parent = screen,
    })
    Ui.corner(toastLabel, 20)
    Ui.padding(toastLabel, 0, 20)
    local toastStroke = Ui.stroke(toastLabel)
    local toastId = 0
    local function toast(text, tone)
        local fg, bg = Ui.tone(tone)
        toastId += 1
        local myId = toastId
        if type(text) == "table" then
            Locale.bind(toastLabel, "Text", text)
        else
            toastLabel.Text = text
        end
        toastLabel.TextColor3 = if tone then fg else T.Text
        toastLabel.BackgroundColor3 = if tone then bg else T.Tile
        toastStroke.Color = if tone then fg:Lerp(bg, 0.45) else T.CardStroke
        toastLabel.Visible = true
        task.delay(2.6, function()
            if toastId == myId then
                toastLabel.Visible = false
            end
        end)
    end

    local function fitScale()
        local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        local scale = math.min((viewport.X - 40) / TABLET_SIZE.X, (viewport.Y - 40) / TABLET_SIZE.Y, 1.15)
        uiScale.Scale = math.max(scale, 0.4)
    end

    local close
    local ctx = {
        Ui = Ui,
        Config = Config,
        Player = player,
        toast = toast,
        close = function()
            close()
        end,
    }
    local page = Ui.new("Frame", {
        Name = "Office",
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Parent = content,
    })
    local ok, handle = pcall(OfficeSection.build, page, ctx)
    if not ok then
        warn("[Tablet] office failed to build: " .. tostring(handle))
        handle = nil
    end

    local function refreshStage()
        local view = ClientState.get("HQView")
        local level = (view and view.Level) or ClientState.get("Level")
        if not level then
            return
        end
        local stage = HQLayout.stageFor(level)
        stageBadge.Text = L("tablet.stage", { stage = stage, max = #HQCatalog.Stages })
    end
    ClientState.observe("Level", refreshStage)
    refreshStage()

    local function open()
        if isOpen or not inRange then
            return
        end
        isOpen = true
        fitScale()
        if handle and handle.render then
            pcall(handle.render)
        end
        dim.Visible = true
        dim.BackgroundTransparency = 1
        Anim.tween(dim, 0.25, { BackgroundTransparency = 0.45 })
        device.Visible = true
        device.Position = UDim2.fromScale(0.5, 1.6)
        device.Rotation = 4
        Anim.tween(device, 0.42, { Position = UDim2.fromScale(0.5, 0.5), Rotation = 0 }, Enum.EasingStyle.Back)
        UiBus.set("TabletOpen", true)
    end

    close = function()
        if not isOpen then
            return
        end
        isOpen = false
        UiBus.set("TabletOpen", false)
        Anim.tween(dim, 0.2, { BackgroundTransparency = 1 })
        Anim.tween(device, 0.28, { Position = UDim2.fromScale(0.5, 1.6), Rotation = -3 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        task.delay(0.3, function()
            if not isOpen then
                device.Visible = false
                dim.Visible = false
            end
        end)
    end
    TabletController.open = open
    TabletController.close = close

    local function toggle()
        if isOpen then
            close()
        else
            open()
        end
    end

    launcher.Activated:Connect(toggle)
    UiBus.register("ToggleTablet", toggle) -- the HUD's Property button
    closeButton.Activated:Connect(close)
    dim.Activated:Connect(close)
    UserInputService.InputBegan:Connect(function(input, processed)
        if processed or UserInputService:GetFocusedTextBox() then
            return
        end
        if input.KeyCode == TOGGLE_KEY then
            if inRange then
                toggle()
            end
        elseif input.KeyCode == Enum.KeyCode.Escape and isOpen then
            close()
        end
    end)

    -- Show the launcher only on the property.
    local function setRange(value)
        if value == inRange then
            return
        end
        inRange = value
        UiBus.set("PropertyInRange", value)
        if value then
            launcher.Visible = false -- the HUD's Property button replaces the old launcher
            launcher.Position = UDim2.new(1, 80, 0.5, -74)
            Anim.tween(launcher, 0.35, { Position = UDim2.new(1, -14, 0.5, -74) }, Enum.EasingStyle.Back)
            launcherStroke.Transparency = 0
        else
            Anim.tween(launcher, 0.25, { Position = UDim2.new(1, 80, 0.5, -74) })
            task.delay(0.26, function()
                if not inRange then
                    launcher.Visible = false
                end
            end)
            if isOpen then
                close()
            end
        end
    end

    local elapsed = 0
    RunService.Heartbeat:Connect(FrameBudget.wrap("Tablet", function(dt)
        elapsed += dt
        if elapsed < CHECK_SECONDS then
            return
        end
        elapsed = 0
        setRange(playerInRange(player))
    end))

    -- Gentle pulse on the launcher so it is noticed the first times.
    task.spawn(function()
        while true do
            task.wait(1.2)
            if inRange and not isOpen then
                Anim.tween(launcherStroke, 0.6, { Transparency = 0.7 })
                task.wait(0.6)
                Anim.tween(launcherStroke, 0.6, { Transparency = 0 })
            end
        end
    end)

    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
        if isOpen then
            fitScale()
        end
    end)
end

return TabletController
