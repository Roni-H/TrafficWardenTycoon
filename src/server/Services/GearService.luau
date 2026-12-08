--!nonstrict
--[[
    GearService - the warden's own patrol car and uniform (phase 5).

    Bought and put into use on the office computer (CompanyService actions buyGear and
    equipGear, which pay and book the cost). Saved in data.Owned[id] = 1 and
    data.Equipped.Car / data.Equipped.Uniform.

    Patrol car: GearCall("callCar") brings the equipped car to a free parking bay near
    the player (or in front of them). One car per player; only the owner can drive it, up
    to three others ride along (VehicleService). The body comes from Server/CarBuilder
    (Sedan, or the low Sport body for Super cars), plus a police kit that grows with the
    tier (Kit) and the tier's MaxSpeed / Torque, which the driver's VehicleController uses.

    Uniform: parts welded to the character on every spawn: vest with reflective stripes,
    cap, badge and, on higher tiers, radio, epaulettes, gold trim and sunglasses. While
    worn it adds XpBonus to the XpGain stat.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Gear = require(Shared.Gear)
local HQCatalog = require(Shared.HQCatalog)
local HQLayout = require(Shared.HQLayout)
local Locale = require(Shared.Locale)
local PlotLayout = require(Shared.PlotLayout)
local Remotes = require(Shared.Remotes)

local CarBuilder = require(script.Parent.Parent.CarBuilder)
local DataService = require(script.Parent.DataService)
local VehicleService = require(script.Parent.VehicleService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)
local Guard = require(script.Parent.Parent.Guard)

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
    elseif item.Slot == "Car" and not cars[player] then
        GearService.parkHome(player) -- the first car (or one equipped while none is out) waits in the garage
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

local function rounded(part)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.Sphere
    mesh.Parent = part
    return part
end

local DARK = Color3.fromRGB(22, 24, 32)
local SILVER = Color3.fromRGB(200, 204, 214)
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder standing up

-- Hi-vis vest: panels, two reflective bands and braces over the shoulders (the "H" of real
-- hi-vis), zip, badge, pocket with a ticket book, radio, and on the hips a belt with the
-- ticket machine. Higher tiers add a tie, epaulettes, gold and (VIP) an aiguillette; Neon
-- makes the reflective trim glow.
local function addVest(folder, torso, look, lower)
    local s = torso.Size
    local cf = torso.CFrame
    local height = s.Y * 0.86
    local y = -s.Y * 0.05
    local front, back = -s.Z / 2, s.Z / 2
    local reflective = if look.Neon then Enum.Material.Neon else Enum.Material.Foil
    local shade = look.Vest:Lerp(Color3.new(0, 0, 0), 0.22)
    -- front, back and sides
    wear(folder, "VestFront", Vector3.new(s.X * 1.02, height, 0.14), cf * CFrame.new(0, y, front - 0.07), look.Vest, Enum.Material.Fabric, torso)
    local backPanel = wear(folder, "VestBack", Vector3.new(s.X * 1.02, height, 0.14), cf * CFrame.new(0, y, back + 0.07), look.Vest, Enum.Material.Fabric, torso)
    for _, side in { -1, 1 } do
        wear(folder, "VestSide", Vector3.new(0.14, height, s.Z + 0.28), cf * CFrame.new(side * (s.X / 2 + 0.07), y, 0), look.Vest, Enum.Material.Fabric, torso)
        -- shoulder straps
        wear(folder, "VestStrap", Vector3.new(s.X * 0.26, 0.14, s.Z + 0.28), cf * CFrame.new(side * s.X * 0.3, y + height / 2, 0), look.Vest, Enum.Material.Fabric, torso)
        -- reflective braces over the shoulders, front and back
        wear(folder, "Reflective", Vector3.new(s.X * 0.11, height * 0.5, 0.06), cf * CFrame.new(side * s.X * 0.31, y + height * 0.27, front - 0.15), look.Trim, reflective, torso)
        wear(folder, "Reflective", Vector3.new(s.X * 0.11, height * 0.5, 0.06), cf * CFrame.new(side * s.X * 0.31, y + height * 0.27, back + 0.15), look.Trim, reflective, torso)
    end
    -- two reflective bands all the way round
    for _, band in { -0.3, 0 } do
        local by = y + height * band
        wear(folder, "Reflective", Vector3.new(s.X * 1.04, s.Y * 0.08, 0.06), cf * CFrame.new(0, by, front - 0.15), look.Trim, reflective, torso)
        wear(folder, "Reflective", Vector3.new(s.X * 1.04, s.Y * 0.08, 0.06), cf * CFrame.new(0, by, back + 0.15), look.Trim, reflective, torso)
        for _, side in { -1, 1 } do
            wear(folder, "Reflective", Vector3.new(0.06, s.Y * 0.08, s.Z + 0.32), cf * CFrame.new(side * (s.X / 2 + 0.15), by, 0), look.Trim, reflective, torso)
        end
    end
    -- zip down the front
    wear(folder, "Zip", Vector3.new(0.07, height, 0.05), cf * CFrame.new(0, y, front - 0.15), DARK, Enum.Material.SmoothPlastic, torso)
    wear(folder, "ZipPull", Vector3.new(0.11, 0.15, 0.05), cf * CFrame.new(0, y + height * 0.12, front - 0.18), SILVER, Enum.Material.Metal, torso)
    -- badge on the chest
    local badge = wear(folder, "Badge", Vector3.new(0.3, 0.34, 0.06), cf * CFrame.new(-s.X * 0.16, y + height * 0.28, front - 0.17), GOLD, Enum.Material.Metal, torso)
    badge.Reflectance = 0.25
    wear(folder, "BadgeStar", Vector3.new(0.14, 0.14, 0.03), cf * CFrame.new(-s.X * 0.16, y + height * 0.28, front - 0.21) * CFrame.Angles(0, 0, math.rad(45)), DARK, Enum.Material.Metal, torso)
    -- pocket with the ticket book
    wear(folder, "Pocket", Vector3.new(s.X * 0.28, height * 0.2, 0.05), cf * CFrame.new(s.X * 0.22, y - height * 0.16, front - 0.15), shade, Enum.Material.Fabric, torso)
    wear(folder, "TicketBook", Vector3.new(s.X * 0.2, height * 0.1, 0.05), cf * CFrame.new(s.X * 0.22, y - height * 0.07, front - 0.17), Color3.fromRGB(250, 250, 245), Enum.Material.SmoothPlastic, torso)
    -- "PARKING WARDEN" on the back
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Back
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 50
    gui.LightInfluence = 0.6
    gui.Parent = backPanel
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0.05, 0.56)
    label.Size = UDim2.fromScale(0.9, 0.2)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    local _, _, brightness = look.Vest:ToHSV()
    label.TextColor3 = if brightness > 0.6 then Color3.fromRGB(20, 26, 40) else look.Trim
    label:SetAttribute("LocaleKey", "gear.vest_text")
    CollectionService:AddTag(label, Locale.TEXT_TAG)
    label.Text = Locale.get("gear.vest_text")
    label.Parent = gui
    if look.Radio then
        wear(folder, "Radio", Vector3.new(0.28, 0.46, 0.18), cf * CFrame.new(s.X * 0.31, y + height * 0.34, front - 0.22), DARK, Enum.Material.SmoothPlastic, torso)
        wear(folder, "Antenna", Vector3.new(0.06, 0.38, 0.06), cf * CFrame.new(s.X * 0.38, y + height * 0.34 + 0.4, front - 0.22), DARK, Enum.Material.SmoothPlastic, torso)
        wear(folder, "RadioLamp", Vector3.new(0.08, 0.08, 0.04), cf * CFrame.new(s.X * 0.27, y + height * 0.34 + 0.12, front - 0.32), Color3.fromRGB(90, 255, 130), Enum.Material.Neon, torso)
    end
    if look.Hat == "Peaked" then
        -- officers wear a tie
        local tieColor = if brightness > 0.55 then DARK else look.Trim:Lerp(Color3.new(0, 0, 0), 0.3)
        wear(folder, "TieKnot", Vector3.new(0.18, 0.13, 0.06), cf * CFrame.new(0, y + height * 0.44, front - 0.19), tieColor, Enum.Material.Fabric, torso)
        wear(folder, "Tie", Vector3.new(0.12, height * 0.22, 0.05), cf * CFrame.new(0, y + height * 0.31, front - 0.19), tieColor, Enum.Material.Fabric, torso)
    end
    if look.Epaulettes then
        for _, side in { -1, 1 } do
            local ep = wear(folder, "Epaulette", Vector3.new(s.X * 0.24, 0.12, s.Z * 0.9), cf * CFrame.new(side * s.X * 0.38, s.Y / 2 + 0.05, 0), look.HatColor, Enum.Material.Fabric, torso)
            if look.Gold then
                wear(folder, "EpauletteTrim", Vector3.new(s.X * 0.25, 0.04, 0.08), ep.CFrame * CFrame.new(0, 0.06, -s.Z * 0.3), GOLD, Enum.Material.Metal, torso)
                wear(folder, "EpauletteTrim", Vector3.new(s.X * 0.25, 0.04, 0.08), ep.CFrame * CFrame.new(0, 0.06, s.Z * 0.3), GOLD, Enum.Material.Metal, torso)
                wear(folder, "EpauletteStar", Vector3.new(0.14, 0.05, 0.14), ep.CFrame * CFrame.new(0, 0.07, 0) * CFrame.Angles(0, math.rad(45), 0), GOLD, Enum.Material.Metal, torso)
            end
        end
    end
    if look.Vip and look.Gold then
        -- aiguillette: a golden cord from the shoulder across the chest
        for index, angle in { 28, 44 } do
            wear(folder, "Cord", Vector3.new(0.06, height * 0.5, 0.05), cf * CFrame.new(-s.X * 0.3, y + height * 0.2, front - 0.2) * CFrame.Angles(0, 0, math.rad(-angle)) * CFrame.new(0, -height * 0.05 * index, 0), GOLD, Enum.Material.Metal, torso)
        end
    end
    if lower then
        -- belt with the ticket machine on the hip
        local ls, lcf = lower.Size, lower.CFrame
        wear(folder, "Belt", Vector3.new(ls.X + 0.14, math.min(0.26, ls.Y * 0.8), ls.Z + 0.14), lcf * CFrame.new(0, ls.Y * 0.1, 0), DARK, Enum.Material.SmoothPlastic, lower)
        wear(folder, "Buckle", Vector3.new(0.3, 0.22, 0.06), lcf * CFrame.new(0, ls.Y * 0.1, -ls.Z / 2 - 0.08), if look.Gold then GOLD else SILVER, Enum.Material.Metal, lower)
        wear(folder, "TicketMachine", Vector3.new(0.2, 0.46, 0.38), lcf * CFrame.new(ls.X / 2 + 0.16, -0.04, -0.04), Color3.fromRGB(36, 40, 54), Enum.Material.SmoothPlastic, lower)
        wear(folder, "TicketMachineScreen", Vector3.new(0.03, 0.14, 0.22), lcf * CFrame.new(ls.X / 2 + 0.27, 0.08, -0.04), Color3.fromRGB(90, 230, 255), Enum.Material.Neon, lower)
        wear(folder, "TicketSlip", Vector3.new(0.03, 0.16, 0.16), lcf * CFrame.new(ls.X / 2 + 0.27, -0.2, -0.04), Color3.fromRGB(250, 250, 245), Enum.Material.SmoothPlastic, lower)
    end
end

local function addHat(folder, head, look)
    local s = head.Size
    local w = math.max(s.X, s.Z)
    local cf = head.CFrame
    local top = s.Y / 2
    -- the hat band takes the brighter of the vest and trim colours, so the hat belongs to the vest
    local _, _, vestValue = look.Vest:ToHSV()
    local _, _, trimValue = look.Trim:ToHSV()
    local bandColor = if vestValue >= trimValue then look.Vest else look.Trim
    local bandMaterial = if look.Neon then Enum.Material.Neon else Enum.Material.Fabric
    if look.Hat == "Cap" then
        -- baseball cap: a round crown, a rounded visor, a coloured band, a button and a badge
        rounded(wear(folder, "CapCrown", Vector3.new(w * 1.1, s.Y * 0.8, w * 1.12), cf * CFrame.new(0, top - s.Y * 0.12, 0), look.HatColor, Enum.Material.Fabric, head))
        wear(folder, "CapBand", Vector3.new(s.Y * 0.1, w * 1.1, w * 1.1), cf * CFrame.new(0, top - s.Y * 0.13, 0) * UPRIGHT, bandColor, bandMaterial, head, Enum.PartType.Cylinder)
        wear(folder, "CapVisor", Vector3.new(0.08, w * 0.98, w * 0.98), cf * CFrame.new(0, top - s.Y * 0.2, -w * 0.4) * CFrame.Angles(math.rad(-8), 0, 0) * UPRIGHT, look.HatColor:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.SmoothPlastic, head, Enum.PartType.Cylinder)
        wear(folder, "CapButton", Vector3.new(0.16, 0.16, 0.16), cf * CFrame.new(0, top + s.Y * 0.28, 0), look.HatColor:Lerp(Color3.new(0, 0, 0), 0.3), Enum.Material.Fabric, head, Enum.PartType.Ball)
        local badge = wear(folder, "CapBadge", Vector3.new(0.28, 0.26, 0.06), cf * CFrame.new(0, top + s.Y * 0.06, -w * 0.52) * CFrame.Angles(math.rad(14), 0, 0), GOLD, Enum.Material.Metal, head)
        badge.Reflectance = 0.25
    else
        -- peaked cap: band with a coloured stripe, wide top raised at the front, glossy peak,
        -- gold badge (and cord)
        wear(folder, "HatBand", Vector3.new(s.Y * 0.3, w * 1.06, w * 1.06), cf * CFrame.new(0, top - s.Y * 0.08, 0) * UPRIGHT, DARK, Enum.Material.Fabric, head, Enum.PartType.Cylinder)
        wear(folder, "HatStripe", Vector3.new(s.Y * 0.1, w * 1.09, w * 1.09), cf * CFrame.new(0, top - s.Y * 0.08, 0) * UPRIGHT, bandColor, bandMaterial, head, Enum.PartType.Cylinder)
        local tilt = CFrame.Angles(math.rad(7), 0, 0)
        wear(folder, "HatTop", Vector3.new(s.Y * 0.2, w * 1.36, w * 1.36), cf * CFrame.new(0, top + s.Y * 0.16, 0) * tilt * UPRIGHT, look.HatColor, Enum.Material.Fabric, head, Enum.PartType.Cylinder)
        wear(folder, "HatPiping", Vector3.new(s.Y * 0.05, w * 1.39, w * 1.39), cf * CFrame.new(0, top + s.Y * 0.16, 0) * tilt * UPRIGHT, if look.Gold then GOLD else DARK, if look.Gold then Enum.Material.Metal else Enum.Material.Fabric, head, Enum.PartType.Cylinder)
        local peak = wear(folder, "HatPeak", Vector3.new(0.08, w * 0.98, w * 0.98), cf * CFrame.new(0, top - s.Y * 0.2, -w * 0.38) * CFrame.Angles(math.rad(-12), 0, 0) * UPRIGHT, Color3.fromRGB(14, 14, 18), Enum.Material.SmoothPlastic, head, Enum.PartType.Cylinder)
        peak.Reflectance = 0.15
        local badge = wear(folder, "HatBadge", Vector3.new(0.34, 0.32, 0.06), cf * CFrame.new(0, top + s.Y * 0.04, -w * 0.56), GOLD, Enum.Material.Metal, head)
        badge.Reflectance = 0.25
        if look.Gold then
            wear(folder, "HatCord", Vector3.new(w * 0.95, 0.07, 0.06), cf * CFrame.new(0, top - s.Y * 0.14, -w * 0.55), GOLD, Enum.Material.Metal, head)
        end
    end
    if look.Shades then
        local lensColor = if look.Neon then look.Trim else Color3.fromRGB(12, 12, 16)
        for _, side in { -1, 1 } do
            wear(folder, "Lens", Vector3.new(s.X * 0.32, s.Y * 0.18, 0.05), cf * CFrame.new(side * s.X * 0.2, s.Y * 0.08, -s.Z / 2 - 0.04), lensColor, if look.Neon then Enum.Material.Neon else Enum.Material.Glass, head)
            wear(folder, "Arm", Vector3.new(0.04, 0.04, s.Z * 0.5), cf * CFrame.new(side * (s.X / 2 + 0.01), s.Y * 0.12, -s.Z * 0.25), GOLD, Enum.Material.Metal, head)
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
    addVest(folder, torso, look, character:FindFirstChild("LowerTorso"))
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
        if string.sub(old.Name, 1, 11) == "WardenTrail" then
            old:Destroy()
        end
    end
    local data = DataService.get(player)
    local look = data and Gear.equippedIn(data.Equipped, "Trail")
    if not look or look.None or not look.Colors then
        return
    end
    -- Flair (Shared/Gear): 1 = ribbon, 2 = + sparkles, 3 = longer, wider and more sparkles
    local flair = look.Flair or 1
    local keypoints, bright = {}, {}
    for index, color in look.Colors do
        local at = (index - 1) / math.max(#look.Colors - 1, 1)
        table.insert(keypoints, ColorSequenceKeypoint.new(at, color))
        table.insert(bright, ColorSequenceKeypoint.new(at, color:Lerp(Color3.new(1, 1, 1), 0.6)))
    end
    local function point(name, y)
        local attachment = Instance.new("Attachment")
        attachment.Name = name
        attachment.Position = Vector3.new(0, y, 0.45)
        attachment.Parent = root
        return attachment
    end
    local function ribbon(name, top, bottom, life)
        local trail = Instance.new("Trail")
        trail.Name = name
        trail.Attachment0 = point(name .. "A", top)
        trail.Attachment1 = point(name .. "B", bottom)
        trail.Lifetime = life
        trail.MinLength = 0.05
        trail.LightEmission = 1
        trail.LightInfluence = 0
        trail.FaceCamera = true
        trail.Parent = root
        return trail
    end
    local life = 0.5 + flair * 0.14
    -- a wide soft ribbon in the trail's colours ...
    local glow = ribbon("WardenTrail", 1 + flair * 0.12, -1.4 - flair * 0.14, life)
    glow.Color = ColorSequence.new(keypoints)
    glow.Brightness = 1.6
    glow.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.3), NumberSequenceKeypoint.new(0.5, 0.55), NumberSequenceKeypoint.new(1, 1) })
    glow.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.6, 0.7), NumberSequenceKeypoint.new(1, 0.1) })
    -- ... and a thin hot core
    local core = ribbon("WardenTrailCore", 0.3, -0.5, life * 0.75)
    core.Color = ColorSequence.new(bright)
    core.Brightness = 2.5
    core.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.7, 0.4), NumberSequenceKeypoint.new(1, 1) })
    core.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
    if flair >= 2 then
        local sparks = Instance.new("ParticleEmitter")
        sparks.Name = "WardenTrailSparks"
        sparks.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        sparks.Color = ColorSequence.new(bright)
        sparks.Rate = if flair >= 3 then 10 else 6
        sparks.Lifetime = NumberRange.new(0.5, 0.9)
        sparks.Speed = NumberRange.new(0.4, 1.4)
        sparks.SpreadAngle = Vector2.new(180, 180)
        sparks.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(0.3, 0.45), NumberSequenceKeypoint.new(1, 0) })
        sparks.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
        sparks.RotSpeed = NumberRange.new(-120, 120)
        sparks.LightEmission = 1
        sparks.LightInfluence = 0
        sparks.Parent = point("WardenTrailSparksAt", -0.3)
    end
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

