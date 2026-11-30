--!nonstrict
--[[
    PetModels - builds the pets of Shared/Gear (Look = "Cone", "Pigeon" ...) out of plain parts,
    so no uploaded meshes are needed. Used by PetController (the pets that follow players)
    and by the store / Upgrades previews (static ViewportFrames, Client/Util/PetPreview).

        local model = PetModels.build("Pup")   -- Model, PrimaryPart "Root" at the pet's centre

    Every pet is a little chibi: big head, big shiny eyes, short body, two or three colours and
    a warden touch (hi-vis vest, cap, ticket). Higher tiers add flair: Epic a soft glow and
    sparkles, Legendary neon parts and a light, Mythic fire, embers and orbiting sparks.

    The pet faces -Z. Parts are anchored and never collide. Attributes the animator reads:
      model  Height  studs from Root down to the pet's feet
      part   Flap = 1 / -1  a wing or arm (rotates around its own Z axis)
             Wag = true     a tail (swings around Y)
             Hinge = Vector3   the point (in the part's own space) Flap / Wag turn around
             Orbit = number    circles the pet's centre (radians per second)
    Keep a pet under ~40 parts: PetController moves every part of every pet each frame.
]]

local PetModels = {}

local RGB = Color3.fromRGB
local V3, CF, ANG, rad = Vector3.new, CFrame.new, CFrame.Angles, math.rad
local WHITE = RGB(255, 255, 255)
local BLACK = RGB(24, 24, 30)
local BLUSH = RGB(255, 138, 160)
local HIVIS = RGB(255, 222, 40)
local REFLECT = RGB(214, 220, 228)
local GOLD = RGB(255, 200, 60)
local NEON, FOIL, METAL = Enum.Material.Neon, Enum.Material.Foil, Enum.Material.Metal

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
    return part(model, V3(diameter, diameter, diameter), CF(position), color, material, Enum.PartType.Ball)
end

-- A cylinder whose axis is the cf's Y axis (Roblox cylinders lie along X).
local function cyl(model, length, diameter, cf, color, material)
    return part(model, V3(length, diameter, diameter), cf * ANG(0, 0, rad(90)), color, material, Enum.PartType.Cylinder)
end

local function wedge(model, size, cf, color, material)
    local p = base(Instance.new("WedgePart"), color, material)
    p.Size = size
    p.CFrame = cf
    p.Parent = model
    return p
end

-- Turn `p` around the pet-space point `pivot` when it flaps / wags.
local function hinge(p, pivot)
    p:SetAttribute("Hinge", p.CFrame:PointToObjectSpace(pivot))
    return p
end

-- z of the front (-Z) surface of an ellipsoid (centre c, size s) at pet-space x, y.
local function front(c, s, x, y)
    local a = 1 - ((x - c.X) / (s.X / 2)) ^ 2 - ((y - c.Y) / (s.Y / 2)) ^ 2
    return c.Z - (s.Z / 2) * math.sqrt(math.max(a, 0))
end

-- Big shiny eyes: a dark oval and a white highlight each.
local function eyes(model, spread, y, z, size, color)
    for _, side in { -1, 1 } do
        blob(model, V3(size, size * 1.2, size * 0.5), CF(side * spread, y, z), color or BLACK)
        ball(model, size * 0.36, V3(side * spread - size * 0.17, y + size * 0.27, z - size * 0.2), WHITE, NEON)
    end
end

local function blush(model, spread, y, z, size)
    for _, side in { -1, 1 } do
        blob(model, V3(size, size * 0.6, size * 0.3), CF(side * spread, y, z), BLUSH)
    end
end

local function light(model, color, range, brightness)
    local pointLight = Instance.new("PointLight")
    pointLight.Color = color
    pointLight.Range = range or 8
    pointLight.Brightness = brightness or 1.2
    pointLight.Shadows = false
    pointLight.Parent = model:FindFirstChild("Root")
    return pointLight
end

local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local function sequence(colors)
    local keys = {}
    for index, color in colors do
        table.insert(keys, ColorSequenceKeypoint.new((index - 1) / math.max(#colors - 1, 1), color))
    end
    return ColorSequence.new(keys)
end

-- A small emitter on the pet (o: Texture, Colors, Rate, Life, Speed, Size, Up, Spread, At, Emission).
local function particles(model, o)
    local holder = Instance.new("Attachment")
    holder.Position = o.At or Vector3.zero
    holder.Parent = model:FindFirstChild("Root")
    local emitter = Instance.new("ParticleEmitter")
    emitter.Texture = o.Texture or SPARKLE
    emitter.Color = sequence(o.Colors)
    emitter.Rate = o.Rate or 6
    emitter.Lifetime = NumberRange.new((o.Life or 0.8) * 0.6, o.Life or 0.8)
    emitter.Speed = NumberRange.new((o.Speed or 1) * 0.5, o.Speed or 1)
    local size = o.Size or 0.4
    emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size * 0.4), NumberSequenceKeypoint.new(0.3, size), NumberSequenceKeypoint.new(1, 0) })
    emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, o.Fade or 0.1), NumberSequenceKeypoint.new(0.7, (o.Fade or 0.1) + 0.2), NumberSequenceKeypoint.new(1, 1) })
    emitter.Acceleration = V3(0, o.Up or 0, 0)
    emitter.LightEmission = o.Emission or 0.8
    emitter.LightInfluence = 0
    emitter.SpreadAngle = Vector2.new(o.Spread or 180, o.Spread or 180)
    emitter.RotSpeed = NumberRange.new(-60, 60)
    emitter.Rotation = NumberRange.new(0, 360)
    emitter.Parent = holder
    return emitter
