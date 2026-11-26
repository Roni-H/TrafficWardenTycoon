--!nonstrict
--[[
    MapBaker - edit-time tool that bakes the city into ReplicatedStorage.Shared.MapData
    for the minimap and the big map (MapController).

    The client can't draw the map from the live world: with StreamingEnabled it only has
    the area around the player. So the city is drawn once from above here:
      1. every part of the map that matters is drawn into a grid (CELL studs) with its own
         colour, highest part on top. Cars (MeshParts), trees (Balls), street props and small
         details are left out. Where there is no part, the terrain is used.
      2. single stray cells are smoothed away, then cells are merged into rectangles inside
         32x32-cell tiles
      3. the result is written as a compact string into MapData (plus place labels):
         each rectangle is 5 characters of ALPHABET (x, y, w-1, h-1, class)

    Re-bake after editing the map. In the Studio command bar:
        require(game.ServerStorage.Tools.MapBaker).bake()
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapBaker = {}

local CELL = 3 -- studs per cell
local TILE = 32 -- cells per tile side
local RAY_TOP = 700
local ROOF_HEIGHT = 6 -- studs above street level => building
local MIN_PART = 4 -- thinner parts (markings, poles, curbs) are not drawn
local MAX_COLORS = 44 -- building / plaza colours besides the fixed classes
local SAME_COLOR = 0.1 -- colours closer than this share a class
local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_-"
local SOURCE_LIMIT = 195000 -- ModuleScript.Source max is 200 000 characters

-- Fixed classes (ids used by MapController's legend). City colours get ids after these and
-- "nothing" is always the last one.
local PALETTE = {
    Color3.fromRGB(52, 104, 158), -- 1 water
    Color3.fromRGB(58, 60, 68), -- 2 road
    Color3.fromRGB(168, 166, 160), -- 3 pavement / plaza
    Color3.fromRGB(96, 146, 80), -- 4 grass
    Color3.fromRGB(196, 180, 130), -- 5 sand
    Color3.fromRGB(112, 106, 100), -- 6 rock
    Color3.fromRGB(44, 88, 56), -- 7 (unused)
    Color3.fromRGB(126, 134, 150), -- 8 building (legend)
}
local CLASS = { water = 1, road = 2, pavement = 3, grass = 4, sand = 5, rock = 6 }

local TERRAIN_CLASS = {
    [Enum.Material.Water] = CLASS.water,
    [Enum.Material.Asphalt] = CLASS.road,
    [Enum.Material.Concrete] = CLASS.pavement,
    [Enum.Material.Pavement] = CLASS.pavement,
    [Enum.Material.Cobblestone] = CLASS.pavement,
    [Enum.Material.Brick] = CLASS.pavement,
    [Enum.Material.Slate] = CLASS.pavement,
    [Enum.Material.Limestone] = CLASS.pavement,
    [Enum.Material.Sand] = CLASS.sand,
    [Enum.Material.Sandstone] = CLASS.sand,
    [Enum.Material.Rock] = CLASS.rock,
    [Enum.Material.Basalt] = CLASS.rock,
}

-- Folders / models (by name, anywhere in the map) that never show on the map.
local SKIP = {
    Forest = true, StreetLamps = true, StreetDetails = true, Zones = true, MetroEntrances = true, Bounds = true,
    Systems = true, ViolationSpots = true, DistantSkyline = true, BillboardPanel = true, BusStop = true,
}

-- Place names on the map: { path inside workspace.Map, label, where }. where = "center" or
-- "north" (upper edge, when the middle is taken by something else).
local LABELS = {
    { "HQ.TrafficWardenHQ_Plot", "City Center", "north" },
    { "Landmarks.SkylineTower", "Skyline Tower", "center" },
    { "Landmarks.CentralPark", "Keskuspuisto", "center" },
    { "Landmarks.Stadium", "City Arena", "center" },
    { "Landmarks.ClockPlaza", "Kellotori", "center" },
    { "Landmarks.WheelPark", "Maailmanpyörä", "center" },
    { "Landmarks.Supermarket", "City Market", "center" },
    { "Landmarks.PoliceStation", "Poliisi & hinausalue", "center" },
    { "Landmarks.Hospital", "Sairaala", "center" },
    { "Landmarks.FireStation", "Paloasema", "center" },
    { "Landmarks.School", "Koulu", "center" },
    { "Landmarks.GasStation", "Huoltoasema", "center" },
    { "Landmarks.ParkingGarage", "Pysäköintitalo", "center" },
    { "Landmarks.Roundabout", "Liikenneympyrä", "north" },
}

local function findPath(root, path)
    local node = root
    for name in string.gmatch(path, "[^%.]+") do
        node = node and node:FindFirstChild(name)
    end
    return node
end

-- Centre (X, Z) of everything under `node` (works for Folders, Models and Parts).
local function centerOf(node, where)
    local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
    local parts = node:GetDescendants()
    table.insert(parts, node)
    for _, part in parts do
        if part:IsA("BasePart") then
            minX, maxX = math.min(minX, part.Position.X), math.max(maxX, part.Position.X)
            minZ, maxZ = math.min(minZ, part.Position.Z), math.max(maxZ, part.Position.Z)
        end
    end
    if minX == math.huge then
        return nil
    end
    if node:IsA("BasePart") then
        minZ, maxZ = node.Position.Z - node.Size.Z / 2, node.Position.Z + node.Size.Z / 2
    end
    if where == "north" then
        return (minX + maxX) / 2, minZ + math.min((maxZ - minZ) * 0.12, 60) - 12
    end
    return (minX + maxX) / 2, (minZ + maxZ) / 2
end

-- Half size of the part's world-space bounding box.
local function worldHalf(part)
    local r, u, l, s = part.CFrame.RightVector, part.CFrame.UpVector, part.CFrame.LookVector, part.Size / 2
    return Vector3.new(
        math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
        math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
        math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
    )
end

local function collectParts(node, list)
    for _, child in node:GetChildren() do
        if SKIP[child.Name] or string.find(child.Name, "Tree") then
            continue
        end
        -- MeshParts are cars and props, Balls are tree tops.
        if child:IsA("BasePart") and not child:IsA("MeshPart") and child.Transparency < 0.7 then
            local ball = child:IsA("Part") and child.Shape == Enum.PartType.Ball
            local half = worldHalf(child)
            if not ball and math.min(half.X, half.Z) * 2 >= MIN_PART then
                table.insert(list, { Part = child, Half = half })
            end
        end
        collectParts(child, list)
    end
end

local function distance(a, b)
    return math.sqrt((a.R - b.R) ^ 2 + (a.G - b.G) ^ 2 + (a.B - b.B) ^ 2)
end

-- Fixed class of a ground part, or nil (= keep its own colour).
local function groundClass(part)
    local color, material = part.Color, part.Material
    if material == Enum.Material.Asphalt or math.max(color.R, color.G, color.B) < 0.34 then
        return CLASS.road
    elseif material == Enum.Material.Grass or material == Enum.Material.LeafyGrass or (color.G > color.R * 1.15 and color.G > color.B * 1.15) then
        return CLASS.grass
    elseif math.abs(color.R - color.B) < 0.1 and color.R > 0.5 then
        return CLASS.pavement
    end
    return nil
end

-- Greedy rectangle merge of one tile. Returns the tile's most common class (its background)
-- and records "x,y,w,h,c" (tile-local cells) for every other class.
local function mergeTile(grid, width, height, tx, ty)
    local x0, y0 = tx * TILE, ty * TILE
    local tw, th = math.min(TILE, width - x0), math.min(TILE, height - y0)
    local function cell(x, y)
        return grid[(y0 + y) * width + (x0 + x) + 1]
    end

    local counts = {}
    local background, best = 1, -1
    for y = 0, th - 1 do
        for x = 0, tw - 1 do
            local c = cell(x, y)
            counts[c] = (counts[c] or 0) + 1
            if counts[c] > best then
                background, best = c, counts[c]
            end
        end
    end

    local used = {}
    local records = {}
    for y = 0, th - 1 do
        for x = 0, tw - 1 do
            local c = cell(x, y)
            if c ~= background and not used[y * TILE + x] then
                local w = 1
                while x + w < tw and cell(x + w, y) == c and not used[y * TILE + x + w] do
                    w += 1
                end
                local h = 1
                local grow = true
                while grow and y + h < th do
                    for i = 0, w - 1 do
                        if cell(x + i, y + h) ~= c or used[(y + h) * TILE + x + i] then
                            grow = false
                            break
                        end
                    end
                    if grow then
                        h += 1
                    end
                end
                for yy = 0, h - 1 do
                    for xx = 0, w - 1 do
                        used[(y + yy) * TILE + x + xx] = true
                    end
                end
                for _, value in { x, y, w - 1, h - 1, c } do
                    table.insert(records, string.sub(ALPHABET, value + 1, value + 1))
                end
            end
        end
    end
    return background, records
end

-- Level 2 = 2x2 cells merged (majority vote), for the zoomed-out big map.
local function downsample(source, sourceWidth, sourceHeight)
    local w, h = math.ceil(sourceWidth / 2), math.ceil(sourceHeight / 2)
    local out = table.create(w * h, 1)
    for y = 0, h - 1 do
        for x = 0, w - 1 do
            local near, best, bestCount = {}, 1, 0
            for dy = 0, 1 do
                for dx = 0, 1 do
                    local sx, sy = x * 2 + dx, y * 2 + dy
                    if sx < sourceWidth and sy < sourceHeight then
                        local c = source[sy * sourceWidth + sx + 1]
                        near[c] = (near[c] or 0) + 1
                        if near[c] > bestCount then
                            best, bestCount = c, near[c]
                        end
                    end
                end
            end
            out[y * w + x + 1] = best
        end
    end
    return out, w, h
end

-- dryRun: returns the report without writing MapData.
function MapBaker.bake(dryRun)
    local map = Workspace:FindFirstChild("Map")
    assert(map, "workspace.Map not found")
    local streetY = map:GetAttribute("StreetY") or 282

    -- World rectangle: the Bounds walls.
    local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
    for _, wall in map.Bounds:GetChildren() do
        local half = worldHalf(wall)
        minX, maxX = math.min(minX, wall.Position.X - half.X), math.max(maxX, wall.Position.X + half.X)
        minZ, maxZ = math.min(minZ, wall.Position.Z - half.Z), math.max(maxZ, wall.Position.Z + half.Z)
    end
    local width, height = math.ceil((maxX - minX) / CELL), math.ceil((maxZ - minZ) / CELL)

    -- Terrain.
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { Workspace.Terrain }
    params.IgnoreWater = false
    local grid = table.create(width * height, 0) -- class id, or 0 = own colour in `colors`
    local tops = table.create(width * height, -math.huge)
    local colors = {}
    for y = 0, height - 1 do
        for x = 0, width - 1 do
            local origin = Vector3.new(minX + (x + 0.5) * CELL, RAY_TOP, minZ + (y + 0.5) * CELL)
            local hit = Workspace:Raycast(origin, Vector3.new(0, -RAY_TOP, 0), params)
            local index = y * width + x + 1
            grid[index] = if hit then TERRAIN_CLASS[hit.Material] or CLASS.grass else CLASS.grass
            tops[index] = if hit then hit.Position.Y else -math.huge
        end
        if y % 16 == 0 then
            task.wait()
        end
    end

    -- Parts, highest on top.
    local parts = {}
    collectParts(map, parts)
    for number, entry in parts do
        local part, half = entry.Part, entry.Half
        local frame, position, size = part.CFrame, part.Position, part.Size / 2
        local cylinder = part:IsA("Part") and part.Shape == Enum.PartType.Cylinder and math.abs(frame.RightVector.Y) > 0.9
        local roof = position.Y + half.Y - streetY > ROOF_HEIGHT and part.Material ~= Enum.Material.Asphalt
        local class = if roof then nil else groundClass(part)
        local up = frame:VectorToObjectSpace(Vector3.yAxis)
        local x1 = math.max(math.ceil((position.X - half.X - minX) / CELL - 0.5), 0)
        local x2 = math.min(math.floor((position.X + half.X - minX) / CELL - 0.5), width - 1)
        local y1 = math.max(math.ceil((position.Z - half.Z - minZ) / CELL - 0.5), 0)
        local y2 = math.min(math.floor((position.Z + half.Z - minZ) / CELL - 0.5), height - 1)
        for y = y1, y2 do
            for x = x1, x2 do
                local point = frame:PointToObjectSpace(Vector3.new(minX + (x + 0.5) * CELL, position.Y, minZ + (y + 0.5) * CELL))
                -- Where the vertical line through the cell leaves the box.
                local near, far = -math.huge, math.huge
                for _, axis in { "X", "Y", "Z" } do
                    if math.abs(up[axis]) < 1e-4 then
                        if math.abs(point[axis]) > size[axis] + 0.01 then
                            near, far = 1, 0
                            break
                        end
                    else
                        local a, b = (-size[axis] - point[axis]) / up[axis], (size[axis] - point[axis]) / up[axis]
                        near, far = math.max(near, math.min(a, b)), math.min(far, math.max(a, b))
                    end
                end
                if near <= far and not (cylinder and point.Y ^ 2 + point.Z ^ 2 > size.Y ^ 2) then
                    local index = y * width + x + 1
                    if position.Y + far > tops[index] then
                        tops[index] = position.Y + far
                        grid[index] = class or 0
                        colors[index] = if class then nil else part.Color
                    end
                end
            end
        end
        if number % 400 == 0 then
            task.wait()
        end
    end

    -- City colours -> classes: the most common ones first, similar ones share a class.
    local counts, order = {}, {}
    for _, color in colors do
        local hex = color:ToHex()
        if not counts[hex] then
            counts[hex] = 0
            table.insert(order, hex)
        end
        counts[hex] += 1
    end
    table.sort(order, function(a, b)
        return if counts[a] == counts[b] then a < b else counts[a] > counts[b]
    end)
    local palette = table.clone(PALETTE)
    local fixed = #palette
    local classOf = {}
    for _, hex in order do
        local color = Color3.fromHex(hex)
        local best, bestDistance = nil, math.huge
        for id = fixed + 1, #palette do
            local d = distance(color, palette[id])
            if d < bestDistance then
                best, bestDistance = id, d
            end
        end
        if best == nil or (bestDistance > SAME_COLOR and #palette - fixed < MAX_COLORS) then
            table.insert(palette, color)
            best = #palette
        end
        classOf[hex] = best
    end
    for index, color in colors do
        grid[index] = classOf[color:ToHex()]
    end
    table.insert(palette, Color3.fromRGB(28, 32, 38)) -- nothing

    -- Smooth: a cell takes the class that fills at least 6 of the 9 cells around it.
    local smoothed = table.clone(grid)
    for y = 1, height - 2 do
        for x = 1, width - 2 do
            local index = y * width + x + 1
            local near = {}
            for dy = -1, 1 do
                for dx = -1, 1 do
                    local c = grid[index + dy * width + dx]
                    near[c] = (near[c] or 0) + 1
                    if near[c] >= 6 then
                        smoothed[index] = c
                    end
                end
            end
        end
        if y % 32 == 0 then
            task.wait()
        end
    end

    local levelSource, report = {}, {}
    local levelGrid, levelWidth, levelHeight, levelCell = smoothed, width, height, CELL
    for _ = 1, 2 do
        local lines, rects = {}, 0
        for ty = 0, math.ceil(levelHeight / TILE) - 1 do
            for tx = 0, math.ceil(levelWidth / TILE) - 1 do
                local background, records = mergeTile(levelGrid, levelWidth, levelHeight, tx, ty)
                rects += #records / 5
                table.insert(lines, string.format("%d,%d,%d:%s", tx, ty, background, table.concat(records)))
            end
        end
        table.insert(report, rects .. " rects")
        table.insert(levelSource, string.format(
            "        {\n            CellSize = %d,\n            Cells = Vector2.new(%d, %d),\n            Tiles = [==[\n%s\n]==],\n        },",
            levelCell, levelWidth, levelHeight, table.concat(lines, "\n")
        ))
        levelGrid, levelWidth, levelHeight = downsample(levelGrid, levelWidth, levelHeight)
        levelCell *= 2
    end

    local labels = {}
    for _, entry in LABELS do
        local node = findPath(map, entry[1])
        local x, z
        if node then
            x, z = centerOf(node, entry[3])
        end
        if x then
            table.insert(labels, string.format("        { Text = %q, X = %d, Z = %d },", entry[2], math.floor(x), math.floor(z)))
        end
    end

    local paletteSource = {}
    for _, color in palette do
        table.insert(paletteSource, string.format(
            "        Color3.fromRGB(%d, %d, %d),",
            math.round(color.R * 255), math.round(color.G * 255), math.round(color.B * 255)
        ))
    end

    local sourceText = table.concat({
        "--!strict",
        "--[[",
        "    AUTO-GENERATED by ServerStorage.Tools.MapBaker on " .. os.date("!%Y-%m-%d %H:%M") .. " UTC. Do not edit by hand.",
        "    Re-bake after changing the map (command bar): require(game.ServerStorage.Tools.MapBaker).bake()",
        "",
        "    Levels[1] is full detail, Levels[2] half resolution (for the zoomed-out big map).",
        "    Tiles: one line per tile \"tx,ty,background:RECTS\". RECTS = 5 characters per rectangle,",
        "    each an index into Alphabet: x, y (cells inside the tile), width-1, height-1, class (Palette index).",
        "    World X = Origin.X + cellX * CellSize, world Z = Origin.Y + cellY * CellSize.",
        "]]",
        "",
        "return {",
        string.format("    Origin = Vector2.new(%.1f, %.1f), -- world X, Z of cell (0, 0)", minX, minZ),
        string.format("    Size = Vector2.new(%d, %d), -- studs", width * CELL, height * CELL),
        "    TileCells = " .. TILE .. ",",
        "    Alphabet = \"" .. ALPHABET .. "\",",
        "    Palette = {",
        table.concat(paletteSource, "\n"),
        "    },",
        "    Labels = {",
        table.concat(labels, "\n"),
        "    },",
        "    Levels = {",
        table.concat(levelSource, "\n"),
        "    },",
        "    Buildings = \"\", -- buildings are part of the levels",
        "}",
        "",
    }, "\n")

    local text = string.format(
        "[MapBaker] %dx%d cells (%d studs), %d parts, %s, %d colours, %d KB",
        width, height, CELL, #parts, table.concat(report, " / "), #palette, #sourceText // 1024
    )
    if dryRun then
        return text
    end
    if #sourceText >= SOURCE_LIMIT then
        error(text .. " - too big, raise CELL")
    end

    local shared = ReplicatedStorage:WaitForChild("Shared")
    local target = shared:FindFirstChild("MapData") or Instance.new("ModuleScript")
    target.Name = "MapData"
    target.Source = sourceText
    target.Parent = shared
    print(text)
    return text
end

return MapBaker
