--!nonstrict
--[[
    HQRendererCore - draws one office (shell, storeys, stairs, yard, items, exterior).
    Everything is local: every client draws every office from the data it has.
    The shell is rebuilt when size, storeys, floor plan or style changes; items are diffed.

    Storeys: the building has 1..3 furnishable storeys (Shared/HQLayout.floorsFor: one until
    level 20, two from 20, three from 30). From the second storey on, the front of the office is
    an atrium: an open lobby up through every storey under a skylight, with open flights of
    stairs (floating treads, glass sides) on its left - see buildAtrium. The +X wall has a
    side door with a path to the garage bays on the parking lot. In front of the building is
    a paved forecourt, then by the street a yard (style Yard) the player decorates with yard
    items (floor 0).

    Condition (HQCatalog.conditionFor): levels 1-9 the uncle's run-down house (grimy walls,
    brown glass, old punched windows whatever the facade style, a boarded window, rust
    streaks, cracks, a broken gutter, water stains, junk outside, bare bulbs); 10-14 repaired
    but unpainted (primer walls, streaky glass, painters' gear, bare tubes until NewLights at
    13); from 15 painted in the chosen styles with the chosen facade.

    Tower (HQCatalog.Tower): milestones that change the whole building as the player levels
    up - clean-up, new lights, renovation, a steel frame, the atrium, slab bands, balconies,
    LED columns, and from 40 a walkable roof terrace (the last flight goes up into a glass
    hut on the roof), a lit pergola, a sky garden, a lounge and a rooftop pool. See buildTower.

    Build mode looks at one storey at a time: setViewFloor(n) hides everything above floor
    n (parts carry the attribute Storey: storey s is visible when s <= n; a ceiling has
    s + 0.5). setViewFloor(nil) shows everything.

    Broken sign (company.Rundown, Shared/Onboarding): until the first repair the front sign
    hangs by one corner; the repair puts up the company sign. The rest of the wear stays
    until level 10.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))
local Locale = require(Shared:WaitForChild("Locale"))

local HQModels = require(script.Parent:WaitForChild("HQModels"))
local HQExterior = require(script.Parent:WaitForChild("HQExterior"))

local K = Locale.token
local CELL = HQCatalog.CellSize
local HEIGHT = HQCatalog.WallHeight
local STOREY = HQCatalog.StoreyHeight
local SLAB = HQCatalog.SlabThickness
local DOOR_HEIGHT = 10
local PARTITION_HEIGHT = 9
local LIGHT_SPACING = 18
local GLASS = Color3.fromRGB(120, 168, 205)
local YARD_FRONT = 104 -- studs from the back wall to the street edge of the yard
local YARD_HALF = 44
local YARD_START = HQCatalog.Yard.MinZ * CELL -- the forecourt (paved) ends, the yard begins
local FRAME = Color3.fromRGB(34, 38, 48) -- the steel frame, pergola and railings
local BAND = Color3.fromRGB(238, 240, 244) -- white slab edges
local PERGOLA_HEIGHT = 10 -- studs from the roof terrace up to the pergola canopy
local PARKING_EDGE = 53 -- where the garage parking lot starts (+X, studs from the centre line)

local HQRenderer = {}

-- One renderer per office on the map. TRANSFORM: PlotLayout.transform of that plot;
-- source(): hq, level, company ({ Name }), upgrade tiers.
-- Everything is built in the canonical place (HQCatalog.Origin, front towards -Z) and then
-- carried onto the plot in one go (place), so the second row's half turn needs no maths in
-- the drawing code.
function HQRenderer.create(TRANSFORM, source)
local self = {}
local ORIGIN = HQCatalog.Origin

local function place(folder)
    for _, part in folder:GetDescendants() do
        if part:IsA("BasePart") then
            part.CFrame = TRANSFORM * part.CFrame
        end
    end
end

local root, shell, roof, itemFolder, signLabel
local exteriorGround, exteriorRoof, exteriorKey -- HQExterior: what each level and building upgrade adds outside
local shellKey = nil
local itemsKey = nil -- accent + name: when it changes every item is built again
local items = {} -- [id] = { Model, Key }
local viewFloor = nil -- nil = everything visible
local currentFloors = 1
local animatedParts = {} -- HQExterior.build's list of moving pieces for this office
-- Level of detail (setDetail, driven by HQRenderer): a far office keeps its shell and
-- outside but not its furniture, lights, particles or animation - six full offices with all
-- their lights are too much for a phone.
local near = true
local lightsOn = true
local applyDetail -- defined with setDetail below
local condition = "Fresh" -- HQCatalog.conditionFor: how worn the shell being built looks

local GRIME = Color3.fromRGB(92, 80, 62)
local DIRTY_GLASS = Color3.fromRGB(118, 106, 80)
local PRIMER = Color3.fromRGB(206, 202, 192) -- bare plaster before the painters come
local LIGHT_WOOD = Color3.fromRGB(196, 160, 112)

-- The ground floor's walls and windows as the condition has them: grimy walls and brown,
-- nearly opaque glass in the run-down office; bare primer and streaky glass when unpainted.
local function weathered(color, material, transparency)
    if condition == "Rundown" then
        if material == Enum.Material.Glass then
            return DIRTY_GLASS, Enum.Material.SmoothPlastic, 0.28
        end
        return color:Lerp(GRIME, 0.6), material, transparency
    elseif condition == "Unpainted" then
        if material == Enum.Material.Glass then
            return GLASS:Lerp(DIRTY_GLASS, 0.75), Enum.Material.Glass, 0.25
        end
        return color:Lerp(PRIMER, 0.85), Enum.Material.Plaster, transparency
    end
    return color, material, transparency
end

local function block(parent, name, size, position, color, material, transparency, storey)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = CFrame.new(position)
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.Transparency = transparency or 0
    part.Anchored = true
    part.CanTouch = false
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part:SetAttribute("BaseTransparency", part.Transparency)
    if storey then
        part:SetAttribute("Storey", storey)
    end
    part.Parent = parent
    return part
end

local function ceilingLight(part, range)
    local light = Instance.new("SurfaceLight")
    light.Face = Enum.NormalId.Bottom
    light.Angle = 150
    light.Range = range or 24
    light.Brightness = 1.1
    light.Parent = part
end

-- A straight wall from (x0, z0) to (x1, z1) in studs from ORIGIN (z towards the street).
-- kind: "Solid" | "Windows" | "Glass"; facade: an entry of HQCatalog.Styles.Facade
local function wall(x0, z0, x1, z1, kind, look, bottom, facade)
    bottom = bottom or 0
    local alongX = z0 == z1
    local length = math.abs(x1 - x0) + math.abs(z1 - z0)
    local middle = ORIGIN + Vector3.new((x0 + x1) / 2, 0, -(z0 + z1) / 2)
    local function piece(from, to, thickness, offset, width, color, material, transparency)
        if to - from <= 0 or width <= 0 then
            return
        end
        local size = if alongX then Vector3.new(width, to - from, thickness) else Vector3.new(thickness, to - from, width)
        local shift = if alongX then Vector3.new(offset, 0, 0) else Vector3.new(0, 0, offset)
        color, material, transparency = weathered(color, material, transparency)
        block(shell, "Wall", size, middle + shift + Vector3.new(0, (from + to) / 2, 0), color, material, transparency)
    end
    if kind == "Solid" or bottom > 0 then
        piece(bottom, HEIGHT, 1, 0, length, look.Color, look.Material)
        return
    end
    local low, high = 3, 10
    if kind == "Glass" then
        low, high = 0.6, HEIGHT - 1.2
    end
    local glassColor = facade and facade.GlassColor or Color3.fromRGB(150, 196, 224)
    local mullionColor = facade and facade.MullionColor or look.Color
    local mullionMaterial = if facade and facade.MullionColor then Enum.Material.Metal else look.Material
    local mullion = math.max(facade and facade.Mullion or 1, 0.5)
    piece(0, low, 1, 0, length, look.Color, look.Material)
    piece(high, HEIGHT, 1, 0, length, look.Color, look.Material)
    piece(low, high, 0.3, 0, length, glassColor, Enum.Material.Glass, math.max((facade and facade.GlassTransparency or 0.45), 0.3))
    local segments = math.max(1, math.round(length / (facade and facade.Spacing or 9)))
    for i = 0, segments do
        local offset = math.clamp(-length / 2 + length * i / segments, -length / 2 + mullion / 2, length / 2 - mullion / 2)
        piece(low, high, 1, offset, mullion, mullionColor, mullionMaterial)
    end
    if facade and facade.Trim then
        piece(high, high + 0.25, 1.15, 0, length, facade.Trim, Enum.Material.Neon)
    end
end

local function buildPartitions(layoutId, bounds, look)
    for x = bounds.MinX, bounds.MaxX do
        for z = bounds.MinZ, bounds.MaxZ do
            if HQLayout.isPartition(layoutId, x, z) then
                local along = z == 7 and HQCatalog.Layouts[layoutId].Back
                local size = if along then Vector3.new(CELL, PARTITION_HEIGHT, 0.4) else Vector3.new(0.4, PARTITION_HEIGHT, CELL)
                local color, material = weathered(look.Color, look.Material)
                block(shell, "Partition", size, ORIGIN + Vector3.new((x + 0.5) * CELL, PARTITION_HEIGHT / 2, -(z + 0.5) * CELL), color, material)
            end
        end
    end
end

local function buildSign(depth, accent)
    local sign = block(shell, "Sign", Vector3.new(22, 3, 0.4), ORIGIN + Vector3.new(0, DOOR_HEIGHT + 2, -depth - 0.3), Color3.fromRGB(24, 30, 46))
    sign.CanCollide = false
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Front
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 40
    gui.LightInfluence = 0
    gui.Parent = sign
    signLabel = Instance.new("TextLabel")
    signLabel.BackgroundTransparency = 1
    signLabel.Position = UDim2.fromScale(0.04, 0.12)
    signLabel.Size = UDim2.fromScale(0.92, 0.76)
    signLabel.Font = Enum.Font.GothamBlack
    signLabel.TextScaled = true
    signLabel.TextColor3 = accent:Lerp(Color3.new(1, 1, 1), 0.25)
    signLabel.Parent = gui
end

-- Run-down office: one decorative piece (no collisions), placed with a full CFrame.
local function junk(name, size, cframe, color, material, shape)
    local part = block(shell, name, size, cframe.Position, color, material)
    part.CFrame = cframe
    part.CanCollide = false
    part.CanQuery = false
    if shape then
        part.Shape = shape
    end
    return part
end

-- The uncle's old sign: weathered boards hanging from one chain, the other end dropped,
-- faded paint peeling off and dead bulbs. No text: there is no company yet.
local function buildBrokenSign(depth)
    local WOOD = Color3.fromRGB(96, 72, 50)
    local hinge = ORIGIN + Vector3.new(-10.5, DOOR_HEIGHT + 3.4, -depth - 0.55)
    local tilt = CFrame.new(hinge) * CFrame.Angles(0, 0, math.rad(-13))
    junk("BrokenSign", Vector3.new(21, 3, 0.4), tilt * CFrame.new(10.5, -1.5, 0), WOOD, Enum.Material.WoodPlanks)
    -- faded paint, only half of it left
    junk("BrokenSignPaint", Vector3.new(9, 1.6, 0.06), tilt * CFrame.new(6, -1.5, -0.22), Color3.fromRGB(150, 138, 112), Enum.Material.SmoothPlastic)
    junk("BrokenSignPaint", Vector3.new(3.4, 1.2, 0.06), tilt * CFrame.new(14.6, -1.7, -0.22), Color3.fromRGB(140, 128, 104), Enum.Material.SmoothPlastic)
    -- a crack across the boards
    junk("BrokenSignCrack", Vector3.new(0.18, 3.1, 0.08), tilt * CFrame.new(11.4, -1.5, -0.23) * CFrame.Angles(0, 0, math.rad(18)), Color3.fromRGB(30, 22, 16))
    -- dead bulbs along the top
    for i = 1, 4 do
        junk("DeadBulb", Vector3.new(0.5, 0.5, 0.5), tilt * CFrame.new(2 + i * 4, 0.15, -0.3), Color3.fromRGB(70, 70, 66), Enum.Material.Glass, Enum.PartType.Ball)
    end
    -- the chain that holds, and the snapped one swinging from the wall bracket
    local CHAIN = Color3.fromRGB(58, 56, 54)
    junk("SignChain", Vector3.new(0.15, 1.2, 0.15), CFrame.new(hinge + Vector3.new(0, 0.6, 0.2)), CHAIN, Enum.Material.Metal)
    junk("SignBracket", Vector3.new(0.5, 0.3, 0.9), CFrame.new(ORIGIN + Vector3.new(10.5, DOOR_HEIGHT + 4, -depth - 0.45)), CHAIN, Enum.Material.Metal)
    junk("SignChain", Vector3.new(0.15, 1.6, 0.15), CFrame.new(ORIGIN + Vector3.new(10.5, DOOR_HEIGHT + 3.1, -depth - 0.8)) * CFrame.Angles(0, 0, math.rad(10)), CHAIN, Enum.Material.Metal)
