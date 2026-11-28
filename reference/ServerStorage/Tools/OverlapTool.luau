--!nonstrict
--[[
    OverlapTool - edit-time check that nothing on the map stands inside something else.

        local T = require(game.ServerStorage.Tools.OverlapTool)
        print(T.report())     -- solid objects that overlap + markings that z-fight
        print(T.fixProps())   -- slides small props (signs, hydrants, bins, benches, lamps,
                              -- street trees) to the nearest free spot on the same pavement

    Objects: the highest small model a part belongs to (a sign, a bench, a car, a building);
    loose parts in big containers are grouped with the parts they touch (a lamp = post + arm
    + head). Thin pieces lying on the ground (soil, grass strips, paint) never block.

    fixProps only moves small objects (<= 9 studs across), at most 8 studs, onto ground of
    the same height that is not road or curb, keeping 0.25 studs of air around them. Signs
    and hydrants move first (SpotTool placed them last, without looking), then small props,
    then lamps, then trees. Every move is one ChangeHistory step (Ctrl+Z undoes it).
]]

local ChangeHistoryService = game:GetService("ChangeHistoryService")

local OverlapTool = {}

local SKIP = { Ground = true, Water = true, Skyline = true, Bounds = true, ViolationSpots = true, Systems = true }
local SURFACE_NAMES = {
    Road = true, Sidewalk = true, Curb = true, Ground = true, Grass = true, Lawn = true, Plaza = true,
    ParkRoad = true, Asphalt = true, Floor = true, Base = true, Pavement = true, Lot = true,
}
-- loose groups that are part of a landmark's own layout: never moved
local NEVER = {
    ["RingLamps/Part"] = true, ["CornerGardens/Part"] = true, ["Alleys/Part"] = true, ["Alleys/GapFill"] = true,
    ["Ground/Leaves"] = true, ["Ground/Trunk"] = true, ["MetroEntrances/Part"] = true,
}
local G = 8 -- grid cell (studs)
local CLEARANCE = 0.25
local MAX_MOVE = 8

local S = {} -- state of the last scan

local function boxOf(p)
    local cf = p.CFrame
    local half = p.Size / 2
    if p:IsA("Part") and p.Shape == Enum.PartType.Ball then
        half = Vector3.one * math.min(p.Size.X, p.Size.Y, p.Size.Z) / 2
    end
    local x, y, z = cf.XVector, cf.YVector, cf.ZVector
    local e = Vector3.new(
        math.abs(x.X) * half.X + math.abs(y.X) * half.Y + math.abs(z.X) * half.Z,
        math.abs(x.Y) * half.X + math.abs(y.Y) * half.Y + math.abs(z.Y) * half.Z,
        math.abs(x.Z) * half.X + math.abs(y.Z) * half.Y + math.abs(z.Z) * half.Z
    )
    return cf.Position - e, cf.Position + e
end
OverlapTool.boxOf = boxOf

-- Separating-axis test between two boxes; returns the smallest overlap depth or nil.
-- Meshes and round parts are shrunk a little: their box is bigger than what you see.
local function halfSize(p)
    local s = p.Size
    if p:IsA("Part") and p.Shape == Enum.PartType.Ball then
        local d = math.min(s.X, s.Y, s.Z) * 0.85
        return Vector3.new(d, d, d) * 0.5
    elseif p:IsA("Part") and p.Shape == Enum.PartType.Cylinder then
        return Vector3.new(s.X, s.Y * 0.85, s.Z * 0.85) * 0.5
    elseif p:IsA("MeshPart") then
        return s * 0.5 * 0.85
    end
    return s * 0.5
