--!nonstrict
--[[
    GearService - the warden's own patrol car and uniform (phase 5).

    Bought and put into use on the office computer (CompanyService actions buyGear and
    equipGear, which pay and book the cost). Saved in data.Owned[id] = 1 and
    data.Equipped.Car / data.Equipped.Uniform.

    Patrol car: GearCall("callCar") brings the equipped car to a free parking bay near
    the player (or in front of them). One car per player; only the owner can drive it.
    The car is ServerStorage.DrivableCarTemplate with the warden body, a look that grows
    with the tier (Kit) and the tier's MaxSpeed / Torque for its Drive script.

    Uniform: parts welded to the character on every spawn: vest with reflective stripes,
    cap, badge and, on higher tiers, radio, epaulettes, gold trim and sunglasses. While
    worn it adds XpBonus to the XpGain stat.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Gear = require(Shared.Gear)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)

local K = Locale.token

local GearService = {}

local notify = Remotes.get("Notify")
local carsFolder
local cars = {} -- [player] = Model
local lastCall = {} -- [player] = os.clock()

local CALL_COOLDOWN = 3
local CALL_RADIUS = 140
local GOLD = Color3.fromRGB(236, 190, 60)

-- Shop ---------------------------------------------------------------------------------

function GearService.owns(player, id)
    local data = DataService.get(player)
    return data ~= nil and data.Owned[id] ~= nil
end

function GearService.equipped(player, slot)
    local data = DataService.get(player)
    local id = data and data.Equipped[slot]
    return id and Gear.byId[id]
end

-- What buying `id` costs: { Name, Cost } | nil, reason (Locale tokens)
function GearService.getOffer(player, id)
    local item = type(id) == "string" and Gear.byId[id]
    local data = DataService.get(player)
    if not item or not data then
        return nil, K("reason.invalid")
    end
    if Gear.isOwned(data.Owned, id) then
        return nil, K("gear.already_owned")
    end
    if item.Pass then
        return nil, K("store.needs_pass") -- comes with a game pass (Store window)
    end
    if item.Exclusive then
        return nil, K("gear.exclusive_" .. string.lower(item.Exclusive))
    end
    if item.Vip and Gear.VipGamePassId > 0 then
        return nil, K("gear.vip_needs_pass") -- sold for Robux: the shop opens the pass prompt
    end
    if data.Level < item.Level then
        return nil, K("level.unlocks_at", { level = item.Level })
    end
    return { Name = K("gear." .. id), Cost = item.Cost }, nil
end

local applyUniform, applyTrail

-- Everyone sees the tag in front of this player's name (Client/Util/Nametag draws it).
local function publishNametag(player)
    local data = DataService.get(player)
    local tag = data and Gear.equippedIn(data.Equipped, "Nametag")
    player:SetAttribute("Nametag", if tag then tag.Id else "TagNone")
end

function GearService.equip(player, id)
    local item = type(id) == "string" and Gear.byId[id]
    local data = DataService.get(player)
    if not item or not data or not Gear.isOwned(data.Owned, id) then
        return false, K("reason.invalid")
    end
    if data.Level < (item.Level or 1) then
        return false, K("level.unlocks_at", { level = item.Level })
    end
    data.Equipped[item.Slot] = id
    GameEvents.fire("GearChanged", player)
    if item.Slot == "Nametag" then
        publishNametag(player)
    elseif item.Slot == "Trail" then
        if player.Character then
            task.spawn(applyTrail, player, player.Character)
        end
    elseif item.Slot == "Uniform" then
        StatService.refresh(player)
        if player.Character then
            task.spawn(applyUniform, player, player.Character)
        end
    elseif Gear.CarSlots[item.Slot] and cars[player] then
        -- swap the car that is out for the new one, in the same place
        local old = cars[player]
        local chassis = old:FindFirstChild("Chassis")
        local wheel = old:FindFirstChild("WheelFL")
        local pivot = old:GetPivot()
        local ground = if chassis and wheel then pivot - Vector3.new(0, chassis.Position.Y - (wheel.Position.Y - wheel.Size.Y / 2), 0) else pivot
        old:Destroy()
        cars[player] = nil
        GearService.spawnCar(player, ground)
    end
    return true, K("done.equipped", { name = K("gear." .. id) })
end

-- Call after the offer has been paid. The new item is put into use straight away.
function GearService.grant(player, id)
    local data = DataService.get(player)
    data.Owned[id] = 1
    GearService.equip(player, id)
end

-- Uniform ------------------------------------------------------------------------------

local function wear(parent, name, size, cframe, color, material, anchorPart, shape)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cframe
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    if shape then
        part.Shape = shape
    end
    part.Anchored = false
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Massless = true
    part.CastShadow = false
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = anchorPart
    weld.Part1 = part
    weld.Parent = part
    part.Parent = parent
    return part
end

local function addVest(folder, torso, look)
    local s = torso.Size
    local cf = torso.CFrame
    local height = s.Y * 0.82
    local y = -s.Y * 0.06
    local reflective = Enum.Material.Foil
    -- front, back and sides
    wear(folder, "VestFront", Vector3.new(s.X * 1.02, height, 0.14), cf * CFrame.new(0, y, -s.Z / 2 - 0.07), look.Vest, Enum.Material.Fabric, torso)
    local back = wear(folder, "VestBack", Vector3.new(s.X * 1.02, height, 0.14), cf * CFrame.new(0, y, s.Z / 2 + 0.07), look.Vest, Enum.Material.Fabric, torso)
    for _, side in { -1, 1 } do
        wear(folder, "VestSide", Vector3.new(0.14, height, s.Z + 0.28), cf * CFrame.new(side * (s.X / 2 + 0.07), y, 0), look.Vest, Enum.Material.Fabric, torso)
        -- shoulder straps
        wear(folder, "VestStrap", Vector3.new(s.X * 0.26, 0.14, s.Z + 0.28), cf * CFrame.new(side * s.X * 0.3, y + height / 2, 0), look.Vest, Enum.Material.Fabric, torso)
    end
    -- two reflective bands all the way round
    for _, band in { -0.28, 0.02 } do
        local by = y + height * band
        wear(folder, "Reflective", Vector3.new(s.X * 1.04, s.Y * 0.07, 0.06), cf * CFrame.new(0, by, -s.Z / 2 - 0.15), look.Trim, reflective, torso)
        wear(folder, "Reflective", Vector3.new(s.X * 1.04, s.Y * 0.07, 0.06), cf * CFrame.new(0, by, s.Z / 2 + 0.15), look.Trim, reflective, torso)
        for _, side in { -1, 1 } do
            wear(folder, "Reflective", Vector3.new(0.06, s.Y * 0.07, s.Z + 0.32), cf * CFrame.new(side * (s.X / 2 + 0.15), by, 0), look.Trim, reflective, torso)
        end
    end
    -- badge on the chest
    local badge = wear(folder, "Badge", Vector3.new(0.32, 0.38, 0.06), cf * CFrame.new(-s.X * 0.24, y + height * 0.3, -s.Z / 2 - 0.16), GOLD, Enum.Material.Metal, torso)
    badge.Reflectance = 0.2
    -- "PARKING WARDEN" on the back
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Back
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 50
    gui.LightInfluence = 0.6
    gui.Parent = back
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0.05, 0.36)
    label.Size = UDim2.fromScale(0.9, 0.24)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    local _, _, brightness = look.Vest:ToHSV()
    label.TextColor3 = if brightness > 0.6 then Color3.fromRGB(20, 26, 40) else look.Trim
    label:SetAttribute("LocaleKey", "gear.vest_text")
    CollectionService:AddTag(label, Locale.TEXT_TAG)
    label.Text = Locale.get("gear.vest_text")
    label.Parent = gui
    if look.Radio then
        wear(folder, "Radio", Vector3.new(0.28, 0.5, 0.18), cf * CFrame.new(s.X * 0.3, y + height * 0.28, -s.Z / 2 - 0.2), Color3.fromRGB(20, 20, 24), Enum.Material.SmoothPlastic, torso)
        wear(folder, "Antenna", Vector3.new(0.06, 0.4, 0.06), cf * CFrame.new(s.X * 0.36, y + height * 0.28 + 0.42, -s.Z / 2 - 0.2), Color3.fromRGB(20, 20, 24), Enum.Material.SmoothPlastic, torso)
    end
    if look.Epaulettes then
        for _, side in { -1, 1 } do
            local ep = wear(folder, "Epaulette", Vector3.new(s.X * 0.24, 0.12, s.Z * 0.9), cf * CFrame.new(side * s.X * 0.38, s.Y / 2 + 0.05, 0), look.HatColor, Enum.Material.Fabric, torso)
            if look.Gold then
                wear(folder, "EpauletteTrim", Vector3.new(s.X * 0.25, 0.04, 0.08), ep.CFrame * CFrame.new(0, 0.06, -s.Z * 0.3), GOLD, Enum.Material.Metal, torso)
                wear(folder, "EpauletteTrim", Vector3.new(s.X * 0.25, 0.04, 0.08), ep.CFrame * CFrame.new(0, 0.06, s.Z * 0.3), GOLD, Enum.Material.Metal, torso)
            end
        end
    end
