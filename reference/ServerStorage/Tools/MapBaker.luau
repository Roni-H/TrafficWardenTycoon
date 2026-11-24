--!nonstrict
--[[
    MapBaker - edit-time tool that bakes the city into ReplicatedStorage.Shared.MapData
    for the minimap and the big map (MapController).

    The client can't draw the map from the live world: with StreamingEnabled it only has
    the area around the player. So the map is "photographed" once from above here:
      1. a raycast grid (CellSize studs) classifies the ground of every cell: water, road,
         pavement, grass, HQ plot ... (district buildings are ignored by the rays)
      1b. every building in workspace.Map.Districts becomes one footprint rectangle
         (its bounding box, rotation included) - crisp and cheap compared to roof pixels
      2. single stray cells are smoothed away, then cells are merged into rectangles
         inside 32x32-cell tiles
      3. the result is written as a compact string into MapData (plus place labels):
         each rectangle is 5 characters of ALPHABET (x, y, w-1, h-1, class)

    Re-bake after editing the map. In the Studio command bar:
        require(game.ServerStorage.Tools.MapBaker).bake()
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MapBaker = {}

local CELL = 6 -- studs per cell
local TILE = 32 -- cells per tile side
local RAY_TOP = 700
local BUILDING_HEIGHT = 5 -- studs above street level => building
local TALL_HEIGHT = 22 -- studs above street level => tall building
local ALPHABET = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz_-"
local SOURCE_LIMIT = 195000 -- ModuleScript.Source max is 200 000 characters

-- Index = class id used in MapData. Keep in sync with CLASS below.
local PALETTE = {
    Color3.fromRGB(52, 104, 158), -- 1 water
    Color3.fromRGB(50, 54, 62), -- 2 road
    Color3.fromRGB(108, 114, 124), -- 3 pavement / plaza
    Color3.fromRGB(72, 126, 78), -- 4 grass
    Color3.fromRGB(196, 180, 130), -- 5 sand
    Color3.fromRGB(112, 106, 100), -- 6 rock
    Color3.fromRGB(44, 88, 56), -- 7 forest
    Color3.fromRGB(190, 178, 162), -- 8 building, low
    Color3.fromRGB(160, 152, 146), -- 9 building, tall
    Color3.fromRGB(160, 152, 146), -- 10 (unused, kept so class ids stay stable)
    Color3.fromRGB(58, 108, 196), -- 11 company HQ plot
    Color3.fromRGB(28, 32, 38), -- 12 nothing (outside the world)
}
local CLASS = {
    water = 1, road = 2, pavement = 3, grass = 4, sand = 5, rock = 6, forest = 7,
    buildingLow = 8, buildingMid = 9, buildingTall = 10, hq = 11, void = 12,
}

local TERRAIN_CLASS = {
    [Enum.Material.Water] = CLASS.water,
    [Enum.Material.Asphalt] = CLASS.road,
    [Enum.Material.Concrete] = CLASS.pavement,
    [Enum.Material.Pavement] = CLASS.pavement,
    [Enum.Material.Cobblestone] = CLASS.pavement,
    [Enum.Material.Brick] = CLASS.pavement,
    [Enum.Material.Slate] = CLASS.pavement,
    [Enum.Material.Limestone] = CLASS.pavement,
    [Enum.Material.Grass] = CLASS.grass,
    [Enum.Material.LeafyGrass] = CLASS.grass,
    [Enum.Material.Ground] = CLASS.grass,
    [Enum.Material.Mud] = CLASS.grass,
    [Enum.Material.Sand] = CLASS.sand,
    [Enum.Material.Sandstone] = CLASS.sand,
    [Enum.Material.Rock] = CLASS.rock,
    [Enum.Material.Basalt] = CLASS.rock,
}

-- Place names on the map: { path inside workspace.Map, label, where }.
-- where = "center" (middle of the thing) or "north" (upper edge, for big districts whose
-- middle is taken by something else). Don't label things that surround others (they
-- would land in the middle of what they surround).
local LABELS = {
    { "Districts.OldTown", "Vanhakaupunki", "north" },
    { "Landmarks.MarketSquare", "Kauppatori", "center" },
    { "HQ.TrafficWardenHQ_Plot", "City Center", "north" },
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

-- Things that should never show on the map (props, markings, invisible walls ...).
local function buildIgnoreList(map)
    local ignore = {}
    for _, path in { "Landmarks.Trees", "Landmarks.StreetLamps", "Landmarks.Zones", "Bounds", "Districts" } do
        local node = findPath(map, path)
        if node then
            table.insert(ignore, node)
        end
    end
    for _, name in { "CompanyOffice", "CitySpawn", "Violations", "SpawnLocation" } do
        local node = Workspace:FindFirstChild(name)
        if node then
            table.insert(ignore, node)
        end
    end
    for _, part in map:GetDescendants() do
        if part:IsA("BasePart") and (part.Transparency >= 0.9 or math.max(part.Size.X, part.Size.Z) < 3) then
            table.insert(ignore, part)
        end
    end
    return ignore
end

local function classifyPart(part, hitY, streetY, map)
    if part.Name == "TrafficWardenHQ_Plot" then
        return CLASS.hq
    end
    local skyline = map:FindFirstChild("Skyline")
    if skyline and part:IsDescendantOf(skyline) then
        return CLASS.forest
    end
    local height = hitY - streetY
    if height > BUILDING_HEIGHT then
        return if height < TALL_HEIGHT then CLASS.buildingLow else CLASS.buildingMid
    end
    local material = part.Material
    if material == Enum.Material.Water or material == Enum.Material.Glass and part.Color.B > part.Color.R then
        return CLASS.water
    end
    if material == Enum.Material.Grass or material == Enum.Material.LeafyGrass then
        return CLASS.grass
    end
    if material == Enum.Material.Asphalt then
        return CLASS.road
    end
    local color = part.Color
    if math.max(color.R, color.G, color.B) < 0.25 then
        return CLASS.road
    end
    return CLASS.pavement
end

-- Greedy rectangle merge of one tile. Returns records "x,y,w,h,c" (tile-local cells)
-- for every class except the tile's most common one (drawn as the tile background).
local function mergeTile(grid, width, height, tx, ty)
    local x0, y0 = tx * TILE, ty * TILE
    local tw, th = math.min(TILE, width - x0), math.min(TILE, height - y0)

    local counts = {}
    for y = 0, th - 1 do
        for x = 0, tw - 1 do
            local c = grid[(y0 + y) * width + (x0 + x) + 1]
            counts[c] = (counts[c] or 0) + 1
        end
    end
    local background, best = CLASS.void, -1
    for c, n in counts do
        if n > best then
            background, best = c, n
        end
    end

    local used = {}
    local records = {}
    local function cell(x, y)
        return grid[(y0 + y) * width + (x0 + x) + 1]
    end
    for y = 0, th - 1 do
        for x = 0, tw - 1 do
            local key = y * TILE + x
            local c = cell(x, y)
            if c ~= background and not used[key] then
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
                table.insert(records, string.sub(ALPHABET, x + 1, x + 1)
                    .. string.sub(ALPHABET, y + 1, y + 1)
                    .. string.sub(ALPHABET, w, w)
                    .. string.sub(ALPHABET, h, h)
                    .. string.sub(ALPHABET, c + 1, c + 1))
            end
        end
    end
    return background, records
end

function MapBaker.bake()
    local map = Workspace:FindFirstChild("Map")
    assert(map, "workspace.Map not found")
    local streetY = map:GetAttribute("StreetY") or 282

    -- World rectangle: the Bounds walls if present, else the map's bounding box.
    local minX, minZ, maxX, maxZ = math.huge, math.huge, -math.huge, -math.huge
    local bounds = map:FindFirstChild("Bounds")
    local source = if bounds and #bounds:GetChildren() > 0 then bounds:GetChildren() else { map }
    for _, item in source do
        local cf, size
        if item:IsA("BasePart") then
            cf, size = item.CFrame, item.Size
        else
            cf, size = item:GetBoundingBox()
        end
        minX = math.min(minX, cf.Position.X - size.X / 2)
        maxX = math.max(maxX, cf.Position.X + size.X / 2)
        minZ = math.min(minZ, cf.Position.Z - size.Z / 2)
        maxZ = math.max(maxZ, cf.Position.Z + size.Z / 2)
    end
    local width = math.ceil((maxX - minX) / CELL)
    local height = math.ceil((maxZ - minZ) / CELL)

    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.FilterDescendantsInstances = buildIgnoreList(map)
    params.IgnoreWater = false

    local grid = table.create(width * height, CLASS.void)
    local started = os.clock()
    for y = 0, height - 1 do
        local z = minZ + (y + 0.5) * CELL
        for x = 0, width - 1 do
            local worldX = minX + (x + 0.5) * CELL
            local hit = Workspace:Raycast(Vector3.new(worldX, RAY_TOP, z), Vector3.new(0, -RAY_TOP, 0), params)
            local class = CLASS.void
            if hit then
                if hit.Instance:IsA("Terrain") then
                    class = TERRAIN_CLASS[hit.Material] or CLASS.grass
                else
                    class = classifyPart(hit.Instance, hit.Position.Y, streetY, map)
                end
            end
            grid[y * width + x + 1] = class
        end
        if y % 8 == 0 then
            task.wait()
        end
    end
    local rayTime = os.clock() - started

    -- Smooth (3x3 majority): a cell takes the class that fills at least 5 of the 9 cells
    -- around it. Removes cars, chimneys and jagged edges - cleaner map, fewer rectangles.
    local smoothed = table.clone(grid)
    for y = 1, height - 2 do
        for x = 1, width - 2 do
            local index = y * width + x + 1
            local counts = {}
            local best, bestCount = grid[index], 0
            for dy = -1, 1 do
                for dx = -1, 1 do
                    local c = grid[index + dy * width + dx]
                    counts[c] = (counts[c] or 0) + 1
                    if counts[c] > bestCount then
                        best, bestCount = c, counts[c]
                    end
                end
            end
            if bestCount >= 5 then
                smoothed[index] = best
            end
        end
        if y % 32 == 0 then
            task.wait()
        end
    end
    grid = smoothed

    -- Level of detail: level 1 = full grid, level 2 = 2x2 cells merged (majority vote),
    -- used by the big map when zoomed out so it never draws every rectangle at once.
    local function downsample(source, sourceWidth, sourceHeight)
        local w, h = math.ceil(sourceWidth / 2), math.ceil(sourceHeight / 2)
        local out = table.create(w * h, CLASS.void)
        for y = 0, h - 1 do
            for x = 0, w - 1 do
                local counts, best, bestCount = {}, CLASS.void, 0
                for dy = 0, 1 do
                    for dx = 0, 1 do
                        local sx, sy = x * 2 + dx, y * 2 + dy
                        if sx < sourceWidth and sy < sourceHeight then
                            local c = source[sy * sourceWidth + sx + 1]
                            counts[c] = (counts[c] or 0) + 1
                            -- Ties prefer buildings, so streets of houses stay visible.
                            if counts[c] > bestCount or (counts[c] == bestCount and c >= CLASS.buildingLow and c <= CLASS.buildingTall) then
                                best, bestCount = c, counts[c]
                            end
                        end
                    end
                end
                out[y * w + x + 1] = best
            end
        end
        return out, w, h
    end

    local function encode(levelGrid, levelWidth, levelHeight)
        local tilesX, tilesY = math.ceil(levelWidth / TILE), math.ceil(levelHeight / TILE)
        local lines, rectCount = {}, 0
        for ty = 0, tilesY - 1 do
            for tx = 0, tilesX - 1 do
                local background, records = mergeTile(levelGrid, levelWidth, levelHeight, tx, ty)
                rectCount += #records
                table.insert(lines, string.format("%d,%d,%d:%s", tx, ty, background, table.concat(records)))
            end
        end
        return table.concat(lines, "\n"), rectCount, tilesX * tilesY
    end

    local levels = {}
    local levelGrid, levelWidth, levelHeight, levelCell = grid, width, height, CELL
    for level = 1, 2 do
        local tiles, rects, tileCount = encode(levelGrid, levelWidth, levelHeight)
        table.insert(levels, { Cell = levelCell, Width = levelWidth, Height = levelHeight, Tiles = tiles, Rects = rects, TileCount = tileCount })
        levelGrid, levelWidth, levelHeight = downsample(levelGrid, levelWidth, levelHeight)
        levelCell *= 2
    end

    -- Building footprints: every Model (or Part) directly inside a district folder.
    -- Record = "x,z,w,d,rot,class" in studs from Origin, rot in degrees.
    local buildings = {}
    local districts = map:FindFirstChild("Districts")
    local function addBuilding(item)
        local cf, size
        if item:IsA("Model") then
            cf, size = item:GetBoundingBox()
        elseif item:IsA("BasePart") then
            cf, size = item.CFrame, item.Size
        else
            for _, child in item:GetChildren() do
                addBuilding(child)
            end
            return
        end
        if math.max(size.X, size.Z) < 4 then
            return
        end
        local look = cf.LookVector
        local rotation = math.deg(math.atan2(look.X, -look.Z))
        local roof = cf.Position.Y + size.Y / 2 - streetY
        local class = if roof < TALL_HEIGHT then CLASS.buildingLow else CLASS.buildingMid
        table.insert(buildings, string.format(
            "%.1f,%.1f,%.1f,%.1f,%d,%d",
            cf.Position.X - minX, cf.Position.Z - minZ, size.X, size.Z, math.floor(rotation + 0.5), class
        ))
    end
    if districts then
        for _, district in districts:GetChildren() do
            for _, item in district:GetChildren() do
                addBuilding(item)
            end
        end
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

    local palette = {}
    for _, color in PALETTE do
        table.insert(palette, string.format("        Color3.fromRGB(%d, %d, %d),", math.floor(color.R * 255 + 0.5), math.floor(color.G * 255 + 0.5), math.floor(color.B * 255 + 0.5)))
    end

    local levelSource = {}
    for _, level in levels do
        table.insert(levelSource, string.format("        {\n            CellSize = %d,\n            Cells = Vector2.new(%d, %d),\n            Tiles = [==[\n%s\n]==],\n        },", level.Cell, level.Width, level.Height, level.Tiles))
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
        table.concat(palette, "\n"),
        "    },",
        "    Labels = {",
        table.concat(labels, "\n"),
        "    },",
        "    Levels = {",
        table.concat(levelSource, "\n"),
        "    },",
        "    -- Building footprints: \"x,z,width,depth,rotationDeg,class;...\" (centre in studs from Origin).",
        "    Buildings = [==[" .. table.concat(buildings, ";") .. "]==],",
        "}",
        "",
    }, "\n")

    if #sourceText >= SOURCE_LIMIT then
        error(string.format("MapData would be %d characters (limit %d) - raise CELL", #sourceText, SOURCE_LIMIT))
    end

    local shared = ReplicatedStorage:WaitForChild("Shared")
    local target = shared:FindFirstChild("MapData") or Instance.new("ModuleScript")
    target.Name = "MapData"
    target.Source = sourceText
    target.Parent = shared

    local report = string.format(
        "[MapBaker] %dx%d cells (%d studs), detail %d rects in %d tiles, overview %d rects in %d tiles, %d buildings, %d KB, raycasts %.1f s",
        width, height, CELL, levels[1].Rects, levels[1].TileCount, levels[2].Rects, levels[2].TileCount, #buildings, #sourceText // 1024, rayTime
    )
    print(report)
    return report
end

return MapBaker
