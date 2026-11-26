--!nonstrict
--[[
    Window - a full-screen menu window of its own (Upgrades, Cars, Tasks): dimmed background,
    title bar with an icon, a close X, Esc closes, scales to the screen. Only one window is
    open at a time; opening one closes the others and the office computer.

        local window = Window.new({ Name = "UpgradesMenu", Title = token, Subtitle = token,
            Icon = "\u{2B06}\u{FE0F}", Accent = Color3, Size = Vector2.new(1040, 720), OpenKey = "UpgradesOpen" })
        window.Content  -- Frame to build into
        window.open() / window.close() / window.toggle() / window.isOpen()
        window.toast(text, tone)
        window.Opened:Connect(fn)

    UiBus state <OpenKey> follows the window (the HUD lights its button with it).
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Anim = require(script.Parent:WaitForChild("Anim"))
local Sfx = require(script.Parent:WaitForChild("Sfx"))
local UiBus = require(script.Parent:WaitForChild("UiBus"))

local Window = {}

local windows = {} -- every window, to close the others

local TITLE_HEIGHT = 64

function Window.closeAll(except)
    for _, window in windows do
        if window ~= except and window.isOpen() then
            window.close()
        end
    end
end

function Window.new(options)
    local T = Ui.Theme
    local size = options.Size or Vector2.new(1040, 720)
    local accent = options.Accent or T.Accent
    local player = Players.LocalPlayer
    local self = {}
    local opened = Instance.new("BindableEvent")
    self.Opened = opened.Event

    local gui = Ui.new("ScreenGui", {
        Name = options.Name,
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 10,
        IgnoreGuiInset = true,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local dim = Ui.new("TextButton", {
        Name = "Dim",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 0.45,
        AutoButtonColor = false,
        Text = "",
        Parent = gui,
    })
    dim:SetAttribute("PressSound", "None")
    local frame = Ui.new("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(size.X, size.Y),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        Active = true, -- clicks inside the window must not reach the dim behind it (it closes)
        Parent = gui,
    })
    Ui.corner(frame, 20)
    Ui.stroke(frame, accent:Lerp(T.CardStroke, 0.55), 2)
    local scale = Ui.new("UIScale", { Parent = frame })

    local bar = Ui.new("Frame", {
        Name = "TitleBar",
        Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Parent = frame,
    })
    Ui.corner(bar, 20)
    Ui.new("Frame", { Position = UDim2.new(0, 0, 1, -20), Size = UDim2.new(1, 0, 0, 20), BackgroundColor3 = T.Surface, BorderSizePixel = 0, Parent = bar })
    Ui.new("Frame", { Position = UDim2.new(0, 0, 1, -1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = accent, BackgroundTransparency = 0.4, BorderSizePixel = 0, ZIndex = 2, Parent = bar })
    local chip = Ui.chip(bar, options.Icon or "", 42, accent:Lerp(T.Card, 0.7), {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 16, 0.5, 0),
        ZIndex = 2,
    })
    chip.Glyph.ZIndex = 2
    Ui.text(bar, options.Title or "", 22, {
        Position = UDim2.fromOffset(70, 10),
        Size = UDim2.new(1, -150, 0, 26),
        Font = Enum.Font.GothamBlack,
        TextWrapped = false,
        ZIndex = 2,
    })
    if options.Subtitle then
        Ui.text(bar, options.Subtitle, 12, {
            Position = UDim2.fromOffset(70, 37),
            Size = UDim2.new(1, -150, 0, 16),
            TextColor3 = T.SubText,
            TextWrapped = false,
            TextTruncate = Enum.TextTruncate.AtEnd,
            ZIndex = 2,
        })
    end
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
        Parent = bar,
    })
    Ui.corner(closeButton, 12)
    Ui.stroke(closeButton)
    closeButton.MouseEnter:Connect(function()
        Anim.tween(closeButton, 0.12, { BackgroundColor3 = T.Danger, TextColor3 = T.Text })
    end)
    closeButton.MouseLeave:Connect(function()
        Anim.tween(closeButton, 0.12, { BackgroundColor3 = T.Tile, TextColor3 = T.SubText })
    end)

    local content = Ui.new("Frame", {
        Name = "Content",
        Position = UDim2.fromOffset(0, TITLE_HEIGHT),
        Size = UDim2.new(1, 0, 1, -TITLE_HEIGHT),
        BackgroundTransparency = 1,
        ClipsDescendants = true,
        Parent = frame,
    })
    self.Content = content
    self.Gui = gui

    local toastLabel = Ui.new("TextLabel", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -18),
        Size = UDim2.fromOffset(0, 42),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.Tile,
        Font = Enum.Font.GothamBold,
        TextSize = 16,
        TextColor3 = T.Text,
        Visible = false,
        ZIndex = 20,
        Parent = frame,
    })
    Ui.corner(toastLabel, 21)
    Ui.padding(toastLabel, 0, 22)
    local toastStroke = Ui.stroke(toastLabel)
    local toastId = 0
    function self.toast(text, tone)
        local Locale = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Locale"))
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
        task.delay(2.6, function()
            if toastId == myId then
                toastLabel.Visible = false
            end
        end)
    end

    local isOpen = false
    local function rescale()
        local camera = Workspace.CurrentCamera
        if camera then
            local viewport = camera.ViewportSize
            scale.Scale = math.clamp(math.min((viewport.X - 40) / size.X, (viewport.Y - 40) / size.Y), 0.4, 1.2)
        end
    end

    function self.isOpen()
        return isOpen
    end
    function self.open()
        if isOpen then
            return
        end
        Window.closeAll(self)
        UiBus.call("CloseComputer")
        isOpen = true
        rescale()
        gui.Enabled = true
        Sfx.play("Swipe")
        local target = scale.Scale
        scale.Scale = target * 0.93
        Anim.tween(scale, 0.3, { Scale = target }, Enum.EasingStyle.Back)
        if options.OpenKey then
            UiBus.set(options.OpenKey, true)
        end
        opened:Fire()
    end
    function self.close()
        if not isOpen then
            return
        end
        isOpen = false
        gui.Enabled = false
        Sfx.play("Swipe")
        if options.OpenKey then
            UiBus.set(options.OpenKey, false)
        end
    end
    function self.toggle()
        if isOpen then
            self.close()
        else
            self.open()
        end
    end

    closeButton.Activated:Connect(self.close)
    dim.Activated:Connect(self.close)
    UserInputService.InputBegan:Connect(function(input)
        if isOpen and input.KeyCode == Enum.KeyCode.Escape then
            self.close()
        end
    end)
    UiBus.observe("ComputerOpen", function(value)
        if value == true then
            self.close()
        end
    end)
    UiBus.observe("TabletOpen", function(value)
        if value == true then
            self.close()
        end
    end)
    Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(rescale)
    if Workspace.CurrentCamera then
        Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
            if isOpen then
                rescale()
            end
        end)
    end

    -- squish + click on every button (like the computer)
    local function hook(object)
        if object:IsA("GuiButton") then
            task.defer(function()
                local sound = object:GetAttribute("PressSound")
                Anim.press(object, if sound == "None" then false else sound or "Click")
            end)
        end
    end
    for _, object in frame:GetDescendants() do
        hook(object)
    end
    frame.DescendantAdded:Connect(hook)

    table.insert(windows, self)
    return self
end

return Window
