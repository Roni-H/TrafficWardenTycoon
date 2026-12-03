--!nonstrict
--[[
    SecretController - uncle's secrets at the own office (Shared/Secrets, Config.Secrets,
    server: SecretService). Something to wonder about from the first minute and to come back
    for at levels 10, 15 and 25:

      Safe    a rusty safe beside the front door with a padlock and "Level 10" over it.
      Dig     uncle's map (in the safe) shows an X in the side yard: a mound and a shovel.
              A few holds of E dig a chest up.
      Vault   a steel vault on the 2nd storey's front gallery, once there is a 2nd storey.
              It needs the chest's golden key.

    Locked: a label with the level, E only reads the note on it. Ready: a breathing gold
    outline, a bobbing label and a notification ("go back to the office"). Opening: the door
    swings open, light, coins fly, a banner says what was inside and where the next secret
    is. Then the opened piece fades away for good (it would only stand in the way). Built
    locally, only at the own office; the labels show only on the own plot (HQLabels).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared:WaitForChild("Config"))
local Format = require(Shared:WaitForChild("Format"))
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local Locale = require(Shared:WaitForChild("Locale"))
local Onboarding = require(Shared:WaitForChild("Onboarding"))
local PlotLayout = require(Shared:WaitForChild("PlotLayout"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Secrets = require(Shared:WaitForChild("Secrets"))

local Client = script.Parent.Parent
local Util = Client:WaitForChild("Util")
local Banner = require(Util:WaitForChild("Banner"))
local ClientState = require(Util:WaitForChild("ClientState"))
local HQLabels = require(Util:WaitForChild("HQLabels"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token
local RGB, V = Color3.fromRGB, Vector3.new
local M = Enum.Material

local GOLD = RGB(255, 196, 40)
local GOLD_DARK = RGB(200, 140, 30)
local RUST = RGB(84, 92, 80)
local STEEL = RGB(120, 128, 140)
local DIRT = RGB(110, 78, 48)
local WOOD = RGB(140, 96, 56)

-- How the pieces face: local -Z is the front. The safe looks at the street, the vault down
-- the gallery towards the stairs (-x).
local YAW = { Safe = 0, Dig = 0, Vault = math.rad(90) }
local ICONS = { Safe = "\u{1F512}", Dig = "\u{26CF}\u{FE0F}", Vault = "\u{1F3E6}" }

local SecretController = {}

local built = {} -- [id] = { Model, Key, Status, Door?, Label?, Prompt?, Contents? }
local lastStatus = {} -- [id] = status after the last sync (for the "ready" notification)
local animating = {} -- [id] = true while it opens: no rebuild until the show is over
local busy = false
local synced = false
local sync -- forward (the shows call it when they are over)

local function tween(object, seconds, goal, style, direction)
    local t = TweenService:Create(object, TweenInfo.new(seconds, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out), goal)
    t:Play()
    return t
end

local function piece(parent, name, size, cframe, color, material, props)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cframe
    part.Color = color
    part.Material = material or M.SmoothPlastic
    part.Anchored = true
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    for key, value in props or {} do
        part[key] = value
    end
    part.Parent = parent
    return part
end

local function cylinder(parent, name, length, diameter, cframe, color, material, props)
    -- a cylinder's axis is its X: callers turn it with cframe
    local part = piece(parent, name, V(length, diameter, diameter), cframe, color, material, props)
    part.Shape = Enum.PartType.Cylinder
    return part
end

local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- a cylinder standing up
local FACING = CFrame.Angles(0, math.rad(90), 0) -- a cylinder lying along Z (a dial on a door)

-- The world CFrame of the secret's spot on the own plot (y from a ray onto the ground for
-- the pieces outside; the vault stands on the 2nd storey's floor).
local function spotCFrame(id, level)
    local point = Secrets.point(id, level)
    if not point then
        return nil
    end
    local transform = PlotLayout.myTransform()
    local base = transform * CFrame.new(HQCatalog.Origin + point) * CFrame.Angles(0, YAW[id], 0)
    if id ~= "Vault" then
        local params = RaycastParams.new()
        local ignore = {}
        for _, player in Players:GetPlayers() do
            if player.Character then
                table.insert(ignore, player.Character)
            end
        end
        for _, entry in built do
            table.insert(ignore, entry.Model)
        end
        params.FilterDescendantsInstances = ignore
        params.FilterType = Enum.RaycastFilterType.Exclude
        local hit = Workspace:Raycast(base.Position + V(0, 8, 0), V(0, -20, 0), params)
        -- only the ground right there (not a sign or a roof edge above it)
        if hit and math.abs(hit.Position.Y - base.Position.Y) < 3 then
            base = base - base.Position + V(base.Position.X, hit.Position.Y, base.Position.Z)
        end
    end
    return base
end

-- Moves every part (built round the origin, y = 0 on the floor) onto the spot.
local function place(model, cframe)
    for _, part in model:GetDescendants() do
        if part:IsA("BasePart") then
            part.CFrame = cframe * part.CFrame
        end
    end
end

-- A label over the piece: big title, smaller name. Returns the two labels.
local function label(model, height)
    local anchor = piece(model, "LabelAnchor", V(0.2, 0.2, 0.2), CFrame.new(0, height, 0), GOLD, nil, { Transparency = 1 })
    local gui = Instance.new("BillboardGui")
    gui.Name = "SecretLabel"
    gui.Size = UDim2.fromScale(9, 2.6)
    gui.StudsOffsetWorldSpace = V(0, 0.8, 0)
    gui.MaxDistance = 140
    gui.LightInfluence = 0
    gui.Adornee = anchor
    gui.Parent = anchor
    HQLabels.add(gui)
    local function line(name, y, h, color, font)
        local text = Instance.new("TextLabel")
        text.Name = name
        text.BackgroundTransparency = 1
        text.Position = UDim2.fromScale(0, y)
        text.Size = UDim2.fromScale(1, h)
        text.TextScaled = true
        text.Font = font
        text.TextColor3 = color
        text.TextStrokeTransparency = 0.2
        text.TextStrokeColor3 = RGB(20, 16, 8)
        text.Parent = gui
        return text
    end
    local title = line("Title", 0, 0.6, GOLD, Enum.Font.FredokaOne)
    local name = line("Name", 0.6, 0.4, Color3.new(1, 1, 1), Enum.Font.GothamBold)
    return anchor, gui, title, name
end

local function prompt(parent, holdSeconds)
    local p = Instance.new("ProximityPrompt")
    p.KeyboardKeyCode = Enum.KeyCode.E
    p.HoldDuration = holdSeconds
    p.MaxActivationDistance = 10
    p.RequiresLineOfSight = false
    p.Parent = parent
    return p
end

-- A breathing gold outline: "this can be opened now". (No beam into the sky: it cost
-- frames and stood in the way.)
local function readyCue(model)
    local outline = Instance.new("Highlight")
    outline.FillTransparency = 0.85
    outline.FillColor = GOLD
    outline.OutlineColor = GOLD
    outline.DepthMode = Enum.HighlightDepthMode.Occluded
    outline.Parent = model
    TweenService:Create(outline, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { OutlineTransparency = 0.7, FillTransparency = 1 }):Play()
    return nil, outline
end

-- Cash, gold bars and (for the safe) a rolled-up map inside a box (local coordinates).
local function contents(model, y, depth, withMap)
    local folder = Instance.new("Model")
    folder.Name = "Contents"
    folder.Parent = model
    for i = -1, 1 do
        piece(folder, "GoldBar", V(0.9, 0.4, 0.5), CFrame.new(i * 0.95, y + 0.2, 0.2), GOLD, M.Metal, { Reflectance = 0.25 })
    end
    piece(folder, "GoldBar", V(0.9, 0.4, 0.5), CFrame.new(-0.45, y + 0.6, 0.2), GOLD, M.Metal, { Reflectance = 0.25 })
    piece(folder, "GoldBar", V(0.9, 0.4, 0.5), CFrame.new(0.5, y + 0.6, 0.2), GOLD, M.Metal, { Reflectance = 0.25 })
    for i = 0, 2 do
        piece(folder, "Cash", V(0.9, 0.35, 0.5), CFrame.new(-0.6 + i * 0.6, y + 1.0, depth * 0.1) * CFrame.Angles(0, math.rad(i * 15 - 15), 0), RGB(90, 180, 90), M.SmoothPlastic)
    end
    if withMap then
        cylinder(folder, "Map", 1.6, 0.4, CFrame.new(0.2, y + 1.5, 0.3) * CFrame.Angles(0, math.rad(20), 0), RGB(232, 214, 170), M.Fabric)
    end
    local light = Instance.new("PointLight")
    light.Color = GOLD
    light.Range = 10
    light.Brightness = 0
    light.Parent = folder:FindFirstChild("GoldBar")
    return folder, light
end

-- A box with an open front (so its inside shows once the door swings), a door hinged on
-- the +x edge and a dial and handle on it. Returns the model, the door parts and the hinge.
local function strongbox(model, size, color, material, trim)
    local w, h, d = size.X, size.Y, size.Z
    local t = 0.3
    local lift = 0.3
    local y0 = lift + h / 2
    for _, sx in { -1, 1 } do
        for _, sz in { -1, 1 } do
            piece(model, "Foot", V(0.5, lift, 0.5), CFrame.new(sx * (w / 2 - 0.35), lift / 2, sz * (d / 2 - 0.35)), RGB(40, 40, 44), M.Metal)
        end
    end
    local solid = { CanCollide = true }
    piece(model, "Back", V(w, h, t), CFrame.new(0, y0, d / 2 - t / 2), color, material, solid)
    piece(model, "Left", V(t, h, d), CFrame.new(-w / 2 + t / 2, y0, 0), color, material, solid)
    piece(model, "Right", V(t, h, d), CFrame.new(w / 2 - t / 2, y0, 0), color, material, solid)
    piece(model, "Top", V(w, t, d), CFrame.new(0, lift + h - t / 2, 0), color, material, solid)
    local bottom = piece(model, "Bottom", V(w, t, d), CFrame.new(0, lift + t / 2, 0), color, material, solid)
    piece(model, "Inside", V(w - 2 * t, h - 2 * t, 0.05), CFrame.new(0, y0, d / 2 - t - 0.03), RGB(30, 26, 22), M.SmoothPlastic)
    if trim then
        piece(model, "TrimTop", V(w + 0.1, 0.18, d + 0.1), CFrame.new(0, lift + h - 0.3, 0), trim, M.Metal)
        piece(model, "TrimBottom", V(w + 0.1, 0.18, d + 0.1), CFrame.new(0, lift + 0.3, 0), trim, M.Metal)
    end
    -- the door, in front of the box
    local doorZ = -d / 2 - 0.12
    local door = {}
    local doorPart = piece(model, "Door", V(w - 0.1, h - 0.1, 0.24), CFrame.new(0, y0, doorZ), color:Lerp(Color3.new(0, 0, 0), 0.12), material, solid)
    table.insert(door, doorPart)
    table.insert(door, piece(model, "DoorRim", V(w - 0.6, h - 0.6, 0.06), CFrame.new(0, y0, doorZ - 0.14), color:Lerp(Color3.new(1, 1, 1), 0.08), material))
    table.insert(door, cylinder(model, "Dial", 0.2, math.min(w, h) * 0.32, CFrame.new(-w * 0.12, y0 + h * 0.08, doorZ - 0.25) * FACING, trim or STEEL, M.Metal, { Reflectance = 0.2 }))
    table.insert(door, cylinder(model, "DialKnob", 0.25, 0.35, CFrame.new(-w * 0.12, y0 + h * 0.08, doorZ - 0.38) * FACING, RGB(30, 30, 34), M.Metal))
    table.insert(door, piece(model, "Handle", V(0.18, h * 0.3, 0.18), CFrame.new(-w / 2 + 0.45, y0, doorZ - 0.3), trim or STEEL, M.Metal))
    for _, hy in { -0.3, 0.3 } do
        piece(model, "Hinge", V(0.25, 0.6, 0.35), CFrame.new(w / 2 - 0.05, y0 + hy * h, doorZ), RGB(40, 40, 44), M.Metal)
    end
    local hinge = CFrame.new(w / 2 - 0.05, y0, doorZ)
    model.PrimaryPart = bottom
    return door, hinge, y0
end

-- Swings the door parts round the hinge (all world CFrames, after place()).
local function swing(doorParts, hinge, angle, seconds)
    local offsets = {}
    for _, part in doorParts do
        offsets[part] = hinge:ToObjectSpace(part.CFrame)
    end
    local value = Instance.new("NumberValue")
    value.Value = 0
    value.Changed:Connect(function(a)
        local turn = hinge * CFrame.Angles(0, a, 0)
        for part, offset in offsets do
            if part.Parent then
                part.CFrame = turn * offset
            end
        end
    end)
    local t = tween(value, seconds, { Value = angle }, Enum.EasingStyle.Back)
    t.Completed:Once(function()
        value:Destroy()
    end)
    if seconds <= 0 then
        value.Value = angle
    end
end

local OPEN_ANGLE = math.rad(-105)

-- Builders ---------------------------------------------------------------------------------

local function buildSafe(status)
    local model = Instance.new("Model")
    model.Name = "SecretSafe"
    local size = V(3.6, 4, 3)
    local door, hinge, y0 = strongbox(model, size, RUST, M.CorrodedMetal, GOLD_DARK)
    local entry = { Model = model, Door = door, Hinge = hinge }
    if status ~= "Open" then
        entry.Contents, entry.Light = contents(model, 0.6, size.Z, true)
    end
    if status == "Locked" then
        -- a chain across the door and a padlock on it
        local front = -size.Z / 2 - 0.45
        for i = -3, 3 do
            piece(model, "Chain", V(0.45, 0.16, 0.12), CFrame.new(i * 0.5, y0 + 0.3, front) * CFrame.Angles(0, 0, if i % 2 == 0 then 0 else math.rad(90)), RGB(150, 150, 156), M.Metal)
        end
        piece(model, "Padlock", V(0.9, 0.8, 0.35), CFrame.new(0, y0 - 0.2, front - 0.1), GOLD, M.Metal, { Reflectance = 0.2 })
        piece(model, "Shackle", V(0.6, 0.5, 0.12), CFrame.new(0, y0 + 0.3, front - 0.1), RGB(170, 170, 176), M.Metal)
    end
    entry.Height = size.Y + 1
    -- bigger, so it stands out from the street and from the junk by the door (GameSettings)
    local scale = Config.Secrets.SafeScale or 1
    if scale ~= 1 then
        for _, part in model:GetDescendants() do
            if part:IsA("BasePart") then
                part.Size *= scale
                part.CFrame = part.CFrame.Rotation + part.Position * scale
            end
        end
        entry.Hinge = CFrame.new(hinge.Position * scale)
        entry.Height *= scale
    end
    return entry
end

local function buildVault(status)
    local model = Instance.new("Model")
    model.Name = "SecretVault"
    local size = V(4.4, 5.4, 3.2)
    local door, hinge, y0 = strongbox(model, size, STEEL, M.DiamondPlate, GOLD)
    local entry = { Model = model, Door = door, Hinge = hinge }
    -- a big wheel on the door instead of a handle
    local doorZ = -size.Z / 2 - 0.12
    local wheelAt = CFrame.new(0.3, y0, doorZ - 0.45)
    table.insert(door, cylinder(model, "WheelHub", 0.3, 0.6, wheelAt * FACING, GOLD, M.Metal))
    for spoke = 0, 2 do
        table.insert(door, piece(model, "Spoke", V(2.2, 0.18, 0.18), wheelAt * CFrame.Angles(0, 0, math.rad(spoke * 60)), GOLD, M.Metal))
    end
    if status ~= "Open" then
        entry.Contents, entry.Light = contents(model, 0.7, size.Z, false)
    end
    if status == "NeedsKey" or status == "Locked" then
        -- a gold keyhole plate: the key from the buried chest goes here
        piece(model, "Keyhole", V(0.7, 1, 0.1), CFrame.new(-1.3, y0, doorZ - 0.18), GOLD, M.Metal, { Reflectance = 0.3 })
        piece(model, "KeyholeSlot", V(0.16, 0.45, 0.12), CFrame.new(-1.3, y0 - 0.05, doorZ - 0.22), RGB(20, 20, 24), M.SmoothPlastic)
    end
    entry.Height = size.Y + 1
    return entry
end

-- The chest of the dig: a wooden box with gold bands and a lid hinged at the back.
local function chest(model, at)
    local parts = {}
    local body = piece(model, "Chest", V(2.6, 1.3, 1.7), at * CFrame.new(0, 0.65, 0), WOOD, M.WoodPlanks)
    table.insert(parts, body)
    for _, x in { -0.9, 0.9 } do
        table.insert(parts, piece(model, "Band", V(0.2, 1.34, 1.74), at * CFrame.new(x, 0.65, 0), GOLD_DARK, M.Metal))
    end
    local lid = {}
    table.insert(lid, piece(model, "Lid", V(2.64, 0.45, 1.74), at * CFrame.new(0, 1.52, 0), WOOD:Lerp(Color3.new(0, 0, 0), 0.1), M.WoodPlanks))
    table.insert(lid, piece(model, "Lock", V(0.4, 0.5, 0.12), at * CFrame.new(0, 1.3, -0.9), GOLD, M.Metal))
    for _, part in lid do
        table.insert(parts, part)
    end
    return parts, lid, at * CFrame.new(0, 1.3, 0.87)
end

local function buildDig(status)
    local model = Instance.new("Model")
    model.Name = "SecretDig"
    local entry = { Model = model }
    -- shovel stuck in the ground
    local shovelAt = CFrame.new(2.4, 1.3, 0.6) * CFrame.Angles(math.rad(10), 0, math.rad(-18))
    piece(model, "ShovelHandle", V(0.22, 3.2, 0.22), shovelAt, WOOD, M.Wood)
    piece(model, "ShovelBlade", V(0.9, 1.0, 0.1), shovelAt * CFrame.new(0, -1.9, 0), STEEL, M.Metal)
    if status == "Open" then
        cylinder(model, "Hole", 0.1, 3.6, CFrame.new(0, 0.06, 0) * UPRIGHT, RGB(46, 32, 20), M.Ground)
        cylinder(model, "DirtPile", 0.6, 2.6, CFrame.new(-3.2, 0.3, 1) * UPRIGHT, DIRT, M.Ground)
        local _, lid, lidHinge = chest(model, CFrame.new(0.6, 0.1, -2.6) * CFrame.Angles(0, math.rad(-20), 0))
        for _, part in lid do
            part.CFrame = lidHinge * CFrame.Angles(math.rad(110), 0, 0) * lidHinge:ToObjectSpace(part.CFrame)
        end
        entry.Height = 3
        return entry
    end
    -- a patch of turned earth on the grass, the X on it and a mound of fresh earth
    cylinder(model, "DirtPatch", 0.06, 9, CFrame.new(0, 0.03, 0) * UPRIGHT, DIRT:Lerp(Color3.new(1, 1, 1), 0.08), M.Ground)
    for _, angle in { 45, -45 } do
        piece(model, "XMark", V(8.5, 0.1, 1.1), CFrame.new(0, 0.08, 0) * CFrame.Angles(0, math.rad(angle), 0), RGB(190, 40, 34), M.SmoothPlastic)
    end
    local mound = cylinder(model, "Mound", 0.7, 4.4, CFrame.new(0, 0.35, 0) * UPRIGHT, DIRT, M.Ground)
    local top = cylinder(model, "MoundTop", 0.5, 2.8, CFrame.new(0, 0.8, 0) * UPRIGHT, DIRT:Lerp(Color3.new(0, 0, 0), 0.1), M.Ground)
    entry.Mound = { mound, top }
    entry.Height = 3
    return entry
end

local BUILDERS = { Safe = buildSafe, Dig = buildDig, Vault = buildVault }

-- Show ------------------------------------------------------------------------------------

local function coins(at, count)
    for _ = 1, count do
        local coin = Instance.new("Part")
        coin.Name = "Coin"
        coin.Shape = Enum.PartType.Cylinder
        coin.Size = V(0.15, 0.7, 0.7)
        coin.Color = GOLD
        coin.Material = M.Metal
        coin.Reflectance = 0.3
        coin.CanQuery = false
        coin.CanTouch = false
        coin.CFrame = CFrame.new(at) * CFrame.Angles(math.random() * 6, math.random() * 6, 0)
        coin.Parent = Workspace
        coin.AssemblyLinearVelocity = V((math.random() - 0.5) * 22, 22 + math.random() * 14, (math.random() - 0.5) * 22)
        coin.AssemblyAngularVelocity = V(math.random() * 20, math.random() * 20, 0)
        task.delay(3 + math.random(), function()
            tween(coin, 0.4, { Transparency = 1 }).Completed:Wait()
            coin:Destroy()
        end)
    end
end

local function sparkle(parent, count, color)
    local sparkles = Instance.new("ParticleEmitter")
    sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
    sparkles.Color = ColorSequence.new(color or GOLD, Color3.new(1, 1, 1))
    sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
    sparkles.Lifetime = NumberRange.new(0.8, 1.6)
    sparkles.Speed = NumberRange.new(8, 16)
    sparkles.SpreadAngle = Vector2.new(70, 70)
    sparkles.LightEmission = 1
    sparkles.Rate = 0
    sparkles.Parent = parent
    sparkles:Emit(count)
    task.delay(2.5, function()
        sparkles:Destroy()
    end)
end

local function dirtBurst(at)
    local anchor = piece(Workspace, "DigDust", V(1, 1, 1), CFrame.new(at), DIRT, nil, { Transparency = 1 })
    local dust = Instance.new("ParticleEmitter")
    dust.Texture = "rbxasset://textures/particles/smoke_main.dds"
    dust.Color = ColorSequence.new(DIRT)
    dust.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 2.8) })
    dust.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.2), NumberSequenceKeypoint.new(1, 1) })
    dust.Lifetime = NumberRange.new(0.6, 1.1)
    dust.Speed = NumberRange.new(6, 12)
    dust.SpreadAngle = Vector2.new(50, 50)
    dust.Acceleration = V(0, -20, 0)
    dust.Rate = 0
    dust.Parent = anchor
    dust:Emit(26)
    for _ = 1, 6 do
        local clod = Instance.new("Part")
        clod.Size = V(0.4, 0.4, 0.4)
        clod.Color = DIRT
        clod.Material = M.Ground
        clod.CanQuery = false
        clod.CanTouch = false
        clod.CFrame = CFrame.new(at)
        clod.Parent = Workspace
        clod.AssemblyLinearVelocity = V((math.random() - 0.5) * 16, 14 + math.random() * 6, (math.random() - 0.5) * 16)
        task.delay(1.6, function()
            clod:Destroy()
        end)
    end
    task.delay(1.5, function()
        anchor:Destroy()
    end)
