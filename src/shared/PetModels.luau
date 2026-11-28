--!nonstrict
--[[
    PetModels - builds the pets of Shared/Gear (Look = "Cone", "Pigeon" ...) out of plain parts,
    so no uploaded meshes are needed. Used by PetController (the pets that follow players)
    and by the store / Upgrades previews (ViewportFrames).

        local model = PetModels.build("Pup")   -- Model, PrimaryPart "Root" at the pet's centre

    The pet faces -Z. Parts are anchored and never collide. Attributes the animator reads:
      model  Height  studs from Root down to the pet's feet
      part   Flap = 1 / -1  a wing (rotates around its own Z axis)
             Wag = true     a tail (swings around Y)
]]

local PetModels = {}

local RGB = Color3.fromRGB
local WHITE = RGB(255, 255, 255)
local BLACK = RGB(18, 18, 22)

local function base(part, color, material)
    part.Anchored = true
    part.CanCollide = false
    part.CanQuery = false
    part.CanTouch = false
    part.Massless = true
    part.CastShadow = false
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    return part
end

-- A plain block / ball / cylinder. cf is relative to the pet's centre.
local function part(model, size, cf, color, material, shape)
    local p = base(Instance.new("Part"), color, material)
    p.Shape = shape or Enum.PartType.Block
    p.Size = size
    p.CFrame = cf
    p.Parent = model
    return p
end

-- An ellipsoid (a block with a sphere mesh): bodies, heads, wings.
local function blob(model, size, cf, color, material)
    local p = part(model, size, cf, color, material)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.Sphere
    mesh.Parent = p
    return p
end

local function ball(model, diameter, position, color, material)
    return part(model, Vector3.new(diameter, diameter, diameter), CFrame.new(position), color, material, Enum.PartType.Ball)
end

-- A cylinder standing up (Roblox cylinders lie along X).
local function post(model, length, diameter, position, color, material, tilt)
    return part(model, Vector3.new(length, diameter, diameter), CFrame.new(position) * (tilt or CFrame.identity) * CFrame.Angles(0, 0, math.rad(90)), color, material, Enum.PartType.Cylinder)
end

local function eyes(model, y, z, spread, size)
    for _, side in { -1, 1 } do
        ball(model, size, Vector3.new(side * spread, y, z), BLACK)
        ball(model, size * 0.4, Vector3.new(side * spread - size * 0.12, y + size * 0.18, z - size * 0.42), WHITE, Enum.Material.Neon)
    end
end

local function light(model, color, range)
    local holder = model:FindFirstChild("Root")
    local pointLight = Instance.new("PointLight")
    pointLight.Color = color
    pointLight.Range = range or 8
    pointLight.Brightness = 1.5
    pointLight.Shadows = false
    pointLight.Parent = holder
end

local function particles(parent, texture, color, rate, speed, size, up)
    local emitter = Instance.new("ParticleEmitter")
    emitter.Texture = texture
    emitter.Color = ColorSequence.new(color)
    emitter.Rate = rate
    emitter.Lifetime = NumberRange.new(0.4, 0.8)
    emitter.Speed = NumberRange.new(speed * 0.5, speed)
    emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size), NumberSequenceKeypoint.new(1, 0) })
    emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
    emitter.Acceleration = Vector3.new(0, up or 0, 0)
    emitter.LightEmission = 1
    emitter.SpreadAngle = Vector2.new(30, 30)
    emitter.Parent = parent
    return emitter
end

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"

-- Looks ---------------------------------------------------------------------------------

local LOOKS = {}

function LOOKS.Cone(m)
    local orange, stripe = RGB(255, 120, 20), RGB(245, 245, 245)
    part(m, Vector3.new(2, 0.3, 2), CFrame.new(0, -1.05, 0), RGB(40, 40, 44))
    post(m, 0.75, 1.6, Vector3.new(0, -0.55, 0), orange)
    post(m, 0.7, 1.25, Vector3.new(0, 0.15, 0), orange)
    post(m, 0.6, 0.9, Vector3.new(0, 0.8, 0), orange)
    ball(m, 0.75, Vector3.new(0, 1.15, 0), orange)
    post(m, 0.24, 1.48, Vector3.new(0, -0.18, 0), stripe, Enum.Material.SmoothPlastic)
    post(m, 0.22, 1.1, Vector3.new(0, 0.5, 0), stripe, Enum.Material.SmoothPlastic)
    eyes(m, 0.2, -0.58, 0.26, 0.26)
    for _, side in { -1, 1 } do
        ball(m, 0.16, Vector3.new(side * 0.45, 0.02, -0.5), RGB(255, 150, 170))
    end
    return 1.2