end
local function sat(cf1, h1, cf2, h2)
    local A = { cf1.RightVector, cf1.UpVector, cf1.LookVector }
    local B = { cf2.RightVector, cf2.UpVector, cf2.LookVector }
    local axes = { A[1], A[2], A[3], B[1], B[2], B[3] }
    for i = 1, 3 do
        for j = 1, 3 do
            local c = A[i]:Cross(B[j])
            if c.Magnitude > 1e-4 then
                table.insert(axes, c.Unit)
            end
        end
    end
    local minPen = math.huge
    for _, ax in axes do
        local r1 = math.abs(A[1]:Dot(ax)) * h1.X + math.abs(A[2]:Dot(ax)) * h1.Y + math.abs(A[3]:Dot(ax)) * h1.Z
        local r2 = math.abs(B[1]:Dot(ax)) * h2.X + math.abs(B[2]:Dot(ax)) * h2.Y + math.abs(B[3]:Dot(ax)) * h2.Z
        local c1, c2 = cf1.Position:Dot(ax), cf2.Position:Dot(ax)
        local pen = math.min(c1 + r1, c2 + r2) - math.max(c1 - r1, c2 - r2)
        if pen <= 0 then
            return nil
        end
        minPen = math.min(minPen, pen)
    end
    return minPen
end

local function cellsOf(mn, mx, f)
    for gx = math.floor(mn.X / G), math.floor(mx.X / G) do
        for gz = math.floor(mn.Z / G), math.floor(mx.Z / G) do
            f(gx * 100000 + gz)
        end
    end
end

local function roleOf(p, mn, mx)
    local h = mx.Y - mn.Y
    if SURFACE_NAMES[p.Name] or (h <= 2 and (mx.X - mn.X) * (mx.Z - mn.Z) >= 200) then
        return "surface"
    elseif h <= 0.16 then
        return "marking"
    end
    return "solid"
end

local function rootOf(map, p)
    local best = nil
    local m = p.Parent
    while m and m ~= map do
        if m:IsA("Model") then
            local _, s = m:GetBoundingBox()
            if math.max(s.X, s.Z) <= 32 or m.Name == "Building" then
                best = m
            end
        end
        m = m.Parent
    end
    return best
end

local function thin(e)
    return e.Max.Y - e.Min.Y <= 0.4
end

local function objName(e)
    if typeof(e.Root) == "Instance" then
        return e.Root.Name
    end
    return e.P.Parent.Name .. "/" .. e.P.Name
end

local function category(o)
    return (string.gsub(o.Name, "_%d+", ""))
end

-- Scan -----------------------------------------------------------------------------------

local function collect()
    local map = workspace:FindFirstChild("Map")
    local parts, cache = {}, {}
    for _, top in map:GetChildren() do
        if not SKIP[top.Name] then
            for _, p in top:GetDescendants() do
                if p:IsA("BasePart") and p.Transparency < 0.95 then
                    local mn, mx = boxOf(p)
                    local root = cache[p.Parent]
                    if root == nil then
                        root = rootOf(map, p) or false
                        cache[p.Parent] = root
                    end
                    table.insert(parts, { P = p, Min = mn, Max = mx, Role = roleOf(p, mn, mx), Root = root or nil })
                end
            end
            task.wait()
        end
    end
    -- loose solid parts: one object per group of touching parts in the same parent
    local loose = {}
    for i, e in parts do
        if not e.Root and e.Role == "solid" then
            loose[e.P.Parent] = loose[e.P.Parent] or {}
            table.insert(loose[e.P.Parent], i)
        end
    end
    local nextId = 0
    for _, list in loose do
        local parent = {}
        for _, i in list do
            parent[i] = i
        end
        local function find(i)
            while parent[i] ~= i do
                parent[i] = parent[parent[i]]
                i = parent[i]
            end
            return i
        end
        local grid = {}
        for _, i in list do
            local e = parts[i]
            cellsOf(e.Min, e.Max, function(k)
                local cell = grid[k]
                if cell then
                    for _, j in cell do
                        local f = parts[j]
                        if e.Min.X < f.Max.X + 0.3 and e.Max.X > f.Min.X - 0.3 and e.Min.Y < f.Max.Y + 0.3 and e.Max.Y > f.Min.Y - 0.3
                            and e.Min.Z < f.Max.Z + 0.3 and e.Max.Z > f.Min.Z - 0.3 then
                            parent[find(i)] = find(j)
                        end
                    end
                    table.insert(cell, i)
                else
                    grid[k] = { i }
                end
            end)
        end
        local ids = {}
        for _, i in list do
            local r = find(i)
            if not ids[r] then
                nextId += 1
                ids[r] = "loose" .. nextId
            end
            parts[i].Root = ids[r]
        end
    end

    -- objects, solid grid, ground surfaces for raycasts
    local objects, grid, surfaces = {}, {}, {}
    for i, e in parts do
        if e.Role == "solid" and e.Root then
            local o = objects[e.Root]
            if not o then
                o = { Key = e.Root, Entries = {}, Min = e.Min, Max = e.Max, Name = objName(e), Model = if typeof(e.Root) == "Instance" then e.Root else nil }
                objects[e.Root] = o
            end
            table.insert(o.Entries, i)
            o.Min = o.Min:Min(e.Min)
            o.Max = o.Max:Max(e.Max)
            e.Obj = o
            cellsOf(e.Min, e.Max, function(k)
                grid[k] = grid[k] or {}
                grid[k][i] = true
            end)
        elseif e.Role == "surface" then
            table.insert(surfaces, e.P)
        end
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = surfaces
    S.parts, S.objects, S.grid, S.params = parts, objects, grid, params