local function lightBar(car, body, roofY, z, width, led)
    kitPart(car, body, "BarBase", Vector3.new(width, 0.22, 0.9), CFrame.new(0, roofY + 0.11, z), Color3.fromRGB(30, 32, 38), Enum.Material.Metal)
    local half = width / 2 - 0.1
    local colors = if led then { Color3.fromRGB(255, 170, 20), Color3.fromRGB(255, 255, 255) } else { Color3.fromRGB(255, 160, 20), Color3.fromRGB(255, 160, 20) }
    for index, side in { -1, 1 } do
        local lamp = kitPart(car, body, "Beacon", Vector3.new(half, 0.34, 0.74), CFrame.new(side * half / 2, roofY + 0.39, z), colors[index], Enum.Material.Neon)
        lamp.Transparency = 0.15
        lamp:SetAttribute("Blink", index)
        -- HazardLightController flashes it on each client while someone drives the car
        CollectionService:AddTag(lamp, "PatrolBeacon")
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

-- Paint colours of the Super patrol cars (they use the low Sport body).
local SUPER_COLORS = {
    Super_Shadow = { Main = Color3.fromRGB(28, 30, 36), Accent = Color3.fromRGB(255, 200, 40) },
    Super_Orange = { Main = Color3.fromRGB(245, 120, 20), Accent = Color3.fromRGB(24, 25, 30) },
    Super_Lime = { Main = Color3.fromRGB(150, 220, 40), Accent = Color3.fromRGB(24, 25, 30) },
}

