--!nonstrict
--[[
    Nametag - draws a nametag (Shared/Gear.Nametags) as UI: over players' heads
    (CosmeticsController) and as the preview in the Upgrades menu. Every tag animates from
    one RenderStepped loop, so they all shine and pulse in step.

        local chip = Nametag.chip(parent, item, height)   -- the tag pill (nil for "no tag")

    Effects: Shine (a white light sweeps across), Pulse, Wave (the colours turn round),
    Rainbow (hue cycles). Glow makes the outline breathe; Sparkle adds twinkling stars.
]]

local RunService = game:GetService("RunService")
local FrameBudget = require(script.Parent:WaitForChild("FrameBudget"))

local Nametag = {}

local live = {} -- [chip] = { Item, Text, Stroke, StrokeGradient, Scale, Stars }
local WHITE = Color3.new(1, 1, 1)

local function rainbow(t, steps)
    local points = {}
    for i = 0, steps do
        local f = i / steps
        table.insert(points, ColorSequenceKeypoint.new(f, Color3.fromHSV((t * 0.25 + f * 0.6) % 1, 0.75, 1)))
    end
    return ColorSequence.new(points)
end

local function baseSequence(item)
    local colors = item.Colors or { WHITE, WHITE }
    return ColorSequence.new(colors[1], colors[2] or colors[1])
end

-- c1 -> c2 with a white band at `p` (0..1).
local function shineSequence(item, p)
    local colors = item.Colors or { WHITE, WHITE }
    local c1, c2 = colors[1], colors[2] or colors[1]
    if p <= 0.12 or p >= 0.88 then
        return ColorSequence.new(c1, c2)
    end
    local w = 0.1
    return ColorSequence.new({
        ColorSequenceKeypoint.new(0, c1),
        ColorSequenceKeypoint.new(p - w, c1:Lerp(c2, p - w)),
        ColorSequenceKeypoint.new(p, WHITE),
        ColorSequenceKeypoint.new(p + w, c1:Lerp(c2, p + w)),
        ColorSequenceKeypoint.new(1, c2),
    })
end

function Nametag.chip(parent, item, height)
    if not item or item.None or not item.Text or item.Text == "" then
        return nil
    end
    height = height or 24
    local chip = Instance.new("Frame")
    chip.Name = "TagChip"
    chip.BackgroundColor3 = Color3.fromRGB(12, 13, 18)
    chip.BackgroundTransparency = 0.08
    chip.BorderSizePixel = 0
    chip.Size = UDim2.fromOffset(0, height)
    chip.AutomaticSize = Enum.AutomaticSize.X
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, math.floor(height * 0.38))
    corner.Parent = chip
    local padding = Instance.new("UIPadding")
    padding.PaddingLeft = UDim.new(0, math.floor(height * 0.42))
    padding.PaddingRight = UDim.new(0, math.floor(height * 0.42))
    padding.Parent = chip
    local stroke = Instance.new("UIStroke")
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Thickness = if item.Glow then 2 else 1.4
    stroke.Color = WHITE
    stroke.Parent = chip
    local strokeGradient = Instance.new("UIGradient")
    strokeGradient.Color = baseSequence(item)
    strokeGradient.Parent = stroke
    local scale = Instance.new("UIScale")
    scale.Parent = chip

    local text = Instance.new("TextLabel")
    text.Name = "Text"
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamBlack
    -- (sparkle emoji: the Gotham font has no star glyphs)
    text.Text = (if item.Sparkle then "\u{2728} " else "") .. item.Text .. (if item.Sparkle then " \u{2728}" else "")
    text.TextSize = math.floor(height * 0.62)
    text.TextColor3 = WHITE
    text.Size = UDim2.fromOffset(0, height)
    text.AutomaticSize = Enum.AutomaticSize.X
    text.Parent = chip
    local textStroke = Instance.new("UIStroke")
    textStroke.Thickness = math.max(1, height / 20)
    textStroke.Color = Color3.fromRGB(8, 8, 12)
    textStroke.Parent = text
    local gradient = Instance.new("UIGradient")
    gradient.Name = "TagGradient"
    gradient.Color = if item.Effect == "Rainbow" then rainbow(0, 6) else baseSequence(item)
    gradient.Parent = text

    chip.Parent = parent
    live[chip] = { Item = item, Gradient = gradient, Stroke = stroke, StrokeGradient = strokeGradient, Scale = scale, Text = text, Phase = math.random() * 3 }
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
        if item.Effect == "Shine" then
            local p = (t % 2.6) / 1.6 -- sweep for 1.6 s, then rest
            entry.Gradient.Color = shineSequence(item, p)
        elseif item.Effect == "Wave" then
            entry.Gradient.Rotation = (t * 120) % 360
            entry.StrokeGradient.Rotation = (t * 120) % 360
        elseif item.Effect == "Rainbow" then
            entry.Gradient.Color = rainbow(t, 6)
            entry.StrokeGradient.Color = rainbow(t + 1, 4)
        end
        if item.Effect == "Pulse" or item.Pulse then
            entry.Scale.Scale = 1 + math.sin(t * 4) * 0.05
        end
        if item.Glow then
            entry.Stroke.Thickness = 2 + (math.sin(t * 3) + 1) * 0.9
        end
        if item.Sparkle then
            entry.Text.TextTransparency = 0
            local twinkle = (math.sin(t * 7) + 1) / 2
            entry.Stroke.Transparency = twinkle * 0.4
        end
    end
end))

return Nametag
