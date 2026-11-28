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
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local FIRE = "rbxasset://textures/particles/fire_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local lastPet = {} -- [player] = pet id last published (stats only change when it does)

local function colorSequence(colors)
    local keys = {}
    for index, color in colors do
        table.insert(keys, ColorSequenceKeypoint.new((index - 1) / math.max(#colors - 1, 1), color))
    end
    return ColorSequence.new(keys)
end

local function fade(from, to)
    return NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(1, to) })
end

-- One emitter per layer; every style is a short list of layers.
local STYLES = {
    Sparkle = {
        { Texture = SPARKLE, Rate = 14, Life = { 0.8, 1.4 }, Speed = { 0.5, 1.5 }, Size = { 0.35, 0 }, Spread = 180, Up = 0.6 },
    },
    Bubbles = {
        { Texture = SPARKLE, Rate = 10, Life = { 1.5, 2.5 }, Speed = { 1, 2 }, Size = { 0.5, 0.2 }, Spread = 40, Up = 2, Transparency = { 0.3, 1 } },
        { Texture = SMOKE, Rate = 4, Life = { 1, 1.6 }, Speed = { 0.5, 1 }, Size = { 0.8, 1.6 }, Spread = 180, Up = 0.5, Transparency = { 0.85, 1 } },
    },
    Fire = {
        { Texture = FIRE, Rate = 22, Life = { 0.5, 0.9 }, Speed = { 2, 4 }, Size = { 1.2, 0.2 }, Spread = 15, Up = 4, Offset = -2.6 },
        { Texture = SPARKLE, Rate = 8, Life = { 0.6, 1 }, Speed = { 3, 5 }, Size = { 0.25, 0 }, Spread = 25, Up = 3 },
    },
    Lightning = {
        { Texture = SPARKLE, Rate = 30, Life = { 0.15, 0.35 }, Speed = { 6, 10 }, Size = { 0.6, 0 }, Spread = 180, Up = 0 },
        { Texture = SMOKE, Rate = 3, Life = { 0.8, 1.2 }, Speed = { 0.2, 0.5 }, Size = { 2.2, 3 }, Spread = 180, Up = 0, Transparency = { 0.8, 1 } },
    },
    Money = {
        { Texture = SPARKLE, Rate = 16, Life = { 1.2, 1.8 }, Speed = { 1, 2 }, Size = { 0.45, 0.1 }, Spread = 30, Up = -3, Offset = 3.2 },
        { Texture = SPARKLE, Rate = 8, Life = { 0.8, 1.2 }, Speed = { 0.5, 1 }, Size = { 0.3, 0 }, Spread = 180, Up = 0.5 },
    },
    Galaxy = {
        { Texture = SPARKLE, Rate = 24, Life = { 1.5, 2.2 }, Speed = { 0.3, 0.8 }, Size = { 0.4, 0 }, Spread = 180, Up = 0, Spin = true },
        { Texture = SMOKE, Rate = 5, Life = { 1.5, 2 }, Speed = { 0.2, 0.4 }, Size = { 2, 3.5 }, Spread = 180, Up = 0, Transparency = { 0.75, 1 } },
    },
    Sky = {
        { Texture = SMOKE, Rate = 8, Life = { 1.2, 1.8 }, Speed = { 0.5, 1 }, Size = { 1.2, 2.4 }, Spread = 180, Up = 0.2, Offset = -2.6, Transparency = { 0.4, 1 } },
        { Texture = SPARKLE, Rate = 6, Life = { 1, 1.5 }, Speed = { 0.5, 1 }, Size = { 0.3, 0 }, Spread = 180, Up = 0.5 },
    },
}

local function clearAura(root)
    for _, child in root:GetChildren() do
        if child:GetAttribute(AURA_TAG) then
            child:Destroy()
        end
    end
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
    for index, layer in layers do
        local attachment = Instance.new("Attachment")
        attachment.Name = "Aura" .. index
        attachment.Position = Vector3.new(0, layer.Offset or 0, 0)
        attachment:SetAttribute(AURA_TAG, true)
        local emitter = Instance.new("ParticleEmitter")
        emitter.Texture = layer.Texture
        emitter.Color = colorSequence(aura.Colors)
        emitter.Rate = layer.Rate
        emitter.Lifetime = NumberRange.new(layer.Life[1], layer.Life[2])
        emitter.Speed = NumberRange.new(layer.Speed[1], layer.Speed[2])
        emitter.Size = fade(layer.Size[1], layer.Size[2])
        emitter.Transparency = if layer.Transparency then fade(layer.Transparency[1], layer.Transparency[2]) else fade(0, 1)
        emitter.SpreadAngle = Vector2.new(layer.Spread, layer.Spread)
        emitter.Acceleration = Vector3.new(0, layer.Up, 0)
        emitter.LightEmission = 0.8
        emitter.LightInfluence = 0
        emitter.Shape = Enum.ParticleEmitterShape.Box
        emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
        if layer.Spin then
            emitter.RotSpeed = NumberRange.new(-90, 90)
        end
        emitter.Parent = attachment
        attachment.Parent = root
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
