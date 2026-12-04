--!nonstrict
--[[
    Wheels - spinning wheels for the city's car bodies while they drive (TrafficCars, and the
    cars driving into their bay in Arrivals). The bodies (ServerStorage.CityKit) are single
    meshes with the wheels baked in, so they could only slide. Here four wheels (tyre, rim
    and a cross of spokes, so the turning shows) are laid over the baked ones and turned by
    how far the body actually moved along its own length: no speed bookkeeping, and it works
    whichever way a body faces.

    Where the wheels sit was measured from side and front views of each body (Studio, 12/2026),
    as shares of the body's size, so it holds for any scale. The body type is recognised by
    its proportions (names differ: Car_*, Var_*, Super_*).

        local set = Wheels.add(body, parent)          -- nil for an unknown body
        Wheels.collect(set, bodyCFrame, parts, frames) -- spin + append for one BulkMoveTo
        Wheels.place(set, bodyCFrame)                 -- the same, moved at once
        Wheels.remove(set)
]]

local Workspace = game:GetService("Workspace")

local Wheels = {}

-- Y and X: the body's height and width as shares of its length (to recognise it).
-- Front / Back: wheel centres from the middle towards local +Z / -Z, shares of the length.
-- R: the wheel's radius as a share of the body's height.
local LAYOUTS = {
    { Name = "Medium", Y = 0.380, X = 0.478, PlusZ = 0.340, MinusZ = 0.327, R = 0.236 },
    { Name = "Muscle", Y = 0.265, X = 0.434, PlusZ = 0.345, MinusZ = 0.249, R = 0.246 },
    { Name = "Small", Y = 0.400, X = 0.526, PlusZ = 0.338, MinusZ = 0.357, R = 0.221 },
    { Name = "Taxi", Y = 0.299, X = 0.420, PlusZ = 0.285, MinusZ = 0.316, R = 0.242 },
    { Name = "Super", Y = 0.205, X = 0.432, PlusZ = 0.330, MinusZ = 0.330, R = 0.330 },
}

local TYRE = Color3.fromRGB(28, 28, 30)
local RIM = Color3.fromRGB(196, 200, 206)
local SPOKE = Color3.fromRGB(70, 72, 78)
local TYRE_WIDTH = 0.165 -- share of the body's width (about 1.45 studs on a medium car)
local COVER = 1.05 -- a touch bigger than the baked wheel, so it never shows through

local function layoutFor(size)
    local y, x = size.Y / size.Z, size.X / size.Z
    local best, bestDistance = nil, math.huge
    for _, layout in LAYOUTS do
        local distance = (layout.Y - y) ^ 2 + (layout.X - x) ^ 2
        if distance < bestDistance then
            best, bestDistance = layout, distance
        end
    end
    -- far from every measured body: better no wheels than floating ones
    return if bestDistance < 0.004 then best else nil
end

local function part(parent, size, color, material, cylinder)
    local p = Instance.new("Part")
    p.Size = size
    p.Color = color
    p.Material = material
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    if cylinder then
        p.Shape = Enum.PartType.Cylinder -- along X: the axle
    end
    p.Parent = parent
    return p
end

function Wheels.add(body, parent)
    local size = body.Size
    local layout = layoutFor(size)
    if not layout then
        return nil
    end
    local r = size.Y * layout.R
    local width = math.clamp(size.X * TYRE_WIDTH, 0.8, 1.8)
    local set = { Parts = {}, Pieces = {}, Centres = {}, R = r, Angle = 0, Last = nil }
    for _, z in { size.Z * layout.PlusZ, -size.Z * layout.MinusZ } do
        for _, side in { -1, 1 } do
            local centre = Vector3.new(side * (size.X / 2 - width / 2 - 0.02), -size.Y / 2 + r, z)
            local wheel = {}
            local tyre = part(parent, Vector3.new(width, r * 2 * COVER, r * 2 * COVER), TYRE, Enum.Material.SmoothPlastic, true)
            table.insert(wheel, { Part = tyre, Offset = CFrame.identity })
            local face = side * (width / 2 + 0.03)
            local rim = part(parent, Vector3.new(0.12, r * 1.25, r * 1.25), RIM, Enum.Material.Metal, true)
            table.insert(wheel, { Part = rim, Offset = CFrame.new(face, 0, 0) })
            for k = 0, 1 do
                local spoke = part(parent, Vector3.new(0.1, 0.24, r * 1.18), SPOKE, Enum.Material.Metal, false)
                table.insert(wheel, { Part = spoke, Offset = CFrame.new(face + side * 0.07, 0, 0) * CFrame.Angles(k * math.pi / 2, 0, 0) })
            end
            for _, piece in wheel do
                table.insert(set.Parts, piece.Part)
                table.insert(set.Pieces, { Part = piece.Part, Offset = piece.Offset, Centre = #set.Centres + 1 })
            end
            table.insert(set.Centres, centre)
        end
    end
    return set
end

-- Turns the wheels by how far the body moved along its own length since last time.
local function spin(set, bodyCFrame)
    local last = set.Last
    set.Last = bodyCFrame.Position
    if last then
        local along = bodyCFrame:VectorToObjectSpace(bodyCFrame.Position - last).Z
        if math.abs(along) < 20 then -- (a jump, e.g. a recycled car: no spin)
            set.Angle = (set.Angle + along / set.R) % (math.pi * 2)
        end
    end
end

function Wheels.collect(set, bodyCFrame, parts, frames)
    if not set then
        return
    end
    spin(set, bodyCFrame)
    local turn = CFrame.Angles(set.Angle, 0, 0)
    for _, piece in set.Pieces do
        table.insert(parts, piece.Part)
        table.insert(frames, bodyCFrame * CFrame.new(set.Centres[piece.Centre]) * turn * piece.Offset)
    end
end

function Wheels.place(set, bodyCFrame)
    if not set then
        return
    end
    local parts, frames = {}, {}
    Wheels.collect(set, bodyCFrame, parts, frames)
    Workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
end

function Wheels.remove(set)
    if not set then
        return
    end
    for _, p in set.Parts do
        p:Destroy()
    end
    table.clear(set.Parts)
    table.clear(set.Pieces)
end

return Wheels
