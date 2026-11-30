--!nonstrict
--[[
    CosmeticArt - small drawn previews of the cosmetics of Shared/Gear for the shop cards
    (Upgrades: Style / UI, Cars: Paint / Underglow / Rims). Everything is made of plain UI
    shapes from the item's own colours, so a card always shows what the item looks like in
    the game - no images, no ViewportFrames, nothing animates.

        CosmeticArt.trail(parent, item, props)     a glowing ribbon with its sparkles
        CosmeticArt.aura(parent, item, props)      a warden silhouette inside the aura
        CosmeticArt.uniform(parent, item, props)   vest, trim and hat
        CosmeticArt.theme(parent, item, base, props)  a tiny HUD in the theme's colours
        CosmeticArt.paint / .glow / .rims(parent, item, props)   a little car / wheel

    Each returns the stage Frame (dark rounded panel with the shops' outline). props are
    applied to the stage (Size, LayoutOrder, Position ...).
]]

local Art = {}

local RGB = Color3.fromRGB
local WHITE, BLACK = Color3.new(1, 1, 1), Color3.new(0, 0, 0)
local INK = RGB(20, 22, 46)
local GOLD = RGB(255, 200, 60)

local function new(class, props, parent)
    local object = Instance.new(class)
    if object:IsA("GuiObject") then
        object.BorderSizePixel = 0
    end
    for key, value in props do
        object[key] = value
    end
    object.Parent = parent
    return object
end

local function corner(object, radius)
    return new("UICorner", { CornerRadius = if radius then UDim.new(0, radius) else UDim.new(1, 0) }, object)
end

local function outline(object, color, thickness, transparency)
    return new("UIStroke", { Color = color or INK, Thickness = thickness or 2, Transparency = transparency or 0, ApplyStrokeMode = Enum.ApplyStrokeMode.Border }, object)
end

local function sequence(colors)
    local keys = {}
    for index, color in colors do
        table.insert(keys, ColorSequenceKeypoint.new((index - 1) / math.max(#colors - 1, 1), color))
    end
    return ColorSequence.new(keys)
end

local RAINBOW = sequence({ RGB(255, 70, 90), RGB(255, 170, 40), RGB(255, 236, 70), RGB(70, 220, 110), RGB(60, 150, 255), RGB(180, 90, 255) })

local function fade(from, to)
    return NumberSequence.new(from, to)
end

-- The dark rounded panel every preview is drawn on.
local function stage(parent, props, top, bottom)
    local frame = new("Frame", { Name = "Art", BackgroundColor3 = WHITE, Size = UDim2.new(1, 0, 0, 64), ClipsDescendants = true }, nil)
    corner(frame, 12)
    new("UIGradient", { Rotation = 90, Color = ColorSequence.new(top or RGB(40, 52, 104), bottom or RGB(20, 26, 58)) }, frame)
    outline(frame, INK, 2.5)
    for key, value in props or {} do
        frame[key] = value
    end
    frame.Parent = parent
    return frame
end

-- A holder that draws everything in it `scale` times bigger, centred on the stage.
local function zoom(art, scale, y)
    local holder = new("Frame", { Name = "Figure", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0.5, y or 0), Size = UDim2.fromScale(1 / scale, 1 / scale), BackgroundTransparency = 1 }, art)
    new("UIScale", { Scale = scale }, holder)
    return holder
end

local function shape(parent, x, y, w, h, color, radius, props)
    local frame = new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, x, 0.5, y), Size = UDim2.fromOffset(w, h), BackgroundColor3 = color }, parent)
    if radius ~= 0 then
        corner(frame, radius)
    end
    for key, value in props or {} do
        frame[key] = value
    end
    return frame
end

-- A four-pointed sparkle: a small square standing on its corner.
local function sparkle(parent, x, y, size, color)
    return shape(parent, x, y, size, size, color, 1, { Rotation = 45 })
end