end

-- Boxes, bin bags and an old tyre by the door, boards across a window, weeds.
local function buildJunk(depth)
    local front = -depth
    local function at(x, y, z, yaw)
        return CFrame.new(ORIGIN + Vector3.new(x, y, front - z)) * CFrame.Angles(0, math.rad(yaw or 0), 0)
    end
    local CARD = Color3.fromRGB(176, 140, 92)
    junk("Box", Vector3.new(3, 2.4, 3), at(13, 1.2, 2.2, 10), CARD, Enum.Material.Fabric)
    junk("Box", Vector3.new(2.2, 1.8, 2.2), at(13.4, 3.3, 2.1, -16), CARD:Lerp(Color3.new(0, 0, 0), 0.12), Enum.Material.Fabric)
    junk("Box", Vector3.new(2, 1.6, 2), at(16, 0.8, 1.8, 28), CARD:Lerp(Color3.new(1, 1, 1), 0.08), Enum.Material.Fabric)
    local BAG = Color3.fromRGB(26, 28, 30)
    junk("BinBag", Vector3.new(2.4, 2, 2.4), at(-14.2, 1, 1.9), BAG, Enum.Material.Plastic, Enum.PartType.Ball)
    junk("BinBag", Vector3.new(2, 1.7, 2), at(-16.1, 0.85, 2.6), BAG, Enum.Material.Plastic, Enum.PartType.Ball)
    junk("Tyre", Vector3.new(0.9, 2.6, 2.6), at(18.6, 0.45, 3.4) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(30, 30, 32), Enum.Material.Rubber, Enum.PartType.Cylinder)
    -- two boards nailed across the front window left of the door
    local WOOD = Color3.fromRGB(120, 92, 62)
    junk("Board", Vector3.new(9, 0.7, 0.25), at(-12.5, 6.5, 0.15) * CFrame.Angles(0, 0, math.rad(17)), WOOD, Enum.Material.WoodPlanks)
    junk("Board", Vector3.new(9, 0.7, 0.25), at(-12.5, 6.5, 0.3) * CFrame.Angles(0, 0, math.rad(-15)), WOOD:Lerp(Color3.new(0, 0, 0), 0.1), Enum.Material.WoodPlanks)
    local WEED = Color3.fromRGB(96, 120, 52)
    for _, x in { -18, -6.5, 7, 11, 20 } do
        junk("Weed", Vector3.new(0.9, 1.1, 0.9), at(x, 0.5, 0.9, x * 13), WEED, Enum.Material.Grass)
    end
end

-- A worn-look piece (no collisions) with a full CFrame, in `parent` (the roof folder for
-- things under the ceiling, so build mode hides them with it).
local function wear(parent, name, size, cframe, color, material, transparency, storey)
    local part = block(parent, name, size, cframe.Position, color, material, transparency, storey)
    part.CFrame = cframe
    part.CanCollide = false
    part.CanQuery = false
    part.CastShadow = false
    return part
end

-- A flat round spot (a stain or a puddle): a thin cylinder lying on the floor or ceiling.
local function spot(parent, name, diameter, x, y, z, color, material, transparency, storey)
    local part = wear(parent, name, Vector3.new(0.04, diameter, diameter),
        CFrame.new(ORIGIN + Vector3.new(x, y, -z)) * CFrame.Angles(0, 0, math.rad(90)), color, material, transparency, storey)
    part.Shape = Enum.PartType.Cylinder
    return part
end

-- The uncle's run-down house (levels 1-9): rust streaks and cracks on the front, a patch where
-- the plaster fell off, a broken gutter hanging off the roof, water stains on the ceiling with a
-- puddle under one, cobwebs in the back corners. (The junk outside: buildJunk.)
local function buildWear(depth, halfWidth)
    local front = depth + 0.03
    local function onFront(x, y, roll)
        return CFrame.new(ORIGIN + Vector3.new(x, y, -front)) * CFrame.Angles(0, 0, math.rad(roll or 0))
    end
    local STAIN, RUST = Color3.fromRGB(58, 50, 38), Color3.fromRGB(122, 72, 40)
    -- streaks down from the window sills and from the roof edge
    for i, x in { -21.5, -16, -7.5, 8.5, 15, 21 } do
        local length = 1.6 + (i % 3) * 0.6
        wear(shell, "Streak", Vector3.new(0.45 + (i % 2) * 0.35, length, 0.05), onFront(x, 3 - length / 2, 0), STAIN, Enum.Material.SmoothPlastic, 0.3)
        local high = 1.8 + ((i + 1) % 3) * 0.7
        wear(shell, "Streak", Vector3.new(0.4, high, 0.05), onFront(x + 2.2, HEIGHT - high / 2, 0), if i % 2 == 0 then RUST else STAIN, Enum.Material.SmoothPlastic, 0.35)
    end
    -- cracks: a few dark zig-zag segments
    for _, crack in { { 16.5, 12.6, 30 }, { 17.6, 11.6, -25 }, { 18.3, 10.7, 40 }, { -19.5, 1.9, -35 }, { -18.6, 1.1, 20 } } do
        wear(shell, "Crack", Vector3.new(0.14, 1.4, 0.06), onFront(crack[1], crack[2], crack[3]), Color3.fromRGB(34, 28, 22), Enum.Material.SmoothPlastic)
    end
    -- the plaster has come off here: bare bricks
    wear(shell, "BareBrick", Vector3.new(2.6, 1.6, 0.06), onFront(19.5, 1.5, 4), Color3.fromRGB(150, 84, 64), Enum.Material.Brick)
    -- the gutter: still on its brackets on the left, snapped off and hanging on the right
    local GUTTER = Color3.fromRGB(96, 88, 80)
    local gutterY, gutterZ = HEIGHT + 0.2, depth + 1.05
    local fixed = halfWidth + 2
    wear(shell, "Gutter", Vector3.new(fixed, 0.6, 0.6), CFrame.new(ORIGIN + Vector3.new(-halfWidth + fixed / 2, gutterY, -gutterZ)), GUTTER, Enum.Material.Metal)
    local hinge = ORIGIN + Vector3.new(2, gutterY, -gutterZ)
    local drop = CFrame.new(hinge) * CFrame.Angles(0, 0, math.rad(-24))
    wear(shell, "Gutter", Vector3.new(11, 0.6, 0.6), drop * CFrame.new(5.5, 0, 0), GUTTER, Enum.Material.Metal)
    -- water stains on the ceiling, a puddle under the worst one, dirt on the floor
    for _, stain in { { -14, 22, 6 }, { 9, 40, 4.5 }, { 18, 14, 3.5 }, { -4, 52, 5 } } do
        spot(roof, "CeilingStain", stain[3], stain[1], HEIGHT - 0.03, stain[2], Color3.fromRGB(150, 124, 86), Enum.Material.SmoothPlastic, 0.35, 1.5)
    end
    local puddle = spot(shell, "Puddle", 3.4, -14, 0.14, 22, Color3.fromRGB(70, 80, 90), Enum.Material.Glass, 0.45)
    puddle.Reflectance = 0.25
    for _, dirt in { { 6, 30, 5 }, { -20, 46, 4 }, { 20, 52, 3.6 }, { -6, 10, 4.4 } } do
        spot(shell, "FloorStain", dirt[3], dirt[1], 0.13, dirt[2], Color3.fromRGB(64, 56, 44), Enum.Material.SmoothPlastic, 0.45)
    end
    -- cobwebs in the back corners, up under the ceiling
    for _, side in { -1, 1 } do
        wear(roof, "Cobweb", Vector3.new(4, 4, 0.05),
            CFrame.new(ORIGIN + Vector3.new(side * (halfWidth - 1.6), HEIGHT - 1.5, -2)) * CFrame.Angles(0, math.rad(side * 45), math.rad(45)),
            Color3.fromRGB(230, 230, 226), Enum.Material.SmoothPlastic, 0.75, 1.5)
    end
end

-- More of the run-down house, so levels 1-9 really look like a wreck: boarded windows on both
-- sides of the door and on the side wall, a smashed pane, graffiti scrawls, ivy up the corner,
-- an overflowing skip, a ceiling panel hanging down inside and weeds all along the walls.
local function buildWreck(depth, halfWidth)
    local front = depth + 0.03
    local BOARD = Color3.fromRGB(120, 92, 62)
    local function board(cframe, length, shade)
        wear(shell, "Board", Vector3.new(length, 0.75, 0.25), cframe, BOARD:Lerp(Color3.new(0, 0, 0), shade or 0), Enum.Material.WoodPlanks)
    end
    -- the front right window: three boards; the side wall: two (the front left one: buildJunk)
    for i, roll in { 12, -9, 4 } do
        board(CFrame.new(ORIGIN + Vector3.new(12.5, 4.6 + i * 1.5, -(front + 0.12 + i * 0.04))) * CFrame.Angles(0, 0, math.rad(roll)), 8.5, i * 0.06)
    end
    for i, roll in { 10, -14 } do
        board(CFrame.new(ORIGIN + Vector3.new(-halfWidth - 0.15 - i * 0.04, 5.5 + i * 1.4, -depth * 0.55)) * CFrame.Angles(math.rad(roll), math.rad(90), 0), 8, i * 0.08)
    end
    -- a smashed pane: a dark hole with shards left in the frame
    wear(shell, "BrokenPane", Vector3.new(4.6, 4.6, 0.08), CFrame.new(ORIGIN + Vector3.new(-21, 6.4, -(depth - 0.28))), Color3.fromRGB(16, 16, 18), Enum.Material.SmoothPlastic, 0.15)
    for _, shard in { { -22.6, 8.1, 35 }, { -19.4, 4.6, -30 }, { -22.9, 4.8, 60 }, { -19.2, 8.4, -55 } } do
        wear(shell, "Shard", Vector3.new(1.4, 0.5, 0.06), CFrame.new(ORIGIN + Vector3.new(shard[1], shard[2], -(depth - 0.2))) * CFrame.Angles(0, 0, math.rad(shard[3])), Color3.fromRGB(170, 190, 200), Enum.Material.Glass, 0.3)
    end
    -- graffiti scrawls on the low wall right of the door
    for i, mark in { { 6.5, 1.2, 25, Color3.fromRGB(230, 60, 150) }, { 8, 1.6, -35, Color3.fromRGB(230, 60, 150) }, { 9.6, 1.1, 40, Color3.fromRGB(60, 200, 90) }, { 11, 1.8, -20, Color3.fromRGB(60, 140, 230) }, { 12.4, 1.3, 55, Color3.fromRGB(60, 140, 230) } } do
        wear(shell, "Graffiti", Vector3.new(0.35, 1.9 - (i % 2) * 0.4, 0.05), CFrame.new(ORIGIN + Vector3.new(mark[1], mark[2], -front)) * CFrame.Angles(0, 0, math.rad(mark[3])), mark[4], Enum.Material.SmoothPlastic)
    end
    -- ivy climbing the left front corner
    local IVY = Color3.fromRGB(58, 104, 46)
    for i = 0, 9 do
        local x = -halfWidth + 1 + (i % 3) * 1.3 + math.sin(i) * 0.6
        wear(shell, "Ivy", Vector3.new(2.2, 1.8, 0.2), CFrame.new(ORIGIN + Vector3.new(x, 0.9 + i * 1.05, -(front + 0.1))) * CFrame.Angles(0, 0, math.rad(i * 37)), IVY:Lerp(Color3.fromRGB(96, 130, 60), (i % 4) / 4), Enum.Material.Grass)
    end
    -- an overflowing skip by the left corner of the forecourt
    local skip = CFrame.new(ORIGIN + Vector3.new(-halfWidth + 5, 1.6, -(depth + 5))) * CFrame.Angles(0, math.rad(8), 0)
    wear(shell, "Skip", Vector3.new(7, 3.2, 3.6), skip, Color3.fromRGB(46, 96, 64), Enum.Material.CorrodedMetal)
    wear(shell, "SkipLid", Vector3.new(7.2, 0.2, 2), skip * CFrame.new(0, 2.3, 1.8) * CFrame.Angles(math.rad(-50), 0, 0), Color3.fromRGB(36, 80, 52), Enum.Material.CorrodedMetal)
    for i, bag in { { -2.2, 0.4 }, { 0.3, -0.5 }, { 2.4, 0.3 } } do
        local part = wear(shell, "SkipBag", Vector3.new(2.2, 1.8, 2.2), skip * CFrame.new(bag[1], 2 + (i % 2) * 0.3, bag[2]), Color3.fromRGB(28, 30, 32), Enum.Material.Plastic)
        part.Shape = Enum.PartType.Ball
    end
    -- inside: a ceiling panel come loose, the dark hole it left
    wear(roof, "CeilingHole", Vector3.new(4, 0.05, 4), CFrame.new(ORIGIN + Vector3.new(10, HEIGHT - 0.05, -26)), Color3.fromRGB(20, 20, 22), Enum.Material.SmoothPlastic, nil, 1.5)
    wear(roof, "LoosePanel", Vector3.new(4, 0.15, 4), CFrame.new(ORIGIN + Vector3.new(10, HEIGHT - 1.7, -27.6)) * CFrame.Angles(math.rad(-55), 0, math.rad(8)), Color3.fromRGB(190, 184, 170), Enum.Material.SmoothPlastic, nil, 1.5)
    -- weeds all along the front and in the cracks of the forecourt
    local WEED = Color3.fromRGB(96, 120, 52)
    for x = -halfWidth + 2, halfWidth - 2, 3.2 do
        if math.abs(x) > 5.5 then
            wear(shell, "Weed", Vector3.new(1, 1.2 + (x % 3) * 0.3, 1), CFrame.new(ORIGIN + Vector3.new(x, 0.6, -(depth + 0.8))) * CFrame.Angles(0, math.rad(x * 29), 0), WEED, Enum.Material.Grass)
        end
    end
    for _, weed in { { -9, 6 }, { 7, 8 }, { 15, 4 }, { -17, 9 } } do
        wear(shell, "Weed", Vector3.new(1.4, 0.8, 1.4), CFrame.new(ORIGIN + Vector3.new(weed[1], 0.4, -(depth + weed[2]))), WEED:Lerp(Color3.fromRGB(140, 130, 60), 0.3), Enum.Material.Grass)
    end
