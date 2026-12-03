--!nonstrict
--[[
    ShopKit - the design-system pieces every shop window shares (Upgrades, Cars, Store, Daily,
    Starter Pack, Rebirth, Tasks, property tablet), on top of Phone/Ui's theme.

    Tokens
      Kit.Font      Display (titles, prices), Bold, Body
      Kit.TextSize  Title 24 / Heading 18 / Body 14 / Caption 13 (never smaller in a shop)
      Kit.Radius    Small 8 / Medium 12 / Large 20          Kit.Space  4 / 8 / 12 / 16 / 24
      Kit.Ink       Caption: small text that still reads on dark cards
      Kit.rarity(id) -> Shared/Rarity tier (Common, Rare, UltraRare, Legendary, Mythic)

    Components
      Kit.display(parent, text, size, props)      the HUD's display label (thin outline, unchanged)
      Bright shop family (see "Bright theme"): Kit.Bright palette, Kit.title, Kit.note,
      Kit.brightCard (= Kit.card), Kit.fill, Kit.panel, Kit.chunky, Kit.closeX, Kit.ribbon,
      Kit.divider, Kit.sunburst, Kit.pattern, Kit.pulse, Kit.spin, Kit.icon (drawn icons)
      Kit.caption(parent, text, props)            13 px secondary text
      Kit.tabs(parent, spec)                      pill tabs with "!" dots -> { select, setBadge, Buttons }
      Kit.card(parent, color, props)              item card: tinted gradient, rarity frame, hover
      Kit.iconFrame(parent, icon, size, color)    the one icon box
      Kit.rarityTag(parent, rarityId, props)      gradient pill with the rarity's name
      Kit.pill(parent, kind, text, props)         currency / info pill: "cash", "robux", "level", "info"
      Kit.statBar(parent, label, value, fraction, color, props)
      Kit.priceButton(parent, onClick, props)     + Kit.setPrice(button, state, text, fraction)
           states: buy (green), need (grey + progress), locked, use, equipped, premium, maxed
           The text stays on the TextButton itself and "buy" keeps green-ish text: the
           tutorial's spotlight finds buy buttons that way.
      Kit.success(card)                           card pop + sparkle burst + cash sound
      Kit.carView(parent, carId, props)           still picture of a patrol car (ViewportFrame)
      Kit.slideIn(page)                           tab content slides up into place (0.18 s)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))