end

-- Small neon sparks circling the pet (Mythic / Legendary flair).
local function orbiters(model, colors, radius, y, speed)
    for index, color in colors do
        local angle = (index - 1) / #colors * math.pi * 2
        local spark = ball(model, 0.2, V3(math.cos(angle) * radius, y + (index % 2) * 0.3, math.sin(angle) * radius), color, NEON)
        spark:SetAttribute("Orbit", speed)
    end
end

-- The warden touch: a tiny cap on top of a head.
local function cap(model, cf, scale, color)
    cyl(model, 0.26 * scale, 0.9 * scale, cf, color or RGB(30, 40, 72))
    part(model, V3(0.7, 0.07, 0.42) * scale, cf * CF(0, -0.1 * scale, -0.56 * scale) * ANG(rad(-8), 0, 0), RGB(18, 22, 40))
    part(model, V3(0.22, 0.2, 0.05) * scale, cf * CF(0, 0.02 * scale, -0.46 * scale), GOLD, METAL)
end

local LOOKS = {}

-- Commons -------------------------------------------------------------------------------

function LOOKS.Cone(m)
    local orange, deep = RGB(255, 122, 24), RGB(226, 92, 10)
    part(m, V3(2, 0.24, 2), CF(0, -0.96, 0), RGB(44, 46, 54))
    local diameters = { 1.7, 1.5, 1.3, 1.05, 0.8, 0.55 }
    for index, diameter in diameters do
        local banded = index == 4
        cyl(m, 0.37, diameter, CF(0, -0.66 + (index - 1) * 0.36, 0), if banded then WHITE else orange)
    end
    cyl(m, 0.1, 1.74, CF(0, -0.8, 0), WHITE)
    ball(m, 0.56, V3(0, 1.3, 0), deep)
    ball(m, 0.3, V3(0, 1.58, 0), RGB(255, 190, 40), NEON) -- amber beacon
    eyes(m, 0.3, -0.02, -0.7, 0.36)
    blush(m, 0.54, -0.24, -0.68, 0.24)
    blob(m, V3(0.3, 0.12, 0.1), CF(0, -0.32, -0.77), BLACK) -- smile
    for _, side in { -1, 1 } do
        local arm = blob(m, V3(0.56, 0.26, 0.26), CF(side * 0.98, -0.3, -0.1) * ANG(0, 0, side * rad(-20)), deep)
        arm:SetAttribute("Flap", side)
        hinge(arm, V3(side * 0.72, -0.24, -0.1))
    end
    return 1.08
end

