--!nonstrict
-- Asetukset: wallpaper, phone size, sounds, animations, banners and minimap. Every change
-- applies at once and is saved on the server (Util.Settings -> SettingsService).

local Players = game:GetService("Players")

local App = {
    Id = "Settings",
    Name = "Asetukset",
    Icon = "\u{2699}\u{FE0F}",
    Color = Color3.fromRGB(110, 112, 122),
    Title = "ASETUKSET",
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
    Ui.stroke(avatar, Color3.fromRGB(64, 140, 255), 2)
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
    Ui.text(profileRow, "Pys\u{e4}k\u{f6}inninvalvoja  \u{b7}  PC-Phone X", 11, {
        Position = UDim2.fromOffset(64, 28),
        Size = UDim2.new(1, -64, 0, 16),
        TextColor3 = T.SubText,
    })

    -- Building blocks -------------------------------------------------------------------
    local order = 1
    local function group(title)
        order += 1
        Ui.text(scroll, title, 10, {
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
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, description and 36 or 26), Parent = card })
        Ui.text(row, title, 13, {
            Size = UDim2.new(1, -60, 0, 18),
            Font = Enum.Font.GothamBold,
        })
        if description then
            Ui.text(row, description, 10, {
                Position = UDim2.fromOffset(0, 19),
                Size = UDim2.new(1, -60, 0, 14),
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
            local color = if on then Color3.fromRGB(52, 199, 89) else Color3.fromRGB(72, 72, 80)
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

    -- Segmented control: options = { "Pieni", "Normaali", "Suuri" } -> values 1..n.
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
            BackgroundColor3 = Color3.fromRGB(64, 140, 255),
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
                label.TextColor3 = if index == value then Color3.new(1, 1, 1) else T.SubText
            end
        end
        refreshers[key] = render
        render(false)
    end

    -- Wallpaper picker: small previews of each gradient.
    local function wallpaperRow(card)
        Ui.text(card, "Taustakuva", 13, { Font = Enum.Font.GothamBold })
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
            rings[index] = Ui.stroke(tile, Color3.fromRGB(64, 140, 255), 0)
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
            nameLabel.Text = "Valittu: " .. (ctx.Wallpapers[value] and ctx.Wallpapers[value].Name or "-")
        end
        refreshers.Wallpaper()
    end

    local appearance = group("ULKOASU")
    wallpaperRow(appearance)
    segmentRow(appearance, "Puhelimen koko", "PhoneSize", { "Pieni", "Normaali", "Suuri" })

    local feel = group("\u{c4}\u{c4}NET JA LIIKE")
    switchRow(feel, "\u{c4}\u{e4}net", "Painikkeet ja ilmoitukset", "Sounds")
    switchRow(feel, "Animaatiot", "Liukumat ja zoomaukset", "Animations")
    switchRow(feel, "Ilmoitusbannerit", "Pois: pieni ilmoitus alhaalla", "Banners")

    local mapGroup = group("KARTTA")
    switchRow(mapGroup, "Minikartta", "Kartta ruudun kulmassa", "Minimap")
    segmentRow(mapGroup, "Minikartan zoom", "MinimapZoom", { "L\u{e4}hell\u{e4}", "Normaali", "Kaukana" })

    local about = group("TIETOJA")
    Ui.row(about, "Laite", "PC-Phone X")
    Ui.row(about, "Ohjelmisto", "ParkingOS 2.1")
    Ui.row(about, "Valvonta-alue", ctx.Config.Phone.ZoneName)
    Ui.row(about, "Pikan\u{e4}pp\u{e4}imet", "P puhelin \u{b7} M kartta \u{b7} E tarkasta")

    Settings.Changed:Connect(function(key)
        local render = refreshers[key]
        if render then
            render(true)
        end
    end)

    return {}
end

return App