local function paintParts(car, kind)
    local list = {}
    for _, part in car:GetDescendants() do
        if part:IsA("BasePart") and part:GetAttribute("Paint") == kind then
            table.insert(list, part)
        end
    end
    return list
end

-- A soft light pool under the car and a neon strip round the sills. Returns the neon parts.
local function underglow(car, color, brightness)
    for _, old in car:GetChildren() do
        if old.Name == "Underglow" or old.Name == "UnderglowStrip" then
            old:Destroy()
        end
    end
    local half = car:GetAttribute("HalfWidth") or 3.1
    local length = (car:GetAttribute("RearZ") or 7) - (car:GetAttribute("FrontZ") or -7) - 2.6
    local width = half * 2 - 1
    local y = (car:GetAttribute("BottomY") or -1) - 0.06
    local parts = {}
    local plate = kitPart(car, car.Chassis, "Underglow", Vector3.new(width, 0.06, length), CFrame.new(0, y, 0), color, Enum.Material.Neon)
    plate.Transparency = 0.75
    table.insert(parts, plate)
    local light = Instance.new("SurfaceLight")
    light.Face = Enum.NormalId.Bottom
    light.Color = color
    light.Range = 12
    light.Angle = 150
    light.Brightness = brightness
    light.Shadows = false
    light.Parent = plate
    for _, side in { -1, 1 } do
        -- along the sill, where it is seen from the side in daylight too
        local sill = kitPart(car, car.Chassis, "UnderglowStrip", Vector3.new(0.1, 0.14, length), CFrame.new(side * (half + 0.03), y + 0.16, 0), color, Enum.Material.Neon)
        local cross = kitPart(car, car.Chassis, "UnderglowStrip", Vector3.new(width, 0.14, 0.16), CFrame.new(0, y, side * length / 2), color, Enum.Material.Neon)
        table.insert(parts, sill)
        table.insert(parts, cross)
    end
    return parts
