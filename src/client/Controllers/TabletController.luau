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

local GuiService = game:GetService("GuiService")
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
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = device,
    })
    Ui.corner(screen, 16)
    -- bright shop look (Computer/ShopKit "Bright theme"): the tablet's screen is a shop window
    local Kit = Ui.Kit
    local B = Kit.Bright
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(B.Body, B.BodyDeep), Parent = screen })
    Kit.pattern(screen)

    -- Top bar: icon, title, building stage chip, close
    local topBar = Ui.new("Frame", {
        Name = "TopBar",
        Size = UDim2.new(1, 0, 0, 58),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = screen,
    })
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(240, 180, 44), Color3.fromRGB(216, 108, 16)), Parent = topBar })
    Ui.new("Frame", {
        Position = UDim2.new(0, 0, 1, -2),
        Size = UDim2.new(1, 0, 0, 4),
        BackgroundColor3 = B.Ink,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = topBar,
    })
    Kit.icon(topBar, "hammer", 52, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 10, 0.5, -2), Rotation = -18, ZIndex = 4 })
    Kit.title(topBar, K("tablet.title"), 22, {
        Position = UDim2.fromOffset(70, 5),
        Size = UDim2.new(0, 420, 0, 28),
        ZIndex = 4,
    })
    Ui.text(topBar, K("tablet.subtitle"), 13, {
        Position = UDim2.fromOffset(71, 33),
        Size = UDim2.new(1, -330, 0, 16),
        Font = Enum.Font.GothamBold,
        TextColor3 = B.Ink,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        ZIndex = 4,
    })
    local stageBadge = Kit.title(topBar, "", 15, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -70, 0.5, -1),
        Size = UDim2.fromOffset(0, 28),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = B.Purple,
        BackgroundTransparency = 0,
        ZIndex = 4,
    })
    Ui.corner(stageBadge, 8)
    Ui.padding(stageBadge, 0, 10)
    local closeButton = Kit.closeX(topBar, nil, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -10, 0.5, -1),
        Size = UDim2.fromOffset(44, 44),
        ZIndex = 5,
    })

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
        BackgroundColor3 = B.Purple,
        Font = Enum.Font.GothamBold,
        TextSize = 15,
        TextColor3 = Color3.new(1, 1, 1),
        Visible = false,
        ZIndex = 20,
        Parent = screen,
    })
    Ui.corner(toastLabel, 20)
    Ui.padding(toastLabel, 0, 20)
    local toastStroke = Ui.stroke(toastLabel, B.Ink, 2.5)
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
        toastLabel.BackgroundColor3 = if tone == "bad" then B.Red elseif tone == "good" then B.GreenDeep elseif tone == "warn" then B.Orange else B.Purple
        toastLabel.Visible = true
        task.delay(2.6, function()
            if toastId == myId then
                toastLabel.Visible = false
            end
        end)
    end

    -- where the tablet sits when open: the middle of the screen; on a short screen (a phone)
    -- the middle of what is under Roblox's top bar, so it never covers its buttons or ours
    local openPosition = UDim2.fromScale(0.5, 0.5)
    local function fitScale()
        local viewport = Workspace.CurrentCamera and Workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)
        local top = if viewport.Y < Kit.CompactHeight then GuiService:GetGuiInset().Y else 0
        local height = viewport.Y - top - (if top > 0 then 12 else 40)
        local scale = math.min((viewport.X - 40) / TABLET_SIZE.X, height / TABLET_SIZE.Y, 1.15)
        uiScale.Scale = math.max(scale, 0.4)
        openPosition = UDim2.new(0.5, 0, 0, math.floor(top + (viewport.Y - top) / 2))
        if isOpen then
            device.Position = openPosition
        end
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
        Anim.tween(device, 0.42, { Position = openPosition, Rotation = 0 }, Enum.EasingStyle.Back)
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
    UiBus.register("CloseTablet", close) -- the guide, once its Property step is done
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
