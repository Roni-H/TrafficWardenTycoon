--!nonstrict
--[[
    SkyRunnerBuilder - edit-time tool that builds the Sky Runner parkour (ParkourService) on the
    Midtown_1700 towers (Map.Districts.Block_8_4): up the front of the lowest tower on AC units,
    flower boxes, a fire escape and a window cleaner gondola, scaffolding against the next one,
    steel beams and a ladder on the third, a gondola and AC units on the tallest, then the
    penthouse, an antenna ladder and dishes up to a round summit with the trophy.

        require(game.ServerStorage.Tools.SkyRunnerBuilder).build()   -- command bar, edit mode

    The roofs are measured with raycasts, so small changes to the towers are fine. Re-running
    replaces Workspace.Map.Landmarks.SkyRunner. Tags: ParkourStart, ParkourCheckpoint (Index,
    Spawn), ParkourFinish, ParkourExit, ParkourReturn (the prompt); texts are LocalizedText /
    LocalizedPrompt keys parkour.*. Seven checkpoints = Config.Parkour.Checkpoints.
]]

local CollectionService = game:GetService("CollectionService")

local Locale = require(game:GetService("ReplicatedStorage").Shared.Locale)

local SkyRunnerBuilder = {}

function SkyRunnerBuilder.build()
    local RGB = Color3.fromRGB

    local landmarks = workspace.Map.Landmarks
    local old = landmarks:FindFirstChild("SkyRunner")
    if old then old:Destroy() end

    local course = Instance.new("Model")
    course.Name = "SkyRunner"
    local groups = {}
    local function group(name)
        if not groups[name] then
            local m = Instance.new("Model")
            m.Name = name
            m.Parent = course
            groups[name] = m
        end
        return groups[name]
    end

    local function down(x, z, from)
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { course }
        local hit = workspace:Raycast(Vector3.new(x, from or 700, z), Vector3.new(0, -800, 0), params)
        return hit and hit.Position.Y or nil
    end

    -- measured heights (checked again here)
    local G = down(1012, -1670.5, 300) or 284.15 -- the pavement
    local R1 = down(1034, -1650) -- B1 roof 355.1
    local R3 = down(1070, -1642) -- B3 roof 388.1
    local R2 = down(1083, -1636) -- B2 roof 444.1
    local R23 = down(1124, -1659.5) -- B23 roof 465.1
    local P = down(1120, -1650) -- B23 penthouse roof 473.9
    print(("[SkyRunner] G %.1f R1 %.1f R3 %.1f R2 %.1f R23 %.1f P %.1f"):format(G, R1, R3, R2, R23, P))

    local CONCRETE = RGB(196, 198, 202)
    local METAL = RGB(70, 74, 84)
    local STEEL = RGB(120, 126, 138)
    local AC = RGB(200, 202, 206)
    local GRILL = RGB(60, 64, 72)
    local WOOD = RGB(168, 128, 82)
    local YELLOW = RGB(255, 200, 40)
    local BLACK = RGB(28, 28, 32)
    local ORANGE = RGB(255, 120, 20)
    local GOLD = RGB(255, 200, 60)
    local SKY = RGB(110, 190, 255)

    local function part(parent, size, cf, color, material, props)
        local p = Instance.new("Part")
        p.Anchored = true
        p.Size = size
        p.CFrame = typeof(cf) == "Vector3" and CFrame.new(cf) or cf
        p.Color = color
        p.Material = material or Enum.Material.SmoothPlastic
        p.TopSurface = Enum.SurfaceType.Smooth
        p.BottomSurface = Enum.SurfaceType.Smooth
        for k, v in props or {} do
            p[k] = v
        end
        p.Parent = parent
        return p
    end
    local function deco(parent, size, cf, color, material, props)
        props = props or {}
        props.CanCollide = false
        props.CanQuery = false
        props.CanTouch = false
        props.CastShadow = false
        return part(parent, size, cf, color, material, props)
    end
    -- a cylinder standing up
    local function column(parent, height, diameter, pos, color, material, solid)
        local make = solid and part or deco
        return make(parent, Vector3.new(height, diameter, diameter), CFrame.new(pos) * CFrame.Angles(0, 0, math.rad(90)), color, material, { Shape = Enum.PartType.Cylinder })
    end
    local function disc(parent, diameter, thickness, topPos, color, material)
        return part(parent, Vector3.new(thickness, diameter, diameter), CFrame.new(topPos - Vector3.new(0, thickness / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)), color, material, { Shape = Enum.PartType.Cylinder })
    end

    -- pieces: x, z = centre; top = the walking surface ------------------------------------
    -- AC unit on a facade (front: facing -z by default; dir = which way it sticks out)
    local function acUnit(parent, x, top, z, w, d, along)
        w, d = w or 4, d or 3.5
        local size = if along == "z" then Vector3.new(d, 3, w) else Vector3.new(w, 3, d)
        local box = part(parent, size, Vector3.new(x, top - 1.5, z), AC)
        -- grill and fan on the visible side
        if along == "z" then
            deco(parent, Vector3.new(0.1, 2.2, w - 0.8), Vector3.new(x - d / 2 - 0.05, top - 1.5, z), GRILL, Enum.Material.DiamondPlate)
        else
            deco(parent, Vector3.new(w - 0.8, 2.2, 0.1), Vector3.new(x, top - 1.5, z - d / 2 - 0.05), GRILL, Enum.Material.DiamondPlate)
        end
        -- brackets under it
        for _, s in { -1, 1 } do
            local offset = if along == "z" then Vector3.new(0, 0, s * (w / 2 - 0.5)) else Vector3.new(s * (w / 2 - 0.5), 0, 0)
            deco(parent, Vector3.new(0.3, 1.4, 0.3), Vector3.new(x, top - 3.7, z) + offset, METAL, Enum.Material.Metal)
        end
        return box
    end
    local function flowerBox(parent, x, top, z, w)
        w = w or 5
        local box = part(parent, Vector3.new(w, 1.2, 2.4), Vector3.new(x, top - 0.6, z), RGB(120, 84, 60), Enum.Material.Wood)
        for i = 1, 4 do
            deco(parent, Vector3.new(0.9, 0.7, 0.9), Vector3.new(x - w / 2 + i * w / 5, top + 0.2, z + 0.3), if i % 2 == 0 then RGB(70, 160, 70) else RGB(255, 110, 150), Enum.Material.Grass)
        end
        return box
    end
    -- a fire escape landing with a railing along the outer edge
    local function landing(parent, x, top, z, w, d, noRail)
        local floor = part(parent, Vector3.new(w, 0.5, d), Vector3.new(x, top - 0.25, z), METAL, Enum.Material.DiamondPlate)
        if noRail then
            return floor
        end
        part(parent, Vector3.new(w, 0.25, 0.25), Vector3.new(x, top + 3, z - d / 2 + 0.15), METAL, Enum.Material.Metal)
        for i = 0, 3 do
            deco(parent, Vector3.new(0.2, 3, 0.2), Vector3.new(x - w / 2 + 0.3 + i * (w - 0.6) / 3, top + 1.5, z - d / 2 + 0.15), METAL, Enum.Material.Metal)
        end
        deco(parent, Vector3.new(w, 0.15, 0.15), Vector3.new(x, top + 1.5, z - d / 2 + 0.15), METAL, Enum.Material.Metal)
        -- struts back to the wall
        deco(parent, Vector3.new(0.25, 0.25, d * 1.3), CFrame.new(x - w / 2 + 0.4, top - 1.6, z) * CFrame.Angles(math.rad(-38), 0, 0), METAL, Enum.Material.Metal)
        deco(parent, Vector3.new(0.25, 0.25, d * 1.3), CFrame.new(x + w / 2 - 0.4, top - 1.6, z) * CFrame.Angles(math.rad(-38), 0, 0), METAL, Enum.Material.Metal)
        return floor
    end
    local function ladder(parent, x, bottom, topY, z)
        local truss = Instance.new("TrussPart")
        truss.Anchored = true
        truss.Size = Vector3.new(2, topY - bottom, 2)
        truss.CFrame = CFrame.new(x, (bottom + topY) / 2, z)
        truss.Color = METAL
        truss.Material = Enum.Material.Metal
        truss.Style = Enum.Style.AlternatingSupports
        truss.Parent = parent
        return truss
    end
    -- a window cleaner's gondola hanging on two cables
    local function gondola(parent, x, top, z, w, d, cableTop)
        local floor = part(parent, Vector3.new(w, 0.5, d), Vector3.new(x, top - 0.25, z), RGB(230, 232, 236), Enum.Material.Metal)
        deco(parent, Vector3.new(w, 1.2, 0.15), Vector3.new(x, top + 0.6, z - d / 2 + 0.1), YELLOW, Enum.Material.Metal)
        for _, s in { -1, 1 } do
            local cx = x + s * (w / 2 - 0.4)
            if d > w then
                deco(parent, Vector3.new(0.12, cableTop - top, 0.12), Vector3.new(x, (cableTop + top) / 2, z + s * (d / 2 - 0.4)), BLACK)
            else
                deco(parent, Vector3.new(0.12, cableTop - top, 0.12), Vector3.new(cx, (cableTop + top) / 2, z), BLACK)
            end
        end
        return floor
    end
    -- an I-beam sticking out of a wall; length along x or z
    local function beam(parent, x, top, z, length, along)
        local size = if along == "z" then Vector3.new(2.4, 0.3, length) else Vector3.new(length, 0.3, 2.4)
        local flange = part(parent, size, Vector3.new(x, top - 0.15, z), STEEL, Enum.Material.Metal)
        local web = if along == "z" then Vector3.new(0.3, 1.2, length) else Vector3.new(length, 1.2, 0.3)
        deco(parent, web, Vector3.new(x, top - 0.9, z), STEEL, Enum.Material.Metal)
        deco(parent, size, Vector3.new(x, top - 1.65, z), STEEL, Enum.Material.Metal)
        -- hazard tip on the free end
        return flange
    end
    local function plank(parent, x, top, z, w, d)
        return part(parent, Vector3.new(w, 0.5, d), Vector3.new(x, top - 0.25, z), WOOD, Enum.Material.WoodPlanks)
    end

    -- checkpoints: a yellow/black pad with a flag, and a big invisible sensor -----------------
    local checkpointCount = 0
    local function checkpoint(x, top, z, sensorSize)
        checkpointCount += 1
        local g = group("Checkpoints")
        local pad = part(g, Vector3.new(4, 0.25, 3), Vector3.new(x, top + 0.125, z), YELLOW, Enum.Material.SmoothPlastic)
        for i = -1, 1, 2 do
            deco(g, Vector3.new(0.6, 0.27, 3), Vector3.new(x + i * 0.9, top + 0.13, z), BLACK)
        end
        column(g, 4, 0.2, Vector3.new(x + 1.7, top + 2, z + 1.2), STEEL, Enum.Material.Metal)
        local flag = deco(g, Vector3.new(1.6, 1, 0.1), Vector3.new(x + 0.85, top + 3.4, z + 1.2), SKY, Enum.Material.Neon)
        local gui = Instance.new("SurfaceGui")
        gui.Face = Enum.NormalId.Front
        gui.LightInfluence = 0
        gui.PixelsPerStud = 40
        gui.Parent = flag
        local label = Instance.new("TextLabel")
        label.BackgroundTransparency = 1
        label.Size = UDim2.fromScale(1, 1)
        label.Font = Enum.Font.GothamBlack
        label.TextScaled = true
        label.TextColor3 = RGB(10, 30, 60)
        label.Text = tostring(checkpointCount)
        label.Parent = gui
        local back = gui:Clone()
        back.Face = Enum.NormalId.Back
        back.Parent = flag
        local size = sensorSize or Vector3.new(9, 8, 8)
        local sensor = part(g, size, Vector3.new(x, top + size.Y / 2, z), SKY, Enum.Material.SmoothPlastic, {
            Name = "Checkpoint" .. checkpointCount, Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false,
        })
        sensor:SetAttribute("Index", checkpointCount)
        sensor:SetAttribute("Spawn", Vector3.new(x, top, z))
        CollectionService:AddTag(sensor, "ParkourCheckpoint")
        return sensor
    end

    local function sign(parent, size, cf, key, subKey, color)
        local board = part(parent, size, cf, RGB(16, 28, 54), Enum.Material.SmoothPlastic)
        deco(parent, size + Vector3.new(0.4, 0.4, -0.1), cf * CFrame.new(0, 0, 0.05), color or SKY, Enum.Material.Neon)
        local gui = Instance.new("SurfaceGui")
        gui.Face = Enum.NormalId.Front
        gui.LightInfluence = 0
        gui.PixelsPerStud = 30
        gui.Parent = board
        local function text(k, y, h, color3)
            local label = Instance.new("TextLabel")
            label.BackgroundTransparency = 1
            label.Position = UDim2.fromScale(0.05, y)
            label.Size = UDim2.fromScale(0.9, h)
            label.Font = Enum.Font.GothamBlack
            label.TextScaled = true
            label.TextColor3 = color3
            label:SetAttribute("LocaleKey", k)
            CollectionService:AddTag(label, "LocalizedText")
            label.Text = Locale.get(k) -- English until LocaleController translates it
            label.Parent = gui
        end
        text(key, 0.08, 0.5, Color3.new(1, 1, 1))
        if subKey then
            text(subKey, 0.62, 0.28, RGB(255, 220, 120))
        end
        return board
    end

    -- Start: on the pavement in front of the first tower ------------------------------------
    local FZ = -1664 -- the towers' front faces (with the pilasters)
    local start = group("Start")
    local pad = part(start, Vector3.new(6, 0.3, 3.5), Vector3.new(1012, G + 0.15, -1670.5), SKY, Enum.Material.Neon, { Name = "StartPad" })
    CollectionService:AddTag(pad, "ParkourStart")
    for i = -1, 1 do
        deco(start, Vector3.new(0.8, 0.32, 3.5), Vector3.new(1012 + i * 2, G + 0.16, -1670.5), RGB(16, 28, 54))
    end
    local exit = part(start, Vector3.new(3, 0.2, 3), Vector3.new(1046, G + 0.1, -1668), SKY, Enum.Material.SmoothPlastic, {
        Name = "Exit", Transparency = 1, CanCollide = false, CanTouch = false, CanQuery = false,
    })
    CollectionService:AddTag(exit, "ParkourExit")
    -- the sign hangs on the first tower, under the fire escape
    sign(start, Vector3.new(10, 4, 0.3), CFrame.new(1031.5, G + 10.5, -1664.2), "parkour.sign", "parkour.sign_sub")

    -- Stage A: up the first tower's front (fire escape, AC units, flower boxes) --------------
    local a = group("StageA")
    local function front(d)
        return FZ - d / 2
    end
    -- a dumpster at the foot of the wall
    part(a, Vector3.new(5, 4, 3.2), Vector3.new(1012, G + 2, front(3.2)), RGB(40, 110, 60), Enum.Material.Metal)
    deco(a, Vector3.new(5.2, 0.3, 3.4), Vector3.new(1012, G + 4.1, front(3.2)), RGB(30, 80, 45), Enum.Material.Metal)
    acUnit(a, 1017.5, G + 8.5, front(3.5))
    acUnit(a, 1023, G + 13, front(3.5))
    landing(a, 1031.5, G + 17.5, front(5), 10, 5)
    checkpoint(1030, G + 17.5, front(5), Vector3.new(10, 8, 5))
    ladder(a, 1037.5, G + 17.5, G + 37.5, -1665.2)
    landing(a, 1031.5, G + 37, front(5), 9, 5)
    flowerBox(a, 1023.5, G + 41.5, front(2.4))
    acUnit(a, 1018, G + 46, front(3.5))
    gondola(a, 1025.5, G + 50.5, front(3), 8, 3, R1 + 3)
    deco(a, Vector3.new(0.4, 0.4, 4), Vector3.new(1022.3, R1 + 3, -1663), METAL, Enum.Material.Metal) -- davits on the roof
    deco(a, Vector3.new(0.4, 0.4, 4), Vector3.new(1028.7, R1 + 3, -1663), METAL, Enum.Material.Metal)
    acUnit(a, 1033, G + 55, front(3.5))
    flowerBox(a, 1038, G + 59.5, front(2.4))
    acUnit(a, 1032.5, G + 64, front(3.5))
    beam(a, 1026, G + 68.5, front(3), 6)
    checkpoint(1034, R1, -1650, Vector3.new(12, 8, 14))
    -- on the roof: a water tank
    local tank = group("Roof1")
    column(tank, 7, 6, Vector3.new(1022, R1 + 6.5, -1652), RGB(150, 110, 80), Enum.Material.WoodPlanks, true)
    for _, o in { Vector3.new(-2, 0, -2), Vector3.new(2, 0, -2), Vector3.new(-2, 0, 2), Vector3.new(2, 0, 2) } do
        part(tank, Vector3.new(0.5, 3, 0.5), Vector3.new(1022, R1 + 1.5, -1652) + o, METAL, Enum.Material.Metal)
    end

    -- Stage B: scaffolding against the second tower ------------------------------------------
    local b = group("StageB")
    local planks = { { -1656, 4.5 }, { -1648, 9 }, { -1640, 13.5 }, { -1648, 18 }, { -1656, 22.5 }, { -1648, 27 }, { -1640, 31.5 } }
    for _, p in planks do
        plank(b, 1039.5, R1 + p[2], p[1], 5, 3.5)
        deco(b, Vector3.new(5, 0.6, 0.2), Vector3.new(1039.5, R1 + p[2] + 0.3, p[1] - 1.85), YELLOW, Enum.Material.SmoothPlastic) -- toe board
    end
    for _, x in { 1037, 1042 } do
        for _, z in { -1660, -1636 } do
            column(b, 34, 0.35, Vector3.new(x, R1 + 17, z), RGB(190, 190, 196), Enum.Material.Metal)
        end
        for _, p in planks do
            deco(b, Vector3.new(0.3, 0.3, 24), Vector3.new(x, R1 + p[2] - 0.6, -1648), RGB(190, 190, 196), Enum.Material.Metal)
        end
    end
    checkpoint(1068, R3, -1642, Vector3.new(14, 8, 14))

    -- Stage C: steel beams on the third tower's side, a ladder, more beams ---------------------
    local c = group("StageC")
    beam(c, 1077, R3 + 4.5, -1652, 6)
    beam(c, 1077, R3 + 9, -1644, 6)
    beam(c, 1077, R3 + 13.5, -1636, 6)
    landing(c, 1077, R3 + 18, -1644, 6, 6, true)
    ladder(c, 1077, R3 + 18, R3 + 36, -1648.2)
    landing(c, 1077, R3 + 35.5, -1652, 6, 5, true)
    checkpoint(1077, R3 + 35.5, -1652, Vector3.new(6, 8, 5))
    beam(c, 1077, R3 + 40, -1660, 6)
    beam(c, 1077, R3 + 44.5, -1653.5, 6)
    beam(c, 1077, R3 + 49, -1647, 6)
    beam(c, 1077, R3 + 53.5, -1640.5, 6)
    checkpoint(1095, R2, -1635, Vector3.new(16, 8, 10))

    -- Stage D: a gondola, AC units and a ledge on the tallest tower's side -----------------------
    local d = group("StageD")
    gondola(d, 1109.5, R2 + 4.5, -1636, 6, 8, R23 + 3)
    deco(d, Vector3.new(4, 0.4, 0.4), Vector3.new(1112, R23 + 3, -1632.4), METAL, Enum.Material.Metal)
    deco(d, Vector3.new(4, 0.4, 0.4), Vector3.new(1112, R23 + 3, -1639.6), METAL, Enum.Material.Metal)
    acUnit(d, 1110.3, R2 + 9, -1644, 4, 4.6, "z")
    acUnit(d, 1110.3, R2 + 13.5, -1651, 4, 4.6, "z")
    beam(d, 1110, R2 + 18, -1658.5, 5.2)
    checkpoint(1124, R23, -1659.5, Vector3.new(16, 8, 7))

    -- Stage E: rooftop box, penthouse, antenna ladder and dishes up to the summit ---------------
    local e = group("StageE")
    local hvac = part(e, Vector3.new(4, 4.4, 4), Vector3.new(1136, R23 + 2.2, -1652), AC)
    deco(e, Vector3.new(3, 0.2, 3), Vector3.new(1136, R23 + 4.5, -1652), GRILL, Enum.Material.DiamondPlate)
    local M = Vector3.new(1122, 0, -1650)
    ladder(e, M.X, P, P + 16, M.Z)
    landing(e, M.X, P + 15.5, -1654, 5, 5, true)
    checkpoint(M.X, P + 15.5, -1654, Vector3.new(5, 8, 5))
    local dishes = {
        { 1129, 4.5, -1657 },
        { 1131.5, 9, -1649 },
        { 1127.5, 13.5, -1640.5 },
    }
    local base = P + 15.5
    for _, dsh in dishes do
        local top = base + dsh[2]
        disc(e, 5, 0.6, Vector3.new(dsh[1], top, dsh[3]), RGB(235, 236, 240), Enum.Material.SmoothPlastic)
        deco(e, Vector3.new(0.3, 0.3, 0.3), Vector3.new(dsh[1], top - 0.3, dsh[3]), METAL)
        -- an arm back to the mast
        local from = Vector3.new(dsh[1], top - 0.7, dsh[3])
        local to = Vector3.new(M.X, top - 2.5, M.Z)
        deco(e, Vector3.new(0.3, 0.3, (to - from).Magnitude), CFrame.lookAt((from + to) / 2, to), STEEL, Enum.Material.Metal)
    end
    local summitTop = base + 18
    column(e, summitTop - (P + 16) - 0.8, 1.6, Vector3.new(M.X, (P + 16 + summitTop - 0.8) / 2, M.Z), STEEL, Enum.Material.Metal, true)

    -- Summit: a round platform with the trophy ----------------------------------------------
    local s = group("Summit")
    disc(s, 11, 0.8, Vector3.new(M.X, summitTop, M.Z), RGB(40, 44, 54), Enum.Material.DiamondPlate)
    local ring = disc(s, 11.6, 0.3, Vector3.new(M.X, summitTop - 0.45, M.Z), YELLOW, Enum.Material.Neon)
    ring.CanCollide = false
    -- railing posts (not solid, so landing on the edge never bumps you off)
    for i = 0, 15 do
        local angle = i / 16 * math.pi * 2
        local pos = Vector3.new(M.X + math.cos(angle) * 5.2, summitTop + 1.1, M.Z + math.sin(angle) * 5.2)
        deco(s, Vector3.new(0.2, 2.2, 0.2), pos, RGB(230, 230, 236), Enum.Material.Metal)
    end
    -- pedestal and trophy
    column(s, 2.4, 3.2, Vector3.new(M.X, summitTop + 1.2, M.Z), RGB(30, 34, 44), Enum.Material.Marble, true)
    local tz = summitTop + 2.4
    column(s, 0.5, 2.2, Vector3.new(M.X, tz + 0.25, M.Z), GOLD, Enum.Material.Metal)
    column(s, 1.4, 0.5, Vector3.new(M.X, tz + 1.2, M.Z), GOLD, Enum.Material.Metal)
    local cup = deco(s, Vector3.new(2.6, 2.4, 2.6), Vector3.new(M.X, tz + 2.8, M.Z), GOLD, Enum.Material.Neon)
    local mesh = Instance.new("SpecialMesh")
    mesh.MeshType = Enum.MeshType.Sphere
    mesh.Parent = cup
    column(s, 0.3, 2.8, Vector3.new(M.X, tz + 3.9, M.Z), GOLD, Enum.Material.Metal)
    for _, side in { -1, 1 } do
        deco(s, Vector3.new(0.3, 1.4, 0.9), CFrame.new(M.X + side * 1.5, tz + 3, M.Z) * CFrame.Angles(0, 0, side * math.rad(20)), GOLD, Enum.Material.Metal)
    end
    local glow = Instance.new("PointLight")
    glow.Color = GOLD
    glow.Range = 16
    glow.Brightness = 2
    glow.Parent = cup
    local sparkle = Instance.new("Sparkles")
    sparkle.SparkleColor = GOLD
    sparkle.Parent = cup
    -- a light beam over the trophy that can be seen across the city
    local a0 = Instance.new("Attachment")
    a0.Position = Vector3.new(0, 1.5, 0)
    a0.Parent = cup
    local skyAnchor = deco(s, Vector3.new(0.2, 0.2, 0.2), Vector3.new(M.X, tz + 160, M.Z), GOLD, Enum.Material.SmoothPlastic, { Transparency = 1 })
    local a1 = Instance.new("Attachment")
    a1.Parent = skyAnchor
    local light = Instance.new("Beam")
    light.Attachment0 = a0
    light.Attachment1 = a1
    light.Width0 = 3
    light.Width1 = 6
    light.FaceCamera = true
    light.LightEmission = 1
    light.LightInfluence = 0
    light.Color = ColorSequence.new(RGB(255, 230, 140))
    light.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
    light.Parent = cup
    -- the finish sensor around the trophy
    local finish = part(s, Vector3.new(5, 7, 5), Vector3.new(M.X, summitTop + 3.5, M.Z), GOLD, Enum.Material.SmoothPlastic, {
        Name = "Finish", Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false,
    })
    CollectionService:AddTag(finish, "ParkourFinish")
    local prompt = Instance.new("ProximityPrompt")
    prompt.ActionText = "Back to the street"
    prompt.ObjectText = "Sky Runner"
    prompt:SetAttribute("ActionKey", "parkour.return")
    prompt:SetAttribute("ObjectKey", "parkour.title")
    prompt.HoldDuration = 0.5
    prompt.MaxActivationDistance = 10
    prompt.RequiresLineOfSight = false
    CollectionService:AddTag(prompt, "LocalizedPrompt")
    CollectionService:AddTag(prompt, "ParkourReturn")
    prompt.Parent = finish
    -- the summit sign facing the street, and the tower's red aviation light on a short mast
    sign(s, Vector3.new(9, 3.2, 0.3), CFrame.new(M.X, summitTop + 6.2, M.Z - 5.6), "parkour.sign", nil, GOLD)
    column(s, 6, 0.25, Vector3.new(M.X - 4.2, summitTop + 3, M.Z + 3), STEEL, Enum.Material.Metal)
    local towerLight
    for _, p in workspace.Map.Districts.Block_8_4.Midtown_1700:GetDescendants() do
        if p:IsA("BasePart") and p.Material == Enum.Material.Neon and (p.Position - Vector3.new(1129, 498.5, -1645.1)).Magnitude < 1 then
            towerLight = p
        end
    end
    if towerLight then
        towerLight.Position = Vector3.new(M.X - 4.2, summitTop + 6.4, M.Z + 3)
    else
        part(s, Vector3.new(0.8, 0.8, 0.8), Vector3.new(M.X - 4.2, summitTop + 6.4, M.Z + 3), RGB(255, 40, 40), Enum.Material.Neon, { CanCollide = false })
    end

    course.Parent = landmarks
    local parts = 0
    for _, x in course:GetDescendants() do
        if x:IsA("BasePart") then parts += 1 end
    end
    return ("built: %d parts, %d checkpoints, summit top %.1f, moved light: %s"):format(parts, checkpointCount, summitTop, tostring(towerLight ~= nil))
end

return SkyRunnerBuilder