local Rarity = require(Shared:WaitForChild("Rarity"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Anim = require(Client:WaitForChild("Util"):WaitForChild("Anim"))
local Sfx = require(Client:WaitForChild("Util"):WaitForChild("Sfx"))

local RGB = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)
local T = Ui.Theme

local Kit = {}

Kit.Font = { Display = Enum.Font.FredokaOne, Bold = Enum.Font.GothamBold, Body = Enum.Font.GothamMedium }
Kit.TextSize = { Title = 24, Heading = 18, Body = 14, Caption = 13 }
Kit.Radius = { Small = 8, Medium = 12, Large = 20 }
Kit.Space = { 4, 8, 12, 16, 24 }
Kit.Ink = {
    Caption = RGB(186, 194, 211), -- secondary text, AA contrast on Card at 13 px
    Outline = RGB(8, 10, 18),
    Gold = RGB(255, 205, 60),
}

local RARITY_FALLBACK = { Id = "Common", Color = RGB(170, 178, 194), Color2 = RGB(110, 118, 136) }
function Kit.rarity(id)
    return Rarity.byId[id or "Common"] or RARITY_FALLBACK
end

-- Rarity of something by how good it is (0..1): cars by speed, pets by tier and so on.
local LADDER = { "Common", "Rare", "UltraRare", "Legendary", "Mythic" }
function Kit.rarityFor(fraction)
    return LADDER[math.clamp(math.floor(fraction * #LADDER) + 1, 1, #LADDER)]
end

-- Bright theme -----------------------------------------------------------------------------
-- The shops (Store, Upgrades, Cars, Daily, Starter Pack, Rebirth, Tasks, property tablet) are
-- bright, chunky and outlined: saturated cards with a thick dark outline, white display text
-- with a dark stroke, green price buttons. The HUD keeps the dark family at the end of this
-- file (Kit.surface / Kit.navButton / Kit.badge / Kit.closeButton / Kit.display).

local INK = RGB(20, 22, 46)
local B = {
    Ink = INK,
    -- deeper, richer values than the first bright pass (less glare); the green of the price
    -- buttons stays bright: it is the call to action
    Body = RGB(38, 88, 196), BodyDeep = RGB(20, 44, 128),
    Panel = RGB(188, 208, 246), PanelSoft = RGB(142, 170, 228), PanelInk = RGB(22, 30, 64), PanelSub = RGB(58, 72, 116),
    Text = WHITE, Soft = RGB(226, 238, 255),
    Green = RGB(74, 214, 62), GreenDeep = RGB(20, 122, 40),
    Red = RGB(214, 42, 58), RedDeep = RGB(128, 16, 30),
    Orange = RGB(232, 112, 16), Yellow = RGB(244, 190, 30), Gold = RGB(236, 160, 14),
    Lime = RGB(34, 168, 84), Pink = RGB(204, 46, 168), Cyan = RGB(14, 148, 190),
    Purple = RGB(122, 66, 224), Blue = RGB(44, 98, 226), Grey = RGB(104, 114, 142),
}
Kit.Bright = B
Kit.CardColors = { B.Orange, B.Lime, B.Pink, B.Cyan, B.Red, B.Gold, B.Purple, B.Blue }

-- Any colour as a card colour: saturated and bright (greys become a teal).
function Kit.vivid(color)
    local h, sat, v = color:ToHSV()
    if sat < 0.18 then
        return RGB(20, 146, 168)
    end
    -- deep and rich; yellows and oranges keep more value (dark yellow reads as mud)
    local warm = math.clamp(1 - math.abs(h - 0.12) / 0.09, 0, 1)
    -- greens look brighter than their value says
    local green = math.clamp(1 - math.abs(h - 0.36) / 0.12, 0, 1)
    local top = 0.78 + 0.14 * warm - 0.1 * green
    return Color3.fromHSV(h, math.clamp(sat, 0.78, 0.94), math.clamp(v, top - 0.12, top))
end

-- The thick dark outline of windows, cards and buttons.
function Kit.ink(object, thickness, color)
    local stroke = Ui.stroke(object, color or INK, thickness or 3)
    stroke.Name = "Ink"
    return stroke
end

-- The dark stroke around white text.
function Kit.textInk(label, thickness)
    local stroke = label:FindFirstChild("TextInk")
    if not stroke then
        stroke = Ui.new("UIStroke", { Name = "TextInk", Color = INK, LineJoinMode = Enum.LineJoinMode.Round, Parent = label })
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    end
    stroke.Thickness = thickness or 2
    return stroke
end

local function applyProps(object, props)
    for key, value in props or {} do
        if type(value) == "table" then
            Locale.bind(object, key, value)
        else
            object[key] = value
        end
    end
end

-- Display text of the shops: white, chunky, dark stroke.
function Kit.title(parent, text, size, props)
    size = size or Kit.TextSize.Title
    local label = Ui.text(parent, text, size, {
        Font = Kit.Font.Display,
        TextColor3 = WHITE,
        TextWrapped = false,
        Size = UDim2.new(1, 0, 0, size + 8),
    })
    Kit.textInk(label, if size >= 28 then 3 elseif size >= 17 then 2 else 1.5)
    applyProps(label, props)
    return label
end

-- Body copy on a coloured card: bold white with a thin dark stroke.
function Kit.note(parent, text, size, props)
    local label = Ui.text(parent, text, size or 15, { Font = Kit.Font.Bold, TextColor3 = WHITE })
    Kit.textInk(label, 1.2).Transparency = 0.15
    applyProps(label, props)
    return label
end

-- Saturated fill with a lighter top. Kit.fill(frame, color) again recolours it.
function Kit.fill(frame, color, flat)
    local gradient = frame:FindFirstChild("Fill")
    if not gradient then
        gradient = Ui.new("UIGradient", { Name = "Fill", Rotation = 90, Parent = frame })
    end
    frame.BackgroundColor3 = WHITE
    gradient.Color = ColorSequence.new({
        ColorSequenceKeypoint.new(0, color:Lerp(WHITE, if flat then 0.08 else 0.2)),
        ColorSequenceKeypoint.new(0.5, color),
        ColorSequenceKeypoint.new(1, color:Lerp(BLACK, if flat then 0.1 else 0.22)),
    })
    return gradient
end

-- Glossy two-tone fill of chunky buttons (lighter top half). On a text object the text gets
-- the same soft shade, which suits the look.
local GLOSS = ColorSequence.new({
    ColorSequenceKeypoint.new(0, WHITE),
    ColorSequenceKeypoint.new(0.5, WHITE),
    ColorSequenceKeypoint.new(0.51, RGB(214, 214, 214)),
    ColorSequenceKeypoint.new(1, RGB(200, 200, 200)),
})

-- A border on a text object is drawn by a child frame, so the object's own UIStroke can be
-- the text stroke.
local function edge(object, radius, color, thickness, pad)
    pad = pad or 0 -- the object's own horizontal UIPadding: the border goes around all of it
    local frame = Ui.new("Frame", { Name = "Edge", BackgroundTransparency = 1, Position = UDim2.fromOffset(-pad, 0), Size = UDim2.new(1, pad * 2, 1, 0), Parent = object })
    Ui.corner(frame, radius)
    local stroke = Ui.stroke(frame, color, thickness or 3)
    stroke.Name = "PriceStroke"
    return stroke
end

-- Idle motion runs only while the object's ScreenGui is shown (TweenService, no loop).
local function whileShown(object, tween)
    local connection
    local function sync()
        local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
        if gui and gui.Enabled and Anim.enabled() then
            tween:Play()
        else
            tween:Cancel()
        end
    end
    task.defer(function()
        local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
        if gui then
            connection = gui:GetPropertyChangedSignal("Enabled"):Connect(sync)
        end
        sync()
    end)
    object.Destroying:Connect(function()
        tween:Cancel()
        if connection then
            connection:Disconnect()
        end
    end)
end

-- Gentle pulse of a featured offer's art / ribbon (not for buttons or cards: they have their
-- own press scale).
function Kit.pulse(object, amount, period)
    local scale = Ui.new("UIScale", { Name = "Pulse", Parent = object })
    whileShown(object, TweenService:Create(scale, TweenInfo.new(period or 0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { Scale = 1 + (amount or 0.05) }))
    return scale
end

function Kit.spin(object, seconds)
    whileShown(object, TweenService:Create(object, TweenInfo.new(seconds or 28, Enum.EasingStyle.Linear, Enum.EasingDirection.InOut, -1), { Rotation = object.Rotation + 360 }))
end

-- Soft rays behind item art. props: Size, Position, Color, Strength (0..1), Rays, Spin.
function Kit.sunburst(parent, props)
    props = props or {}
    local holder = Ui.new("Frame", {
        Name = "Sunburst",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = props.Position or UDim2.fromScale(0.5, 0.5),
        Size = props.Size or UDim2.fromScale(1.5, 1.5),
        SizeConstraint = props.SizeConstraint or Enum.SizeConstraint.RelativeXX,
        BackgroundTransparency = 1,
        ZIndex = props.ZIndex or 0,
    })
    local see = 1 - (props.Strength or 0.2)
    local fade = NumberSequence.new({
        NumberSequenceKeypoint.new(0, 1),
        NumberSequenceKeypoint.new(0.3, see),
        NumberSequenceKeypoint.new(0.7, see),
        NumberSequenceKeypoint.new(1, 1),
    })
    local rays = props.Rays or 7
    for index = 1, rays do
        local ray = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(0.105, 1),
            BackgroundColor3 = props.Color or WHITE,
            BorderSizePixel = 0,
            Rotation = (index - 1) * 180 / rays,
            Parent = holder,
        })
        Ui.new("UIGradient", { Rotation = 90, Transparency = fade, Parent = ray })
    end
    holder.Parent = parent
    if props.Spin then
        Kit.spin(holder, props.Spin)
    end
    return holder
end

-- Lively background: a dot pattern (one text label) and two diagonal sheen stripes.
local DOTS
function Kit.pattern(parent, props)
    props = props or {}
    if not DOTS then
        local rows = {}
        for row = 1, 26 do
            rows[row] = (if row % 2 == 0 then "   " else "") .. string.rep("\u{2022}     ", 34)
        end
        DOTS = table.concat(rows, "\n")
    end
    local holder = Ui.new("Frame", {
        Name = "Pattern",
        BackgroundTransparency = 1,
        Position = UDim2.fromOffset(6, 6),
        Size = UDim2.new(1, -12, 1, -12),
        ClipsDescendants = true,
        ZIndex = props.ZIndex or 0,
        Parent = parent,
    })
    if props.Dots ~= false then
        Ui.new("TextLabel", {
            Name = "Dots",
            BackgroundTransparency = 1,
            Size = UDim2.fromScale(1, 1),
            Font = Enum.Font.GothamBold,
            Text = DOTS,
            TextSize = 22,
            LineHeight = 1.25,
            TextColor3 = props.Color or WHITE,
            TextTransparency = props.Transparency or 0.88,
            TextXAlignment = Enum.TextXAlignment.Left,
            TextYAlignment = Enum.TextYAlignment.Top,
            TextWrapped = false,
            Parent = holder,
        })
    end
    if props.Sheen ~= false then
        for index, spec in { { 0.3, 0.09 }, { 0.42, 0.035 } } do
            Ui.new("Frame", {
                Name = "Sheen" .. index,
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(spec[1], 0.5),
                Size = UDim2.new(spec[2], 0, 2.4, 0),
                BackgroundColor3 = WHITE,
                BackgroundTransparency = 0.9,
                BorderSizePixel = 0,
                Rotation = 24,
                Parent = holder,
            })
        end
    end
    return holder
end

-- White information panel with dark text (level bars, notes). Returns frame, stroke.
function Kit.panel(parent, props)
    local frame = Ui.new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0 })
    Ui.corner(frame, 16)
    Ui.new("UIGradient", { Name = "Fill", Rotation = 90, Color = ColorSequence.new(B.Panel, B.PanelSoft), Parent = frame })
    local stroke = Kit.ink(frame, 3)
    applyProps(frame, props)
    frame.Parent = parent
    return frame, stroke
end

-- Shrink text to its box, but never below `min` (a too long text then fails TextFits).
function Kit.fitText(label, min)
    Ui.new("UITextSizeConstraint", { MaxTextSize = label.TextSize, MinTextSize = math.min(min or 12, label.TextSize), Parent = label })
    label.TextScaled = true
    return label
end