end

-- The owner's paint, rims and underglow (Gear.Paints / Rims / Glows) on the body panels.
local function customizeCar(car, player)
    local data = DataService.get(player)
    local equipped = data and data.Equipped or {}
    local paint = Gear.equippedIn(equipped, "Paint")
    if paint and not paint.Stock then
        for _, part in paintParts(car, "Main") do
            part.Color = paint.Color
            part.Material = MATERIALS[paint.Material or "SmoothPlastic"] or Enum.Material.SmoothPlastic
            part.Reflectance = paint.Reflectance or 0
            if paint.Rainbow then
                CollectionService:AddTag(part, "RarityRainbow")
            end
        end
        if paint.Accent then -- two-tone paints
            for _, part in paintParts(car, "Accent") do
                part.Color = paint.Accent
            end
        end
    end
    local rims = Gear.equippedIn(equipped, "Rims")
    if rims and not rims.Stock then
        -- a rim design: rim, spokes, hub cap and (Lip) a ring of light round the rim
        for _, part in paintParts(car, "Rim") do
            local spoke = part.Name == "Spoke"
            part.Color = if spoke and rims.Spoke then rims.Spoke else rims.Color
            part.Material = MATERIALS[(if spoke then rims.SpokeMaterial else nil) or rims.Material] or Enum.Material.Metal
            part.Reflectance = rims.Reflectance or 0
        end
        local radius = car:GetAttribute("WheelRadius") or 1.2
        for _, tyre in car:GetChildren() do
            if tyre:IsA("BasePart") and CollectionService:HasTag(tyre, "CarWheel") then
                local hub = tyre:FindFirstChild("Hub")
                if hub and rims.Hub then
                    hub.Color = rims.Hub
                    hub.Material = MATERIALS[rims.HubMaterial or ""] or Enum.Material.Metal
                end
                if rims.Lip then
                    local lip = Instance.new("Part")
                    lip.Name = "RimLip"
                    lip.Shape = Enum.PartType.Cylinder
                    lip.Size = Vector3.new(tyre.Size.X + 0.05, radius * 1.36, radius * 1.36)
                    lip.CFrame = tyre.CFrame
                    lip.Color = rims.Lip
                    lip.Material = Enum.Material.Neon
                    lip.CanCollide = false
                    lip.CanTouch = false
                    lip.CanQuery = false
                    lip.Massless = true
                    lip.CastShadow = false
                    local weld = Instance.new("WeldConstraint")
                    weld.Part0 = tyre
                    weld.Part1 = lip
                    weld.Parent = lip
                    lip.Parent = tyre
                end
            end
        end
    end
    local glow = Gear.equippedIn(equipped, "Glow")
    if glow and not glow.None then
        for _, part in underglow(car, glow.Color, 3) do
            if glow.Rainbow then
                CollectionService:AddTag(part, "RarityRainbow")
            end
        end
    end