end

local function addHat(folder, head, look)
    local s = head.Size
    local w = math.max(s.X, s.Z)
    local cf = head.CFrame
    local top = s.Y / 2
    if look.Hat == "Cap" then
        -- crown (a short cylinder standing up) and a visor at the front
        wear(folder, "CapCrown", Vector3.new(s.Y * 0.42, w * 1.04, w * 1.04), cf * CFrame.new(0, top - s.Y * 0.04, 0) * CFrame.Angles(0, 0, math.rad(90)), look.HatColor, Enum.Material.Fabric, head, Enum.PartType.Cylinder)
        wear(folder, "CapTop", Vector3.new(w * 0.98, s.Y * 0.06, w * 0.98), cf * CFrame.new(0, top + s.Y * 0.17, 0), look.HatColor, Enum.Material.Fabric, head)
        wear(folder, "CapVisor", Vector3.new(w * 0.86, 0.08, w * 0.48), cf * CFrame.new(0, top - s.Y * 0.2, -w * 0.62) * CFrame.Angles(math.rad(-8), 0, 0), look.HatColor:Lerp(Color3.new(0, 0, 0), 0.25), Enum.Material.SmoothPlastic, head)
        wear(folder, "CapBadge", Vector3.new(0.26, 0.24, 0.05), cf * CFrame.new(0, top + s.Y * 0.02, -w * 0.53), GOLD, Enum.Material.Metal, head)
    else
        -- peaked cap: band, wide flat top, black peak, gold badge (and cord)
        wear(folder, "HatBand", Vector3.new(s.Y * 0.3, w * 1.06, w * 1.06), cf * CFrame.new(0, top - s.Y * 0.08, 0) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(20, 22, 28), Enum.Material.Fabric, head, Enum.PartType.Cylinder)
        wear(folder, "HatTop", Vector3.new(s.Y * 0.2, w * 1.32, w * 1.32), cf * CFrame.new(0, top + s.Y * 0.14, 0) * CFrame.Angles(0, 0, math.rad(90)), look.HatColor, Enum.Material.Fabric, head, Enum.PartType.Cylinder)
        wear(folder, "HatPeak", Vector3.new(w * 0.9, 0.08, w * 0.42), cf * CFrame.new(0, top - s.Y * 0.2, -w * 0.62) * CFrame.Angles(math.rad(-14), 0, 0), Color3.fromRGB(14, 14, 18), Enum.Material.SmoothPlastic, head)
        local badge = wear(folder, "HatBadge", Vector3.new(0.34, 0.3, 0.06), cf * CFrame.new(0, top + s.Y * 0.02, -w * 0.56), GOLD, Enum.Material.Metal, head)
        badge.Reflectance = 0.25
        if look.Gold then
            wear(folder, "HatCord", Vector3.new(w * 0.95, 0.07, 0.06), cf * CFrame.new(0, top - s.Y * 0.12, -w * 0.55), GOLD, Enum.Material.Metal, head)
        end
    end
    if look.Shades then
        for _, side in { -1, 1 } do
            wear(folder, "Lens", Vector3.new(s.X * 0.3, s.Y * 0.16, 0.05), cf * CFrame.new(side * s.X * 0.2, s.Y * 0.08, -s.Z / 2 - 0.04), Color3.fromRGB(12, 12, 16), Enum.Material.Glass, head)
        end
        wear(folder, "Bridge", Vector3.new(s.X * 0.16, 0.05, 0.05), cf * CFrame.new(0, s.Y * 0.12, -s.Z / 2 - 0.04), GOLD, Enum.Material.Metal, head)
    end
