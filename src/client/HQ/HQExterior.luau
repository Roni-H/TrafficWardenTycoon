--!nonstrict
--[[
    HQExterior - the outside of the office grows with the player:

      Features   one new thing every level (2..50): a mailbox, flags, trees, neon trim,
                 a satellite dish, searchlights ... (texts hq.ext.<Id>). Shown in the
                 Upgrades menu as "Level n adds ...".
      Upgrades   the building upgrades (Config.Upgrades Group "Building") add their own
                 pieces, more with every tier: neon signage, staff parking, garden, solar
                 roof, security, fountain, rooftop billboard, golden statue.

    HQRenderer calls HQExterior.build(ground, roof, info) when level, stage, floors or a
    building upgrade changes. Everything is local and decorative (no collisions on the small
    things). Coordinates: x along the street from the office's centre line, z from the back
    wall towards the street (like HQCatalog), y up from the office floor. Ground pieces avoid
    the parking lot on the +x side (garage bays) and the doorway.

    Nothing may stand inside anything else: each piece is built where it wants to be and then
    slides to the nearest free spot if the office or an earlier piece is already there (see
    "Placement without overlaps"). Which spots are taken depends on the level, the stage and
    the upgrades, so this is checked on every build instead of hand-tuning every position.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local HQCatalog = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HQCatalog"))
local HQLayout = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("HQLayout"))
local Secrets = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Secrets"))

local ORIGIN = HQCatalog.Origin
local HEIGHT = HQCatalog.WallHeight
local RGB, V = Color3.fromRGB, Vector3.new
local M = Enum.Material
-- The level pieces stay in a strip in front of the building (up to 14 studs deep) that ends
-- before the front yard (HQCatalog.Yard), which is the player's to decorate.
local SIDEWALK_EDGE = HQCatalog.Yard.MinZ * HQCatalog.CellSize
local LOT_LEFT = 52 -- how far the left yard reaches from the centre line

local GOLD, DARK, METAL, WHITE = RGB(236, 186, 60), RGB(34, 36, 42), RGB(160, 166, 176), RGB(240, 242, 246)
local LEAF, LEAF2, TRUNK = RGB(70, 160, 70), RGB(50, 130, 60), RGB(110, 76, 48)

local HQExterior = {}

-- Storeys of the building (max 3, Shared/HQLayout).
function HQExterior.floorsFor(level)
    return HQLayout.floorsFor(level)
end

-- Building helpers --------------------------------------------------------------------

local ctx -- the build in progress: { Ground, Roof, W, D, HalfW, Front, LeftW, RoofY, Level, Tiers, Name }

local function world(x, y, z)
    return ORIGIN + (ctx and ctx.Offset or Vector3.zero) + V(x, y, -z)
end

local function part(name, size, x, y, z, color, material, props)
    -- the front of the roof is a terrace under a pergola (HQRendererCore): roof pieces meant
    -- for that part stand on top of the pergola instead
    local canopy = ctx.Canopy
    if canopy and props and props.Parent == ctx.Roof and y >= ctx.RoofY - 0.5 and z >= canopy.From then
        y += canopy.Lift
    end
    local p = Instance.new("Part")
    p.Name = name
    p.Size = size
    p.CFrame = CFrame.new(world(x, y, z))
    p.Color = color
    p.Material = material or M.SmoothPlastic
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = size.Magnitude > 3
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    for key, value in props or {} do
        p[key] = value
    end
    p:SetAttribute("BaseTransparency", p.Transparency)
    p.Parent = (props and props.Parent) or ctx.Ground
    return p
end

local function roofPart(name, size, x, y, z, color, material, props)
    props = props or {}
    props.Parent = ctx.Roof
    return part(name, size, x, ctx.RoofY + y, z, color, material, props)
end

-- vertical cylinder standing on y0
local function post(name, height, width, x, y0, z, color, material, parent)
    local p = part(name, V(height, width, width), x, y0 + height / 2, z, color, material, { Shape = Enum.PartType.Cylinder, Parent = parent })
    p.CFrame = CFrame.new(p.Position) * CFrame.Angles(0, 0, math.rad(90))
    return p
end

local function ball(name, d, x, y, z, color, material, parent)
    return part(name, V(d, d, d), x, y, z, color, material, { Shape = Enum.PartType.Ball, Parent = parent })
end

local function light(parent, color, range, brightness)
    local l = Instance.new("PointLight")
    l.Color = color
    l.Range = range or 12
    l.Brightness = brightness or 1.5
    l.Shadows = false
    l.Parent = parent
    return l
end

local function lamp(x, z, height, color, gold)
    height = height or 9
    post("LampPost", height, 0.35, x, 0, z, if gold then GOLD else DARK, if gold then M.Metal else M.Metal)
    local head = ball("LampHead", 1.2, x, height + 0.4, z, color or RGB(255, 236, 190), M.Neon)
    light(head, color or RGB(255, 226, 170), 18, 1.6)
    return head
end

local function tree(x, z, scale, palm)
    scale = scale or 1
    post("Trunk", 5 * scale, 0.7 * scale, x, 0, z, TRUNK, M.Wood)
    if palm then
        for i = 0, 4 do
            local angle = math.rad(i * 72)
            local frond = part("Frond", V(0.3, 0.3, 4.5 * scale), x + math.cos(angle) * 1.8 * scale, 5.2 * scale, z + math.sin(angle) * 1.8 * scale, LEAF, M.Grass)
            frond.CFrame = CFrame.lookAt(frond.Position, world(x, 5.6 * scale, z)) * CFrame.Angles(math.rad(-20), 0, 0)
        end
        return
    end
    ball("Leaves", 5 * scale, x, 6 * scale, z, LEAF, M.Grass)
    ball("Leaves", 3.6 * scale, x + 0.9 * scale, 7.6 * scale, z - 0.5 * scale, LEAF2, M.Grass)
end

local function planter(x, z, w, d, flowers)
    part("Planter", V(w, 1.2, d), x, 0.6, z, RGB(120, 124, 132), M.Concrete)
    part("Soil", V(w - 0.4, 0.2, d - 0.4), x, 1.15, z, RGB(80, 56, 40), M.Ground)
    local count = math.max(1, math.floor(w / 1.6))
    for i = 1, count do
        local fx = x - w / 2 + (i - 0.5) * w / count
        ball("Bush", 1.2, fx, 1.7, z, LEAF, M.Grass)
        if flowers then
            ball("Flower", 0.5, fx + 0.2, 2.25, z - 0.2, flowers[(i - 1) % #flowers + 1], M.Neon)
        end
    end
end

local function flag(x, z, color, height)
    height = height or 12
    post("FlagPole", height, 0.25, x, 0, z, WHITE, M.Metal)
    ball("FlagTop", 0.5, x, height + 0.2, z, GOLD, M.Metal)
    local cloth = part("Flag", V(3.2, 2, 0.08), x + 1.7, height - 1.3, z, color, M.Fabric)
    cloth:SetAttribute("Wave", true)
    return cloth
end

local function bench(x, z)
    part("BenchSeat", V(1.6, 0.25, 5), x, 1.6, z, RGB(150, 104, 66), M.WoodPlanks)
    part("BenchBack", V(0.25, 1.4, 5), x - 0.7, 2.4, z, RGB(150, 104, 66), M.WoodPlanks)
    for _, dz in { -2, 2 } do
        part("BenchLeg", V(1.4, 1.5, 0.3), x, 0.75, z + dz, DARK, M.Metal)
    end
end

-- Left-yard spot: column 0..1 from the wall to the lot's edge, row 0..1 along the depth.
-- Returns nil when the yard is too narrow.
local function yard(column, row, need)
    if ctx.LeftW < (need or 4) then
        return nil
    end
    local x = -ctx.HalfW - 2 - column * (ctx.LeftW - 4)
    local z = 3 + row * (ctx.D - 6)
    return x, z
end

-- Front-strip spot: side -1 / 1 (left / right of the door), 0..1 from door to corner,
-- band 0 (against the wall) .. 1 (by the street).
local function front(side, along, band)
    local x = side * (8.5 + along * math.max(ctx.HalfW - 10, 1))
    local z = ctx.D + 1.2 + band * math.max(ctx.Front - 2.4, 0)
    return x, z
end

-- Placement without overlaps -----------------------------------------------------------
--[[
    After a feature is built its new parts are split into clusters: parts that touch (one
    lamp, one flag, one bollard, a bench). A cluster that goes into something already standing
    (the office shell, an earlier cluster) moves to the nearest free spot inside the plot, or is
    left out when there is none. Pieces on a wall only slide along that wall. Flat pieces (mats,
    carpets, a lawn) never block anything: they are lifted just above the flat piece under them,
    so two of them never z-fight.
]]

local EPS = 0.12 -- deeper than this counts as overlapping (touching is fine)
local TOUCH = 0.6 -- parts closer than this belong to the same cluster
local FLAT = 0.25 -- thinner than this and lying on the ground = flat piece (mats yes, uplights no)
local SEARCH = 12 -- how far (studs) a cluster may move to find a free spot

local claims -- { { Min, Max, Flat } } in world space, before HQRenderer places the build
local region -- { Min, Max } where ground pieces may stand

-- every candidate move within SEARCH studs, nearest first (moves along x win ties)
local MOVES = {}
for dx = -SEARCH, SEARCH do
    for dz = -SEARCH, SEARCH do
        if dx * dx + dz * dz <= SEARCH * SEARCH and (dx ~= 0 or dz ~= 0) then
            table.insert(MOVES, V(dx, 0, dz))
        end
    end
end
table.sort(MOVES, function(a, b)
    local la, lb = a.Magnitude, b.Magnitude
    if la ~= lb then
        return la < lb
    end
    return math.abs(a.Z) < math.abs(b.Z)
end)
local WALL_MOVES_X, WALL_MOVES_Z = {}, {}
for d = 0.5, SEARCH, 0.5 do
    table.insert(WALL_MOVES_X, V(d, 0, 0))
    table.insert(WALL_MOVES_X, V(-d, 0, 0))
    table.insert(WALL_MOVES_Z, V(0, 0, d))
    table.insert(WALL_MOVES_Z, V(0, 0, -d))
end

local function boxOf(p, cf)
    cf = cf or p.CFrame
    local half = p.Size / 2
    if p:IsA("Part") and p.Shape == Enum.PartType.Ball then
        half = Vector3.one * math.min(p.Size.X, p.Size.Y, p.Size.Z) / 2
    end
    local x, y, z = cf.XVector, cf.YVector, cf.ZVector
    local extent = V(
        math.abs(x.X) * half.X + math.abs(y.X) * half.Y + math.abs(z.X) * half.Z,
        math.abs(x.Y) * half.X + math.abs(y.Y) * half.Y + math.abs(z.Y) * half.Z,
        math.abs(x.Z) * half.X + math.abs(y.Z) * half.Y + math.abs(z.Z) * half.Z
    )
    return cf.Position - extent, cf.Position + extent
end

local function intersects(aMin, aMax, bMin, bMax, eps)
    return aMin.X < bMax.X - eps and aMax.X > bMin.X + eps
        and aMin.Y < bMax.Y - eps and aMax.Y > bMin.Y + eps
        and aMin.Z < bMax.Z - eps and aMax.Z > bMin.Z + eps
end

local function visible(p)
    return p.Transparency < 0.95
end

-- Splits parts into touching groups: { { Parts, Boxes = { {Min, Max} }, Min, Max } }
local function clustersOf(parts)
    local boxes = {}
    for i, p in parts do
        local mn, mx = boxOf(p)
        boxes[i] = { mn, mx }
    end
    local parent = {}
    for i = 1, #parts do
        parent[i] = i
    end
    local function root(i)
        while parent[i] ~= i do
            parent[i] = parent[parent[i]]
            i = parent[i]
        end
        return i
    end
    for i = 1, #parts do
        for j = i + 1, #parts do
            if intersects(boxes[i][1], boxes[i][2], boxes[j][1], boxes[j][2], -TOUCH) then
                parent[root(i)] = root(j)
            end
        end
    end
    local byRoot, list = {}, {}
    for i, p in parts do
        local r = root(i)
        local c = byRoot[r]
        if not c then
            c = { Parts = {}, Boxes = {}, Min = boxes[i][1], Max = boxes[i][2] }
            byRoot[r] = c
            table.insert(list, c)
        end
        table.insert(c.Parts, p)
        if visible(p) then
            table.insert(c.Boxes, boxes[i])
        end
        c.Min = c.Min:Min(boxes[i][1])
        c.Max = c.Max:Max(boxes[i][2])
    end
    return list
end

local function floorY()
    return world(0, 0, 0).Y
end

local function isFlat(c)
    return c.Max.Y - c.Min.Y <= FLAT and c.Min.Y < floorY() + 0.3
end

local function addClaim(mn, mx, flat)
    table.insert(claims, { Min = mn, Max = mx, Flat = flat })
end

local function blocked(c, move)
    for _, b in c.Boxes do
        local mn, mx = b[1] + move, b[2] + move
        for _, claim in claims do
            if not claim.Flat and intersects(mn, mx, claim.Min, claim.Max, EPS) then
                return true
            end
        end
    end
    return false
end

local function inRegion(c, move)
    local mn, mx = c.Min + move, c.Max + move
    return mn.X >= region.Min.X - EPS and mx.X <= region.Max.X + EPS and mn.Z >= region.Min.Z - EPS and mx.Z <= region.Max.Z + EPS
end

local function shift(c, move)
    if move == Vector3.zero then
        return
    end
    for _, p in c.Parts do
        p.CFrame = p.CFrame + move
    end
    for _, b in c.Boxes do
        b[1] += move
        b[2] += move
    end
    c.Min += move
    c.Max += move
end

-- Pieces fixed to the office's front or side wall slide along it, never away from it.
local function wallMoves(c)
    if c.Min.Y < floorY() + 1.5 then
        return nil
    end
    local front = world(0, 0, ctx.D).Z
    if math.abs(c.Max.Z - front) < 2.5 or math.abs(c.Min.Z - front) < 2.5 then
        return WALL_MOVES_X
    end
    local left, right = world(-ctx.HalfW, 0, 0).X, world(ctx.HalfW, 0, 0).X
    if math.abs(c.Max.X - left) < 2.5 or math.abs(c.Min.X - right) < 2.5 then
        return WALL_MOVES_Z
    end
    return nil
end

-- Lifts a flat cluster above every flat piece it lies on (several passes: lifting can reach
-- the next one).
local function liftOntoFlats(c)
    for _ = 1, 6 do
        local lift = 0
        for _, claim in claims do
            if claim.Flat and c.Min.Y < claim.Max.Y - 0.005 and c.Max.Y > claim.Min.Y
                and c.Min.X < claim.Max.X - EPS and c.Max.X > claim.Min.X + EPS
                and c.Min.Z < claim.Max.Z - EPS and c.Max.Z > claim.Min.Z + EPS then
                lift = math.max(lift, claim.Max.Y + 0.02 - c.Min.Y)
            end
        end
        if lift <= 0 then
            return
        end
        shift(c, V(0, lift, 0))
    end
end

local function settleFlat(c)
    local home = c.Min
    liftOntoFlats(c)
    -- lifted onto a mat it may reach into something solid (a low trim): find a spot where it
    -- lies flat without touching anything solid
    if blocked(c, Vector3.zero) then
        local placed = false
        for _, candidate in MOVES do
            shift(c, home + candidate - c.Min)
            liftOntoFlats(c)
            if inRegion(c, Vector3.zero) and not blocked(c, Vector3.zero) then
                placed = true
                break
            end
        end
        if not placed then
            for _, p in c.Parts do
                p:Destroy()
            end
            return
        end
    end
    addClaim(c.Min, c.Max, true)
end

local function settle(parts)
    for _, c in clustersOf(parts) do
        if #c.Boxes == 0 then
            continue -- invisible helpers (light sources) stay where they are
        end
        if isFlat(c) then
            settleFlat(c)
            continue
        end
        local move = if blocked(c, Vector3.zero) then nil else Vector3.zero
        if not move then
            for _, candidate in wallMoves(c) or MOVES do
                if inRegion(c, candidate) and not blocked(c, candidate) then
                    move = candidate
                    break
                end
            end
        end
        if move then
            shift(c, move)
            for _, b in c.Boxes do
                addClaim(b[1], b[2], false)
            end
        else
            for _, p in c.Parts do
                p:Destroy()
            end
        end
    end
end

-- Runs one feature builder and settles the parts it made.
local function buildSettled(fn, ...)
    local before = {}
    for _, folder in { ctx.Ground, ctx.Roof } do
        for _, child in folder:GetChildren() do
            before[child] = true
        end
    end
    local ok, err = pcall(fn, ...)
    local made = {}
    for _, folder in { ctx.Ground, ctx.Roof } do
        for _, child in folder:GetChildren() do
            if not before[child] and child:IsA("BasePart") then
                table.insert(made, child)
            end
        end
    end
    settle(made)
    return ok, err
end

-- The office shell (walls, canopy, roof units) is there first; nothing may go into it.
local function claimObstacles(folders, transform)
    local back = if transform then transform:Inverse() else CFrame.identity
    for _, folder in folders or {} do
        for _, p in folder:GetDescendants() do
            if p:IsA("BasePart") and visible(p) then
                local mn, mx = boxOf(p, back * p.CFrame)
                local flat = mx.Y - mn.Y <= FLAT and mn.Y < floorY() + 0.3
                addClaim(mn, mx, flat)
            end
        end
    end
end

-- Level features -----------------------------------------------------------------------
-- Trim and screen pieces only set flags; they are built once after the list (newest wins).

local BUILD = {}

BUILD.Mailbox = function()
    local x, z = front(1, 0, 0.35)
    post("MailPost", 2.6, 0.25, x, 0, z, DARK, M.Metal)
    part("Mailbox", V(1.1, 1, 1.6), x, 3, z, RGB(40, 90, 200), M.Metal)
end
BUILD.WelcomeMat = function()
    part("WelcomeMat", V(6, 0.06, 2.4), 0, 0.2, ctx.D + 1.4, RGB(200, 50, 50), M.Fabric)
end
BUILD.DoorPlants = function()
    for _, side in { -1, 1 } do
        post("Pot", 1.6, 1.4, side * 7.5, 0, ctx.D + 1.4, RGB(70, 72, 80), M.Concrete)
        ball("Plant", 1.8, side * 7.5, 2.4, ctx.D + 1.4, LEAF, M.Grass)
    end
end
BUILD.Bench = function()
    local x, z = yard(0.1, 0.8)
    if x then
        bench(x, z)
    end
end
BUILD.BikeRack = function()
    local x, z = yard(0.1, 0.6)
    if x then
        for i = 0, 3 do
            local hoop = part("BikeHoop", V(0.2, 2, 2), x, 1, z - 2 + i * 1.3, METAL, M.Metal, { Shape = Enum.PartType.Cylinder })
            hoop.CFrame = CFrame.new(hoop.Position)
        end
        part("BikeRail", V(0.2, 0.2, 5), x, 0.2, z, METAL, M.Metal)
    end
end
BUILD.WallLamps = function()
    for _, side in { -1, 1 } do
        local l = part("WallLamp", V(0.8, 1.2, 0.6), side * 5.2, 7.6, ctx.D + 0.6, RGB(255, 230, 170), M.Neon)
        light(l, RGB(255, 220, 160), 12, 1.4)
    end
end
BUILD.Awning = function()
    ctx.AwningColor = RGB(40, 110, 220)
end
BUILD.FlowerBedLeft = function()
    local x, z = front(-1, 0.45, 0)
    planter(x, z, 6, 1.6, { RGB(255, 90, 120), RGB(255, 220, 80) })
end
BUILD.FlowerBedRight = function()
    local x, z = front(1, 0.45, 0)
    planter(x, z, 6, 1.6, { RGB(160, 110, 255), RGB(255, 255, 255) })
end
BUILD.Bollards = function()
    for _, side in { -1, 1 } do
        for i = 0, 2 do
            local x, z = front(side, i / 3, 1)
            post("Bollard", 1.6, 0.6, x, 0, z, DARK, M.Metal)
            part("BollardStripe", V(0.65, 0.15, 0.65), x, 1.3, z, RGB(255, 200, 40), M.Neon)
        end
    end
end
BUILD.Flagpole = function()
    local x, z = front(-1, 1, 0.75)
    flag(x, z, ctx.Brand or RGB(52, 120, 246), 13)
end
BUILD.Bushes = function()
    if ctx.LeftW >= 4 then
        local count = math.floor(ctx.D / 7)
        for i = 0, count - 1 do
            ball("Bush", 2.2, -ctx.HalfW - 1.4, 1, 4 + i * 7, if i % 2 == 0 then LEAF else LEAF2, M.Grass)
        end
    end
end
BUILD.SecondFlag = function()
    local x, z = front(1, 1, 0.75)
    flag(x, z, RGB(255, 196, 61), 13)
end
BUILD.RoofNeon = function()
    ctx.Trim = { Color = RGB(80, 160, 255) }
end
BUILD.Bins = function()
    local x, z = yard(0.1, 0.42)
    if x then
        for i, color in { RGB(40, 140, 60), RGB(40, 90, 200), RGB(220, 180, 40) } do
            part("Bin", V(1.4, 2.2, 1.4), x, 1.1, z - 2 + i * 1.6, color)
        end
    end
end
BUILD.DoorCamera = function()
    local camera = part("DoorCamera", V(0.6, 0.6, 1.2), 4, 11, ctx.D + 0.8, WHITE)
    ball("CameraLens", 0.3, 4, 11, ctx.D + 1.45, RGB(255, 40, 40), M.Neon)
    camera.Name = "DoorCamera"
end
BUILD.LampPosts = function()
    local x, z = yard(0.9, 0.25)
    if x then
        lamp(x, z)
        local x2, z2 = yard(0.9, 0.75)
        lamp(x2, z2)
    end
end
BUILD.Tree = function()
    local x, z = yard(0.55, 0.15, 6)
    if x then
        tree(x, z, 1)
    end
end
BUILD.RedCarpet = function()
    part("RedCarpet", V(4, 0.05, ctx.Front - 0.6), 0, 0.17, ctx.D + ctx.Front / 2, RGB(190, 20, 40), M.Fabric)
    for _, side in { -1, 1 } do
        part("CarpetTrim", V(0.2, 0.06, ctx.Front - 0.6), side * 2.1, 0.18, ctx.D + ctx.Front / 2, GOLD, M.Metal)
    end
end
BUILD.WindowBoxes = function()
    for _, side in { -1, 1 } do
        for i = 0, 1 do
            local x = side * (9 + i * math.max(ctx.HalfW - 12, 2) * 0.8)
            part("WindowBox", V(4, 0.8, 0.8), x, 3, ctx.D + 0.8, RGB(150, 104, 66), M.WoodPlanks)
            for f = -1, 1 do
                ball("WindowFlower", 0.6, x + f * 1.2, 3.6, ctx.D + 0.8, if f == 0 then RGB(255, 80, 120) else RGB(255, 210, 60), M.Neon)
            end
        end
    end
end
BUILD.SecondTree = function()
    local x, z = yard(0.55, 0.95, 6)
    if x then
        tree(x, z, 1.15)
    end
end
BUILD.Vending = function()
    local x, z = yard(0.1, 0.25)
    if x then
        local box = part("Vending", V(2, 5, 2.6), x, 2.5, z, RGB(200, 40, 40))
        local glass = part("VendingGlass", V(0.1, 3, 2), x - 1.05, 3, z, RGB(120, 220, 255), M.Neon)
        glass.Transparency = 0.2
        light(box, RGB(140, 220, 255), 8, 1)
    end
end
BUILD.PicnicTable = function()
    local x, z = yard(0.5, 0.35, 7)
    if x then
        part("TableTop", V(3, 0.25, 5), x, 2.6, z, RGB(150, 104, 66), M.WoodPlanks)
        for _, dx in { -2, 2 } do
            part("TableBench", V(1, 0.2, 5), x + dx, 1.5, z, RGB(130, 90, 56), M.WoodPlanks)
        end
        part("TableLeg", V(0.4, 2.5, 0.4), x, 1.25, z, DARK, M.Metal)
        post("Umbrella", 6, 0.2, x, 2.6, z, WHITE, M.Metal)
        local top = part("UmbrellaTop", V(0.3, 6, 6), x, 8.6, z, RGB(255, 120, 60), M.Fabric, { Shape = Enum.PartType.Cylinder })
        top.CFrame = CFrame.new(top.Position) * CFrame.Angles(0, 0, math.rad(90))
    end
end
BUILD.NeonCyan = function()
    ctx.Trim = { Color = RGB(0, 230, 255), Sides = true }
end
BUILD.SatelliteDish = function()
    local dish = roofPart("Dish", V(0.4, 5, 5), ctx.HalfW * 0.55, 3.2, ctx.D * 0.7, WHITE, M.Metal, { Shape = Enum.PartType.Cylinder })
    dish.CFrame = CFrame.new(dish.Position) * CFrame.Angles(0, math.rad(30), math.rad(60))
    roofPart("DishMount", V(0.6, 2.4, 0.6), ctx.HalfW * 0.55, 1.2, ctx.D * 0.7, METAL, M.Metal)
end
BUILD.ThirdFlag = function()
    local x, z = yard(0.9, 0.95)
    if x then
        flag(x, z, RGB(46, 160, 90), 15)
    end
end
BUILD.Hedge = function()
    if ctx.LeftW >= 6 then
        part("Hedge", V(2.2, 2.4, ctx.D - 4), -ctx.HalfW - ctx.LeftW + 1.5, 1.2, ctx.D / 2, LEAF2, M.Grass)
    end
end
BUILD.Uplights = function()
    for _, side in { -1, 1 } do
        for i = 0, 2 do
            local x = side * (8 + i * math.max(ctx.HalfW - 9, 1) / 2)
            local spot = part("Uplight", V(0.8, 0.3, 0.8), x, 0.3, ctx.D + 0.9, RGB(255, 240, 210), M.Neon)
            local l = Instance.new("SpotLight")
            l.Face = Enum.NormalId.Top
            l.Angle = 35
            l.Range = 20
            l.Brightness = 3
            l.Color = RGB(255, 230, 190)
            l.Parent = spot
        end
    end
end
BUILD.Palms = function()
    for _, side in { -1, 1 } do
        local x, z = front(side, 0.85, 0.5)
        tree(x, z, 1.3, true)
    end
end
BUILD.MarbleSteps = function()
    part("Step", V(10, 0.2, 2), 0, 0.12, ctx.D + 1.6, RGB(236, 232, 224), M.Marble)
end
BUILD.GoldDoor = function()
    for _, side in { -1, 1 } do
        part("GoldDoorFrame", V(0.5, 10.4, 0.4), side * 4.25, 5.2, ctx.D + 0.1, GOLD, M.Metal, { Reflectance = 0.2 })
    end
    part("GoldDoorFrame", V(9, 0.5, 0.4), 0, 10.2, ctx.D + 0.1, GOLD, M.Metal, { Reflectance = 0.2 })
end
BUILD.Sculpture = function()
    local x, z = front(-1, 0.2, 0.6)
    post("Plinth", 1.4, 2.2, x, 0, z, RGB(220, 220, 226), M.Marble)
    for i = 0, 2 do
        local ring = part("Sculpture", V(0.3, 2.4 - i * 0.5, 2.4 - i * 0.5), x, 2.8 + i * 0.6, z, RGB(220, 60, 60):Lerp(GOLD, i / 2), M.Metal, { Shape = Enum.PartType.Cylinder })
        ring.CFrame = CFrame.new(ring.Position) * CFrame.Angles(math.rad(30 * i), math.rad(40 * i), 0)
        ring:SetAttribute("Spin", 0.4 + i * 0.3)
    end
end
BUILD.MoreLamps = function()
    for _, side in { -1, 1 } do
        local x, z = front(side, 0.65, 1)
        lamp(x, z, 8, nil, ctx.Level >= 45)
    end
end
BUILD.RoofGarden = function()
    if ctx.Floors >= 2 then
        for i = 0, 2 do
            local x = -ctx.HalfW * 0.6 + i * ctx.HalfW * 0.3
            roofPart("RoofPlanter", V(4, 1, 4), x, 0.5, ctx.D * 0.25, RGB(120, 124, 132), M.Concrete)
            ball("RoofBush", 3, x, ctx.RoofY + 1.8, ctx.D * 0.25, LEAF, M.Grass, ctx.Roof)
        end
    end
end
BUILD.FamePlaque = function()
    local plaque = part("FamePlaque", V(3, 2, 0.2), -6, 5.5, ctx.D + 0.6, GOLD, M.Metal, { Reflectance = 0.15 })
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Back
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 40
    gui.Parent = plaque
    local text = Instance.new("TextLabel")
    text.BackgroundTransparency = 1
    text.Size = UDim2.fromScale(1, 1)
    text.Font = Enum.Font.GothamBlack
    text.TextScaled = true
    text.Text = "\u{1F3C6} HALL OF FAME"
    text.TextColor3 = RGB(60, 40, 0)
    text.Parent = gui
end
BUILD.WaterWall = function()
    local x, z = front(1, 0.2, 0.6)
    part("WaterWallFrame", V(4, 5, 0.6), x, 2.5, z, RGB(60, 64, 72), M.Slate)
    local water = part("WaterWall", V(3.4, 4.4, 0.1), x, 2.6, z - 0.35, RGB(120, 200, 255), M.Glass)
    water.Transparency = 0.35
    light(water, RGB(120, 200, 255), 10, 1.5)
end
BUILD.GoldCanopy = function()
    ctx.GoldCanopy = true
end
BUILD.Banners = function()
    for _, side in { -1, 1 } do
        local banner = part("Banner", V(2.6, 7, 0.1), side * (ctx.HalfW - 2), 7, ctx.D + 0.7, ctx.Brand or RGB(52, 120, 246), M.Fabric)
        part("BannerRod", V(3.2, 0.2, 0.2), side * (ctx.HalfW - 2), 10.6, ctx.D + 0.7, GOLD, M.Metal)
        banner.Name = "Banner"
    end
end
BUILD.NeonPurple = function()
    ctx.Trim = { Color = RGB(190, 80, 255), Sides = true, Double = true }
end
BUILD.LedScreen = function()
    ctx.Screen = true
end
BUILD.VipRope = function()
    for i, side in { -1, 1 } do
        for k = 0, 1 do
            local z = ctx.D + 2.5 + k * math.max(ctx.Front - 4, 1)
            post("RopePost", 2.4, 0.3, side * 3, 0, z, GOLD, M.Metal)
            ball("RopeTop", 0.5, side * 3, 2.6, z, GOLD, M.Metal)
        end
        part("Rope", V(0.25, 0.25, math.max(ctx.Front - 4, 1)), side * 3, 2, ctx.D + 2.5 + math.max(ctx.Front - 4, 1) / 2, RGB(190, 20, 40), M.Fabric)
        local _ = i
    end
end
BUILD.FlagRow = function()
    local colors = { RGB(220, 50, 50), RGB(255, 196, 61), RGB(46, 160, 90), RGB(52, 120, 246), RGB(160, 90, 220) }
    for i, color in colors do
        local x, z = yard(0.95, (i - 1) / 4 * 0.8 + 0.1)
        if x then
            flag(x - 1, z, color, 11)
        end
    end
end
BUILD.Searchlights = function()
    for _, side in { -1, 1 } do
        local base = roofPart("Searchlight", V(2, 1.6, 2), side * ctx.HalfW * 0.7, 0.8, ctx.D * 0.85, DARK, M.Metal)
        local a0 = Instance.new("Attachment")
        a0.Position = V(0, 0.8, 0)
        a0.Parent = base
        local a1 = Instance.new("Attachment")
        a1.Position = V(side * 20, 120, -20)
        a1.Parent = base
        local beam = Instance.new("Beam")
        beam.Attachment0 = a0
        beam.Attachment1 = a1
        beam.Width0 = 2
        beam.Width1 = 12
        beam.LightEmission = 1
        beam.LightInfluence = 0
        beam.FaceCamera = true
        beam.Color = ColorSequence.new(RGB(255, 250, 220))
        beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 1) })
        beam.Parent = base
        base:SetAttribute("Sweep", side)
    end