-- Chibi bird: round body, big head, flat wings that flap from the shoulder.
local function bird(m, c)
    local bodyC, bodyS = V3(0, -0.2, 0.25), V3(1.35, 1.25, 1.6)
    local headC, headS = V3(0, 0.6, -0.45), V3(1.32, 1.22, 1.22)
    local function face(x, y)
        return front(headC, headS, x, y)
    end
    blob(m, bodyS, CF(bodyC), c.Body)
    blob(m, V3(1, 0.9, 1), CF(0, -0.34, -0.14), c.Belly)
    blob(m, headS, CF(headC), c.Head)
    eyes(m, 0.34, 0.68, face(0.34, 0.68) - 0.02, 0.32)
    blob(m, V3(0.36, 0.28, 0.52), CF(0, 0.42, face(0, 0.42) - 0.12) * ANG(rad(-8), 0, 0), c.Beak)
    local span, chord = c.Span or 1.3, c.Chord or 0.95
    for _, side in { -1, 1 } do
        local shoulder = V3(side * 0.5, 0.08, 0.25)
        local rest = ANG(0, 0, side * rad(16)) * ANG(rad(32), 0, 0)
        local wing = blob(m, V3(span, 0.26, chord), CF(shoulder) * rest * CF(side * span * 0.45, 0, 0.05), c.Wing, c.WingMaterial)
        wing:SetAttribute("Flap", side)
        hinge(wing, shoulder)
        if c.Tip then
            local tip = blob(m, V3(span * 0.62, 0.2, chord * 0.8), CF(shoulder) * rest * CF(side * span * 0.82, -0.02, 0.2), c.Tip, c.WingMaterial)
            tip:SetAttribute("Flap", side)
            hinge(tip, shoulder)
        end
        ball(m, 0.24, V3(side * 0.28, -0.84, 0.05), c.Feet)
    end
    if c.Tail then
        local tail = blob(m, V3(0.8, 0.16, 0.95), CF(0, -0.05, 1.2) * ANG(rad(16), 0, 0), c.Tail, c.WingMaterial)
        tail:SetAttribute("Wag", true)
        hinge(tail, V3(0, -0.05, 0.85))
    end
    return face, 0.96
end

function LOOKS.Pigeon(m)
    local face, height = bird(m, {
        Body = RGB(152, 160, 180), Belly = RGB(204, 210, 222), Head = RGB(128, 136, 158), Beak = RGB(255, 176, 96),
        Wing = RGB(108, 116, 140), Tip = RGB(72, 78, 100), Tail = RGB(96, 104, 126), Feet = RGB(255, 132, 150),
    })
    blob(m, V3(1.16, 0.4, 1.1), CF(0, 0.16, -0.32) * ANG(rad(-14), 0, 0), RGB(60, 196, 160), METAL) -- shimmering neck
    blob(m, V3(1.1, 0.26, 1.04), CF(0, 0.0, -0.26) * ANG(rad(-14), 0, 0), RGB(170, 110, 230), METAL)
    blob(m, V3(1.4, 0.62, 1.05), CF(0, -0.38, 0.38), HIVIS) -- hi-vis vest
    blob(m, V3(1.43, 0.14, 1.08), CF(0, -0.38, 0.38), REFLECT, FOIL)
    blush(m, 0.52, 0.46, face(0.52, 0.46) - 0.02, 0.22)
    cap(m, CF(0, 1.2, -0.42), 0.82)
    return height
end