-- Chunky progress bar with the dark outline. Returns bar, fill.
function Kit.meter(parent, fraction, color, props)
    local bar = Ui.new("Frame", { Name = "Meter", BackgroundColor3 = INK, BackgroundTransparency = 0.45, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 14) })
    Ui.corner(bar, 7)
    Ui.stroke(bar, INK, 2.5)
    local fill = Ui.new("Frame", { Name = "Fill", Size = UDim2.fromScale(math.clamp(fraction or 0, 0, 1), 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = bar })
    Ui.corner(fill, 7)
    color = color or B.Yellow
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(WHITE, 0.5), color), Parent = fill })
    applyProps(bar, props)
    bar.Parent = parent
    return bar, fill
end

-- Chunky button: glossy colour, darker outline, white display text with a dark stroke.
-- The text stays on the TextButton itself. Kit.chunkyColor(button, color) recolours it.
function Kit.chunkyColor(button, color, textColor)
    button.BackgroundColor3 = color
    local edgeFrame = button:FindFirstChild("Edge")
    local stroke = edgeFrame and edgeFrame:FindFirstChild("PriceStroke")
    if stroke then
        stroke.Color = color:Lerp(BLACK, 0.5)
    end
    button.TextColor3 = textColor or WHITE
    local textStroke = button:FindFirstChild("TextInk")
    if textStroke then
        textStroke.Enabled = textColor == nil
    end
end

function Kit.chunky(parent, text, color, onClick, props)
    local size = (props and props.TextSize) or 20
    local button = Ui.new("TextButton", {
        BackgroundColor3 = color or B.Green,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Kit.Font.Display,
        Text = text or "",
        TextSize = size,
        TextColor3 = WHITE,
        Size = UDim2.new(1, 0, 0, 48),
    })
    Ui.corner(button, 12)
    Ui.new("UIGradient", { Name = "Gloss", Rotation = 90, Color = GLOSS, Parent = button })
    Kit.textInk(button, 2)
    edge(button, 12, (color or B.Green):Lerp(BLACK, 0.5), 3, 10)
    Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), Parent = button })
    Ui.new("UITextSizeConstraint", { MaxTextSize = size, MinTextSize = 12, Parent = button })
    button.TextScaled = true
    applyProps(button, props)
    button.MouseEnter:Connect(function()
        button.Gloss.Offset = Vector2.new(0, 0.08)
    end)
    button.MouseLeave:Connect(function()
        button.Gloss.Offset = Vector2.new(0, 0)
    end)
    Anim.press(button, "Click")
    button.Parent = parent
    if onClick then
        button.Activated:Connect(onClick)
    end
    return button
end

-- The red "X" of every shop window.
function Kit.closeX(parent, onClick, props)
    local button = Kit.chunky(parent, "X", B.Red, onClick, { Name = "Close", Size = UDim2.fromOffset(48, 48), TextSize = 26 })
    button:FindFirstChildOfClass("UIPadding"):Destroy()
    button.Edge.Position = UDim2.new()
    button.Edge.Size = UDim2.fromScale(1, 1)
    button.Edge.PriceStroke.Color = INK
    applyProps(button, props)
    return button
end

-- Tilted tag: "BEST VALUE", "LIMITED", "-20 %". Returns frame, label.
function Kit.ribbon(parent, text, color, props)
    local tag = Ui.new("Frame", {
        Name = "Ribbon",
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(0, 26),
        AutomaticSize = Enum.AutomaticSize.X,
        Rotation = 5,
        ZIndex = 4,
    })
    Ui.corner(tag, 8)
    Kit.fill(tag, color or B.Red)
    Kit.ink(tag, 2.5)
    local label = Kit.title(tag, text, 14, { Name = "Text", Size = UDim2.fromOffset(0, 26), AutomaticSize = Enum.AutomaticSize.X, ZIndex = 4 })
    Ui.padding(label, 0, 10)
    applyProps(tag, props)
    tag.Parent = parent
    return tag, label
end