end

-- The tier's police kit (Gear.Cars Kit 1-5) on the CarBuilder body: roof sign, light bar,
-- push bar and side stripes, underglow. Positions come from the body's attributes.
local function dressCar(car, item, player)
    local chassis = car.Chassis
    local roofY = car:GetAttribute("RoofY") or 3.2
    local roofMid = ((car:GetAttribute("CabinFrontZ") or -1.4) + (car:GetAttribute("CabinRearZ") or 2.4)) / 2
    local barZ, signZ = roofMid - 0.75, roofMid + 0.85
    local kit = item.Kit
    if kit == 1 then
        roofSign(car, chassis, roofY, roofMid, false)
    elseif kit == 2 then
        lightBar(car, chassis, roofY, roofMid, 3.2, false)
    elseif kit >= 3 then
        lightBar(car, chassis, roofY, barZ, 4.2, true)
        roofSign(car, chassis, roofY + 0.02, signZ, kit >= 4)
    end
    if kit >= 4 then
        local frontZ = car:GetAttribute("FrontZ") or -7
        local bottom = car:GetAttribute("BottomY") or -1
        local half = car:GetAttribute("HalfWidth") or 3.1
        local dark = Color3.fromRGB(26, 28, 32)
        kitPart(car, chassis, "PushBar", Vector3.new(4.4, 0.9, 0.3), CFrame.new(0, bottom + 0.75, frontZ - 0.45), dark, Enum.Material.Metal)
        for _, side in { -1, 1 } do
            kitPart(car, chassis, "PushBarPost", Vector3.new(0.3, 1.3, 0.3), CFrame.new(side * 1.5, bottom + 0.8, frontZ - 0.35), dark, Enum.Material.Metal)
            local length = ((car:GetAttribute("RearZ") or 7) - frontZ) * 0.62
            kitPart(car, chassis, "Stripe", Vector3.new(0.05, 0.22, length), CFrame.new(side * (half + 0.04), bottom + 1.42, 0), if kit >= 5 then GOLD else Color3.fromRGB(255, 200, 40), Enum.Material.Neon)
        end
    end
    if kit >= 5 then
        underglow(car, Color3.fromRGB(255, 190, 40), 2)
    end
    if player then
        customizeCar(car, player)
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

