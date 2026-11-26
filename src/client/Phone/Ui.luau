--!nonstrict
--[[
    Ui - the shared design system: theme + small helpers for building UI in code. The work
    phone, the office computer (through ComputerUi) and the HUD all use it, so the whole
    game reads as one product: dark surfaces, warden amber as the accent, cool blue for
    information, rounded cards with a hairline stroke.
    Any text may be a string or a Locale token; tokens follow the language setting.

    Type scale: 22+ titles, 16-18 headings, 13-14 body, 11-12 captions (never below 11).
    Spacing: 4 / 8 / 12 / 16. Radius: 16 cards, 12 buttons and tiles, pills fully round.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local Ui = {}

Ui.Theme = {
    Background = Color3.fromRGB(10, 12, 17),
    Surface = Color3.fromRGB(15, 18, 25), -- bars, sidebars
    Card = Color3.fromRGB(22, 26, 35),
    CardStroke = Color3.fromRGB(46, 53, 68),
    Tile = Color3.fromRGB(33, 38, 50),
    TileHover = Color3.fromRGB(42, 48, 63),
    Text = Color3.fromRGB(243, 245, 250),
    SubText = Color3.fromRGB(163, 171, 188),
    Muted = Color3.fromRGB(106, 115, 133),
    Green = Color3.fromRGB(62, 218, 134),
    GreenBg = Color3.fromRGB(15, 52, 37),
    Red = Color3.fromRGB(255, 107, 107),
    RedBg = Color3.fromRGB(68, 22, 27),
    Amber = Color3.fromRGB(255, 196, 61),
    AmberBg = Color3.fromRGB(66, 47, 10),
    Blue = Color3.fromRGB(104, 168, 255),
    BlueBg = Color3.fromRGB(20, 44, 84),
    -- Brand accent (warden yellow) and the dark text that sits on it.
    Accent = Color3.fromRGB(255, 196, 61),
    AccentDeep = Color3.fromRGB(245, 158, 11),
    OnAccent = Color3.fromRGB(28, 20, 2),
    Danger = Color3.fromRGB(214, 58, 58),
}

Ui.Radius = { Card = 16, Control = 12, Small = 8 }

-- tone -> text colour, background colour
local TONES = {
    good = { "Green", "GreenBg" },
    bad = { "Red", "RedBg" },
    warn = { "Amber", "AmberBg" },
    info = { "Blue", "BlueBg" },
    none = { "SubText", "Tile" },
}

function Ui.tone(tone)
    local pair = TONES[tone] or TONES.none
    return Ui.Theme[pair[1]], Ui.Theme[pair[2]]
end

-- Locale tokens stay bound, so the text changes with the language.
local function setProperty(instance, key, value)
    if type(value) == "table" then
        Locale.bind(instance, key, value)
    else
        instance[key] = value
    end
end

-- Ui.new("Frame", { Size = ..., Parent = ... }) - Parent is set last.
function Ui.new(className, props)
    local instance = Instance.new(className)
    local parent
    for key, value in props or {} do
        if key == "Parent" then
            parent = value
        else
            setProperty(instance, key, value)
        end
    end
    if parent then
        instance.Parent = parent
    end
    return instance
end

local function apply(instance, props)
    for key, value in props or {} do
        setProperty(instance, key, value)
    end
    return instance
end

function Ui.corner(parent, radius)
    return Ui.new("UICorner", { CornerRadius = UDim.new(0, radius or 10), Parent = parent })
end

function Ui.stroke(parent, color, thickness)
    return Ui.new("UIStroke", {
        Color = color or Ui.Theme.CardStroke,
        Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
        Parent = parent,
    })
end

function Ui.padding(parent, vertical, horizontal)
    local v = UDim.new(0, vertical)
    local h = UDim.new(0, horizontal or vertical)
    return Ui.new("UIPadding", {
        PaddingTop = v,
        PaddingBottom = v,
        PaddingLeft = h,
        PaddingRight = h,
        Parent = parent,
    })
end

function Ui.list(parent, gap, direction, align)
    return Ui.new("UIListLayout", {
        Padding = UDim.new(0, gap or 8),
        FillDirection = direction or Enum.FillDirection.Vertical,
        HorizontalAlignment = align or Enum.HorizontalAlignment.Left,
        VerticalAlignment = Enum.VerticalAlignment.Top,
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = parent,
    })
end

-- Soft top light on a surface (only the background, children keep their colours).
function Ui.sheen(parent, strength)
    local low = 255 - math.floor((strength or 0.12) * 255)
    return Ui.new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(low, low, low)),
        Parent = parent,
    })
end