-- "- LIMITED TIME -" between groups of cards. text: string or token.
function Kit.divider(parent, text, props)
    local label = Kit.title(parent, Locale.format("\u{2013}  {t}  \u{2013}", { t = text }), 20, {
        Name = "Divider",
        Size = UDim2.new(1, 0, 0, 30),
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    applyProps(label, props)
    return label
end

-- Text ---------------------------------------------------------------------------------

function Kit.display(parent, text, size, props)
    local label = Ui.text(parent, text, size or Kit.TextSize.Title, {
        Font = Kit.Font.Display,
        TextWrapped = false,
        Size = UDim2.new(1, 0, 0, (size or Kit.TextSize.Title) + 8),
    })
    if (size or Kit.TextSize.Title) >= 22 then
        local stroke = Ui.new("UIStroke", { Name = "Outline", Color = Kit.Ink.Outline, Thickness = 1.5, Transparency = 0.25, Parent = label })
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
    end
    for key, value in props or {} do
        if type(value) == "table" then
            Locale.bind(label, key, value)
        else
            label[key] = value
        end
    end
    return label
end

function Kit.caption(parent, text, props)
    local label = Ui.text(parent, text, 15, {
        Font = Kit.Font.Bold,
        TextColor3 = B.Soft,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })
    for key, value in props or {} do
        label[key] = value
    end
    return label
end

-- Tabs ---------------------------------------------------------------------------------
--[[
    spec = { Ids = { "A", "B" }, Text = function(id) -> string or token, Accent = Color3?,
             OnSelect = function(id), Order = LayoutOrder?, Width = fixed px per tab? }
    Buttons are named "Tab_<Id>".
]]
function Kit.tabs(parent, spec)
    local colors = spec.Colors or Kit.CardColors
    local bar = Ui.new("ScrollingFrame", {
        Name = "Tabs",
        BackgroundTransparency = 1,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 60),
        CanvasSize = UDim2.new(),
        AutomaticCanvasSize = Enum.AutomaticSize.X,
        ScrollingDirection = Enum.ScrollingDirection.X,
        ScrollBarThickness = 0,
        LayoutOrder = spec.Order or 0,
        Parent = parent,
    })
    Ui.new("UIPadding", { PaddingTop = UDim.new(0, 7), PaddingBottom = UDim.new(0, 5), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 10), Parent = bar })
    Ui.list(bar, 9, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center

    local api = { Frame = bar, Buttons = {}, Current = nil }
    local tabColor, strokes = {}, {}
    local function paint(id, hover)
        local button = api.Buttons[id]
        local active = api.Current == id
        local color = tabColor[id]
        button.BackgroundColor3 = if active then color elseif hover then color:Lerp(INK, 0.3) else color:Lerp(INK, 0.48)
        button.TextColor3 = if active then WHITE else RGB(222, 232, 248)
        strokes[id].Color = if active then WHITE else INK
        button:SetAttribute("Selected", active)
    end
    function api.select(id, silent)
        if not api.Buttons[id] then
            return
        end
        api.Current = id
        for tabId in api.Buttons do
            paint(tabId)
        end
        if not silent and spec.OnSelect then
            spec.OnSelect(id)
        end
    end
    function api.setBadge(id, on)
        local button = api.Buttons[id]
        if button then
            button.Dot.Visible = on == true
        end
    end
    for index, id in spec.Ids do
        tabColor[id] = (spec.Color and spec.Color(id)) or colors[(index - 1) % #colors + 1]
        local button = Ui.new("TextButton", {
            Name = "Tab_" .. id,
            BackgroundColor3 = tabColor[id],
            BorderSizePixel = 0,
            AutoButtonColor = false,
            Font = Kit.Font.Display,
            Text = spec.Text(id),
            TextSize = 17,
            TextColor3 = WHITE,
            Size = if spec.Width then UDim2.fromOffset(spec.Width, 48) else UDim2.fromOffset(0, 48),
            AutomaticSize = if spec.Width then Enum.AutomaticSize.None else Enum.AutomaticSize.X,
            LayoutOrder = index,
            Parent = bar,
        })
        Ui.corner(button, 12)
        Ui.new("UIGradient", { Name = "Gloss", Rotation = 90, Color = GLOSS, Parent = button })
        Kit.textInk(button, 2)
        if not spec.Width then
            Ui.padding(button, 0, 16)
        end
        strokes[id] = edge(button, 12, INK, 3, if spec.Width then 0 else 16)
        local dot = Ui.new("TextLabel", {
            Name = "Dot",
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, if spec.Width then 5 else 21, 0, -6),
            Size = UDim2.fromOffset(20, 20),
            BackgroundColor3 = B.Red,
            Font = Enum.Font.GothamBlack,
            Text = "!",
            TextSize = 13,
            TextColor3 = WHITE,
            Visible = false,
            ZIndex = 3,
            Parent = button,
        })
        Ui.corner(dot, 10)
        Ui.stroke(dot, INK, 2)
        button.MouseEnter:Connect(function()
            paint(id, true)
        end)
        button.MouseLeave:Connect(function()
            paint(id, false)
        end)
        button.Activated:Connect(function()
            api.select(id)
        end)
        api.Buttons[id] = button
        paint(id)
    end
    return api
end

-- Tab content slides up into place.
function Kit.slideIn(page)
    local padding = page:FindFirstChild("SlidePad")
    if not padding then
        padding = Ui.new("UIPadding", { Name = "SlidePad", Parent = page })
    end
    padding.PaddingTop = UDim.new(0, 14)
    Anim.tween(padding, 0.18, { PaddingTop = UDim.new(0, 0) }, Enum.EasingStyle.Quad)
end

-- Cards and small parts --------------------------------------------------------------------

-- Item card: saturated colour with a lighter top and the thick dark outline.
-- Returns frame, stroke. Kit.fill(frame, color) recolours it; the stroke may be recoloured.
function Kit.brightCard(parent, color, props)
    local frame = Ui.new("Frame", { BackgroundColor3 = WHITE, BorderSizePixel = 0, ClipsDescendants = true })
    Ui.corner(frame, 16)
    Kit.fill(frame, Kit.vivid(color or B.Blue))
    local stroke = Kit.ink(frame, 3)
    stroke.Name = "CardStroke"
    applyProps(frame, props)
    frame.Parent = parent
    return frame, stroke
end
Kit.card = Kit.brightCard

-- The one icon box: a light tile in the card's colour with a dark outline.
function Kit.iconFrame(parent, icon, size, color, props)
    size = size or 50
    color = Kit.vivid(color or B.Blue)
    local frame = Ui.new("Frame", {
        Name = "Icon",
        Size = UDim2.fromOffset(size, size),
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
    })
    Ui.corner(frame, math.floor(size * 0.28))
    Ui.new("UIGradient", { Name = "Fill", Rotation = 90, Color = ColorSequence.new(color:Lerp(WHITE, 0.82), color:Lerp(WHITE, 0.42)), Parent = frame })
    Kit.ink(frame, 2.5)
    local glyph = Ui.text(frame, icon, math.floor(size * 0.56), {
        Name = "Glyph",
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    applyProps(frame, props)
    frame.Parent = parent
    return frame, glyph
end

function Kit.rarityTag(parent, rarityId, props)
    local tier = Kit.rarity(rarityId)
    local tag = Ui.new("Frame", {
        Name = "Rarity",
        BackgroundColor3 = WHITE,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(0, 24),
        AutomaticSize = Enum.AutomaticSize.X,
    })
    Ui.corner(tag, 8)
    local label = Kit.title(tag, Locale.token("rarity." .. tier.Id), 13, { Name = "Name", Size = UDim2.fromOffset(0, 24), AutomaticSize = Enum.AutomaticSize.X })
    Ui.padding(label, 0, 9)
    Kit.fill(tag, Kit.vivid(tier.Color):Lerp(BLACK, 0.12))
    Kit.ink(tag, 2.5)
    applyProps(tag, props)
    tag.Parent = parent
    return tag
end

local PILLS = {
    cash = { Bg = RGB(14, 54, 36), Fg = RGB(110, 240, 160), Badge = RGB(40, 200, 110), BadgeFg = RGB(6, 34, 18), Glyph = "$" },
    robux = { Bg = RGB(64, 48, 8), Fg = RGB(255, 220, 120), Badge = RGB(255, 200, 70), BadgeFg = RGB(70, 45, 0), Glyph = "R$" },
    level = { Bg = RGB(34, 28, 70), Fg = RGB(196, 180, 255), Badge = RGB(130, 100, 255), BadgeFg = WHITE, Glyph = "\u{2B50}" },
    info = { Bg = RGB(26, 32, 46), Fg = RGB(206, 212, 226), Badge = RGB(60, 70, 96), BadgeFg = WHITE, Glyph = "i" },
}

-- Currency / info pill: a round badge and a value. Returns pill, valueLabel.
function Kit.pill(parent, kind, text, props)
    local look = PILLS[kind] or PILLS.info
    local pill = Ui.new("Frame", {
        Name = "Pill",
        BackgroundColor3 = look.Bg,
        BorderSizePixel = 0,
        Size = UDim2.fromOffset(0, 28),
        AutomaticSize = Enum.AutomaticSize.X,
    })
    Ui.corner(pill, 14)
    Ui.stroke(pill, look.Fg:Lerp(look.Bg, 0.6), 1.5)
    Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 3), PaddingRight = UDim.new(0, 12), Parent = pill })
    Ui.list(pill, 6, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center
    local badge = Ui.new("TextLabel", {
        Name = "Badge",
        Size = UDim2.fromOffset(22, 22),
        BackgroundColor3 = look.Badge,
        Font = Enum.Font.GothamBlack,
        Text = (props and props.Glyph) or look.Glyph,
        TextSize = if #look.Glyph > 1 then 10 else 14,
        TextColor3 = look.BadgeFg,
        LayoutOrder = 1,
        Parent = pill,
    })
    Ui.corner(badge, 11)
    local value = Ui.text(pill, text, 14, {
        Name = "Value",
        Font = Kit.Font.Display,
        TextColor3 = look.Fg,
        Size = UDim2.fromOffset(0, 22),
        AutomaticSize = Enum.AutomaticSize.X,
        TextWrapped = false,
        LayoutOrder = 2,
    })
    for key, item in props or {} do
        if key ~= "Glyph" then
            pill[key] = item
        end
    end
    pill.Parent = parent
    return pill, value
end

-- "Top speed ........ 82" over a chunky bar (on a coloured card). Returns row, fill, valueLabel.
function Kit.statBar(parent, label, value, fraction, color, props)
    color = Kit.vivid(color or B.Green)
    local row = Ui.new("Frame", { Name = "Stat", BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 36) })
    Ui.fit(Kit.note(row, label, 14, {
        Name = "Label",
        Size = UDim2.new(0.62, 0, 0, 18),
        TextWrapped = false,
    }))
    local valueLabel = Kit.title(row, value, 16, {
        Name = "Value",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.38, 0, 0, 18),
        TextXAlignment = Enum.TextXAlignment.Right,
    })
    local back = Ui.new("Frame", { Position = UDim2.new(0, 0, 1, -13), Size = UDim2.new(1, 0, 0, 11), BackgroundColor3 = INK, BackgroundTransparency = 0.35, BorderSizePixel = 0, Parent = row })
    Ui.corner(back, 6)
    Ui.stroke(back, INK, 2)
    local fill = Ui.new("Frame", { Name = "Fill", Size = UDim2.fromScale(math.clamp(fraction or 0, 0, 1), 1), BackgroundColor3 = WHITE, BorderSizePixel = 0, Parent = back })
    Ui.corner(fill, 6)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(color:Lerp(WHITE, 0.45), color), Parent = fill })
    applyProps(row, props)
    row.Parent = parent
    return row, fill, valueLabel
