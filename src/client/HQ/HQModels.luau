--!nonstrict
-- HQModels - builds placeable office items (HQCatalog.Items) as local models.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HQCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HQCatalog"))

local HQModels = {}

-- The model's pivot is the middle of its footprint on the floor.
function HQModels.build(itemId: string): Model
    local item = HQCatalog.Items[itemId]
    local model = Instance.new("Model")
    model.Name = itemId
    for _, spec in item.Parts do
        local part = Instance.new("Part")
        part.Size = spec[1]
        part.CFrame = CFrame.new(spec[2])
        part.Color = spec[3]
        part.Material = spec[4] or Enum.Material.SmoothPlastic
        part.Transparency = if part.Material == Enum.Material.Glass then 0.35 else 0
        part.Anchored = true
        part.CanTouch = false
        part.TopSurface = Enum.SurfaceType.Smooth
        part.BottomSurface = Enum.SurfaceType.Smooth
        part.CanCollide = spec[1].Y > 0.3 -- floor markings are walked over
        part.Parent = model
        if item.Light and spec[2] == item.Light then
            local light = Instance.new("PointLight")
            light.Range = 16
            light.Brightness = 0.8
            light.Color = spec[3]
            light.Parent = part
        end
    end
    model.WorldPivot = CFrame.identity
    return model
end

return HQModels
