--!nonstrict
-- Settings: language, wallpaper, phone size, sounds, animations, banners and minimap. Every change
-- applies at once and is saved on the server (Util.Settings -> SettingsService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local K = Locale.token

local App = {
    Id = "Settings",
    Name = K("app.Settings.name"),
    Icon = "\u{2699}\u{FE0F}",
    Color = Color3.fromRGB(110, 112, 122),
    Title = K("app.Settings.title"),
}

function App.build(page, ctx)
    local Ui, Settings, Anim, Sfx = ctx.Ui, ctx.Settings, ctx.Anim, ctx.Sfx
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    local refreshers = {}

    -- Profile card ----------------------------------------------------------------------
    local profile = Ui.card(scroll, { LayoutOrder = 1 })
    local profileRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), Parent = profile })
    local avatar = Ui.new("ImageLabel", {
        Size = UDim2.fromOffset(52, 52),
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        Parent = profileRow,
    })
    Ui.corner(avatar, 26)
    Ui.stroke(avatar, T.Accent, 2)
    task.spawn(function()
        local ok, image = pcall(Players.GetUserThumbnailAsync, Players, ctx.Player.UserId, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        if ok then
            avatar.Image = image
        end
    end)
    Ui.text(profileRow, ctx.Player.DisplayName, 16, {
        Position = UDim2.fromOffset(64, 6),
        Size = UDim2.new(1, -64, 0, 20),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    })
    Ui.text(profileRow, Locale.format("{text}  \u{b7}  PC-Phone X", { text = K("settings.role") }), 11, {
        Position = UDim2.fromOffset(64, 28),
        Size = UDim2.new(1, -64, 0, 16),
        TextColor3 = T.SubText,
    })

    -- Building blocks -------------------------------------------------------------------
    local order = 1
    local function group(title)
        order += 1
        Ui.text(scroll, title, 11, {
            Font = Enum.Font.GothamBold,
            TextColor3 = T.SubText,
            LayoutOrder = order,
        })
        order += 1
        local card = Ui.card(scroll, { LayoutOrder = order })
        card:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 10)
        return card
    end

    -- iOS-style switch row.
    local function switchRow(card, title, description, key)
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, description and 40 or 28), Parent = card })
        Ui.text(row, title, 14, {
            Size = UDim2.new(1, -60, 0, 20),
            Font = Enum.Font.GothamBold,
        })
        if description then
            Ui.text(row, description, 11, {
                Position = UDim2.fromOffset(0, 22),
                Size = UDim2.new(1, -60, 0, 16),
                TextWrapped = false,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextColor3 = T.SubText,
            })
        end
        local track = Ui.new("TextButton", {
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0.5, 0),
            Size = UDim2.fromOffset(46, 26),
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            Parent = row,
        })
        Ui.corner(track, 13)
        local knob = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Size = UDim2.fromOffset(22, 22),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            Parent = track,
        })
        Ui.corner(knob, 11)
        local function render(animate)
            local on = Settings.get(key) == true
            local goal = {
                Position = if on then UDim2.new(1, -24, 0.5, 0) else UDim2.new(0, 2, 0.5, 0),
            }
            local color = if on then T.Green else T.Tile:Lerp(T.Muted, 0.35)
            if animate then
                Anim.tween(knob, 0.22, goal, Enum.EasingStyle.Back)
                Anim.tween(track, 0.22, { BackgroundColor3 = color })
            else
                knob.Position = goal.Position
                track.BackgroundColor3 = color
            end
        end
        track.Activated:Connect(function()
            Settings.set(key, not Settings.get(key))
        end)
        refreshers[key] = render
        render(false)
    end

    -- Segmented control: options = { token, token, token } -> values 1..n.
    local function segmentRow(card, title, key, options)
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 52), Parent = card })
        Ui.text(row, title, 13, { Size = UDim2.new(1, 0, 0, 18), Font = Enum.Font.GothamBold })
        local bar = Ui.new("Frame", {
            Position = UDim2.fromOffset(0, 22),
            Size = UDim2.new(1, 0, 0, 30),
            BackgroundColor3 = T.Tile,
            BorderSizePixel = 0,
            Parent = row,
        })
        Ui.corner(bar, 9)
        local indicator = Ui.new("Frame", {
            Size = UDim2.new(1 / #options, -4, 1, -4),
            BackgroundColor3 = T.Accent,
            BorderSizePixel = 0,
            Parent = bar,
        })
        Ui.corner(indicator, 7)
        local labels = {}
        for index, option in options do
            local button = Ui.new("TextButton", {
                Position = UDim2.fromScale((index - 1) / #options, 0),
                Size = UDim2.fromScale(1 / #options, 1),
                BackgroundTransparency = 1,
                Font = Enum.Font.GothamBold,
                Text = option,
                TextSize = 12,
                ZIndex = 2,
                Parent = bar,
            })
            Ui.fit(button)
            button:SetAttribute("AnimPress", true)
            button.Activated:Connect(function()
                Sfx.play("Click")
                Settings.set(key, index)
            end)
            labels[index] = button
        end
        local function render(animate)
            local value = Settings.get(key) or 1
            local goal = { Position = UDim2.new((value - 1) / #options, 2, 0, 2) }
            if animate then
                Anim.tween(indicator, 0.25, goal)
            else
                indicator.Position = goal.Position
            end
            for index, label in labels do
                label.TextColor3 = if index == value then T.OnAccent else T.SubText
            end
        end
        refreshers[key] = render
        render(false)
    end

    -- Volume slider: settings 1..11 = 0..100 %. Tap or drag the bar, or use - / +.
    local UserInputService = game:GetService("UserInputService")
    local function volumeRow(card, title, key)
        local options = ctx.Config.PlayerSettings[key].Options
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 54), Parent = card })
        Ui.text(row, title, 13, { Size = UDim2.new(1, -60, 0, 18), Font = Enum.Font.GothamBold, TextWrapped = false })
        local valueLabel = Ui.text(row, "", 12, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.fromOffset(60, 18),
            Font = Enum.Font.GothamBold,
            TextColor3 = T.SubText,
            TextXAlignment = Enum.TextXAlignment.Right,
            TextWrapped = false,
        })
        local function step(delta)
            local value = math.clamp((Settings.get(key) or 1) + delta, 1, options)
            Sfx.play("Click")
            Settings.set(key, value)
        end
        local minus = Ui.button(row, "\u{2212}", function()
            step(-1)
        end, { Position = UDim2.fromOffset(0, 24), Size = UDim2.fromOffset(28, 26), TextSize = 16 })
        local plus = Ui.button(row, "+", function()
            step(1)
        end, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, 0, 0, 24), Size = UDim2.fromOffset(28, 26), TextSize = 16 })
        minus:SetAttribute("AnimPress", true)
        plus:SetAttribute("AnimPress", true)
        local track = Ui.new("TextButton", {
            Position = UDim2.new(0, 36, 0, 32),
            Size = UDim2.new(1, -72, 0, 10),
            BackgroundColor3 = T.Tile,
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Text = "",
            Parent = row,
        })
        Ui.corner(track, 5)
        local fill = Ui.new("Frame", { Size = UDim2.fromScale(0, 1), BackgroundColor3 = T.Accent, BorderSizePixel = 0, Parent = track })
        Ui.corner(fill, 5)
        local knob = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(18, 18),
            BackgroundColor3 = Color3.new(1, 1, 1),
            BorderSizePixel = 0,
            ZIndex = 2,
            Parent = track,
        })
        Ui.corner(knob, 9)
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
        local function render(animate)
            local value = Settings.get(key) or 1
            local fraction = (value - 1) / (options - 1)
            valueLabel.Text = math.round(fraction * 100) .. " %"
            if animate then
                Anim.tween(fill, 0.12, { Size = UDim2.fromScale(fraction, 1) })
                Anim.tween(knob, 0.12, { Position = UDim2.fromScale(fraction, 0.5) })
            else
                fill.Size = UDim2.fromScale(fraction, 1)
                knob.Position = UDim2.fromScale(fraction, 0.5)
            end
        end
        refreshers[key] = render
        render(false)
    end

    -- Every language in its own name, so it is found whatever the current language is.
    local function languageGrid(card)
        local grid = Ui.grid(card, 2, 34, 6, { LayoutOrder = 1 })
        local buttons = {}
        local pending = nil
        local lastChange = -math.huge
        local changes = 0 -- since the last pause of Cooldown seconds (same rule as SettingsService)
        local rule = ctx.Config.PlayerSettings.Language
        -- A change redraws every text, so it is confirmed first and rate limited.
        local confirmBox = Ui.new("Frame", {
            Name = "ConfirmLanguage",
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 2,
            Visible = false,
            Parent = card,
        })
        Ui.list(confirmBox, 6)
        local question = Ui.text(confirmBox, "", 12, {
            Font = Enum.Font.GothamBold,
            Size = UDim2.new(1, 0, 0, 0),
            AutomaticSize = Enum.AutomaticSize.Y,
            LayoutOrder = 1,
        })
        local function close()
            pending = nil
            confirmBox.Visible = false
        end
        local actions = Ui.grid(confirmBox, 2, 34, 6, { LayoutOrder = 2 })
        Ui.button(actions, K("settings.language_change"), function()
            local index = pending
            close()
            if index then
                lastChange = os.clock()
                changes += 1
                Settings.set("Language", index)
            end
        end, { Name = "Yes", TextSize = 12, LayoutOrder = 1, BackgroundColor3 = T.GreenBg, TextColor3 = T.Green })
        Ui.button(actions, K("settings.language_cancel"), close, { Name = "No", TextSize = 12, LayoutOrder = 2 })
        local function ask(index, name)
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
                ctx.toast(K("settings.language_wait", { n = wait }), "warn")
                return
            end
            pending = index
            Locale.bind(question, "Text", K("settings.language_confirm", { name = name }))
            confirmBox.Visible = true
        end
        for index, language in Locale.Languages do
            buttons[index] = Ui.button(grid, language.Name, function()
                ask(index, language.Name)
            end, { Name = language.Id, TextSize = 12, LayoutOrder = index })
        end
        refreshers.Language = function()
            for index, button in buttons do
                local selected = index == Settings.get("Language")
                button.BackgroundColor3 = if selected then T.AmberBg else T.Tile
                button.TextColor3 = if selected then T.Amber else T.Text
            end
        end
        refreshers.Language()
    end

    -- Wallpaper picker: small previews of each gradient.
    local function wallpaperRow(card)
        Ui.text(card, K("settings.wallpaper"), 13, { Font = Enum.Font.GothamBold })
        local strip = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 62), Parent = card })
        Ui.list(strip, 5, Enum.FillDirection.Horizontal)
        local rings = {}
        for index, paper in ctx.Wallpapers do
            local tile = Ui.new("TextButton", {
                Size = UDim2.fromOffset(32, 58),
                BackgroundColor3 = Color3.new(1, 1, 1),
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                LayoutOrder = index,
                Parent = strip,
            })
            Ui.corner(tile, 9)
            Ui.new("UIGradient", {
                Rotation = 90,
                Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, paper.Colors[1]),
                    ColorSequenceKeypoint.new(0.55, paper.Colors[2]),
                    ColorSequenceKeypoint.new(1, paper.Colors[3]),
                }),
                Parent = tile,
            })
            rings[index] = Ui.stroke(tile, T.Accent, 0)
            tile.Activated:Connect(function()
                Settings.set("Wallpaper", index)
            end)
        end
        local nameLabel = Ui.text(card, "", 11, { TextColor3 = T.SubText })
        refreshers.Wallpaper = function()
            local value = Settings.get("Wallpaper") or 1
            for index, ring in rings do
                ring.Thickness = if index == value then 3 else 0
            end
            local paper = ctx.Wallpapers[value] or ctx.Wallpapers[1]
            Locale.bind(nameLabel, "Text", K("settings.selected", { name = K("wallpaper." .. paper.Id) }))
        end
        refreshers.Wallpaper()
    end

    languageGrid(group(K("settings.language")))

    local appearance = group(K("settings.appearance"))
    wallpaperRow(appearance)
    segmentRow(appearance, K("settings.phone_size"), "PhoneSize", { K("settings.small"), K("settings.normal"), K("settings.large") })

    local volume = group(K("settings.volume"))
    volumeRow(volume, Locale.format("\u{1F3B5}  {text}", { text = K("settings.music_volume") }), "MusicVolume")
    volumeRow(volume, Locale.format("\u{1F514}  {text}", { text = K("settings.effects_volume") }), "EffectsVolume")
    volumeRow(volume, Locale.format("\u{1F3DF}\u{FE0F}  {text}", { text = K("settings.ambience_volume") }), "AmbienceVolume")

    local feel = group(K("settings.feel"))
    switchRow(feel, K("settings.sounds"), K("settings.sounds_desc"), "Sounds")
    switchRow(feel, K("settings.animations"), K("settings.animations_desc"), "Animations")
    switchRow(feel, K("settings.banners"), K("settings.banners_desc"), "Banners")

    local mapGroup = group(K("app.Map.title"))
    switchRow(mapGroup, K("settings.minimap"), K("settings.minimap_desc"), "Minimap")
    segmentRow(mapGroup, K("settings.minimap_zoom"), "MinimapZoom", { K("settings.near"), K("settings.normal"), K("settings.far") })

    local about = group(K("settings.about"))
    Ui.row(about, K("settings.device"), "PC-Phone X")
    Ui.row(about, K("settings.software"), "ParkingOS 2.1")
    Ui.row(about, K("settings.zone"), K("zone.name"))
    Ui.row(about, K("settings.keys"), K("settings.keys_list"))

    Settings.Changed:Connect(function(key)
        local render = refreshers[key]
        if render then
            render(true)
        end
    end)

    return {}
end

return App