-- groundCF: the point on the ground where the car stands, facing its front.
function GearService.spawnCar(player, groundCF)
    local item = GearService.equipped(player, "Car")
    if not item then
        return nil
    end
    if cars[player] then
        cars[player]:Destroy()
        cars[player] = nil
    end
    local car = CarBuilder.build(if item.Super then "Sport" else "Sedan", SUPER_COLORS[item.Super or ""])
    car.Name = "PatrolCar_" .. player.UserId
    car.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- wheels and welds arrive together
    car:SetAttribute("GearId", item.Id)
    car:SetAttribute("MaxSpeed", item.MaxSpeed)
    car:SetAttribute("Accel", item.Torque * Config.Vehicle.AccelPerTorque)
    car:PivotTo(groundCF * CFrame.new(0, car:GetAttribute("GroundOffset") + 0.05, 0))
    dressCar(car, item, player)
    car.Parent = carsFolder
    VehicleService.register(car, player)
    cars[player] = car
    car.Destroying:Once(function()
        if cars[player] == car then
            cars[player] = nil
        end
    end)
    return car
end

-- The warden's own garage slot on their HQ lot (HQCatalog.PlayerCarSlot, or the first free
-- slot if an old save has a bay there), facing into the bay. nil if there is none.
local function homeSpot(player)
    local plot = player:GetAttribute("Plot")
    local data = DataService.get(player)
    if not plot or plot == 0 or not data or not data.HQ then
        return nil
    end
    local taken = HQLayout.slotsTaken(data.HQ)
    local index = if taken[HQCatalog.PlayerCarSlot] then nil else HQCatalog.PlayerCarSlot
    if not index then
        for i in HQCatalog.GarageSlots do
            if not taken[i] then
                index = i
                break
            end
        end
    end
    local slot = index and HQCatalog.GarageSlots[index]
    if not slot then
        return nil
    end
    -- the bay's open end (local -Z) faces the office: drive in nose first, towards +Z
    local bay = HQLayout.worldCFrame("GarageBay", slot.X, slot.Z, slot.R)
    return PlotLayout.toWorld(plot, bay * CFrame.Angles(0, math.pi, 0))
