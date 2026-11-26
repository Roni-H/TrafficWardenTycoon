--!nonstrict
--[[
    Ui - small helpers for building the work phone in code, plus the shared theme so
    every app looks like the same parking-control system (dark, like a real work app).
    Any text may be a string or a Locale token; tokens follow the language setting.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local Ui = {}

Ui.Theme = {
    Background = Color3.fromRGB(8, 8, 10),
    Card = Color3.fromRGB(30, 30, 33),
    CardStroke = Color3.fromRGB(58, 58, 63),
    Tile = Color3.fromRGB(42, 42, 46),
    Text = Color3.fromRGB(245, 245, 247),
    SubText = Color3.fromRGB(165, 165, 172),
    Muted = Color3.fromRGB(105, 105, 112),
    Green = Color3.fromRGB(52, 211, 120),
    GreenBg = Color3.fromRGB(16, 56, 32),
    Red = Color3.fromRGB(255, 99, 99),
    RedBg = Color3.fromRGB(74, 20, 22),
    Amber = Color3.fromRGB(255, 190, 70),
    AmberBg = Color3.fromRGB(72, 50, 12),
    Blue = Color3.fromRGB(120, 175, 255),
    BlueBg = Color3.fromRGB(22, 42, 78),
}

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

function Ui.text(parent, text, size, props)
    local label = Ui.new("TextLabel", {
        BackgroundTransparency = 1,
        Font = Enum.Font.Gotham,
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
    Ui.new("UITextSizeConstraint", { MaxTextSize = label.TextSize, MinTextSize = 7, Parent = label })
    label.TextScaled = true
    return label
end

-- Vertical card that grows with its content.
function Ui.card(parent, props)
    local card = Ui.new("Frame", {
        BackgroundColor3 = Ui.Theme.Card,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })
    Ui.corner(card, 12)
    Ui.stroke(card)
    Ui.padding(card, 12)
    Ui.list(card, 6)
    apply(card, props)
    card.Parent = parent
    return card
end

function Ui.button(parent, text, onClick, props)
    local button = Ui.new("TextButton", {
        BackgroundColor3 = Ui.Theme.Tile,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Font = Enum.Font.GothamBold,
        Text = text,
        TextSize = 14,
        TextColor3 = Ui.Theme.Text,
        Size = UDim2.new(1, 0, 0, 38),
    })
    Ui.corner(button, 10)
    Ui.stroke(button)
    apply(button, props)
    Ui.fit(button)
    button.Parent = parent
    if onClick then
        button.Activated:Connect(onClick)
    end
    return button
end

-- Coloured pill such as "ON DUTY". Returns the label; change Text / colours freely.
function Ui.badge(parent, text, tone, props)
    local fg, bg = Ui.tone(tone)
    local badge = Ui.new("TextLabel", {
        BackgroundColor3 = bg,
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        Text = text,
        TextSize = 11,
        TextColor3 = fg,
        Size = UDim2.fromOffset(0, 20),
        AutomaticSize = Enum.AutomaticSize.X,
    })
    Ui.corner(badge, 10)
    Ui.padding(badge, 0, 8)
    apply(badge, props)
    badge.Parent = parent
    return badge
end

function Ui.setTone(badge, tone)
    local fg, bg = Ui.tone(tone)
    badge.TextColor3 = fg
    badge.BackgroundColor3 = bg
end

-- "Label ............ Value" row. Returns the value label.
function Ui.row(parent, leftText, rightText, props)
    local row = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 22),
    })
    apply(row, props)
    Ui.fit(Ui.text(row, leftText, 12, {
        Size = UDim2.new(0.4, 0, 1, 0),
        TextColor3 = Ui.Theme.SubText,
        TextWrapped = false,
    }))
    local value = Ui.text(row, rightText or "-", 13, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.6, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextTruncate = Enum.TextTruncate.AtEnd,
        TextWrapped = false,
    })
    row.Parent = parent
    return value
end

-- Big square action button: icon, title, subtitle (like "Take photos / Document the violation").
function Ui.tile(parent, icon, title, subtitle, onClick)
    local tile = Ui.new("TextButton", {
        BackgroundColor3 = Ui.Theme.Tile,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Text = "",
    })
    Ui.corner(tile, 12)
    Ui.stroke(tile)
    Ui.text(tile, icon, 20, {
        Position = UDim2.fromOffset(0, 10),
        Size = UDim2.new(1, 0, 0, 24),
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    Ui.fit(Ui.text(tile, title, 13, {
        Position = UDim2.fromOffset(4, 38),
        Size = UDim2.new(1, -8, 0, 16),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Center,
    }))
    Ui.fit(Ui.text(tile, subtitle, 10, {
        Position = UDim2.fromOffset(4, 56),
        Size = UDim2.new(1, -8, 0, 14),
        TextColor3 = Ui.Theme.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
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
    })
    Ui.padding(scroll, 10, 12)
    Ui.list(scroll, 10)
    apply(scroll, props)
    scroll.Parent = parent
    return scroll
end

-- Shown by apps that need a selected vehicle when there is none.
function Ui.emptyState(parent, icon, text, buttonText, onClick)
    local card = Ui.card(parent)
    Ui.text(card, icon, 30, { TextXAlignment = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 40) })
    Ui.text(card, text, 13, {
        TextColor3 = Ui.Theme.SubText,
        TextXAlignment = Enum.TextXAlignment.Center,
        AutomaticSize = Enum.AutomaticSize.Y,
        Size = UDim2.new(1, 0, 0, 0),
    })
    if buttonText then
        Ui.button(card, buttonText, onClick)
    end
    return card
end

return Ui
