--!nonstrict
--[[
    PetPreview - a still picture of a pet (Shared/PetModels) in a ViewportFrame, for the store
    and the Upgrades menu cards. Rendered once: nothing turns, so a page full of pets costs
    nothing per frame.

        PetPreview.new(parent, "PetDragon", { Size = UDim2.fromScale(1, 1) }) -> ViewportFrame
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gear = require(Shared:WaitForChild("Gear"))
local PetModels = require(Shared:WaitForChild("PetModels"))

local PetPreview = {}

local ANGLE = math.rad(-28) -- the pet's face, three quarters

function PetPreview.new(parent, petId, props)
    local item = Gear.byId[petId]
    local viewport = Instance.new("ViewportFrame")
    viewport.BackgroundTransparency = 1
    viewport.Size = UDim2.fromScale(1, 1)
    viewport.Ambient = Color3.fromRGB(190, 190, 204)
    viewport.LightColor = Color3.new(1, 1, 1)
    viewport.LightDirection = Vector3.new(-1, -1.5, 0.8)
    for key, value in props or {} do
        viewport[key] = value
    end
    local model = PetModels.build(item and item.Look)
    -- frame the body, not the sparks that circle it
    local low, high = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") and part.Transparency < 1 and not part:GetAttribute("Orbit") then
            local reach = part.Size.Magnitude * 0.3
            low = low:Min(part.Position - Vector3.new(reach, reach, reach))
            high = high:Max(part.Position + Vector3.new(reach, reach, reach))
        end
    end
    local centre, size = (low + high) / 2, high - low
    model.Parent = viewport
    local camera = Instance.new("Camera")
    camera.FieldOfView = 30
    camera.Parent = viewport
    viewport.CurrentCamera = camera
    local distance = math.max(size.X, size.Y * 1.25, size.Z * 0.9) * 1.1 + 1.5
    local offset = CFrame.Angles(0, ANGLE, 0) * CFrame.Angles(math.rad(-10), 0, 0) * Vector3.new(0, 0, -distance)
    camera.CFrame = CFrame.lookAt(centre + offset, centre)
    viewport.Parent = parent
    return viewport
end

return PetPreview
