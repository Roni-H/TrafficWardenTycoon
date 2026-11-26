--!nonstrict
--[[
    HQLayout - the building rules, shared so the build mode shows exactly what the server
    accepts. `hq` is { Layout, Style, Items = { { Id, Item, X, Z, R } } }.
]]

local HQCatalog = require(script.Parent.HQCatalog)
local Locale = require(script.Parent.Locale)
local Progression = require(script.Parent.Progression)

local CELL = HQCatalog.CellSize

local HQLayout = {}

function HQLayout.stageFor(level: number): number
    local stage = 1
    for index, definition in HQCatalog.Stages do
        if level >= definition.UnlockLevel then
            stage = index
        end
    end
    return stage
end

-- Usable cells inside the walls: MinX..MaxX, MinZ..MaxZ (inclusive).
function HQLayout.bounds(stage: number)
    local size = HQCatalog.Stages[stage]
    local half = math.floor((size.Width / 2 - 1) / CELL)
    return { MinX = -half, MaxX = half - 1, MinZ = 1, MaxZ = math.floor(size.Depth / CELL) - 2 }
end

function HQLayout.footprint(itemId: string, rotation: number): (number, number)
    local item = HQCatalog.Items[itemId]
    if rotation % 2 == 1 then
        return item.D, item.W
    end
    return item.W, item.D
end

-- World position of a footprint's centre on the floor.
function HQLayout.worldCFrame(itemId: string, x: number, z: number, rotation: number): CFrame
    local w, d = HQLayout.footprint(itemId, rotation)
    local origin = HQCatalog.Origin
    return CFrame.new(origin.X + (x + w / 2) * CELL, origin.Y, origin.Z - (z + d / 2) * CELL)
        * CFrame.Angles(0, rotation * math.pi / 2, 0)
end

-- Partition lines are fixed in grid space, so growing only ever adds cells outside the old
-- walls - never on top of something already placed. Gaps are doorways.
function HQLayout.isPartition(layoutId: number, x: number, z: number): boolean
    local layout = HQCatalog.Layouts[layoutId]
    if layout.Back and z == 7 then
        return (x + 1) % 10 > 1
    end
    if layout.Wings and (x == 7 or x == -8) then
        return z % 10 ~= 3 and z % 10 ~= 4
    end
    return false
end

local function overlaps(ax, az, aw, ad, bx, bz, bw, bd)
    return ax < bx + bw and bx < ax + aw and az < bz + bd and bz < az + ad
end

local function partitionInside(layoutId, x, z, w, d)
    for cx = x, x + w - 1 do
        for cz = z, z + d - 1 do
            if HQLayout.isPartition(layoutId, cx, cz) then
                return true
            end
        end
    end
    return false
end

-- true | false, reason (a Locale token). Does not check money or limits.
function HQLayout.canPlace(hq, level: number, itemId: string, x: number, z: number, rotation: number, ignoreId: number?)
    local bounds = HQLayout.bounds(HQLayout.stageFor(level))
    local w, d = HQLayout.footprint(itemId, rotation)
    if x < bounds.MinX or x + w - 1 > bounds.MaxX or z < bounds.MinZ or z + d - 1 > bounds.MaxZ then
        return false, Locale.token("hq.reason.outside")
    end
    local zone = HQCatalog.ComputerZone
    if overlaps(x, z, w, d, zone.X, zone.Z, zone.W, zone.D) then
        return false, Locale.token("hq.reason.computer")
    end
    local door = HQCatalog.DoorCells
    if overlaps(x, z, w, d, -door, bounds.MaxZ - 1, door * 2, 2) then
        return false, Locale.token("hq.reason.door")
    end
    if partitionInside(hq.Layout, x, z, w, d) then
        return false, Locale.token("hq.reason.partition")
    end
    for _, other in hq.Items do
        if other.Id ~= ignoreId then
            local ow, od = HQLayout.footprint(other.Item, other.R)
            if overlaps(x, z, w, d, other.X, other.Z, ow, od) then
                return false, Locale.token("hq.reason.overlap")
            end
        end
    end
    return true, nil
end

-- Would this floor plan's partitions cut through something?
function HQLayout.layoutFits(hq, layoutId: number): boolean
    for _, item in hq.Items do
        local w, d = HQLayout.footprint(item.Item, item.R)
        if partitionInside(layoutId, item.X, item.Z, w, d) then
            return false
        end
    end
    return true
end

function HQLayout.count(hq, itemId: string): number
    local count = 0
    for _, item in hq.Items do
        if item.Item == itemId then
            count += 1
        end
    end
    return count
end

function HQLayout.maxCount(itemId: string, level: number): number
    local item = HQCatalog.Items[itemId]
    if item.MaxFrom then
        return Progression.capacity(item.MaxFrom, level)
    end
    return item.Max
end

-- Price of one more, when `owned` are already placed.
function HQLayout.cost(itemId: string, owned: number): number
    local item = HQCatalog.Items[itemId]
    return math.floor(item.Cost * item.CostGrowth ^ owned)
end

function HQLayout.sellPrice(itemId: string, owned: number): number
    return math.floor(HQLayout.cost(itemId, owned - 1) * HQCatalog.SellRate)
end

return HQLayout