function LOOKS.Eagle(m)
    local face, height = bird(m, {
        Body = RGB(124, 80, 44), Belly = RGB(158, 108, 62), Head = RGB(250, 250, 252), Beak = RGB(255, 196, 40),
        Wing = RGB(92, 58, 32), Tip = RGB(236, 220, 190), Tail = WHITE, Feet = RGB(255, 196, 40), Span = 1.6, Chord = 1.05,
    })
    ball(m, 0.2, V3(0, 0.26, face(0, 0.42) - 0.3), RGB(240, 170, 20)) -- hooked beak tip
    for _, side in { -1, 1 } do
        blob(m, V3(0.4, 0.12, 0.2), CF(side * 0.34, 0.9, face(0.34, 0.9) - 0.03) * ANG(0, 0, side * rad(24)), RGB(92, 58, 32)) -- brow
    end
    blob(m, V3(1.22, 0.36, 1.16), CF(0, 0.12, -0.3) * ANG(rad(-12), 0, 0), RGB(226, 48, 56)) -- scarf
    local tailEnd = blob(m, V3(0.3, 0.12, 0.7), CF(0.42, 0.0, 0.42) * ANG(rad(24), rad(20), 0), RGB(226, 48, 56))
    tailEnd:SetAttribute("Wag", true)
    hinge(tailEnd, V3(0.34, 0.06, 0.14))
    particles(m, { Colors = { WHITE, RGB(255, 236, 170) }, Rate = 4, Life = 0.9, Speed = 0.8, Size = 0.32, Up = 0.4 })
    light(m, RGB(255, 236, 190), 7, 0.8)
    return height
end

function LOOKS.Phoenix(m)
    local red, orange, yellow = RGB(255, 64, 32), RGB(255, 150, 30), RGB(255, 228, 90)
    local face, height = bird(m, {
        Body = RGB(255, 98, 36), Belly = RGB(255, 196, 70), Head = RGB(255, 132, 40), Beak = RGB(255, 226, 110),
        Wing = red, Tip = orange, WingMaterial = NEON, Feet = RGB(255, 206, 80), Span = 1.55, Chord = 1.05,
    })
    blush(m, 0.52, 0.46, face(0.52, 0.46) - 0.02, 0.2)
    for _, side in { -1, 1 } do -- golden trailing feathers
        local shoulder = V3(side * 0.5, 0.08, 0.25)
        local feather = blob(m, V3(1.2, 0.12, 0.5), CF(shoulder) * ANG(0, side * rad(-24), side * rad(16)) * ANG(rad(32), 0, 0) * CF(side * 0.95, -0.04, 0.5), yellow, NEON)
        feather:SetAttribute("Flap", side)
        hinge(feather, shoulder)
    end
    for index, color in { orange, yellow, red, yellow, orange } do -- tail plumes
        local i = index - 3
        local plume = blob(m, V3(0.24, 0.14, 1.9 - math.abs(i) * 0.25), CF(0, -0.05, 0.85) * ANG(rad(22), rad(i * 16), 0) * CF(0, 0, 0.85), color, NEON)
        plume:SetAttribute("Wag", true)
        hinge(plume, V3(0, -0.05, 0.85))
    end
    for i = -1, 1 do -- crest
        blob(m, V3(0.16, 0.6 - math.abs(i) * 0.14, 0.16), CF(i * 0.2, 1.36 - math.abs(i) * 0.06, -0.3) * ANG(rad(24), 0, rad(-i * 20)), if i == 0 then yellow else orange, NEON)
    end
    particles(m, { Texture = FIRE, Colors = { yellow, orange, red }, Rate = 10, Life = 0.7, Speed = 1.5, Size = 0.9, Up = 2.5, Spread = 25, At = V3(0, -0.1, 1.5), Emission = 1 })
    particles(m, { Colors = { yellow, orange }, Rate = 7, Life = 1.1, Speed = 1.2, Size = 0.3, Up = 1.5, Emission = 1 })
    orbiters(m, { yellow, RGB(255, 120, 200), orange }, 1.9, 0.1, 2.4)
    light(m, RGB(255, 150, 50), 11, 1.6)
    return height
end

-- Chibi four-legged pet: big head, small body, stubby legs. Returns face(x, y) and the height.
local function chibi(m, c)
    local headC, headS = V3(0, 0.5, -0.5), V3(1.62, 1.46, 1.46)
    local function face(x, y)
        return front(headC, headS, x, y)
    end
    blob(m, V3(1.16, 1.02, 1.5), CF(0, -0.3, 0.42), c.Body)
    if c.Belly then
        blob(m, V3(0.86, 0.7, 1.1), CF(0, -0.5, 0.3), c.Belly)
    end
    blob(m, headS, CF(headC), c.Head or c.Body)
    for _, x in { -0.36, 0.36 } do
        for _, z in { -0.02, 0.84 } do
            cyl(m, 0.5, 0.38, CF(x, -0.84, z), c.Legs or c.Body)
            if c.Feet then
                cyl(m, 0.14, 0.42, CF(x, -1.03, z), c.Feet, c.FeetMaterial)
            end
        end
    end
    return face, 1.1