end

local function bird(m, colors, wingSize, scale)
    blob(m, Vector3.new(1.35, 1.25, 1.8) * scale, CFrame.new(0, 0, 0), colors.Body, colors.Material)
    blob(m, Vector3.new(1.05, 0.95, 1.15) * scale, CFrame.new(0, -0.18 * scale, -0.35 * scale), colors.Belly, colors.Material)
    blob(m, Vector3.new(1, 1, 1) * scale, CFrame.new(0, 0.72 * scale, -0.72 * scale), colors.Head, colors.Material)
    blob(m, Vector3.new(0.3, 0.24, 0.55) * scale, CFrame.new(0, 0.62 * scale, -1.28 * scale) * CFrame.Angles(math.rad(-10), 0, 0), colors.Beak)
    eyes(m, 0.86 * scale, -1.1 * scale, 0.28 * scale, 0.18 * scale)
    for _, side in { -1, 1 } do
        local wing = blob(m, Vector3.new(0.22, wingSize.X, wingSize.Y) * scale, CFrame.new(side * 0.72 * scale, 0.15 * scale, 0.1 * scale) * CFrame.Angles(0, 0, side * math.rad(-12)), colors.Wing, colors.WingMaterial or colors.Material)
        wing:SetAttribute("Flap", side)
    end
    local tail = blob(m, Vector3.new(0.75, 0.14, 0.9) * scale, CFrame.new(0, 0.2 * scale, 1.05 * scale) * CFrame.Angles(math.rad(18), 0, 0), colors.Tail or colors.Wing, colors.WingMaterial or colors.Material)
    tail:SetAttribute("Wag", true)
    return 0.7 * scale
end

function LOOKS.Pigeon(m)
    local height = bird(m, { Body = RGB(150, 156, 168), Belly = RGB(185, 190, 200), Head = RGB(120, 126, 140), Beak = RGB(70, 70, 76), Wing = RGB(110, 116, 128) }, Vector2.new(0.85, 1.35), 1)
    blob(m, Vector3.new(1.02, 0.36, 1.02), CFrame.new(0, 0.38, -0.62), RGB(70, 170, 140), Enum.Material.Metal)
    return height
end

function LOOKS.Eagle(m)
    local height = bird(m, { Body = RGB(110, 70, 40), Belly = RGB(130, 86, 50), Head = WHITE, Beak = RGB(255, 200, 40), Wing = RGB(80, 50, 30), Tail = WHITE }, Vector2.new(1.05, 1.9), 1.15)
    blob(m, Vector3.new(0.5, 0.2, 0.3), CFrame.new(0, 1.05, -1.0), RGB(240, 240, 240)) -- brow
    return height
end

function LOOKS.Phoenix(m)
    local height = bird(m, {
        Body = RGB(255, 90, 30), Belly = RGB(255, 170, 40), Head = RGB(255, 130, 30), Beak = RGB(255, 220, 80),
        Wing = RGB(255, 60, 30), Tail = RGB(255, 200, 40), Material = Enum.Material.SmoothPlastic, WingMaterial = Enum.Material.Neon,
    }, Vector2.new(1.1, 2), 1.1)
    for i = -1, 1 do
        local feather = blob(m, Vector3.new(0.22, 0.14, 1.6), CFrame.new(i * 0.3, 0.1, 1.6) * CFrame.Angles(math.rad(25), math.rad(i * 18), 0), RGB(255, 220, 60), Enum.Material.Neon)
        feather:SetAttribute("Wag", true)
    end
    for _, side in { -1, 1 } do
        post(m, 0.4, 0.12, Vector3.new(side * 0.15, 1.45, -0.7), RGB(255, 220, 80), Enum.Material.Neon, CFrame.Angles(math.rad(-20), 0, side * math.rad(15)))
    end
    light(m, RGB(255, 140, 40), 10)
    particles(m.Root, FIRE, RGB(255, 140, 40), 14, 2, 0.8, 3)
    return height
end

local function quadruped(m, colors, scale)
    scale = scale or 1
    local s = function(x, y, z)
        return Vector3.new(x, y, z) * scale
    end
    blob(m, s(1.3, 1.15, 1.9), CFrame.new(0, 0, 0), colors.Body, colors.Material)
    blob(m, s(1.2, 1.1, 1.1), CFrame.new(s(0, 0.75, -1)), colors.Head or colors.Body, colors.Material)
    blob(m, s(0.65, 0.48, 0.55), CFrame.new(s(0, 0.58, -1.5)), colors.Snout or colors.Body, colors.Material)
    ball(m, 0.2 * scale, s(0, 0.72, -1.78), colors.Nose or BLACK)
    eyes(m, 0.95 * scale, -1.48 * scale, 0.27 * scale, 0.2 * scale)
    for _, x in { -0.4, 0.4 } do
        for _, z in { -0.55, 0.55 } do
            post(m, 0.65 * scale, 0.38 * scale, s(x, -0.6, z), colors.Legs or colors.Body, colors.LegMaterial or colors.Material)
        end
    end
    return 0.92 * scale