end

-- The opened piece fades out and sinks a little, then sync() drops it for good.
local function vanish(entry)
    for _, part in entry.Model:GetDescendants() do
        if part:IsA("BasePart") then
            part.CanCollide = false
            tween(part, 0.9, { Transparency = 1, CFrame = part.CFrame - V(0, 0.6, 0) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
        elseif part:IsA("ProximityPrompt") then
            part.Enabled = false
        end
    end
    sparkle(entry.Model.PrimaryPart or entry.Model:FindFirstChildWhichIsA("BasePart"), 40)
    task.wait(1)
end

local function definitionMoney(id)
    return Format.money(Secrets.BY_ID[id].Money or 0)
end

local function revealText(id)
    -- the next secret's level goes into the hint ("dig there at level {level}")
    local index = table.find(Secrets.ORDER, id) or #Secrets.ORDER
    local nextOne = Secrets.BY_ID[Secrets.ORDER[index + 1] or ""]
    local hint = K("secret." .. id .. ".next", { level = if nextOne then nextOne.Level else "" })
    Banner.show(K("secret." .. id .. ".open_title"), K("secret." .. id .. ".found", { money = definitionMoney(id) }), {
        Hint = hint,
        Seconds = 6,
    })
    task.delay(6.5, function()
        UiBus.call("Notify", hint, { Icon = "\u{1F4DC}" })
    end)
end

-- The door swings, the light comes up, coins fly, the contents fade, the banner tells all.
local function openShow(id, entry)
    animating[id] = true
    Sfx.play("Success")
    if entry.Beam then
        entry.Beam:Destroy()
    end
    if entry.Outline then
        entry.Outline:Destroy()
    end
    if entry.LabelGui then
        HQLabels.want(entry.LabelGui, false)
    end
    if Config.Secrets.OpenSounds then
        -- the dial turns: click, click, click... clunk
        for _ = 1, 4 do
            Sfx.play("Click")
            task.wait(0.14)
        end
        Sfx.play("Select")
        task.wait(0.2)
    end
    if entry.Door then
        swing(entry.Door, entry.Hinge, OPEN_ANGLE, 1.1)
    end
    task.wait(0.35)
    Sfx.play("LevelUp")
    if Config.Secrets.OpenSounds then
        -- a shower of coins
        for i = 1, 5 do
            task.delay(0.35 + i * 0.12, function()
                Sfx.play("Cash")
            end)
        end
    end
    if entry.Light then
        tween(entry.Light, 0.4, { Brightness = 4 })
    end
    local centre = entry.Base.Position + V(0, 1.6, 0)
    if entry.Contents and entry.Contents:FindFirstChild("GoldBar") then
        centre = entry.Contents.GoldBar.Position
        sparkle(entry.Contents.GoldBar, 90)
    end
    coins(centre + V(0, 0.5, 0), 28)
    task.delay(0.2, function()
        Sfx.play("Cash")
    end)
    revealText(id)
    task.wait(1.6)
    if entry.Contents then
        for _, part in entry.Contents:GetDescendants() do
            if part:IsA("BasePart") then
                tween(part, 0.6, { Transparency = 1 })
            end
        end
    end
    task.wait(1.4)
    vanish(entry)
    animating[id] = nil
    sync()
end

-- One dig: earth flies and the mound sinks. The last one brings the chest up and opens it.
local function digShow(entry, digs, need)
    Sfx.play("Swipe")
    dirtBurst(entry.Base.Position + V(0, 0.8, 0))
    if entry.Mound then
        local shrink = 1 - digs / need
        for _, part in entry.Mound do
            local size = part.Size
            tween(part, 0.3, { Size = V(math.max(0.1, size.X * (0.4 + 0.6 * shrink)), size.Y, size.Z) })
        end
    end
    if entry.NameLabel then
        Locale.bind(entry.NameLabel, "Text", K("secret.Dig.progress", { n = digs, max = need }))
    end
end

local function chestShow(entry)
    animating.Dig = true
    Sfx.play("Success")
    if entry.Beam then
        entry.Beam:Destroy()
    end
    if entry.Outline then
        entry.Outline:Destroy()
    end
    if entry.LabelGui then
        HQLabels.want(entry.LabelGui, false)
    end
    for _, part in entry.Mound or {} do
        part:Destroy()
    end
    local base = entry.Base
    dirtBurst(base.Position + V(0, 0.8, 0))
    cylinder(entry.Model, "Hole", 0.1, 3.6, base * CFrame.new(0, 0.06, 0) * UPRIGHT, RGB(46, 32, 20), M.Ground)
    -- the chest rises out of the ground
    local parts, lid, lidHinge = chest(entry.Model, base * CFrame.new(0, -1.6, 0))
    for _, part in parts do
        tween(part, 0.9, { CFrame = part.CFrame + V(0, 1.7, 0) }, Enum.EasingStyle.Back)
    end
    lidHinge = lidHinge + V(0, 1.7, 0)
    task.wait(1)
    -- the lid opens backwards (round the hinge's X axis)
    local offsets = {}
    for _, part in lid do
        offsets[part] = lidHinge:ToObjectSpace(part.CFrame)
    end
    local value = Instance.new("NumberValue")
    value.Changed:Connect(function(a)
        for part, offset in offsets do
            part.CFrame = lidHinge * CFrame.Angles(a, 0, 0) * offset
        end
    end)
    tween(value, 0.8, { Value = math.rad(110) }, Enum.EasingStyle.Back).Completed:Once(function()
        value:Destroy()
    end)
    Sfx.play("LevelUp")
    local glow = piece(entry.Model, "Glow", V(2, 0.4, 1.2), base * CFrame.new(0, 1.4, 0), GOLD, M.Neon, { Transparency = 0.2 })
    local light = Instance.new("PointLight")
    light.Color = GOLD
    light.Range = 12
    light.Brightness = 4
    light.Parent = glow
    sparkle(glow, 90)
    coins(glow.Position + V(0, 0.6, 0), 28)
    if Config.Secrets.OpenSounds then
        for i = 1, 5 do
            task.delay(0.35 + i * 0.12, function()
                Sfx.play("Cash")
            end)
        end
    end
    task.delay(0.2, function()
        Sfx.play("Cash")
    end)
    revealText("Dig")
    task.wait(2.4)
    tween(glow, 0.6, { Transparency = 1 })
    tween(light, 0.6, { Brightness = 0 })
    task.wait(1.6)
    vanish(entry)
    animating.Dig = nil
    sync()
end

-- State -----------------------------------------------------------------------------------

local function statusTitle(id, status)
    local definition = Secrets.BY_ID[id]
    if status == "Locked" then
        return K("secret.label.locked", { level = definition.Level })
    elseif status == "NeedsKey" then
        return K("secret.label.needs_key")
    elseif id == "Dig" then
        return K("secret.label.dig")
    end
    return K("secret.label.ready")
end

local function onTriggered(id)
    local entry = built[id]
    if busy or not entry or animating[id] then
        return
    end
    if entry.Status == "Locked" then
        Sfx.play("Click")
        UiBus.call("Notify", K("secret." .. id .. ".locked", { level = Secrets.BY_ID[id].Level, now = ClientState.get("Level") or 1 }), { Icon = ICONS[id] })
        return
    elseif entry.Status == "NeedsKey" then
        Sfx.play("Click")
        UiBus.call("Notify", K("secret.Vault.needs_key"), { Icon = "\u{1F511}" })
        return
    end
    busy = true
    local remote = Remotes.getFunction("OpenSecret")
    local ok, result = pcall(remote.InvokeServer, remote, id)
    busy = false
    if not ok or type(result) ~= "table" then
        return
    end
    if result.ok and result.opened then
        if id == "Dig" then
            task.spawn(chestShow, entry)
        else
            task.spawn(openShow, id, entry)
        end
        task.delay(5, sync)
    elseif result.ok and result.digs then
        digShow(entry, result.digs, result.need)
    elseif result.reason then
        Sfx.play("Error")
        UiBus.call("Notify", result.reason, { Icon = ICONS[id], Tone = "bad" })
    end
end

local function build(id, status, cframe)
    local entry = BUILDERS[id](status)
    entry.Status = status
    if status ~= "Open" then
        local anchor, gui, title, name = label(entry.Model, entry.Height)
        entry.LabelGui = gui
        entry.NameLabel = name
        Locale.bind(title, "Text", statusTitle(id, status))
        local nameToken = K("secret." .. id .. ".name")
        if status == "Locked" and Config.Secrets.ShowProgress then
            -- "Uncle's old safe · You: 7/10": the goal feels close
            nameToken = K("secret.label.progress", { name = nameToken, now = ClientState.get("Level") or 1, level = Secrets.BY_ID[id].Level })
        end
        Locale.bind(name, "Text", nameToken)
        if status == "Ready" then
            entry.Beam, entry.Outline = readyCue(entry.Model, entry.Height)
            -- the label bobs a little
            TweenService:Create(gui, TweenInfo.new(0.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), { StudsOffsetWorldSpace = V(0, 1.4, 0) }):Play()
        end
        local target = entry.Model.PrimaryPart or anchor
        local p = prompt(target, if status == "Ready" then (if id == "Dig" then 0.7 else 1.2) else 0)
        local action = if status ~= "Ready" then "secret.prompt.inspect" elseif id == "Dig" then "secret.prompt.dig" else "secret.prompt.open"
        Locale.bind(p, "ActionText", K(action))
        Locale.bind(p, "ObjectText", K("secret." .. id .. ".name"))
        p.Triggered:Connect(function()
            onTriggered(id)
        end)
    end
    place(entry.Model, cframe)
    entry.Base = cframe
    if entry.Hinge then
        entry.Hinge = cframe * entry.Hinge
    end
    if status == "Open" and entry.Door then
        swing(entry.Door, entry.Hinge, OPEN_ANGLE, 0)
    end
    entry.Model.Parent = Workspace
    return entry
end

sync = function()
    local plot = PlotLayout.myPlot()
    local own = plot ~= nil and plot == PlotLayout.ownPlot()
    local level = ClientState.get("Level") or 1
    local opened = ClientState.get("Secrets") or {}
    for _, id in Secrets.ORDER do
        if animating[id] then
            continue
        end
        local status = if own then Secrets.status(id, level, opened) else "Hidden"
        if status == "Open" then
            status = "Hidden" -- opened ones are gone (vanish() after the show)
        end
        local point = Secrets.point(id, level)
        local key = if status ~= "Hidden" and point then table.concat({ status, tostring(point), tostring(plot) }, ":") else nil
        if key and status == "Locked" and Config.Secrets.ShowProgress then
            key ..= ":" .. tostring(level) -- the label shows the level
        end
        local entry = built[id]
        if (entry and entry.Key) ~= key then
            if entry then
                entry.Model:Destroy()
                built[id] = nil
            end
            if key then
                local cframe = spotCFrame(id, level)
                if cframe then
                    local new = build(id, status, cframe)
                    new.Key = key
                    built[id] = new
                end
            end
        end
        -- "go back to the office": when it becomes openable (also once after joining)
        if status == "Ready" and lastStatus[id] ~= "Ready" then
            local delaySeconds = if synced then 1.5 else 12
            task.delay(delaySeconds, function()
                if built[id] and built[id].Status == "Ready" then
                    Sfx.play("Notify")
                    UiBus.call("Notify", K("secret." .. id .. ".ready", { level = Secrets.BY_ID[id].Level }), { Icon = "\u{1F513}" })
                end
            end)
        end
        lastStatus[id] = status
    end
    synced = true
end

-- Sgt. Max wonders about the safe the first time the warden walks past it (once a session,
-- not before the guide's first patrol, so he never talks over the first steps).
local function maxTeaser()
    local teased = false
    while not teased do
        task.wait(0.5)
        local entry = built.Safe
        local character = Players.LocalPlayer.Character
        local root = character and character:FindFirstChild("HumanoidRootPart")
        local tutorial = ClientState.get("Tutorial")
        local afterPatrol = tutorial == nil or (tutorial.Step or 0) > (Onboarding.INDEX.Patrol or 0)
        if entry and entry.Status == "Locked" and root and afterPatrol and entry.Base then
            if (root.Position - entry.Base.Position).Magnitude < Config.Secrets.MaxTeaserDistance then
                teased = true
                if not UiBus.has("AssistantSay") then
                    return -- Max has left the office (the guide is over)
                end
                UiBus.call("AssistantSay", { "assistant.secret.1", "assistant.secret.2" })
            end
        end
    end
end

function SecretController.start()
    PlotLayout.waitOwnPlot()
    for _, key in { "Level", "Secrets" } do
        ClientState.observe(key, function()
            task.defer(sync)
        end)
    end
    local player = Players.LocalPlayer
    player:GetAttributeChangedSignal("HQPlot"):Connect(sync)
    -- the office is drawn first (the ray finds its forecourt)
    task.delay(2, sync)
    if Config.Secrets.MaxTeaser then
        task.spawn(maxTeaser)
    end
end

return SecretController