end

-- Repaired but not painted (levels 10-14): test patches of the chosen wall colour and roller
-- strokes inside, masking tape across two windows, and the painters' ladder, buckets and drop
-- cloth outside by the door.
local function buildPainting(depth, walls)
    local front = depth + 0.03
    local function onFront(x, y, roll)
        return CFrame.new(ORIGIN + Vector3.new(x, y, -front)) * CFrame.Angles(0, 0, math.rad(roll or 0))
    end
    for i, x in { 13.5, 16.4, 19.3 } do
        wear(shell, "PaintPatch", Vector3.new(2.4, 2 + (i % 2) * 0.4, 0.06), onFront(x, 12, (i - 2) * 3), walls.Color, walls.Material)
    end
    -- roller strokes on the back wall, inside
    for i, x in { -5, -1.6, 1.8 } do
        wear(shell, "PaintStroke", Vector3.new(2.6, 5.5 - i * 0.6, 0.06), CFrame.new(ORIGIN + Vector3.new(x, 5 + i * 0.3, -1.03)), walls.Color, walls.Material)
    end
    -- masking tape crosses on two windows (Windows facade: glass from 3 to 10 high)
    local TAPE = Color3.fromRGB(236, 222, 170)
    for _, x in { -19, 18 } do
        for _, roll in { 38, -38 } do
            wear(shell, "Tape", Vector3.new(0.35, 8.2, 0.05), CFrame.new(ORIGIN + Vector3.new(x, 6.5, -(depth - 0.3))) * CFrame.Angles(0, 0, math.rad(roll)), TAPE, Enum.Material.Fabric)
        end
    end
    -- the ladder against the wall left of the door
    local foot, top = ORIGIN + Vector3.new(-14, 0, -(depth + 3.2)), ORIGIN + Vector3.new(-14, 11.5, -(depth + 0.4))
    local along = CFrame.lookAt((foot + top) / 2, top)
    local length = (top - foot).Magnitude
    local ALU = Color3.fromRGB(186, 190, 196)
    for _, side in { -1, 1 } do
        wear(shell, "LadderRail", Vector3.new(0.3, 0.3, length), along * CFrame.new(side * 0.9, 0, 0), ALU, Enum.Material.Metal)
    end
    for i = 1, math.floor(length / 1.2) do
        wear(shell, "LadderRung", Vector3.new(1.8, 0.2, 0.2), along * CFrame.new(0, 0, length / 2 - i * 1.2), ALU, Enum.Material.Metal)
    end
    -- drop cloth, buckets with a drip of the paint, a roller tray
    wear(shell, "DropCloth", Vector3.new(7, 0.06, 4.5), CFrame.new(ORIGIN + Vector3.new(-11.5, 0.05, -(depth + 2.6))) * CFrame.Angles(0, math.rad(6), 0), Color3.fromRGB(214, 204, 182), Enum.Material.Fabric)
    for i, x in { -11.4, -9.9 } do
        local bucket = wear(shell, "PaintBucket", Vector3.new(1.4, 1.2, 1.2), CFrame.new(ORIGIN + Vector3.new(x, 0.75, -(depth + 1.8 + i * 0.5))) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(236, 236, 236), Enum.Material.SmoothPlastic)
        bucket.Shape = Enum.PartType.Cylinder
        wear(shell, "PaintDrip", Vector3.new(0.3, 0.8, 0.05), CFrame.new(ORIGIN + Vector3.new(x, 0.9, -(depth + 1.8 + i * 0.5 + 0.62))), walls.Color, walls.Material)
    end
    wear(shell, "RollerTray", Vector3.new(1.6, 0.25, 2.2), CFrame.new(ORIGIN + Vector3.new(-12.8, 0.2, -(depth + 3.4))), Color3.fromRGB(60, 64, 72), Enum.Material.SmoothPlastic)
    wear(shell, "RollerPaint", Vector3.new(1.3, 0.05, 1.2), CFrame.new(ORIGIN + Vector3.new(-12.8, 0.34, -(depth + 3.7))), walls.Color, walls.Material)
end

-- One face of an upper storey: slab edge, glass and mullions (in the roof folder, so
-- build mode can hide it).
local function storeyFace(parent, x0, z0, x1, z1, y0, look, facade, storey)
    local alongX = z0 == z1
    local length = math.abs(x1 - x0) + math.abs(z1 - z0)
    local middle = ORIGIN + Vector3.new((x0 + x1) / 2, y0, -(z0 + z1) / 2)
    local function piece(from, to, thickness, offset, width, color, material, transparency)
        if to - from <= 0 then
            return
        end
        local size = if alongX then Vector3.new(width, to - from, thickness) else Vector3.new(thickness, to - from, width)
        local shift = if alongX then Vector3.new(offset, 0, 0) else Vector3.new(0, 0, offset)
        return block(parent, "Facade", size, middle + shift + Vector3.new(0, (from + to) / 2, 0), color, material, transparency, storey)
    end
    -- glass band, posts, neon trim and fins all come from the facade entry
    local band = facade.Band or { 1.4, STOREY - 0.4 }
    local low, high = band[1], math.min(band[2], STOREY - 0.2)
    local mullionColor = facade.MullionColor or look.Color
    local mullionMaterial = if facade.MullionColor then Enum.Material.Metal else look.Material
    piece(0, low, 1.1, 0, length + 0.2, look.Color, look.Material)
    piece(high, STOREY, 1.1, 0, length + 0.2, look.Color, look.Material)
    piece(low, high, 0.3, 0, length, facade.GlassColor or GLASS, Enum.Material.Glass, facade.GlassTransparency or 0.35)
    local segments = math.max(1, math.round(length / (facade.Spacing or 6)))
    local mullion = facade.Mullion or 0.7
    local depth = if facade.Fins then 2.6 else 1.1
    for i = 0, segments do
        local offset = math.clamp(-length / 2 + length * i / segments, -length / 2 + mullion / 2, length / 2 - mullion / 2)
        piece(low, high, depth, offset, mullion, mullionColor, mullionMaterial)
    end
    if facade.Trim then
        piece(low - 0.3, low, 1.25, 0, length + 0.3, facade.Trim, Enum.Material.Neon)
    end
end

local function companySign(parent, width, position, height, accent, storey)
    local sign = block(parent, "RoofSign", Vector3.new(width, height, 0.6), position, Color3.fromRGB(18, 22, 34), nil, nil, storey)
    sign.CanCollide = false
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Front
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 24
    gui.LightInfluence = 0
    gui.Brightness = 1.6
    gui.Parent = sign
    local label = Instance.new("TextLabel")
    label.Name = "CompanyName"
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0.03, 0.08)
    label.Size = UDim2.fromScale(0.94, 0.84)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = accent:Lerp(Color3.fromRGB(255, 220, 120), 0.35)
    label.Parent = gui
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(20, 20, 26)
    stroke.Thickness = 2
    stroke.Parent = label
    return label
end

-- Lights in a grid under a ceiling at height y. kind: "Panel" (default), "Tube" (a bare
-- fluorescent tube, the unpainted office) or "Bulb" (a bare bulb on a cord, the run-down one).
-- No lamp over `hole` ({ X0, X1, Z0, Z1 } in studs, the atrium).
local function ceilingLamps(size, y, storey, hole, kind)
    local halfWidth, depth = size.Width / 2, size.Depth
    local columns = math.max(1, math.floor(size.Width / LIGHT_SPACING))
    local rows = math.max(1, math.floor(depth / LIGHT_SPACING))
    for column = 1, columns do
        for row = 1, rows do
            local x, z = -halfWidth + size.Width * (column - 0.5) / columns, depth * (row - 0.5) / rows
            if hole and x > hole.X0 - 2 and x < hole.X1 + 2 and z > hole.Z0 - 1 and z < hole.Z1 + 1 then
                continue
            end
            local position = ORIGIN + Vector3.new(x, y, -z)
            if kind == "Bulb" then
                -- every bulb hangs at its own height; one in three is dead
                local drop = 1.6 + ((column * 7 + row * 3) % 4) * 0.5
                local cord = block(roof, "BulbCord", Vector3.new(0.08, drop, 0.08), position - Vector3.new(0, drop / 2, 0), Color3.fromRGB(30, 30, 30), nil, nil, storey)
                cord.CanCollide = false
                local dead = (column + row * 2) % 3 == 0
                local bulb = block(roof, "Bulb", Vector3.new(0.7, 0.7, 0.7), position - Vector3.new(0, drop + 0.3, 0),
                    if dead then Color3.fromRGB(90, 88, 80) else Color3.fromRGB(255, 214, 150), if dead then Enum.Material.Glass else Enum.Material.Neon, nil, storey)
                bulb.Shape = Enum.PartType.Ball
                bulb.CanCollide = false
                if not dead then
                    local light = Instance.new("PointLight")
                    light.Color = Color3.fromRGB(255, 200, 130)
                    light.Range = 22
                    light.Brightness = 1.2
                    light.Shadows = false
                    light.Parent = bulb
                end
            elseif kind == "Tube" then
                local lamp = block(roof, "Lamp", Vector3.new(6, 0.25, 0.4), position - Vector3.new(0, 0.1, 0), Color3.fromRGB(226, 240, 255), Enum.Material.Neon, nil, storey)
                lamp.CanCollide = false
                ceilingLight(lamp, 22)
                lamp:FindFirstChildOfClass("SurfaceLight").Color = Color3.fromRGB(220, 236, 255)
            else
                local lamp = block(roof, "Lamp", Vector3.new(4, 0.2, 1.4), position, Color3.fromRGB(255, 246, 224), Enum.Material.Neon, nil, storey)
                lamp.CanCollide = false
                ceilingLight(lamp)
            end
        end
    end