end

-- Price button ---------------------------------------------------------------------------
-- Chunky and glossy; the text stays on the TextButton itself. A button that can be bought
-- right now ("buy") carries the attribute TutorialBuy = true: the tutorial's spotlight finds
-- buy buttons that way.

local PRICE = {
    buy = { Bg = RGB(74, 214, 62) },
    need = { Bg = RGB(104, 122, 160), Text = RGB(236, 240, 250) },
    locked = { Bg = RGB(92, 98, 122), Text = RGB(218, 222, 234) },
    use = { Bg = RGB(52, 138, 255) },
    equipped = { Bg = WHITE, Plain = RGB(22, 150, 58), Stroke = RGB(22, 150, 58) },
    premium = { Bg = RGB(255, 186, 26) },
    maxed = { Bg = RGB(150, 92, 250) },
}
Kit.PriceStates = PRICE

function Kit.priceButton(parent, onClick, props)
    local button = Kit.chunky(nil, "", PRICE.need.Bg, nil, props)
    -- how far the money reaches towards the price ("need" state)
    local need = Ui.new("Frame", { Name = "Need", AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, -5), Size = UDim2.new(1, -4, 0, 5), BackgroundColor3 = INK, BackgroundTransparency = 0.3, BorderSizePixel = 0, Visible = false, Parent = button })
    Ui.corner(need, 3)
    local fill = Ui.new("Frame", { Name = "Fill", Size = UDim2.fromScale(0, 1), BackgroundColor3 = B.Yellow, BorderSizePixel = 0, Parent = need })
    Ui.corner(fill, 3)
    button.Parent = parent
    if onClick then
        button.Activated:Connect(onClick)
    end
    return button
end

-- state: buy / need / locked / use / equipped / premium / maxed. fraction: money / price (need).
function Kit.setPrice(button, state, text, fraction)
    local look = PRICE[state] or PRICE.need
    button.Text = text
    Kit.chunkyColor(button, look.Bg, look.Plain)
    if look.Text then
        button.TextColor3 = look.Text
    end
    local edgeFrame = button:FindFirstChild("Edge")
    if look.Stroke and edgeFrame then
        edgeFrame.PriceStroke.Color = look.Stroke
    end
    button:SetAttribute("PriceState", state)
    button:SetAttribute("TutorialBuy", if state == "buy" then true else nil)
    local need = button:FindFirstChild("Need")
    if need then
        need.Visible = state == "need" and fraction ~= nil
        if fraction then
            need.Fill.Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
        end
    end
end

-- Drawn icons ------------------------------------------------------------------------------
-- Original cartoon icons made of UI shapes (no image assets). Each shape is
-- { x, y, w, h, color, radius (0..0.5 of the short side), rotation, flags } on a 100 x 100
-- board; flags: "plain" = no outline, "ring" = outline only; { Text = ..., x, y, w, h, color }.
local G1, G2, G3 = RGB(96, 214, 90), RGB(40, 160, 70), RGB(196, 246, 176)
local GOLD, GOLD2, GOLD3 = RGB(255, 196, 40), RGB(255, 226, 120), RGB(176, 108, 0)
local RED, BLUE, SKY, ORANGE = RGB(240, 70, 80), RGB(62, 132, 255), RGB(196, 236, 255), RGB(255, 138, 30)
local WOOD, STEEL, TYRE, PAPER = RGB(196, 124, 62), RGB(160, 170, 194), RGB(44, 48, 66), RGB(255, 246, 214)
local ICONS = {
    cash = {
        { 16, 22, 72, 42, G2, 0.12, -14 }, { 10, 36, 80, 44, G1, 0.12, -5 },
        { 36, 44, 28, 28, G3, 0.5, 0 }, { Text = "$", 36, 44, 28, 28, G2 },
    },
    coin = {
        { 10, 10, 80, 80, GOLD, 0.5 }, { 22, 22, 56, 56, GOLD2, 0.5 }, { Text = "$", 22, 22, 56, 56, GOLD3 },
    },
    bag = {
        { 33, 8, 34, 40, INK, 0.5, 0, "ring" }, { 16, 34, 68, 56, ORANGE, 0.16 },
        { 34, 48, 32, 32, WHITE, 0.5 }, { Text = "$", 34, 48, 32, 32, G2 },
    },
    gift = {
        { 28, 10, 24, 24, GOLD, 0.5 }, { 48, 10, 24, 24, GOLD, 0.5 }, { 16, 46, 68, 44, RED, 0.1 },
        { 10, 30, 80, 22, RGB(255, 116, 122), 0.14 }, { 43, 31, 14, 58, GOLD, 0, 0, "plain" }, { 41, 20, 18, 16, GOLD2, 0.4 },
    },
    crown = {
        { 12, 28, 26, 26, GOLD, 0.12, 45 }, { 37, 16, 26, 26, GOLD, 0.12, 45 }, { 62, 28, 26, 26, GOLD, 0.12, 45 },
        { 14, 42, 72, 38, GOLD, 0.1 }, { 14, 64, 72, 16, ORANGE, 0.14 },
        { 43, 46, 14, 14, RED, 0.5 }, { 24, 49, 10, 10, RGB(60, 200, 240), 0.5 }, { 66, 49, 10, 10, RGB(60, 200, 240), 0.5 },
    },
    arrow = {
        { 8, 8, 84, 84, G1, 0.5 }, { 43, 34, 14, 42, WHITE, 0.3 },
        { 21, 32, 36, 14, WHITE, 0.45, -45 }, { 43, 32, 36, 14, WHITE, 0.45, 45 }, { 45, 32, 10, 40, WHITE, 0.3, 0, "plain" },
    },
    car = {
        { 42, 14, 16, 12, GOLD, 0.3 }, { 26, 24, 48, 32, BLUE, 0.25 }, { 32, 30, 16, 15, SKY, 0.2 }, { 52, 30, 16, 15, SKY, 0.2 },
        { 6, 46, 88, 30, BLUE, 0.3 }, { 9, 57, 82, 7, WHITE, 0, 0, "plain" }, { 84, 50, 8, 9, GOLD2, 0.4 },
        { 15, 62, 26, 26, TYRE, 0.5 }, { 59, 62, 26, 26, TYRE, 0.5 }, { 23, 70, 10, 10, STEEL, 0.5, 0, "plain" }, { 67, 70, 10, 10, STEEL, 0.5, 0, "plain" },
    },
    ticket = {
        { 22, 10, 56, 80, PAPER, 0.08 }, { 22, 10, 56, 20, RED, 0.08 },
        { 30, 38, 40, 6, STEEL, 0.5, 0, "plain" }, { 30, 50, 40, 6, STEEL, 0.5, 0, "plain" }, { 30, 62, 22, 6, STEEL, 0.5, 0, "plain" },
        { 54, 60, 22, 22, G1, 0.5 },
    },
    cone = {
        { 40, 10, 20, 26, ORANGE, 0.3 }, { 33, 32, 34, 24, WHITE, 0.15 }, { 26, 52, 48, 26, ORANGE, 0.15 }, { 10, 74, 80, 16, ORANGE, 0.35 },
    },
    shield = {
        { 28, 40, 44, 44, BLUE, 0.14, 45 }, { 16, 10, 68, 48, BLUE, 0.22 }, { 30, 40, 40, 30, BLUE, 0, 0, "plain" },
        { Text = "P", 16, 12, 68, 62, WHITE, true },
    },
    seal = {
        { 16, 16, 68, 68, GOLD, 0.1 }, { 16, 16, 68, 68, GOLD, 0.1, 45 }, { 24, 24, 52, 52, GOLD2, 0.5 },
    },
    clover = {
        { 46, 62, 9, 30, G2, 0.4, 18 }, { 20, 14, 34, 34, G1, 0.5 }, { 46, 14, 34, 34, G1, 0.5 },
        { 20, 40, 34, 34, G1, 0.5 }, { 46, 40, 34, 34, G1, 0.5 }, { 40, 34, 20, 20, G3, 0.5, 0, "plain" },
    },
    paw = {
        { 10, 36, 22, 24, RGB(255, 170, 96), 0.5 }, { 29, 14, 21, 26, RGB(255, 170, 96), 0.5 }, { 51, 14, 21, 26, RGB(255, 170, 96), 0.5 },
        { 69, 36, 22, 24, RGB(255, 170, 96), 0.5 }, { 26, 46, 48, 40, RGB(255, 140, 60), 0.45 },
    },
    hammer = {
        { 44, 34, 12, 58, WOOD, 0.3 }, { 20, 12, 60, 28, STEEL, 0.2 }, { 20, 16, 14, 20, RGB(120, 130, 156), 0.2, 0, "plain" },
    },
    clipboard = {
        { 18, 14, 64, 78, WOOD, 0.1 }, { 26, 24, 48, 60, PAPER, 0.06 }, { 37, 7, 26, 16, STEEL, 0.3 },
        { 33, 36, 34, 6, G1, 0.5, 0, "plain" }, { 33, 50, 34, 6, STEEL, 0.5, 0, "plain" }, { 33, 64, 20, 6, STEEL, 0.5, 0, "plain" },
    },
    calendar = {
        { 14, 20, 72, 68, PAPER, 0.12 }, { 14, 20, 72, 24, RED, 0.12 }, { 28, 10, 9, 20, STEEL, 0.4 }, { 63, 10, 9, 20, STEEL, 0.4 },
        { 36, 50, 28, 28, G1, 0.5 },
    },
    bolt = {
        { 10, 10, 80, 80, RGB(150, 92, 250), 0.5 }, { 44, 18, 16, 38, GOLD, 0.2, 24 }, { 40, 44, 16, 38, GOLD, 0.2, 24 }, { 34, 42, 32, 12, GOLD, 0.3, 0, "plain" },
    },
}

