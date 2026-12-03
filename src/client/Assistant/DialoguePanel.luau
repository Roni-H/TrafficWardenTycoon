--!nonstrict
--[[
    DialoguePanel - Sergeant Max's speech panel (AssistantController): his portrait popping
    out of the panel's corner, a name plate, the line typed out letter by letter with soft
    blips, and a Next button. Tap / click the panel, Enter (or Space / A in a scene) to go
    on: the first press finishes the typing, the next one moves to the next line.

    Two modes:
      Scene   the camera is on Max (welcome): letterbox bars, a big panel, a Skip button.
              play() yields until the last line is closed (or Skip).
      Radio   while the player plays: a smaller panel, no bars, and every line moves on by
              itself after a reading pause (a thin bar shows the time left). It waits while
              `Blocked()` is true (a window is open) and hides meanwhile.

        local panel = DialoguePanel.new(portraitModel, portraitHead)
        local result = panel:play(lines, { Mode = "Scene", OnLine = fn(index, line) })
            -- lines: { { Text = token, ... }, ... } -> "done" | "skipped" | "replaced"
        panel:stop()  -- ends whatever is playing ("replaced")

    Texts are Locale tokens with RichText (<b>). Everything sits in one ScreenGui with the
    attribute AboveIntro, so the intro (which hides every other ScreenGui) lets it show.
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token
local T = Ui.Theme

local WIDTH, HEIGHT = 640, 138
-- phones (the compact HUD): the radio panel is narrower and smaller on screen, with the
-- text allowed bigger so it still reads at that size
local PHONE_WIDTH = 540
local PHONE_HEIGHT_FOR = 780 -- the screen height the radio panel is sized for on phones
local PHONE_TEXT = 23
local PORTRAIT = 118
local TEXT_LEFT = PORTRAIT + 30
local CHARS_PER_SECOND = 48
local BLIP_EVERY = 3 -- graphemes between two typing blips
local BAR = 0.1 -- letterbox bar height (share of the screen)

local DialoguePanel = {}
DialoguePanel.__index = DialoguePanel

local function graphemes(text)
    local count = 0
    for _ in utf8.graphemes(text) do
        count += 1
    end
    return count
end

function DialoguePanel.new(portraitModel, portraitHead)
    local self = setmetatable({}, DialoguePanel)
    local player = Players.LocalPlayer
    local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
    self.Touch = touch

    local gui = Ui.new("ScreenGui", {
        Name = "Assistant",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        -- the letterbox bars go edge to edge, under a phone's notch too (the panel is centred)
        ScreenInsets = Enum.ScreenInsets.None,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 210,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    gui:SetAttribute("AboveIntro", true)
    self.Gui = gui

    -- letterbox bars (scene only)
    local function bar(top)
        return Ui.new("Frame", {
            AnchorPoint = Vector2.new(0, if top then 1 else 0),
            Position = UDim2.fromScale(0, if top then 0 else 1),
            Size = UDim2.fromScale(1, BAR),
            BackgroundColor3 = Color3.new(0, 0, 0),
            BorderSizePixel = 0,
            ZIndex = 1,
            Parent = gui,
        })
    end
    self.BarTop, self.BarBottom = bar(true), bar(false)

    -- the panel itself: a big button, so a tap anywhere on it moves on
    local holder = Ui.new("Frame", {
        Name = "Holder",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -24),
        Size = UDim2.fromOffset(WIDTH, HEIGHT),
        BackgroundTransparency = 1,
        Parent = gui,
    })
    self.Holder = holder
    self.Scale = Ui.new("UIScale", { Parent = holder })
    local panel = Ui.new("TextButton", {
        Name = "Panel",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = T.Card,
        BackgroundTransparency = 0.03,
        AutoButtonColor = false,
        Text = "",
        ZIndex = 2,
        Parent = holder,
    })
    Ui.corner(panel, 20)
    local panelStroke = Ui.stroke(panel, T.Accent, 2)
    panelStroke.Transparency = 0.25
    Ui.sheen(panel, 0.18)
    self.Panel = panel

    -- portrait: pops out of the top-left corner
    local frame = Ui.new("Frame", {
        Name = "Portrait",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 14, 1, -12),
        Size = UDim2.fromOffset(PORTRAIT, PORTRAIT + 14),
        BackgroundColor3 = Color3.new(1, 1, 1),
        ZIndex = 4,
        Parent = holder,
    })
    Ui.corner(frame, 18)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 214, 92), Color3.fromRGB(232, 132, 20)), Parent = frame })
    local frameStroke = Ui.stroke(frame, Color3.new(1, 1, 1), 3)
    frameStroke.Transparency = 0.05
    self.PortraitFrame = frame
    self.PortraitScale = Ui.new("UIScale", { Parent = frame })
    -- light rays behind the head
    Ui.new("ImageLabel", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.42),
        Size = UDim2.fromScale(1.3, 1.3),
        BackgroundTransparency = 1,
        Image = "rbxasset://textures/particles/sparkles_main.dds",
        ImageColor3 = Color3.fromRGB(255, 246, 210),
        ImageTransparency = 0.55,
        ZIndex = 5,
        Parent = frame,
    })
    local viewport = Ui.new("ViewportFrame", {
        Size = UDim2.fromScale(1, 1),
        BackgroundTransparency = 1,
        Ambient = Color3.fromRGB(190, 190, 200),
        LightColor = Color3.fromRGB(255, 246, 228),
        LightDirection = Vector3.new(-0.4, -0.6, -1),
        ZIndex = 6,
        Parent = frame,
    })
    Ui.corner(viewport, 18)
    local portraitCamera = Instance.new("Camera")
    portraitCamera.FieldOfView = 30
    portraitCamera.Parent = viewport
    viewport.CurrentCamera = portraitCamera
    if portraitModel then
        portraitModel.Parent = viewport
        local head = portraitHead.Position
        self.PortraitLook = head + Vector3.new(0, -0.35, 0)
        self.PortraitFrom = head + Vector3.new(-1.6, 0.25, -7.2)
        portraitCamera.CFrame = CFrame.lookAt(self.PortraitFrom, self.PortraitLook)
    end
    self.PortraitCamera = portraitCamera

    -- name plate: amber pill over the top edge
    local plate = Ui.new("Frame", {
        Name = "NamePlate",
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.fromOffset(TEXT_LEFT - 6, 0),
        Size = UDim2.fromOffset(0, 30),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = T.Accent,
        ZIndex = 5,
        Parent = holder,
    })
    Ui.corner(plate, 15)
    Ui.padding(plate, 0, 14)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 220, 110), T.AccentDeep), Parent = plate })
    local plateList = Ui.list(plate, 8, Enum.FillDirection.Horizontal)
    plateList.VerticalAlignment = Enum.VerticalAlignment.Center
    self.RadioIcon = Ui.text(plate, "\u{1F4FB}", 16, {
        Size = UDim2.fromOffset(20, 30),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        LayoutOrder = 1,
        ZIndex = 6,
        Visible = false,
    })
    Ui.text(plate, K("assistant.name"), 19, {
        Size = UDim2.fromOffset(0, 30),
        AutomaticSize = Enum.AutomaticSize.X,
        Font = Enum.Font.FredokaOne,
        TextColor3 = T.OnAccent,
        TextWrapped = false,
        LayoutOrder = 2,
        ZIndex = 6,
    })
    Ui.text(plate, K("assistant.role"), 12, {
        Size = UDim2.fromOffset(0, 30),
        AutomaticSize = Enum.AutomaticSize.X,
        Font = Enum.Font.GothamBlack,
        TextColor3 = Color3.fromRGB(92, 58, 6),
        TextWrapped = false,
        LayoutOrder = 3,
        ZIndex = 6,
    })

    -- the line
    local label = Ui.text(panel, "", 19, {
        Name = "Line",
        Position = UDim2.fromOffset(TEXT_LEFT, 24),
        Size = UDim2.new(1, -TEXT_LEFT - 20, 1, -70),
        Font = Enum.Font.GothamMedium,
        RichText = true,
        TextYAlignment = Enum.TextYAlignment.Top,
        LineHeight = 1.08,
        ZIndex = 3,
    })
    self.LineLimit = Ui.new("UITextSizeConstraint", { MaxTextSize = 19, MinTextSize = 11, Parent = label })
    label.TextScaled = true
    self.Label = label

    -- page counter + Next button, bottom right
    self.Counter = Ui.text(panel, "", 13, {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -154, 1, -16),
        Size = UDim2.fromOffset(60, 20),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Muted,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
        ZIndex = 3,
    })
    local nextButton = Ui.new("TextButton", {
        Name = "Next",
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -14, 1, -12),
        Size = UDim2.fromOffset(128, 38),
        BackgroundColor3 = T.Accent,
        AutoButtonColor = false,
        Font = Enum.Font.FredokaOne,
        Text = "",
        TextSize = 18,
        TextColor3 = T.OnAccent,
        ZIndex = 4,
        Parent = panel,
    })
    Ui.corner(nextButton, 19)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(255, 222, 120), T.AccentDeep), Parent = nextButton })
    self.NextButton = nextButton
    self.NextScale = Ui.new("UIScale", { Parent = nextButton })
    -- radio mode: the time left before the line moves on by itself
    local timer = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.new(0, 14, 1, -3),
        Size = UDim2.new(0, 0, 0, 3),
        BackgroundColor3 = T.Accent,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        ZIndex = 3,
        Parent = panel,
    })
    Ui.corner(timer, 2)
    self.Timer = timer

    -- scene only: skip it all
    local skip = Ui.new("TextButton", {
        Name = "Skip",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -18, BAR, 12),
        Size = UDim2.fromOffset(0, 34),
        AutomaticSize = Enum.AutomaticSize.X,
        BackgroundColor3 = Color3.fromRGB(20, 22, 30),
        BackgroundTransparency = 0.25,
        AutoButtonColor = false,
        Font = Enum.Font.GothamBold,
        Text = "",
        TextSize = 15,
        TextColor3 = Color3.new(1, 1, 1),
        ZIndex = 8,
        Parent = gui,
    })
    Locale.bind(skip, "Text", K("assistant.skip"))
    Ui.corner(skip, 17)
    Ui.padding(skip, 0, 16)
    Ui.stroke(skip, Color3.fromRGB(255, 255, 255), 1).Transparency = 0.7
    self.SkipButton = skip

    -- input ---------------------------------------------------------------------------
    local function advance()
        if self.Playing then
            self.AdvanceRequested = true
        end
    end
    panel.Activated:Connect(advance)
    nextButton.Activated:Connect(advance)
    Anim.press(nextButton, "Click")
    skip.Activated:Connect(function()
        if self.Playing and self.Mode == "Scene" then
            Sfx.play("Click")
            self.SkipRequested = true
        end
    end)
    UserInputService.InputBegan:Connect(function(input, processed)
        if not self.Playing or not gui.Enabled or self.Hidden then
            return
        end
        local key = input.KeyCode
        if key == Enum.KeyCode.Return or key == Enum.KeyCode.KeypadEnter then
            advance()
        elseif self.Mode == "Scene" and not processed and (key == Enum.KeyCode.Space or key == Enum.KeyCode.ButtonA) then
            advance()
        end
    end)

    -- size to the screen (phones get a smaller panel; the HUD sits left and right)
    local function fit()
        local camera = Workspace.CurrentCamera
        local size = camera and camera.ViewportSize or Vector2.new(1280, 720)
        local room = if self.Mode == "Scene" then size.X - 32 else size.X - 2 * 170
        local phoneRadio = self.Mode ~= "Scene" and UiBus.get("HudPhone") == true
        local width = if phoneRadio then PHONE_WIDTH else WIDTH
        holder.Size = UDim2.fromOffset(width, HEIGHT)
        self.LineLimit.MaxTextSize = if phoneRadio then PHONE_TEXT else 19
        -- the height matters most on phones in landscape (and the scene wants the picture)
        -- (the radio stays smaller: the pads and cars it talks about are on screen too)
        local forHeight = if self.Mode == "Scene" then 560 elseif phoneRadio then PHONE_HEIGHT_FOR else 680
        local scale = math.min(room / width, size.Y / forHeight, 1.1)
        self.Scale.Scale = math.clamp(scale, if phoneRadio then 0.45 else 0.5, 1.15)
        self:place()
    end
    self.fit = fit
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)
    UiBus.observe("HudPhone", function()
        fit()
    end)
    return self
