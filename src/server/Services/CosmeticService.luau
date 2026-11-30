--!nonstrict
--[[
    CosmeticService - the looks GearService doesn't draw itself (Shared/Gear):

      Pets   the equipped pet's id goes to the player attribute Pet; every client draws all
             pets from it (Client/Controllers/PetController), so the server moves nothing.
             While a pet is out its Bonus adds to a stat (a StatService provider).
      Auras  ParticleEmitters on the warden's HumanoidRootPart, rebuilt on every spawn and
             when the aura changes. Replicated like the trail.

    Buying and equipping go through GearService (CompanyService buyGear / equipGear); this
    service only reacts to GearChanged.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Gear = require(ReplicatedStorage.Shared.Gear)

local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)

local CosmeticService = {}

local AURA_TAG = "WardenAura"
-- built-in particle textures (nothing to upload)
local STAR = "rbxasset://textures/particles/sparkles_main.dds"
local FLAME = "rbxasset://textures/particles/fire_main.dds"
local PUFF = "rbxasset://textures/particles/smoke_main.dds"
local GLOW = "rbxasset://textures/particles/explosion01_implosion_main.dds" -- a soft round glow
local RING = "rbxasset://textures/particles/explosion01_shockwave_main.dds" -- a ring / a bubble
local SWIRL = "rbxasset://textures/particles/forcefield_vortex_main.dds"
local BLAZE = "rbxasset://textures/particles/explosion01_core_main.dds" -- a puff of fire

local lastPet = {} -- [player] = pet id last published (stats only change when it does)

local function colorSequence(colors)
    local keys = {}
    for index, color in colors do
        table.insert(keys, ColorSequenceKeypoint.new((index - 1) / math.max(#colors - 1, 1), color))
    end
    return ColorSequence.new(keys)
end

-- { a, b, c } -> a NumberSequence with evenly spaced points
local function curve(values)
    local keys = {}
    for index, value in values do
        table.insert(keys, NumberSequenceKeypoint.new((index - 1) / math.max(#values - 1, 1), value))
    end
    return NumberSequence.new(keys)
end

--[[
    Every aura is a few layers, one ParticleEmitter each, on invisible parts welded to the
    warden: On = "Body" (around the whole character), "Feet" (a flat plate on the ground) or
    "Head" (a plate above the head). Flat = a ring lying on the ground that follows the warden.
    Rates are kept low: an aura is 25-40 particles alive at once, for every player on the server.
      Tint: { from, to } blends the aura's Colors toward white (0..1) for this layer
      Light: a soft PointLight in the aura's first colour
]]
local STYLES = {
    Sparkle = {
        { On = "Body", Texture = STAR, Rate = 9, Life = { 1.1, 1.7 }, Speed = { 0.2, 0.8 }, Size = { 0, 0.6, 0.35, 0 }, Up = 1.1, Spin = 120 },
        { On = "Body", Texture = GLOW, Rate = 1.5, Life = { 1.6, 2 }, Speed = { 0, 0.1 }, Size = { 3.2, 4.4 }, Fade = { 1, 0.86, 1 }, Lock = true },
        { On = "Feet", Texture = RING, Rate = 1.1, Life = { 1.5, 1.5 }, Size = { 1, 4.2 }, Fade = { 0.35, 0.7, 1 }, Flat = true },
    },
    Bubbles = {
        { On = "Body", Texture = RING, Rate = 7, Life = { 1.6, 2.4 }, Speed = { 0.4, 1.2 }, Size = { 0.2, 0.5, 0.62 }, Fade = { 0.15, 0.25, 1 }, Up = 1.6, Tint = 0.35 },
        { On = "Body", Texture = GLOW, Rate = 5, Life = { 1.6, 2.2 }, Speed = { 0.4, 1 }, Size = { 0.16, 0.3, 0.2 }, Fade = { 0.3, 0.5, 1 }, Up = 1.6 },
        { On = "Feet", Texture = GLOW, Rate = 1.5, Life = { 1.4, 1.8 }, Size = { 3, 4.4 }, Fade = { 1, 0.8, 1 }, Flat = true },
    },
    Fire = {
        { On = "Feet", Texture = BLAZE, Rate = 13, Life = { 0.55, 0.95 }, Speed = { 2.5, 4.5 }, Size = { 0.9, 1.5, 0.5 }, Fade = { 0.25, 0.3, 1 }, Up = 3, Spread = 16, Spin = 80, Tint = 0.2, Emission = 1 },
        { On = "Feet", Texture = FLAME, Rate = 8, Life = { 0.6, 1 }, Speed = { 3, 5 }, Size = { 1.2, 0.8, 0.2 }, Fade = { 0.2, 0.4, 1 }, Up = 3, Spread = 18, Spin = 60 },
        { On = "Body", Texture = STAR, Rate = 5, Life = { 0.7, 1.2 }, Speed = { 2, 4.5 }, Size = { 0.3, 0.2, 0 }, Up = 4, Spread = 30, Tint = 0.3 },
        { On = "Body", Texture = GLOW, Rate = 1.5, Life = { 1.2, 1.6 }, Speed = { 0, 0.1 }, Size = { 3.4, 4.6 }, Fade = { 1, 0.82, 1 }, Lock = true },
        Light = 1.2,
    },
    Lightning = {
        { On = "Body", Texture = STAR, Rate = 13, Life = { 0.12, 0.3 }, Speed = { 4, 9 }, Size = { 0.9, 0.5, 0 }, Spread = 180, Tint = 0.5, Spin = 400 },
        { On = "Body", Texture = SWIRL, Rate = 1.6, Life = { 0.7, 1 }, Speed = { 0, 0.1 }, Size = { 2.6, 4.4 }, Fade = { 0.6, 0.45, 1 }, Spin = 260, Lock = true },
        { On = "Feet", Texture = RING, Rate = 1.6, Life = { 0.9, 0.9 }, Size = { 0.6, 4.6 }, Fade = { 0.2, 0.6, 1 }, Flat = true, Tint = 0.3 },
        Light = 1.4,
    },
    Money = {
        { On = "Head", Texture = GLOW, Rate = 7, Life = { 1.3, 1.7 }, Speed = { 1, 2 }, Size = { 0.3, 0.34, 0.26 }, Fade = { 0, 0.1, 1 }, Up = -5, Down = true, Colors = 2 },
        { On = "Head", Texture = STAR, Rate = 6, Life = { 1.2, 1.6 }, Speed = { 1, 2 }, Size = { 0.2, 0.55, 0 }, Up = -4, Down = true, Colors = 1, Spin = 200 },
        { On = "Feet", Texture = RING, Rate = 1, Life = { 1.6, 1.6 }, Size = { 1, 4.4 }, Fade = { 0.3, 0.7, 1 }, Flat = true, Colors = 2 },
    },
    Galaxy = {
        { On = "Feet", Texture = SWIRL, Rate = 0.9, Life = { 2.4, 2.4 }, Size = { 3.6, 5.4 }, Fade = { 1, 0.3, 0.45, 1 }, Flat = true, Spin = 70 },
        { On = "Body", Texture = STAR, Rate = 11, Life = { 1.5, 2.2 }, Speed = { 0.2, 0.7 }, Size = { 0, 0.5, 0.3, 0 }, Up = 0.4, Spin = 90, Tint = 0.25 },
        { On = "Body", Texture = GLOW, Rate = 2.5, Life = { 1.8, 2.4 }, Speed = { 0.1, 0.4 }, Size = { 2.4, 4 }, Fade = { 1, 0.8, 1 } },
        Light = 1,
    },
    Sky = {
        { On = "Feet", Texture = PUFF, Rate = 7, Life = { 1.3, 1.9 }, Speed = { 0.3, 0.9 }, Size = { 1.2, 2.2, 2.8 }, Fade = { 1, 0.5, 0.7, 1 }, Spread = 80, Spin = 30, Colors = 1 },
        { On = "Body", Texture = STAR, Rate = 5, Life = { 1.1, 1.6 }, Speed = { 0.3, 0.9 }, Size = { 0, 0.5, 0 }, Up = 0.8, Spin = 100 },
        { On = "Feet", Texture = RING, Rate = 0.9, Life = { 1.8, 1.8 }, Size = { 1.2, 4.6 }, Fade = { 0.5, 0.75, 1 }, Flat = true, Colors = 2 },
    },
}

-- name -> size and offset (from the HumanoidRootPart) of the invisible part an emitter sits in
local HOLDERS = {
    Body = { Vector3.new(3, 4.8, 3), Vector3.new(0, -0.5, 0) },
    Feet = { Vector3.new(3, 0.2, 3), Vector3.new(0, -2.85, 0) },
    Head = { Vector3.new(3.4, 0.2, 3.4), Vector3.new(0, 3.4, 0) },
}

local function clearAura(root)
    for _, child in root:GetChildren() do
        if child:GetAttribute(AURA_TAG) then
            child:Destroy()
        end
    end
end

local function holder(root, name)
    local found = root:FindFirstChild("Aura" .. name)
    if found then
        return found
    end
    local spec = HOLDERS[name]
    local part = Instance.new("Part")
    part.Name = "Aura" .. name
    part.Size = spec[1]
    part.CFrame = root.CFrame * CFrame.new(spec[2])
    part.Transparency = 1
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Massless = true
    part.CastShadow = false
    part:SetAttribute(AURA_TAG, true)
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = root
    weld.Part1 = part
    weld.Parent = part
    part.Parent = root
    return part
end

local function applyAura(player, character)
    local root = character and (character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 10))
    if not root or character.Parent == nil then
        return
    end
    clearAura(root)
    local data = DataService.get(player)
    local aura = data and Gear.equippedIn(data.Equipped, "Aura")
    local layers = aura and not aura.None and STYLES[aura.Style]
    if not layers then
        return
    end
    local white = Color3.new(1, 1, 1)
    for _, layer in ipairs(layers) do
        local colors = aura.Colors
        if layer.Colors then
            local one = colors[math.min(layer.Colors, #colors)]
            colors = { one:Lerp(white, 0.35), one }
        end
        if layer.Tint then
            local tinted = {}
            for index, color in colors do
                tinted[index] = color:Lerp(white, layer.Tint)
            end
            colors = tinted
        end
        local emitter = Instance.new("ParticleEmitter")
        emitter.Name = "Aura"
        emitter.Texture = layer.Texture
        emitter.Color = colorSequence(colors)
        emitter.Rate = layer.Rate
        emitter.Lifetime = NumberRange.new(layer.Life[1], layer.Life[2])
        local speed = layer.Speed or { 0.01, 0.01 }
        emitter.Speed = NumberRange.new(speed[1], speed[2])
        emitter.Size = curve(layer.Size)
        emitter.Transparency = curve(layer.Fade or { 0, 0.2, 1 })
        emitter.Acceleration = Vector3.new(0, layer.Up or 0, 0)
        emitter.LightEmission = layer.Emission or 0.85
        emitter.LightInfluence = 0
        emitter.Brightness = 1.4
        emitter.Rotation = NumberRange.new(0, 360)
        if layer.Spin then
            emitter.RotSpeed = NumberRange.new(-layer.Spin, layer.Spin)
        end
        emitter.Shape = Enum.ParticleEmitterShape.Box
        emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
        if layer.Flat then
            -- a ring lying on the ground: faces up and stays under the warden
            emitter.EmissionDirection = Enum.NormalId.Top
            emitter.Orientation = Enum.ParticleOrientation.VelocityPerpendicular
            emitter.SpreadAngle = Vector2.zero
            emitter.LockedToPart = true
            emitter.Rotation = NumberRange.new(0)
        else
            emitter.EmissionDirection = if layer.Down then Enum.NormalId.Bottom else Enum.NormalId.Top
            local spread = layer.Spread or (if layer.Down then 20 else 180)
            emitter.SpreadAngle = Vector2.new(spread, spread)
            emitter.LockedToPart = layer.Lock == true
        end
        local parent = holder(root, layer.On)
        if layer.Flat then
            -- from the middle of the plate, not from anywhere on it
            local centre = parent:FindFirstChild("Centre")
            if not centre then
                centre = Instance.new("Attachment")
                centre.Name = "Centre"
                centre.Parent = parent
            end
            parent = centre
        end
        emitter.Parent = parent
    end
    if layers.Light then
        local glow = Instance.new("PointLight")
        glow.Name = "AuraLight"
        glow.Color = aura.Colors[1]
        glow.Range = 9
        glow.Brightness = layers.Light
        glow.Shadows = false
        glow:SetAttribute(AURA_TAG, true)
        glow.Parent = root
    end
end

local function petOf(player)
    local data = DataService.get(player)
    local pet = data and Gear.equippedIn(data.Equipped, "Pet")
    return if pet and not pet.None then pet else nil
end

local function publishPet(player)
    local pet = petOf(player)
    local id = pet and pet.Id
    player:SetAttribute("Pet", id)
    if lastPet[player] ~= (id or false) then
        lastPet[player] = id or false
        StatService.refresh(player)
    end
end

function CosmeticService.init()
    StatService.addProvider(function(player)
        local pet = petOf(player)
        if pet and pet.Bonus then
            return { [pet.Bonus.Stat] = { Bonus = pet.Bonus.Value } }
        end
        return {}
    end)
end

function CosmeticService.setup(player)
    publishPet(player)
    player.CharacterAdded:Connect(function(character)
        applyAura(player, character)
    end)
    if player.Character then
        task.spawn(applyAura, player, player.Character)
    end
end

function CosmeticService.start()
    local lastAura = {}
    GameEvents.on("GearChanged", function(player)
        if not DataService.get(player) then
            return
        end
        publishPet(player)
        local aura = Gear.equippedIn(DataService.get(player).Equipped, "Aura")
        local id = aura and aura.Id
        if lastAura[player] ~= id then
            lastAura[player] = id
            if player.Character then
                task.spawn(applyAura, player, player.Character)
            end
        end
    end)
    Players.PlayerRemoving:Connect(function(player)
        lastPet[player] = nil
        lastAura[player] = nil
    end)
end

return CosmeticService
