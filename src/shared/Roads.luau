--!strict
--[[
    Roads - the street graph (Shared/RoadGraph, baked by tools/bake-roads.luau) and the
    geometry of a street, for ambient traffic and cars driving into their bay.

    Streets are axis-aligned and 34 studs wide (GridCity): a yellow centre line, one lane
    each way (centre LANE studs from the middle, right-hand traffic), parking bays along
    both kerbs.
    Crossings are 34x34 squares at the nodes.

        Roads.Nodes[i]                 Vector3 (road surface)
        Roads.Links[i]                 { { To, Dir } } streets out of node i (Dir = unit)
        Roads.nearest(position)        { A, B, Dir, Along, Side, Lateral, Center } of the
                                       closest street (Side = +1 right of Dir, -1 left)
        Roads.right(dir)               the right-hand side of travel along dir
]]

local RoadGraph = require(script.Parent.RoadGraph)

local Roads = {}

Roads.LANE = 5 -- lane centre from the street's middle
Roads.CROSSING = 17 -- half the crossing square

local UP = Vector3.yAxis

local nodes: { Vector3 } = {}
for index, n in RoadGraph.Nodes do
    nodes[index] = Vector3.new(n[1], n[2], n[3])
end

-- Only the biggest connected part of the network: a stray street on its own would trap
-- the cars that start on it.
local adjacency: { [number]: { number } } = {}
for _, edge in RoadGraph.Edges do
    local a, b = edge[1], edge[2]
    adjacency[a] = adjacency[a] or {}
    adjacency[b] = adjacency[b] or {}
    table.insert(adjacency[a], b)
    table.insert(adjacency[b], a)
end
local component: { [number]: number } = {}
local sizes: { [number]: number } = {}
local nextId = 0
for start in adjacency do
    if not component[start] then
        nextId += 1
        local stack, count = { start }, 0
        component[start] = nextId
        while #stack > 0 do
            local current = table.remove(stack) :: number
            count += 1
            for _, other in adjacency[current] do
                if not component[other] then
                    component[other] = nextId
                    table.insert(stack, other)
                end
            end
        end
        sizes[nextId] = count
    end
end
local biggest, biggestSize = 0, 0
for id, size in sizes do
    if size > biggestSize then
        biggest, biggestSize = id, size
    end
end

export type Link = { To: number, Dir: Vector3, Length: number }
local links: { [number]: { Link } } = {}
local streets: { { A: number, B: number } } = {}
for _, edge in RoadGraph.Edges do
    local a, b = edge[1], edge[2]
    if component[a] == biggest then
        local offset = nodes[b] - nodes[a]
        local dir = Vector3.new(offset.X, 0, offset.Z).Unit
        local length = Vector3.new(offset.X, 0, offset.Z).Magnitude
        links[a] = links[a] or {}
        links[b] = links[b] or {}
        table.insert(links[a], { To = b, Dir = dir, Length = length })
        table.insert(links[b], { To = a, Dir = -dir, Length = length })
        table.insert(streets, { A = a, B = b })
    end
end

Roads.Nodes = nodes
Roads.Links = links
Roads.Streets = streets

function Roads.right(dir: Vector3): Vector3
    return dir:Cross(UP)
end

export type Nearest = { A: number, B: number, Dir: Vector3, Along: number, Length: number, Side: number, Lateral: number, Center: Vector3 }

-- The street closest to a point (in the ground plane). Along = distance from A along Dir.
function Roads.nearest(position: Vector3): Nearest?
    local best: Nearest? = nil
    local bestDistance = math.huge
    for _, street in streets do
        local a, b = nodes[street.A], nodes[street.B]
        local offset = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
        local length = offset.Magnitude
        local dir = offset / length
        local rel = Vector3.new(position.X - a.X, 0, position.Z - a.Z)
        local along = math.clamp(rel:Dot(dir), 0, length)
        local center = a + dir * along
        local lateralVector = Vector3.new(position.X - center.X, 0, position.Z - center.Z)
        local distance = lateralVector.Magnitude
        if distance < bestDistance then
            bestDistance = distance
            local side = if lateralVector:Dot(Roads.right(dir)) >= 0 then 1 else -1
            best = { A = street.A, B = street.B, Dir = dir, Along = along, Length = length, Side = side, Lateral = distance, Center = center }
        end
    end
    return best
end

return Roads
