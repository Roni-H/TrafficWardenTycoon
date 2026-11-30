--!nonstrict
--[[
    Nametag - draws a nametag (Shared/Gear.Nametags) as UI: over players' heads
    (CosmeticsController) and as the preview in the Upgrades menu. Every tag animates from
    one RenderStepped loop, so they all shine and pulse in step.

        local chip = Nametag.chip(parent, item, height)   -- the tag pill (nil for "no tag")

    The tag is a glossy badge: a pill filled with the tag's two colours, white text with a
    dark outline, a light strip along the top and a dark rim.
    Effects: Shine (a light sweeps across), Pulse, Wave (the colours turn round), Rainbow (hue
    cycles). Glow makes the rim breathe in the tag's colour; Sparkle adds twinkling stars.
]]

local RunService = game:GetService("RunService")
local FrameBudget = require(script.Parent:WaitForChild("FrameBudget"))

local Nametag = {}

local live = {} -- [chip] = { Item, Fill, Stroke, Scale, Shine, Stars, Ink, Lite, Phase }
local WHITE = Color3.new(1, 1, 1)
local BLACK = Color3.new(0, 0, 0)

local function rainbow(t, steps)
    local points = {}
    for i = 0, steps do
        local f = i / steps
        table.insert(points, ColorSequenceKeypoint.new(f, Color3.fromHSV((t * 0.25 + f * 0.6) % 1, 0.78, 1)))
    end
    return ColorSequence.new(points)
end

local function colorsOf(item)
    local colors = item.Colors or { WHITE, WHITE }
    return colors[1], colors[2] or colors[1]
end

-- top to bottom: the first colour, then the second, a little darker at the foot
local function fillSequence(item)
    local c1, c2 = colorsOf(item)
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, c1),
        ColorSequenceKeypoint.new(0.55, c1:Lerp(c2, 0.65)),
        ColorSequenceKeypoint.new(1, c2:Lerp(BLACK, 0.12)),
    })
end

local BAND = NumberSequence.new({
    NumberSequenceKeypoint.new(0, 1),
    NumberSequenceKeypoint.new(0.38, 1),
    NumberSequenceKeypoint.new(0.5, 0.3),
    NumberSequenceKeypoint.new(0.62, 1),
    NumberSequenceKeypoint.new(1, 1),
})

local function round(object, radius)
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, radius)
    corner.Parent = object
end