end
BUILD.GoldLamps = function()
    -- the lamps built after this point are gold (see MoreLamps), plus two big ones by the door
    for _, side in { -1, 1 } do
        lamp(side * 7.5, ctx.D + ctx.Front - 1.5, 10, RGB(255, 220, 140), true)
    end
end
BUILD.Crystal = function()
    local x, z = yard(0.5, 0.65, 7)
    if not x then
        x, z = front(-1, 0.75, 0.55)
    end
    post("CrystalBase", 1, 3, x, 0, z, RGB(220, 220, 226), M.Marble)
    local crystal = part("Crystal", V(1.6, 4.5, 1.6), x, 3.6, z, RGB(150, 230, 255), M.Glass, { Transparency = 0.2 })
    crystal.CFrame = CFrame.new(crystal.Position) * CFrame.Angles(0, math.rad(45), math.rad(10))
    crystal:SetAttribute("Spin", 0.6)
    light(crystal, RGB(150, 230, 255), 14, 2)
end
BUILD.RoofLasers = function()
    for i = 1, 3 do
        local emitter = roofPart("Laser", V(1, 1, 1), -ctx.HalfW * 0.4 + i * ctx.HalfW * 0.2, 0.5, ctx.D * 0.08, DARK, M.Metal)
        local a0 = Instance.new("Attachment")
        a0.Parent = emitter
        local a1 = Instance.new("Attachment")
        a1.Position = V(0, 90, -40)
        a1.Parent = emitter
        local beam = Instance.new("Beam")
        beam.Attachment0 = a0
        beam.Attachment1 = a1
        beam.Width0 = 0.4
        beam.Width1 = 0.6
        beam.LightEmission = 1
        beam.LightInfluence = 0
        beam.FaceCamera = true
        beam.Color = ColorSequence.new(({ RGB(255, 40, 120), RGB(40, 255, 160), RGB(60, 120, 255) })[i])
        beam.Parent = emitter
        emitter:SetAttribute("Laser", i)
    end