end

-- Hats the player wears go into storage while a uniform cap is on.
local function hideHats(character, folder)
    local stash = Instance.new("Folder")
    stash.Name = "StoredHats"
    stash.Parent = folder
    for _, accessory in character:GetChildren() do
        if accessory:IsA("Accessory") and accessory.AccessoryType == Enum.AccessoryType.Hat then
            accessory.Parent = stash
        end
    end
end

local function removeUniform(character)
    local old = character:FindFirstChild("WardenUniform")
    if old then
        local stash = old:FindFirstChild("StoredHats")
        if stash then
            for _, accessory in stash:GetChildren() do
                accessory.Parent = character
            end
        end
        old:Destroy()
    end
end

applyUniform = function(player, character)
    local humanoid = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
    local head = character:WaitForChild("Head", 10)
    local torso = character:FindFirstChild("UpperTorso") or character:WaitForChild("Torso", 10)
    if not humanoid or not head or not torso or character.Parent == nil then
        return
    end
    removeUniform(character)
    local look = GearService.equipped(player, "Uniform")
    if not look then
        return
    end
    local folder = Instance.new("Folder")
    folder.Name = "WardenUniform"
    hideHats(character, folder)
    addVest(folder, torso, look)
    addHat(folder, head, look)
    folder.Parent = character
