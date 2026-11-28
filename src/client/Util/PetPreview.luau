--!nonstrict
--[[
    PetPreview - a pet (Shared/PetModels) turning slowly in a ViewportFrame, for the store and
    the Upgrades menu cards.

        PetPreview.new(parent, "PetDragon", { Size = UDim2.fromScale(1, 1) }) -> ViewportFrame

    One RenderStepped loop turns every preview that is on screen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Gear = require(Shared:WaitForChild("Gear"))
local PetModels = require(Shared:WaitForChild("PetModels"))
local FrameBudget = require(script.Parent:WaitForChild("FrameBudget"))

local PetPreview = {}

local previews = {} -- { { Viewport, Camera, Distance, Angle } }
local running = false

local function place(entry)
    local offset = CFrame.Angles(0, entry.Angle, 0) * CFrame.Angles(math.rad(-12), 0, 0) * Vector3.new(0, 0, -entry.Distance)
    entry.Camera.CFrame = CFrame.lookAt(offset + Vector3.new(0, 0.2, 0), Vector3.new(0, 0.2, 0))
end

local function run()
    if running then
        return
    end
    running = true
    RunService.RenderStepped:Connect(FrameBudget.wrap("PetPreview", function(dt)
        for index = #previews, 1, -1 do
            local entry = previews[index]
            if entry.Viewport.Parent == nil then
                table.remove(previews, index)
            elseif entry.Viewport.Visible and entry.Viewport.AbsoluteSize.X > 0 then
                entry.Angle += dt * 0.7
                place(entry)
            end
        end
    end))
end

function PetPreview.new(parent, petId, props)
    local item = Gear.byId[petId]
    local viewport = Instance.new("ViewportFrame")
    viewport.BackgroundTransparency = 1
    viewport.Size = UDim2.fromScale(1, 1)
    viewport.Ambient = Color3.fromRGB(175, 175, 190)
    viewport.LightColor = Color3.new(1, 1, 1)
    viewport.LightDirection = Vector3.new(-1, -1.5, -0.6)
    for key, value in props or {} do
        viewport[key] = value
    end
    local model = PetModels.build(item and item.Look)
    model.Parent = viewport
    local camera = Instance.new("Camera")
    camera.FieldOfView = 32
    camera.Parent = viewport
    viewport.CurrentCamera = camera
    local _, size = model:GetBoundingBox()
    local entry = { Viewport = viewport, Camera = camera, Distance = size.Magnitude * 1.55 + 1, Angle = math.rad(-30) } -- the pet's face, three quarters
    place(entry)
    table.insert(previews, entry)
    viewport.Parent = parent
    run()
    return viewport
end

return PetPreview