end
BUILD.NeonRainbow = function()
    ctx.Trim = { Color = RGB(255, 80, 80), Sides = true, Double = true, Rainbow = true }
end
BUILD.GoldLogo = function()
    ctx.GoldLogo = true
end
BUILD.Crown = function()
    local y = 3
    roofPart("CrownBand", V(ctx.HalfW * 0.9, 1.2, 1), 0, y, ctx.D - 3, GOLD, M.Metal, { Reflectance = 0.25 })
    for i = -2, 2 do
        local spike = roofPart("CrownSpike", V(1.4, 3, 0.8), i * ctx.HalfW * 0.2, y + 2, ctx.D - 3, GOLD, M.Metal, { Reflectance = 0.25 })
        spike.CFrame = spike.CFrame * CFrame.Angles(0, 0, math.rad(45))
        local gem = ball("CrownGem", 0.9, i * ctx.HalfW * 0.2, ctx.RoofY + y + 3.8, ctx.D - 3, if i % 2 == 0 then RGB(255, 40, 80) else RGB(60, 140, 255), M.Neon, ctx.Roof)
        light(gem, gem.Color, 10, 1)
    end
end

HQExterior.Features = {
    { Level = 2, Id = "Mailbox" }, { Level = 3, Id = "WelcomeMat" }, { Level = 4, Id = "DoorPlants" },
    { Level = 5, Id = "Bench" }, { Level = 6, Id = "BikeRack" }, { Level = 7, Id = "WallLamps" },
    { Level = 8, Id = "Awning" }, { Level = 9, Id = "FlowerBedLeft" }, { Level = 10, Id = "FlowerBedRight" },
    { Level = 11, Id = "Bollards" }, { Level = 12, Id = "Flagpole" }, { Level = 13, Id = "Bushes" },
    { Level = 14, Id = "SecondFlag" }, { Level = 15, Id = "RoofNeon" }, { Level = 16, Id = "Bins" },
    { Level = 17, Id = "DoorCamera" }, { Level = 18, Id = "LampPosts" }, { Level = 19, Id = "Tree" },
    { Level = 20, Id = "RedCarpet" }, { Level = 21, Id = "WindowBoxes" }, { Level = 22, Id = "SecondTree" },
    { Level = 23, Id = "Vending" }, { Level = 24, Id = "PicnicTable" }, { Level = 25, Id = "NeonCyan" },
    { Level = 26, Id = "SatelliteDish" }, { Level = 27, Id = "ThirdFlag" }, { Level = 28, Id = "Hedge" },
    { Level = 29, Id = "Uplights" }, { Level = 30, Id = "Palms" }, { Level = 31, Id = "MarbleSteps" },
    { Level = 32, Id = "GoldDoor" }, { Level = 33, Id = "Sculpture" }, { Level = 34, Id = "MoreLamps" },
    { Level = 35, Id = "RoofGarden" }, { Level = 36, Id = "FamePlaque" }, { Level = 37, Id = "WaterWall" },
    { Level = 38, Id = "GoldCanopy" }, { Level = 39, Id = "Banners" }, { Level = 40, Id = "NeonPurple" },
    { Level = 41, Id = "LedScreen" }, { Level = 42, Id = "VipRope" }, { Level = 43, Id = "FlagRow" },
    { Level = 44, Id = "Searchlights" }, { Level = 45, Id = "GoldLamps" }, { Level = 46, Id = "Crystal" },
    { Level = 47, Id = "RoofLasers" }, { Level = 48, Id = "NeonRainbow" }, { Level = 49, Id = "GoldLogo" },
    { Level = 50, Id = "Crown" },
}