end

-- Trail --------------------------------------------------------------------------------

applyTrail = function(player, character)
    local root = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 10)
    if not root or character.Parent == nil then
        return
    end
    for _, old in root:GetChildren() do
        if old.Name == "WardenTrail" or old.Name == "WardenTrailA" or old.Name == "WardenTrailB" then
            old:Destroy()
        end
    end
    local data = DataService.get(player)
    local look = data and Gear.equippedIn(data.Equipped, "Trail")
    if not look or look.None or not look.Colors then
        return
    end
    local a0 = Instance.new("Attachment")
    a0.Name = "WardenTrailA"
    a0.Position = Vector3.new(0, 0.9, 0.4)
    a0.Parent = root
    local a1 = Instance.new("Attachment")
    a1.Name = "WardenTrailB"
    a1.Position = Vector3.new(0, -1.1, 0.4)
    a1.Parent = root
    local keypoints = {}
    for index, color in look.Colors do
        table.insert(keypoints, ColorSequenceKeypoint.new((index - 1) / math.max(#look.Colors - 1, 1), color))
    end
    local trail = Instance.new("Trail")
    trail.Name = "WardenTrail"
    trail.Attachment0 = a0
    trail.Attachment1 = a1
    trail.Color = ColorSequence.new(keypoints)
    trail.Lifetime = 0.55
    trail.MinLength = 0.05
    trail.LightEmission = 0.9
    trail.LightInfluence = 0
    trail.FaceCamera = true
    trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.15), NumberSequenceKeypoint.new(1, 1) })
    trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.2) })
    trail.Parent = root
end

-- Patrol car ---------------------------------------------------------------------------

local function kitPart(car, body, name, size, offset, color, material, shape)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = car.Chassis.CFrame * offset
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    if shape then
        part.Shape = shape
    end
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Massless = true
    part.CastShadow = false
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = body
    weld.Part1 = part
    weld.Parent = part
    part.Parent = car
    return part
end

-- Height of the roof above the chassis at chassis-space z, measured on the body.
local function roofAt(car, body, z)
    local chassis = car.Chassis
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { body }
    local hit = Workspace:Raycast(chassis.CFrame * Vector3.new(0, 12, z), chassis.CFrame:VectorToWorldSpace(Vector3.new(0, -16, 0)), params)
    return if hit then chassis.CFrame:PointToObjectSpace(hit.Position).Y else 3.4
end

