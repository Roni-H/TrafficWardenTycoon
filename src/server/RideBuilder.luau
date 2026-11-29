--!strict
--[[
    RideBuilder - builds the skateboard and the e-scooter out of parts (no mesh assets).

    RideBuilder.build(kind, color) -> Model. The model's PrimaryPart "Deck" has its origin
    on the top of the deck, in the middle; forward is -Z (the way the warden faces). Every
    part is welded to the deck, massless and never collides, so a board welded under a
    character changes nothing in its physics. Wheels hang on Welds named "WheelJoint" with
    the attribute Radius, so a client can spin them by turning C0 (local only, not done yet).
]]

local RideBuilder = {}

local V = Vector3.new
local RGB = Color3.fromRGB
local M = Enum.Material

local BLACK = RGB(28, 28, 32)
local GRIP = RGB(40, 40, 46)
local METAL = RGB(176, 180, 188)
local DARK = RGB(58, 62, 72)
local TYRE = RGB(30, 30, 34)

local function newPart(model: Model, name: string, size: Vector3, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.Color = color
    part.Material = material or M.SmoothPlastic
    if shape then
        part.Shape = shape
    end
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.Massless = true
    part.CastShadow = true
    part.Anchored = false
    part.Parent = model
    return part
end

-- A part fixed to the deck at `offset` (deck space).
local function fixed(model: Model, deck: BasePart, name: string, size: Vector3, offset: CFrame, color: Color3, material: Enum.Material?, shape: Enum.PartType?): Part
    local part = newPart(model, name, size, color, material, shape)
    part.CFrame = deck.CFrame * offset
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = deck
    weld.Part1 = part
    weld.Parent = part
    return part
end

-- A wheel (cylinder along X) on a Weld the clients can turn.
local function wheel(model: Model, deck: BasePart, size: Vector3, offset: Vector3, color: Color3, hubColor: Color3)
    local tyre = newPart(model, "Wheel", size, color, M.SmoothPlastic, Enum.PartType.Cylinder)
    tyre.CFrame = deck.CFrame * CFrame.new(offset)
    local joint = Instance.new("Weld")
    joint.Name = "WheelJoint"
    joint.Part0 = deck
    joint.Part1 = tyre
    joint.C0 = CFrame.new(offset)
    joint:SetAttribute("Radius", size.Y / 2)
    joint.Parent = tyre
    -- the hub turns with the tyre
    local hub = newPart(model, "Hub", V(size.X + 0.02, size.Y * 0.45, size.Z * 0.45), hubColor, M.Metal, Enum.PartType.Cylinder)
    hub.CFrame = tyre.CFrame
    local hubWeld = Instance.new("WeldConstraint")
    hubWeld.Part0 = tyre
    hubWeld.Part1 = hub
    hubWeld.Parent = hub
end

local function skateboard(model: Model, color: Color3)
    -- offsets below are from the deck part's centre (0.06 under the top)
    local deck = newPart(model, "Deck", V(1.5, 0.12, 2.6), color, M.Wood)
    deck.CFrame = CFrame.new(0, -0.06, 0)
    deck.PivotOffset = CFrame.new(0, 0.06, 0) -- the model's origin = top of the deck
    model.PrimaryPart = deck
    fixed(model, deck, "Grip", V(1.42, 0.02, 2.6), CFrame.new(0, 0.065, 0), GRIP, M.Sand)
    -- kicktails tipped up at both ends, each ending in a round nose (a flat disc)
    for _, side in { -1, 1 } do
        local hinge = CFrame.new(0, 0, side * 1.3) * CFrame.Angles(-side * math.rad(18), 0, 0)
        local tail = hinge * CFrame.new(0, 0, side * 0.15)
        fixed(model, deck, "Tail", V(1.5, 0.12, 0.3), tail, color, M.Wood)
        local nose = hinge * CFrame.new(0, 0, side * 0.3) * CFrame.Angles(0, 0, math.rad(90))
        fixed(model, deck, "Nose", V(0.12, 1.5, 1.5), nose, color, M.Wood, Enum.PartType.Cylinder)
        fixed(model, deck, "NoseGrip", V(0.02, 1.42, 1.42), nose * CFrame.new(0.065, 0, 0), GRIP, M.Sand, Enum.PartType.Cylinder)
    end
    -- a stripe under the deck
    fixed(model, deck, "Stripe", V(0.5, 0.02, 2.4), CFrame.new(0, -0.065, 0), RGB(255, 196, 61), M.Neon)
    -- trucks and wheels (the wheels' bottoms are Config.Ride.Kinds.Skateboard.Lift under the top)
    for _, z in { -1.0, 1.0 } do
        fixed(model, deck, "Baseplate", V(0.5, 0.1, 0.45), CFrame.new(0, -0.11, z), METAL, M.Metal)
        fixed(model, deck, "Hanger", V(1.2, 0.14, 0.16), CFrame.new(0, -0.24, z), METAL, M.Metal)
        for _, x in { -0.64, 0.64 } do
            wheel(model, deck, V(0.26, 0.42, 0.42), V(x, -0.41, z), RGB(120, 230, 255), RGB(240, 240, 240))
        end
    end
end

local function scooter(model: Model, color: Color3)
    local deck = newPart(model, "Deck", V(1.1, 0.18, 2.9), DARK, M.Metal)
    deck.CFrame = CFrame.new(0, -0.09, 0)
    deck.PivotOffset = CFrame.new(0, 0.09, 0)
    model.PrimaryPart = deck
    fixed(model, deck, "Grip", V(1.0, 0.02, 2.6), CFrame.new(0, 0.1, 0.05), GRIP, M.Sand)
    fixed(model, deck, "Trim", V(1.14, 0.06, 2.94), CFrame.new(0, 0, 0), color, M.SmoothPlastic)
    fixed(model, deck, "Battery", V(0.7, 0.2, 1.7), CFrame.new(0, -0.27, 0), BLACK)
    fixed(model, deck, "BatteryLed", V(0.05, 0.06, 0.6), CFrame.new(0.36, -0.25, 0.2), RGB(80, 255, 140), M.Neon)
    -- rear: wheel, fender and a red light
    wheel(model, deck, V(0.28, 0.76, 0.76), V(0, -0.32, 1.72), TYRE, METAL)
    fixed(model, deck, "Fender", V(0.4, 0.08, 0.95), CFrame.new(0, 0.12, 1.75) * CFrame.Angles(math.rad(-8), 0, 0), color)
    fixed(model, deck, "TailLight", V(0.3, 0.1, 0.06), CFrame.new(0, 0.12, 2.24), RGB(255, 40, 40), M.Neon)
    fixed(model, deck, "Neck", V(0.5, 0.18, 0.5), CFrame.new(0, -0.05, -1.5), DARK, M.Metal)
    -- front: wheel, fork, stem up to the handlebar (where an R15 warden's hands are with
    -- the arms reaching forward, RideController)
    wheel(model, deck, V(0.28, 0.76, 0.76), V(0, -0.32, -1.78), TYRE, METAL)
    local bottom = V(0, -0.1, -1.72)
    local bar = V(0, 3.85, -1.95)
    local length = (bar - bottom).Magnitude
    local stem = CFrame.lookAt((bottom + bar) / 2, bar) * CFrame.Angles(math.rad(90), 0, 0)
    fixed(model, deck, "Stem", V(0.2, length, 0.2), stem, METAL, M.Metal)
    fixed(model, deck, "StemCover", V(0.3, length * 0.45, 0.3), stem * CFrame.new(0, -length * 0.22, 0), color)
    for _, x in { -0.18, 0.18 } do
        fixed(model, deck, "Fork", V(0.08, 0.7, 0.12), CFrame.new(x, -0.12, -1.78), METAL, M.Metal)
    end
    fixed(model, deck, "FrontFender", V(0.4, 0.06, 0.7), CFrame.new(0, 0.18, -1.8), color)
    fixed(model, deck, "Headlight", V(0.26, 0.2, 0.08), CFrame.lookAt((bottom + bar) / 2 + V(0, 0.4, -0.12), (bottom + bar) / 2 + V(0, 0.4, -2)), RGB(255, 250, 220), M.Neon)
    fixed(model, deck, "Bar", V(1.9, 0.14, 0.14), CFrame.new(bar), METAL, M.Metal)
    for _, x in { -0.8, 0.8 } do
        fixed(model, deck, "Grip", V(0.38, 0.2, 0.2), CFrame.new(bar + V(x, 0, 0)), BLACK, M.Fabric)
    end
    fixed(model, deck, "Display", V(0.42, 0.06, 0.26), CFrame.new(bar + V(0, 0.1, 0.1)) * CFrame.Angles(math.rad(-25), 0, 0), BLACK)
    fixed(model, deck, "Screen", V(0.34, 0.02, 0.18), CFrame.new(bar + V(0, 0.14, 0.1)) * CFrame.Angles(math.rad(-25), 0, 0), RGB(80, 220, 255), M.Neon)
end

function RideBuilder.build(kind: string, color: Color3?): Model
    local model = Instance.new("Model")
    model.Name = "Ride_" .. kind
    if kind == "Scooter" then
        scooter(model, color or RGB(52, 120, 246))
    else
        skateboard(model, color or RGB(220, 70, 60))
    end
    return model
end

return RideBuilder