-- Building upgrades ----------------------------------------------------------------------

local UPGRADES = {}

UPGRADES.Signage = function(tier)
    local y, w = 12, 22
    local color = if tier >= 4 then RGB(0, 230, 255) else RGB(255, 196, 61)
    for _, edge in { { V(w + 0.6, 0.25, 0.3), 0, 1.6 }, { V(w + 0.6, 0.25, 0.3), 0, -1.6 }, { V(0.25, 3.4, 0.3), w / 2 + 0.2, 0 }, { V(0.25, 3.4, 0.3), -w / 2 - 0.2, 0 } } do
        local p = part("SignNeon", edge[1], edge[2], y + edge[3], ctx.D + 0.55, color, M.Neon)
        if tier >= 5 then
            CollectionService:AddTag(p, "RarityRainbow")
        end
    end
    if tier >= 2 then
        local glow = part("SignGlow", V(1, 1, 1), 0, y, ctx.D + 2, color, M.Neon, { Transparency = 1 })
        light(glow, color, 16, 2)
    end
    if tier >= 3 then
        -- blade sign on the corner
        local blade = part("BladeSign", V(0.4, 7, 2.4), -ctx.HalfW + 0.6, 8, ctx.D + 1.6, RGB(18, 22, 34))
        part("BladeNeon", V(0.5, 6.4, 0.25), -ctx.HalfW + 0.6, 8, ctx.D + 2.85, color, M.Neon)
        part("BladeNeon", V(0.5, 6.4, 0.25), -ctx.HalfW + 0.6, 8, ctx.D + 0.35, color, M.Neon)
        blade.Name = "BladeSign"
    end