end

-- Where the panel sits: scene = on the bottom bar, radio = above the notification bar
-- (NotificationController, 12..56 px from the bottom), or at the top
-- of the screen (Top = true) while a full window like the inspection is open.
function DialoguePanel:place()
    local scale = self.Scale.Scale
    if self.Mode == "Scene" then
        self.Holder.AnchorPoint = Vector2.new(0.5, 1)
        self.Holder.Position = UDim2.new(0.5, 0, 1, -math.floor(18 * scale))
    elseif self.Top then
        self.Holder.AnchorPoint = Vector2.new(0.5, 0)
        local inset = GuiService:GetGuiInset().Y
        self.Holder.Position = UDim2.new(0.5, 0, 0, inset + math.floor((PORTRAIT - HEIGHT + 24) * scale) + 8)
    else
        self.Holder.AnchorPoint = Vector2.new(0.5, 1)
        self.Holder.Position = UDim2.new(0.5, 0, 1, -math.max(math.floor(70 * scale), 62))
    end
end

function DialoguePanel:setMode(mode, top)
    self.Mode = mode
    self.Top = top == true
    local scene = mode == "Scene"
    self.SkipButton.Visible = scene
    self.RadioIcon.Visible = not scene
    self.Timer.Visible = not scene
    self.fit()