end

function LOOKS.Pup(m)
    local brown, dark = RGB(205, 150, 90), RGB(120, 76, 40)
    local height = quadruped(m, { Body = brown, Snout = RGB(240, 215, 180), Legs = brown })
    for _, side in { -1, 1 } do
        blob(m, Vector3.new(0.3, 0.65, 0.42), CFrame.new(side * 0.55, 0.95, -0.85) * CFrame.Angles(0, 0, side * math.rad(25)), dark)
    end
    local tail = blob(m, Vector3.new(0.24, 0.24, 0.75), CFrame.new(0, 0.45, 1.05) * CFrame.Angles(math.rad(35), 0, 0), brown)
    tail:SetAttribute("Wag", true)
    blob(m, Vector3.new(1.32, 0.3, 0.5), CFrame.new(0, 0.32, -0.55), RGB(220, 40, 40)) -- collar
    ball(m, 0.22, Vector3.new(0, 0.12, -0.82), RGB(255, 210, 60), Enum.Material.Metal) -- tag
    return height
end

function LOOKS.Cat(m)
    local fur, stripe = RGB(255, 160, 70), RGB(205, 105, 30)
    local height = quadruped(m, { Body = fur, Snout = RGB(255, 225, 190), Nose = RGB(255, 120, 150), Legs = fur })
    for _, side in { -1, 1 } do
        local ear = base(Instance.new("WedgePart"), fur)
        ear.Size = Vector3.new(0.14, 0.5, 0.42)
        ear.CFrame = CFrame.new(side * 0.36, 1.42, -0.95)
        ear.Parent = m
        blob(m, Vector3.new(1.34, 0.3, 0.3), CFrame.new(0, 0.42, side * 0.42), stripe) -- back stripes
    end
    local tail = blob(m, Vector3.new(0.22, 1.25, 0.22), CFrame.new(0, 0.75, 1.0) * CFrame.Angles(math.rad(-25), 0, 0), fur)
    tail:SetAttribute("Wag", true)
    return height
end

function LOOKS.Unicorn(m)
    local height = quadruped(m, { Body = RGB(250, 248, 255), Snout = RGB(255, 225, 240), Nose = RGB(255, 140, 190), Legs = RGB(250, 248, 255) }, 1.1)
    local rainbow = { RGB(255, 90, 120), RGB(255, 180, 60), RGB(255, 240, 90), RGB(90, 220, 140), RGB(90, 160, 255), RGB(190, 110, 255) }
    for i, color in rainbow do
        blob(m, Vector3.new(0.3, 0.42, 0.4), CFrame.new(0, 1.55 - i * 0.12, -0.75 + i * 0.22), color, Enum.Material.Neon)
    end
    for i = 0, 2 do
        post(m, 0.32, 0.26 - i * 0.07, Vector3.new(0, 1.5 + i * 0.28, -1.45 - i * 0.1), RGB(255, 210, 90), Enum.Material.Neon, CFrame.Angles(math.rad(-20), 0, 0))
    end
    for i, color in { rainbow[1], rainbow[3], rainbow[5] } do
        local tail = blob(m, Vector3.new(0.28, 0.28, 0.9), CFrame.new((i - 2) * 0.12, 0.3 - i * 0.1, 1.2) * CFrame.Angles(math.rad(-30), 0, 0), color, Enum.Material.Neon)
        tail:SetAttribute("Wag", true)
    end
    particles(m.Root, SPARKLE, RGB(255, 200, 255), 6, 1, 0.35, 0.5)
    return height
end