end

UPGRADES.StaffParking = function(tier)
    -- lit parking bays along the street in front of the left yard
    if ctx.LeftW < 9 then
        for i = 1, tier do
            local x, z = front(-1, (i - 1) / 5, 1)
            lamp(x, z - 1, 7, RGB(180, 230, 255))
        end
        return
    end
    for i = 0, tier do
        local x = -ctx.HalfW - 2 - i * 3.6
        if x < -LOT_LEFT + 1 then
            break
        end
        part("BayLine", V(0.25, 0.05, 6), x, 0.18, ctx.D + ctx.Front - 3.5, WHITE)
    end
    for i = 1, tier do
        local x = -ctx.HalfW - 3.8 - (i - 1) * 3.6
        if x < -LOT_LEFT + 1 then
            break
        end
        lamp(x, ctx.D + ctx.Front - 0.8, 7, RGB(180, 230, 255))
    end
end

UPGRADES.Garden = function(tier)
    for i = 1, tier * 2 do
        local x, z = yard(if i % 2 == 0 then 0.75 else 0.35, (i - 0.5) / (tier * 2), 6)
        if x then
            tree(x, z, 0.75 + (i % 3) * 0.12)
        else
            local fx, fz = front(if i % 2 == 0 then 1 else -1, 0.3 + (i / (tier * 2)) * 0.6, 0.5)
            planter(fx, fz, 2.4, 1.6, { RGB(255, 120, 160) })
        end
    end
    if tier >= 3 then
        local x, z = yard(0.55, 0.5, 6)
        if x then
            part("Lawn", V(ctx.LeftW - 4, 0.08, ctx.D - 6), x, 0.12, z, RGB(90, 170, 80), M.Grass)
        end
    end