end

local function bars(self, show)
    local seconds = 0.45
    Anim.tween(self.BarTop, seconds, { Position = UDim2.fromScale(0, if show then BAR else 0) }, Enum.EasingStyle.Quint)
    Anim.tween(self.BarBottom, seconds, { Position = UDim2.fromScale(0, if show then 1 - BAR else 1) }, Enum.EasingStyle.Quint)
end

function DialoguePanel:show()
    self.Gui.Enabled = true
    self.Hidden = false
    self.Holder.Visible = true
    -- the last play's slide-out may still be moving the panel: stop it, start from the spot
    if self.AwayTween then
        self.AwayTween:Cancel()
        self.AwayTween = nil
    end
    self:place()
    local final = self.Holder.Position
    self.Holder.Position = final + UDim2.fromOffset(0, if self.Top then -30 else 40)
    Anim.tween(self.Holder, 0.4, { Position = final }, Enum.EasingStyle.Back)
    self.PortraitScale.Scale = 0.6
    Anim.tween(self.PortraitScale, 0.45, { Scale = 1 }, Enum.EasingStyle.Back)
end

function DialoguePanel:hide()
    self.Hidden = true
    self.Holder.Visible = false
end

-- Puts a line on screen, empty, ready to type.
function DialoguePanel:setLine(token, index, count, last)
    Locale.bind(self.Label, "Text", token)
    self.Label.MaxVisibleGraphemes = 0
    self.Timer.Size = UDim2.new(0, 0, 0, 3)
    self.Counter.Text = if count > 1 then string.format("%d/%d", index, count) else ""
    Locale.bind(self.NextButton, "Text", K(if last then "assistant.done" else "assistant.next"))
