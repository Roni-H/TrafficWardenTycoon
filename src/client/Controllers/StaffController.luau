--!nonstrict
--[[
    StaffController - your FIELD wardens (Role "Field", chosen when hiring) walk their
    areas, so the company you build is visible in the city. Purely visual and local: the
    tickets they write are booked by CompanyService on the server. Office wardens sit at
    their desks instead (OfficePadController).

    Each warden is a real R6 character (Humanoid + Animator playing Roblox's own walk and
    idle animations) in the company uniform: navy shirt, hi-vis vest with a reflective
    stripe and a cap. It walks along the pavement from parking bay to parking bay on the
    same side of the street, stops now and then to write a ticket (arm up, notepad out,
    "+$" pops up) and walks on. The root is anchored and moved by CFrame, so no physics can
    knock it over. Only wardens near the camera are drawn.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))

local Util = script.Parent.Parent:WaitForChild("Util")
local ClientState = require(Util:WaitForChild("ClientState"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))
local Graphics = require(Util:WaitForChild("Graphics"))

local MAX_WARDENS = 12 -- field wardens drawn at once (office staff sit at their desks)
local MAX_WARDENS_LIGHT = 6 -- ... on a phone / the Performance graphics setting
local SHOW_RADIUS = 320
-- hidden only a bit further out than shown, so a warden walking along the edge doesn't
-- flicker in and out (and reload its animations) every frame
local HIDE_RADIUS = SHOW_RADIUS + 30
local WALK_SPEED = 7
-- Roblox's default R6 animations (the same ones the default Animate script uses)
local ANIM_WALK = "rbxassetid://180426354"
local ANIM_IDLE = "rbxassetid://180435571"

local VEST = Color3.fromRGB(214, 236, 40)
local STRIPE = Color3.fromRGB(225, 228, 234)
local NAVY = Color3.fromRGB(30, 40, 66)
local SKIN = { Color3.fromRGB(255, 204, 153), Color3.fromRGB(234, 184, 146), Color3.fromRGB(204, 142, 105), Color3.fromRGB(160, 110, 80), Color3.fromRGB(110, 74, 52) }

local StaffController = {}

local folder
local wardens = {} -- [name] = warden
local rates = {} -- [name] = what that warden earns per second after wages (CompanyService.summary)
local POP_MAX_SECONDS = 30 -- a pop never claims more than this much time (the warden was out of sight)
local spotsByArea = {} -- [areaId] = { spot info }

local function part(model, name, size, color, material)
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.Anchored = true
    p.CanCollide = false
    p.CanQuery = false
    p.CanTouch = false
    p.CastShadow = false
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Parent = model
    return p
end

-- A loose body part of the rig (moved by its Motor6D, so not anchored).
local function limb(model, name, size, color, material)
    local p = part(model, name, size, color, material)
    p.Anchored = false
    p.Massless = true
    return p
end

local function motor(name, part0, part1, c0, c1)
    local joint = Instance.new("Motor6D")
    joint.Name = name
    joint.Part0 = part0
    joint.Part1 = part1
    joint.C0 = c0
    joint.C1 = c1
    joint.Parent = part0
    return joint
end

local function weld(part0, part1, c0)
    local joint = Instance.new("Weld")
    joint.Part0 = part0
    joint.Part1 = part1
    joint.C0 = c0
    joint.Parent = part1
    return joint
end

