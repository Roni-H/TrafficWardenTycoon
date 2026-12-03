--!nonstrict
--[[
    SettingsController - the Settings window (the HUD's gear, P on a keyboard). Four tabs:

      General    language (every language in its own name; a change is confirmed and rate
                 limited like SettingsService does), reset to defaults, keyboard shortcuts
      Graphics   quality Auto / Performance / Quality (Util/Graphics: shadows, glow and the
                 number of traffic cars follow it) and an FPS counter
      Sound      sounds on / off, music, effects and city volume
      Interface  animations; the minimap and its zoom (not on phones: they have no minimap)

    Every value is a Config.PlayerSettings key: it applies at once and is saved on the
    server (Util/Settings -> SettingsService). UiBus "ToggleSettings", state "SettingsOpen".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Graphics = require(Util:WaitForChild("Graphics"))
local Settings = require(Util:WaitForChild("Settings"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))
local Window = require(Util:WaitForChild("Window"))

local K = Locale.token

local B = Kit.Bright
local WHITE = Color3.new(1, 1, 1)
local TABS = { "General", "Graphics", "Sound", "Interface" }
local ROW_GAP = 14
-- what "reset to defaults" puts back (not the language: that is a choice, not a setting)
local RESET_KEYS = { "Graphics", "ShowFps", "Sounds", "MusicVolume", "EffectsVolume", "AmbienceVolume", "Animations", "Minimap", "MinimapZoom" }

local SettingsController = {}

function SettingsController.start()
    local player = Players.LocalPlayer

    local window = Window.new({
        Name = "SettingsMenu",
        Title = K("settings.window_title"),
        Subtitle = K("settings.window_subtitle"),
        Icon = "\u{2699}\u{FE0F}",
        Accent = Color3.fromRGB(150, 170, 210),
        Header = Color3.fromRGB(96, 112, 150),
        Size = Vector2.new(820, 600),
        OpenKey = "SettingsOpen",
    })
    local scroll = Ui.scroll(window.Content)
    Ui.padding(scroll, 16, 22)

    local refreshers = {} -- [setting key] = { render(animate) }
    local function onChange(key, render)
        refreshers[key] = refreshers[key] or {}
        table.insert(refreshers[key], render)
        render(false)
    end

    -- Pages ---------------------------------------------------------------------------
    local pages = {}
    for index, id in TABS do
        local page = Ui.new("Frame", {
            Name = "Page_" .. id,
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 10 + index,
            Visible = index == 1,
            Parent = scroll,
        })
        Ui.list(page, ROW_GAP)
        pages[id] = page
    end
    local tabs = Kit.tabs(scroll, {
        Ids = TABS,
        Order = 1,
        Text = function(id)
            return K("settings.tab." .. id)
        end,
        OnSelect = function(id)
            for tabId, page in pages do
                page.Visible = tabId == id
            end
            Kit.slideIn(pages[id])
        end,
    })
    tabs.select(TABS[1], true)

    -- Building blocks -------------------------------------------------------------------
    -- a light panel with a title, rows go inside it
    local function section(page, title, order)
        local panel = Kit.panel(page, {
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = order,
        })
        Ui.padding(panel, 14, 18)
        Ui.list(panel, 12)
        Ui.text(panel, title, 20, {
            Name = "Title",
            Size = UDim2.new(1, 0, 0, 24),
            Font = Kit.Font.Display,
            TextColor3 = B.PanelInk,
            TextWrapped = false,
            LayoutOrder = 0,
        })
        return panel
    end

    -- the title (and a line under it) on the left of a row
    local function rowText(row, title, description, rightRoom)
        Ui.fit(Ui.text(row, title, 18, {
            Name = "Title",
            Size = UDim2.new(1, -rightRoom, 0, 22),
            Font = Enum.Font.GothamBold,
            TextColor3 = B.PanelInk,
            TextWrapped = false,
        }))
        if description then
            return Ui.text(row, description, 14, {
                Name = "Description",
                Position = UDim2.fromOffset(0, 24),
                Size = UDim2.new(1, -rightRoom, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                TextColor3 = B.PanelSub,
            })
        end
        return nil
    end

    local function row(panel, order, height)
        return Ui.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, height),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = order,
            Parent = panel,
        })
    end

    -- on / off switch
    local function switchRow(panel, order, title, description, key)
        local frame = row(panel, order, 48)
        rowText(frame, title, description, 90)
        local track = Ui.new("TextButton", {
            Name = "Switch",
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0, 24),
            Size = UDim2.fromOffset(72, 38),
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            Parent = frame,
        })
        Ui.corner(track, 19)
        Kit.ink(track, 2.5)
        local knob = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(30, 30),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            Parent = track,
        })
        Ui.corner(knob, 15)
        track.Activated:Connect(function()
            Sfx.play("Click")
            Settings.set(key, not Settings.get(key))
        end)
        onChange(key, function(animate)
            local on = Settings.get(key) == true
            local goal = { Position = if on then UDim2.new(1, -34, 0.5, 0) else UDim2.new(0, 4, 0.5, 0) }
            local color = if on then B.Green else B.Grey
            if animate then
                Anim.tween(knob, 0.22, goal, Enum.EasingStyle.Back)
                Anim.tween(track, 0.22, { BackgroundColor3 = color })
            else
                knob.Position = goal.Position
                track.BackgroundColor3 = color
            end
        end)
        return frame
    end

    -- one of a few choices (values 1..n)
    local function choiceRow(panel, order, title, description, key, options)
        local frame = row(panel, order, 0)
        Ui.list(frame, 8)
        local text = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 1, Parent = frame })
        rowText(text, title, description, 0)
        local grid = Ui.grid(frame, #options, 48, 8, { LayoutOrder = 2 })
        grid.Parent = frame
        local buttons = {}
        for index, option in options do
            buttons[index] = Kit.chunky(grid, option, B.Blue, function()
                Settings.set(key, index)
            end, { Name = "Option" .. index, TextSize = 17, LayoutOrder = index })
        end
        onChange(key, function()
            local value = Settings.get(key) or 1
            for index, button in buttons do
                Kit.chunkyColor(button, if index == value then B.Blue else B.Grey)
            end
        end)
        return frame
    end

    -- volume slider: values 1..11 = 0..100 %; drag or tap the bar, or - / +
    local function sliderRow(panel, order, title, key)
        local options = Config.PlayerSettings[key].Options
        local frame = row(panel, order, 74)
        rowText(frame, title, nil, 80)
        local valueLabel = Ui.text(frame, "", 18, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.fromOffset(80, 22),
            Font = Kit.Font.Display,
            TextColor3 = B.PanelInk,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextWrapped = false,
        })
        local function step(delta)
            Settings.set(key, math.clamp((Settings.get(key) or 1) + delta, 1, options))
        end
        Kit.chunky(frame, "\u{2212}", B.Blue, function()
            step(-1)
        end, { Position = UDim2.fromOffset(0, 30), Size = UDim2.fromOffset(44, 44), TextSize = 24 })
        Kit.chunky(frame, "+", B.Blue, function()
            step(1)
        end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 30), Size = UDim2.fromOffset(44, 44), TextSize = 24 })
        local track = Ui.new("TextButton", {
            Name = "Track",
            Position = UDim2.new(0, 58, 0, 45),
            Size = UDim2.new(1, -116, 0, 14),
            BackgroundColor3 = B.PanelSoft:Lerp(B.Ink, 0.25),
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            Parent = frame,
        })
        Ui.corner(track, 7)
        Kit.ink(track, 2)
        local fill = Ui.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = B.Blue, BorderSizePixel = 0, Parent = track })
        Ui.corner(fill, 7)
        local knob = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(28, 28),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = track,
        })
        Ui.corner(knob, 14)
        Kit.ink(knob, 2.5)
        local function setFromX(x)
            local fraction = math.clamp((x - track.AbsolutePosition.X) / math.max(track.AbsoluteSize.X, 1), 0, 1)
            local value = 1 + math.round(fraction * (options - 1))
            if value ~= Settings.get(key) then
                Settings.set(key, value)
            end
        end
        local dragging = false
        track.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                setFromX(input.Position.X)
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                setFromX(input.Position.X)
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        onChange(key, function(animate)
            local fraction = ((Settings.get(key) or 1) - 1) / (options - 1)
            valueLabel.Text = math.round(fraction * 100) .. " %"
            if animate then
                Anim.tween(fill, 0.12, { Size = UDim2.fromScale(fraction, 1) })
                Anim.tween(knob, 0.12, { Position = UDim2.fromScale(fraction, 0.5) })
            else
                fill.Size = UDim2.fromScale(fraction, 1)
                knob.Position = UDim2.fromScale(fraction, 0.5)
            end
        end)
        return frame
    end

    -- General ---------------------------------------------------------------------------
    local language = section(pages.General, K("settings.language"), 1)
    do
        local grid = Ui.grid(language, 4, 46, 8, { LayoutOrder = 1 })
        grid.Parent = language
        local buttons = {}
        local pending = nil
        local lastChange = -math.huge
        local changes = 0 -- since the last pause of Cooldown seconds (same rule as SettingsService)
        local rule = Config.PlayerSettings.Language
        -- a change redraws every text, so it is confirmed first and rate limited
        local confirm = Ui.new("Frame", {
            Name = "Confirm",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
            Visible = false,
            Parent = language,
        })
        Ui.list(confirm, 8)
        local question = Ui.text(confirm, "", 17, {
            Font = Enum.Font.GothamBold,
            TextColor3 = B.PanelInk,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 1,
        })
        local actions = Ui.grid(confirm, 2, 46, 8, { LayoutOrder = 2 })
        actions.Parent = confirm
        local function close()
            pending = nil
            confirm.Visible = false
        end
        Kit.chunky(actions, K("settings.language_change"), B.Green, function()
            local index = pending
            close()
            if index then
                lastChange = os.clock()
                changes += 1
                Settings.set("Language", index)
            end
        end, { Name = "Yes", TextSize = 17, LayoutOrder = 1 })
        Kit.chunky(actions, K("settings.language_cancel"), B.Grey, close, { Name = "No", TextSize = 17, LayoutOrder = 2 })
        for index, entry in Locale.Languages do
            buttons[index] = Kit.chunky(grid, entry.Name, B.Blue, function()
                if index == Settings.get("Language") then
                    close()
                    return
                end
                local wait = math.ceil(lastChange + rule.Cooldown - os.clock())
                if wait <= 0 then
                    changes = 0
                end
                if changes >= rule.Burst then
                    close()
                    window.toast(K("settings.language_wait", { n = wait }), "warn")
                    return
                end
                pending = index
                Locale.bind(question, "Text", K("settings.language_confirm", { name = entry.Name }))
                confirm.Visible = true
            end, { Name = entry.Id, TextSize = 16, LayoutOrder = index })
        end
        onChange("Language", function()
            for index, button in buttons do
                Kit.chunkyColor(button, if index == Settings.get("Language") then B.Orange else B.Blue)
            end
        end)
    end

    local other = section(pages.General, K("settings.other"), 2)
    do
        local frame = row(other, 1, 48)
        rowText(frame, K("settings.reset"), K("settings.reset_desc"), 190)
        Kit.chunky(frame, K("settings.reset_button"), B.Red, function()
            for _, key in RESET_KEYS do
                Settings.set(key, Config.PlayerSettings[key].Default)
            end
            window.toast(K("settings.reset_done"), "good")
        end, { Name = "Reset", AnchorPoint = Vector2.new(1, 0), Position = UDim2.fromScale(1, 0), Size = UDim2.fromOffset(170, 46), TextSize = 17 })
        -- keyboard shortcuts: only with a keyboard
        local keys = row(other, 2, 22)
        rowText(keys, K("settings.keys"), K("settings.shortcuts_list"), 0)
        keys.Visible = UserInputService.KeyboardEnabled
    end

    -- Graphics --------------------------------------------------------------------------
    local graphics = section(pages.Graphics, K("settings.tab.Graphics"), 1)
    local quality = choiceRow(graphics, 1, K("settings.graphics"), K("settings.graphics_desc"), "Graphics", {
        K("settings.auto"),
        K("settings.performance"),
        K("settings.quality"),
    })
    -- what Auto picked on this device
    local nowLabel = Ui.text(quality, "", 15, {
        Name = "Now",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Font = Enum.Font.GothamBold,
        TextColor3 = B.PanelSub,
        LayoutOrder = 3,
    })
    local function renderNow()
        local mode = if Graphics.light() then K("settings.performance") else K("settings.quality")
        Locale.bind(nowLabel, "Text", K("settings.graphics_now", { mode = mode }))
        nowLabel.Visible = Graphics.mode() == 1
    end
    Graphics.Changed:Connect(renderNow)
    renderNow()
    switchRow(graphics, 2, K("settings.fps"), K("settings.fps_desc"), "ShowFps")

    -- Sound -----------------------------------------------------------------------------
    local sound = section(pages.Sound, K("settings.tab.Sound"), 1)
    switchRow(sound, 1, K("settings.sounds"), K("settings.sounds_desc"), "Sounds")
    sliderRow(sound, 2, Locale.format("\u{1F3B5}  {text}", { text = K("settings.music_volume") }), "MusicVolume")
    sliderRow(sound, 3, Locale.format("\u{1F514}  {text}", { text = K("settings.effects_volume") }), "EffectsVolume")
    sliderRow(sound, 4, Locale.format("\u{1F3DF}\u{FE0F}  {text}", { text = K("settings.ambience_volume") }), "AmbienceVolume")

    -- Interface -------------------------------------------------------------------------
    local interface = section(pages.Interface, K("settings.tab.Interface"), 1)
    switchRow(interface, 1, K("settings.animations"), K("settings.animations_desc"), "Animations")
    -- phones have no minimap (MapController): its two rows go away there
    local minimapRows = {
        switchRow(interface, 2, K("settings.minimap"), K("settings.minimap_desc"), "Minimap"),
        choiceRow(interface, 3, K("settings.minimap_zoom"), nil, "MinimapZoom", { K("settings.near"), K("settings.normal"), K("settings.far") }),
    }
    UiBus.observe("HudPhone", function(phone)
        for _, frame in minimapRows do
            frame.Visible = phone ~= true
        end
    end)

    Settings.Changed:Connect(function(key)
        for _, render in refreshers[key] or {} do
            render(true)
        end
    end)

    -- Open / close ----------------------------------------------------------------------
    UiBus.register("ToggleSettings", window.toggle)
    UserInputService.InputBegan:Connect(function(input, gameProcessed)
        if not gameProcessed and not UserInputService:GetFocusedTextBox() and input.KeyCode == Config.Phone.ToggleKey then
            Sfx.play("Click")
            window.toggle()
        end
    end)

    -- FPS counter (Settings "ShowFps"): bottom-right corner, under Roblox's jump button on a
    -- phone. Frames are counted only while it shows.
    local fpsGui = Ui.new("ScreenGui", {
        Name = "Fps",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        DisplayOrder = 50,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    fpsGui:SetAttribute("AboveIntro", true)
    local fpsLabel = Ui.text(fpsGui, "", 13, {
        AnchorPoint = Vector2.new(1, 1),
        Position = UDim2.new(1, -8, 1, -3),
        Size = UDim2.fromOffset(70, 16),
        Font = Enum.Font.GothamBold,
        TextColor3 = WHITE,
        TextStrokeTransparency = 0.4,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    })
    local counting = nil
    local function renderFps()
        local on = Settings.get("ShowFps") == true
        fpsGui.Enabled = on
        if on and not counting then
            local frames, elapsed = 0, 0
            counting = RunService.RenderStepped:Connect(function(dt)
                frames += 1
                elapsed += dt
                if elapsed >= 0.5 then
                    fpsLabel.Text = string.format("%d FPS", math.floor(frames / elapsed + 0.5))
                    frames, elapsed = 0, 0
                end
            end)
        elseif not on and counting then
            counting:Disconnect()
            counting = nil
        end
    end
    onChange("ShowFps", renderFps)
end

return SettingsController