end

-- Puts the warden's car in their garage slot (a new one, or the one that is out). Returns
-- true when it is parked there.
function GearService.parkHome(player)
    if not GearService.equipped(player, "Car") then
        return false
    end
    local current = cars[player]
    if current then
        local seat = current:FindFirstChild("DriveSeat")
        if seat and seat.Occupant then
            return false -- someone is driving it
        end
    end
    local groundCF = homeSpot(player)
    if not groundCF then
        return false
    end
    return GearService.spawnCar(player, groundCF) ~= nil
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
    -- the patrol car waits in the HQ garage from the start (the plot is given a moment later)
    task.spawn(function()
        local waited = 0
        while player.Parent and not player:GetAttribute("Plot") and waited < 20 do
            waited += task.wait(0.5)
        end
        if player.Parent and not cars[player] then
            GearService.parkHome(player)
        end
    end)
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
        -- A cheat can fire this event itself with purchased = true: ask Roblox before granting.
        if purchased and passId == Gear.VipGamePassId and Guard.ownsPass(player, passId) then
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
            -- the car drives home to the garage; with no garage slot it just goes away
            if GearService.parkHome(player) then
                notify:FireClient(player, K("gear.car_home"))
            elseif cars[player] then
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

    -- Beacons (tag PatrolBeacon) flash on the clients while someone drives the car, so their
    -- Transparency and PointLight changes are not replicated to every player.
end

return GearService