local function lightBar(car, body, roofY, z, width, led)
    kitPart(car, body, "BarBase", Vector3.new(width, 0.22, 0.9), CFrame.new(0, roofY + 0.11, z), Color3.fromRGB(30, 32, 38), Enum.Material.Metal)
    local half = width / 2 - 0.1
    local colors = if led then { Color3.fromRGB(255, 170, 20), Color3.fromRGB(255, 255, 255) } else { Color3.fromRGB(255, 160, 20), Color3.fromRGB(255, 160, 20) }
    for index, side in { -1, 1 } do
        local lamp = kitPart(car, body, "Beacon", Vector3.new(half, 0.34, 0.74), CFrame.new(side * half / 2, roofY + 0.39, z), colors[index], Enum.Material.Neon)
        lamp.Transparency = 0.15
        lamp:SetAttribute("Blink", index)
        local light = Instance.new("PointLight")
        light.Color = colors[index]
        light.Range = 10
        light.Brightness = 1.6
        light.Enabled = false
        light.Parent = lamp
    end
end

local function roofSign(car, body, roofY, z, gold)
    local sign = kitPart(car, body, "RoofSign", Vector3.new(2.8, 0.9, 0.18), CFrame.new(0, roofY + 0.62, z), Color3.fromRGB(250, 250, 250))
    kitPart(car, body, "RoofSignFoot", Vector3.new(1.6, 0.2, 0.6), CFrame.new(0, roofY + 0.1, z), Color3.fromRGB(30, 32, 38), Enum.Material.Metal)
    for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
        local gui = Instance.new("SurfaceGui")
        gui.Face = face
        gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
        gui.PixelsPerStud = 60
        gui.Brightness = 1.4
        gui.Parent = sign
        local label = Instance.new("TextLabel")
        label.BackgroundColor3 = if gold then Color3.fromRGB(24, 26, 32) else Color3.fromRGB(255, 214, 40)
        label.Size = UDim2.fromScale(1, 1)
        label.Font = Enum.Font.GothamBlack
        label.TextScaled = true
        label.TextColor3 = if gold then GOLD else Color3.fromRGB(20, 24, 34)
        label.Parent = gui
        local padding = Instance.new("UIPadding")
        padding.PaddingTop = UDim.new(0.1, 0)
        padding.PaddingBottom = UDim.new(0.1, 0)
        padding.Parent = label
        label:SetAttribute("LocaleKey", "gear.roof_text")
        CollectionService:AddTag(label, Locale.TEXT_TAG)
        label.Text = Locale.get("gear.roof_text")
    end
end

local MATERIALS = { SmoothPlastic = Enum.Material.SmoothPlastic, Metal = Enum.Material.Metal, Foil = Enum.Material.Foil, Glass = Enum.Material.Glass, Neon = Enum.Material.Neon }

-- The owner's paint, rims and underglow (Gear.Paints / Rims / Glows), on the visible shell.
local function customizeCar(car, shell, player, item)
    local data = DataService.get(player)
    local equipped = data and data.Equipped or {}
    local paint = Gear.equippedIn(equipped, "Paint")
    if paint and not paint.Stock then
        local source = paint.Texture and not item.Super and ServerStorage.CityKit:FindFirstChild(paint.Texture)
        if source then
            shell.TextureID = source.TextureID
        else
            shell.TextureID = ""
            shell.Color = paint.Color
            shell.Material = MATERIALS[paint.Material or "SmoothPlastic"] or Enum.Material.SmoothPlastic
            shell.Reflectance = paint.Reflectance or 0
            if paint.Rainbow then
                CollectionService:AddTag(shell, "RarityRainbow")
            end
        end
    end
    local rims = Gear.equippedIn(equipped, "Rims")
    if rims and not rims.Stock and not item.Super then
        for _, wheel in car:GetChildren() do
            if wheel:IsA("BasePart") and string.sub(wheel.Name, 1, 5) == "Wheel" then
                wheel.Color = rims.Color
                wheel.Material = MATERIALS[rims.Material] or Enum.Material.SmoothPlastic
            end
        end
    end
    local glow = Gear.equippedIn(equipped, "Glow")
    if glow and not glow.None then
        local old = car:FindFirstChild("Underglow")
        if old then
            old:Destroy()
        end
        local part = kitPart(car, shell, "Underglow", Vector3.new(4.6, 0.1, 10.5), CFrame.new(0, -0.55, 0.2), glow.Color, Enum.Material.Neon)
        part.Transparency = 0.3
        local light = Instance.new("SurfaceLight")
        light.Face = Enum.NormalId.Bottom
        light.Color = glow.Color
        light.Range = 10
        light.Brightness = 3
        light.Parent = part
        if glow.Rainbow then
            CollectionService:AddTag(part, "RarityRainbow")
        end
    end