end

-- Rares -----------------------------------------------------------------------------------

function LOOKS.Pup(m)
    local fur, dark, cream = RGB(224, 166, 100), RGB(126, 80, 44), RGB(252, 232, 202)
    local face, height = chibi(m, { Body = fur, Belly = cream })
    local fz = face(0, 0.24)
    blob(m, V3(0.7, 0.5, 0.46), CF(0, 0.24, fz - 0.02), cream) -- muzzle
    ball(m, 0.24, V3(0, 0.4, fz - 0.24), BLACK)
    blob(m, V3(0.2, 0.1, 0.3), CF(0, 0.04, fz - 0.12) * ANG(rad(24), 0, 0), RGB(255, 112, 140)) -- tongue
    blob(m, V3(0.56, 0.62, 0.2), CF(0.4, 0.7, face(0.4, 0.7) + 0.05), dark) -- eye patch
    eyes(m, 0.4, 0.7, face(0.4, 0.7) - 0.03, 0.32)
    for _, side in { -1, 1 } do
        local ear = blob(m, V3(0.36, 0.86, 0.6), CF(side * 0.84, 0.56, -0.42) * ANG(0, 0, side * rad(12)), dark)
        ear:SetAttribute("Flap", side)
        hinge(ear, V3(side * 0.74, 1.0, -0.42))
    end
    blob(m, V3(1.24, 0.94, 0.86), CF(0, -0.28, 0.5), HIVIS) -- hi-vis vest
    blob(m, V3(1.27, 0.97, 0.16), CF(0, -0.28, 0.5), REFLECT, FOIL)
    blob(m, V3(1.05, 0.26, 1.0), CF(0, -0.14, -0.24) * ANG(rad(-28), 0, 0), RGB(40, 96, 220)) -- collar
    ball(m, 0.22, V3(0, -0.36, -0.66), GOLD, METAL)
    local tail = blob(m, V3(0.26, 0.26, 0.74), CF(0, 0.1, 1.3) * ANG(rad(42), 0, 0), fur)
    tail:SetAttribute("Wag", true)
    hinge(tail, V3(0, -0.1, 1.08))
    return height
end

function LOOKS.Cat(m)
    local fur, stripe, cream, pink = RGB(255, 160, 66), RGB(214, 104, 30), RGB(255, 238, 214), RGB(255, 140, 170)
    local face, height = chibi(m, { Body = fur, Belly = cream })
    local fz = face(0, 0.26)
    blob(m, V3(0.56, 0.36, 0.3), CF(0, 0.24, fz), cream)
    ball(m, 0.14, V3(0, 0.34, fz - 0.15), pink)
    eyes(m, 0.4, 0.66, face(0.4, 0.66) - 0.03, 0.34, RGB(30, 60, 40))
    blush(m, 0.62, 0.36, face(0.62, 0.36) - 0.02, 0.2)
    for _, side in { -1, 1 } do
        -- pointed ears: a wedge each, with a pink inside
        wedge(m, V3(0.22, 0.56, 0.5), CF(side * 0.5, 1.34, -0.5) * ANG(0, side * rad(90), 0), fur)
        wedge(m, V3(0.1, 0.34, 0.3), CF(side * 0.48, 1.3, -0.6) * ANG(0, side * rad(90), 0), pink)
        for index, tilt in { 8, -10 } do -- whiskers
            part(m, V3(0.5, 0.035, 0.035), CF(side * 0.62, 0.3 - index * 0.08, fz + 0.12) * ANG(0, side * rad(-18), side * rad(tilt)), WHITE)
        end
    end
    for index, z in { -0.62, -0.38, -0.14 } do -- tabby stripes on the head
        blob(m, V3(0.6 - index * 0.06, 0.12, 0.14), CF(0, 0.5 + 0.74 * math.sqrt(1 - ((z + 0.5) / 0.73) ^ 2) - 0.02, z), stripe)
    end
    blob(m, V3(1.2, 0.5, 0.2), CF(0, -0.16, 0.5), stripe)
    blob(m, V3(1.2, 0.5, 0.2), CF(0, -0.16, 0.86), stripe)
    blob(m, V3(1.04, 0.24, 1.0), CF(0, -0.14, -0.24) * ANG(rad(-28), 0, 0), RGB(60, 190, 240)) -- collar
    ball(m, 0.22, V3(0, -0.36, -0.66), GOLD, METAL) -- bell
    local tail = cyl(m, 1.1, 0.24, CF(0, 0.3, 1.26) * ANG(rad(-20), 0, 0), fur)
    tail:SetAttribute("Wag", true)
    hinge(tail, V3(0, -0.2, 1.1))
    local tip = ball(m, 0.3, V3(0, 0.84, 1.07), stripe)
    tip:SetAttribute("Wag", true)
    hinge(tip, V3(0, -0.2, 1.1))
    return height