end

-- Plays lines; yields. Only one play at a time: a new play replaces the old one.
function DialoguePanel:play(lines, options)
    options = options or {}
    self:stop()
    while self.Playing do
        task.wait()
    end
    local serial = (self.Serial or 0) + 1
    self.Serial = serial
    self.Playing = true
    self.AdvanceRequested, self.SkipRequested, self.StopRequested = false, false, false
    local mode = options.Mode or "Radio"
    self:setMode(mode, options.Top)
    local blocked = options.Blocked or function()
        return false
    end
    local function cancelled()
        return self.Serial ~= serial or self.StopRequested or self.SkipRequested
    end

    if mode == "Scene" then
        self.BarTop.Visible, self.BarBottom.Visible = true, true
        self.BarTop.Position, self.BarBottom.Position = UDim2.fromScale(0, 0), UDim2.fromScale(0, 1)
        bars(self, true)
    else
        self.BarTop.Visible, self.BarBottom.Visible = false, false
    end
    -- wait for a free screen before the radio even appears
    while blocked() and not cancelled() do
        task.wait(0.25)
    end
    if not cancelled() then
        self:setLine(lines[1].Text, 1, #lines, #lines == 1)
        self:show()
        Sfx.play(if mode == "Scene" then "Select" else "Notify")
    end

    local result = "done"
    for index, line in lines do
        if cancelled() then
            break
        end
        self:setLine(line.Text, index, #lines, index == #lines)
        if options.OnLine then
            task.spawn(options.OnLine, index, line)
        end
        -- type it out
        self.AdvanceRequested = false
        if options.OnTalking then
            options.OnTalking(true)
        end
        local total = graphemes(self.Label.ContentText)
        local shown, clock = 0, 0
        local talkBob = 0
        while shown < total and not cancelled() do
            local dt = RunService.Heartbeat:Wait()
            if self.Hidden or blocked() then
                if not self.Hidden then
                    self:hide()
                end
                if not blocked() then
                    self:show()
                end
                continue
            end
            if self.AdvanceRequested then
                self.AdvanceRequested = false
                shown = total
            else
                clock += dt
                local wanted = math.floor(clock * CHARS_PER_SECOND)
                if wanted > shown then
                    if math.floor(wanted / BLIP_EVERY) > math.floor(shown / BLIP_EVERY) then
                        Sfx.playPitched("Click", 1.5 + math.random() * 0.3, 0.12)
                    end
                    shown = math.min(wanted, total)
                end
            end
            talkBob += dt
            if self.PortraitFrom then
                local bob = Vector3.new(0, math.sin(talkBob * 14) * 0.05, 0)
                self.PortraitCamera.CFrame = CFrame.lookAt(self.PortraitFrom + bob, self.PortraitLook + bob)
            end
            self.Label.MaxVisibleGraphemes = shown
        end
        self.Label.MaxVisibleGraphemes = -1
        if options.OnTalking then
            options.OnTalking(false)
        end
        if self.PortraitFrom then
            self.PortraitCamera.CFrame = CFrame.lookAt(self.PortraitFrom, self.PortraitLook)
        end
        -- wait for the player (scene) or a reading pause (radio)
        local reading = if mode == "Scene" then math.huge else (line.Hold or math.clamp(total / 16, 3.5, 9))
        local waited = 0
        local pulse = 0
        self.Timer.Size = UDim2.new(0, 0, 0, 3)
        while not cancelled() and not self.AdvanceRequested and waited < reading do
            local dt = RunService.Heartbeat:Wait()
            if blocked() then
                if not self.Hidden then
                    self:hide()
                end
                continue
            elseif self.Hidden then
                self:show()
            end
            waited += dt
            pulse += dt
            self.NextScale.Scale = 1 + math.max(math.sin(pulse * 5), 0) * 0.06
            if reading < math.huge then
                local panelWidth = self.Panel.AbsoluteSize.X / math.max(self.Scale.Scale, 0.01)
                self.Timer.Size = UDim2.new(0, math.floor((panelWidth - 28) * (1 - waited / reading)), 0, 3)
            end
        end
        self.NextScale.Scale = 1
        if self.AdvanceRequested and not cancelled() then
            Sfx.play("Click")
        end
        self.AdvanceRequested = false
    end
    if self.SkipRequested then
        result = "skipped"
    elseif self.Serial ~= serial or self.StopRequested then
        result = "replaced"
    end

    -- away
    if self.Serial == serial then
        if mode == "Scene" then
            bars(self, false)
        end
        local holder = self.Holder
        local from = holder.Position
        self.AwayTween = Anim.tween(holder, 0.3, { Position = from + UDim2.fromOffset(0, if self.Top then -40 else 60) }, Enum.EasingStyle.Quad)
        task.delay(0.32, function()
            if self.Serial == serial and not self.Playing then
                holder.Visible = false
                self.Gui.Enabled = false
                holder.Position = from
            end
        end)
    end
    self.Playing = false
    return result
end

function DialoguePanel:stop()
    if self.Playing then
        self.StopRequested = true
    end
end

function DialoguePanel:isPlaying()
    return self.Playing == true
end

return DialoguePanel