end

-- Supercar patrol cars: the sedan body is hidden and a Super_* body welded in its place.
local function superShell(car, item)
    local source = ServerStorage.CityKit:FindFirstChild(item.Super)
    local body = car.Body
    if not source then
        return body
    end
    local shell = source:Clone()
    shell.Name = "SuperBody"
    local length = body.Size.Z * 1.06
    shell.Size = Vector3.new(body.Size.X * 1.02, source.Size.Y * length / source.Size.Z, length)
    local turn = if source:GetAttribute("FacesPlusZ") then CFrame.Angles(0, math.pi, 0) else CFrame.identity
    local bottom = body.Position.Y - body.Size.Y / 2
    local chassis = car.Chassis
    local level = chassis.CFrame - chassis.Position + Vector3.new(chassis.Position.X, bottom + shell.Size.Y / 2, chassis.Position.Z)
    shell.CFrame = level * turn
    shell.Anchored = false
    shell.CanCollide = false
    shell.CanTouch = false
    shell.Massless = true
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = body
    weld.Part1 = shell
    weld.Parent = shell
    shell.Parent = car
    body.Transparency = 1
    for _, wheel in car:GetChildren() do
        if wheel:IsA("BasePart") and string.sub(wheel.Name, 1, 5) == "Wheel" then
            wheel.Transparency = 1 -- the supercar mesh has its own wheels
        end
    end
    return shell
end

local function dressCar(car, item, player)
    local body = car.Body
    local warden = ServerStorage.CityKit:FindFirstChild("Var_Medium_Warden")
    if item.Super then
        body = superShell(car, item)
    elseif warden then
        body.TextureID = warden.TextureID
    end
    local roofFront = roofAt(car, body, 0.6)
    local roofMid = roofAt(car, body, 2.2)
    local kit = item.Kit
    if kit == 1 then
        roofSign(car, body, roofMid, 2.2, false)
    elseif kit == 2 then
        lightBar(car, body, roofFront, 0.6, 3.2, false)
    elseif kit >= 3 then
        lightBar(car, body, roofFront, 0.6, 4.2, true)
        roofSign(car, body, roofMid + 0.02, 3.2, kit >= 4)
    end
    if kit >= 4 then
        -- push bar at the front, side stripes
        local chassis = car.Chassis
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Include
        params.FilterDescendantsInstances = { body }
        local hit = Workspace:Raycast(chassis.CFrame * Vector3.new(0, 0.2, -12), chassis.CFrame.LookVector * 10, params)
        local frontZ = if hit then chassis.CFrame:PointToObjectSpace(hit.Position).Z else -7
        kitPart(car, body, "PushBar", Vector3.new(4.4, 0.9, 0.3), CFrame.new(0, 0.25, frontZ - 0.2), Color3.fromRGB(26, 28, 32), Enum.Material.Metal)
        for _, side in { -1, 1 } do
            kitPart(car, body, "PushBarPost", Vector3.new(0.3, 1.3, 0.3), CFrame.new(side * 1.5, 0.35, frontZ - 0.25), Color3.fromRGB(26, 28, 32), Enum.Material.Metal)
            kitPart(car, body, "Stripe", Vector3.new(0.05, 0.28, 9), CFrame.new(side * 2.95, 0.95, 0.2), if kit >= 5 then GOLD else Color3.fromRGB(255, 200, 40), Enum.Material.Neon)
        end
    end
    if kit >= 5 then
        -- underglow
        local glow = kitPart(car, body, "Underglow", Vector3.new(4.6, 0.1, 10.5), CFrame.new(0, -0.55, 0.2), Color3.fromRGB(255, 190, 40), Enum.Material.Neon)
        glow.Transparency = 0.35
        local light = Instance.new("SurfaceLight")
        light.Face = Enum.NormalId.Bottom
        light.Color = Color3.fromRGB(255, 190, 40)
        light.Range = 8
        light.Brightness = 2
        light.Parent = glow
    end
    if player then
        customizeCar(car, body, player, item)
    end
