--!nonstrict
--[[
    HQLayout - the building rules, shared so the build mode shows exactly what the server
    accepts. `hq` is { Layout, Style, Items = { { Id, Item, X, Z, R, F? } } }.

    F is the item's floor: 1..3 inside the building, 0 = the front yard. Old saves have no
    F, which means the ground floor (yard items always get F = 0). Garage bays stand in the
    fixed parking slots and ignore F.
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

-- How many storeys the building has at this level (1..#HQCatalog.Floors).
function HQLayout.floorsFor(level: number): number
    local floors = 1
    for index, definition in HQCatalog.Floors do
        if level >= definition.UnlockLevel then
            floors = index
        end
    end
    return floors
end

-- The open stairs (HQCatalog.StairZone) exist once there is a second storey or a roof
-- terrace; before that the whole ground floor is free.
function HQLayout.hasStairs(level: number): boolean
    return HQLayout.floorsFor(level) >= 2 or HQCatalog.hasTower(level, "RoofTerrace")
end

-- The floor an item stands on (see the header).
function HQLayout.floorOf(item): number
    if item.F ~= nil then
        return item.F
    end
    return HQCatalog.defaultFloor(item.Item)
end

-- Usable cells inside the walls: MinX..MaxX, MinZ..MaxZ (inclusive).
function HQLayout.bounds(stage: number)
    local size = HQCatalog.Stages[stage]
    local half = math.floor((size.Width / 2 - 1) / CELL)
    return { MinX = -half, MaxX = half - 1, MinZ = 1, MaxZ = math.floor(size.Depth / CELL) - 2 }
end

-- Usable cells of the front yard (the same at every stage).
function HQLayout.yardBounds()
    local yard = HQCatalog.Yard
    return { MinX = yard.MinX, MaxX = yard.MaxX, MinZ = yard.MinZ, MaxZ = yard.MaxZ }
end

-- The cells of a floor: the yard for floor 0, else the building's stage.
function HQLayout.floorBounds(level: number, floor: number)
    if floor == 0 then
        return HQLayout.yardBounds()
    end
    return HQLayout.bounds(HQLayout.stageFor(level))
end

function HQLayout.footprint(itemId: string, rotation: number): (number, number)
    local item = HQCatalog.Items[itemId]
    if rotation % 2 == 1 then
        return item.D, item.W
    end
    return item.W, item.D
end

-- World position of a footprint's centre on its floor.
function HQLayout.worldCFrame(itemId: string, x: number, z: number, rotation: number, floor: number?): CFrame
    local w, d = HQLayout.footprint(itemId, rotation)
    local origin = HQCatalog.Origin
    local definition = HQCatalog.Items[itemId]
    local lift = if definition.Outdoor then HQCatalog.GarageLift else HQCatalog.floorY(floor or HQCatalog.defaultFloor(itemId))
    return CFrame.new(origin.X + (x + w / 2) * CELL, origin.Y + lift, origin.Z - (z + d / 2) * CELL)
        * CFrame.Angles(0, rotation * math.pi / 2, 0)
end

-- Outdoor items (garage bays) only go in the fixed slots. Index of the slot at x, z, r.
function HQLayout.slotIndex(x: number, z: number, rotation: number): number?
    for index, slot in HQCatalog.GarageSlots do
        if slot.X == x and slot.Z == z and slot.R == rotation then
            return index
        end
    end
    return nil
end

-- [slotIndex] = placed item, for the slots that are taken.
function HQLayout.slotsTaken(hq)
    local taken = {}
    for _, item in hq.Items do
        if HQCatalog.Items[item.Item] and HQCatalog.Items[item.Item].Outdoor then
            local index = HQLayout.slotIndex(item.X, item.Z, item.R)
            if index then
                taken[index] = item
            end
        end
    end
    return taken
end

-- First free slot index, or nil.
function HQLayout.freeSlot(hq, ignoreId: number?): number?
    local taken = HQLayout.slotsTaken(hq)
    for index in HQCatalog.GarageSlots do
        local item = taken[index]
        if index ~= HQCatalog.PlayerCarSlot and (not item or item.Id == ignoreId) then
            return index
        end
    end
    return nil
end

-- Partition lines are fixed in grid space, so growing only ever adds cells outside the old
-- walls - never on top of something already placed. Gaps are doorways. Ground floor only.
function HQLayout.isPartition(layoutId: number, x: number, z: number): boolean
    local stairs = HQCatalog.StairZone
    if x >= stairs.X and x < stairs.X + stairs.W and z >= stairs.Z and z < stairs.Z + stairs.D then
        return false -- the staircase keeps its own walls
    end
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

-- Where the computer desk stands: hq.Computer (moved in build mode) or its default spot.
-- Cells on the ground floor and a rotation 0..3.
function HQLayout.computerSpot(hq): (number, number, number)
    local spot = hq and hq.Computer
    if type(spot) == "table" and type(spot.X) == "number" and type(spot.Z) == "number" then
        return spot.X, spot.Z, if type(spot.R) == "number" then spot.R % 4 else 0
    end
    local zone = HQCatalog.ComputerZone
    return zone.X, zone.Z, 0
end

-- The computer desk's cells: x, z, w, d.
function HQLayout.computerRect(hq): (number, number, number, number)
    local x, z, r = HQLayout.computerSpot(hq)
    local w, d = HQLayout.footprint(HQCatalog.ComputerItem, r)
    return x, z, w, d
end

-- Cells nothing may be built on (no items involved): nil when the rectangle is fine,
-- else a Locale token saying why. isComputer: the computer desk itself is being moved.
local function blockedBy(hq, level: number, floor: number, x: number, z: number, w: number, d: number, isComputer: boolean?)
    local bounds = HQLayout.floorBounds(level, floor)
    if x < bounds.MinX or x + w - 1 > bounds.MaxX or z < bounds.MinZ or z + d - 1 > bounds.MaxZ then
        return Locale.token("hq.reason.outside")
    end
    if floor == 0 then
        local path = HQCatalog.Yard.PathHalf
        if overlaps(x, z, w, d, -path, bounds.MinZ, path * 2, bounds.MaxZ - bounds.MinZ + 1) then
            return Locale.token("hq.reason.path")
        end
        local secret = HQCatalog.SecretZone
        if overlaps(x, z, w, d, secret.X, secret.Z, secret.W, secret.D) then
            return Locale.token("hq.reason.secret")
        end
        return nil
    end
    if floor >= 2 then
        -- the hole of the atrium and the walkway past the stairs to the front gallery
        local keep = HQCatalog.AtriumKeep
        if overlaps(x, z, w, d, keep.X, keep.Z, keep.W, keep.D) then
            return Locale.token("hq.reason.atrium")
        end
        local vault = HQCatalog.VaultKeep
        if floor == 2 and overlaps(x, z, w, d, vault.X, bounds.MaxZ - vault.D + 1, vault.W, vault.D) then
            return Locale.token("hq.reason.secret")
        end
    elseif HQLayout.hasStairs(level) then
        local stairs = HQCatalog.StairZone
        if overlaps(x, z, w, d, stairs.X, stairs.Z, stairs.W, stairs.D) then
            return Locale.token("hq.reason.stairs")
        end
    end
    if floor == 1 then
        local cx, cz, cw, cd = HQLayout.computerRect(hq)
        if not isComputer and overlaps(x, z, w, d, cx, cz, cw, cd) then
            return Locale.token("hq.reason.computer")
        end
        local door = HQCatalog.DoorCells
        if overlaps(x, z, w, d, -door, bounds.MaxZ - 1, door * 2, 2) then
            return Locale.token("hq.reason.door")
        end
        local side = HQCatalog.SideDoor
        if overlaps(x, z, w, d, bounds.MaxX - 1, side.Z, 2, side.D) then
            return Locale.token("hq.reason.door")
        end
        if partitionInside(hq.Layout, x, z, w, d) then
            return Locale.token("hq.reason.partition")
        end
    end
    return nil
end

-- true | false, reason (a Locale token). Does not check money or limits.
-- floor: 1..3 inside, 0 for the yard (default: the item's usual place).
function HQLayout.canPlace(hq, level: number, itemId: string, x: number, z: number, rotation: number, ignoreId: number?, floor: number?)
    local definition = HQCatalog.Items[itemId]
    if definition.Outdoor then
        local index = HQLayout.slotIndex(x, z, rotation)
        if not index then
            return false, Locale.token("hq.reason.garage_slot")
        end
        local other = HQLayout.slotsTaken(hq)[index]
        if other and other.Id ~= ignoreId then
            return false, Locale.token("hq.reason.overlap")
        end
        -- the warden's own car's slot (a bay already standing there from an old save may stay)
        if index == HQCatalog.PlayerCarSlot and not (other and other.Id == ignoreId) then
            return false, Locale.token("hq.reason.overlap")
        end
        return true, nil
    end
    floor = floor or HQCatalog.defaultFloor(itemId)
    local isComputer = itemId == HQCatalog.ComputerItem
    if isComputer and floor ~= 1 then
        return false, Locale.token("hq.reason.computer_ground")
    end
    if definition.Yard then
        if floor ~= 0 then
            return false, Locale.token("hq.reason.yard_only")
        end
    elseif floor == 0 then
        return false, Locale.token("hq.reason.inside_only")
    elseif floor > HQLayout.floorsFor(level) or floor < 1 then
        return false, Locale.token("level.unlocks_at", { level = (HQCatalog.Floors[floor] or HQCatalog.Floors[#HQCatalog.Floors]).UnlockLevel })
    end
    local w, d = HQLayout.footprint(itemId, rotation)
    local reason = blockedBy(hq, level, floor, x, z, w, d, isComputer)
    if reason then
        return false, reason
    end
    local flat = definition.Flat == true
    for _, other in hq.Items do
        local otherDefinition = HQCatalog.Items[other.Item]
        if other.Id ~= ignoreId and otherDefinition and not otherDefinition.Outdoor
            and HQLayout.floorOf(other) == floor and (otherDefinition.Flat == true) == flat then
            local ow, od = HQLayout.footprint(other.Item, other.R)
            if overlaps(x, z, w, d, other.X, other.Z, ow, od) then
                return false, Locale.token("hq.reason.overlap")
            end
        end
    end
    return true, nil
end

-- Cells taken on one floor: [x][z] = true, for one kind (flat or not) of item.
local function occupancy(hq, floor: number, flat: boolean)
    local grid = {}
    for _, other in hq.Items do
        local definition = HQCatalog.Items[other.Item]
        if definition and not definition.Outdoor and HQLayout.floorOf(other) == floor and (definition.Flat == true) == flat then
            local w, d = HQLayout.footprint(other.Item, other.R)
            for cx = other.X, other.X + w - 1 do
                local column = grid[cx]
                if not column then
                    column = {}
                    grid[cx] = column
                end
                for cz = other.Z, other.Z + d - 1 do
                    column[cz] = true
                end
            end
        end
    end
    return grid
end

local function anyTaken(grid, x, z, w, d)
    for cx = x, x + w - 1 do
        local column = grid[cx]
        if column then
            for cz = z, z + d - 1 do
                if column[cz] then
                    return true
                end
            end
        end
    end
    return false
end

-- The best free place for one more `itemId`, so building is one tap (tablet) or one step
-- (office pad). Keeps a 1-cell gap around things where it can, keeps the middle aisle from
-- the door free, puts decor along the walls and fills desks in rows from the back. Tries
-- `preferredFloor` first, then the floors from the ground up (yard items: the yard).
-- Returns x, z, r, floor or nil when nothing fits.
function HQLayout.autoSpot(hq, level: number, itemId: string, preferredFloor: number?)
    local item = HQCatalog.Items[itemId]
    if item.Outdoor then
        local index = HQLayout.freeSlot(hq)
        local slot = index and HQCatalog.GarageSlots[index]
        if slot then
            return slot.X, slot.Z, slot.R, 1
        end
        return nil
    end
    local floors = {}
    if item.Yard then
        floors = { 0 }
    else
        local count = HQLayout.floorsFor(level)
        if preferredFloor and preferredFloor >= 1 and preferredFloor <= count then
            table.insert(floors, preferredFloor)
        end
        for floor = 1, count do
            if floor ~= preferredFloor then
                table.insert(floors, floor)
            end
        end
    end
    local flat = item.Flat == true
    local wallLover = item.Category == "Decor" or item.Category == "Furniture"
    for _, floor in floors do
        local bounds = HQLayout.floorBounds(level, floor)
        local same = occupancy(hq, floor, flat)
        local solid = if flat then same else occupancy(hq, floor, false)
        local door = HQCatalog.DoorCells
        local bestX, bestZ, bestR, bestScore = nil, nil, nil, math.huge
        for _, r in { 0, 1 } do
            local w, d = HQLayout.footprint(itemId, r)
            for z = bounds.MinZ, bounds.MaxZ - d + 1 do
                for x = bounds.MinX, bounds.MaxX - w + 1 do
                    if anyTaken(same, x, z, w, d) or blockedBy(hq, level, floor, x, z, w, d) then
                        continue
                    end
                    local padded = not anyTaken(solid, x - 1, z - 1, w + 2, d + 2)
                    local wall = x == bounds.MinX or x + w - 1 == bounds.MaxX or z == bounds.MinZ
                    local score
                    if floor == 0 then
                        -- the yard: rows from the building side out, the big things nearer the path
                        score = (z - bounds.MinZ) * 3 + math.abs(x + w / 2) * 0.4
                    else
                        local aisle = overlaps(x, z, w, d, -door - 1, bounds.MinZ, door * 2 + 2, bounds.MaxZ - bounds.MinZ + 1)
                        score = z * 4 + math.abs(x + w / 2) * (if wallLover then -0.5 else 0.2)
                        if aisle then
                            score += 300
                        end
                        if wallLover and not wall then
                            score += 150
                        end
                    end
                    if not padded and not flat then
                        score += 1000
                    end
                    if r == 1 and not wallLover then
                        score += 40
                    end
                    if score < bestScore then
                        bestX, bestZ, bestR, bestScore = x, z, r, score
                    end
                end
            end
        end
        if bestX then
            return bestX, bestZ, bestR, floor
        end
    end
    return nil
end

-- Would this floor plan's partitions cut through something on the ground floor?
function HQLayout.layoutFits(hq, layoutId: number): boolean
    local cx, cz, cw, cd = HQLayout.computerRect(hq)
    if partitionInside(layoutId, cx, cz, cw, cd) then
        return false
    end
    for _, item in hq.Items do
        local definition = HQCatalog.Items[item.Item]
        if definition and not definition.Outdoor and HQLayout.floorOf(item) == 1 then
            local w, d = HQLayout.footprint(item.Item, item.R)
            if partitionInside(layoutId, item.X, item.Z, w, d) then
                return false
            end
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
    if itemId == "Workstation" and owned == 0 then
        return 0 -- the first desk is free: walk on the pad and the office starts working
    end
    return math.floor(item.Cost * item.CostGrowth ^ owned)
end

function HQLayout.sellPrice(itemId: string, owned: number): number
    return math.floor(HQLayout.cost(itemId, owned - 1) * HQCatalog.SellRate)
end

return HQLayout
