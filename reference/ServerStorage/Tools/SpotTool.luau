--!nonstrict
--[[
    SpotTool - edit-time tool that turns Map.ViolationSpots into real places with rules:
    Zone, hours, disc time, curb side (attributes read by Shared/ParkingRules) and the
    street signs, hydrants and bay paint a player reads them from.

        require(game.ServerStorage.Tools.SpotTool).build()   -- command bar, edit mode

    Bays along the same street side share one zone and one sign (like a real street);
    every no-parking zone gets its own sign. Re-running rebuilds Map.Signs from scratch
    with the same seed, so the result is stable.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local CityAreas = require(Shared.CityAreas)
local Locale = require(Shared.Locale)
local ParkingRules = require(Shared.ParkingRules)

local SpotTool = {}

local ROAD_HALF = 17 -- street width 34
local SIGN_FONT = Enum.Font.GothamBlack
local BLUE = Color3.fromRGB(28, 86, 176)
local RED = Color3.fromRGB(200, 34, 34)
local WHITE = Color3.new(1, 1, 1)
local POLE = Color3.fromRGB(150, 155, 162)

local MIX = {
    CityCenter = { Paid = 55, Disc = 20, TimedNoParking = 10, Resident = 15 },
    Downtown = { Paid = 50, Disc = 20, TimedNoParking = 15, Resident = 15 },
    Northside = { Paid = 30, Disc = 30, TimedNoParking = 10, Resident = 30 },
    ArenaDistrict = { Paid = 45, Disc = 25, TimedNoParking = 15, Resident = 15 },
    Westside = { Paid = 30, Disc = 25, TimedNoParking = 10, Resident = 35 },
}
local HOURS = {
    Paid = { { 8, 20 }, { 9, 21 }, { 7, 19 } },
    Disc = { { 8, 18 }, { 9, 17 } },
    TimedNoParking = { { 7, 9 }, { 9, 11 }, { 15, 17 }, { 11, 13 } },
    Loading = { { 6, 10 }, { 7, 11 }, { 5, 9 } },
}

local function pickWeighted(random, weights)
    local total = 0
    for _, w in weights do
        total += w
    end
    local roll = random:NextNumber(0, total)
    for key, w in weights do
        roll -= w
        if roll <= 0 then
            return key
        end
    end
    return next(weights)
end

local function nearest(list, value)
    local best, bestD = list[1], math.huge
    for _, v in list do
        local d = math.abs(v - value)
        if d < bestD then
            best, bestD = v, d
        end
    end
    return best
end

local function part(parent, size, cf, color, material)
    local p = Instance.new("Part")
    p.Anchored = true
    p.CanCollide = false
    p.CanTouch = false
    p.CanQuery = false
    p.CastShadow = false
    p.Size = size
    p.CFrame = cf
    p.Color = color
    p.Material = material or Enum.Material.SmoothPlastic
    p.TopSurface = Enum.SurfaceType.Smooth
    p.BottomSurface = Enum.SurfaceType.Smooth
    p.Parent = parent
    return p
end

local function label(parent, text, props, localeKey)
    local l = Instance.new("TextLabel")
    l.BackgroundTransparency = 1
    l.Font = SIGN_FONT
    l.TextScaled = true
    l.TextColor3 = Color3.fromRGB(20, 24, 32)
    l.Text = text
    for k, v in props do
        l[k] = v
    end
    if localeKey then
        l:SetAttribute("LocaleKey", localeKey)
        CollectionService:AddTag(l, Locale.TEXT_TAG)
        -- one line that shrinks for long translations instead of running off the board
        l.TextWrapped = false
        local limit = Instance.new("UITextSizeConstraint")
        limit.MaxTextSize = 30
        limit.MinTextSize = 6
        limit.Parent = l
    end
    l.Parent = parent
    return l
end

-- Fills one sign face (a SurfaceGui) for a zone.
local function drawFace(gui, zone, info)
    local root = Instance.new("Frame")
    root.Size = UDim2.fromScale(1, 1)
    root.BackgroundColor3 = WHITE
    root.BorderSizePixel = 0
    root.Parent = gui
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.fromRGB(30, 30, 36)
    stroke.Thickness = 4
    stroke.Parent = root

    local top = Instance.new("Frame")
    top.Size = UDim2.new(1, -16, 0.5, -8)
    top.Position = UDim2.fromOffset(8, 8)
    top.BorderSizePixel = 0
    top.Parent = root
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 10)
    corner.Parent = top

    local prohibitive = zone == "NoParking" or zone == "Hydrant" or zone == "TimedNoParking"
    if prohibitive then
        -- European no-parking roundel: blue disc, red ring, red slash.
        top.BackgroundTransparency = 1
        local disc = Instance.new("Frame")
        disc.AnchorPoint = Vector2.new(0.5, 0.5)
        disc.Position = UDim2.fromScale(0.5, 0.5)
        disc.Size = UDim2.fromScale(0.86, 0.86)
        disc.SizeConstraint = Enum.SizeConstraint.RelativeYY
        disc.BackgroundColor3 = BLUE
        disc.Parent = top
        local round = Instance.new("UICorner")
        round.CornerRadius = UDim.new(1, 0)
        round.Parent = disc
        local ring = Instance.new("UIStroke")
        ring.Color = RED
        ring.Thickness = 14
        ring.Parent = disc
        local slash = Instance.new("Frame")
        slash.AnchorPoint = Vector2.new(0.5, 0.5)
        slash.Position = UDim2.fromScale(0.5, 0.5)
        slash.Size = UDim2.fromScale(1.05, 0.13)
        slash.Rotation = -45
        slash.BackgroundColor3 = RED
        slash.BorderSizePixel = 0
        slash.Parent = disc
    else
        top.BackgroundColor3 = BLUE
        label(top, "P", { Size = UDim2.fromScale(1, 0.9), Position = UDim2.fromScale(0, 0.05), TextColor3 = WHITE })
    end

    local lines = {}
    if zone == "Paid" then
        lines = { { key = "sign.paid" }, { text = ParkingRules.hoursText(info.ActiveFrom, info.ActiveTo) } }
    elseif zone == "Disc" then
        lines = { { key = "sign.disc" }, { text = string.format("max %d min", info.MaxMinutes) }, { text = ParkingRules.hoursText(info.ActiveFrom, info.ActiveTo) } }
    elseif zone == "Resident" then
        lines = { { key = "sign.resident" }, { text = "A" } }
    elseif zone == "Disabled" then
        lines = { { text = "\u{267F}" }, { key = "sign.disabled" } }
    elseif zone == "Loading" then
        lines = { { key = "sign.loading" }, { text = ParkingRules.hoursText(info.ActiveFrom, info.ActiveTo) } }
    elseif zone == "TimedNoParking" then
        lines = { { text = ParkingRules.hoursText(info.ActiveFrom, info.ActiveTo) }, { key = "sign.timed" } }
    elseif zone == "Hydrant" then
        lines = { { key = "sign.hydrant" }, { text = "24 h" } }
    else
        lines = { { key = "sign.noparking" }, { text = "24 h" } }
    end
    local lineHeight = 0.47 / #lines
    for index, line in lines do
        label(root, line.text or "", {
            Size = UDim2.new(1, -16, lineHeight, -4),
            Position = UDim2.new(0, 8, 0.51 + (index - 1) * lineHeight, 2),
            TextColor3 = if line.key == "sign.hydrant" or (zone == "TimedNoParking" and index == 1) then RED else Color3.fromRGB(20, 24, 32),
        }, line.key)
    end
end

-- A two-sided street sign at `pos` (ground), readable along `along` (unit, road direction).
local function makeSign(parent, pos, along, zone, info)
    local model = Instance.new("Model")
    model.Name = "Sign_" .. zone
    local height = 9.5
    -- the pole ends under the board, so it never covers the text
    local poleTop = height - 1.9 - 1.8
    part(model, Vector3.new(0.35, poleTop, 0.35), CFrame.new(pos + Vector3.new(0, poleTop / 2, 0)), POLE, Enum.Material.Metal).CanQuery = true
    local cf = CFrame.lookAt(pos + Vector3.new(0, height - 1.9, 0), pos + Vector3.new(0, height - 1.9, 0) + along)
    local board = part(model, Vector3.new(2.6, 3.6, 0.12), cf, WHITE)
    board.Name = "Board"
    for _, face in { Enum.NormalId.Front, Enum.NormalId.Back } do
        local gui = Instance.new("SurfaceGui")
        gui.Face = face
        gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
        gui.PixelsPerStud = 60
        gui.LightInfluence = 0.35
        gui.Parent = board
        drawFace(gui, zone, info)
    end
    model.Parent = parent
    return model
end

function SpotTool.build(seed)
    local random = Random.new(seed or 2611)
    local map = workspace:FindFirstChild("Map")
    local spotsFolder = map:FindFirstChild("ViolationSpots")
    local old = map:FindFirstChild("Signs")
    if old then
        old:Destroy()
    end
    local signs = Instance.new("Folder")
    signs.Name = "Signs"
    signs.Parent = map

    local groups = {}
    local zoneSpots = {}
    for _, spot in spotsFolder:GetChildren() do
        if spot:IsA("BasePart") then
            local look = spot.CFrame.LookVector
            local alongX = math.abs(look.X) > 0.5
            local p = spot.Position
            spot:SetAttribute("AreaId", CityAreas.at(p))
            local line, side, along, segment
            if alongX then
                line = nearest(CityAreas.StreetZ, p.Z)
                side = if p.Z > line then 1 else -1
                along = p.X
                spot:SetAttribute("CurbDir", Vector3.new(0, 0, side))
            else
                line = nearest(CityAreas.StreetX, p.X)
                side = if p.X > line then 1 else -1
                along = p.Z
                spot:SetAttribute("CurbDir", Vector3.new(side, 0, 0))
            end
            -- street segment = which pair of crossing streets the spot lies between
            local crossing = if alongX then CityAreas.StreetX else CityAreas.StreetZ
            segment = 0
            for i, v in crossing do
                if along > v then
                    segment = i
                end
            end
            local zoneAttr = spot:GetAttribute("Zone")
            local nearRoad = math.abs((if alongX then p.Z else p.X) - line) < ROAD_HALF
            if zoneAttr == "Disabled" and not nearRoad then
                spot:SetAttribute("NoPoses", true)
                spot:SetAttribute("Bay", true)
                spot:SetAttribute("CurbDir", Vector3.new(0, 0, 0))
            elseif zoneAttr == "NoParking" or zoneAttr == "Hydrant" or zoneAttr == "Loading" or spot:GetAttribute("Origin") == "NoParking" then
                spot:SetAttribute("Origin", "NoParking")
                table.insert(zoneSpots, { Spot = spot, AlongX = alongX, Side = side })
            else
                spot:SetAttribute("Origin", "PaidBay")
                local key = string.format("%s|%d|%d|%d", if alongX then "X" else "Z", line, segment, side)
                groups[key] = groups[key] or { Spots = {}, AlongX = alongX, Side = side }
                table.insert(groups[key].Spots, spot)
            end
        end
    end

    -- Street-side runs of bays: one zone + one sign each.
    local keys = {}
    for key in groups do
        table.insert(keys, key)
    end
    table.sort(keys)
    local counts = {}
    for _, key in keys do
        local group = groups[key]
        table.sort(group.Spots, function(a, b)
            return (if group.AlongX then a.Position.X else a.Position.Z) < (if group.AlongX then b.Position.X else b.Position.Z)
        end)
        local area = group.Spots[1]:GetAttribute("AreaId")
        local zone = pickWeighted(random, MIX[area] or MIX.CityCenter)
        local info = { Zone = zone }
        local hours = HOURS[zone]
        if hours then
            local h = hours[random:NextInteger(1, #hours)]
            info.ActiveFrom, info.ActiveTo = h[1], h[2]
        end
        if zone == "Disc" then
            info.MaxMinutes = ({ 60, 120, 120, 180 })[random:NextInteger(1, 4)]
        end
        for index, spot in group.Spots do
            local spotZone = zone
            if index == 1 and #group.Spots >= 3 and random:NextNumber() < 0.25 then
                spotZone = "Disabled"
            end
            for _, attr in { "ActiveFrom", "ActiveTo", "MaxMinutes" } do
                spot:SetAttribute(attr, if spotZone == "Disabled" then nil else info[attr])
            end
            spot:SetAttribute("Zone", spotZone)
            spot:SetAttribute("Bay", true)
            spot:SetAttribute("NoPoses", nil)
            counts[spotZone] = (counts[spotZone] or 0) + 1
            if spotZone == "Disabled" then
                local p = spot.Position
                local curb = spot:GetAttribute("CurbDir")
                local along = if group.AlongX then Vector3.new(1, 0, 0) else Vector3.new(0, 0, 1)
                part(signs, Vector3.new(if group.AlongX then 13 else 6.6, 0.06, if group.AlongX then 6.6 else 13), CFrame.new(p + Vector3.new(0, 0.13, 0)), BLUE)
                makeSign(signs, Vector3.new(p.X, 284.15, p.Z) + curb * 5.4 - along * 5, along, "Disabled", {})
            end
        end
        -- the sign stands in the middle of the run, on the pavement
        local first, last = group.Spots[1].Position, group.Spots[#group.Spots].Position
        local mid = (first + last) / 2
        local curb = group.Spots[1]:GetAttribute("CurbDir")
        local along = if group.AlongX then Vector3.new(1, 0, 0) else Vector3.new(0, 0, 1)
        makeSign(signs, Vector3.new(mid.X, 284.15, mid.Z) + curb * 5.4 + along * 7.5, along, zone, info)
        if #group.Spots >= 5 then
            makeSign(signs, Vector3.new(first.X, 284.15, first.Z) + curb * 5.4 - along * 7.5, along, zone, info)
        end
    end

    -- Single no-parking zones: no parking / hydrant / loading.
    local kit = game.ServerStorage:FindFirstChild("CityKit")
    local streetDetails = map:FindFirstChild("Roads") and map.Roads:FindFirstChild("StreetDetails")
    for _, entry in zoneSpots do
        local spot = entry.Spot
        local roll = random:NextNumber()
        local zone = if roll < 0.55 then "NoParking" elseif roll < 0.8 then "Hydrant" else "Loading"
        local info = { Zone = zone }
        if zone == "Loading" then
            local h = HOURS.Loading[random:NextInteger(1, #HOURS.Loading)]
            info.ActiveFrom, info.ActiveTo = h[1], h[2]
        end
        spot:SetAttribute("Zone", zone)
        spot:SetAttribute("Bay", false)
        spot:SetAttribute("NoPoses", nil)
        spot:SetAttribute("ActiveFrom", info.ActiveFrom)
        spot:SetAttribute("ActiveTo", info.ActiveTo)
        spot:SetAttribute("MaxMinutes", nil)
        counts[zone] = (counts[zone] or 0) + 1
        local p = spot.Position
        local curb = spot:GetAttribute("CurbDir")
        local along = if entry.AlongX then Vector3.new(1, 0, 0) else Vector3.new(0, 0, 1)
        -- the old "No parking / Tow away" post of this zone goes, a sign for the real rule comes
        if streetDetails then
            local oldPost = Vector3.new(p.X, 0, p.Z) + curb * 4.95
            for _, d in streetDetails:GetChildren() do
                if d:IsA("BasePart") and d.Position.Y > 284.4 then
                    local flat = Vector3.new(d.Position.X, 0, d.Position.Z)
                    if (flat - oldPost).Magnitude < 2.2 then
                        d:Destroy()
                    end
                end
            end
        end
        makeSign(signs, Vector3.new(p.X, 284.15, p.Z) + curb * 5.4, along, zone, info)
        if zone == "Hydrant" and kit and kit:FindFirstChild("Hydrant") then
            local h = kit.Hydrant:Clone()
            local hp = Vector3.new(p.X, 284.15, p.Z) + curb * 5.4 + along * 2.5
            local cf, size = h:GetBoundingBox()
            h:PivotTo(CFrame.new(hp.X, 284.15 + size.Y / 2 + (h:GetPivot().Y - cf.Y), hp.Z))
            h.Parent = signs
        end
        if zone == "Loading" then
            part(signs, Vector3.new(if entry.AlongX then 8 else 0.4, 0.07, if entry.AlongX then 0.4 else 8), CFrame.new(p + Vector3.new(0, 0.14, 0) - curb * 3.2), Color3.fromRGB(250, 200, 40))
        end
    end

    local parts = 0
    for _, d in signs:GetDescendants() do
        if d:IsA("BasePart") then
            parts += 1
        end
    end
    local summary = {}
    for zone, n in counts do
        table.insert(summary, zone .. "=" .. n)
    end
    table.sort(summary)
    local report = "[SpotTool] " .. table.concat(summary, ", ") .. " | sign parts " .. parts
    print(report)
    -- signs and hydrants were placed without looking at what already stands there: slide the
    -- ones that went into a lamp, a tree or the curb to the nearest free spot
    local overlapTool = script.Parent:FindFirstChild("OverlapTool")
    if overlapTool then
        print(require(overlapTool).fixProps())
    end
    return report
end

return SpotTool