end

UPGRADES.SolarRoof = function(tier)
    local rows = tier
    local width = ctx.HalfW * 1.4
    for r = 1, rows do
        local z = ctx.D * (0.15 + (r - 1) * 0.12)
        local panel = roofPart("Solar", V(width, 0.2, 3), -ctx.HalfW * 0.05, 1.6, z, RGB(30, 50, 110), M.Glass, { Reflectance = 0.25 })
        panel.CFrame = panel.CFrame * CFrame.Angles(math.rad(-20), 0, 0)
        roofPart("SolarFrame", V(width, 1.2, 0.3), -ctx.HalfW * 0.05, 0.6, z + 1.2, METAL, M.Metal)
    end
end

UPGRADES.Security = function(tier)
    local corners = { { -ctx.HalfW + 0.5, ctx.D + 0.7 }, { ctx.HalfW - 0.5, ctx.D + 0.7 }, { -ctx.HalfW - 0.7, 1 }, { ctx.HalfW + 0.7, 1 } }
    for i = 1, math.min(tier * 2, #corners) do
        local c = corners[i]
        part("SecurityCam", V(0.7, 0.7, 1.4), c[1], 13, c[2], WHITE)
        ball("SecurityLed", 0.25, c[1], 13.3, c[2] + 0.75, RGB(255, 40, 40), M.Neon)
    end
    if tier >= 3 then
        local x, z = front(-1, 1, 1)
        part("GuardBooth", V(3.4, 7, 3.4), x - 1, 3.5, z - 1, RGB(230, 232, 238))
        part("BoothWindow", V(3.5, 2, 3.5), x - 1, 5, z - 1, RGB(120, 180, 220), M.Glass, { Transparency = 0.3 })
        part("BoothRoof", V(4.2, 0.4, 4.2), x - 1, 7.2, z - 1, DARK)
    end
    if tier >= 4 then
        local x, z = front(1, 1, 1)
        post("GatePost", 3, 0.6, x, 0, z, DARK, M.Metal)
        part("GateArm", V(6, 0.3, 0.3), x - 3, 2.6, z, RGB(255, 60, 60), M.Neon)
    end
end

UPGRADES.Fountain = function(tier)
    local x, z = yard(0.5, 0.5, 9)
    local size = 4 + tier * 1.4
    if not x then
        x, z = front(-1, 0.55, 0.55)
        size = math.min(size, ctx.Front - 1)
    end
    local basin = part("FountainBasin", V(1.2, size, size), x, 0.6, z, RGB(200, 200, 206), M.Marble, { Shape = Enum.PartType.Cylinder })
    basin.CFrame = CFrame.new(basin.Position) * CFrame.Angles(0, 0, math.rad(90))
    local water = part("FountainWater", V(0.2, size - 0.8, size - 0.8), x, 1.15, z, RGB(90, 170, 240), M.Glass, { Shape = Enum.PartType.Cylinder, Transparency = 0.25 })
    water.CFrame = CFrame.new(water.Position) * CFrame.Angles(0, 0, math.rad(90))
    post("FountainColumn", 2.4 + tier * 0.6, 0.8, x, 1, z, RGB(220, 220, 226), M.Marble)
    if tier >= 2 then
        local jet = Instance.new("ParticleEmitter")
        jet.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        jet.Color = ColorSequence.new(RGB(200, 235, 255))
        jet.Rate = 40
        jet.Lifetime = NumberRange.new(1, 1.4)
        jet.Speed = NumberRange.new(8, 10)
        jet.SpreadAngle = Vector2.new(12, 12)
        jet.Acceleration = V(0, -14, 0)
        jet.Size = NumberSequence.new(0.35)
        jet.Transparency = NumberSequence.new(0.2)
        jet.EmissionDirection = Enum.NormalId.Top
        local top = ball("FountainTop", 0.8, x, 3.6 + tier * 0.6, z, RGB(220, 220, 226), M.Marble)
        jet.Parent = top
    end
    if tier >= 3 then
        light(water, RGB(100, 190, 255), 16, 2.5)
    end
end

UPGRADES.Billboard = function(tier)
    local width = math.min(ctx.HalfW * 1.6, 40)
    local height = width * 0.28
    local z = ctx.D * 0.35
    for _, side in { -1, 1 } do
        roofPart("BillboardLeg", V(0.6, 5, 0.6), side * width * 0.4, 2.5, z, METAL, M.Metal)
    end
    local board = roofPart("Billboard", V(width, height, 0.6), 0, 5 + height / 2, z, RGB(18, 20, 28))
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Back -- faces the street (-world Z)
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 20
    gui.LightInfluence = 0
    gui.Brightness = if tier >= 2 then 2 else 1
    gui.Parent = board
    local label = Instance.new("TextLabel")
    label.Name = "CompanyName"
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0.04, 0.1)
    label.Size = UDim2.fromScale(0.92, 0.8)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.Text = string.upper(ctx.Name or "")
    label.TextColor3 = RGB(255, 206, 64)
    label.Parent = gui
    if tier >= 3 then
        for _, edge in { { V(width + 0.4, 0.3, 0.3), 0, height / 2 }, { V(width + 0.4, 0.3, 0.3), 0, -height / 2 } } do
            local neon = roofPart("BillboardNeon", edge[1], edge[2], 5 + height / 2 + edge[3], z - 0.4, RGB(255, 80, 80), M.Neon)
            CollectionService:AddTag(neon, "RarityRainbow")
        end
    end