end

local roofSignLabel

-- x along the street from the centre line, y up from the ground floor, z from the back wall
-- towards the street (studs, like the rest of this file).
local function at(x, y, z)
    return ORIGIN + Vector3.new(x, y, -z)
end

-- A piece only for the look: nothing collides with it.
local function deco(name, size, x, y, z, color, material, transparency, storey)
    local part = block(roof, name, size, at(x, y, z), color, material, transparency, storey)
    part.CanCollide = false
    return part
end

local function ball(part)
    part.Shape = Enum.PartType.Ball
    return part
end

local function glow(part, color, range, brightness)
    local light = Instance.new("PointLight")
    light.Color = color
    light.Range = range
    light.Brightness = brightness
    light.Shadows = false
    light.Parent = part
end

-- The atrium and the open stairs ------------------------------------------------------------
--[[
    From the second storey on, the front of the office is an atrium: an open lobby behind the
    front door, up through every storey (HQCatalog.Atrium, studs below). On the upper storeys it
    is a hole in the floor with glass railings round it; on top there is a skylight, or the
    roof terrace's stair hut once there is a terrace.

    The stairs are straight, open flights on the left side of the atrium (HQCatalog.StairZone),
    stacked one above the other: each rises from the front gallery of one storey (z = Foot)
    back to the next storey (z = Top). Floating treads between two steel stringers, glass on
    both sides, nothing closed in - so the lobby stays light and roomy. To go on up you walk
    round the hole to the front gallery (AtriumKeep keeps that walkway free).
]]
local VOID = {
    X0 = HQCatalog.Atrium.X * CELL, -- -18
    X1 = (HQCatalog.Atrium.X + HQCatalog.Atrium.W) * CELL, -- 18
    Z0 = HQCatalog.Atrium.Z * CELL, -- 30
    Z1 = (HQCatalog.Atrium.Z + HQCatalog.Atrium.D) * CELL, -- 62
}
local STAIR = {
    X0 = HQCatalog.StairZone.X * CELL, -- -18
    X1 = (HQCatalog.StairZone.X + HQCatalog.StairZone.W) * CELL, -- -12
    Top = VOID.Z0, -- a flight reaches the next storey here
    Foot = VOID.Z1, -- and starts here, on the front gallery
}
-- The opening in the roof for the last flight up to the terrace: only as far forward as a
-- walker's head needs it, the rest of the atrium has a solid roof under the deck.
local ROOF_HOLE = { X0 = STAIR.X0, X1 = STAIR.X1, Z0 = STAIR.Top, Z1 = STAIR.Top + 14 }

-- A horizontal slab x0..x1, z0..z1 (studs, z from the back wall) with an optional `hole`
-- ({ X0, X1, Z0, Z1 }) left out: up to four pieces around it.
local function slab(parent, name, x0, x1, z0, z1, y, thickness, color, material, storey, hole)
    local pieces = { { x0, x1, z0, z1 } }
    if hole then
        local hx0, hx1, hz0, hz1 = hole.X0, hole.X1, hole.Z0, hole.Z1
        pieces = {
            { hx1, x1, z0, z1 }, -- right of the hole, full depth
            { x0, hx0, z0, z1 }, -- left of the hole, full depth
            { hx0, hx1, z0, hz0 }, -- behind it
            { hx0, hx1, hz1, z1 }, -- in front of it
        }
    end
    local parts = {}
    for _, piece in pieces do
        local px0, px1, pz0, pz1 = piece[1], piece[2], piece[3], piece[4]
        if px1 - px0 > 0.05 and pz1 - pz0 > 0.05 then
            table.insert(parts, block(parent, name, Vector3.new(px1 - px0, thickness, pz1 - pz0),
                ORIGIN + Vector3.new((px0 + px1) / 2, y, -(pz0 + pz1) / 2), color, material, nil, storey))
        end
    end
    return parts
end

-- What is left out of the slab on top of `storey` (nil = nothing): the atrium while there is a
-- storey above, the stair opening under a roof terrace, the skylight on the top storey.
local function ceilingHole(storey, floors, terrace)
    if storey < floors then
        return VOID
    elseif terrace then
        return ROOF_HOLE
    elseif floors >= 2 then
        return VOID
    end
    return nil
end

-- A glass railing on a floor at height y, from (x0, z0) to (x1, z1) (one of them equal).
local function glassRail(x0, z0, x1, z1, y, storey)
    local sx, sz = math.max(math.abs(x1 - x0), 0.25), math.max(math.abs(z1 - z0), 0.25)
    local x, z = (x0 + x1) / 2, (z0 + z1) / 2
    block(roof, "RailGlass", Vector3.new(sx, 3.2, sz), at(x, y + 1.6, z), GLASS, Enum.Material.Glass, 0.55, storey)
    deco("RailTop", Vector3.new(math.max(sx, 0.4), 0.3, math.max(sz, 0.4)), x, y + 3.35, z, FRAME, Enum.Material.Metal, nil, storey)
end

-- One open flight from (Foot, y0) back to (Top, y1): an invisible ramp to walk on, floating
-- treads on two steel stringers and a glass balustrade on both sides.
local function openFlight(y0, y1, accent, storey)
    local x0, x1 = STAIR.X0 + 0.3, STAIR.X1 - 0.3
    local width, midX = x1 - x0, (x0 + x1) / 2
    local from, to = at(midX, y0, STAIR.Foot), at(midX, y1, STAIR.Top)
    local length = (to - from).Magnitude
    local along = CFrame.lookAt((from + to) / 2, to)
    local ramp = block(roof, "StairRamp", Vector3.new(width, 0.4, length), Vector3.zero, FRAME, nil, 1, storey)
    ramp.CFrame = along * CFrame.new(0, -0.2, 0)
    local steps = math.max(math.round((y1 - y0) / 0.8), 4)
    local rise, run = (y1 - y0) / steps, (STAIR.Top - STAIR.Foot) / steps
    for i = 0, steps - 1 do
        local top = y0 + rise * (i + 1)
        local z = STAIR.Foot + run * (i + 0.5)
        local tread = deco("Tread", Vector3.new(width - 0.4, 0.4, math.abs(run) + 0.15), midX, top - 0.2, z, LIGHT_WOOD, Enum.Material.WoodPlanks, nil, storey)
        tread.CastShadow = false
        deco("TreadNose", Vector3.new(width - 0.4, 0.06, 0.25), midX, top + 0.01, STAIR.Foot + run * i + run * 0.12, accent, Enum.Material.SmoothPlastic, nil, storey)
    end
    for _, side in { -1, 1 } do
        local stringer = deco("Stringer", Vector3.new(0.35, 1.3, length + 0.6), 0, 0, 0, FRAME, Enum.Material.Metal, nil, storey)
        stringer.CFrame = along * CFrame.new(side * (width / 2 - 0.1), -0.55, 0)
        local pane = block(roof, "StairGlass", Vector3.new(0.2, 3, length), Vector3.zero, GLASS, Enum.Material.Glass, 0.55, storey)
        pane.CFrame = along * CFrame.new(side * (width / 2 + 0.05), 1.6, 0)
        local rail = deco("StairRail", Vector3.new(0.3, 0.25, length), 0, 0, 0, FRAME, Enum.Material.Metal, nil, storey)
        rail.CFrame = along * CFrame.new(side * (width / 2 + 0.05), 3.2, 0)
    end
end

-- A glass hut over the stair opening on the roof terrace, open towards the back of the roof
-- where the last flight comes out. y0: the roof's surface.
local function buildStairHut(y0, storey)
    local h = 8
    local x0, x1 = ROOF_HOLE.X0 - 0.3, ROOF_HOLE.X1 + 0.3
    local back, front = ROOF_HOLE.Z0 - 0.4, ROOF_HOLE.Z1 + 0.3
    local function pane(size, x, z)
        block(roof, "HutGlass", size, at(x, y0 + h / 2, z), GLASS, Enum.Material.Glass, 0.45, storey)
    end
    pane(Vector3.new(0.3, h, front - back), x0, (back + front) / 2)
    pane(Vector3.new(0.3, h, front - back), x1, (back + front) / 2)
    pane(Vector3.new(x1 - x0, h, 0.3), (x0 + x1) / 2, front)
    for _, corner in { { x0, back }, { x1, back }, { x0, front }, { x1, front } } do
        block(roof, "HutPost", Vector3.new(0.6, h, 0.6), at(corner[1], y0 + h / 2, corner[2]), FRAME, Enum.Material.Metal, nil, storey)
    end
    local cap = block(roof, "HutRoof", Vector3.new(x1 - x0 + 1.4, 0.6, front - back + 3), at((x0 + x1) / 2, y0 + h + 0.3, (back + front) / 2 - 1), FRAME, Enum.Material.Metal, nil, storey)
    ceilingLight(cap, 14)
end

-- The flights (one per storey up, and one to the roof terrace), the railings round the atrium
-- on every upper storey, the skylight over it and big pendant lights hanging down the void.
local function buildAtrium(floors, terrace, accent)
    local flights = floors - 1 + (if terrace then 1 else 0)
    if flights < 1 then
        return
    end
    for storey = 1, flights do
        openFlight(HQCatalog.floorY(storey), HQCatalog.floorY(storey + 1), accent, storey)
    end
    for storey = 2, floors do
        local y = HQCatalog.floorY(storey)
        local up = storey < floors or terrace -- a flight starts on this storey's front gallery
        glassRail(STAIR.X1, VOID.Z0, VOID.X1, VOID.Z0, y, storey) -- back edge, right of the flight that comes up
        glassRail(VOID.X1, VOID.Z0, VOID.X1, VOID.Z1, y, storey) -- right edge
        glassRail(VOID.X0, VOID.Z0, VOID.X0, VOID.Z1, y, storey) -- the walkway past the stairs
        glassRail(if up then STAIR.X1 else VOID.X0, VOID.Z1, VOID.X1, VOID.Z1, y, storey) -- front gallery
    end
    local top = HQCatalog.floorY(floors + 1)
    if floors >= 2 and not terrace then
        -- the skylight: glass you can stand on, in a steel grid
        local s = floors + 0.5
        block(roof, "Skylight", Vector3.new(VOID.X1 - VOID.X0, 0.3, VOID.Z1 - VOID.Z0), at(0, top - 0.15, (VOID.Z0 + VOID.Z1) / 2), Color3.fromRGB(190, 220, 240), Enum.Material.Glass, 0.5, s)
        for x = VOID.X0, VOID.X1, 6 do
            deco("SkylightBar", Vector3.new(0.4, 0.5, VOID.Z1 - VOID.Z0), x, top - 0.1, (VOID.Z0 + VOID.Z1) / 2, FRAME, Enum.Material.Metal, nil, s)
        end
        for z = VOID.Z0, VOID.Z1, 5.5 do
            deco("SkylightBar", Vector3.new(VOID.X1 - VOID.X0, 0.5, 0.4), 0, top - 0.1, z, FRAME, Enum.Material.Metal, nil, s)
        end
    elseif terrace then
        buildStairHut(top, floors + 0.5)
    end
    -- pendants of different lengths over the lobby, clear of the stairs
    if floors >= 2 then
        local s = floors + 0.5
        local ceiling = top - SLAB
        for index, spot in { { -2, 38, 0.55 }, { 7, 46, 0.7 }, { 1, 55, 0.45 }, { 12, 56, 0.6 } } do
            local bottom = HQCatalog.floorY(2) + (ceiling - HQCatalog.floorY(2)) * (1 - spot[3]) - (if index == 2 then 3 else 0)
            deco("PendantCord", Vector3.new(0.12, ceiling - bottom, 0.12), spot[1], (ceiling + bottom) / 2, spot[2], FRAME, Enum.Material.Metal, nil, s)
            local globe = ball(deco("Pendant", Vector3.new(2.6, 2.6, 2.6), spot[1], bottom - 1.2, spot[2], Color3.fromRGB(255, 240, 210), Enum.Material.Neon, 0.1, s))
            glow(globe, Color3.fromRGB(255, 226, 180), 26, 1.3)
        end
    end