end

local function groundAt(x, z, fromY)
    local r = workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -6, 0), S.params)
    return r and r.Instance, r and r.Position.Y
end

local function isRoad(inst)
    return inst ~= nil and (inst.Name == "Road" or inst.Name == "Curb")
end

local function small(o)
    local s = o.Max - o.Min
    return math.max(s.X, s.Z) <= 9 and s.Y <= 16 and #o.Entries <= 40
end

-- the parts an object stands on (its lowest 1.2 studs)
local function baseOf(o)
    local mn, mx
    for _, i in o.Entries do
        local e = S.parts[i]
        if e.Min.Y <= o.Min.Y + 1.2 then
            mn = if mn then mn:Min(e.Min) else e.Min
            mx = if mx then mx:Max(e.Max) else e.Max
        end
    end
    return mn, mx
end

local function corners(mn, mx, inset)
    return {
        Vector3.new((mn.X + mx.X) / 2, 0, (mn.Z + mx.Z) / 2),
        Vector3.new(mn.X + inset, 0, mn.Z + inset), Vector3.new(mx.X - inset, 0, mn.Z + inset),
        Vector3.new(mn.X + inset, 0, mx.Z - inset), Vector3.new(mx.X - inset, 0, mx.Z - inset),
    }
end

-- same 0.05 inset as baseFits: a prop moved right up to the curb must not count as on it
local function touchesRoad(o)
    local mn, mx = baseOf(o)
    for _, pt in corners(mn, mx, 0.05) do
        if isRoad((groundAt(pt.X, pt.Z, o.Min.Y + 0.6))) then
            return true
        end
    end
    return false
end

-- first solid of another object that o (moved by offset, grown by grow) goes into
local function hitOf(o, offset, grow)
    local parts = S.parts
    for _, i in o.Entries do
        local e = parts[i]
        if not thin(e) then
            local mn, mx = e.Min + offset - Vector3.one * grow, e.Max + offset + Vector3.one * grow
            local cf, h = e.P.CFrame + offset, halfSize(e.P) + Vector3.one * grow
            local checked, hit = {}, nil
            cellsOf(mn, mx, function(k)
                if hit then
                    return
                end
                for j in S.grid[k] or {} do
                    if not checked[j] then
                        checked[j] = true
                        local f = parts[j]
                        if f.Obj ~= o and not thin(f) and not (category(o) == "ShoppingCart" and f.Obj and category(f.Obj) == "ShoppingCart")
                            and mn.X < f.Max.X and mx.X > f.Min.X and mn.Y < f.Max.Y and mx.Y > f.Min.Y and mn.Z < f.Max.Z and mx.Z > f.Min.Z then
                            local pen = sat(cf, h, f.P.CFrame, halfSize(f.P))
                            if pen and pen > 0.05 then
                                hit = f
                                return
                            end
                        end
                    end
                end
            end)
            if hit then
                return hit
            end
        end
    end
    return nil
end

-- Report ---------------------------------------------------------------------------------