end

-- Where the car should appear: a free parking bay near the player, else beside them.
local function findSpot(player, root)
    local best, bestDistance = nil, CALL_RADIUS
    local violations = Workspace:FindFirstChild("Violations")
    for _, spot in CollectionService:GetTagged(Config.Violations.SpotTag) do
        if spot:IsA("BasePart") and not spot:GetAttribute("Blocked") and spot:GetAttribute("Zone") ~= "Hydrant" then
            local distance = (spot.Position - root.Position).Magnitude
            if distance < bestDistance and distance > 6 then
                local free = true
                if violations then
                    for _, car in violations:GetChildren() do
                        if car.PrimaryPart and (car.PrimaryPart.Position - spot.Position).Magnitude < 9 then
                            free = false
                            break
                        end
                    end
                end
                for _, other in cars do
                    if other.PrimaryPart and (other.PrimaryPart.Position - spot.Position).Magnitude < 9 then
                        free = false
                    end
                end
                if free then
                    best, bestDistance = spot, distance
                end
            end
        end
    end
    if best then
        local top = best.Position + Vector3.new(0, best.Size.Y / 2, 0)
        local look = best.CFrame.LookVector
        look = Vector3.new(look.X, 0, look.Z).Unit
        return CFrame.lookAt(top, top + look)
    end
    -- beside the player, on whatever is below
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = { player.Character, carsFolder }
    local side = root.CFrame.RightVector * 9
    local hit = Workspace:Raycast(root.Position + side + Vector3.new(0, 4, 0), Vector3.new(0, -30, 0), params)
    if hit then
        local look = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z).Unit
        return CFrame.lookAt(hit.Position, hit.Position + look)
    end
    return nil
end

local function lockToOwner(car, owner)
    local seat = car:FindFirstChild("DriveSeat")
    if not seat then
        return
    end
    seat:GetPropertyChangedSignal("Occupant"):Connect(function()
        local humanoid = seat.Occupant
        if not humanoid then
            return
        end
        local who = Players:GetPlayerFromCharacter(humanoid.Parent)
        if who ~= owner then
            humanoid.Sit = false
            humanoid.Jump = true
            if who then
                notify:FireClient(who, K("gear.not_yours", { name = owner.DisplayName }))
            end
        end
    end)
end

-- groundCF: the point on the ground where the car stands, facing its front.
function GearService.spawnCar(player, groundCF)
    local item = GearService.equipped(player, "Car")
    local template = ServerStorage:FindFirstChild("DrivableCarTemplate")
    if not item or not template then
        return nil
    end
    if cars[player] then
        cars[player]:Destroy()
        cars[player] = nil
    end
    local car = template:Clone()
    car.Name = "PatrolCar_" .. player.UserId
    car:SetAttribute("Owner", player.UserId)
    car:SetAttribute("GearId", item.Id)
    car:SetAttribute("MaxSpeed", item.MaxSpeed)
    car:SetAttribute("Torque", item.Torque)
    -- template pivot is the chassis; put the wheels on the ground
    local wheel = car:FindFirstChild("WheelFL")
    local lift = if wheel then car.Chassis.Position.Y - (wheel.Position.Y - wheel.Size.Y / 2) else 1.95
    for _, part in car:GetDescendants() do
        if part:IsA("BasePart") then
            part.Anchored = true
        end
    end
    car:PivotTo(groundCF * CFrame.new(0, lift + 0.05, 0))
    car.Parent = carsFolder
    dressCar(car, item, player)
    for _, part in car:GetDescendants() do
        if part:IsA("BasePart") then
            part.Anchored = false
        end
    end
    lockToOwner(car, player)
    cars[player] = car
    car.Destroying:Once(function()
        if cars[player] == car then
            cars[player] = nil
        end
    end)
    return car
end

