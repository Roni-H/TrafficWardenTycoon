--!strict
--[[
    CityAreas - which company area (Config.Company.Areas) a world position belongs to.
    The city is a street grid; areas are rectangles in world X/Z, first match wins.
    Shared so the server (violation spots, tickets, area gates) and the client (map, phone,
    gate walls) agree. North is -Z (the top of the big map).

        CityAreas.at(position) -> areaId
        CityAreas.Rects[areaId] -> { { X1, X2, Z1, Z2 }, ... } (for the map overlay)
        CityAreas.gateWalls(unlocked) -> the walls round the closed areas
        CityAreas.allowedAt(position, unlocked) -> may a player be here

    Every border runs along a street's centre line, but the whole border street belongs to
    the open side: the gate wall stands GateInset studs into the closed side, on the kerb of
    the block there, and allowedAt accepts anything up to that wall.
]]

local CityAreas = {}

-- Grid lines of the street network (centre of each street).
CityAreas.StreetX = { -270, -90, 90, 270, 450, 630, 810, 990, 1170, 1350, 1530, 1710 }
CityAreas.StreetZ = { -2170, -2010, -1850, -1690, -1530, -1370, -1210, -1050, -890, -730, -570 }

-- Street centre -> kerb of the block beside it (blocks are 152 wide on a 180/160 grid, so
-- the carriageway is about 28 wide).
CityAreas.GateInset = 15

-- Whole blocks only, borders on street centre lines (see the grid above). The areas open
-- outwards from the start: Downtown, Southside and the Arena all touch the City Center.
local BIG = 1e5
CityAreas.Order = { "CityCenter", "Downtown", "ArenaDistrict", "Northside", "Westside" }
CityAreas.Rects = {
    -- level 1: the HQ Park (six company plots), the parking lot north of it and the blocks
    -- south of it down to the gas station row (north-east corner)
    CityCenter = { { X1 = 990, X2 = BIG, Z1 = -BIG, Z2 = -1370 } },
    -- level 10: the skyscraper core round the roundabout, west of the start
    Downtown = { { X1 = 450, X2 = 990, Z1 = -1690, Z2 = -1050 } },
    -- level 30: the stadium and the row north of it
    ArenaDistrict = { { X1 = 450, X2 = 990, Z1 = -BIG, Z2 = -1690 } },
    -- level 20: the south-east blocks and the southern edge (the id is old: it is shown as
    -- "Southside", area.Northside in the locales)
    Northside = { { X1 = 990, X2 = BIG, Z1 = -1370, Z2 = BIG }, { X1 = 450, X2 = 990, Z1 = -1050, Z2 = BIG } },
    -- level 40: the whole west side (school, fire station, hospital, wheel park)
    Westside = { { X1 = -BIG, X2 = 450, Z1 = -BIG, Z2 = BIG } },
}

function CityAreas.at(position: Vector3): string
    for _, id in CityAreas.Order do
        for _, r in CityAreas.Rects[id] do
            if position.X >= r.X1 and position.X < r.X2 and position.Z >= r.Z1 and position.Z < r.Z2 then
                return id
            end
        end
    end
    return "CityCenter"
end


-- Street segments where two areas meet, for the area gates (AreaGateController / server
-- check). Each: { A = areaId, B = areaId, From = Vector3, To = Vector3 } on a street's centre.
local BOUNDS = { MinX = -569, MaxX = 2120, MinZ = -2580, MaxZ = -399 }
CityAreas.Bounds = BOUNDS
function CityAreas.borders()
    local result = {}
    local function lines(list, low, high)
        local out = { low }
        for _, v in list do
            table.insert(out, v)
        end
        table.insert(out, high)
        return out
    end
    local xs = lines(CityAreas.StreetX, BOUNDS.MinX, BOUNDS.MaxX)
    local zs = lines(CityAreas.StreetZ, BOUNDS.MinZ, BOUNDS.MaxZ)
    table.sort(xs)
    table.sort(zs)
    -- vertical streets (x = const), split between the z lines
    for _, x in CityAreas.StreetX do
        for i = 1, #zs - 1 do
            local z0, z1 = zs[i], zs[i + 1]
            local mid = (z0 + z1) / 2
            local a, b = CityAreas.at(Vector3.new(x - 30, 0, mid)), CityAreas.at(Vector3.new(x + 30, 0, mid))
            if a ~= b then
                table.insert(result, { A = a, B = b, From = Vector3.new(x, 0, z0), To = Vector3.new(x, 0, z1) })
            end
        end
    end
    -- horizontal streets (z = const), split between the x lines
    for _, z in CityAreas.StreetZ do
        for i = 1, #xs - 1 do
            local x0, x1 = xs[i], xs[i + 1]
            local mid = (x0 + x1) / 2
            local a, b = CityAreas.at(Vector3.new(mid, 0, z - 30)), CityAreas.at(Vector3.new(mid, 0, z + 30))
            if a ~= b then
                table.insert(result, { A = a, B = b, From = Vector3.new(x0, 0, z), To = Vector3.new(x1, 0, z) })
            end
        end
    end
    return result
end

-- The gate walls for a company that has opened `unlocked` ([areaId] = true). Each wall is
-- { Locked = areaId, From = Vector3, To = Vector3 } on the ground, GateInset studs into the
-- closed side of a border street. At a corner a wall is lengthened or shortened by the inset
-- so it meets the next one (round the outside or the inside of the closed area).
function CityAreas.gateWalls(unlocked)
    local inset = CityAreas.GateInset
    local function isOpen(point)
        return unlocked[CityAreas.at(point)] == true
    end
    local walls = {}
    for _, border in CityAreas.borders() do
        local openA, openB = unlocked[border.A] == true, unlocked[border.B] == true
        if openA ~= openB then
            local from, to = border.From, border.To
            local vertical = math.abs(from.X - to.X) < 0.01
            -- A is on the -X (or -Z) side of the street, B on the + side
            local side = if openA then 1 else -1
            local normal = if vertical then Vector3.new(side, 0, 0) else Vector3.new(0, 0, side)
            local along = (to - from).Unit
            local function finish(point, outward)
                local probe = point + outward * 30
                local closedBeyond = not isOpen(probe + normal * 30)
                local openBeyond = isOpen(probe - normal * 30)
                if closedBeyond and openBeyond then
                    return point + outward * 2 -- goes straight on: overlap the next wall a little
                elseif closedBeyond then
                    return point + outward * inset -- turns round the open side: meet that wall
                end
                return point - outward * inset -- turns into the closed side: stop at that wall
            end
            table.insert(walls, {
                Locked = if openA then border.B else border.A,
                From = finish(from, -along) + normal * inset,
                To = finish(to, along) + normal * inset,
            })
        end
    end
    return walls
end

-- May a player of a company that has opened `unlocked` stand here? Yes in an open area, and
-- on a border street up to the gate wall (GateInset into the closed side, plus a little).
local REACH = { Vector3.zero, Vector3.xAxis, -Vector3.xAxis, Vector3.zAxis, -Vector3.zAxis }
function CityAreas.allowedAt(position, unlocked)
    local reach = CityAreas.GateInset + 3
    for _, direction in REACH do
        if unlocked[CityAreas.at(position + direction * reach)] == true then
            return true
        end
    end
    return false
end

return CityAreas
