--!nonstrict
--[[
    HQRendererCore - draws one office (shell, storeys, stairs, yard, items, exterior).
    Everything is local: every client draws every office from the data it has.
    The shell is rebuilt when size, storeys, floor plan or style changes; items are diffed.

    Storeys: the building has 1..3 furnishable storeys (Shared/HQLayout.floorsFor) joined by
    a U-shaped staircase by the back wall (walk up and down it). The +X wall has a
    side door with a path to the garage bays on the parking lot. The front of the lot is a
    yard (style Yard) the player decorates with yard items (floor 0).

    Build mode looks at one storey at a time: setViewFloor(n) hides everything above floor
    n (parts carry the attribute Storey: storey s is visible when s <= n; a ceiling has
    s + 0.5). setViewFloor(nil) shows everything.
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
                block(shell, "Partition", size, ORIGIN + Vector3.new((x + 0.5) * CELL, PARTITION_HEIGHT / 2, -(z + 0.5) * CELL), look.Color, look.Material)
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

local function ceilingLamps(size, y, storey)
    local halfWidth, depth = size.Width / 2, size.Depth
    local columns = math.max(1, math.floor(size.Width / LIGHT_SPACING))
    local rows = math.max(1, math.floor(depth / LIGHT_SPACING))
    for column = 1, columns do
        for row = 1, rows do
            local position = ORIGIN + Vector3.new(-halfWidth + size.Width * (column - 0.5) / columns, y, -depth * (row - 0.5) / rows)
            local lamp = block(roof, "Lamp", Vector3.new(4, 0.2, 1.4), position, Color3.fromRGB(255, 246, 224), Enum.Material.Neon, nil, storey)
            lamp.CanCollide = false
            ceilingLight(lamp)
        end
    end
end

-- The staircase (HQCatalog.StairZone, studs from the centre line / back wall):
--   outer wall | flight B (left, from the landing up to the next floor) | centre wall |
--   flight A (right, from the front up to the landing); the landing runs along the back.
-- Every floor above the ground has a hole over flight B, where the stair comes up.
local STAIR = {
    X0 = HQCatalog.StairZone.X * CELL, -- -14
    X1 = (HQCatalog.StairZone.X + HQCatalog.StairZone.W) * CELL, -- -4
    Back = HQCatalog.StairZone.Z * CELL, -- 2
    Landing = HQCatalog.StairZone.Z * CELL + 3, -- 5: the landing is Back..Landing
    Front = (HQCatalog.StairZone.Z + HQCatalog.StairZone.D) * CELL - 1, -- 17: the flights end here
    Wall = 0.6, -- outer wall thickness
    Centre = 0.8, -- centre wall thickness
}
STAIR.BX0 = STAIR.X0 + STAIR.Wall -- flight B
STAIR.BX1 = STAIR.X0 + STAIR.Wall + 4
STAIR.AX0 = STAIR.BX1 + STAIR.Centre -- flight A
STAIR.AX1 = STAIR.X1

-- A horizontal slab x0..x1, z0..z1 (studs, z from the back wall); with `holed` the stair
-- opening is left out (up to four pieces around it).
local function slab(parent, name, x0, x1, z0, z1, y, thickness, color, material, storey, holed)
    local pieces = { { x0, x1, z0, z1 } }
    if holed then
        local hx0, hx1, hz0, hz1 = STAIR.X0, STAIR.BX1, STAIR.Landing, STAIR.Front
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

-- A sloped walkway from (x, y0, z0) to (x, y1, z1): an invisible ramp to walk on, the visible
-- steps on it and a soffit underneath. Heights from the ground floor, z from the back wall.
local function flight(parent, x0, x1, za, ya, zb, yb, look, accent, storey, railSide)
    local width = x1 - x0
    local midX = (x0 + x1) / 2
    local from = ORIGIN + Vector3.new(midX, ya, -za)
    local to = ORIGIN + Vector3.new(midX, yb, -zb)
    local length = (to - from).Magnitude
    local along = CFrame.lookAt((from + to) / 2, to)
    local ramp = block(parent, "StairRamp", Vector3.new(width, 0.4, length), Vector3.zero, look.Color, nil, 1, storey)
    ramp.CFrame = along * CFrame.new(0, -0.2, 0)
    ramp:SetAttribute("BaseTransparency", 1)
    local soffit = block(parent, "StairSoffit", Vector3.new(width, 0.5, length), Vector3.zero, look.Color, look.Material, nil, storey)
    soffit.CFrame = along * CFrame.new(0, -1.1, 0)
    soffit.CanCollide = false
    local steps = math.max(math.round(math.abs(yb - ya) / 0.8), 4)
    local rise, run = (yb - ya) / steps, (zb - za) / steps
    for i = 0, steps - 1 do
        local top = ya + rise * (i + 1)
        local zc = za + run * (i + 0.5)
        local step = block(parent, "Step", Vector3.new(width, math.abs(rise) + 0.9, math.abs(run) + 0.02),
            ORIGIN + Vector3.new(midX, top - (math.abs(rise) + 0.9) / 2, -zc), Color3.fromRGB(196, 190, 180), Enum.Material.Concrete, nil, storey)
        step.CanCollide = false
        local nose = block(parent, "StepNose", Vector3.new(width, 0.08, 0.3),
            ORIGIN + Vector3.new(midX, top + 0.03, -(za + run * i + run * 0.1)), accent, Enum.Material.SmoothPlastic, nil, storey)
        nose.CanCollide = false
    end
    -- handrail on the open side (railSide = which local X side, 1 or -1)
    if railSide then
        local rail = block(parent, "StairRail", Vector3.new(0.25, 0.25, length), Vector3.zero, accent, Enum.Material.Metal, nil, storey)
        rail.CFrame = along * CFrame.new(railSide * (width / 2 - 0.15), 3, 0)
        rail.CanCollide = false
    end
end

-- The staircase: for every storey below the top a flight up to the landing and one on to
-- the next floor, with the walls around them; the top floor gets rails around its opening.
local function buildStairs(floors, walls, accent)
    if floors < 2 then
        return
    end
    local frame = Color3.fromRGB(60, 64, 74)
    for storey = 1, floors do
        local y0 = HQCatalog.floorY(storey)
        local top = storey == floors
        local height = if top then 3.4 else HQCatalog.floorY(storey + 1) - y0
        -- outer wall (x0) and centre wall, rails on the top floor
        block(roof, "StairWall", Vector3.new(STAIR.Wall, height, STAIR.Front - STAIR.Back),
            ORIGIN + Vector3.new(STAIR.X0 + STAIR.Wall / 2, y0 + height / 2, -(STAIR.Back + STAIR.Front) / 2),
            if top then frame else walls.Color, if top then Enum.Material.Metal else walls.Material, nil, storey)
        block(roof, "StairWall", Vector3.new(STAIR.Centre, height, STAIR.Front - STAIR.Landing),
            ORIGIN + Vector3.new(STAIR.BX1 + STAIR.Centre / 2, y0 + height / 2, -(STAIR.Landing + STAIR.Front) / 2),
            if top then frame else walls.Color, if top then Enum.Material.Metal else walls.Material, nil, storey)
        if storey >= 2 then
            -- the opening of the stair coming up from below: a rail along its back edge
            block(roof, "StairRail", Vector3.new(STAIR.BX1 - STAIR.BX0, 3.4, 0.3),
                ORIGIN + Vector3.new((STAIR.BX0 + STAIR.BX1) / 2, y0 + 1.7, -(STAIR.Landing - 0.15)), frame, Enum.Material.Metal, nil, storey)
        end
        if not top then
            local y1 = HQCatalog.floorY(storey + 1)
            local mid = (y0 + y1) / 2
            -- flight A: from the front of the zone up to the landing
            flight(roof, STAIR.AX0, STAIR.AX1, STAIR.Front, y0, STAIR.Landing, mid, walls, accent, storey, -1)
            -- the landing along the back wall
            block(roof, "StairLanding", Vector3.new(STAIR.AX1 - STAIR.BX0, 0.6, STAIR.Landing - STAIR.Back),
                ORIGIN + Vector3.new((STAIR.BX0 + STAIR.AX1) / 2, mid - 0.3, -(STAIR.Back + STAIR.Landing) / 2), Color3.fromRGB(196, 190, 180), Enum.Material.Concrete, nil, storey)
            -- flight B: from the landing up to the next floor (it comes out at the front)
            flight(roof, STAIR.BX0, STAIR.BX1, STAIR.Landing, mid, STAIR.Front, y1, walls, accent, storey)
        end
    end
end

local roofSignLabel

-- Storeys 2..floors on top of the ground floor, then the roof with its details.
local function buildUpperFloors(size, floors, level, walls, floorLook, roofLook, facade, accent)
    roofSignLabel = nil
    local halfWidth, depth = size.Width / 2, size.Depth
    for storey = 2, floors do
        local y = HQCatalog.floorY(storey)
        local x0, x1, z0, z1 = -halfWidth, halfWidth, 0, depth
        storeyFace(roof, x0, z1, x1, z1, y, walls, facade, storey) -- street side
        storeyFace(roof, x0, z0, x1, z0, y, walls, facade, storey)
        storeyFace(roof, x0, z0, x0, z1, y, walls, facade, storey)
        storeyFace(roof, x1, z0, x1, z1, y, walls, facade, storey)
        -- the floor of this storey (on the slab below it) and the slab above it
        for _, carpet in slab(roof, "UpperFloor", -halfWidth + 0.6, halfWidth - 0.6, 0.6, depth - 0.6, y + 0.04, 0.08, floorLook.Color, floorLook.Material, storey - 0.5, true) do
            carpet.CanCollide = false
        end
        slab(roof, "Slab", -halfWidth - 0.3, halfWidth + 0.3, -0.3, depth + 0.3, y + STOREY + SLAB / 2, SLAB, roofLook.Color, roofLook.Material, storey + 0.5, storey < floors)
        ceilingLamps(size, y + STOREY - 0.15, storey + 0.5)
    end

    -- Roof edge (parapet) and machinery on top, then the lit company name.
    local top = HQCatalog.floorY(floors) + (if floors == 1 then HEIGHT else STOREY) + SLAB
    local roofStorey = floors + 0.5
    local centreZ = -depth / 2
    if floors >= 2 then
        for _, edge in {
            { Vector3.new(size.Width + 0.6, 1.4, 0.6), Vector3.new(0, 0, -depth / 2) },
            { Vector3.new(size.Width + 0.6, 1.4, 0.6), Vector3.new(0, 0, depth / 2) },
            { Vector3.new(0.6, 1.4, depth), Vector3.new(-halfWidth, 0, 0) },
            { Vector3.new(0.6, 1.4, depth), Vector3.new(halfWidth, 0, 0) },
        } do
            block(roof, "Parapet", edge[1], ORIGIN + Vector3.new(0, top + 0.7, centreZ) + edge[2], walls.Color, walls.Material, nil, roofStorey)
        end
        local units = math.clamp(math.floor(size.Width / 16), 1, 4)
        for i = 1, units do
            local x = -size.Width / 2 + size.Width * (i - 0.5) / units
            block(roof, "AirUnit", Vector3.new(5, 3, 4), ORIGIN + Vector3.new(x, top + 1.5, centreZ + depth * 0.25), Color3.fromRGB(176, 180, 186), Enum.Material.DiamondPlate, nil, roofStorey)
            local fan = block(roof, "Fan", Vector3.new(0.2, 2.6, 2.6), ORIGIN + Vector3.new(x, top + 3.05, centreZ + depth * 0.25), Color3.fromRGB(60, 62, 68), nil, nil, roofStorey)
            fan.Shape = Enum.PartType.Cylinder
            fan.CFrame = CFrame.new(fan.Position) * CFrame.Angles(0, 0, math.rad(90))
        end
        local width = math.min(size.Width * 0.8, 44)
        local height = math.clamp(width / 7, 3.5, 6.5)
        roofSignLabel = companySign(roof, width, ORIGIN + Vector3.new(0, top + 1.4 + height / 2, -depth + 1.2), height, accent, roofStorey)
        for _, side in { -1, 1 } do
            block(roof, "SignLeg", Vector3.new(0.5, height + 1.4, 0.5), ORIGIN + Vector3.new(side * width * 0.4, top + (height + 1.4) / 2, -depth + 1.8), Color3.fromRGB(60, 62, 68), nil, nil, roofStorey)
        end
    end
    -- Antenna on the tall versions, helipad on the biggest.
    if floors >= 3 and level >= 40 then
        block(roof, "Antenna", Vector3.new(0.8, 22, 0.8), ORIGIN + Vector3.new(size.Width * 0.3, top + 11, centreZ - depth * 0.2), Color3.fromRGB(200, 202, 208), Enum.Material.Metal, nil, roofStorey)
        local beacon = block(roof, "Beacon", Vector3.new(1.2, 1.2, 1.2), ORIGIN + Vector3.new(size.Width * 0.3, top + 22.4, centreZ - depth * 0.2), Color3.fromRGB(255, 50, 50), Enum.Material.Neon, nil, roofStorey)
        beacon.Shape = Enum.PartType.Ball
    end
    if level >= 50 then
        local pad = block(roof, "Helipad", Vector3.new(0.3, 20, 20), ORIGIN + Vector3.new(-size.Width * 0.2, top + 0.2, centreZ - depth * 0.15), Color3.fromRGB(52, 56, 64), Enum.Material.Concrete, nil, roofStorey)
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

-- Glass canopy over the front door, with two posts.
local function buildEntrance(depth)
    local door = HQCatalog.DoorCells * CELL
    local width = door * 2 + 6
    local canopy = block(shell, "Canopy", Vector3.new(width, 0.5, 6), ORIGIN + Vector3.new(0, DOOR_HEIGHT + 0.05, -depth - 3), Color3.fromRGB(40, 44, 54), Enum.Material.Metal)
    canopy.CanCollide = false
    local glass = block(shell, "CanopyGlass", Vector3.new(width - 1, 0.2, 5), ORIGIN + Vector3.new(0, DOOR_HEIGHT + 0.4, -depth - 3), GLASS, Enum.Material.Glass, 0.4)
    glass.CanCollide = false
    for _, side in { -1, 1 } do
        block(shell, "Post", Vector3.new(0.5, DOOR_HEIGHT, 0.5), ORIGIN + Vector3.new(side * (width / 2 - 0.6), DOOR_HEIGHT / 2, -depth - 5.6), Color3.fromRGB(40, 44, 54), Enum.Material.Metal)
    end
    local mat = block(shell, "DoorMat", Vector3.new(door * 2, 0.1, 3), ORIGIN + Vector3.new(0, 0.15, -depth - 1.6), Color3.fromRGB(40, 40, 46), Enum.Material.Fabric)
    mat.CanCollide = false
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

-- The front yard: ground in the yard style, a paved path from the door to the street.
local function buildYard(depth, yardLook)
    local length = YARD_FRONT - depth
    if length <= 1 then
        return
    end
    local midZ = -(depth + YARD_FRONT) / 2
    local ground = block(shell, "YardGround", Vector3.new(YARD_HALF * 2, 0.1, length), ORIGIN + Vector3.new(0, 0.03, midZ), yardLook.Color, yardLook.Material)
    ground.CanCollide = false
    local door = HQCatalog.DoorCells * CELL
    local path = block(shell, "YardPath", Vector3.new(door * 2 + 2, 0.12, length), ORIGIN + Vector3.new(0, 0.05, midZ), Color3.fromRGB(196, 192, 184), Enum.Material.Pavement)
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

local function buildShell(stage, layoutId, style, level)
    shell:ClearAllChildren()
    signLabel = nil
    local size = HQCatalog.Stages[stage]
    local halfWidth, depth = size.Width / 2, size.Depth
    local walls, floor, roofLook = pick(style, "Walls"), pick(style, "Floor"), pick(style, "Roof")
    local facade = pick(style, "Facade") -- Glass is the default (index 1)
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
    buildSign(depth, accent)
    buildEntrance(depth)
    buildSideDoor(halfWidth, accent)
    buildYard(depth, yardLook)

    roof = Instance.new("Folder")
    roof.Name = "Roof"
    roof.Parent = shell
    slab(roof, "Roof", -halfWidth - 0.75, halfWidth + 0.75, -0.75, depth + 0.75, HEIGHT + SLAB / 2, SLAB, roofLook.Color, roofLook.Material, 1.5, floors >= 2)
    ceilingLamps(size, HEIGHT - 0.15, 1.5)
    buildUpperFloors(size, floors, level, walls, floor, roofLook, facade, accent)
    buildStairs(floors, walls, accent)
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
    local parts = { stage, floors, if level >= 50 then 1 else 0, if level >= 40 then 1 else 0, hq.Layout }
    for _, key in HQCatalog.StyleOrder do
        table.insert(parts, hq.Style[key] or 1)
    end
    local key = table.concat(parts, ",")
    if key ~= shellKey then
        shellKey = key
        buildShell(stage, hq.Layout, hq.Style, level)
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
        local ok, err = pcall(HQExterior.build, {
            Ground = exteriorGround,
            Roof = exteriorRoof,
            Width = size.Width,
            Depth = size.Depth,
            Floors = floors,
            RoofY = HQCatalog.floorY(floors) + (if floors == 1 then HEIGHT else STOREY) + SLAB,
            Level = level,
            Tiers = tiers,
            Name = company and company.Name or "",
            Brand = accent,
            Obstacles = { shell },
            Transform = TRANSFORM,
        })
        if not ok then
            warn("[HQRenderer] exterior: " .. tostring(err))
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
end

local function showPart(part, visible)
    if part:IsA("BasePart") then
        part.Transparency = if visible then (part:GetAttribute("BaseTransparency") or 0) else 1
        if part:GetAttribute("BaseCollide") == nil then
            part:SetAttribute("BaseCollide", part.CanCollide)
        end
        part.CanCollide = visible and part:GetAttribute("BaseCollide") and part.Name ~= "Lamp" and part.Name ~= "RoofSign"
        part.CanQuery = visible and part.Name ~= "StairRamp"
    elseif part:IsA("SurfaceGui") or part:IsA("ProximityPrompt") or part:IsA("Light") or part:IsA("ParticleEmitter") then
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
            pcall(HQExterior.animate, exteriorGround, exteriorRoof, os.clock())
            task.wait(1 / 20)
        end
    end)
end

return self
end

return HQRenderer