-- Kit.icon(parent, "cash", 64, { Rotation = -8, ... }) -> frame (nil for an unknown id).
function Kit.icon(parent, id, size, props)
    local shapes = ICONS[id]
    if not shapes then
        return nil
    end
    size = size or 64
    local holder = Ui.new("Frame", { Name = "Art_" .. id, BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size) })
    local line = math.max(1.5, size * 0.04)
    for index, shape in shapes do
        local x, y, w, h, color = shape[1], shape[2], shape[3], shape[4], shape[5]
        if shape.Text then
            local label = Ui.new("TextLabel", {
                BackgroundTransparency = 1,
                Position = UDim2.fromScale(x / 100, y / 100),
                Size = UDim2.fromScale(w / 100, h / 100),
                Font = Kit.Font.Display,
                Text = shape.Text,
                TextColor3 = color,
                TextScaled = true,
                ZIndex = index,
                Parent = holder,
            })
            if shape[6] then
                Kit.textInk(label, line)
            end
            continue
        end
        local flag = shape[8]
        local part = Ui.new("Frame", {
            Position = UDim2.fromScale(x / 100, y / 100),
            Size = UDim2.fromScale(w / 100, h / 100),
            BackgroundColor3 = color,
            BackgroundTransparency = if flag == "ring" then 1 else 0,
            BorderSizePixel = 0,
            Rotation = shape[7] or 0,
            ZIndex = index,
            Parent = holder,
        })
        if (shape[6] or 0) > 0 then
            Ui.new("UICorner", { CornerRadius = UDim.new(shape[6], 0), Parent = part })
        end
        if flag == "ring" then
            Ui.stroke(part, color, line * 2)
        elseif flag ~= "plain" then
            Ui.stroke(part, INK, line)
        end
    end
    applyProps(holder, props)
    holder.Parent = parent
    return holder
end
Kit.Icons = ICONS

-- Item art on a card: soft rays, then the drawn icon `art` or the emoji `emoji`.
-- Returns holder (fills its parent; give Size / Position in props).
function Kit.art(parent, art, emoji, props)
    local holder = Ui.new("Frame", { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
    applyProps(holder, props)
    holder.Parent = parent
    Kit.sunburst(holder, { Size = UDim2.fromScale(1.7, 1.7), SizeConstraint = Enum.SizeConstraint.RelativeYY })
    local icon = art and Kit.icon(holder, art, 64, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromScale(0.82, 0.82),
        SizeConstraint = Enum.SizeConstraint.RelativeYY,
        Rotation = -6,
    })
    if not icon then
        local glyph = Ui.new("TextLabel", {
            Name = "Glyph",
            BackgroundTransparency = 1,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromScale(0.8, 0.8),
            Text = emoji or "",
            TextScaled = true,
            TextColor3 = WHITE,
            Font = Kit.Font.Display,
            Rotation = -6,
            Parent = holder,
        })
        if emoji and #emoji <= 3 then
            Kit.textInk(glyph, 2.5)
        end
    end
    return holder
end

-- Purchase feedback ------------------------------------------------------------------------

local SPARK_COLORS = { RGB(255, 214, 90), RGB(110, 240, 160), WHITE, RGB(120, 190, 255), RGB(255, 130, 190) }

-- Sparkles fly out of the middle of `object` (drawn in its ScreenGui, above everything).
function Kit.burst(object, count)
    local gui = object:FindFirstAncestorWhichIsA("LayerCollector")
    if not gui or not Anim.enabled() then
        return
    end
    local origin = object.AbsolutePosition + object.AbsoluteSize / 2
    local reach = math.clamp(math.max(object.AbsoluteSize.X, object.AbsoluteSize.Y) * 0.6, 70, 220)
    for index = 1, count or 14 do
        local angle = (index / (count or 14)) * math.pi * 2 + math.random() * 0.5
        local size = math.random(7, 13)
        local spark = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromOffset(origin.X, origin.Y),
            Size = UDim2.fromOffset(size, size),
            BackgroundColor3 = SPARK_COLORS[(index - 1) % #SPARK_COLORS + 1],
            BorderSizePixel = 0,
            Rotation = math.random(0, 90),
            ZIndex = 50,
            Parent = gui,
        })
        Ui.corner(spark, if index % 2 == 0 then size else 2)
        local distance = reach * (0.6 + math.random() * 0.5)
        local tween = TweenService:Create(spark, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
            Position = UDim2.fromOffset(origin.X + math.cos(angle) * distance, origin.Y + math.sin(angle) * distance + 24),
            BackgroundTransparency = 1,
            Rotation = spark.Rotation + 180,
            Size = UDim2.fromOffset(2, 2),
        })
        tween.Completed:Once(function()
            spark:Destroy()
        end)
        tween:Play()
    end
