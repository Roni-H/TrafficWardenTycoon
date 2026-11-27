--!nonstrict
--[[
    HQModels - builds placeable office items (HQCatalog.Items) as local models.

        HQModels.build(itemId, { Accent = Color3?, Name = string? }) -> Model

    A part colour "Accent" takes the company's brand colour (style Accent); a "Sign" part
    shows the company name on its front. Parts keep their transparency in the attribute
    BaseTransparency, so the renderer can hide and show floors.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HQCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HQCatalog"))

local HQModels = {}

local DEFAULT_ACCENT = Color3.fromRGB(52, 120, 246)

local function addSign(part, name, accent)
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Front -- local -Z: the item's front
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 30
    gui.LightInfluence = 0
    gui.Parent = part
    local label = Instance.new("TextLabel")
    label.Name = "CompanyName"
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0.05, 0.12)
    label.Size = UDim2.fromScale(0.9, 0.76)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.Text = string.upper(name or "")
    label.TextColor3 = accent
    label.Parent = gui
end

-- The model's pivot is the middle of its footprint on the floor.
function HQModels.build(itemId: string, options): Model
    options = options or {}
    local accent = options.Accent or DEFAULT_ACCENT
    local item = HQCatalog.Items[itemId]
    local model = Instance.new("Model")
    model.Name = itemId
    for _, spec in item.Parts do
        local part = Instance.new("Part")
        local shape = spec[5]
        part.Color = if spec[3] == "Accent" then accent else spec[3]
        part.Material = spec[4] or Enum.Material.SmoothPlastic
        if shape == "Ball" then
            part.Shape = Enum.PartType.Ball
            part.Size = spec[1]
            part.CFrame = CFrame.new(spec[2])
        elseif shape == "Cyl" then
            -- upright: Roblox cylinders run along X, so turn it onto Y
            part.Shape = Enum.PartType.Cylinder
            part.Size = Vector3.new(spec[1].Y, spec[1].X, spec[1].Z)
            part.CFrame = CFrame.new(spec[2]) * CFrame.Angles(0, 0, math.rad(90))
        else
            part.Size = spec[1]
            part.CFrame = CFrame.new(spec[2])
        end
        part.Transparency = if part.Material == Enum.Material.Glass then 0.35 else 0
        part:SetAttribute("BaseTransparency", part.Transparency)
        part.Anchored = true
        part.CanTouch = false
        part.TopSurface = Enum.SurfaceType.Smooth
        part.BottomSurface = Enum.SurfaceType.Smooth
        part.CanCollide = spec[1].Y > 0.3 and not item.Flat -- floor markings are walked over
        part.CastShadow = spec[1].Magnitude > 1.5
        part.Parent = model
        if shape == "Sign" then
            addSign(part, options.Name, accent)
        end
        if item.Light and spec[2] == item.Light then
            local light = Instance.new("PointLight")
            light.Range = 16
            light.Brightness = 0.8
            light.Color = part.Color
            light.Shadows = false
            light.Parent = part
        end
        if item.Jet and spec[2] == item.Jet then
            local jet = Instance.new("ParticleEmitter")
            jet.Texture = "rbxasset://textures/particles/sparkles_main.dds"
            jet.Color = ColorSequence.new(Color3.fromRGB(200, 235, 255))
            jet.Rate = 35
            jet.Lifetime = NumberRange.new(0.9, 1.3)
            jet.Speed = NumberRange.new(7, 9)
            jet.SpreadAngle = Vector2.new(14, 14)
            jet.Acceleration = Vector3.new(0, -14, 0)
            jet.Size = NumberSequence.new(0.35)
            jet.Transparency = NumberSequence.new(0.2)
            jet.EmissionDirection = Enum.NormalId.Top
            jet.Parent = part
        end
    end
    model.WorldPivot = CFrame.identity
    return model
end

-- Puts the company name on an item's signs again (after a rename).
function HQModels.setName(model: Model, name: string)
    for _, label in model:GetDescendants() do
        if label:IsA("TextLabel") and label.Name == "CompanyName" then
            label.Text = string.upper(name or "")
        end
    end
end

return HQModels