-- Standard R6 rig (same joint names and offsets as a Roblox R6 character).
local function buildFigure(name)
    local model = Instance.new("Model")
    model.Name = "Warden_" .. name
    local skin = SKIN[math.random(#SKIN)]
    local pants = Color3.fromRGB(26, 28, 36)
    local parts = {}
    parts.Root = part(model, "HumanoidRootPart", Vector3.new(2, 2, 1), NAVY)
    parts.Root.Transparency = 1
    parts.Torso = limb(model, "Torso", Vector3.new(2, 2, 1), NAVY)
    parts.Head = limb(model, "Head", Vector3.new(2, 1, 1), skin)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.Head
    mesh.Scale = Vector3.new(1.25, 1.25, 1.25)
    mesh.Parent = parts.Head
    local face = Instance.new("Decal")
    face.Name = "face"
    face.Texture = "rbxasset://textures/face.png"
    face.Parent = parts.Head
    parts.LArm = limb(model, "Left Arm", Vector3.new(1, 2, 1), NAVY)
    parts.RArm = limb(model, "Right Arm", Vector3.new(1, 2, 1), NAVY)
    parts.LLeg = limb(model, "Left Leg", Vector3.new(1, 2, 1), pants)
    parts.RLeg = limb(model, "Right Leg", Vector3.new(1, 2, 1), pants)
    -- hands in skin colour, so the uniform sleeves read as sleeves
    for _, arm in { parts.LArm, parts.RArm } do
        local hand = limb(model, "Hand", Vector3.new(1.02, 0.4, 1.02), skin)
        weld(arm, hand, CFrame.new(0, -0.81, 0))
    end

    local half = math.pi / 2
    motor("RootJoint", parts.Root, parts.Torso, CFrame.Angles(-half, 0, math.pi), CFrame.Angles(-half, 0, math.pi))
    motor("Neck", parts.Torso, parts.Head, CFrame.new(0, 1, 0) * CFrame.Angles(-half, 0, math.pi), CFrame.new(0, -0.5, 0) * CFrame.Angles(-half, 0, math.pi))
    parts.RightShoulder = motor("Right Shoulder", parts.Torso, parts.RArm, CFrame.new(1, 0.5, 0) * CFrame.Angles(0, half, 0), CFrame.new(-0.5, 0.5, 0) * CFrame.Angles(0, half, 0))
    motor("Left Shoulder", parts.Torso, parts.LArm, CFrame.new(-1, 0.5, 0) * CFrame.Angles(0, -half, 0), CFrame.new(0.5, 0.5, 0) * CFrame.Angles(0, -half, 0))
    motor("Right Hip", parts.Torso, parts.RLeg, CFrame.new(1, -1, 0) * CFrame.Angles(0, half, 0), CFrame.new(0.5, 1, 0) * CFrame.Angles(0, half, 0))
    motor("Left Hip", parts.Torso, parts.LLeg, CFrame.new(-1, -1, 0) * CFrame.Angles(0, -half, 0), CFrame.new(-0.5, 1, 0) * CFrame.Angles(0, -half, 0))
    parts.ShoulderC0 = parts.RightShoulder.C0

    -- uniform: hi-vis vest with a reflective stripe, cap with a visor and a badge
    local vest = limb(model, "Vest", Vector3.new(2.1, 1.7, 1.12), VEST, Enum.Material.Fabric)
    weld(parts.Torso, vest, CFrame.new(0, 0.12, 0))
    local stripe = limb(model, "Stripe", Vector3.new(2.14, 0.18, 1.16), STRIPE, Enum.Material.Foil)
    weld(parts.Torso, stripe, CFrame.new(0, -0.15, 0))
    local badge = limb(model, "Badge", Vector3.new(0.3, 0.3, 0.05), Color3.fromRGB(255, 214, 60), Enum.Material.Metal)
    weld(parts.Torso, badge, CFrame.new(-0.5, 0.5, -0.59))
    local cap = limb(model, "Cap", Vector3.new(1.35, 0.45, 1.35), NAVY, Enum.Material.Fabric)
    weld(parts.Head, cap, CFrame.new(0, 0.62, 0.05))
    local visor = limb(model, "Visor", Vector3.new(1.1, 0.1, 0.55), NAVY)
    weld(parts.Head, visor, CFrame.new(0, 0.45, -0.75) * CFrame.Angles(math.rad(-10), 0, 0))
    parts.Pad = limb(model, "Pad", Vector3.new(0.7, 0.9, 0.1), Color3.fromRGB(240, 240, 240))
    weld(parts.RArm, parts.Pad, CFrame.new(0, -1.1, -0.45) * CFrame.Angles(math.rad(-60), 0, 0))
    parts.Pad.Transparency = 1

    local humanoid = Instance.new("Humanoid")
    humanoid.RigType = Enum.HumanoidRigType.R6
    humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
    humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
    humanoid.EvaluateStateMachine = false -- moved by CFrame, no physics states
    humanoid.Parent = model
    local animator = Instance.new("Animator")
    animator.Parent = humanoid
    parts.Animator = animator
    model.PrimaryPart = parts.Root

    local tag = Instance.new("BillboardGui")
    tag.Size = UDim2.fromOffset(140, 22)
    tag.StudsOffset = Vector3.new(0, 2.4, 0)
    tag.MaxDistance = 45
    tag.Adornee = parts.Head
    tag.Parent = parts.Head
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBold
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(255, 214, 60)
    label.TextStrokeTransparency = 0.4
    label.Text = name
    label.Parent = tag
    return model, parts
end

-- Animation tracks are loaded once the rig is in the world (the Animator needs that).
-- Loaded once per visit: a failed load is not retried every frame, because each attempt that
-- half-works adds a track and the Animator stops playing anything after 64.
local function ensureTracks(warden)
    if warden.TracksLoaded then
        return
    end
    warden.TracksLoaded = true
    local function load(id)
        local animation = Instance.new("Animation")
        animation.AnimationId = id
        local ok, track = pcall(function()
            return warden.Parts.Animator:LoadAnimation(animation)
        end)
        if ok and track then
            track.Looped = true
            return track
        end
        return nil
    end
    warden.Walk = load(ANIM_WALK)
    warden.Idle = load(ANIM_IDLE)
    if warden.Idle then
        warden.Idle:Play()
    end
end

-- Tracks stop when the rig leaves the world. Destroy them (a dropped reference still counts
-- towards the Animator's 64-track limit) so the next visit loads fresh ones.
local function dropTracks(warden)
    for _, track in { warden.Walk, warden.Idle } do
        track:Stop(0)
        track:Destroy()
    end
    warden.Walk, warden.Idle, warden.WasWalking, warden.TracksLoaded = nil, nil, nil, nil
end

-- "+$" over the warden's head when a ticket is written: what this warden earned since the
-- last pop at their own rate, the same per-warden Rate the desk wardens' pops use.
local function popTicket(warden)
    local now = os.clock()
    local elapsed = math.min(now - (warden.LastPop or now - 10), POP_MAX_SECONDS)
    warden.LastPop = now
    warden.Owed = (warden.Owed or 0) + (rates[warden.Name] or 0) * elapsed
    local amount = math.floor(warden.Owed)
    if amount < 1 then
        return
    end
    warden.Owed -= amount
    local gui = Instance.new("BillboardGui")
    gui.Size = UDim2.fromOffset(140, 34)
    gui.StudsOffsetWorldSpace = Vector3.new(0, 3.5, 0)
    gui.AlwaysOnTop = true
    gui.MaxDistance = 70
    gui.Adornee = warden.Parts.Head
    gui.Parent = warden.Model
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(80, 230, 120)
    label.TextStrokeTransparency = 0.2
    label.Text = "\u{1F9FE} +" .. Format.money(amount)
    label.Parent = gui
    TweenService:Create(gui, TweenInfo.new(1.8, Enum.EasingStyle.Quad), { StudsOffsetWorldSpace = Vector3.new(0, 6.5, 0) }):Play()
    TweenService:Create(label, TweenInfo.new(1.8), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
    task.delay(1.9, function()
        gui:Destroy()
    end)
end

-- Place the rig: base = feet on the ground facing the walk direction.
local function pose(warden, base, walking, writing)
    local parts = warden.Parts
    parts.Root.CFrame = base * CFrame.new(0, 3, 0)
    ensureTracks(warden)
    if walking ~= warden.WasWalking then
        warden.WasWalking = walking
        if walking then
            if warden.Walk then
                warden.Walk:Play(0.2)
                warden.Walk:AdjustSpeed(WALK_SPEED / 12)
            end
        elseif warden.Walk then
            warden.Walk:Stop(0.25)
        end
    end
    if writing ~= warden.WasWriting then
        warden.WasWriting = writing
        -- arm up holding the notepad while writing
        parts.RightShoulder.C0 = if writing then parts.ShoulderC0 * CFrame.Angles(0, 0, math.rad(75)) else parts.ShoulderC0
        parts.Pad.Transparency = if writing then 0 else 1
        if writing then
            popTicket(warden)
        end
    end
end

-- Pavement point next to each parking bay, grouped by area. The map streams in, so spots
-- keep arriving (and come back as new parts): they are kept by position, once each.
local knownSpots = {}
local function collectSpot(spot)
    if not spot:IsA("BasePart") then
        return false
    end
    local curb = spot:GetAttribute("CurbDir")
    local area = spot:GetAttribute("AreaId")
    if not curb or not area then
        return false
    end
    local key = string.format("%d,%d", math.round(spot.Position.X), math.round(spot.Position.Z))
    if knownSpots[key] then
        return false
    end
    knownSpots[key] = true
    local top = spot.Position.Y + spot.Size.Y / 2
    local y = spot:GetAttribute("SidewalkY") or (top + 0.1)
    local p = spot.Position + curb * 5.5
    local list = spotsByArea[area] or {}
    spotsByArea[area] = list
    table.insert(list, { Position = Vector3.new(p.X, y, p.Z), Curb = curb })
    return true
end

local function collectSpots()
    for _, spot in CollectionService:GetTagged(Config.Violations.SpotTag) do
        collectSpot(spot)
    end
end

-- A new warden starts near the camera if its area has a bay there, so you see them.
local function startSpot(list)
    local camera = Workspace.CurrentCamera
    if not camera then
        return list[math.random(#list)]
    end
    local eye = camera.CFrame.Position
    local near = {}
    for _, info in list do
        if (info.Position - eye).Magnitude < 140 then
            table.insert(near, info)
        end
    end
    if #near > 0 then
        return near[math.random(#near)]
    end
    return list[math.random(#list)]
end

local function nextSpot(warden)
    local list = spotsByArea[warden.Area]
    if not list or #list == 0 then
        return nil
    end
    local here = warden.Spot
    if here then
        local options = {}
        for _, info in list do
            local offset = info.Position - here.Position
            local flat = Vector3.new(offset.X, 0, offset.Z)
            if info ~= here and info.Curb:Dot(here.Curb) > 0.9 and math.abs(flat:Dot(here.Curb)) < 1.5
                and flat.Magnitude > 10 and flat.Magnitude < 90 and math.abs(offset.Y) < 1 then
                -- keep walking the same way most of the time
                local forward = warden.Direction and flat.Unit:Dot(warden.Direction) > 0
                table.insert(options, { Info = info, Weight = if forward then 4 else 1 })
            end
        end
        if #options > 0 then
            local total = 0
            for _, option in options do
                total += option.Weight
            end
            local roll = math.random() * total
            for _, option in options do
                roll -= option.Weight
                if roll <= 0 then
                    return option.Info, false
                end
            end
        end
    end
    return list[math.random(#list)], true -- somewhere new
end

local function newWarden(name, area)
    local model, parts = buildFigure(name)
    local warden = { Name = name, Area = area, Model = model, Parts = parts, Swing = 0, Wait = 0 }
    local list = spotsByArea[area]
    local first = list and #list > 0 and startSpot(list)
    if not first then
        model:Destroy()
        return nil
    end
    warden.Spot = first
    warden.Position = first.Position
    warden.Facing = Vector3.new(-first.Curb.Z, 0, first.Curb.X)
    return warden
end

local function maxWardens()
    return if Graphics.light() then MAX_WARDENS_LIGHT else MAX_WARDENS
end

local function sync()
    local company = ClientState.get("Company")
    local staff = company and company.Staff or {}
    local wanted = {}
    local count = 0
    for _, member in staff do
        rates[member.Name] = member.Rate or 0
        if member.Role == "Field" and member.OnDuty and member.AreaId and count < maxWardens() then
            wanted[member.Name] = member.AreaId
            count += 1
        end
    end
    for name, warden in wardens do
        if wanted[name] ~= warden.Area then
            warden.Model:Destroy()
            wardens[name] = nil
        end
    end
    for name, area in wanted do
        if not wardens[name] then
            wardens[name] = newWarden(name, area)
        end
    end
end

-- Where every field warden is right now (the maps draw them): { [name] = Vector3 }
function StaffController.positions()
    local result = {}
    for name, warden in wardens do
        if warden.Position then
            result[name] = warden.Position
        end
    end
    return result
end

function StaffController.start()
    folder = Instance.new("Folder")
    folder.Name = "StaffWardens"
    folder.Parent = Workspace
    task.defer(function()
        collectSpots()
        ClientState.observe("Company", sync)
        Graphics.Changed:Connect(sync)
        sync()
        -- more bays stream in: a warden that had nowhere to stand can start now
        local pending = false
        CollectionService:GetInstanceAddedSignal(Config.Violations.SpotTag):Connect(function(spot)
            if collectSpot(spot) and not pending then
                pending = true
                task.delay(1, function()
                    pending = false
                    sync()
                end)
            end
        end)
    end)

    RunService.Heartbeat:Connect(FrameBudget.wrap("Staff", function(dt)
        local camera = Workspace.CurrentCamera
        if not camera then
            return
        end
        local eye = camera.CFrame.Position
        for _, warden in wardens do
            if warden.Wait > 0 then
                warden.Wait -= dt
            elseif warden.Target then
                local offset = warden.Target.Position - warden.Position
                local flat = Vector3.new(offset.X, 0, offset.Z)
                local step = WALK_SPEED * dt
                if flat.Magnitude <= step then
                    warden.Position = warden.Target.Position
                    warden.Spot = warden.Target
                    warden.Target = nil
                    -- stop to write a ticket now and then
                    if math.random() < 0.3 then
                        warden.Wait = 4 + math.random() * 2
                        warden.Writing = true
                        warden.Facing = -warden.Spot.Curb
                    else
                        warden.Wait = 0.6 + math.random()
                    end
                else
                    warden.Direction = flat.Unit
                    warden.Facing = flat.Unit
                    warden.Position += flat.Unit * step + Vector3.new(0, offset.Y * math.min(dt * 4, 1), 0)
                    warden.Swing += dt * 9
                end
            else
                warden.Writing = false
                local target, jump = nextSpot(warden)
                if target and jump then
                    -- a new street: move there only while nobody can see either place
                    if (warden.Position - eye).Magnitude > SHOW_RADIUS and (target.Position - eye).Magnitude > SHOW_RADIUS then
                        warden.Position = target.Position
                        warden.Spot = target
                    else
                        warden.Direction = warden.Direction and -warden.Direction
                        warden.Wait = 1
                    end
                else
                    warden.Target = target
                end
            end
            local distance = (warden.Position - eye).Magnitude
            local near = distance < (if warden.Model.Parent then HIDE_RADIUS else SHOW_RADIUS)
            if near then
                if warden.Model.Parent ~= folder then
                    warden.Model.Parent = folder
                end
                local walking = warden.Target ~= nil and warden.Wait <= 0
                local base = CFrame.lookAt(warden.Position, warden.Position + warden.Facing)
                pose(warden, base, walking, warden.Writing == true)
            elseif warden.Model.Parent then
                warden.Model.Parent = nil
                dropTracks(warden)
            end
        end
    end))
end

return StaffController