function Nametag.chip(parent, item, height)
    if not item or item.None or not item.Text or item.Text == "" then
        return nil
    end
    height = height or 24
    local isRainbow = item.Effect == "Rainbow"
    local c1, c2 = colorsOf(item)
    if isRainbow then
        c1, c2 = Color3.fromRGB(255, 120, 200), Color3.fromRGB(90, 120, 255)
    end
    local ink = c2:Lerp(BLACK, 0.72)
    local radius = math.floor(height * 0.42)

    local chip = Instance.new("Frame")
    chip.Name = "TagChip"
    chip.BackgroundColor3 = WHITE
    chip.BorderSizePixel = 0
    chip.Size = UDim2.fromOffset(0, height)
    chip.AutomaticSize = Enum.AutomaticSize.X
    round(chip, radius)
    local fill = Instance.new("UIGradient")
    fill.Name = "Fill"
    fill.Rotation = if isRainbow then 0 else 90
    fill.Color = if isRainbow then rainbow(0, 6) else fillSequence(item)
    fill.Parent = chip
    local stroke = Instance.new("UIStroke")
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Thickness = math.max(1.5, height / 13)
    stroke.Color = ink
    stroke.Parent = chip
    local scale = Instance.new("UIScale")
    scale.Parent = chip

    -- the light strip along the top
    local gloss = Instance.new("Frame")
    gloss.Name = "Gloss"
    gloss.BackgroundColor3 = WHITE
    gloss.BackgroundTransparency = 0.7
    gloss.BorderSizePixel = 0
    gloss.Position = UDim2.new(0, 2, 0, 2)
    gloss.Size = UDim2.new(1, -4, 0.42, 0)
    round(gloss, math.max(radius - 2, 2))
    gloss.Parent = chip

    local shine
    if item.Effect == "Shine" then
        local band = Instance.new("Frame")
        band.Name = "Shine"
        band.BackgroundColor3 = WHITE
        band.BorderSizePixel = 0
        band.Size = UDim2.fromScale(1, 1)
        band.ZIndex = 2
        round(band, radius)
        shine = Instance.new("UIGradient")
        shine.Rotation = 20
        shine.Transparency = BAND
        shine.Offset = Vector2.new(-1.2, 0)
        shine.Parent = band
        band.Parent = chip
    end

    local text = Instance.new("TextLabel")
    text.Name = "Text"
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamBlack
    text.Text = item.Text
    text.TextSize = math.floor(height * 0.6)
    text.TextColor3 = WHITE
    text.Size = UDim2.fromOffset(0, height)
    text.AutomaticSize = Enum.AutomaticSize.X
    text.ZIndex = 3
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, math.floor(height * 0.46))
    padding.PaddingRight = UDim.new(0, math.floor(height * 0.46))
    padding.Parent = text
    local textStroke = Instance.new("UIStroke")
    textStroke.Thickness = math.max(1.2, height / 15)
    textStroke.Color = ink
    textStroke.LineJoinMode = Enum.LineJoinMode.Round
    textStroke.Parent = text
    text.Parent = chip

    -- twinkling stars at two corners (small squares on their corner)
    local stars
    if item.Sparkle then
        stars = {}
        for index, spot in { UDim2.new(0, 1, 0, 0), UDim2.new(1, -1, 1, 0), UDim2.new(1, -math.floor(height * 0.5), 0, -1) } do
            local star = Instance.new("Frame")
            star.Name = "Star"
            star.AnchorPoint = Vector2.new(0.5, 0.5)
            star.Position = spot
            star.Size = UDim2.fromOffset(math.floor(height * (if index == 3 then 0.2 else 0.3)), math.floor(height * (if index == 3 then 0.2 else 0.3)))
            star.Rotation = 45
            star.BackgroundColor3 = WHITE
            star.BorderSizePixel = 0
            star.ZIndex = 4
            local edge = Instance.new("UIStroke")
            edge.Thickness = 1
            edge.Color = ink
            edge.Parent = star
            star.Parent = chip
            stars[index] = { Frame = star, Edge = edge }
        end
    end

    chip.Parent = parent
    live[chip] = { Item = item, Fill = fill, Stroke = stroke, Scale = scale, Shine = shine, Stars = stars, Ink = ink, Lite = c1:Lerp(WHITE, 0.55), Thickness = stroke.Thickness, Phase = math.random() * 3 }
    chip.Destroying:Once(function()
        live[chip] = nil
    end)
    return chip
end

RunService.RenderStepped:Connect(FrameBudget.wrap("Nametag", function()
    local now = os.clock()
    for chip, entry in live do
        if not chip.Parent then
            live[chip] = nil
            continue
        end
        local item = entry.Item
        local t = now + entry.Phase
        if entry.Shine then
            local p = (t % 2.8) / 1.3 -- sweep for 1.3 s, then rest
            entry.Shine.Offset = Vector2.new(if p < 1 then -1.2 + p * 2.4 else 1.2, 0)
        elseif item.Effect == "Wave" then
            entry.Fill.Rotation = (t * 110) % 360
        elseif item.Effect == "Rainbow" then
            entry.Fill.Color = rainbow(t, 6)
        end
        if item.Effect == "Pulse" or item.Pulse then
            entry.Scale.Scale = 1 + math.sin(t * 4) * 0.05
        end
        if item.Glow then
            local breath = (math.sin(t * 3) + 1) / 2
            entry.Stroke.Color = entry.Ink:Lerp(entry.Lite, breath * 0.9)
            entry.Stroke.Thickness = entry.Thickness + breath * 1.1
        end
        if entry.Stars then
            for index, star in entry.Stars do
                local twinkle = (math.sin(t * 6 + index * 2.1) + 1) / 2
                star.Frame.BackgroundTransparency = twinkle * 0.85
                star.Edge.Transparency = twinkle
                star.Frame.Rotation = 45 + t * 60
            end
        end
    end
end))

return Nametag