end

UPGRADES.Statue = function(tier)
    local x, z = yard(0.5, 0.86, 7)
    if not x then
        x, z = front(1, 0.55, 0.55)
    end
    local s = 0.8 + tier * 0.25
    part("StatuePlinth", V(3 * s, 2 * s, 3 * s), x, s, z, RGB(220, 220, 226), M.Marble)
    local y = 2 * s
    local gold = { Reflectance = 0.3 }
    part("StatueLegs", V(1.6 * s, 2.2 * s, 0.9 * s), x, y + 1.1 * s, z, GOLD, M.Metal, gold)
    part("StatueBody", V(2 * s, 2.2 * s, 1 * s), x, y + 3.3 * s, z, GOLD, M.Metal, gold)
    ball("StatueHead", 1.3 * s, x, y + 5.1 * s, z, GOLD, M.Metal)
    part("StatueCap", V(1.5 * s, 0.4 * s, 1.5 * s), x, y + 5.8 * s, z, GOLD, M.Metal, gold)
    local arm = part("StatueArm", V(0.5 * s, 2.4 * s, 0.5 * s), x + 1.3 * s, y + 4.4 * s, z, GOLD, M.Metal, gold)
    arm.CFrame = arm.CFrame * CFrame.Angles(0, 0, math.rad(-35))
    part("StatueTicket", V(0.9 * s, 0.6 * s, 0.1 * s), x + 2 * s, y + 5.6 * s, z, RGB(255, 236, 120), M.Neon)
    if tier >= 3 then
        local sparkles = Instance.new("Sparkles")
        sparkles.SparkleColor = RGB(255, 220, 120)
        sparkles.Parent = arm
        local glow = part("StatueLight", V(1, 0.3, 1), x, 0.3, z - 3 * s, RGB(255, 240, 200), M.Neon)
        local spot = Instance.new("SpotLight")
        spot.Face = Enum.NormalId.Top
        spot.Angle = 50
        spot.Range = 18
        spot.Brightness = 4
        spot.Parent = glow
    end
end

HQExterior.UpgradeIds = { "Signage", "StaffParking", "Garden", "SolarRoof", "Security", "Fountain", "Billboard", "Statue" }

-- Features that only pick the trim / awning / screen / logo (built before everything else).
local FLAG_ONLY = {
    Awning = true, RoofNeon = true, NeonCyan = true, NeonPurple = true, NeonRainbow = true,
    GoldCanopy = true, LedScreen = true, GoldLogo = true,
}

-- Pieces that depend on the newest trim / canopy / screen / logo -------------------------

local function buildTrim(trim)
    local y = HEIGHT + 0.95
    local function edge(size, x, z)
        local p = part("Trim", size, x, y, z, trim.Color, M.Neon, { Parent = ctx.Roof })
        if trim.Rainbow then
            CollectionService:AddTag(p, "RarityRainbow")
            p:SetAttribute("HueOffset", (x + z) / 200)
        end
        return p
    end
    edge(V(ctx.W + 1.8, 0.3, 0.3), 0, ctx.D + 0.9)
    if trim.Sides then
        edge(V(0.3, 0.3, ctx.D + 1.8), -ctx.HalfW - 0.9, ctx.D / 2)
        edge(V(0.3, 0.3, ctx.D + 1.8), ctx.HalfW + 0.9, ctx.D / 2)
    end
    if trim.Double then
        local p = part("TrimLow", V(ctx.W + 1.2, 0.2, 0.2), 0, 0.45, ctx.D + 0.7, trim.Color, M.Neon)
        if trim.Rainbow then
            CollectionService:AddTag(p, "RarityRainbow")
        end
    end
end

local function buildScreen()
    local width = math.min(ctx.HalfW - 10, 14)
    if width < 5 then
        return
    end
    local x = ctx.HalfW - width / 2 - 2
    local screen = part("LedScreen", V(width, width * 0.56, 0.4), x, 8.5, ctx.D + 0.75, RGB(10, 12, 18), M.SmoothPlastic, { Parent = ctx.Roof })
    local gui = Instance.new("SurfaceGui")
    gui.Face = Enum.NormalId.Back
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 24
    gui.LightInfluence = 0
    gui.Brightness = 1.8
    gui.Parent = screen
    local label = Instance.new("TextLabel")
    label.Name = "Ticker"
    label.BackgroundColor3 = RGB(14, 18, 30)
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.Text = "\u{1F697} #1 PARKING CONTROL \u{2605} " .. string.upper(ctx.Name or "")
    label.TextColor3 = RGB(80, 255, 170)
    label.Parent = gui
    screen:SetAttribute("Ticker", true)