end

-- Epics -----------------------------------------------------------------------------------

function LOOKS.Bot(m)
    local shell, dark, cyan = RGB(238, 242, 250), RGB(26, 32, 54), RGB(60, 226, 255)
    blob(m, V3(1.6, 1.56, 1.5), CF(0, 0.1, 0), shell)
    blob(m, V3(1.3, 0.86, 0.6), CF(0, 0.22, -0.5), dark, Enum.Material.Glass) -- visor
    for _, side in { -1, 1 } do
        blob(m, V3(0.26, 0.4, 0.12), CF(side * 0.3, 0.28, -0.8), cyan, NEON) -- eyes
        part(m, V3(0.2, 0.6, 0.6), CF(side * 0.8, 0.14, 0), RGB(54, 132, 255), nil, Enum.PartType.Cylinder) -- ears
        part(m, V3(0.08, 0.3, 0.3), CF(side * 0.9, 0.14, 0), cyan, NEON, Enum.PartType.Cylinder)
        local arm = blob(m, V3(0.5, 0.24, 0.24), CF(side * 0.98, -0.34, -0.1) * ANG(0, 0, side * rad(-30)), RGB(170, 180, 200), METAL)
        arm:SetAttribute("Flap", side)
        hinge(arm, V3(side * 0.74, -0.24, -0.1))
    end
    part(m, V3(0.26, 0.05, 0.05), CF(0, 0.03, -0.81), cyan, NEON) -- mouth
    cyl(m, 0.2, 1.5, CF(0, -0.36, 0), HIVIS) -- hi-vis belt
    part(m, V3(0.5, 0.03, 0.5), CF(0, -0.38, -0.86) * ANG(rad(38), 0, 0), WHITE) -- the ticket it prints
    part(m, V3(0.5, 0.035, 0.12), CF(0, -0.38, -0.86) * ANG(rad(38), 0, 0) * CF(0, 0, -0.1), RGB(255, 200, 40))
    cyl(m, 0.44, 0.08, CF(0, 1.06, 0), RGB(120, 130, 150), METAL) -- antenna
    ball(m, 0.28, V3(0, 1.36, 0), RGB(255, 190, 40), NEON)
    cyl(m, 0.24, 0.9, CF(0, -0.72, 0), RGB(70, 78, 100), METAL) -- thruster
    cyl(m, 0.1, 0.66, CF(0, -0.86, 0), cyan, NEON)
    orbiters(m, { cyan, RGB(255, 200, 40) }, 1.5, -0.2, 3)
    particles(m, { Colors = { cyan, RGB(60, 120, 255) }, Rate = 14, Life = 0.5, Speed = 3, Size = 0.36, Up = -4, Spread = 12, At = V3(0, -0.9, 0), Emission = 1 }).EmissionDirection = Enum.NormalId.Bottom
    light(m, cyan, 8, 1)
    return 0.95
end