end

-- Storeys 2..floors on top of the ground floor, then the roof: a terrace once RoofTerrace is
-- reached (buildTower), else a parapet; machinery at the back and the lit company name.
local function buildUpperFloors(size, floors, level, walls, floorLook, roofLook, facade, accent)
    roofSignLabel = nil
    local halfWidth, depth = size.Width / 2, size.Depth
    local terrace = HQCatalog.hasTower(level, "RoofTerrace")
    for storey = 2, floors do
        local y = HQCatalog.floorY(storey)
        local x0, x1, z0, z1 = -halfWidth, halfWidth, 0, depth
        storeyFace(roof, x0, z1, x1, z1, y, walls, facade, storey) -- street side
        storeyFace(roof, x0, z0, x1, z0, y, walls, facade, storey)
        storeyFace(roof, x0, z0, x0, z1, y, walls, facade, storey)
        storeyFace(roof, x1, z0, x1, z1, y, walls, facade, storey)
        -- the floor of this storey (on the slab below it) and the slab above it
        for _, carpet in slab(roof, "UpperFloor", -halfWidth + 0.6, halfWidth - 0.6, 0.6, depth - 0.6, y + 0.04, 0.08, floorLook.Color, floorLook.Material, storey - 0.5, VOID) do
            carpet.CanCollide = false
        end
        local hole = ceilingHole(storey, floors, terrace)
        slab(roof, "Slab", -halfWidth - 0.3, halfWidth + 0.3, -0.3, depth + 0.3, y + STOREY + SLAB / 2, SLAB, roofLook.Color, roofLook.Material, storey + 0.5, hole)
        ceilingLamps(size, y + STOREY - 0.15, storey + 0.5, if hole then VOID else nil)
    end

    local top = HQCatalog.floorY(floors + 1)
    local roofStorey = floors + 0.5
    if floors >= 2 and not terrace then
        for _, edge in {
            { Vector3.new(size.Width + 0.6, 1.4, 0.6), 0 },
            { Vector3.new(size.Width + 0.6, 1.4, 0.6), depth },
        } do
            block(roof, "Parapet", edge[1], at(0, top + 0.7, edge[2]), walls.Color, walls.Material, nil, roofStorey)
        end
        for _, side in { -1, 1 } do
            block(roof, "Parapet", Vector3.new(0.6, 1.4, depth), at(side * halfWidth, top + 0.7, depth / 2), walls.Color, walls.Material, nil, roofStorey)
        end
    end
    if floors < 2 and not terrace then
        return
    end
    -- Air units by the back wall on the garage side: clear of the atrium (z >= 30) and the
    -- terrace on the front half.
    local span = halfWidth - 10
    local units = math.clamp(math.floor(span / 8), 1, 4)
    for i = 1, units do
        local x = 6 + span * (i - 0.5) / units
        local z = math.max(depth * 0.12, 5)
        block(roof, "AirUnit", Vector3.new(5, 3, 4), at(x, top + 1.5, z), Color3.fromRGB(176, 180, 186), Enum.Material.DiamondPlate, nil, roofStorey)
        local fan = block(roof, "Fan", Vector3.new(0.2, 2.6, 2.6), at(x, top + 3.05, z), Color3.fromRGB(60, 62, 68), nil, nil, roofStorey)
        fan.Shape = Enum.PartType.Cylinder
        fan.CFrame = CFrame.new(fan.Position) * CFrame.Angles(0, 0, math.rad(90))
    end
    -- The company name on the front edge: above the glass railing on a terrace, on top of the
    -- pergola's frame once there is one.
    local width = math.min(size.Width * 0.8, 44)
    local height = math.clamp(width / 7, 3.5, 6.5)
    local foot, base, z = top, top + 1.4, depth - 1.2
    if HQCatalog.hasTower(level, "Pergola") then
        foot = top + PERGOLA_HEIGHT + 0.7
        base, z = foot + 0.6, depth - 0.2
    elseif terrace then
        base = top + 4
    end
    roofSignLabel = companySign(roof, width, at(0, base + height / 2, z), height, accent, roofStorey)
    for _, side in { -1, 1 } do
        local legHeight = base + height - foot
        block(roof, "SignLeg", Vector3.new(0.5, legHeight, 0.5), at(side * width * 0.4, foot + legHeight / 2, z - 0.6), Color3.fromRGB(60, 62, 68), nil, nil, roofStorey)
    end
    -- Antenna on the tall versions, helipad on the biggest: both on the back half.
    if floors >= 3 and level >= 40 then
        local x, az = -halfWidth + 4, depth * 0.2
        block(roof, "Antenna", Vector3.new(0.8, 22, 0.8), at(x, top + 11, az), Color3.fromRGB(200, 202, 208), Enum.Material.Metal, nil, roofStorey)
        local beacon = block(roof, "Beacon", Vector3.new(1.2, 1.2, 1.2), at(x, top + 22.4, az), Color3.fromRGB(255, 50, 50), Enum.Material.Neon, nil, roofStorey)
        beacon.Shape = Enum.PartType.Ball
    end
    if level >= 50 then
        local pad = block(roof, "Helipad", Vector3.new(0.3, 20, 20), at(halfWidth * 0.4, top + 0.2, depth * 0.3), Color3.fromRGB(52, 56, 64), Enum.Material.Concrete, nil, roofStorey)
        pad.Shape = Enum.PartType.Cylinder
        pad.CFrame = CFrame.new(pad.Position) * CFrame.Angles(0, 0, math.rad(90))
        local mark = block(roof, "HelipadMark", Vector3.new(14, 0.05, 14), pad.Position + Vector3.new(0, 0.18, 0), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, 1, roofStorey)
        mark.CanCollide = false
        local gui = Instance.new("SurfaceGui")
        gui.Face = Enum.NormalId.Top
        gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
        gui.PixelsPerStud = 16
        gui.Parent = mark
        local ring = Instance.new("Frame")
        ring.BackgroundTransparency = 1
        ring.Size = UDim2.fromScale(1, 1)
        ring.Parent = gui
        local ringCorner = Instance.new("UICorner")
        ringCorner.CornerRadius = UDim.new(0.5, 0)
        ringCorner.Parent = ring
        local ringStroke = Instance.new("UIStroke")
        ringStroke.Color = Color3.fromRGB(255, 206, 64)
        ringStroke.Thickness = 10
        ringStroke.Parent = ring
        local h = Instance.new("TextLabel")
        h.BackgroundTransparency = 1
        h.Position = UDim2.fromScale(0.2, 0.15)
        h.Size = UDim2.fromScale(0.6, 0.7)
        h.Font = Enum.Font.GothamBlack
        h.Text = "H"
        h.TextScaled = true
        h.TextColor3 = Color3.fromRGB(255, 255, 255)
        h.Parent = gui
    end
end

-- The tower milestones (HQCatalog.Tower) ---------------------------------------------------
--[[
    The roof is split in two: the back half has the stair hut, the air units, the antenna and
    the helipad; the front half (from depth * 0.5) is the terrace - the deck, the pergola,
    the garden, the lounge and the pool. Every piece is in the roof folder with a Storey, so
    build mode hides it with the storeys above the one being furnished. HQExterior's roof
    pieces come later and make room for all of this.
]]

local TERRACE_FROM = 0.5 -- the deck starts at depth * this
local PERGOLA_FROM = 0.52 -- the pergola's back row of posts
local PLANTER_IN = 3.4 -- studs from the front edge to the planters and lamps on the terrace
local CONCRETE = Color3.fromRGB(70, 74, 82)
local LEAVES = Color3.fromRGB(64, 150, 72)

-- Where the steel columns stand along the front: the corners and every ~14 studs, but none
-- in front of the door, its canopy and the company sign.
local function frontColumns(halfWidth)
    local bays = math.max(2, math.round(halfWidth * 2 / 14))
    local list = {}
    for i = 0, bays do
        local x = -halfWidth + halfWidth * 2 * i / bays
        if i == 0 or i == bays or math.abs(x) >= 12 then
            table.insert(list, x)
        end
    end
    return list
end

-- ... and along a side wall from the back corner (the front corner is in frontColumns),
-- leaving the side door free on the garage side.
local function sideColumns(depth, skipDoor)
    local bays = math.max(2, math.round(depth / 14))
    local door0 = HQCatalog.SideDoor.Z * CELL - 2
    local door1 = (HQCatalog.SideDoor.Z + HQCatalog.SideDoor.D) * CELL + 2
    local list = {}
    for i = 0, bays - 1 do
        local z = depth * i / bays
        if not (skipDoor and z > door0 and z < door1) then
            table.insert(list, z)
        end
    end
    return list
end

-- SteelFrame: dark columns up every storey and a band at every floor line; WhiteBands makes
-- the bands white and deeper, LedColumns puts an LED strip on the front columns.
local function buildFrame(size, floors, level, accent)
    local halfWidth, depth = size.Width / 2, size.Depth
    local led = HQCatalog.hasTower(level, "LedColumns")
    local white = HQCatalog.hasTower(level, "WhiteBands")
    local spots = {}
    for _, x in frontColumns(halfWidth) do
        table.insert(spots, { X = x, Z = depth, Front = true })
    end
    for _, z in sideColumns(depth, false) do
        table.insert(spots, { X = -halfWidth, Z = z })
    end
    for _, z in sideColumns(depth, true) do
        table.insert(spots, { X = halfWidth, Z = z })
    end
    for storey = 1, floors do
        local y0, y1 = HQCatalog.floorY(storey), HQCatalog.floorY(storey + 1)
        for _, spot in spots do
            block(roof, "Column", Vector3.new(1.4, y1 - y0, 1.4), at(spot.X, (y0 + y1) / 2, spot.Z), FRAME, Enum.Material.Metal, nil, storey)
            if led and spot.Front then
                deco("ColumnLed", Vector3.new(0.4, y1 - y0 - 0.6, 0.1), spot.X, (y0 + y1) / 2, spot.Z + 0.75, accent, Enum.Material.Neon, nil, storey)
            end
        end
    end
    local height = if white then 1.8 else 1.1
    local color = if white then BAND else FRAME
    local material = if white then Enum.Material.SmoothPlastic else Enum.Material.Metal
    for storey = 2, floors + 1 do
        local y = HQCatalog.floorY(storey) - SLAB / 2
        local s = storey - 0.5 -- the ceiling of the storey below
        for _, z in { 0, depth } do
            block(roof, "Band", Vector3.new(size.Width + 1.6, height, 1.2), at(0, y, z), color, material, nil, s)
        end
        for _, side in { -1, 1 } do
            block(roof, "Band", Vector3.new(1.2, height, depth), at(side * halfWidth, y, depth / 2), color, material, nil, s)
        end
    end
end

-- Balconies: a white slab with glass on three sides on every upper storey, left and right
-- in turn up the facade.
local function buildBalconies(size, floors)
    local halfWidth, depth = size.Width / 2, size.Depth
    local width = math.clamp(size.Width * 0.3, 12, 20)
    local out = 3.6
    for storey = 2, floors do
        local y = HQCatalog.floorY(storey)
        local x = (if storey % 2 == 0 then -1 else 1) * halfWidth * 0.5
        block(roof, "Balcony", Vector3.new(width, 0.6, out), at(x, y - 0.3, depth + out / 2), BAND, Enum.Material.SmoothPlastic, nil, storey)
        block(roof, "BalconyGlass", Vector3.new(width, 3, 0.2), at(x, y + 1.5, depth + out - 0.1), GLASS, Enum.Material.Glass, 0.5, storey)
        for _, edge in { -1, 1 } do
            block(roof, "BalconyGlass", Vector3.new(0.2, 3, out), at(x + edge * (width / 2 - 0.1), y + 1.5, depth + out / 2), GLASS, Enum.Material.Glass, 0.5, storey)
        end
        deco("BalconyRail", Vector3.new(width + 0.2, 0.25, 0.3), x, y + 3.1, depth + out - 0.1, FRAME, Enum.Material.Metal, nil, storey)
    end
end