end

function Kit.success(card, quiet)
    if card then
        local scale = Anim.scaleOf(card)
        if Anim.enabled() then
            scale.Scale = 1.06
            Anim.tween(scale, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
        end
        Kit.burst(card)
    end
    if not quiet then
        Sfx.play("Cash")
    end
end

-- Scaled text ------------------------------------------------------------------------------

-- UITextSizeConstraint limits are screen pixels: a UIScale above them does not scale them, so
-- text made with Ui.fit (TextScaled + MaxTextSize) comes out too small in a window scaled up
-- to 1.2 and too big in one scaled down. Kit.textScale(root, scale) keeps every limit under
-- `root` at design size x scale, also for text added later. Call it when the scale changes.
function Kit.textScale(root, scale, floor)
    if root:GetAttribute("TextScale") == scale then
        return
    end
    -- floor (shop windows: 14): scaled-down text never goes below this many screen pixels
    -- (or its design size, if that is smaller); TextScaled still keeps it inside its box
    if floor then
        root:SetAttribute("TextFloor", floor)
    end
    local first = root:GetAttribute("TextScale") == nil
    root:SetAttribute("TextScale", scale)
    local function apply(constraint)
        local base = constraint:GetAttribute("BaseMax")
        if not base then
            base = constraint.MaxTextSize
            constraint:SetAttribute("BaseMax", base)
            constraint:SetAttribute("BaseMin", constraint.MinTextSize)
        end
        local max = math.max(1, math.floor(base * (root:GetAttribute("TextScale") or 1) + 0.5))
        local least = root:GetAttribute("TextFloor")
        if least then
            max = math.max(max, math.min(base, least))
        end
        constraint.MinTextSize = 1
        constraint.MaxTextSize = max
        constraint.MinTextSize = math.min(constraint:GetAttribute("BaseMin"), max)
    end
    for _, object in root:GetDescendants() do
        if object:IsA("UITextSizeConstraint") then
            apply(object)
        end
    end
    if first then
        root.DescendantAdded:Connect(function(object)
            if object:IsA("UITextSizeConstraint") then
                apply(object)
            end
        end)
    end
end

-- A popup scaled down to fit a phone shrinks its text with it. Kit.readable lets every small
-- fixed-size label under `root` grow back to 14 screen pixels where its box has the room
-- (TextScaled with a 14 px cap: it can never overflow). Call it after the scale is set;
-- pair it with Kit.textScale(root, 1) so the Ui.fit labels keep their design size too.
function Kit.readable(root, scale)
    if scale >= 0.95 then
        return
    end
    for _, object in root:GetDescendants() do
        if (object:IsA("TextLabel") or object:IsA("TextButton")) and not object.TextScaled and object.Text ~= ""
            and object.AutomaticSize == Enum.AutomaticSize.None and object.TextSize * scale < 14 and object.TextSize >= 11
            and not object:FindFirstChildOfClass("UITextSizeConstraint") then
            local limit = Ui.new("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = math.max(math.floor(object.TextSize * scale), 8), Parent = object })
            limit:SetAttribute("BaseMax", 14)
            limit:SetAttribute("BaseMin", limit.MinTextSize)
            object.TextScaled = true
        end
    end
end

-- Patrol car picture -------------------------------------------------------------------------

--[[
    A still 3/4 view of a patrol car in a ViewportFrame (ReplicatedStorage.Assets.CarPreviews,
    baked from CarBuilder + the tier's kit). Nothing turns, so it costs one render.
    Returns viewport, model (nil when the preview is missing: the caller shows an icon).
    Body panels keep their attribute Paint = "Main" / "Rim" for showing paint and rims.
]]
function Kit.carView(parent, carId, props)
    local assets = ReplicatedStorage:FindFirstChild("Assets")
    local previews = assets and assets:FindFirstChild("CarPreviews")
    local source = previews and previews:FindFirstChild(carId)
    if not source then
        return nil, nil
    end
    local viewport = Ui.new("ViewportFrame", {
        Name = "CarView",
        BackgroundTransparency = 1,
        Size = UDim2.fromScale(1, 1),
        Ambient = RGB(150, 156, 176),
        LightColor = RGB(255, 250, 240),
        LightDirection = Vector3.new(-0.6, -1, -0.5),
    })
    local model = source:Clone()
    model.Parent = viewport
    local camera = Instance.new("Camera")
    camera.FieldOfView = 28
    camera.Parent = viewport
    viewport.CurrentCamera = camera
    local cframe, size = model:GetBoundingBox()
    local distance = size.Magnitude * 1.2
    local offset = CFrame.Angles(0, math.rad(-38), 0) * CFrame.Angles(math.rad(13), 0, 0) * Vector3.new(0, 0, -distance)
    camera.CFrame = CFrame.lookAt(cframe.Position + offset, cframe.Position + Vector3.new(0, -0.9, 0))
    for key, value in props or {} do
        viewport[key] = value
    end
    viewport.Parent = parent
    return viewport, model
end

-- HUD family ---------------------------------------------------------------------------------
-- The always-on-screen pieces (HudController, TopBarController, notifications, the ticket
-- screen, the small popups) are built from these, so they read as the same product as the
-- shop windows.
--   Kit.surface(frame, tint, radius, strength)  dark surface with a soft top light in `tint`
--   Kit.badge(parent, props)                    the red "!" / count dot
--   Kit.navButton(parent, spec)                 square icon + label button (side bar, top bar)
--   Kit.closeButton(parent, onClick, props)     the one "X" button
--   Kit.hudScale(viewport)                      the HUD's scale for a screen size

local UserInputService = game:GetService("UserInputService")

Kit.CompactHeight = 500 -- phones in landscape: screens shorter than this get the compact HUD
Kit.PhoneTint = RGB(74, 120, 214) -- phones: the navy-blue HUD surface (buttons, pills)

-- One scale for everything that is always on screen (so the top bar and the side bar match).
function Kit.hudScale(viewport)
    if viewport.Y < Kit.CompactHeight then
        return 0.92
    end
    return math.clamp(math.min(viewport.Y / 760, viewport.X / 1180), 0.75, 1.1)
end

local function surfaceColors(tint, strength)
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, tint:Lerp(T.Card, strength)),
        ColorSequenceKeypoint.new(0.55, T.Card),
        ColorSequenceKeypoint.new(1, T.Card:Lerp(BLACK, 0.2)),
    })
end
Kit.surfaceColors = surfaceColors

-- Returns stroke, gradient. Not for a label / button that shows text itself (a gradient
-- tints the text too): put the text in a child label.
function Kit.surface(frame, tint, radius, strength)
    tint = tint or T.CardStroke
    frame.BackgroundColor3 = WHITE
    frame.BorderSizePixel = 0
    Ui.corner(frame, radius or 16)
    local gradient = Ui.new("UIGradient", { Name = "Surface", Rotation = 90, Color = surfaceColors(tint, strength or 0.8), Parent = frame })
    local stroke = Ui.stroke(frame, tint:Lerp(T.Card, 0.5), 2)
    stroke.Name = "SurfaceStroke"
    return stroke, gradient
end

function Kit.badge(parent, props)
    local dot = Ui.new("TextLabel", {
        Name = "Badge",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.new(1, 5, 0, -5),
        Size = UDim2.fromOffset(22, 22),
        BackgroundColor3 = RGB(255, 78, 96),
        Font = Enum.Font.GothamBlack,
        Text = "!",
        TextSize = 14,
        TextColor3 = WHITE,
        Visible = false,
        ZIndex = 4,
    })
    Ui.corner(dot, 11)
    Ui.stroke(dot, RGB(18, 20, 30), 2)
    for key, value in props or {} do
        dot[key] = value
    end
    dot.Parent = parent
    return dot