function LOOKS.Ghost(m)
    local sheet, glow = RGB(238, 244, 255), RGB(150, 200, 255)
    local body = blob(m, V3(1.7, 1.8, 1.6), CF(0, 0.2, 0), sheet)
    body.Transparency = 0.12
    local core = blob(m, V3(1.0, 1.1, 0.9), CF(0, 0.1, 0.1), glow, NEON)
    core.Transparency = 0.55
    for index = 1, 5 do -- the wavy hem
        local angle = (index - 1) / 5 * math.pi * 2
        local tuft = blob(m, V3(0.62, 0.7, 0.62), CF(math.sin(angle) * 0.52, -0.62, math.cos(angle) * 0.46), sheet)
        tuft.Transparency = 0.12
        tuft:SetAttribute("Wag", true)
    end
    local bodyC, bodyS = V3(0, 0.2, 0), V3(1.7, 1.8, 1.6)
    eyes(m, 0.34, 0.44, front(bodyC, bodyS, 0.34, 0.44) - 0.02, 0.36)
    blush(m, 0.58, 0.14, front(bodyC, bodyS, 0.58, 0.14) - 0.02, 0.24)
    blob(m, V3(0.24, 0.3, 0.12), CF(0, 0.04, front(bodyC, bodyS, 0, 0.04) - 0.01), BLACK) -- "oooh"
    for _, side in { -1, 1 } do
        local arm = blob(m, V3(0.6, 0.34, 0.34), CF(side * 0.96, 0.0, -0.2) * ANG(0, 0, side * rad(24)), sheet)
        arm.Transparency = 0.12
        arm:SetAttribute("Flap", side)
        hinge(arm, V3(side * 0.7, -0.05, -0.2))
    end
    cap(m, CF(0, 1.12, 0) * ANG(0, 0, rad(-8)), 1)
    particles(m, { Colors = { WHITE, glow }, Rate = 6, Life = 1.2, Speed = 0.8, Size = 0.34, Up = 0.6 })
    light(m, glow, 9, 1.1)
    return 1
end

-- Legendaries -----------------------------------------------------------------------------

function LOOKS.Dragon(m)
    local green, deep, belly, wing = RGB(72, 204, 124), RGB(36, 150, 96), RGB(255, 226, 130), RGB(176, 96, 255)
    local face, height = chibi(m, { Body = green, Belly = belly, Legs = deep })
    local fz = face(0, 0.26)
    blob(m, V3(0.8, 0.56, 0.6), CF(0, 0.26, fz + 0.02), green) -- snout
    for _, side in { -1, 1 } do
        ball(m, 0.1, V3(side * 0.16, 0.38, fz - 0.26), RGB(20, 80, 50)) -- nostrils
        -- horns
        cyl(m, 0.42, 0.24, CF(side * 0.42, 1.26, -0.26) * ANG(rad(28), 0, side * rad(-16)), RGB(255, 244, 214))
        ball(m, 0.2, V3(side * 0.5, 1.46, -0.14), RGB(255, 244, 214))
        -- wings: an arm and a glowing membrane
        local shoulder = V3(side * 0.42, 0.12, 0.42)
        local rest = ANG(0, side * rad(-18), side * rad(46)) * ANG(rad(26), 0, 0)
        local arm = cyl(m, 1.3, 0.16, CF(shoulder) * rest * CF(side * 0.62, 0, -0.3) * ANG(0, 0, rad(90)), deep)
        arm:SetAttribute("Flap", side)
        hinge(arm, shoulder)
        local membrane = blob(m, V3(1.5, 0.14, 1.15), CF(shoulder) * rest * CF(side * 0.74, 0, 0.16), wing, NEON)
        membrane.Transparency = 0.12
        membrane:SetAttribute("Flap", side)
        hinge(membrane, shoulder)
    end
    eyes(m, 0.42, 0.7, face(0.42, 0.7) - 0.03, 0.34, RGB(40, 30, 70))
    blush(m, 0.64, 0.42, face(0.64, 0.42) - 0.02, 0.2)
    for index = 0, 3 do -- back spikes
        ball(m, 0.26 - index * 0.03, V3(0, 1.2 - index * 0.36, -0.1 + index * 0.38), belly)
    end
    local tail = blob(m, V3(0.44, 0.4, 1.3), CF(0, -0.36, 1.5) * ANG(rad(14), 0, 0), green)
    tail:SetAttribute("Wag", true)
    hinge(tail, V3(0, -0.4, 0.95))
    local flame = ball(m, 0.36, V3(0, -0.14, 2.12), RGB(255, 170, 40), NEON)
    flame:SetAttribute("Wag", true)
    hinge(flame, V3(0, -0.4, 0.95))
    particles(m, { Texture = FIRE, Colors = { RGB(255, 236, 120), RGB(255, 130, 30) }, Rate = 6, Life = 0.5, Speed = 1, Size = 0.5, Up = 2, Spread = 20, At = V3(0, -0.1, 2.1), Emission = 1 })
    particles(m, { Colors = { RGB(190, 255, 200), wing }, Rate = 5, Life = 1, Speed = 0.8, Size = 0.3, Up = 0.5 })
    light(m, RGB(140, 255, 180), 9, 1.2)
    return height
