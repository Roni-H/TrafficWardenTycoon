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

local CELL = HQCatalog.CellSize
local ORIGIN = HQCatalog.Origin
local HEIGHT = HQCatalog.WallHeight
local DOOR_HEIGHT = 10
local PARTITION_HEIGHT = 9
local LIGHT_SPACING = 18

local HQRenderer = {}

local root, shell, roof, itemFolder, signLabel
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
-- kind: "Solid" | "Windows" | "Glass"
local function wall(x0, z0, x1, z1, kind, look, bottom)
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
    piece(0, low, 1, 0, length, look.Color, look.Material)
    piece(high, HEIGHT, 1, 0, length, look.Color, look.Material)
    piece(low, high, 0.3, 0, length, Color3.fromRGB(150, 196, 224), Enum.Material.Glass, 0.55)
    local segments = math.max(1, math.round(length / 9))
    for i = 0, segments do
        local offset = math.clamp(-length / 2 + length * i / segments, -length / 2 + 0.5, length / 2 - 0.5)
        piece(low, high, 1, offset, 1, look.Color, look.Material)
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

local function buildShell(stage, layoutId, style)
    shell:ClearAllChildren()
    local size = HQCatalog.Stages[stage]
    local halfWidth, depth = size.Width / 2, size.Depth
    local function pick(key)
        local options = HQCatalog.Styles[key]
        return options[style[key] or 1] or options[1]
    end
    local walls, floor, roofLook = pick("Walls"), pick("Floor"), pick("Roof")
    local facade = style.Facade or 1
    local frontKind = if facade == 3 then "Glass" else "Windows"
    local sideKind = if facade == 3 then "Glass" elseif facade == 2 then "Windows" else "Solid"

    local middle = ORIGIN - Vector3.new(0, 0, depth / 2)
    block(shell, "Floor", Vector3.new(size.Width, 0.14, depth), middle + Vector3.new(0, 0.05, 0), floor.Color, floor.Material)

    local inset = 0.5
    local door = HQCatalog.DoorCells * CELL
    wall(-halfWidth, inset, halfWidth, inset, "Solid", walls)
    wall(-halfWidth + inset, 0, -halfWidth + inset, depth, sideKind, walls)
    wall(halfWidth - inset, 0, halfWidth - inset, depth, sideKind, walls)
    wall(-halfWidth, depth - inset, -door, depth - inset, frontKind, walls)
    wall(door, depth - inset, halfWidth, depth - inset, frontKind, walls)
    wall(-door, depth - inset, door, depth - inset, "Solid", walls, DOOR_HEIGHT)
    buildPartitions(layoutId, HQLayout.bounds(stage), walls)
    buildSign(depth)

    roof = Instance.new("Folder")
    roof.Name = "Roof"
    roof.Parent = shell
    block(roof, "Roof", Vector3.new(size.Width + 1.5, 0.8, depth + 1.5), middle + Vector3.new(0, HEIGHT + 0.4, 0), roofLook.Color, roofLook.Material)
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
            local light = Instance.new("SurfaceLight")
            light.Face = Enum.NormalId.Bottom
            light.Angle = 150
            light.Range = 24
            light.Brightness = 1.1
            light.Parent = lamp
        end
    end
    HQRenderer.setRoofVisible(roofVisible)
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
            current.Model:PivotTo(HQLayout.worldCFrame(item.Item, item.X, item.Z, item.R) + Vector3.new(0, 0.12, 0))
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
    local hq, level, company = ClientState.get("HQ"), ClientState.get("Level"), ClientState.get("Company")
    if not hq or not level then
        return
    end
    local stage = HQLayout.stageFor(level)
    local parts = { stage, hq.Layout }
    for _, key in HQCatalog.StyleOrder do
        table.insert(parts, hq.Style[key] or 1)
    end
    local key = table.concat(parts, ",")
    if key ~= shellKey then
        shellKey = key
        buildShell(stage, hq.Layout, hq.Style)
    end
    syncItems(hq)
    if signLabel and company then
        signLabel.Text = string.upper(company.Name)
    end
end

-- Build mode looks in from above.
function HQRenderer.setRoofVisible(visible)
    roofVisible = visible
    if roof then
        for _, part in roof:GetDescendants() do
            if part:IsA("BasePart") then
                part.Transparency = if visible then 0 else 1
            end
        end
    end
end

function HQRenderer.getModel(id)
    return items[id] and items[id].Model
end

function HQRenderer.start()
    root = Instance.new("Folder")
    root.Name = "LocalHQ"
    shell = Instance.new("Folder")
    shell.Name = "Shell"
    shell.Parent = root
    itemFolder = Instance.new("Folder")
    itemFolder.Name = "Items"
    itemFolder.Parent = root
    root.Parent = Workspace
    for _, key in { "HQ", "Level", "Company" } do
        ClientState.observe(key, render)
    end
end

return HQRenderer