function Ui.text(parent, text, size, props)
    local label = Ui.new("TextLabel", {
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamMedium,
        Text = text,
        TextSize = size or 14,
        TextColor3 = Ui.Theme.Text,
        TextXAlignment = Enum.TextXAlignment.Left,
        TextWrapped = true,
        Size = UDim2.new(1, 0, 0, (size or 14) + 6),
    })
    apply(label, props)
    label.Parent = parent
    return label
end

-- Shrink a fixed-size label's text when a translation is too long for it.
function Ui.fit(label)
    Ui.new("UITextSizeConstraint", { MaxTextSize = label.TextSize, MinTextSize = 8, Parent = label })
    label.TextScaled = true
    return label
end

-- Small caps heading above a card or a group ("CHOOSE VIOLATION").
function Ui.label(parent, text, order, props)
    local label = Ui.text(parent, text, 11, {
        Font = Enum.Font.GothamBold,
        TextColor3 = Ui.Theme.Muted,
        Size = UDim2.new(1, 0, 0, 16),
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
        LayoutOrder = order or 0,
    })
    apply(label, props)
    return label
end

function Ui.divider(parent, order)
    return Ui.new("Frame", {
        Name = "Divider",
        BackgroundColor3 = Ui.Theme.CardStroke,
        BackgroundTransparency = 0.35,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        LayoutOrder = order or 0,
        Parent = parent,
    })
end