end

--[[
    spec = { Name, Icon, Text = token, Color, Size = px (64), Key = "H"?, Order?, OnClick }
    Returns { Button, Stroke, Icon, Label, Badge, Key, setOpen(bool), setBadge(on, text?),
              setCompact(bool, size?) }. Compact = icon only (phones: no tiny labels).
]]
function Kit.navButton(parent, spec)
    local color = spec.Color or T.Accent
    local size = spec.Size or 64
    local button = Ui.new("TextButton", {
        Name = spec.Name,
        Size = UDim2.fromOffset(size, size),
        BackgroundTransparency = 0.03,
        AutoButtonColor = false,
        Text = "",
        LayoutOrder = spec.Order or 0,
    })
    local stroke, gradient = Kit.surface(button, color, 18, 0.74)
    local icon = Ui.text(button, spec.Icon, math.floor(size * 0.46), {
        Name = "Icon",
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.4),
        Size = UDim2.fromScale(1, 0.6),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local label = Ui.text(button, spec.Text, 13, {
        Name = "Label",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -6),
        Size = UDim2.new(1, -8, 0, 16),
        Font = Kit.Font.Display,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
    })
    local labelLimit = Ui.new("UITextSizeConstraint", { MaxTextSize = 13, MinTextSize = 9, Parent = label })
    label.TextScaled = true
    local hasKey = spec.Key ~= nil and UserInputService.KeyboardEnabled
    local key = Ui.text(button, spec.Key or "", 11, {
        Name = "Key",
        Position = UDim2.fromOffset(7, 5),
        Size = UDim2.fromOffset(16, 13),
        Font = Kit.Font.Bold,
        TextColor3 = WHITE,
        TextTransparency = 0.5,
        TextWrapped = false,
        Visible = hasKey,
    })
    local badge = Kit.badge(button)

    local entry = { Button = button, Stroke = stroke, Icon = icon, Label = label, Badge = badge, Key = key, Open = false, Hover = false }
    local tint = color -- the surface colour: the button's own, or Kit.PhoneTint on phones
    local function paint()
        stroke.Color = if entry.Hover or entry.Open then tint else tint:Lerp(T.Card, 0.5)
        stroke.Thickness = if entry.Hover then 3 else 2
        gradient.Color = surfaceColors(tint, if entry.Open then 0.4 elseif entry.Hover then 0.58 else 0.74)
    end
    function entry.setOpen(open)
        entry.Open = open == true
        paint()
    end
    function entry.setBadge(on, text)
        badge.Text = if text ~= nil then tostring(text) else "!"
        if on and not badge.Visible then
            badge.Visible = true
            Anim.pop(badge)
        elseif not on then
            badge.Visible = false
        end
    end
    function entry.setCompact(compact, newSize)
        if newSize then
            button.Size = UDim2.fromOffset(newSize, newSize)
            icon.TextSize = math.floor(newSize * (if compact then 0.56 else 0.46))
        end
        label.Visible = not compact
        key.Visible = hasKey and not compact
        icon.Position = UDim2.fromScale(0.5, if compact then 0.5 else 0.4)
        icon.Size = UDim2.fromScale(1, if compact then 1 else 0.6)
    end
    -- Phones: one calm navy look for every button (the coloured icon tells them apart), a
    -- width x height cell and, when `labelled`, a small caption under the icon (`beside`:
    -- next to it, for wide low buttons).
    function entry.setPhone(on, width, height, labelled, beside)
        tint = if on then Kit.PhoneTint else color
        local w, h = width or size, height or width or size
        button.Size = UDim2.fromOffset(w, h)
        local caption = not on or labelled == true
        label.Visible = caption
        key.Visible = hasKey and not on
        if on and beside and caption then
            -- a wide, low phone button: the icon on the left, the caption beside it
            icon.AnchorPoint = Vector2.new(0, 0.5)
            icon.Position = UDim2.new(0, 4, 0.5, 0)
            icon.Size = UDim2.fromOffset(h - 4, h)
            icon.TextSize = math.floor(h * 0.5)
            label.AnchorPoint = Vector2.new(0, 0.5)
            label.Position = UDim2.new(0, h + 2, 0.5, 0)
            label.Size = UDim2.new(1, -h - 8, 0, 15)
            label.TextXAlignment = Enum.TextXAlignment.Left
            labelLimit.MaxTextSize = 13
            labelLimit.MinTextSize = 8
            button:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, 12)
            paint()
            return
        end
        icon.AnchorPoint = Vector2.new(0.5, 0.5)
        label.AnchorPoint = Vector2.new(0.5, 1)
        label.TextXAlignment = Enum.TextXAlignment.Center
        -- (the big phone buttons get a slightly bigger caption)
        local big = on and h >= 52
        labelLimit.MaxTextSize = if big then 12 elseif on then 11 else 13
        labelLimit.MinTextSize = if on then 8 else 9
        label.Size = UDim2.new(1, if on then -4 else -8, 0, if big then 14 elseif on then 13 else 16)
        label.Position = UDim2.new(0.5, 0, 1, if on then -4 else -6)
        icon.TextSize = math.floor(math.min(w, h) * (if not caption then 0.56 elseif on then 0.44 else 0.46))
        icon.Position = UDim2.fromScale(0.5, if not caption then 0.5 elseif on then 0.38 else 0.4)
        icon.Size = UDim2.fromScale(1, if caption then 0.6 else 1)
        button:FindFirstChildOfClass("UICorner").CornerRadius = UDim.new(0, if on then 14 else 18)
        paint()
    end
    Anim.press(button, "Click")
    button.MouseEnter:Connect(function()
        entry.Hover = true
        paint()
    end)
    button.MouseLeave:Connect(function()
        entry.Hover = false
        paint()
    end)
    -- a window that opens under the pointer can swallow MouseLeave: drop the hover light on
    -- a click and pick it up again when the pointer really moves over the button
    button.Activated:Connect(function()
        entry.Hover = false
        paint()
    end)
    button.MouseMoved:Connect(function()
        if not entry.Hover then
            entry.Hover = true
            paint()
        end
    end)
    if spec.OnClick then
        button.Activated:Connect(spec.OnClick)
    end
    button.Parent = parent
    return entry
end

-- The close button of every HUD panel and popup ("X": the multiplication sign is a box in
-- some fonts).
function Kit.closeButton(parent, onClick, props)
    local button = Ui.new("TextButton", {
        Name = "Close",
        Size = UDim2.fromOffset(44, 44),
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Font = Kit.Font.Display,
        Text = "X",
        TextSize = 20,
        TextColor3 = Kit.Ink.Caption,
    })
    Ui.corner(button, 12)
    local stroke = Ui.stroke(button, T.CardStroke, 1.5)
    for key, value in props or {} do
        button[key] = value
    end
    button.MouseEnter:Connect(function()
        button.BackgroundColor3 = T.RedBg
        button.TextColor3 = T.Red
        stroke.Color = T.Red:Lerp(T.Card, 0.4)
    end)
    button.MouseLeave:Connect(function()
        button.BackgroundColor3 = T.Tile
        button.TextColor3 = Kit.Ink.Caption
        stroke.Color = T.CardStroke
    end)
    Anim.press(button, "Click")
    if onClick then
        button.Activated:Connect(onClick)
    end
    button.Parent = parent
    return button
end

return Kit