-- RoofTerrace: a deck over the front half, glass railings round the whole roof, planters with
-- bushes and two lamps along the front. (The stairs and their hut: buildAtrium.)
local function buildTerrace(size, floors, top)
    local halfWidth, depth = size.Width / 2, size.Depth
    local s = floors + 0.5
    local from, to = depth * TERRACE_FROM, depth - 0.8
    -- only 0.05 above the roof, so HQExterior's roof pieces may still stand on it; open over
    -- the last flight of stairs
    slab(roof, "Deck", -halfWidth + 0.8, halfWidth - 0.8, from, to, top - 0.1, 0.3, Color3.fromRGB(156, 112, 74), Enum.Material.WoodPlanks, s, ROOF_HOLE)
    local e = 0.5
    local function railing(sx, sz, x, z)
        block(roof, "RailGlass", Vector3.new(sx, 3.2, sz), at(x, top + 1.6, z), GLASS, Enum.Material.Glass, 0.55, s)
        deco("RailTop", Vector3.new(math.max(sx, 0.4), 0.3, math.max(sz, 0.4)), x, top + 3.35, z, FRAME, Enum.Material.Metal, nil, s)
    end
    railing(size.Width - 2 * e, 0.25, 0, depth - e)
    railing(size.Width - 2 * e, 0.25, 0, e)
    railing(0.25, depth - 2 * e, -halfWidth + e, depth / 2)
    railing(0.25, depth - 2 * e, halfWidth - e, depth / 2)
    local z = depth - PLANTER_IN
    local lampX = halfWidth - 2.2
    for _, side in { -1, 1 } do
        deco("TerraceLampPost", Vector3.new(0.3, 5.5, 0.3), side * lampX, top + 2.75, z, FRAME, Enum.Material.Metal, nil, s)
        local head = ball(deco("TerraceLamp", Vector3.new(0.9, 0.9, 0.9), side * lampX, top + 5.8, z, Color3.fromRGB(255, 238, 200), Enum.Material.Neon, nil, s))
        glow(head, Color3.fromRGB(255, 226, 170), 16, 1.4)
    end
    local span = lampX * 2 - 4
    local count = math.max(2, math.floor(span / 8))
    for i = 1, count do
        local x = -span / 2 + span * (i - 0.5) / count
        local w = span / count - 2
        block(roof, "TerracePlanter", Vector3.new(w, 1.4, 1.8), at(x, top + 0.7, z), CONCRETE, Enum.Material.Concrete, nil, s)
        local bushes = math.max(1, math.floor(w / 1.8))
        for b = 1, bushes do
            local bx = x - w / 2 + w * (b - 0.5) / bushes
            ball(deco("TerraceBush", Vector3.new(1.9, 1.9, 1.9), bx, top + 1.9, z, LEAVES, Enum.Material.Grass, nil, s))
        end
    end
end

-- Pergola: a white canopy on dark posts over the terrace, with lights under it; PergolaNeon
-- adds a line in the brand colour along its edge. Returns nothing: the company sign finds
-- the canopy's top from PERGOLA_HEIGHT.
local function buildPergola(size, floors, level, accent, top)
    local halfWidth, depth = size.Width / 2, size.Depth
    local s = floors + 0.5
    local z0, z1 = depth * PERGOLA_FROM, depth + 0.5
    local y = top + PERGOLA_HEIGHT
    local count = math.max(2, math.round(size.Width / 18) + 1)
    for i = 0, count - 1 do
        local x = -halfWidth + 1.2 + (size.Width - 2.4) * i / (count - 1)
        for _, z in { z0 + 0.8, depth - 1.4 } do
            block(roof, "PergolaPost", Vector3.new(1.2, PERGOLA_HEIGHT, 1.2), at(x, top + PERGOLA_HEIGHT / 2, z), FRAME, Enum.Material.Metal, nil, s)
        end
    end
    block(roof, "PergolaRoof", Vector3.new(size.Width + 1, 0.8, z1 - z0), at(0, y, (z0 + z1) / 2), Color3.fromRGB(226, 226, 230), Enum.Material.Concrete, nil, s)
    for _, edge in {
        { Vector3.new(size.Width + 1.6, 1.4, 0.6), 0, z1 },
        { Vector3.new(size.Width + 1.6, 1.4, 0.6), 0, z0 },
        { Vector3.new(0.6, 1.4, z1 - z0), -halfWidth - 0.5, (z0 + z1) / 2 },
        { Vector3.new(0.6, 1.4, z1 - z0), halfWidth + 0.5, (z0 + z1) / 2 },
    } do
        block(roof, "PergolaBeam", edge[1], at(edge[2], y, edge[3]), FRAME, Enum.Material.Metal, nil, s)
    end
    local columns = math.max(1, math.floor(size.Width / 12))
    local rows = math.max(1, math.floor((z1 - z0) / 10))
    for c = 1, columns do
        for r = 1, rows do
            local lamp = deco("Lamp", Vector3.new(4, 0.15, 1.2), -halfWidth + size.Width * (c - 0.5) / columns, y - 0.47, z0 + (z1 - z0) * (r - 0.5) / rows, Color3.fromRGB(255, 246, 224), Enum.Material.Neon, nil, s)
            if (c + r) % 2 == 0 then
                ceilingLight(lamp, 16) -- every other one is enough light, and cheaper
            end
        end
    end
    if HQCatalog.hasTower(level, "PergolaNeon") then
        deco("PergolaNeon", Vector3.new(size.Width + 1.7, 0.3, 0.1), 0, y + 0.3, z1 + 0.33, accent, Enum.Material.Neon, nil, s)
        for _, side in { -1, 1 } do
            deco("PergolaNeon", Vector3.new(0.1, 0.3, z1 - z0), side * (halfWidth + 0.83), y + 0.3, (z0 + z1) / 2, accent, Enum.Material.Neon, nil, s)
        end
    end
end

-- SkyGarden: two trees in big planters at the back of the terrace and hedges along its sides.
local function buildSkyGarden(size, floors, top)
    local halfWidth, depth = size.Width / 2, size.Depth
    local s = floors + 0.5
    for _, side in { -1, 1 } do
        local x, z = side * halfWidth * 0.62, depth * 0.6
        block(roof, "GardenPlanter", Vector3.new(4, 1.6, 4), at(x, top + 0.8, z), CONCRETE, Enum.Material.Concrete, nil, s)
        deco("GardenSoil", Vector3.new(3.6, 0.1, 3.6), x, top + 1.62, z, Color3.fromRGB(80, 56, 40), Enum.Material.Ground, nil, s)
        deco("GardenTrunk", Vector3.new(0.8, 4.5, 0.8), x, top + 3.85, z, Color3.fromRGB(110, 76, 48), Enum.Material.Wood, nil, s)
        ball(deco("GardenLeaves", Vector3.new(4.6, 4.6, 4.6), x, top + 6.6, z, LEAVES, Enum.Material.Grass, nil, s))
        ball(deco("GardenLeaves", Vector3.new(3.2, 3.2, 3.2), x + 0.8, top + 7.6, z - 0.5, Color3.fromRGB(50, 130, 60), Enum.Material.Grass, nil, s))
    end
    local from, to = depth * PERGOLA_FROM + 2.5, depth - PLANTER_IN - 1.2
    for _, side in { -1, 1 } do
        block(roof, "GardenHedge", Vector3.new(1.4, 1.8, to - from), at(side * (halfWidth - 2.2), top + 0.9, (from + to) / 2), Color3.fromRGB(56, 132, 64), Enum.Material.Grass, nil, s)
    end
end

-- RoofLounge: a rug, an L-shaped sofa and a table facing the street on the left, a bar with
-- stools at the back of the terrace.
local function buildLounge(size, floors, accent, top)
    local halfWidth, depth = size.Width / 2, size.Depth
    local s = floors + 0.5
    local x, z = -halfWidth * 0.58, depth * 0.78
    local SOFA, WOOD = Color3.fromRGB(236, 232, 224), Color3.fromRGB(150, 104, 66)
    deco("LoungeRug", Vector3.new(12, 0.06, 8), x, top + 0.09, z, accent:Lerp(Color3.new(0, 0, 0), 0.35), Enum.Material.Fabric, nil, s)
    block(roof, "LoungeSofa", Vector3.new(10, 1.2, 2.4), at(x, top + 0.6, z - 3), SOFA, Enum.Material.Fabric, nil, s)
    block(roof, "LoungeSofa", Vector3.new(10, 1.6, 0.8), at(x, top + 1.6, z - 4), SOFA, Enum.Material.Fabric, nil, s)
    block(roof, "LoungeSofa", Vector3.new(2.4, 1.2, 6), at(x - 5, top + 0.6, z), SOFA, Enum.Material.Fabric, nil, s)
    block(roof, "LoungeSofa", Vector3.new(0.8, 1.6, 6), at(x - 5.8, top + 1.6, z), SOFA, Enum.Material.Fabric, nil, s)
    for _, cushion in { { x - 2.5, z - 3.4 }, { x + 1.5, z - 3.4 }, { x - 5.4, z + 1 } } do
        deco("LoungeCushion", Vector3.new(1.4, 1.2, 0.5), cushion[1], top + 1.7, cushion[2], accent, Enum.Material.Fabric, nil, s)
    end
    block(roof, "LoungeTable", Vector3.new(4, 0.3, 2.4), at(x + 0.5, top + 1.1, z), WOOD, Enum.Material.WoodPlanks, nil, s)
    deco("LoungeTableLeg", Vector3.new(1, 0.95, 1), x + 0.5, top + 0.48, z, FRAME, Enum.Material.Metal, nil, s)
    local bx, bz = 4, depth * 0.62 -- right of the stair hut
    block(roof, "Bar", Vector3.new(9, 3.4, 1.6), at(bx, top + 1.7, bz), WOOD, Enum.Material.WoodPlanks, nil, s)
    deco("BarTop", Vector3.new(9.6, 0.2, 2.2), bx, top + 3.5, bz, Color3.fromRGB(240, 238, 232), Enum.Material.Marble, nil, s)
    deco("BarNeon", Vector3.new(9, 0.25, 0.1), bx, top + 0.6, bz + 0.85, accent, Enum.Material.Neon, nil, s)
    for i = -1, 1 do
        deco("BarStoolPost", Vector3.new(0.3, 2.2, 0.3), bx + i * 3, top + 1.1, bz + 1.8, FRAME, Enum.Material.Metal, nil, s)
        deco("BarStool", Vector3.new(1.3, 0.3, 1.3), bx + i * 3, top + 2.3, bz + 1.8, accent, Enum.Material.Fabric, nil, s)
    end
end

-- RoofPool: a white-rimmed pool with lit water on the right of the terrace, two loungers.
local function buildPool(size, floors, top)
    local halfWidth, depth = size.Width / 2, size.Depth
    local s = floors + 0.5
    local w, d = math.min(18, halfWidth * 0.75), 8
    local x, z = halfWidth * 0.45, depth * 0.78
    local RIM = Color3.fromRGB(244, 244, 246)
    for _, side in { -1, 1 } do
        block(roof, "PoolRim", Vector3.new(w + 1.6, 1.2, 0.8), at(x, top + 0.6, z + side * (d / 2 + 0.4)), RIM, Enum.Material.Slate, nil, s)
        block(roof, "PoolRim", Vector3.new(0.8, 1.2, d), at(x + side * (w / 2 + 0.4), top + 0.6, z), RIM, Enum.Material.Slate, nil, s)
    end
    local water = deco("PoolWater", Vector3.new(w, 0.9, d), x, top + 0.5, z, Color3.fromRGB(70, 180, 235), Enum.Material.Glass, 0.25, s)
    water.Reflectance = 0.15
    glow(water, Color3.fromRGB(90, 200, 255), 14, 1.2)
    for i = 0, 1 do
        local lx, lz = x + w / 2 + 2.6, z - 2 + i * 4.4
        block(roof, "Lounger", Vector3.new(2.2, 0.6, 5.2), at(lx, top + 0.7, lz), RIM, Enum.Material.SmoothPlastic, nil, s)
        local back = deco("LoungerBack", Vector3.new(2.2, 0.4, 1.8), lx, top + 1.4, lz - 2, RIM, Enum.Material.SmoothPlastic, nil, s)
        back.CFrame = back.CFrame * CFrame.Angles(math.rad(35), 0, 0) -- the raised back, towards the building
    end