-- Rounded square with an icon (emoji or glyph) in it. Returns chip, glyphLabel.
function Ui.chip(parent, icon, size, color, props)
    size = size or 36
    local chip = Ui.new("Frame", {
        Name = "Chip",
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = color or Ui.Theme.Tile,
        BorderSizePixel = 0,
    })
    Ui.corner(chip, math.floor(size * 0.3))
    local glyph = Ui.text(chip, icon, math.floor(size * 0.5), {
        Name = "Glyph",
        Size = UDim2.fromScale(1, 1),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    apply(chip, props)
    chip.Parent = parent
    return chip, glyph
end

-- Horizontal progress bar (0..1). Returns bar, fill.
function Ui.progress(parent, fraction, color, props)
    local bar = Ui.new("Frame", {
        Name = "Progress",
        BackgroundColor3 = Ui.Theme.Tile,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 8),
    })
    Ui.corner(bar, 100)
    local fill = Ui.new("Frame", {
        Name = "Fill",
        BackgroundColor3 = color or Ui.Theme.Accent,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(math.clamp(fraction or 0, 0, 1), 1),
        Parent = bar,
    })
    Ui.corner(fill, 100)
    apply(bar, props)
    bar.Parent = parent
    return bar, fill
end

--[[
    Licence plate: light plate with a blue country strip, the way a real plate reads at a
    glance. Returns frame, label. Ui.setPlate(frame, "ABC-123") shows a plate,
    Ui.setPlate(frame, nil) the dimmed "no vehicle" state.
]]
function Ui.plate(parent, height, props)
    height = height or 44
    local frame = Ui.new("Frame", {
        Name = "Plate",
        BackgroundColor3 = Color3.fromRGB(240, 242, 246),
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(math.floor(height * 3.5), height),
        ClipsDescendants = true,
    })
    Ui.corner(frame, math.floor(height * 0.2))
    local stroke = Ui.stroke(frame, Color3.fromRGB(20, 24, 34), 2)
    stroke.Name = "Edge"
    local strip = Ui.new("Frame", {
        Name = "Strip",
        Size = UDim2.new(0, math.floor(height * 0.34), 1, 0),
        BackgroundColor3 = Color3.fromRGB(30, 82, 190),
        BorderSizePixel = 0,
        Parent = frame,
    })
    Ui.corner(strip, math.floor(height * 0.2))
    Ui.new("Frame", { -- square off the strip's right side
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.fromScale(0.5, 1),
        BackgroundColor3 = strip.BackgroundColor3,
        BorderSizePixel = 0,
        Parent = strip,
    })
    local label = Ui.text(frame, "", math.floor(height * 0.56), {
        Name = "Number",
        Position = UDim2.new(0, math.floor(height * 0.34) + 4, 0, 0),
        Size = UDim2.new(1, -(math.floor(height * 0.34) + 8), 1, 0),
        Font = Enum.Font.GothamBlack,
        TextColor3 = Color3.fromRGB(18, 20, 28),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    Ui.fit(label)
    apply(frame, props)
    frame.Parent = parent
    return frame, label
end

function Ui.setPlate(frame, plate)
    local T = Ui.Theme
    local has = plate ~= nil and plate ~= ""
    frame.BackgroundColor3 = if has then Color3.fromRGB(240, 242, 246) else T.Tile
    frame.Edge.Color = if has then Color3.fromRGB(20, 24, 34) else T.CardStroke
    frame.Strip.Visible = has
    frame.Number.Text = if has then plate else "\u{2014} \u{2014} \u{2014}"
    frame.Number.TextColor3 = if has then Color3.fromRGB(18, 20, 28) else T.Muted
end

-- Inline message box (hint, warning, result). Returns frame, label; Ui.setAlert recolours.
function Ui.alert(parent, text, tone, props)
    local fg, bg = Ui.tone(tone)
    local frame = Ui.new("Frame", {
        Name = "Alert",
        BackgroundColor3 = bg,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })
    Ui.corner(frame, Ui.Radius.Control)
    local stroke = Ui.stroke(frame, fg:Lerp(bg, 0.65))
    stroke.Name = "ToneStroke"
    Ui.padding(frame, 10, 12)
    local label = Ui.text(frame, text, 13, {
        Name = "Message",
        TextColor3 = fg,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })
    apply(frame, props)
    frame.Parent = parent
    return frame, label
end

function Ui.setAlert(frame, tone)
    local fg, bg = Ui.tone(tone)
    frame.BackgroundColor3 = bg
    frame.ToneStroke.Color = fg:Lerp(bg, 0.65)
    frame.Message.TextColor3 = if tone == "none" then Ui.Theme.SubText else fg
end

-- Vertical card that grows with its content.
function Ui.card(parent, props)
    local card = Ui.new("Frame", {
        BackgroundColor3 = Ui.Theme.Card,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })
    Ui.corner(card, Ui.Radius.Card)
    Ui.stroke(card)
    Ui.sheen(card, 0.1)
    Ui.padding(card, 14)
    Ui.list(card, 8)
    apply(card, props)
    card.Parent = parent
    return card
end

--[[
    Button. props may hold Variant = "primary" (amber, the one main action of a screen),
    "danger", "success", "info" or nothing (neutral tile). Callers that set their own
    BackgroundColor3 / TextColor3 get a matching outline automatically, also when they
    recolour the button later.
]]
local VARIANTS = {
    primary = { "Accent", "OnAccent" },
    danger = { "Danger", "Text" },
    success = { "GreenBg", "Green" },
    info = { "BlueBg", "Blue" },
    warn = { "AmberBg", "Amber" },
}

function Ui.button(parent, text, onClick, props)
    local T = Ui.Theme
    local variant = nil
    if props and props.Variant then
        variant = VARIANTS[props.Variant]
        props = table.clone(props)
        props.Variant = nil
    end
    local button = Ui.new("TextButton", {
        BackgroundColor3 = if variant then T[variant[1]] else T.Tile,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Font = Enum.Font.GothamBold,
        Text = text,
        TextSize = 14,
        TextColor3 = if variant then T[variant[2]] else T.Text,
        Size = UDim2.new(1, 0, 0, 44),
    })
    Ui.corner(button, Ui.Radius.Control)
    local stroke = Ui.stroke(button)
    apply(button, props)
    Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 8), PaddingRight = UDim.new(0, 8), Parent = button })
    Ui.fit(button)
    -- Outline follows the colours: tinted for coloured buttons, hairline for neutral ones.
    local function paintStroke()
        local bg, fg = button.BackgroundColor3, button.TextColor3
        if bg == T.Tile or bg == T.Card then
            stroke.Color = T.CardStroke
        elseif fg == T.Text or fg == T.OnAccent or fg == Color3.new(1, 1, 1) then
            stroke.Color = bg:Lerp(Color3.new(1, 1, 1), 0.22)
        else
            stroke.Color = fg:Lerp(bg, 0.55)
        end
    end
    button:GetPropertyChangedSignal("BackgroundColor3"):Connect(paintStroke)
    button:GetPropertyChangedSignal("TextColor3"):Connect(paintStroke)
    paintStroke()
    button.Parent = parent
    if onClick then
        button.Activated:Connect(onClick)
    end
    return button
end

-- Coloured pill such as "ON DUTY". Returns the label; change Text freely, colours with Ui.setTone.
function Ui.badge(parent, text, tone, props)
    local fg, bg = Ui.tone(tone)
    local badge = Ui.new("TextLabel", {
        BackgroundColor3 = bg,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        Text = text,
        TextSize = 11,
        TextColor3 = fg,
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
    })
    Ui.corner(badge, 100)
    Ui.padding(badge, 0, 10)
    local stroke = Ui.stroke(badge, fg:Lerp(bg, 0.6))
    stroke.Name = "ToneStroke"
    apply(badge, props)
    badge.Parent = parent
    return badge
