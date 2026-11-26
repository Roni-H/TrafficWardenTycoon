--!nonstrict
--[[
    HQRenderer - draws the local player's office from ClientState ("HQ", "Level", "Company").
    Everything is local: other players see their own building on the same lot.
    The shell is rebuilt when size, floor plan or style changes; items are diffed by id.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local HQCatalog = require(Shared:WaitForChild("HQCatalog"))
local HQLayout = require(Shared:WaitForChild("HQLayout"))

local Client = script.Parent.Parent
local ClientState = require(Client:WaitForChild("Util"):WaitForChild("ClientState"))
local HQModels = require(script.Parent:WaitForChild("HQModels"))
local HQExterior = require(script.Parent:WaitForChild("HQExterior"))

local CELL = HQCatalog.CellSize
local HEIGHT = HQCatalog.WallHeight
local DOOR_HEIGHT = 10
local PARTITION_HEIGHT = 9
local LIGHT_SPACING = 18
local STOREY = 12 -- height of the upper storeys
local MAX_FLOORS = 11
local GLASS = Color3.fromRGB(120, 168, 205)

-- The building gets a storey every 5 levels (1 at the start, 11 at level 50).
local function floorsFor(level)
    return math.clamp(1 + math.floor(level / 5), 1, MAX_FLOORS)
end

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
local items = {} -- [id] = { Model, Key }
local roofVisible = true

local function block(parent, name, size, position, color, material, transparency)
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
    part.Parent = parent
    return part
end

-- A straight wall from (x0, z0) to (x1, z1) in studs from ORIGIN (z towards the street).
-- kind: "Solid" | "Windows" | "Glass"; facade: an entry of HQCatalog.Styles.Facade
local function wall(x0, z0, x1, z1, kind, look, bottom, facade)
    bottom = bottom or 0
    local alongX = z0 == z1
    local length = math.abs(x1 - x0) + math.abs(z1 - z0)
    local middle = ORIGIN + Vector3.new((x0 + x1) / 2, 0, -(z0 + z1) / 2)
    local function piece(from, to, thickness, offset, width, color, material, transparency)
        if to - from <= 0 then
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

local function buildSign(depth)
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
    signLabel.TextColor3 = Color3.fromRGB(255, 214, 90)
    signLabel.Parent = gui
end

-- One face of an upper storey: slab edge, glass and mullions (in the roof folder, so
-- build mode can hide everything above the ground floor).
local function storeyFace(parent, x0, z0, x1, z1, y0, look, facade)
    local alongX = z0 == z1
    local length = math.abs(x1 - x0) + math.abs(z1 - z0)
    local middle = ORIGIN + Vector3.new((x0 + x1) / 2, y0, -(z0 + z1) / 2)
    local function piece(from, to, thickness, offset, width, color, material, transparency)
        if to - from <= 0 then
            return
        end
        local size = if alongX then Vector3.new(width, to - from, thickness) else Vector3.new(thickness, to - from, width)
        local shift = if alongX then Vector3.new(offset, 0, 0) else Vector3.new(0, 0, offset)
        local part = block(parent, "Facade", size, middle + shift + Vector3.new(0, (from + to) / 2, 0), color, material, transparency)
        part:SetAttribute("BaseTransparency", transparency or 0)
        return part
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

local function companySign(parent, width, position, height)
    local sign = block(parent, "RoofSign", Vector3.new(width, height, 0.6), position, Color3.fromRGB(18, 22, 34))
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
    label.TextColor3 = Color3.fromRGB(255, 206, 64)
    label.Parent = gui
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(120, 70, 0)
    stroke.Thickness = 2
    stroke.Parent = label
    return label
end

local roofSignLabel

-- Storeys 2..floors on top of the ground floor, then the roof with its details.
local function buildUpperFloors(size, floors, level, walls, roofLook, facade)
    roofSignLabel = nil
    local halfWidth, depth = size.Width / 2, size.Depth
    local y = HEIGHT + 0.8
    local inset = 0
    for storey = 2, floors do
        -- the two top storeys of a tall building step back
        if floors >= 6 and storey == floors - 1 then
            inset = math.min(6, halfWidth * 0.2)
        end
        local x0, x1 = -halfWidth + inset, halfWidth - inset
        local z0, z1 = inset, depth - inset
        storeyFace(roof, x0, z1, x1, z1, y, walls, facade) -- street side
        storeyFace(roof, x0, z0, x1, z0, y, walls, facade)
        storeyFace(roof, x0, z0, x0, z1, y, walls, facade)
        storeyFace(roof, x1, z0, x1, z1, y, walls, facade)
        local slab = block(roof, "Slab", Vector3.new(x1 - x0 + 0.6, 0.8, z1 - z0 + 0.6), ORIGIN + Vector3.new(0, y + STOREY + 0.4, -(z0 + z1) / 2), roofLook.Color, roofLook.Material)
        slab:SetAttribute("BaseTransparency", 0)
        y += STOREY + 0.8
    end

    -- Roof edge (parapet) around the top.
    local topW, topD = size.Width - inset * 2, depth - inset * 2
    local centreZ = -depth / 2
    if floors >= 2 then
        for _, edge in {
            { Vector3.new(topW + 0.6, 1.4, 0.6), Vector3.new(0, 0, -topD / 2) },
            { Vector3.new(topW + 0.6, 1.4, 0.6), Vector3.new(0, 0, topD / 2) },
            { Vector3.new(0.6, 1.4, topD), Vector3.new(-topW / 2, 0, 0) },
            { Vector3.new(0.6, 1.4, topD), Vector3.new(topW / 2, 0, 0) },
        } do
            local part = block(roof, "Parapet", edge[1], ORIGIN + Vector3.new(0, y + 0.7, centreZ) + edge[2], walls.Color, walls.Material)
            part:SetAttribute("BaseTransparency", 0)
        end
        -- rooftop machinery
        local units = math.clamp(math.floor(topW / 16), 1, 4)
        for i = 1, units do
            local x = -topW / 2 + topW * (i - 0.5) / units
            local unit = block(roof, "AirUnit", Vector3.new(5, 3, 4), ORIGIN + Vector3.new(x, y + 1.5, centreZ + topD * 0.25), Color3.fromRGB(176, 180, 186), Enum.Material.DiamondPlate)
            unit:SetAttribute("BaseTransparency", 0)
            local fan = block(roof, "Fan", Vector3.new(0.2, 2.6, 2.6), ORIGIN + Vector3.new(x, y + 3.05, centreZ + topD * 0.25), Color3.fromRGB(60, 62, 68))
            fan.Shape = Enum.PartType.Cylinder
            fan.CFrame = CFrame.new(fan.Position) * CFrame.Angles(0, 0, math.rad(90))
            fan:SetAttribute("BaseTransparency", 0)
        end
    end

    -- Big lit company name on the roof edge, facing the street.
    if floors >= 3 then
        local width = math.min(topW * 0.8, 44)
        local height = math.clamp(width / 7, 3.5, 6.5)
        roofSignLabel = companySign(roof, width, ORIGIN + Vector3.new(0, y + 1.4 + height / 2, -depth + inset + 1.2), height)
        for _, side in { -1, 1 } do
            local leg = block(roof, "SignLeg", Vector3.new(0.5, height + 1.4, 0.5), ORIGIN + Vector3.new(side * width * 0.4, y + (height + 1.4) / 2, -depth + inset + 1.8), Color3.fromRGB(60, 62, 68))
            leg:SetAttribute("BaseTransparency", 0)
        end
    end

    -- Antenna on the tall versions, helipad on the biggest.
    if floors >= 8 then
        local mast = block(roof, "Antenna", Vector3.new(0.8, 22, 0.8), ORIGIN + Vector3.new(topW * 0.3, y + 11, centreZ - topD * 0.2), Color3.fromRGB(200, 202, 208), Enum.Material.Metal)
        mast:SetAttribute("BaseTransparency", 0)
        local beacon = block(roof, "Beacon", Vector3.new(1.2, 1.2, 1.2), ORIGIN + Vector3.new(topW * 0.3, y + 22.4, centreZ - topD * 0.2), Color3.fromRGB(255, 50, 50), Enum.Material.Neon)
        beacon.Shape = Enum.PartType.Ball
        beacon:SetAttribute("BaseTransparency", 0)
    end
    if level >= 50 then
        local pad = block(roof, "Helipad", Vector3.new(0.3, 20, 20), ORIGIN + Vector3.new(-topW * 0.2, y + 0.2, centreZ - topD * 0.15), Color3.fromRGB(52, 56, 64), Enum.Material.Concrete)
        pad.Shape = Enum.PartType.Cylinder
        pad.CFrame = CFrame.new(pad.Position) * CFrame.Angles(0, 0, math.rad(90))
        pad:SetAttribute("BaseTransparency", 0)
        local mark = block(roof, "HelipadMark", Vector3.new(14, 0.05, 14), pad.Position + Vector3.new(0, 0.18, 0), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic, 1)
        mark.CanCollide = false
        mark:SetAttribute("BaseTransparency", 1)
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

local function buildShell(stage, layoutId, style, level)
    shell:ClearAllChildren()
    local size = HQCatalog.Stages[stage]
    local halfWidth, depth = size.Width / 2, size.Depth
    local function pick(key)
        local options = HQCatalog.Styles[key]
        return options[style[key] or 1] or options[1]
    end
    local walls, floor, roofLook = pick("Walls"), pick("Floor"), pick("Roof")
    local facade = pick("Facade") -- Glass is the default (index 1)
    local frontKind = facade.Front or "Glass"
    local sideKind = facade.Side or "Glass"

    local middle = ORIGIN - Vector3.new(0, 0, depth / 2)
    block(shell, "Floor", Vector3.new(size.Width, 0.14, depth), middle + Vector3.new(0, 0.05, 0), floor.Color, floor.Material)

    local inset = 0.5
    local door = HQCatalog.DoorCells * CELL
    wall(-halfWidth, inset, halfWidth, inset, "Solid", walls)
    wall(-halfWidth + inset, 0, -halfWidth + inset, depth, sideKind, walls, nil, facade)
    wall(halfWidth - inset, 0, halfWidth - inset, depth, sideKind, walls, nil, facade)
    wall(-halfWidth, depth - inset, -door, depth - inset, frontKind, walls, nil, facade)
    wall(door, depth - inset, halfWidth, depth - inset, frontKind, walls, nil, facade)
    wall(-door, depth - inset, door, depth - inset, "Solid", walls, DOOR_HEIGHT)
    buildPartitions(layoutId, HQLayout.bounds(stage), walls)
    buildSign(depth)

    roof = Instance.new("Folder")
    roof.Name = "Roof"
    roof.Parent = shell
    local floors = floorsFor(level)
    local roofSlab = block(roof, "Roof", Vector3.new(size.Width + 1.5, 0.8, depth + 1.5), middle + Vector3.new(0, HEIGHT + 0.4, 0), roofLook.Color, roofLook.Material)
    roofSlab:SetAttribute("BaseTransparency", 0)
    buildEntrance(depth)
    buildUpperFloors(size, floors, level, walls, roofLook, facade)
    local columns = math.max(1, math.floor(size.Width / LIGHT_SPACING))
    local rows = math.max(1, math.floor(depth / LIGHT_SPACING))
    for column = 1, columns do
        for row = 1, rows do
            local position = ORIGIN + Vector3.new(
                -halfWidth + size.Width * (column - 0.5) / columns,
                HEIGHT - 0.15,
                -depth * (row - 0.5) / rows
            )
            local lamp = block(roof, "Lamp", Vector3.new(4, 0.2, 1.4), position, Color3.fromRGB(255, 246, 224), Enum.Material.Neon)
            lamp.CanCollide = false
            lamp:SetAttribute("BaseTransparency", 0)
            local light = Instance.new("SurfaceLight")
            light.Face = Enum.NormalId.Bottom
            light.Angle = 150
            light.Range = 24
            light.Brightness = 1.1
            light.Parent = lamp
        end
    end
    self.setRoofVisible(roofVisible)
end

local function syncItems(hq)
    local seen = {}
    for _, item in hq.Items do
        seen[item.Id] = true
        local key = item.Item .. "," .. item.X .. "," .. item.Z .. "," .. item.R
        local current = items[item.Id]
        if not current then
            current = { Model = HQModels.build(item.Item) }
            current.Model:SetAttribute("ItemId", item.Id)
            items[item.Id] = current
        end
        if current.Key ~= key then
            current.Key = key
            current.Model:PivotTo(TRANSFORM * (HQLayout.worldCFrame(item.Item, item.X, item.Z, item.R) + Vector3.new(0, 0.12, 0)))
            current.Model.Parent = itemFolder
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
    local stage = HQLayout.stageFor(level)
    local parts = { stage, floorsFor(level), if level >= 50 then 1 else 0, hq.Layout }
    for _, key in HQCatalog.StyleOrder do
        table.insert(parts, hq.Style[key] or 1)
    end
    local key = table.concat(parts, ",")
    if key ~= shellKey then
        shellKey = key
        buildShell(stage, hq.Layout, hq.Style, level)
        place(shell)
    end
    syncItems(hq)
    -- The outside grows with the level and the building upgrades.
    local tiers = tiersIn or {}
    local floors = floorsFor(level)
    local exteriorParts = { level, stage, floors, company and company.Name or "" }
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
            RoofY = HEIGHT + 0.8 + (floors - 1) * (STOREY + 0.8),
            Level = level,
            Tiers = tiers,
            Name = company and company.Name or "",
        })
        if not ok then
            warn("[HQRenderer] exterior: " .. tostring(err))
        end
        place(exteriorGround)
        place(exteriorRoof)
        self.setRoofVisible(roofVisible)
    end
    if signLabel and company then
        signLabel.Text = string.upper(company.Name)
    end
    if roofSignLabel and company then
        roofSignLabel.Text = string.upper(company.Name)
    end
end

-- Build mode looks in from above.
function self.setRoofVisible(visible)
    roofVisible = visible
    for _, folder in { roof, exteriorRoof } do
        for _, part in folder:GetDescendants() do
            if part:IsA("BasePart") then
                part.Transparency = if visible then (part:GetAttribute("BaseTransparency") or 0) else 1
                part.CanCollide = visible and part.Name ~= "Lamp" and part.Name ~= "RoofSign"
                part.CanQuery = visible
            elseif part:IsA("SurfaceGui") then
                part.Enabled = visible
            end
        end
    end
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
