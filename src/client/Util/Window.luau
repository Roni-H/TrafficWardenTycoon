--!nonstrict
--[[
    Window - a full-screen menu window of its own (Upgrades, Cars, Tasks): dimmed background,
    title bar with an icon, a close X, Esc closes, scales to the screen. Only one window is
    open at a time; opening one closes the others and the office computer.

        local window = Window.new({ Name = "UpgradesMenu", Title = token, Subtitle = token,
            Icon = "\u{2B06}\u{FE0F}", Accent = Color3, Art = "arrow" (Kit.icon id, optional), Header = Color3 (optional), Size = Vector2.new(1040, 720), OpenKey = "UpgradesOpen" })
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
local MIN_SCALE = 0.92 -- see rescale()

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
        -- the dim reaches every edge, under a phone's notch too (the window is centred)
        ScreenInsets = Enum.ScreenInsets.None,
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
    local Kit = Ui.Kit
    local B = Kit.Bright
    local WHITE = Color3.new(1, 1, 1)
    local frame = Ui.new("Frame", {
        Name = "Window",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(size.X, size.Y),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        Active = true, -- clicks inside the window must not reach the dim behind it (it closes)
        Parent = gui,
    })
    Ui.corner(frame, 22)
    -- options.Dark: a tool window whose content is built for the dark theme (admin codes)
    Ui.new("UIGradient", { Name = "Body", Rotation = 90, Color = if options.Dark then ColorSequence.new(T.Surface, T.Background) else ColorSequence.new(B.Body, B.BodyDeep), Parent = frame })
    Kit.ink(frame, 4)
    local scale = Ui.new("UIScale", { Parent = frame })
    if not options.Dark then
        Kit.pattern(frame)
    end

    -- bright header: lighter top, the window's colour, a dark line under it
    local head = Kit.vivid(options.Header or accent)
    local headTop, headBottom = head:Lerp(WHITE, 0.16), head:Lerp(Color3.new(0, 0, 0), 0.14)
    local bar = Ui.new("Frame", {
        Name = "TitleBar",
        Size = UDim2.new(1, 0, 0, TITLE_HEIGHT),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        Parent = frame,
    })
    Ui.corner(bar, 22)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(headTop, headBottom), Parent = bar })
    Ui.new("Frame", { Position = UDim2.new(0, 0, 1, -22), Size = UDim2.new(1, 0, 0, 22), BackgroundColor3 = headBottom:Lerp(headTop, 0.3), BorderSizePixel = 0, Parent = bar })
    local shine = Ui.new("Frame", { Position = UDim2.fromOffset(16, 6), Size = UDim2.new(1, -32, 0, 5), BackgroundColor3 = WHITE, BackgroundTransparency = 0.55, BorderSizePixel = 0, ZIndex = 2, Parent = bar })
    Ui.corner(shine, 3)
    Ui.new("Frame", { Name = "Line", Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = B.Ink, BorderSizePixel = 0, ZIndex = 3, Parent = bar })
    -- oversized tilted icon breaking out of the top-left corner
    local chip = Ui.new("Frame", {
        Name = "Chip",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromOffset(40, 28),
        Size = UDim2.fromOffset(86, 86),
        BackgroundTransparency = 1,
        Rotation = -10,
        ZIndex = 6,
        Parent = frame,
    })
    local art = options.Art and Kit.icon(chip, options.Art, 86, { Size = UDim2.fromScale(1, 1), ZIndex = 6 })
    if not art then
        Ui.text(chip, options.Icon or "", 60, { Name = "Glyph", Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 6 })
    end
    Kit.title(bar, options.Title or "", 30, {
        Name = "Title",
        Position = UDim2.fromOffset(92, if options.Subtitle then 5 else 14),
        Size = UDim2.new(1, -160, 0, 34),
        ZIndex = 4,
    })
    if options.Subtitle then
        Ui.fit(Ui.text(bar, options.Subtitle, 14, {
            Name = "Subtitle",
            Position = UDim2.fromOffset(94, 39),
            Size = UDim2.new(1, -164, 0, 18),
            Font = Enum.Font.GothamBold,
            TextColor3 = B.Ink,
            TextWrapped = false,
            ZIndex = 4,
        }))
    end
    local closeButton = Kit.closeX(bar, nil, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -12, 0.5, -1),
        ZIndex = 5,
    })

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
        Size = UDim2.fromOffset(0, 46),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = WHITE,
        Font = Enum.Font.FredokaOne,
        TextSize = 18,
        TextColor3 = WHITE,
        Visible = false,
        ZIndex = 20,
        Parent = frame,
    })
    Ui.corner(toastLabel, 14)
    Ui.padding(toastLabel, 0, 22)
    Kit.textInk(toastLabel, 2)
    local toastEdge = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 44, 1, 0), Position = UDim2.fromOffset(-22, 0), ZIndex = 20, Parent = toastLabel })
    Ui.corner(toastEdge, 14)
    Kit.ink(toastEdge, 3)
    local toastId = 0
    function self.toast(text, tone)
        local Locale = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Locale"))
        text = Locale.resolve(text)
        if text == "" then
            return
        end
        toastId += 1
        local myId = toastId
        toastLabel.Text = text
        toastLabel.BackgroundColor3 = if tone == "bad" then B.Red elseif tone == "good" then B.Green elseif tone == "warn" then B.Orange else B.Purple
        toastLabel.Visible = true
        Anim.pop(toastLabel)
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
            -- Never shrink below MIN_SCALE (a 48 px button stays a 44 px touch target and 14 px
            -- text stays readable): on a phone the window gets narrower and shorter instead and
            -- its content scrolls. Sections lay out with scale widths, so they follow.
            local margin = if viewport.Y < 500 then 20 else 40
            local fit = math.min((viewport.X - margin) / size.X, (viewport.Y - margin) / size.Y)
            local value = math.clamp(fit, MIN_SCALE, 1.2)
            scale.Scale = value
            Ui.Kit.textScale(frame, value, 14) -- Ui.fit text follows the window's scale (not below 14 px)
            frame.Size = UDim2.fromOffset(
                math.min(size.X, math.floor((viewport.X - margin) / value)),
                math.min(size.Y, math.floor((viewport.Y - margin) / value))
            )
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
        scale.Scale = target * 0.82
        Anim.tween(scale, 0.32, { Scale = target }, Enum.EasingStyle.Back)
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