end

function LOOKS.Unicorn(m)
    local coat, pink = RGB(252, 250, 255), RGB(255, 190, 220)
    local rainbow = { RGB(255, 96, 128), RGB(255, 176, 64), RGB(255, 238, 96), RGB(96, 224, 148), RGB(96, 168, 255), RGB(190, 116, 255) }
    local face, height = chibi(m, { Body = coat, Belly = RGB(255, 232, 244), Feet = GOLD, FeetMaterial = METAL })
    local fz = face(0, 0.24)
    blob(m, V3(0.72, 0.5, 0.5), CF(0, 0.24, fz), pink) -- muzzle
    for _, side in { -1, 1 } do
        ball(m, 0.08, V3(side * 0.14, 0.3, fz - 0.24), RGB(214, 110, 160))
        blob(m, V3(0.3, 0.5, 0.22), CF(side * 0.5, 1.26, -0.34) * ANG(0, 0, side * rad(-18)), coat) -- ears
        blob(m, V3(0.16, 0.3, 0.2), CF(side * 0.5, 1.26, -0.4) * ANG(0, 0, side * rad(-18)), pink)
    end
    eyes(m, 0.42, 0.68, face(0.42, 0.68) - 0.03, 0.34, RGB(70, 40, 110))
    blush(m, 0.64, 0.4, face(0.64, 0.4) - 0.02, 0.22)
    for index = 0, 2 do -- golden horn
        cyl(m, 0.3, 0.26 - index * 0.07, CF(0, 1.2, -0.72) * ANG(rad(-22), 0, 0) * CF(0, 0.12 + index * 0.27, 0), RGB(255, 214, 96), NEON)
    end
    for index, color in rainbow do -- mane over the head and down the neck
        local t = (index - 1) / 5
        local angle = rad(-20 + t * 130)
        blob(m, V3(0.44, 0.46, 0.44), CF(0, 0.5 + math.cos(angle) * 0.78, -0.5 + math.sin(angle) * 0.78), color, NEON)
    end
    for index, color in { rainbow[1], rainbow[3], rainbow[5] } do
        local tail = blob(m, V3(0.3, 0.3, 1.0), CF((index - 2) * 0.16, -0.2 - index * 0.06, 1.5) * ANG(rad(-32), rad((index - 2) * 12), 0), color, NEON)
        tail:SetAttribute("Wag", true)
        hinge(tail, V3(0, -0.2, 1.08))
    end
    particles(m, { Colors = { RGB(255, 200, 255), RGB(170, 220, 255), RGB(255, 240, 160) }, Rate = 8, Life = 1.2, Speed = 1, Size = 0.36, Up = 0.6 })
    orbiters(m, { rainbow[1], rainbow[3], rainbow[5] }, 1.8, 0.2, 1.8)
    light(m, RGB(255, 190, 240), 9, 1.1)
    return height
end

PetModels.Looks = LOOKS

function PetModels.build(look)
    local builder = LOOKS[look] or LOOKS.Cone
    local model = Instance.new("Model")
    model.Name = "Pet_" .. (look or "Cone")
    local root = base(Instance.new("Part"), WHITE)
    root.Name = "Root"
    root.Size = V3(0.2, 0.2, 0.2)
    root.Transparency = 1
    root.CFrame = CFrame.identity
    root.Parent = model
    model.PrimaryPart = root
    model:SetAttribute("Height", builder(model))
    return model
end

return PetModels