local function dash(parent)
    return new("TextLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Font = Enum.Font.GothamBlack, Text = "\u{2014}", TextSize = 20, TextColor3 = RGB(150, 164, 204) }, parent)
end

-- Trails -----------------------------------------------------------------------------------

local SPARK_SPOTS = { { -52, -14, 6 }, { -20, 15, 7 }, { 8, -17, 5 }, { -76, 12, 5 }, { 30, 16, 6 }, { -36, -18, 4 }, { -96, -10, 4 }, { 44, -14, 5 }, { -62, 18, 4 } }

function Art.trail(parent, item, props)
    local frame = stage(parent, props)
    if item.None or not item.Colors then
        dash(frame)
        return frame
    end
    -- the head of the trail is on the right (where the warden runs to), the tail fades out
    local colors = {}
    for index = #item.Colors, 1, -1 do
        table.insert(colors, item.Colors[index])
    end
    local flair = item.Flair or 1
    local function ribbon(height, from, to, tint)
        local bar = new("Frame", { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 12, 0.5, 0), Size = UDim2.new(1, -40, 0, height), BackgroundColor3 = WHITE }, frame)
        corner(bar)
        local keys = {}
        for index, color in colors do
            keys[index] = color:Lerp(WHITE, tint)
        end
        new("UIGradient", { Color = sequence(keys), Transparency = fade(from, to) }, bar)
        return bar
    end
    ribbon(22 + flair * 6, 1, 0.55, 0)
    ribbon(12 + flair * 2, 0.9, 0.05, 0.1)
    ribbon(4, 1, 0, 0.7)
    shape(frame, 0, 0, 14, 14, WHITE, nil, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -16, 0.5, 0) })
    if flair >= 2 then
        for index = 1, (if flair >= 3 then 9 else 5) do
            local spot = SPARK_SPOTS[index]
            sparkle(frame, spot[1] + 30, spot[2], spot[3], colors[(index % #colors) + 1]:Lerp(WHITE, 0.5))
        end
    end
    return frame
end

-- Auras ------------------------------------------------------------------------------------

local SPOTS = { { -44, -10, 8 }, { 40, -16, 7 }, { -28, 14, 6 }, { 30, 12, 8 }, { -62, 8, 5 }, { 60, 0, 6 }, { -18, -20, 5 }, { 18, -22, 6 }, { 76, 14, 4 }, { -80, -14, 4 } }

function Art.aura(parent, item, props)
    if item.None or not item.Colors then
        local frame = stage(parent, props)
        dash(frame)
        return frame
    end
    local colors = item.Colors
    local c1, c2 = colors[1], colors[#colors]
    local art = stage(parent, props, c2:Lerp(BLACK, 0.5), c2:Lerp(BLACK, 0.78))
    local frame = zoom(art, 1.2, -2)
    local style = item.Style
    -- soft glow behind the warden and a ring on the ground
    local halo = shape(frame, 0, 0, 96, 96, c1, nil, { BackgroundTransparency = 0.72 })
    new("UIGradient", { Rotation = 90, Transparency = fade(0.2, 1) }, halo)
    local ring = shape(frame, 0, 22, 84, 16, c1, nil, { BackgroundTransparency = 1 })
    outline(ring, c1, 2.5, 0.15)
    if style == "Galaxy" or style == "Lightning" then
        local second = shape(frame, 0, 22, 116, 24, c2, nil, { BackgroundTransparency = 1 })
        outline(second, c2, 1.5, 0.4)
    end
    if style == "Fire" then
        for index, flame in { { -22, 26 }, { -10, 38 }, { 2, 46 }, { 14, 36 }, { 24, 24 } } do
            local tongue = shape(frame, flame[1], 24 - flame[2] / 2, 13, flame[2], WHITE, nil)
            new("UIGradient", { Rotation = 90, Color = ColorSequence.new(c1, c2), Transparency = fade(0.5, 0) }, tongue)
        end
    elseif style == "Sky" then
        for _, puff in { { -26, 22, 30 }, { 0, 20, 38 }, { 26, 22, 30 }, { -48, 26, 20 }, { 48, 26, 20 } } do
            shape(frame, puff[1], puff[2], puff[3], puff[3] * 0.62, WHITE, nil, { BackgroundTransparency = 0.15 })
        end
    end
    -- the warden
    local body = RGB(24, 30, 58)
    local torso = shape(frame, 0, 8, 20, 26, body, 7)
    outline(torso, c1:Lerp(WHITE, 0.4), 1.5, 0.2)
    local head = shape(frame, 0, -13, 15, 15, body, nil)
    outline(head, c1:Lerp(WHITE, 0.4), 1.5, 0.2)
    -- the particles of the style
    for index, spot in SPOTS do
        local color = colors[(index % #colors) + 1]:Lerp(WHITE, 0.25)
        local x, y, size = spot[1], spot[2], spot[3]
        if style == "Bubbles" then
            local bubble = shape(frame, x, y, size + 5, size + 5, color, nil, { BackgroundTransparency = 0.8 })
            outline(bubble, color:Lerp(WHITE, 0.4), 1.5)
        elseif style == "Money" then
            if index % 2 == 0 then
                local coin = shape(frame, x, y, size + 3, size + 3, GOLD, nil)
                outline(coin, RGB(150, 96, 0), 1.2)
            else
                local bill = shape(frame, x, y, size + 8, size + 1, RGB(96, 220, 120), 2, { Rotation = (index * 37) % 60 - 30 })
                outline(bill, RGB(20, 110, 50), 1.2)
            end
        elseif style == "Lightning" and index <= 4 then
            -- a little bolt: two bars at an angle
            shape(frame, x, y - 5, 4, 14, color:Lerp(WHITE, 0.4), 1, { Rotation = 24 })
            shape(frame, x + 3, y + 5, 4, 14, color:Lerp(WHITE, 0.4), 1, { Rotation = 24 })
            shape(frame, x + 1.5, y, 10, 3, color:Lerp(WHITE, 0.4), 1)
        elseif style == "Fire" then
            shape(frame, x, y - 6, size - 1, size - 1, color:Lerp(WHITE, 0.3), nil)
        else
            sparkle(frame, x, y, size, color:Lerp(WHITE, 0.3))
        end
    end
    return art
end

-- Uniforms ---------------------------------------------------------------------------------

function Art.uniform(parent, item, props)
    local art = stage(parent, props, RGB(62, 84, 152), RGB(30, 42, 94))
    local frame = zoom(art, 1.3, 8)
    local trimGlow = item.Neon == true
    -- arms and vest
    shape(frame, 0, 20, 62, 30, RGB(48, 56, 92), 9) -- shirt sleeves
    local vest = shape(frame, 0, 22, 42, 40, item.Vest, 7)
    outline(vest, INK, 2)
    for _, y in { 16, 28 } do
        shape(frame, 0, y, 42, 5, item.Trim, 0)
    end
    for _, x in { -12, 12 } do
        shape(frame, x, 9, 5, 14, item.Trim, 0)
    end
    shape(frame, 0, 22, 2, 38, INK, 0) -- zip
    shape(frame, -6, 9, 6, 7, GOLD, 2) -- badge
    if item.Radio then
        shape(frame, 13, 5, 6, 9, RGB(20, 20, 26), 2)
    end
    if item.Epaulettes then
        for _, x in { -19, 19 } do
            shape(frame, x, 2, 12, 4, if item.Gold then GOLD else item.HatColor, 2)
        end
    end
    -- head and hat
    local head = shape(frame, 0, -12, 22, 20, RGB(255, 214, 170), 8)
    outline(head, INK, 2)
    if item.Shades then
        shape(frame, 0, -11, 20, 5, if trimGlow then item.Trim else RGB(14, 14, 20), 2)
    else
        for _, x in { -4, 4 } do
            shape(frame, x, -10, 3, 4, INK, nil)
        end
    end
    local hatColor = item.HatColor
    if item.Hat == "Peaked" then
        local top = shape(frame, 0, -25, 34, 9, hatColor, 4)
        outline(top, INK, 2)
        local band = shape(frame, 0, -19, 26, 6, RGB(22, 24, 32), 2)
        outline(band, INK, 1.5)
        shape(frame, 0, -19, 26, 2, item.Trim, 0)
        shape(frame, 0, -15, 28, 3, RGB(12, 12, 16), 2) -- peak
        shape(frame, 0, -23, 6, 6, GOLD, 2)
    else
        local crown = shape(frame, 0, -22, 24, 12, hatColor, 7)
        outline(crown, INK, 2)
        shape(frame, 0, -17, 24, 2, item.Vest, 0)
        shape(frame, 8, -16, 22, 4, hatColor:Lerp(BLACK, 0.3), 2) -- visor
        shape(frame, -1, -23, 5, 5, GOLD, 2)
    end
    if item.Vip then
        for _, spot in { { -40, -16, 7 }, { 42, -8, 6 }, { -46, 14, 5 }, { 38, 18, 5 } } do
            sparkle(frame, spot[1], spot[2], spot[3], if trimGlow then item.Trim else GOLD)
        end
    end
    return art
end

-- UI themes --------------------------------------------------------------------------------

-- A tiny HUD in the theme's colours. base = the classic theme's colours (Ui.Theme keys).
function Art.theme(parent, item, base, props)
    local colors = item.Colors or {}
    local function pick(key, fallback)
        -- one step off the real colour: CosmeticsController recolours the UI by exact colour
        -- match when the theme changes, and a preview must keep showing its own theme
        local color = colors[key] or (base and base[key]) or fallback
        return Color3.new(color.R, color.G, if color.B > 0.5 then color.B - 1 / 255 else color.B + 1 / 255)
    end
    local accent, deep = pick("Accent", RGB(255, 196, 61)), pick("AccentDeep", RGB(255, 150, 30))
    local frame = stage(parent, props, pick("Surface", RGB(16, 18, 26)), pick("Background", RGB(10, 11, 16)))
    -- a money pill, a card with two lines of text, three tiles and the accent button
    local pill = new("Frame", { Position = UDim2.fromOffset(8, 8), Size = UDim2.fromOffset(62, 18), BackgroundColor3 = pick("Card", RGB(22, 26, 35)) }, frame)
    corner(pill)
    outline(pill, pick("CardStroke", RGB(50, 56, 70)), 1.2)
    corner(new("Frame", { Position = UDim2.fromOffset(3, 3), Size = UDim2.fromOffset(12, 12), BackgroundColor3 = accent }, pill))
    corner(new("Frame", { Position = UDim2.fromOffset(20, 7), Size = UDim2.fromOffset(32, 4), BackgroundColor3 = RGB(236, 238, 244) }, pill))
    local card = new("Frame", { Position = UDim2.fromOffset(8, 32), Size = UDim2.new(1, -16, 1, -40), BackgroundColor3 = pick("Card", RGB(22, 26, 35)) }, frame)
    corner(card, 7)
    outline(card, pick("CardStroke", RGB(50, 56, 70)), 1.2)
    for index = 1, 3 do
        local tile = new("Frame", { Position = UDim2.fromOffset(6 + (index - 1) * 22, 6), Size = UDim2.fromOffset(18, 18), BackgroundColor3 = if index == 1 then pick("TileHover", RGB(44, 50, 64)) else pick("Tile", RGB(32, 37, 48)) }, card)
        corner(tile, 5)
        if index == 1 then
            outline(tile, accent, 1.2)
        end
    end
    local button = new("Frame", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -6, 0.5, 0), Size = UDim2.new(0.4, 0, 0, 18), BackgroundColor3 = WHITE }, card)
    corner(button, 6)
    new("UIGradient", { Rotation = 90, Color = ColorSequence.new(accent, deep) }, button)
    corner(new("Frame", { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = UDim2.new(0.5, 0, 0, 4), BackgroundColor3 = pick("OnAccent", RGB(30, 20, 0)) }, button))
    -- the level bar at the top right
    local bar = new("Frame", { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 13), Size = UDim2.new(0.38, 0, 0, 8), BackgroundColor3 = pick("Tile", RGB(32, 37, 48)) }, frame)
    corner(bar)
    local fill = new("Frame", { Size = UDim2.fromScale(0.62, 1), BackgroundColor3 = WHITE }, bar)
    corner(fill)
    new("UIGradient", { Color = ColorSequence.new(deep, accent) }, fill)
    return frame
end

-- Patrol car looks ---------------------------------------------------------------------------

-- A little car from the side. body: Color3 or ColorSequence. Returns the body frame.
local function car(frame, body, o)
    o = o or {}
    local isSequence = typeof(body) == "ColorSequence"
    local cabin = shape(frame, -2, -12, 52, 22, if isSequence then WHITE else body, 9)
    outline(cabin, INK, 2)
    local hull = shape(frame, 0, 2, 96, 22, if isSequence then WHITE else body, 9)
    outline(hull, INK, 2)
    if isSequence then
        new("UIGradient", { Color = body }, cabin)
        new("UIGradient", { Color = body }, hull)
    elseif o.Gloss then
        -- a lighter top and a darker sill: polished paint
        local light, dark = body:Lerp(WHITE, 0.2 + o.Gloss), body:Lerp(BLACK, 0.18)
        new("UIGradient", { Rotation = 90, Color = ColorSequence.new(light, body) }, cabin)
        new("UIGradient", { Rotation = 90, Color = sequence({ light, body, dark }) }, hull)
    end
    for _, x in { -13, 11 } do
        shape(frame, x, -12, 20, 13, o.Window or RGB(170, 220, 255), 4)
    end
    if o.Accent then
        shape(frame, 0, 3, 92, 4, o.Accent, 0)
    end
    shape(frame, -2, -25, 16, 5, o.Beacon or RGB(255, 180, 30), 2) -- light bar
    shape(frame, 45, 0, 6, 6, RGB(255, 244, 190), nil) -- headlight
    for _, x in { -28, 28 } do
        local tyre = shape(frame, x, 13, 22, 22, RGB(26, 28, 36), nil)
        outline(tyre, INK, 1.5)
        shape(frame, x, 13, 10, 10, o.Rim or RGB(190, 196, 208), nil)
    end
    return hull
end

function Art.paint(parent, item, props)
    local art = stage(parent, props)
    local frame = zoom(art, 1.2, 3)
    local body = if item.Rainbow then RAINBOW elseif item.Stock then RGB(246, 246, 250) else item.Color
    local gloss = if item.Stock then 0.1 else (item.Reflectance or 0) * 0.9 + (if item.Material == "Metal" or item.Material == "Foil" then 0.15 else 0.05)
    car(frame, body, { Gloss = gloss, Accent = if item.Stock then RGB(30, 70, 190) else item.Accent })
    if item.Material == "Foil" or item.Material == "Metal" or item.Rainbow then
        for _, spot in { { -40, -20, 7 }, { 38, -16, 6 }, { 6, 22, 5 } } do
            sparkle(frame, spot[1], spot[2], spot[3], WHITE)
        end
    end
    return art
end

function Art.glow(parent, item, props)
    local art = stage(parent, props, RGB(26, 30, 60), RGB(8, 10, 24))
    local frame = zoom(art, 1.2, -1)
    if not item.None then
        local color = item.Color or WHITE
        local pool = shape(frame, 0, 24, 128, 22, WHITE, nil, { BackgroundTransparency = 0.35 })
        local strip = shape(frame, 0, 20, 84, 5, WHITE, nil)
        if item.Rainbow then
            new("UIGradient", { Color = RAINBOW }, pool)
            new("UIGradient", { Color = RAINBOW }, strip)
        else
            pool.BackgroundColor3 = color
            strip.BackgroundColor3 = color:Lerp(WHITE, 0.45)
            new("UIGradient", { Rotation = 90, Transparency = fade(0.1, 0.9) }, pool)
        end
    end
    car(frame, RGB(52, 58, 88), { Window = RGB(96, 112, 156), Beacon = RGB(96, 104, 132), Rim = RGB(120, 128, 152) })
    if item.None then
        dash(frame).Position = UDim2.fromOffset(0, 26)
    end
    return art
end

function Art.rims(parent, item, props)
    local art = stage(parent, props)
    local frame = zoom(art, 1.1)
    local rim = if item.Stock then RGB(150, 156, 170) else item.Color
    local spokeColor = if item.Stock then RGB(110, 116, 132) else (item.Spoke or item.Color:Lerp(BLACK, 0.25))
    local hubColor = if item.Stock then RGB(60, 64, 76) else (item.Hub or RGB(40, 42, 52))
    local tyre = shape(frame, 0, 0, 58, 58, RGB(24, 26, 34), nil)
    outline(tyre, INK, 2.5)
    if item.Lip then
        local halo = shape(frame, 0, 0, 44, 44, item.Lip, nil, { BackgroundTransparency = 1 })
        outline(halo, item.Lip, 5, 0.6)
        local lip = shape(frame, 0, 0, 42, 42, item.Lip, nil, { BackgroundTransparency = 1 })
        outline(lip, item.Lip:Lerp(WHITE, 0.3), 2)
    end
    local disc = shape(frame, 0, 0, 38, 38, rim, nil)
    if item.Material == "Foil" or item.Material == "Metal" then
        new("UIGradient", { Rotation = 60, Color = sequence({ rim:Lerp(WHITE, 0.45), rim, rim:Lerp(BLACK, 0.25) }) }, disc)
    end
    for index = 0, 2 do
        shape(frame, 0, 0, 36, 6, spokeColor, 2, { Rotation = index * 60 })
    end
    local hub = shape(frame, 0, 0, 13, 13, hubColor, nil)
    outline(hub, INK, 1.5)
    if item.Material == "Foil" or item.SpokeMaterial == "Neon" then
        sparkle(frame, 26, -22, 7, WHITE)
        sparkle(frame, -30, 20, 5, WHITE)
    end
    return art
end

return Art