end

local function buildLogo()
    local size = math.min(ctx.HalfW, 16)
    local disc = roofPart("GoldLogo", V(0.6, size, size), 0, 4 + size / 2, ctx.D * 0.8, GOLD, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 })
    disc.CFrame = CFrame.new(disc.Position) * CFrame.Angles(0, math.rad(90), 0)
    disc:SetAttribute("Spin", 0.5)
    local mark = Instance.new("SurfaceGui")
    mark.Face = Enum.NormalId.Right
    mark.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    mark.PixelsPerStud = 20
    mark.Parent = disc
    local p = Instance.new("TextLabel")
    p.BackgroundTransparency = 1
    p.Size = UDim2.fromScale(1, 1)
    p.Font = Enum.Font.GothamBlack
    p.TextScaled = true
    p.Text = "P"
    p.TextColor3 = RGB(60, 40, 0)
    p.Parent = mark
    roofPart("LogoMast", V(0.8, 4, 0.8), 0, 2, ctx.D * 0.8, METAL, M.Metal)
end

-- Build -----------------------------------------------------------------------------------

--[[
    info = { Ground = Folder, Roof = Folder, Width, Depth, Floors, RoofY (top of the building,
             studs above the floor), Canopy (the pergola over the roof terrace: { From, Lift },
             or nil), Level, Tiers = { [upgradeId] = tier }, Name, Brand,
             Obstacles = { Folder } (already placed parts nothing may go into, e.g. the shell),
             Transform (how those were placed: their CFrame = Transform * build-space CFrame) }
]]
function HQExterior.build(info)
    info.Ground:ClearAllChildren()
    info.Roof:ClearAllChildren()
    ctx = {
        Ground = info.Ground,
        Roof = info.Roof,
        W = info.Width,
        D = info.Depth,
        HalfW = info.Width / 2,
        Front = math.clamp(SIDEWALK_EDGE - info.Depth - 1, 6, 14),
        LeftW = LOT_LEFT - info.Width / 2,
        RoofY = info.RoofY,
        Canopy = info.Canopy, -- { From = z where the pergola starts, Lift = its height } or nil
        Floors = info.Floors,
        Level = info.Level,
        Name = info.Name,
        Brand = info.Brand,
        Offset = info.Offset or Vector3.zero, -- which plot (HQ Park) this office stands on
    }
    claims = {}
    -- the plot: from the far edge of the left yard to the right wall, back wall to the street
    local corner1, corner2 = world(-LOT_LEFT, 0, ctx.D + ctx.Front), world(ctx.HalfW + 1, 0, -1)
    region = { Min = corner1:Min(corner2), Max = corner1:Max(corner2) }
    claimObstacles(info.Obstacles, info.Transform)
    -- uncle's safe and the X in the side yard stand here (Shared/Secrets, SecretController),
    -- also before they show, so no piece jumps away the moment they appear
    for _, spot in Secrets.claims(info.Level) do
        local half = spot.Size / 2
        local a, b = world(spot.X - half.X, 0, spot.Z - half.Z), world(spot.X + half.X, spot.Size.Y, spot.Z + half.Z)
        addClaim(a:Min(b), a:Max(b), false)
    end
    -- The pieces fixed to the building (trim, awning, screen, logo) go up first, so everything
    -- else makes room for them. Their features only set flags (newest wins).
    for _, feature in HQExterior.Features do
        if feature.Level <= info.Level and FLAG_ONLY[feature.Id] then
            BUILD[feature.Id]()
        end
    end
    if ctx.Trim then
        buildSettled(buildTrim, ctx.Trim)
    end
    if ctx.AwningColor or ctx.GoldCanopy then
        local color = if ctx.GoldCanopy then GOLD else ctx.AwningColor
        buildSettled(part, "Awning", V(14.4, 0.6, 0.3), 0, 10.25, ctx.D + 6.05, color, if ctx.GoldCanopy then M.Metal else M.Fabric)
    end
    if ctx.Screen then
        buildSettled(buildScreen)
    end
    if ctx.GoldLogo then
        buildSettled(buildLogo)
    end
    for _, feature in HQExterior.Features do
        if feature.Level <= info.Level and not FLAG_ONLY[feature.Id] then
            local ok, err = buildSettled(BUILD[feature.Id])
            if not ok then
                warn("[HQExterior] " .. feature.Id .. ": " .. tostring(err))
            end
        end
    end
    for _, id in HQExterior.UpgradeIds do
        local tier = info.Tiers and info.Tiers[id] or 0
        if tier > 0 then
            local ok, err = buildSettled(UPGRADES[id], tier)
            if not ok then
                warn("[HQExterior] upgrade " .. id .. ": " .. tostring(err))
            end
        end
    end
    ctx, claims, region = nil, nil, nil
    -- The few pieces that move, with their attributes read once, so animate() never walks
    -- the whole building. Returned to the caller: every office on the map has its own list
    -- (one shared list used to belong to whichever office was built last, which then
    -- animated once per office - six times too fast - while the others stood still).
    local animated = {}
    for _, folder in { info.Ground, info.Roof } do
        for _, p in folder:GetChildren() do
            if p:IsA("BasePart") then
                local spin, sweep, laser, wave = p:GetAttribute("Spin"), p:GetAttribute("Sweep"), p:GetAttribute("Laser"), p:GetAttribute("Wave")
                if spin or sweep or laser or wave then
                    local entry = { Part = p, Spin = spin, Sweep = sweep, Laser = laser, Wave = wave, Beams = {} }
                    if sweep or laser then
                        for _, child in p:GetChildren() do
                            if child:IsA("Attachment") and child.Position.Y > 10 then
                                table.insert(entry.Beams, child)
                            end
                        end
                    end
                    table.insert(animated, entry)
                end
            end
        end
    end
    return animated
end

-- Small animations: flags wave, sculptures spin, searchlights sweep, lasers dance.
-- `animated` = the list build() returned for this office.
function HQExterior.animate(animated, now)
    for _, entry in animated do
        local p = entry.Part
        if not p.Parent then
            continue
        end
        if entry.Spin then
            p.CFrame = p.CFrame * CFrame.Angles(0, entry.Spin * 0.05, 0)
        end
        if entry.Sweep then
            local position = V(math.sin(now * 0.6 * entry.Sweep) * 60, 120, math.cos(now * 0.6) * 40 - 20)
            for _, beam in entry.Beams do
                beam.Position = position
            end
        end
        if entry.Laser then
            local laser = entry.Laser
            local position = V(math.sin(now * (1 + laser * 0.4)) * 50, 90, math.cos(now * (0.8 + laser * 0.3)) * 50 - 30)
            for _, beam in entry.Beams do
                beam.Position = position
            end
        end
        if entry.Wave then
            -- the resting pose is taken on the first frame: the renderer moves the build onto
            -- its plot after build() returns
            entry.Base = entry.Base or p.CFrame
            p.CFrame = entry.Base * CFrame.Angles(0, math.sin(now * 2 + entry.Base.Position.X) * 0.15, 0)
        end
    end
end

return HQExterior