function LOOKS.Dragon(m)
    local green, belly, wing = RGB(60, 190, 110), RGB(255, 210, 90), RGB(150, 80, 230)
    local height = quadruped(m, { Body = green, Snout = green, Nose = RGB(20, 70, 40), Legs = RGB(40, 150, 90) }, 1.05)
    blob(m, Vector3.new(1, 0.9, 1.3), CFrame.new(0, -0.2, -0.2), belly)
    for _, side in { -1, 1 } do
        post(m, 0.5, 0.16, Vector3.new(side * 0.32, 1.5, -0.8), RGB(250, 245, 230), Enum.Material.SmoothPlastic, CFrame.Angles(math.rad(25), 0, side * math.rad(-20)))
        local w = blob(m, Vector3.new(0.14, 1.3, 1.7), CFrame.new(side * 0.95, 0.65, 0.15) * CFrame.Angles(0, 0, side * math.rad(-35)), wing, Enum.Material.Neon)
        w.Transparency = 0.15
        w:SetAttribute("Flap", side)
    end
    local tail = blob(m, Vector3.new(0.42, 0.38, 1.5), CFrame.new(0, 0.05, 1.45) * CFrame.Angles(math.rad(15), 0, 0), green)
    tail:SetAttribute("Wag", true)
    for i = 0, 2 do
        local spike = base(Instance.new("WedgePart"), belly)
        spike.Size = Vector3.new(0.1, 0.3, 0.35)
        spike.CFrame = CFrame.new(0, 0.62 - i * 0.05, -0.2 + i * 0.45)
        spike.Parent = m
    end
    light(m, RGB(120, 255, 170), 8)
    return height
end

function LOOKS.Bot(m)
    local metal = RGB(200, 206, 216)
    part(m, Vector3.new(1.4, 1.3, 1.3), CFrame.new(0, 0, 0), metal, Enum.Material.Metal)
    part(m, Vector3.new(1.05, 0.72, 0.06), CFrame.new(0, 0.08, -0.67), RGB(40, 220, 255), Enum.Material.Neon)
    for _, side in { -1, 1 } do
        part(m, Vector3.new(0.18, 0.28, 0.06), CFrame.new(side * 0.22, 0.12, -0.71), BLACK)
        post(m, 0.5, 0.45, Vector3.new(side * 0.78, 0.05, 0), RGB(90, 96, 110), Enum.Material.Metal, CFrame.Angles(0, 0, math.rad(90)))
    end
    part(m, Vector3.new(0.4, 0.06, 0.06), CFrame.new(0, -0.14, -0.71), BLACK)
    post(m, 0.5, 0.1, Vector3.new(0, 0.9, 0), RGB(90, 96, 110), Enum.Material.Metal)
    ball(m, 0.26, Vector3.new(0, 1.2, 0), RGB(255, 60, 60), Enum.Material.Neon)
    post(m, 0.25, 0.8, Vector3.new(0, -0.75, 0), RGB(60, 160, 255), Enum.Material.Neon)
    local thruster = Instance.new("Attachment")
    thruster.Position = Vector3.new(0, -0.9, 0)
    thruster.Parent = m.Root
    particles(thruster, SPARKLE, RGB(80, 200, 255), 18, 3, 0.35, -6)
    light(m, RGB(60, 200, 255), 7)
    return 0.9
end

function LOOKS.Ghost(m)
    local body = blob(m, Vector3.new(1.6, 1.8, 1.5), CFrame.new(0, 0.1, 0), RGB(235, 240, 255))
    body.Transparency = 0.2
    for i = -1, 1 do
        local tuft = blob(m, Vector3.new(0.55, 0.55, 0.55), CFrame.new(i * 0.5, -0.75, 0.05), RGB(235, 240, 255))
        tuft.Transparency = 0.2
        tuft:SetAttribute("Wag", true)
    end
    for _, side in { -1, 1 } do
        blob(m, Vector3.new(0.26, 0.4, 0.1), CFrame.new(side * 0.3, 0.4, -0.72), BLACK)
        local arm = blob(m, Vector3.new(0.3, 0.6, 0.3), CFrame.new(side * 0.85, -0.05, -0.1) * CFrame.Angles(0, 0, side * math.rad(40)), RGB(235, 240, 255))
        arm.Transparency = 0.2
        arm:SetAttribute("Flap", side)
    end
    blob(m, Vector3.new(0.3, 0.22, 0.1), CFrame.new(0, 0.02, -0.72), BLACK)
    light(m, RGB(170, 200, 255), 9)
    return 1
end

PetModels.Looks = LOOKS

function PetModels.build(look)
    local builder = LOOKS[look] or LOOKS.Cone
    local model = Instance.new("Model")
    model.Name = "Pet_" .. (look or "Cone")
    local root = base(Instance.new("Part"), WHITE)
    root.Name = "Root"
    root.Size = Vector3.new(0.2, 0.2, 0.2)
    root.Transparency = 1
    root.CFrame = CFrame.identity
    root.Parent = model
    model.PrimaryPart = root
    model:SetAttribute("Height", builder(model))
    return model
end

return PetModels