end

-- Everything the reached tower milestones add to the building.
local function buildTower(size, floors, level, accent)
    local top = HQCatalog.floorY(floors + 1)
    if HQCatalog.hasTower(level, "SteelFrame") then
        buildFrame(size, floors, level, accent)
    end
    if HQCatalog.hasTower(level, "Balconies") then
        buildBalconies(size, floors)
    end
    if not HQCatalog.hasTower(level, "RoofTerrace") then
        return
    end
    buildTerrace(size, floors, top)
    if HQCatalog.hasTower(level, "Pergola") then
        buildPergola(size, floors, level, accent, top)
    end
    if HQCatalog.hasTower(level, "SkyGarden") then
        buildSkyGarden(size, floors, top)
    end
    if HQCatalog.hasTower(level, "RoofLounge") then
        buildLounge(size, floors, accent, top)
    end
    if HQCatalog.hasTower(level, "RoofPool") then
        buildPool(size, floors, top)
    end
end

-- Glass canopy over the front door, with two posts.
local function buildEntrance(depth)
    local door = HQCatalog.DoorCells * CELL
    local width = door * 2 + 6
    -- the run-down house has a rusty frame with no glass left in it and no light
    local old = condition == "Rundown"
    local frame = if old then Color3.fromRGB(110, 70, 46) else Color3.fromRGB(40, 44, 54)
    local canopy = block(shell, "Canopy", Vector3.new(width, 0.5, 6), ORIGIN + Vector3.new(0, DOOR_HEIGHT + 0.05, -depth - 3), frame, if old then Enum.Material.CorrodedMetal else Enum.Material.Metal)
    canopy.CanCollide = false
    if not old then
        local glass = block(shell, "CanopyGlass", Vector3.new(width - 1, 0.2, 5), ORIGIN + Vector3.new(0, DOOR_HEIGHT + 0.4, -depth - 3), GLASS, Enum.Material.Glass, 0.4)
        glass.CanCollide = false
    end
    for _, side in { -1, 1 } do
        block(shell, "Post", Vector3.new(0.5, DOOR_HEIGHT, 0.5), ORIGIN + Vector3.new(side * (width / 2 - 0.6), DOOR_HEIGHT / 2, -depth - 5.6), frame, if old then Enum.Material.CorrodedMetal else Enum.Material.Metal)
    end
    local mat = block(shell, "DoorMat", Vector3.new(door * 2, 0.1, 3), ORIGIN + Vector3.new(0, 0.15, -depth - 1.6), Color3.fromRGB(40, 40, 46), Enum.Material.Fabric)
    mat.CanCollide = false
    if old then
        return
    end
    local light = Instance.new("SurfaceLight")
    light.Face = Enum.NormalId.Bottom
    light.Brightness = 1.4
    light.Range = 14
    light.Color = Color3.fromRGB(255, 232, 190)
    light.Parent = canopy
end

-- The side door to the garage: a small canopy, a "garage" sign and a path to the parking lot.
local function buildSideDoor(halfWidth, accent)
    local side = HQCatalog.SideDoor
    local z0, z1 = side.Z * CELL, (side.Z + side.D) * CELL
    local midZ = -(z0 + z1) / 2
    local canopy = block(shell, "SideCanopy", Vector3.new(4, 0.4, z1 - z0 + 2), ORIGIN + Vector3.new(halfWidth + 2, DOOR_HEIGHT + 0.2, midZ), Color3.fromRGB(40, 44, 54), Enum.Material.Metal)
    canopy.CanCollide = false
    local light = Instance.new("SurfaceLight")
    light.Face = Enum.NormalId.Bottom
    light.Brightness = 1.2
    light.Range = 12
    light.Parent = canopy
    local length = PARKING_EDGE - halfWidth + 1
    local path = block(shell, "GaragePath", Vector3.new(length, 0.5, z1 - z0), ORIGIN + Vector3.new(halfWidth + length / 2, -0.12, midZ), Color3.fromRGB(176, 172, 164), Enum.Material.Pavement)
    path.CanCollide = true
    for _, dz in { -1, 1 } do
        local edge = block(shell, "PathEdge", Vector3.new(length, 0.56, 0.3), ORIGIN + Vector3.new(halfWidth + length / 2, -0.1, midZ + dz * ((z1 - z0) / 2 - 0.15)), accent, Enum.Material.SmoothPlastic)
        edge.CanCollide = false
    end
    local sign = block(shell, "GarageSign", Vector3.new(0.3, 1.6, 5), ORIGIN + Vector3.new(halfWidth + 0.7, DOOR_HEIGHT + 1.3, midZ), Color3.fromRGB(24, 30, 46))
    sign.CanCollide = false
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Right -- +X, out of the building
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 40
    gui.LightInfluence = 0
    gui.Parent = sign
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.fromRGB(255, 200, 70)
    Locale.bind(label, "Text", K("hq.garage_sign"))
    label.Parent = gui
end

-- In front of the building: a paved forecourt (HQExterior's level pieces stand on it), then
-- by the street the yard in the yard style, behind a low kerb. A paved path runs from the
-- door to the street through both.
local function buildYard(depth, yardLook)
    local door = HQCatalog.DoorCells * CELL
    local court = YARD_START - depth
    if court > 0.5 then
        local forecourt = block(shell, "Forecourt", Vector3.new(YARD_HALF * 2, 0.1, court), ORIGIN + Vector3.new(0, 0.03, -(depth + YARD_START) / 2), Color3.fromRGB(150, 152, 158), Enum.Material.Concrete)
        forecourt.CanCollide = false
    end
    local length = YARD_FRONT - YARD_START
    local midZ = -(YARD_START + YARD_FRONT) / 2
    local ground = block(shell, "YardGround", Vector3.new(YARD_HALF * 2, 0.1, length), ORIGIN + Vector3.new(0, 0.03, midZ), yardLook.Color, yardLook.Material)
    ground.CanCollide = false
    for _, side in { -1, 1 } do
        local width = YARD_HALF - door - 1
        local kerb = block(shell, "YardKerb", Vector3.new(width, 0.4, 0.6), ORIGIN + Vector3.new(side * (door + 1 + width / 2), 0.2, -(YARD_START + 0.3)), Color3.fromRGB(110, 114, 122), Enum.Material.Concrete)
        kerb.CanCollide = false
    end
    local pathLength = YARD_FRONT - depth
    local path = block(shell, "YardPath", Vector3.new(door * 2 + 2, 0.12, pathLength), ORIGIN + Vector3.new(0, 0.05, -(depth + YARD_FRONT) / 2), Color3.fromRGB(196, 192, 184), Enum.Material.Pavement)
    path.CanCollide = false
    if yardLook.Border then
        for _, side in { -1, 1 } do
            local kerb = block(shell, "YardBorder", Vector3.new(0.6, 0.5, length), ORIGIN + Vector3.new(side * (YARD_HALF - 0.3), 0.25, midZ), yardLook.Border, Enum.Material.SmoothPlastic)
            kerb.CanCollide = false
        end
        for _, side in { -1, 1 } do
            local width = YARD_HALF - door - 1
            local kerb = block(shell, "YardBorder", Vector3.new(width, 0.5, 0.6), ORIGIN + Vector3.new(side * (door + 1 + width / 2), 0.25, -(YARD_FRONT - 0.3)), yardLook.Border, Enum.Material.SmoothPlastic)
            kerb.CanCollide = false
        end
    end
end

local function pick(style, key)
    local options = HQCatalog.Styles[key]
    return options[style[key] or 1] or options[1]
end

-- The ground floor before it is furnished read as a dark, empty box (black roof underside, a
-- few dim bulbs). The old house gets a pale plaster ceiling, soft fill light that reaches
-- every corner, and a few of the uncle's things on the back wall (wall-mounted, so they
-- never get in the way of furniture).
local function brightenInterior(size, hole, kind)
    local halfWidth, depth = size.Width / 2, size.Depth
    if kind ~= "Fresh" then
        -- just under the roof slab: the loose panel's dark hole (buildWreck) still shows below it
        slab(roof, "Plaster", -halfWidth + 0.6, halfWidth - 0.6, 0.6, depth - 0.6, HEIGHT - 0.02, 0.03,
            if kind == "Rundown" then Color3.fromRGB(176, 168, 152) else Color3.fromRGB(214, 210, 200), Enum.Material.SmoothPlastic, 1.5, if hole then VOID else nil)
    end
    -- fill light: no shadows, wide and soft, a grid of about 24 studs
    local columns = math.max(1, math.floor(size.Width / 24))
    local rows = math.max(1, math.floor(depth / 24))
    local brightness = if kind == "Rundown" then 0.35 elseif kind == "Unpainted" then 0.3 else 0.2
    for column = 1, columns do
        for row = 1, rows do
            local x, z = -halfWidth + size.Width * (column - 0.5) / columns, depth * (row - 0.5) / rows
            local holder = deco("FillLight", Vector3.new(0.2, 0.2, 0.2), x, HEIGHT - 2, z, Color3.new(1, 1, 1), nil, 1, 1.5)
            holder.CanQuery = false
            glow(holder, Color3.fromRGB(255, 232, 200), 34, brightness)
        end
    end
    if kind ~= "Rundown" then
        return
    end
    -- the uncle's things on the back wall: a notice board, a clock and a faded poster
    local back = 1.15
    local board = deco("NoticeBoard", Vector3.new(7, 4, 0.2), -10, 6.5, back, Color3.fromRGB(150, 110, 70), Enum.Material.Wood, nil, 1)
    board.CanQuery = false
    for i, note in { { -12, 7.4, 230, 220, 150 }, { -10.4, 5.6, 240, 240, 236 }, { -8.6, 7.1, 170, 210, 240 }, { -11.2, 5.3, 250, 190, 190 } } do
        local paper = deco("Note", Vector3.new(1.3, 1.6, 0.05), note[1], note[2], back + 0.13, Color3.fromRGB(note[3], note[4], note[5]), Enum.Material.SmoothPlastic, nil, 1)
        paper.CFrame *= CFrame.Angles(0, 0, math.rad((i * 37) % 14 - 7))
        paper.CanQuery = false
    end
    local clock = deco("Clock", Vector3.new(0.2, 2.2, 2.2), 6, 9, back, Color3.fromRGB(240, 236, 226), Enum.Material.SmoothPlastic, nil, 1)
    clock.Shape = Enum.PartType.Cylinder
    clock.CFrame *= CFrame.Angles(0, math.rad(90), 0)
    clock.CanQuery = false
    local poster = deco("OldPoster", Vector3.new(4, 5.5, 0.05), 14, 6.5, back + 0.05, Color3.fromRGB(196, 170, 120), Enum.Material.SmoothPlastic, nil, 1)
    poster.CanQuery = false
    local stripe = deco("PosterStripe", Vector3.new(3.2, 1, 0.05), 14, 7.8, back + 0.1, Color3.fromRGB(170, 70, 50), Enum.Material.SmoothPlastic, nil, 1)
    stripe.CanQuery = false
end