local function callCar(player)
    if not GearService.equipped(player, "Car") then
        return { ok = false, reason = K("gear.no_car") }
    end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then
        return { ok = false, reason = K("reason.invalid") }
    end
    local current = cars[player]
    if current then
        local seat = current:FindFirstChild("DriveSeat")
        if seat and seat.Occupant then
            return { ok = false, reason = K("gear.in_use") }
        end
    end
    local groundCF = findSpot(player, root)
    if not groundCF then
        return { ok = false, reason = K("gear.no_space") }
    end
    GearService.spawnCar(player, groundCF)
    notify:FireClient(player, K("gear.car_called"))
    return { ok = true }
end

-- Lifecycle ----------------------------------------------------------------------------

function GearService.init()
    StatService.addProvider(function(player)
        local uniform = GearService.equipped(player, "Uniform")
        if uniform then
            return { XpGain = { Bonus = uniform.XpBonus } }
        end
        return {}
    end)
end

local MarketplaceService = game:GetService("MarketplaceService")

local function grantVip(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    local first = nil
    for _, item in Gear.VipUniforms do
        if not data.Owned[item.Id] then
            data.Owned[item.Id] = 1
            first = first or item.Id
        end
    end
    if first then
        GearService.equip(player, first)
    end
end

local function checkVipPass(player)
    if Gear.VipGamePassId <= 0 then
        return
    end
    local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, Gear.VipGamePassId)
    if ok and owns then
        grantVip(player)
    end
end

function GearService.setup(player)
    -- Starter work clothes: every warden wears a uniform from the first second.
    local data = DataService.get(player)
    if data then
        if not data.Owned.Uniform0 then
            data.Owned.Uniform0 = 1
        end
        if not data.Equipped.Uniform then
            data.Equipped.Uniform = "Uniform0"
            StatService.refresh(player)
        end
    end
    task.spawn(checkVipPass, player)
    -- Studio-only test hook: set the attribute DevGear = "Patrol3,Uniform2" on a Player
    -- to get and wear those items without paying.
    if game:GetService("RunService"):IsStudio() then
        player:GetAttributeChangedSignal("DevGear"):Connect(function()
            for id in string.gmatch(player:GetAttribute("DevGear") or "", "[^,%s]+") do
                if Gear.byId[id] and DataService.get(player) then
                    GearService.grant(player, id)
                end
            end
        end)
    end
    publishNametag(player)
    player.CharacterAdded:Connect(function(character)
        applyUniform(player, character)
        applyTrail(player, character)
    end)
    if player.Character then
        task.spawn(applyUniform, player, player.Character)
        task.spawn(applyTrail, player, player.Character)
    end
end

function GearService.start()
    MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
        if purchased and passId == Gear.VipGamePassId then
            grantVip(player)
        end
    end)
    carsFolder = Instance.new("Folder")
    carsFolder.Name = "PatrolCars"
    carsFolder.Parent = Workspace

    Remotes.getFunction("GearCall").OnServerInvoke = function(player, action)
        local now = os.clock()
        if lastCall[player] and now - lastCall[player] < CALL_COOLDOWN then
            return { ok = false, reason = K("reason.wait") }
        end
        lastCall[player] = now
        if action == "callCar" then
            return callCar(player)
        elseif action == "dismissCar" then
            if cars[player] then
                cars[player]:Destroy()
            end
            return { ok = true }
        end
        return { ok = false, reason = K("reason.invalid") }
    end

    Players.PlayerRemoving:Connect(function(player)
        if cars[player] then
            cars[player]:Destroy()
        end
        lastCall[player] = nil
    end)

    -- Beacons flash while someone drives the car.
    task.spawn(function()
        local phase = false
        while true do
            task.wait(0.35)
            phase = not phase
            for _, car in cars do
                local seat = car:FindFirstChild("DriveSeat")
                local active = seat and seat.Occupant ~= nil
                for _, lamp in car:GetChildren() do
                    local blink = lamp:GetAttribute("Blink")
                    if blink then
                        local on = active and ((blink == 1) == phase)
                        lamp.Transparency = if on then 0 elseif active then 0.75 else 0.15
                        local light = lamp:FindFirstChildOfClass("PointLight")
                        if light then
                            light.Enabled = on
                        end
                    end
                end
            end
        end
    end)
end

return GearService