function OverlapTool.report(minPen)
    minPen = minPen or 0.2
    collect()
    local parts = S.parts
    local seenPair, seen, byName, total = {}, {}, {}, 0
    for i, e in parts do
        if e.Role == "solid" and not thin(e) then
            cellsOf(e.Min, e.Max, function(k)
                for j in S.grid[k] or {} do
                    local f = parts[j]
                    if j > i and not seen[i * 100000 + j] and f.Obj ~= e.Obj and not thin(f)
                        and e.Min.X < f.Max.X - minPen and e.Max.X > f.Min.X + minPen and e.Min.Y < f.Max.Y - minPen
                        and e.Max.Y > f.Min.Y + minPen and e.Min.Z < f.Max.Z - minPen and e.Max.Z > f.Min.Z + minPen then
                        seen[i * 100000 + j] = true
                        local pen = sat(e.P.CFrame, halfSize(e.P), f.P.CFrame, halfSize(f.P))
                        local a, b = category(e.Obj), category(f.Obj)
                        if pen and pen > minPen and not (a == "ShoppingCart" and b == "ShoppingCart") then
                            local key = tostring(e.Root) .. "|" .. tostring(f.Root)
                            if not seenPair[key] then
                                seenPair[key] = true
                                total += 1
                                if a > b then
                                    a, b = b, a
                                end
                                local name = a .. " x " .. b
                                byName[name] = byName[name] or { N = 0, At = (e.P.Position + f.P.Position) / 2 }
                                byName[name].N += 1
                            end
                        end
                    end
                end
            end)
        end
        if i % 3000 == 0 then
            task.wait()
        end
    end
    local list = {}
    for name, v in byName do
        table.insert(list, { name, v.N, v.At })
    end
    table.sort(list, function(x, y)
        return x[2] > y[2]
    end)
    local lines = { string.format("[OverlapTool] %d overlapping object pairs", total) }
    for index = 1, math.min(40, #list) do
        local v = list[index]
        table.insert(lines, string.format("%5d  %s   e.g. %d, %d, %d", v[2], v[1], v[3].X, v[3].Y, v[3].Z))
    end
    S.pairs = list
    return table.concat(lines, "\n"), total
end

-- Fix ------------------------------------------------------------------------------------

-- every move within radius studs on a half-stud grid, nearest first
local function movesWithin(radius)
    local list = {}
    for dx = -radius * 2, radius * 2 do
        for dz = -radius * 2, radius * 2 do
            local v = Vector3.new(dx * 0.5, 0, dz * 0.5)
            if v.Magnitude > 0 and v.Magnitude <= radius then
                table.insert(list, v)
            end
        end
    end
    table.sort(list, function(a, b)
        return a.Magnitude < b.Magnitude
    end)
    return list
end
local MOVES = movesWithin(MAX_MOVE)

-- what may be moved out of the way of a stuck prop: small things, and trees (a lamp inside)
local function movable(o)
    if NEVER[category(o)] then
        return false
    end
    local s = o.Max - o.Min
    return small(o) or (category(o) == "Tree" and math.max(s.X, s.Z) <= 14)
end

local function priority(o)
    local n = category(o)
    if string.sub(n, 1, 5) == "Sign_" or n == "Hydrant" then
        return 1
    elseif n == "StreetTree" or n == "Tree" or n == "Bush" then
        return 4
    elseif string.find(n, "/Part$") then
        return 3
    end
    return 2
end

-- ground height under the middle of the object (or next to it when it stands on the curb)
local function refTop(o)
    local mn, mx = baseOf(o)
    local cx, cz = (mn.X + mx.X) / 2, (mn.Z + mx.Z) / 2
    for _, d in { Vector3.zero, Vector3.new(1.5, 0, 0), Vector3.new(-1.5, 0, 0), Vector3.new(0, 0, 1.5), Vector3.new(0, 0, -1.5) } do
        local g, top = groundAt(cx + d.X, cz + d.Z, o.Min.Y + 0.6)
        if g and not isRoad(g) then
            return top
        end
    end
    return nil
end

local function baseFits(o, offset, ref)
    local mn, mx = baseOf(o)
    for _, pt in corners(mn + offset, mx + offset, 0.05) do
        local g, top = groundAt(pt.X, pt.Z, o.Min.Y + 0.6)
        if not g or isRoad(g) or math.abs(top - ref) > 0.12 then
            return false
        end
    end
    return true
end

local function freeSpot(o)
    local ref = refTop(o)
    if not ref then
        return nil
    end
    for _, m in MOVES do
        if baseFits(o, m, ref) and not hitOf(o, m, CLEARANCE) then
            return m
        end
    end
    return nil
end

-- parts that ride along with a loose group (light holders, thin bits touching it)
local function riders(o)
    if o.Model then
        return {}
    end
    local own, list = {}, {}
    for _, i in o.Entries do
        own[S.parts[i].P] = true
    end
    for _, c in S.parts[o.Entries[1]].P.Parent:GetChildren() do
        if c:IsA("BasePart") and not own[c] and (c.Transparency >= 0.95 or c.Size.Y <= 0.4) then
            local mn, mx = boxOf(c)
            for _, i in o.Entries do
                local e = S.parts[i]
                if mn.X < e.Max.X + 0.2 and mx.X > e.Min.X - 0.2 and mn.Y < e.Max.Y + 0.2 and mx.Y > e.Min.Y - 0.2 and mn.Z < e.Max.Z + 0.2 and mx.Z > e.Min.Z - 0.2 then
                    table.insert(list, c)
                    break
                end
            end
        end
    end
    return list
end

local function move(o, m)
    if o.Model then
        o.Model:PivotTo(o.Model:GetPivot() + m)
    else
        for _, c in riders(o) do
            c.CFrame += m
        end
        for _, i in o.Entries do
            S.parts[i].P.CFrame += m
        end
    end
    for _, i in o.Entries do
        local e = S.parts[i]
        cellsOf(e.Min, e.Max, function(k)
            if S.grid[k] then
                S.grid[k][i] = nil
            end
        end)
        e.Min += m
        e.Max += m
        cellsOf(e.Min, e.Max, function(k)
            S.grid[k] = S.grid[k] or {}
            S.grid[k][i] = true
        end)
    end
    o.Min += m
    o.Max += m
end

-- maxMove: how far a prop may slide (default MAX_MOVE); a second run with more finds room for
-- the ones that were stuck
function OverlapTool.fixProps(maxMove)
    maxMove = maxMove or MAX_MOVE
    MOVES = movesWithin(maxMove)
    collect()
    local list = {}
    for _, o in S.objects do
        if small(o) and not NEVER[category(o)] then
            table.insert(list, o)
        end
    end
    table.sort(list, function(a, b)
        return priority(a) < priority(b)
    end)
    local recording = ChangeHistoryService:TryBeginRecording("OverlapTool.fixProps")
    local moved, stuck, stuckNames = 0, 0, {}
    S.stuck = {}
    for index, o in list do
        if touchesRoad(o) or hitOf(o, Vector3.zero, 0) then
            local m = freeSpot(o)
            -- no room for it: move the small thing it stands in instead (a tree round a lamp)
            local hit = not m and hitOf(o, Vector3.zero, 0)
            local other = hit and hit.Obj
            local otherMove = other and movable(other) and freeSpot(other)
            if m then
                move(o, m)
                moved += 1
            elseif otherMove and not touchesRoad(o) then
                move(other, otherMove)
                moved += 1
                if hitOf(o, Vector3.zero, 0) then
                    stuck += 1
                    stuckNames[category(o)] = (stuckNames[category(o)] or 0) + 1
                    table.insert(S.stuck, o)
                end
            else
                stuck += 1
                stuckNames[category(o)] = (stuckNames[category(o)] or 0) + 1
                table.insert(S.stuck, o)
            end
        end
        if index % 25 == 0 then
            task.wait()
        end
    end
    if recording then
        ChangeHistoryService:FinishRecording(recording, Enum.FinishRecordingOperation.Commit)
    end
    local names = {}
    for name, n in stuckNames do
        table.insert(names, name .. "=" .. n)
    end
    table.sort(names)
    return string.format("[OverlapTool] moved %d props, %d have no free spot within %d studs: %s", moved, stuck, maxMove, table.concat(names, ", "))
end

-- Where the props without a free spot are (for fixing by hand).
function OverlapTool.stuck()
    local lines = {}
    for _, o in S.stuck or {} do
        local hit = hitOf(o, Vector3.zero, 0)
        table.insert(lines, string.format("%s at %d, %d, %d %s", o.Name, o.Min.X, o.Min.Y, o.Min.Z, if hit then "inside " .. hit.P:GetFullName() else "on the curb"))
    end
    return table.concat(lines, "\n")
end

OverlapTool.State = S

return OverlapTool
