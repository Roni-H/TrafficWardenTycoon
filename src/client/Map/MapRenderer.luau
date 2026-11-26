--!nonstrict
--[[
    MapRenderer - draws the baked city (Shared.MapData) inside a clipping Frame.

    The map is split into tiles. Only tiles that intersect the view are created (lazily,
    a few per frame) and shown; zoomed out, the coarser level of detail is used so the
    big map never draws every rectangle at once.

        local view = MapRenderer.new(viewportFrame, { DetailMinPixelsPerStud = 1.5 })
        view:setView(worldX, worldZ, pixelsPerStud)   -- centre of the view + zoom
        view:worldToView(x, z)   -> Vector2 (pixels inside the viewport)
        view:viewToWorld(px, py) -> Vector2 (world X, Z)

    The viewport may sit under UIScales (e.g. the phone): sizes are measured in its own
    unscaled pixels.

    Areas the player's company has not opened yet (ClientState Company.UnlockedAreas) are
    covered in grey; big views also name them with the level they open at.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MapData = require(Shared:WaitForChild("MapData"))
local CityAreas = require(Shared:WaitForChild("CityAreas"))
local Config = require(Shared:WaitForChild("Config"))
local Locale = require(Shared:WaitForChild("Locale"))
local ClientState = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("ClientState"))

local LOCK_COLOR = Color3.fromRGB(70, 72, 80)
local LOCK_LABEL_FROM = 420 -- views at least this wide (unscaled px) name the locked areas
local AREA_LEVEL = {}
for _, area in Config.Company.Areas do
    AREA_LEVEL[area.Id] = area.UnlockLevel
end

local TILE = MapData.TileCells
local VOID_CLASS = #MapData.Palette
local MAX_NEW_TILES_PER_UPDATE = 6

local CHAR_VALUE = {}
for i = 1, #MapData.Alphabet do
    CHAR_VALUE[string.byte(MapData.Alphabet, i)] = i - 1
end

-- Building footprints (studs from Origin), parsed once.
local BUILDINGS = {}
for x, z, w, d, rotation, class in string.gmatch(MapData.Buildings or "", "([%d%.%-]+),([%d%.%-]+),([%d%.]+),([%d%.]+),(%-?%d+),(%d+)") do
    table.insert(BUILDINGS, {
        X = tonumber(x),
        Z = tonumber(z),
        W = tonumber(w),
        D = tonumber(d),
        Rotation = tonumber(rotation),
        Class = tonumber(class),
    })
end

-- Parse each level once (shared by every renderer).
local LEVELS = {}
for index, level in MapData.Levels do
    local tiles = {}
    for line in string.gmatch(level.Tiles, "[^\n]+") do
        local tx, ty, background, rects = string.match(line, "^(%d+),(%d+),(%d+):(.*)$")
        if tx then
            tiles[tx .. "," .. ty] = {
                X = tonumber(tx),
                Y = tonumber(ty),
                Background = tonumber(background),
                Rects = rects,
            }
        end
    end
    -- Each building is drawn by the tile that holds its centre.
    local tileStuds = level.CellSize * TILE
    for _, building in BUILDINGS do
        local tile = tiles[math.floor(building.X / tileStuds) .. "," .. math.floor(building.Z / tileStuds)]
        if tile then
            tile.Buildings = tile.Buildings or {}
            table.insert(tile.Buildings, building)
        end
    end
    LEVELS[index] = {
        CellSize = level.CellSize,
        Cells = level.Cells,
        TilesX = math.ceil(level.Cells.X / TILE),
        TilesY = math.ceil(level.Cells.Y / TILE),
        Tiles = tiles,
    }
end

local MapRenderer = {}
MapRenderer.__index = MapRenderer
MapRenderer.Data = MapData

function MapRenderer.new(viewport, options)
    options = options or {}
    local self = setmetatable({}, MapRenderer)
    self.Viewport = viewport
    self.DetailMinPixelsPerStud = options.DetailMinPixelsPerStud or 0
    self.Levels = {}
    self.Center = Vector2.zero
    self.PixelsPerStud = 1
    viewport.BackgroundColor3 = MapData.Palette[VOID_CLASS]
    self.LockFrames = {}
    return self
end

-- Grey cover over every area that is still locked.
function MapRenderer:_drawLocks()
    local company = ClientState.get("Company")
    local unlocked = type(company) == "table" and company.UnlockedAreas
    if not self.LockLayer then
        local layer = Instance.new("Frame")
        layer.Name = "LockedAreas"
        layer.BackgroundTransparency = 1
        layer.Size = UDim2.fromScale(1, 1)
        layer.ZIndex = 3
        layer.Parent = self.Viewport
        self.LockLayer = layer
    end
    local viewSize = self:viewSize()
    -- nothing moved and nothing opened: the covers are already right
    if self.LockUnlocked == unlocked and self.LockCenter == self.Center and self.LockZoom == self.PixelsPerStud
        and self.LockSize == viewSize and self.LockLanguage == Locale.language() then
        return
    end
    self.LockUnlocked, self.LockCenter, self.LockZoom, self.LockSize, self.LockLanguage = unlocked, self.Center, self.PixelsPerStud, viewSize, Locale.language()
    local labels = viewSize.X >= LOCK_LABEL_FROM
    local seen = {}
    local minX, maxX = MapData.Origin.X, MapData.Origin.X + MapData.Size.X
    local minZ, maxZ = MapData.Origin.Y, MapData.Origin.Y + MapData.Size.Y
    for _, id in CityAreas.Order do
        if type(unlocked) ~= "table" or unlocked[id] then
            continue
        end
        for index, rect in CityAreas.Rects[id] do
            local x1, x2 = math.clamp(rect.X1, minX, maxX), math.clamp(rect.X2, minX, maxX)
            local z1, z2 = math.clamp(rect.Z1, minZ, maxZ), math.clamp(rect.Z2, minZ, maxZ)
            if x2 - x1 <= 0 or z2 - z1 <= 0 then
                continue
            end
            local key = id .. index
            seen[key] = true
            local frame = self.LockFrames[key]
            if not frame then
                frame = Instance.new("Frame")
                frame.Name = "Locked_" .. key
                frame.BackgroundColor3 = LOCK_COLOR
                frame.BackgroundTransparency = 0.25
                frame.BorderSizePixel = 0
                frame.ZIndex = 3
                local stroke = Instance.new("UIStroke")
                stroke.Color = Color3.fromRGB(150, 154, 166)
                stroke.Thickness = 1.5
                stroke.Transparency = 0.3
                stroke.Parent = frame
                local label = Instance.new("TextLabel")
                label.Name = "Label"
                label.AnchorPoint = Vector2.new(0.5, 0.5)
                label.Position = UDim2.fromScale(0.5, 0.5)
                label.Size = UDim2.fromOffset(240, 26)
                label.BackgroundColor3 = Color3.fromRGB(24, 26, 32)
                label.BackgroundTransparency = 0.15
                label.Font = Enum.Font.GothamBlack
                label.TextSize = 14
                label.TextColor3 = Color3.fromRGB(225, 228, 235)
                label.ZIndex = 3
                local corner = Instance.new("UICorner")
                corner.CornerRadius = UDim.new(0, 13)
                corner.Parent = label
                label.Parent = frame
                frame.Parent = self.LockLayer
                self.LockFrames[key] = frame
            end
            local p1, p2 = self:worldToView(x1, z1), self:worldToView(x2, z2)
            frame.Position = UDim2.fromOffset(math.min(p1.X, p2.X), math.min(p1.Y, p2.Y))
            frame.Size = UDim2.fromOffset(math.abs(p2.X - p1.X), math.abs(p2.Y - p1.Y))
            frame.Visible = true
            local label = frame.Label
            label.Visible = labels and index == 1 and frame.Size.X.Offset > 140 and frame.Size.Y.Offset > 40
            if label.Visible then
                label.Text = Locale.get("citymap.locked", { name = Locale.get("area." .. id), level = AREA_LEVEL[id] or "?" })
            end
        end
    end
    for key, frame in self.LockFrames do
        if not seen[key] then
            frame.Visible = false
        end
    end
end

function MapRenderer:_level(index)
    local state = self.Levels[index]
    if state then
        return state
    end
    local canvas = Instance.new("Frame")
    canvas.Name = "MapLevel" .. index
    canvas.BackgroundTransparency = 1
    canvas.Size = UDim2.fromOffset(0, 0)
    canvas.ZIndex = 1
    local scale = Instance.new("UIScale")
    scale.Parent = canvas
    -- Backgrounds overlap their neighbours by one cell to hide sub-pixel seams; rectangles
    -- live in a layer above so an overlap never covers them.
    local backgrounds = Instance.new("Frame")
    backgrounds.Name = "Backgrounds"
    backgrounds.BackgroundTransparency = 1
    backgrounds.Parent = canvas
    local rects = Instance.new("Frame")
    rects.Name = "Rects"
    rects.BackgroundTransparency = 1
    rects.Parent = canvas
    canvas.Parent = self.Viewport

    state = { Canvas = canvas, Scale = scale, Backgrounds = backgrounds, RectLayer = rects, Tiles = {} }
    self.Levels[index] = state
    return state
end

local function buildTile(state, level, tile)
    local x0, y0 = tile.X * TILE, tile.Y * TILE
    local width = math.min(TILE, level.Cells.X - x0)
    local height = math.min(TILE, level.Cells.Y - y0)
    local palette = MapData.Palette

    local background = Instance.new("Frame")
    background.BorderSizePixel = 0
    background.BackgroundColor3 = palette[tile.Background] or palette[VOID_CLASS]
    background.Position = UDim2.fromOffset(x0, y0)
    background.Size = UDim2.fromOffset(width + (if tile.X < level.TilesX - 1 then 1 else 0), height + (if tile.Y < level.TilesY - 1 then 1 else 0))

    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.Position = UDim2.fromOffset(x0, y0)
    holder.Size = UDim2.fromOffset(width, height)
    local rects = tile.Rects
    for i = 1, #rects, 5 do
        local b1, b2, b3, b4, b5 = string.byte(rects, i, i + 4)
        local frame = Instance.new("Frame")
        frame.BorderSizePixel = 0
        frame.BackgroundColor3 = palette[CHAR_VALUE[b5]]
        frame.Position = UDim2.fromOffset(CHAR_VALUE[b1], CHAR_VALUE[b2])
        frame.Size = UDim2.fromOffset(CHAR_VALUE[b3] + 1, CHAR_VALUE[b4] + 1)
        frame.Parent = holder
    end
    -- Buildings on top of the ground, in cells relative to the tile.
    local cell = level.CellSize
    for _, building in tile.Buildings or {} do
        local frame = Instance.new("Frame")
        frame.BorderSizePixel = 0
        frame.AnchorPoint = Vector2.new(0.5, 0.5)
        frame.BackgroundColor3 = palette[building.Class]
        frame.Position = UDim2.fromOffset(building.X / cell - x0, building.Z / cell - y0)
        frame.Size = UDim2.fromOffset(building.W / cell, building.D / cell)
        frame.Rotation = building.Rotation
        frame.ZIndex = 2
        frame.Parent = holder
    end

    background.Parent = state.Backgrounds
    holder.Parent = state.RectLayer
    return { Background = background, Holder = holder }
end

-- Size of the viewport in its own (unscaled) pixels: AbsoluteSize divided by every
-- UIScale above it.
function MapRenderer:viewSize()
    local scale = 1
    local node = self.Viewport
    while node and node:IsA("GuiBase2d") do
        local uiScale = node:FindFirstChildOfClass("UIScale")
        if uiScale then
            scale *= uiScale.Scale
        end
        node = node.Parent
    end
    return self.Viewport.AbsoluteSize / math.max(scale, 0.001)
end

function MapRenderer:setView(centerX, centerZ, pixelsPerStud)
    self.Center = Vector2.new(centerX, centerZ)
    self.PixelsPerStud = pixelsPerStud

    local levelIndex = if #LEVELS > 1 and pixelsPerStud < self.DetailMinPixelsPerStud then 2 else 1
    local level = LEVELS[levelIndex]
    local state = self:_level(levelIndex)
    for index, other in self.Levels do
        other.Canvas.Visible = index == levelIndex
    end

    local viewSize = self:viewSize()
    local cellPixels = pixelsPerStud * level.CellSize
    local originX = viewSize.X / 2 + (MapData.Origin.X - centerX) * pixelsPerStud
    local originY = viewSize.Y / 2 + (MapData.Origin.Y - centerZ) * pixelsPerStud
    state.Scale.Scale = cellPixels
    state.Canvas.Position = UDim2.fromOffset(originX, originY)

    -- Tiles inside the view.
    local tilePixels = cellPixels * TILE
    local tx0 = math.max(0, math.floor(-originX / tilePixels))
    local tx1 = math.min(level.TilesX - 1, math.floor((viewSize.X - originX) / tilePixels))
    local ty0 = math.max(0, math.floor(-originY / tilePixels))
    local ty1 = math.min(level.TilesY - 1, math.floor((viewSize.Y - originY) / tilePixels))

    for key, built in state.Tiles do
        local tile = level.Tiles[key]
        local visible = tile.X >= tx0 and tile.X <= tx1 and tile.Y >= ty0 and tile.Y <= ty1
        built.Background.Visible = visible
        built.Holder.Visible = visible
    end
    local created = 0
    for ty = ty0, ty1 do
        for tx = tx0, tx1 do
            local key = tx .. "," .. ty
            if not state.Tiles[key] and level.Tiles[key] and created < MAX_NEW_TILES_PER_UPDATE then
                state.Tiles[key] = buildTile(state, level, level.Tiles[key])
                created += 1
            end
        end
    end
    self:_drawLocks()
end

function MapRenderer:worldToView(x, z)
    local viewSize = self:viewSize()
    return Vector2.new(
        viewSize.X / 2 + (x - self.Center.X) * self.PixelsPerStud,
        viewSize.Y / 2 + (z - self.Center.Y) * self.PixelsPerStud
    )
end

function MapRenderer:viewToWorld(px, py)
    local viewSize = self:viewSize()
    return Vector2.new(
        self.Center.X + (px - viewSize.X / 2) / self.PixelsPerStud,
        self.Center.Y + (py - viewSize.Y / 2) / self.PixelsPerStud
    )
end

-- Pixels per stud that fits the whole map into the viewport.
function MapRenderer:fitPixelsPerStud()
    local viewSize = self:viewSize()
    return math.min(viewSize.X / MapData.Size.X, viewSize.Y / MapData.Size.Y)
end

return MapRenderer