local function buildShell(stage, layoutId, style, level, isRundown, fixups)
    shell:ClearAllChildren()
    signLabel = nil
    -- fixups: the office repairs bought at the toolbox (Shared/Onboarding); each one takes
    -- its piece of the run-down look away before the Cleanup level does it all
    fixups = fixups or {}
    condition = HQCatalog.conditionFor(level, fixups)
    local size = HQCatalog.Stages[stage]
    local halfWidth, depth = size.Width / 2, size.Depth
    local walls, floor, roofLook = pick(style, "Walls"), pick(style, "Floor"), pick(style, "Roof")
    local facade = pick(style, "Facade") -- Glass is the default (index 1)
    if condition ~= "Fresh" then
        -- the old house keeps its punched windows until the renovation brings the chosen facade
        for _, option in HQCatalog.Styles.Facade do
            if option.Id == "Windows" then
                facade = option
            end
        end
    end
    local yardLook, accent = pick(style, "Yard"), pick(style, "Accent").Color
    local frontKind = facade.Front or "Glass"
    local sideKind = facade.Side or "Glass"
    local floors = HQLayout.floorsFor(level)
    currentFloors = floors

    local middle = ORIGIN - Vector3.new(0, 0, depth / 2)
    block(shell, "Floor", Vector3.new(size.Width, 0.14, depth), middle + Vector3.new(0, 0.05, 0), floor.Color, floor.Material)

    local inset = 0.5
    local door = HQCatalog.DoorCells * CELL
    local sideZ0, sideZ1 = HQCatalog.SideDoor.Z * CELL, (HQCatalog.SideDoor.Z + HQCatalog.SideDoor.D) * CELL
    wall(-halfWidth, inset, halfWidth, inset, "Solid", walls)
    wall(-halfWidth + inset, 0, -halfWidth + inset, depth, sideKind, walls, nil, facade)
    -- the +X wall has the side door to the garage
    wall(halfWidth - inset, 0, halfWidth - inset, sideZ0, sideKind, walls, nil, facade)
    wall(halfWidth - inset, sideZ0, halfWidth - inset, sideZ1, "Solid", walls, DOOR_HEIGHT)
    wall(halfWidth - inset, sideZ1, halfWidth - inset, depth, sideKind, walls, nil, facade)
    wall(-halfWidth, depth - inset, -door, depth - inset, frontKind, walls, nil, facade)
    wall(door, depth - inset, halfWidth, depth - inset, frontKind, walls, nil, facade)
    wall(-door, depth - inset, door, depth - inset, "Solid", walls, DOOR_HEIGHT)
    buildPartitions(layoutId, HQLayout.bounds(stage), walls)
    -- the broken sign until the first repair (guide), then the company's own sign
    if isRundown == true then
        buildBrokenSign(depth)
    else
        buildSign(depth, accent)
    end
    buildEntrance(depth)
    buildSideDoor(halfWidth, accent)
    buildYard(depth, yardLook)

    roof = Instance.new("Folder")
    roof.Name = "Roof"
    roof.Parent = shell
    if condition == "Rundown" then
        if not fixups.Junk then
            buildJunk(depth)
        end
        if not fixups.Wear then
            buildWear(depth, halfWidth)
        end
        if not fixups.Wreck then
            buildWreck(depth, halfWidth)
        end
    elseif condition == "Unpainted" then
        buildPainting(depth, walls)
    end
    -- with more storeys the atrium goes up through the ceiling; with a roof terrace the stairs
    -- go on up through the roof
    local terrace = HQCatalog.hasTower(level, "RoofTerrace")
    local hole = ceilingHole(1, floors, terrace)
    slab(roof, "Roof", -halfWidth - 0.75, halfWidth + 0.75, -0.75, depth + 0.75, HEIGHT + SLAB / 2, SLAB, roofLook.Color, roofLook.Material, 1.5, hole)
    local lampKind = if condition == "Rundown" then "Bulb" elseif not HQCatalog.hasTower(level, "NewLights") then "Tube" else nil
    ceilingLamps(size, HEIGHT - 0.15, 1.5, if hole then VOID else nil, lampKind)
    brightenInterior(size, hole, condition)
    buildUpperFloors(size, floors, level, walls, floor, roofLook, facade, accent)
    buildAtrium(floors, terrace, accent)
    buildTower(size, floors, level, accent)
    self.setViewFloor(viewFloor)
end

local function accentOf(hq)
    return pick(hq.Style or {}, "Accent").Color
end

local function syncItems(hq, companyName)
    local accent = accentOf(hq)
    local key = accent:ToHex() .. "|" .. (companyName or "")
    if key ~= itemsKey then
        -- the brand colour or the name changed: build every item again
        itemsKey = key
        for id, entry in items do
            entry.Model:Destroy()
            items[id] = nil
        end
    end
    local seen = {}
    for _, item in hq.Items do
        if not HQCatalog.Items[item.Item] then
            continue
        end
        seen[item.Id] = true
        local floor = HQLayout.floorOf(item)
        local itemKey = item.Item .. "," .. item.X .. "," .. item.Z .. "," .. item.R .. "," .. floor
        local current = items[item.Id]
        if not current then
            current = { Model = HQModels.build(item.Item, { Accent = accent, Name = companyName }) }
            current.Model:SetAttribute("ItemId", item.Id)
            items[item.Id] = current
        end
        if current.Key ~= itemKey then
            current.Key = itemKey
            current.Model:SetAttribute("Floor", if HQCatalog.Items[item.Item].Outdoor then 0 else floor)
            current.Model:PivotTo(TRANSFORM * (HQLayout.worldCFrame(item.Item, item.X, item.Z, item.R, floor) + Vector3.new(0, 0.12, 0)))
            current.Model.Parent = itemFolder
            self.setViewFloor(viewFloor, current.Model)
        end
    end
    for id, entry in items do
        if not seen[id] then
            entry.Model:Destroy()
            items[id] = nil
        end
    end
end

local function render()
    local hq, level, company, tiersIn = source()
    if not hq or not level then
        return
    end
    hq.Style = hq.Style or {}
    local stage = HQLayout.stageFor(level)
    local floors = HQLayout.floorsFor(level)
    local isRundown = company ~= nil and company.Rundown == true
    local fixups = hq.Fixups or {}
    local parts = { stage, floors, if level >= 50 then 1 else 0, if level >= 40 then 1 else 0, HQCatalog.towerCount(level), hq.Layout, if isRundown then 1 else 0 }
    for _, key in HQCatalog.StyleOrder do
        table.insert(parts, hq.Style[key] or 1)
    end
    for _, id in { "Junk", "Wreck", "Wear", "Grime" } do
        table.insert(parts, if fixups[id] then id else "-")
    end
    local key = table.concat(parts, ",")
    if key ~= shellKey then
        shellKey = key
        buildShell(stage, hq.Layout, hq.Style, level, isRundown, fixups)
        place(shell)
    end
    syncItems(hq, company and company.Name or "")
    -- The outside grows with the level and the building upgrades.
    local tiers = tiersIn or {}
    local accent = accentOf(hq)
    local exteriorParts = { level, stage, floors, company and company.Name or "", accent:ToHex() }
    for _, id in HQExterior.UpgradeIds do
        table.insert(exteriorParts, tiers[id] or 0)
    end
    local newExteriorKey = table.concat(exteriorParts, ",")
    if newExteriorKey ~= exteriorKey then
        exteriorKey = newExteriorKey
        local size = HQCatalog.Stages[stage]
        local ok, result = pcall(HQExterior.build, {
            Ground = exteriorGround,
            Roof = exteriorRoof,
            Width = size.Width,
            Depth = size.Depth,
            Floors = floors,
            RoofY = HQCatalog.floorY(floors) + (if floors == 1 then HEIGHT else STOREY) + SLAB,
            -- roof pieces over the terrace go on top of the pergola
            Canopy = if HQCatalog.hasTower(level, "RoofTerrace") and HQCatalog.hasTower(level, "Pergola")
                then { From = size.Depth * PERGOLA_FROM, Lift = PERGOLA_HEIGHT + 0.4 }
                else nil,
            Level = level,
            Tiers = tiers,
            Name = company and company.Name or "",
            Brand = accent,
            Obstacles = { shell },
            Transform = TRANSFORM,
        })
        if ok then
            animatedParts = result or {}
        else
            animatedParts = {}
            warn("[HQRenderer] exterior: " .. tostring(result))
        end
        place(exteriorGround)
        place(exteriorRoof)
        self.setViewFloor(viewFloor)
    end
    if signLabel and company then
        signLabel.Text = string.upper(company.Name)
    end
    if roofSignLabel and company then
        roofSignLabel.Text = string.upper(company.Name)
    end
    if not (near and lightsOn) then
        applyDetail() -- what was just built came with its lights on
    end
end

local function showPart(part, visible)
    if part:IsA("BasePart") then
        part.Transparency = if visible then (part:GetAttribute("BaseTransparency") or 0) else 1
        if part:GetAttribute("BaseCollide") == nil then
            part:SetAttribute("BaseCollide", part.CanCollide)
        end
        part.CanCollide = visible and part:GetAttribute("BaseCollide") and part.Name ~= "Lamp" and part.Name ~= "RoofSign"
        part.CanQuery = visible and part.Name ~= "StairRamp"
    elseif part:IsA("Light") then
        part.Enabled = visible and lightsOn
    elseif part:IsA("ParticleEmitter") or part:IsA("Beam") then
        part.Enabled = visible and near
    elseif part:IsA("SurfaceGui") or part:IsA("ProximityPrompt") then
        part.Enabled = visible
    end
end

local function showModel(model, visible)
    for _, part in model:GetDescendants() do
        showPart(part, visible)
    end
end

-- Build mode looks at one storey: nil shows everything. With `onlyModel` just that item.
function self.setViewFloor(floor, onlyModel)
    viewFloor = floor
    local function itemVisible(model)
        local itemFloor = model:GetAttribute("Floor") or 1
        return floor == nil or itemFloor <= floor
    end
    if onlyModel then
        showModel(onlyModel, itemVisible(onlyModel))
        return
    end
    if roof then
        for _, part in roof:GetDescendants() do
            local holder = if part:IsA("BasePart") then part else part:FindFirstAncestorWhichIsA("BasePart")
            local storey = holder and holder:GetAttribute("Storey") or 1
            showPart(part, floor == nil or storey <= floor)
        end
    end
    if exteriorRoof then
        for _, part in exteriorRoof:GetDescendants() do
            showPart(part, floor == nil or currentFloors + 0.5 <= floor)
        end
    end
    for _, entry in items do
        showModel(entry.Model, itemVisible(entry.Model))
    end
end

-- Old call: build mode used to hide the whole roof.
function self.setRoofVisible(visible)
    self.setViewFloor(if visible then nil else 1)
end

function self.floors()
    return currentFloors
end

-- Lights, particles and beams outside what setViewFloor handles (the walls, the yard).
local function effectsOutsideViews(folder, skip)
    for _, thing in folder:GetDescendants() do
        if skip and thing:IsDescendantOf(skip) then
            continue
        end
        if thing:IsA("Light") then
            thing.Enabled = lightsOn
        elseif thing:IsA("ParticleEmitter") or thing:IsA("Beam") then
            thing.Enabled = near
        end
    end
end

-- Puts the whole office into the current detail level (after setDetail or a rebuild).
applyDetail = function()
    if not root then
        return
    end
    if itemFolder then
        -- out of the world = not drawn at all; syncItems keeps working on the folder
        itemFolder.Parent = if near then root else nil
    end
    -- setViewFloor puts the storeys' lights, particles and beams into the right state
    self.setViewFloor(viewFloor)
    if shell then
        effectsOutsideViews(shell, roof)
    end
    if exteriorGround then
        effectsOutsideViews(exteriorGround)
    end
end

-- Where the office stands (the middle of its lot), for the distance checks.
function self.center()
    return (TRANSFORM * CFrame.new(ORIGIN)).Position
end

-- isNear: furniture, particles and animation on. withLights: its lamps shine (HQRenderer
-- keeps them to the offices close by, on a phone only the nearest). Cheap to call again
-- with the same values.
function self.setDetail(isNear, withLights)
    withLights = isNear and withLights
    if isNear == near and withLights == lightsOn then
        return
    end
    near, lightsOn = isNear, withLights
    applyDetail()
end

function self.getModel(id)
    return items[id] and items[id].Model
end

self.render = function()
    local ok, err = pcall(render)
    if not ok then
        warn("[HQRenderer] " .. tostring(err))
    end
end

function self.destroy()
    if root then
        root:Destroy()
    end
end

function self.start(name)
    root = Instance.new("Folder")
    root.Name = name or "LocalHQ"
    shell = Instance.new("Folder")
    shell.Name = "Shell"
    shell.Parent = root
    itemFolder = Instance.new("Folder")
    itemFolder.Name = "Items"
    itemFolder.Parent = root
    exteriorGround = Instance.new("Folder")
    exteriorGround.Name = "Exterior"
    exteriorGround.Parent = root
    exteriorRoof = Instance.new("Folder")
    exteriorRoof.Name = "ExteriorRoof"
    exteriorRoof.Parent = root
    root.Parent = Workspace
    task.spawn(function()
        while root.Parent do
            if near then
                pcall(HQExterior.animate, animatedParts, os.clock())
            end
            task.wait(1 / 20)
        end
    end)
end

return self
end

return HQRenderer