end

function Ui.setTone(badge, tone)
    local fg, bg = Ui.tone(tone)
    badge.TextColor3 = fg
    badge.BackgroundColor3 = bg
    local stroke = badge:FindFirstChild("ToneStroke")
    if stroke then
        stroke.Color = fg:Lerp(bg, 0.6)
    end
end

-- "Label ............ Value" row. Returns the value label.
function Ui.row(parent, leftText, rightText, props)
    local row = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 24),
    })
    apply(row, props)
    Ui.fit(Ui.text(row, leftText, 13, {
        Name = "Label",
        Size = UDim2.new(0.42, -4, 1, 0),
        TextColor3 = Ui.Theme.SubText,
        TextWrapped = false,
    }))
    local value = Ui.text(row, rightText or "-", 13, {
        Name = "Value",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.58, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextWrapped = false,
    })
    row.Parent = parent
    return value
end

-- Big action tile: icon chip, title, subtitle (like "Take photos / Document the violation").
function Ui.tile(parent, icon, title, subtitle, onClick, accent)
    local T = Ui.Theme
    local tile = Ui.new("TextButton", {
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Text = "",
    })
    Ui.corner(tile, Ui.Radius.Card)
    Ui.stroke(tile)
    Ui.chip(tile, icon, 32, if accent then accent:Lerp(T.Card, 0.78) else T.Tile, {
        Position = UDim2.fromOffset(12, 10),
    })
    Ui.text(tile, "\u{203A}", 20, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, -12, 0, 12),
        Size = UDim2.fromOffset(12, 24),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Muted,
        TextXAlignment = Enum.TextXAlignment.Right,
    })
    Ui.fit(Ui.text(tile, title, 14, {
        Position = UDim2.new(0, 12, 1, -38),
        Size = UDim2.new(1, -24, 0, 18),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    }))
    Ui.fit(Ui.text(tile, subtitle, 11, {
        Position = UDim2.new(0, 12, 1, -21),
        Size = UDim2.new(1, -24, 0, 14),
        TextColor3 = T.SubText,
        TextWrapped = false,
    }))
    tile.Parent = parent
    if onClick then
        tile.Activated:Connect(onClick)
    end
    return tile
end

-- Grid of tiles, `columns` wide, each `height` tall.
function Ui.grid(parent, columns, height, gap, props)
    local grid = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })
    Ui.new("UIGridLayout", {
        -- -1 px so rounding never pushes the last cell onto a new row.
        CellSize = UDim2.new(1 / columns, -math.ceil(gap * (columns - 1) / columns) - 1, 0, height),
        CellPadding = UDim2.fromOffset(gap, gap),
        SortOrder = Enum.SortOrder.LayoutOrder,
        Parent = grid,
    })
    apply(grid, props)
    grid.Parent = parent
    return grid
end

-- Vertical scrolling content area with padding and a list layout.
function Ui.scroll(parent, props)
    local scroll = Ui.new("ScrollingFrame", {
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(1, 1),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.Y,
        ScrollingDirection = Enum.ScrollingDirection.Y,
        ScrollBarThickness = 3,
        ScrollBarImageColor3 = Ui.Theme.Muted,
        ScrollBarImageTransparency = 0.3,
    })
    Ui.padding(scroll, 12, 14)
    Ui.list(scroll, 12)
    apply(scroll, props)
    scroll.Parent = parent
    return scroll
end

-- Shown by apps that need a selected vehicle when there is none, and by empty lists.
function Ui.emptyState(parent, icon, text, buttonText, onClick)
    local T = Ui.Theme
    local card = Ui.card(parent)
    card:FindFirstChildOfClass("UIListLayout").HorizontalAlignment = Enum.HorizontalAlignment.Center
    card:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 12)
    card:FindFirstChildOfClass("UIPadding").PaddingTop = UDim.new(0, 22)
    card:FindFirstChildOfClass("UIPadding").PaddingBottom = UDim.new(0, 18)
    local chip = Ui.chip(card, icon, 60, T.Tile, { LayoutOrder = 1 })
    chip:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(1, 0)
    Ui.stroke(chip)
    Ui.text(card, text, 14, {
        TextColor3 = T.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        AutomaticSize = Enum.AutomaticSize.Y,
        Size = UDim2.new(1, 0, 0, 0),
        LayoutOrder = 2,
    })
    if buttonText then
        Ui.button(card, buttonText, onClick, { Variant = "primary", LayoutOrder = 3 })
    end
    return card
end

return Ui
