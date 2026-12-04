--!nonstrict
--[[
    HQCatalog - everything the office can be made of: building stages, floor plans, styles
    and placeable items. Data only; the rules are in HQLayout, the look in Client/HQ.

    Grid: 1 cell = CellSize studs. Cell x grows to world +X from the building's centre line,
    cell z grows from the back wall towards the street (world -Z). Cells never move when the
    building grows, so expanding keeps every item where it is.

    Item.Parts: { size, offset from the item's floor centre, colour, material?, shape? }. The
    item's front faces the street at rotation 0. shape: "Ball", "Cyl" (an upright cylinder:
    size = diameter, height, diameter) or "Sign" (a block with the company name on its front).

    Floors: the building has up to 3 storeys (HQCatalog.Floors) and a front yard. An item's
    F is its floor: 1..3 inside, 0 = the yard (items with Yard = true). Old saves have no F:
    that is floor 1. Flat items (rugs, lawns) lie on the floor and may go under furniture.

    Tower: what the building itself gains on the way up (clean-up, paint, steel frame, atrium,
    roof terrace, a rooftop pool ...), drawn by Client/HQ/HQRendererCore. Texts hq.ext.<Id>.

    Names are texts: hq.item.<id>, hq.desc.<id> and hq.effect.<id> (items with Effects),
    hq.category.<Id>, hq.layout.<Id>, hq.style.<key> and hq.look.<Id>.
]]

local V, RGB, M = Vector3.new, Color3.fromRGB, Enum.Material

local WOOD, DARK, METAL, WHITE = RGB(150, 104, 66), RGB(38, 42, 52), RGB(150, 156, 166), RGB(236, 238, 242)
local BLUE, YELLOW, GREEN, SCREEN = RGB(46, 98, 190), RGB(250, 200, 40), RGB(70, 150, 70), RGB(90, 190, 255)
local RED, ORANGE, LEAF, LEAF2 = RGB(200, 60, 50), RGB(240, 140, 40), RGB(70, 160, 70), RGB(50, 130, 60)
local TRUNK, STONE, WATER, BLACK = RGB(110, 76, 48), RGB(205, 205, 210), RGB(90, 170, 240), RGB(24, 26, 32)
local LIGHTWOOD, LEATHER, GOLD = RGB(196, 160, 112), RGB(92, 56, 40), RGB(236, 186, 60)

local HQCatalog = {}

HQCatalog.Origin = V(1245, 284.3, -1400) -- floor level at the middle of the back wall
HQCatalog.CellSize = 2
HQCatalog.WallHeight = 14
HQCatalog.StoreyHeight = 12 -- height of the upper storeys (a 0.8 slab sits between storeys)
HQCatalog.SlabThickness = 0.8
HQCatalog.MaxItems = 260
HQCatalog.SellRate = 0.5
HQCatalog.DoorCells = 2 -- half width of the front door, in cells

-- One stage per 10 levels. Width x Depth in studs. The building fills most of the lot and
-- grows up (see Floors); only a strip by the street is the yard the player decorates.
-- Sizes only ever grow (12/2026: 38 x 40 .. 64 x 56 became 56 x 64 .. 80 x 72, the office
-- looked tiny on its lot), so every item placed in an older, smaller office still fits.
-- Depth stays <= 72: HQExterior's strip in front of the building must end before the yard;
-- width stays <= 80: the lot's sign stands at x = -41 and the garage lot starts at x = 53.
HQCatalog.Stages = {
    { UnlockLevel = 1, Width = 56, Depth = 64 },
    { UnlockLevel = 10, Width = 60, Depth = 66 },
    { UnlockLevel = 20, Width = 64, Depth = 68 },
    { UnlockLevel = 30, Width = 70, Depth = 70 },
    { UnlockLevel = 40, Width = 76, Depth = 72 },
    { UnlockLevel = 50, Width = 80, Depth = 72 },
}

-- Storeys the player can furnish. Every storey has the footprint of the current stage.
-- 12/2026: the office opened a storey at 5, 10, 18, 27 and 38 and looked like a glass tower
-- at level 8. Now it is one storey until 20, the second at 20, the third at 30 and the roof
-- terrace at 40 (Tower). HQService checks the items again whenever the storey count changes,
-- so anything on a storey that is not there (any more) moves to a free spot or is refunded.
HQCatalog.Floors = {
    { UnlockLevel = 1 },
    { UnlockLevel = 20 },
    { UnlockLevel = 30 },
}

-- The building's own milestones (on top of the floors and stages): each one changes how the
-- whole building looks. HQRendererCore draws them; the Upgrades menu and the level-up list
-- show them next to the HQExterior features (texts hq.ext.<Id>). Before Cleanup the office is
-- the uncle's run-down house, before Renovation it is repaired but not painted
-- (HQCatalog.conditionFor).
HQCatalog.Tower = {
    { Level = 10, Id = "Cleanup" }, -- the junk, boards, stains and cracks are gone
    { Level = 13, Id = "NewLights" }, -- panel lights instead of bare bulbs and tubes
    { Level = 15, Id = "Renovation" }, -- walls painted, windows washed, the chosen facade
    { Level = 17, Id = "SteelFrame" }, -- dark steel columns up the corners and the facade
    { Level = 20, Id = "Atrium" }, -- an open lobby up through the storeys, with open stairs
    { Level = 22, Id = "WhiteBands" }, -- white slab edges at every floor
    { Level = 25, Id = "Balconies" }, -- glass balconies on the upper floors
    { Level = 28, Id = "LedColumns" }, -- LED strips up the front columns
    { Level = 40, Id = "RoofTerrace" }, -- the stairs go on up to a deck with glass railings
    { Level = 42, Id = "Pergola" }, -- a lit canopy over the roof terrace
    { Level = 44, Id = "PergolaNeon" }, -- a neon line in the brand colour along the canopy
    { Level = 46, Id = "SkyGarden" }, -- trees and hedges on the roof
    { Level = 48, Id = "RoofLounge" }, -- sofas and a bar under the canopy
    { Level = 50, Id = "RoofPool" }, -- a rooftop pool with loungers
}

-- How worn the building looks: "Rundown" (the uncle's old house: grime, brown windows, a
-- boarded window, stains, junk, bare bulbs), "Unpainted" (repaired, but bare primer walls,
-- streaky windows and the painters' gear outside) or "Fresh" (painted, clean, the facade style
-- the player chose).
-- fixups: the repairs bought with the toolbox before Cleanup (data.HQ.Fixups, Config.Intro.Fixups);
-- the last one (Grime) makes the house "Unpainted" early.
function HQCatalog.conditionFor(level: number, fixups: { [string]: boolean }?): string
    if not HQCatalog.hasTower(level, "Cleanup") and not (fixups and fixups.Grime) then
        return "Rundown"
    elseif not HQCatalog.hasTower(level, "Renovation") then
        return "Unpainted"
    end
    return "Fresh"
end

-- true when the tower milestone `id` is reached at `level`.
function HQCatalog.hasTower(level: number, id: string): boolean
    for _, step in HQCatalog.Tower do
        if step.Id == id then
            return level >= step.Level
        end
    end
    return false
end

-- How many tower milestones are reached at `level` (they come in level order).
function HQCatalog.towerCount(level: number): number
    local count = 0
    for _, step in HQCatalog.Tower do
        if level >= step.Level then
            count += 1
        end
    end
    return count
end

-- Studs from the ground floor up to the floor of storey `floor` (0 for the yard).
function HQCatalog.floorY(floor: number?): number
    floor = floor or 1
    if floor <= 1 then
        return 0
    end
    return HQCatalog.WallHeight + HQCatalog.SlabThickness + (floor - 2) * (HQCatalog.StoreyHeight + HQCatalog.SlabThickness)
end

-- The desk with the company computer (Studio model Plot_<i>.CompanyOffice) stands here unless
-- the player moved it: build mode moves and turns it like an item (Items.ComputerDesk, saved
-- as hq.Computer = { X, Z, R }). It is never bought or sold and stays on the ground floor.
HQCatalog.ComputerZone = { X = -4, Z = 9, W = 8, D = 7 }
-- The open stairs (once there is a second storey): straight flights stacked one above the
-- other on the left side of the atrium, each rising from the front gallery of one storey back
-- to the next storey. Cells; on the ground floor nothing is built here once the stairs exist
-- (z 15..30 is the flight, 31..32 the space at its foot). Studs: x -18..-12, z 30..66.
-- Until 12/2026 a walled U-stair stood by the back wall (x -7, z 1, 5 x 8 cells): it made the
-- office feel cramped.
HQCatalog.StairZone = { X = -9, Z = 15, W = 3, D = 18 }
-- The atrium: an open lobby behind the front door, up through every storey to a skylight (to
-- the roof once there is a terrace). It is big on purpose: the upper storeys are galleries
-- round it, so the ground floor stays open to the top. On the upper storeys Atrium is a hole
-- in the floor with glass railings round it; nothing is built in AtriumKeep there (the hole,
-- plus the walkway past the stairs to the front gallery). Void in studs: x -18..18, z 30..62.
HQCatalog.Atrium = { X = -9, Z = 15, W = 18, D = 16 }
HQCatalog.AtriumKeep = { X = -12, Z = 14, W = 21, D = 19 }
-- Uncle's vault (Shared/Secrets) on the 2nd storey: the front corner right of the atrium's
-- hole, door towards the stairs. Cells x X .. X + W - 1, the last D cells before the front
-- wall (so it moves with the stage's depth). Nothing is built there on storey 2.
-- Until 12/2026 it stood on the narrow front gallery, squeezed against the railing.
HQCatalog.VaultKeep = { X = 10, W = 4, D = 4 }
-- The side door in the +X wall (the garage side): cells Z .. Z + D - 1 next to that wall.
HQCatalog.SideDoor = { Z = 4, D = 4 }
-- The front yard by the street (cells, inclusive): z 86..104 studs from the back wall. It is
-- in front of the biggest stage, so it never moves; between it and the building is a paved
-- forecourt with HQExterior's level pieces. PathHalf cells either side of the centre line
-- stay free as the path to the front door. Until 12/2026 it began at MinZ = 35 (HQService
-- moves the old yard items once, LAYOUT_VERSION 5).
HQCatalog.Yard = { MinX = -21, MaxX = 20, MinZ = 43, MaxZ = 51, PathHalf = 2 }
-- The front corner of the yard on the -x side (cells; studs x -42..-34, z 94..104) is uncle's
-- X (Shared/Secrets, the buried chest): nothing is built there.
HQCatalog.SecretZone = { X = -21, Z = 47, W = 4, D = 5 }

-- Garage bays are not built inside: they stand in these 8 fixed slots on the parking lot
-- left of the office (seen from the street, Plot_<i>.Block.ParkingLot), between the white
-- stall lines of the lot. Grid cells like the items; rotation 1 = the open end faces the
-- office.
HQCatalog.GarageSlots = {}
for index = 0, 7 do
    table.insert(HQCatalog.GarageSlots, { X = 28, Z = 2 + index * 6, R = 1 })
end
-- The parking lot surface is a little above the office floor.
HQCatalog.GarageLift = 0.17
-- The warden's own patrol car parks in this garage slot when it is not out (GearService);
-- garage bays (company cars) use the other slots. Old saves may still have a bay here: it
-- stays, and the patrol car takes the first free slot instead.
HQCatalog.PlayerCarSlot = 1

-- Floor plans: which partition lines are built (see HQLayout.isPartition).
HQCatalog.Layouts = {
    { Id = "Open", UnlockLevel = 1 },
    { Id = "BackRoom", UnlockLevel = 3, Back = true },
    { Id = "Wings", UnlockLevel = 10, Wings = true },
    { Id = "Suite", UnlockLevel = 20, Back = true, Wings = true },
}

HQCatalog.StyleOrder = { "Walls", "Floor", "Roof", "Facade", "Yard", "Accent" }
HQCatalog.Styles = {
    -- The ground of the front yard (the path to the door is always paved).
    Yard = {
        { Id = "Grass", Color = RGB(96, 166, 78), Material = M.Grass, UnlockLevel = 1 },
        { Id = "Paving", Color = RGB(176, 172, 164), Material = M.Pavement, UnlockLevel = 1 },
        { Id = "Lot", Color = RGB(120, 124, 132), Material = M.Concrete, UnlockLevel = 1 },
        { Id = "Garden", Color = RGB(78, 140, 64), Material = M.LeafyGrass, UnlockLevel = 8, Border = RGB(150, 104, 66) },
        { Id = "Sand", Color = RGB(222, 200, 150), Material = M.Sand, UnlockLevel = 16 },
        { Id = "Stone", Color = RGB(150, 150, 156), Material = M.Cobblestone, UnlockLevel = 22 },
        { Id = "Marble", Color = RGB(232, 228, 220), Material = M.Marble, UnlockLevel = 36, Border = GOLD },
    },
    -- The brand colour: flags, banners, the awning and the company name on the signs.
    Accent = {
        { Id = "Blue", Color = RGB(52, 120, 246), UnlockLevel = 1 },
        { Id = "Yellow", Color = RGB(255, 196, 61), UnlockLevel = 1 },
        { Id = "Red", Color = RGB(220, 60, 60), UnlockLevel = 3 },
        { Id = "Green", Color = RGB(46, 170, 90), UnlockLevel = 6 },
        { Id = "Orange", Color = RGB(245, 140, 40), UnlockLevel = 10 },
        { Id = "Purple", Color = RGB(150, 84, 220), UnlockLevel = 14 },
        { Id = "Pink", Color = RGB(255, 110, 180), UnlockLevel = 20 },
        { Id = "Black", Color = RGB(40, 42, 50), UnlockLevel = 26 },
        { Id = "Gold", Color = RGB(236, 186, 60), UnlockLevel = 34 },
    },
    Walls = {
        { Id = "White", Color = RGB(232, 234, 238), Material = M.SmoothPlastic, UnlockLevel = 1 },
        { Id = "Concrete", Color = RGB(160, 162, 168), Material = M.Concrete, UnlockLevel = 1 },
        { Id = "Brick", Color = RGB(168, 92, 74), Material = M.Brick, UnlockLevel = 15 },
        { Id = "Blue", Color = RGB(52, 84, 140), Material = M.SmoothPlastic, UnlockLevel = 15 },
        { Id = "Yellow", Color = RGB(236, 196, 84), Material = M.SmoothPlastic, UnlockLevel = 16 },
        { Id = "Wood", Color = RGB(150, 108, 72), Material = M.WoodPlanks, UnlockLevel = 21 },
        { Id = "Black", Color = RGB(44, 46, 54), Material = M.SmoothPlastic, UnlockLevel = 29 },
        { Id = "Marble", Color = RGB(226, 222, 214), Material = M.Marble, UnlockLevel = 39 },
    },
    Floor = {
        { Id = "Concrete", Color = RGB(150, 152, 158), Material = M.Concrete, UnlockLevel = 1 },
        { Id = "Wood", Color = RGB(166, 122, 80), Material = M.WoodPlanks, UnlockLevel = 1 },
        { Id = "GrayCarpet", Color = RGB(94, 98, 108), Material = M.Fabric, UnlockLevel = 9 },
        { Id = "BlueCarpet", Color = RGB(52, 74, 120), Material = M.Fabric, UnlockLevel = 9 },
        { Id = "Tile", Color = RGB(214, 216, 220), Material = M.Slate, UnlockLevel = 17 },
        { Id = "Marble", Color = RGB(236, 232, 224), Material = M.Marble, UnlockLevel = 35 },
    },
    Roof = {
        { Id = "Dark", Color = RGB(60, 64, 74), Material = M.SmoothPlastic, UnlockLevel = 1 },
        { Id = "Red", Color = RGB(160, 62, 54), Material = M.SmoothPlastic, UnlockLevel = 9 },
        { Id = "Blue", Color = RGB(44, 78, 136), Material = M.SmoothPlastic, UnlockLevel = 9 },
        { Id = "GreenRoof", Color = RGB(92, 148, 72), Material = M.Grass, UnlockLevel = 25 },
    },
    -- How the outside walls look (HQRenderer). Front / Side: "Glass" (floor-to-ceiling) or
    -- "Windows" (a band of windows). Mullion = width of the posts between panes (MullionColor
    -- or the wall colour), Spacing = studs between posts, Band = glass height on upper
    -- storeys, Trim = a neon strip at every floor, Fins = deep vertical fins on upper storeys.
    -- Old saves stored 1 Basic / 2 Windows / 3 Glass: HQService moves them to this list.
    Facade = {
        { Id = "Glass", UnlockLevel = 1, Front = "Glass", Side = "Glass", GlassColor = RGB(120, 168, 205), GlassTransparency = 0.35,
            Mullion = 0.7, Spacing = 6, Band = { 1.4, 11.6 } },
        { Id = "Windows", UnlockLevel = 1, Front = "Windows", Side = "Windows", GlassColor = RGB(150, 196, 224), GlassTransparency = 0.45,
            Mullion = 0.9, Spacing = 7.5, Band = { 2.4, 10.2 } },
        { Id = "Midnight", UnlockLevel = 15, Front = "Glass", Side = "Glass", GlassColor = RGB(34, 40, 58), GlassTransparency = 0.15,
            Mullion = 0.5, MullionColor = RGB(20, 22, 28), Spacing = 5, Band = { 1, 11.8 }, Trim = RGB(255, 196, 61) },
        { Id = "Neon", UnlockLevel = 16, Front = "Glass", Side = "Glass", GlassColor = RGB(70, 110, 160), GlassTransparency = 0.25,
            Mullion = 0.5, MullionColor = RGB(30, 34, 44), Spacing = 6, Band = { 1.2, 11.6 }, Trim = RGB(60, 230, 255) },
        { Id = "Emerald", UnlockLevel = 18, Front = "Glass", Side = "Windows", GlassColor = RGB(70, 160, 130), GlassTransparency = 0.3,
            Mullion = 0.6, MullionColor = RGB(236, 238, 242), Spacing = 4.5, Band = { 1.4, 11.4 }, Fins = true },
        { Id = "Copper", UnlockLevel = 26, Front = "Glass", Side = "Glass", GlassColor = RGB(150, 110, 70), GlassTransparency = 0.25,
            Mullion = 0.8, MullionColor = RGB(184, 115, 51), Spacing = 4, Band = { 1.2, 11.6 }, Fins = true },
        { Id = "Skyline", UnlockLevel = 34, Front = "Glass", Side = "Glass", GlassColor = RGB(196, 214, 230), GlassTransparency = 0.1,
            Mullion = 0.3, MullionColor = RGB(210, 214, 220), Spacing = 8, Band = { 0.8, 12 }, Trim = RGB(255, 255, 255) },
        { Id = "Royal", UnlockLevel = 45, Front = "Glass", Side = "Glass", GlassColor = RGB(28, 30, 44), GlassTransparency = 0.12,
            Mullion = 0.7, MullionColor = RGB(212, 175, 55), Spacing = 5, Band = { 1, 11.8 }, Trim = RGB(255, 210, 90), Fins = true },
    },
}

-- Build menu tabs (the Yard tab places on the front yard, the rest inside).
HQCatalog.Categories = {
    { Id = "Work", Icon = "\u{1F5A5}\u{FE0F}" },
    { Id = "Machine", Icon = "\u{2699}\u{FE0F}" },
    { Id = "Furniture", Icon = "\u{1F6CB}\u{FE0F}" },
    { Id = "Decor", Icon = "\u{1FAB4}" },
    { Id = "Yard", Icon = "\u{1F333}" },
}

-- Max = how many may be placed; MaxFrom = limited by Progression.capacity(MaxFrom) instead.
-- Cost of the n-th one = Cost * CostGrowth ^ (n - 1). Effects work only while placed.
-- Not in ItemOrder (no build tile, no price): only the computer desk's footprint, so the
-- build mode can move it like an item. Its model is the Studio desk, so no Parts.
HQCatalog.ComputerItem = "ComputerDesk"

HQCatalog.ItemOrder = {
    -- Work
    "Workstation", "GarageBay", "ReceptionDesk", "DispatchConsole", "BossDesk", "Conference",
    -- Machines
    "Coffee", "VendingMachine", "Locker", "Kitchenette", "ScannerDock", "EvidenceLocker", "Printer",
    "ArcadeMachine", "ServerRack", "TrainingDesk", "LawLibrary", "ControlRoom", "Safe",
    -- Furniture
    "Chair", "Armchair", "BeanBag", "CoffeeTable", "Table", "Sofa", "FilingCabinet", "Bookshelf",
    "TVStand", "Fridge", "Divider", "Rug", "PoolTable",
    -- Decor
    "Plant", "BigPlant", "Cactus", "Lamp", "WaterCooler", "ConeStack", "Barrier", "Globe", "FloorClock",
    "Whiteboard", "CityMap", "NeonSign", "Trophy", "Aquarium",
    -- Yard
    "Lawn", "Paving", "Bench", "Planter", "FlowerBed", "Hedge", "Tree", "Palm", "LampPost", "YardBins",
    "Bollard", "BikeRack", "Flagpole", "PicnicTable", "EvCharger", "MonumentSign", "Pond", "Fountain",
    "Gazebo", "YardStatue",
}
HQCatalog.Items = {
    ComputerDesk = {
        Icon = "\u{1F5A5}\u{FE0F}", Category = "Work", W = 8, D = 7, UnlockLevel = 1, Max = 1,
        Cost = 0, CostGrowth = 1, Fixed = true, Parts = {},
    },
    Workstation = {
        Icon = "\u{1F5A5}\u{FE0F}", Category = "Work", W = 4, D = 3, UnlockLevel = 1, MaxFrom = "Employees",
        Cost = 150, CostGrowth = 1.6, Effects = { EmployeeSlots = { Add = 1 } },
        Parts = {
            { V(7, 0.3, 3), V(0, 2.9, 0.6), WOOD, M.WoodPlanks },
            { V(0.3, 2.8, 2.8), V(-3.2, 1.4, 0.6), DARK }, { V(0.3, 2.8, 2.8), V(3.2, 1.4, 0.6), DARK },
            { V(2.6, 1.6, 0.2), V(0, 4.2, 1.2), DARK }, { V(2.4, 1.4, 0.05), V(0, 4.2, 1.08), SCREEN, M.Neon },
            { V(0.4, 0.5, 0.4), V(0, 3.25, 1.2), METAL }, { V(1.8, 0.1, 0.6), V(0, 3.1, 0.1), WHITE },
            { V(1.8, 0.3, 1.8), V(0, 1.8, -1.6), BLUE, M.Fabric }, { V(1.8, 2, 0.3), V(0, 2.9, -2.4), BLUE, M.Fabric },
            { V(0.4, 1.7, 0.4), V(0, 0.85, -1.6), METAL },
        },
    },
    GarageBay = {
        Icon = "\u{1F697}", Category = "Work", W = 5, D = 10, UnlockLevel = 19, MaxFrom = "Vehicles", Outdoor = true,
        Cost = 800, CostGrowth = 1.35, Effects = { VehicleSlots = { Add = 1 } },
        Parts = {
            { V(9.6, 0.06, 19.6), V(0, 0.03, 0), RGB(62, 66, 74), M.Asphalt },
            { V(0.3, 0.08, 19.6), V(-4.7, 0.05, 0), YELLOW }, { V(0.3, 0.08, 19.6), V(4.7, 0.05, 0), YELLOW },
            { V(9.6, 0.08, 0.3), V(0, 0.05, 9.6), YELLOW }, { V(5, 0.5, 0.8), V(0, 0.25, 8), RGB(230, 120, 40) },
            { V(1.2, 3.4, 1), V(3.8, 1.7, 8.8), RGB(190, 50, 46) },
        },
    },
    Coffee = {
        Icon = "\u{2615}", Category = "Machine", W = 2, D = 1, UnlockLevel = 5, Max = 2,
        Cost = 220, CostGrowth = 2, Effects = { EmployeeOutput = { Bonus = 0.05 } },
        Parts = {
            { V(3.8, 3, 1.8), V(0, 1.5, 0), WOOD, M.WoodPlanks }, { V(1.4, 1.8, 1.2), V(-0.8, 3.9, 0.1), DARK },
            { V(0.5, 0.6, 0.5), V(-0.8, 3.4, -0.4), WHITE }, { V(0.4, 0.5, 0.4), V(0.7, 3.25, 0), WHITE }, { V(0.4, 0.5, 0.4), V(1.3, 3.25, 0), YELLOW },
        },
    },
    Locker = {
        Icon = "\u{1F9E5}", Category = "Machine", W = 2, D = 1, UnlockLevel = 8, Max = 2,
        Cost = 300, CostGrowth = 2, Effects = { WalkSpeed = { Add = 1 } },
        Parts = {
            { V(3.8, 6.4, 1.7), V(0, 3.2, 0), BLUE, M.Metal }, { V(0.08, 6, 0.1), V(0, 3.2, -0.86), DARK },
            { V(0.2, 0.6, 0.15), V(-0.4, 3.2, -0.9), METAL }, { V(0.2, 0.6, 0.15), V(0.4, 3.2, -0.9), METAL },
        },
    },
    Printer = {
        Icon = "\u{1F5A8}\u{FE0F}", Category = "Machine", W = 2, D = 2, UnlockLevel = 16, Max = 2,
        Cost = 900, CostGrowth = 2, Effects = { TicketReward = { Bonus = 0.05 } },
        Parts = {
            { V(3.4, 3.2, 3), V(0, 1.6, 0), WHITE }, { V(3.4, 0.6, 3), V(0, 3.5, 0), DARK },
            { V(2, 0.1, 1.2), V(0, 2.4, -1.8), WHITE }, { V(1, 0.5, 0.1), V(0.9, 3.5, -1.52), GREEN, M.Neon },
        },
    },
    ServerRack = {
        Icon = "\u{1F5C4}\u{FE0F}", Category = "Machine", W = 2, D = 2, UnlockLevel = 22, Max = 3,
        Cost = 1600, CostGrowth = 1.8, Effects = { ScanDistance = { Add = 5 } },
        Parts = {
            { V(3.2, 7.6, 3.2), V(0, 3.8, 0), DARK, M.Metal }, { V(2.6, 0.2, 0.1), V(0, 6.4, -1.62), SCREEN, M.Neon },
            { V(2.6, 0.2, 0.1), V(0, 5, -1.62), GREEN, M.Neon }, { V(2.6, 0.2, 0.1), V(0, 3.6, -1.62), SCREEN, M.Neon }, { V(2.6, 0.2, 0.1), V(0, 2.2, -1.62), GREEN, M.Neon },
        },
    },
    TrainingDesk = {
        Icon = "\u{1F393}", Category = "Machine", W = 4, D = 3, UnlockLevel = 24, Max = 3,
        Cost = 2200, CostGrowth = 1.8, Effects = { XpGain = { Bonus = 0.05 } },
        Parts = {
            { V(6, 4, 0.2), V(0, 5, 2.6), WHITE }, { V(6.4, 0.2, 0.3), V(0, 7.1, 2.6), DARK }, { V(0.3, 7, 0.3), V(-3, 3.5, 2.6), DARK }, { V(0.3, 7, 0.3), V(3, 3.5, 2.6), DARK },
            { V(1.8, 0.3, 1.6), V(-1.8, 1.7, -0.8), YELLOW }, { V(1.8, 0.3, 1.6), V(1.8, 1.7, -0.8), YELLOW }, { V(0.4, 1.6, 0.4), V(-1.8, 0.8, -0.8), METAL }, { V(0.4, 1.6, 0.4), V(1.8, 0.8, -0.8), METAL },
        },
    },
    LawLibrary = {
        Icon = "\u{2696}\u{FE0F}", Category = "Machine", W = 4, D = 1, UnlockLevel = 27, Max = 2,
        Cost = 2600, CostGrowth = 2, Effects = { PenaltyFactor = { Bonus = -0.05 } },
        Parts = {
            { V(7.8, 8, 0.3), V(0, 4, 0.7), WOOD, M.WoodPlanks }, { V(7.8, 0.3, 1.6), V(0, 0.5, 0), WOOD }, { V(7.8, 0.3, 1.6), V(0, 3, 0), WOOD }, { V(7.8, 0.3, 1.6), V(0, 5.5, 0), WOOD }, { V(7.8, 0.3, 1.6), V(0, 7.9, 0), WOOD },
            { V(7, 1.8, 1.1), V(0, 1.6, 0), RGB(130, 44, 44) }, { V(7, 1.8, 1.1), V(0, 4.1, 0), RGB(40, 74, 60) }, { V(7, 1.8, 1.1), V(0, 6.6, 0), RGB(46, 60, 110) },
        },
    },
    ControlRoom = {
        Icon = "\u{1F4FA}", Category = "Machine", W = 5, D = 3, UnlockLevel = 31, Max = 3,
        Cost = 5200, CostGrowth = 1.8, Effects = { EmployeeOutput = { Bonus = 0.1 } },
        Parts = {
            { V(9.4, 5.6, 0.4), V(0, 5.4, 2.5), DARK }, { V(2.8, 2.3, 0.1), V(-3, 6.7, 2.25), SCREEN, M.Neon }, { V(2.8, 2.3, 0.1), V(0, 6.7, 2.25), GREEN, M.Neon }, { V(2.8, 2.3, 0.1), V(3, 6.7, 2.25), SCREEN, M.Neon },
            { V(2.8, 2.3, 0.1), V(-3, 4.1, 2.25), GREEN, M.Neon }, { V(2.8, 2.3, 0.1), V(0, 4.1, 2.25), SCREEN, M.Neon }, { V(2.8, 2.3, 0.1), V(3, 4.1, 2.25), GREEN, M.Neon },
            { V(9, 2.8, 2), V(0, 1.4, 0), METAL, M.Metal },
        },
    },
    Safe = {
        Icon = "\u{1F4B0}", Category = "Machine", W = 2, D = 2, UnlockLevel = 36, Max = 2,
        Cost = 8000, CostGrowth = 2, Effects = { TicketReward = { Bonus = 0.08 } },
        Parts = { { V(3.4, 4, 3.2), V(0, 2, 0), DARK, M.Metal }, { V(2.6, 3.2, 0.2), V(0, 2, -1.7), METAL, M.Metal }, { V(0.8, 0.8, 0.3), V(0, 2, -1.9), YELLOW } },
    },
    Plant = {
        Icon = "\u{1F33F}", Category = "Decor", W = 1, D = 1, UnlockLevel = 1, Max = 20, Cost = 25, CostGrowth = 1,
        Parts = { { V(1.2, 1.4, 1.2), V(0, 0.7, 0), WHITE }, { V(1.7, 2.2, 1.7), V(0, 2.5, 0), GREEN, M.Grass } },
    },
    Lamp = {
        Icon = "\u{1F4A1}", Category = "Decor", W = 1, D = 1, UnlockLevel = 1, Max = 10, Cost = 40, CostGrowth = 1, Light = V(0, 5.4, 0),
        Parts = { { V(1, 0.2, 1), V(0, 0.1, 0), DARK }, { V(0.2, 5, 0.2), V(0, 2.5, 0), DARK }, { V(1.2, 1.1, 1.2), V(0, 5.4, 0), RGB(255, 226, 160), M.Neon } },
    },
    Chair = {
        Icon = "\u{1FA91}", Category = "Furniture", W = 1, D = 1, UnlockLevel = 2, Max = 20, Cost = 30, CostGrowth = 1,
        Parts = { { V(1.6, 0.3, 1.6), V(0, 1.7, 0), BLUE, M.Fabric }, { V(1.6, 1.9, 0.3), V(0, 2.7, 0.7), BLUE, M.Fabric }, { V(0.4, 1.6, 0.4), V(0, 0.8, 0), METAL } },
    },
    Table = {
        Icon = "\u{1FAB5}", Category = "Furniture", W = 4, D = 2, UnlockLevel = 4, Max = 6, Cost = 120, CostGrowth = 1,
        Parts = { { V(7.4, 0.3, 3.6), V(0, 2.8, 0), WOOD, M.WoodPlanks }, { V(0.6, 2.7, 2.4), V(-2.6, 1.35, 0), DARK }, { V(0.6, 2.7, 2.4), V(2.6, 1.35, 0), DARK } },
    },
    Sofa = {
        Icon = "\u{1F6CB}\u{FE0F}", Category = "Furniture", W = 3, D = 2, UnlockLevel = 7, Max = 6, Cost = 160, CostGrowth = 1,
        Parts = { { V(5.6, 1.6, 2.8), V(0, 0.8, 0), BLUE, M.Fabric }, { V(5.6, 2, 0.8), V(0, 2.4, 1), BLUE, M.Fabric }, { V(0.7, 2.4, 2.8), V(-2.6, 1.2, 0), DARK, M.Fabric }, { V(0.7, 2.4, 2.8), V(2.6, 1.2, 0), DARK, M.Fabric } },
    },
    Bookshelf = {
        Icon = "\u{1F4DA}", Category = "Furniture", W = 3, D = 1, UnlockLevel = 11, Max = 8, Cost = 180, CostGrowth = 1,
        Parts = { { V(5.6, 6.6, 0.2), V(0, 3.3, 0.7), WOOD }, { V(5.6, 0.3, 1.4), V(0, 0.4, 0), WOOD }, { V(5.6, 0.3, 1.4), V(0, 3.4, 0), WOOD }, { V(5.6, 0.3, 1.4), V(0, 6.5, 0), WOOD }, { V(5, 1.8, 1), V(0, 1.5, 0), RGB(190, 90, 60) }, { V(5, 1.8, 1), V(0, 4.5, 0), GREEN } },
    },
    WaterCooler = {
        Icon = "\u{1F4A7}", Category = "Decor", W = 1, D = 1, UnlockLevel = 13, Max = 4, Cost = 140, CostGrowth = 1,
        Parts = { { V(1.5, 3.2, 1.5), V(0, 1.6, 0), WHITE }, { V(1.1, 1.6, 1.1), V(0, 4, 0), RGB(130, 200, 240), M.Glass } },
    },
    Whiteboard = {
        Icon = "\u{1F4CB}", Category = "Decor", W = 3, D = 1, UnlockLevel = 15, Max = 4, Cost = 200, CostGrowth = 1,
        Parts = { { V(5.4, 3.6, 0.2), V(0, 4.6, 0), WHITE }, { V(0.2, 6.4, 0.2), V(-2.6, 3.2, 0), METAL }, { V(0.2, 6.4, 0.2), V(2.6, 3.2, 0), METAL }, { V(3, 0.15, 0.1), V(-0.6, 5.4, -0.15), BLUE }, { V(2, 0.15, 0.1), V(-1, 4.6, -0.15), RGB(200, 60, 50) } },
    },
    Trophy = {
        Icon = "\u{1F3C6}", Category = "Decor", W = 2, D = 1, UnlockLevel = 20, Max = 3, Cost = 900, CostGrowth = 1,
        Parts = { { V(3.6, 2.6, 1.6), V(0, 1.3, 0), DARK }, { V(0.9, 1.4, 0.9), V(-0.9, 3.3, 0), YELLOW, M.Metal }, { V(0.8, 1, 0.8), V(0.9, 3.1, 0), METAL, M.Metal } },
    },
    Aquarium = {
        Icon = "\u{1F420}", Category = "Decor", W = 3, D = 1, UnlockLevel = 33, Max = 2, Cost = 2400, CostGrowth = 1,
        Parts = { { V(5.4, 2.4, 1.7), V(0, 1.2, 0), DARK }, { V(5.2, 2.4, 1.6), V(0, 3.6, 0), RGB(80, 170, 220), M.Glass }, { V(0.7, 0.4, 0.2), V(-1, 3.6, -0.9), RGB(255, 140, 40), M.Neon } },
    },

    -- Work ---------------------------------------------------------------------------------
    ReceptionDesk = {
        Icon = "\u{1F6CE}\u{FE0F}", Category = "Work", W = 4, D = 2, UnlockLevel = 6, Max = 1,
        Cost = 600, CostGrowth = 1, Effects = { TicketReward = { Bonus = 0.03 } },
        Parts = {
            { V(7.6, 3.4, 0.6), V(0, 1.7, -1.5), WHITE }, { V(0.6, 3.4, 3.2), V(-3.5, 1.7, 0.1), WHITE },
            { V(8, 0.3, 1.4), V(0, 3.55, -1.4), LIGHTWOOD, M.WoodPlanks }, { V(7.4, 0.25, 2.6), V(0, 2.6, 0.4), LIGHTWOOD, M.WoodPlanks },
            { V(4.5, 0.5, 0.08), V(0, 2.3, -1.84), "Accent", M.Neon }, { V(1.8, 1.2, 0.15), V(1.4, 3.6, 0.8), DARK },
            { V(1.6, 1, 0.05), V(1.4, 3.6, 0.7), SCREEN, M.Neon }, { V(0.9, 0.4, 0.6), V(-1.4, 2.93, 0.5), WHITE },
            { V(1.6, 0.3, 1.6), V(0.5, 1.7, 1.1), DARK, M.Fabric },
        },
    },
    DispatchConsole = {
        Icon = "\u{1F4FB}", Category = "Work", W = 4, D = 2, UnlockLevel = 18, Max = 2,
        Cost = 3000, CostGrowth = 1.8, Effects = { EmployeeOutput = { Bonus = 0.06 } },
        Parts = {
            { V(7.8, 2.6, 2.2), V(0, 1.3, 0.8), DARK, M.Metal }, { V(7.8, 0.2, 2.4), V(0, 2.7, 0.7), METAL, M.Metal },
            { V(2.4, 1.8, 0.2), V(-2.6, 4, 1.7), BLACK }, { V(2.4, 1.8, 0.2), V(0, 4, 1.7), BLACK }, { V(2.4, 1.8, 0.2), V(2.6, 4, 1.7), BLACK },
            { V(2.2, 1.6, 0.05), V(-2.6, 4, 1.58), SCREEN, M.Neon }, { V(2.2, 1.6, 0.05), V(0, 4, 1.58), GREEN, M.Neon }, { V(2.2, 1.6, 0.05), V(2.6, 4, 1.58), SCREEN, M.Neon },
            { V(0.2, 1, 0.2), V(1.6, 3.3, 0.2), METAL }, { V(0.5, 0.4, 0.5), V(1.6, 3.9, 0.2), BLACK },
            { V(1.8, 0.3, 1.6), V(0, 1.7, -1.1), RED, M.Fabric }, { V(0.4, 1.6, 0.4), V(0, 0.8, -1.1), METAL },
        },
    },
    BossDesk = {
        Icon = "\u{1F454}", Category = "Work", W = 4, D = 3, UnlockLevel = 14, Max = 1,
        Cost = 2500, CostGrowth = 1, Effects = { XpGain = { Bonus = 0.04 } },
        Parts = {
            { V(7.4, 0.35, 3.4), V(0, 3, 0.4), RGB(70, 44, 30), M.Wood }, { V(7.2, 2.8, 0.3), V(0, 1.4, -1.15), RGB(70, 44, 30), M.Wood },
            { V(0.4, 2.8, 3.2), V(-3.4, 1.4, 0.4), RGB(70, 44, 30), M.Wood }, { V(0.4, 2.8, 3.2), V(3.4, 1.4, 0.4), RGB(70, 44, 30), M.Wood },
            { V(2.4, 0.4, 2.2), V(0, 1.8, 2.3), LEATHER, M.Fabric }, { V(2.4, 3, 0.5), V(0, 3.3, 2.8), LEATHER, M.Fabric },
            { V(2, 0.5, 0.2), V(-1.8, 3.4, -0.9), GOLD, M.Metal }, { V(0.4, 1.4, 0.4), V(2.6, 3.9, 1.2), GOLD, M.Metal },
            { V(1.2, 0.6, 1.2), V(2.6, 4.8, 1.2), RGB(60, 140, 80) }, { V(1.6, 1.1, 0.12), V(0.4, 3.75, 1.1), BLACK },
        },
    },
    Conference = {
        Icon = "\u{1F91D}", Category = "Work", W = 6, D = 4, UnlockLevel = 16, Max = 2,
        Cost = 1400, CostGrowth = 1.5, Effects = { XpGain = { Bonus = 0.02 } },
        Parts = {
            { V(10, 0.35, 4.2), V(0, 2.8, 0), WOOD, M.WoodPlanks }, { V(1.2, 2.6, 2.4), V(-3.5, 1.3, 0), DARK }, { V(1.2, 2.6, 2.4), V(3.5, 1.3, 0), DARK },
            { V(1, 0.2, 1), V(0, 3.05, 0), BLACK },
            { V(1.8, 0.3, 1.6), V(-3.2, 1.7, -3), BLUE, M.Fabric }, { V(1.8, 0.3, 1.6), V(0, 1.7, -3), BLUE, M.Fabric }, { V(1.8, 0.3, 1.6), V(3.2, 1.7, -3), BLUE, M.Fabric },
            { V(1.8, 1.8, 0.3), V(-3.2, 2.6, -3.7), BLUE, M.Fabric }, { V(1.8, 1.8, 0.3), V(0, 2.6, -3.7), BLUE, M.Fabric }, { V(1.8, 1.8, 0.3), V(3.2, 2.6, -3.7), BLUE, M.Fabric },
            { V(1.8, 0.3, 1.6), V(-3.2, 1.7, 3), BLUE, M.Fabric }, { V(1.8, 0.3, 1.6), V(0, 1.7, 3), BLUE, M.Fabric }, { V(1.8, 0.3, 1.6), V(3.2, 1.7, 3), BLUE, M.Fabric },
            { V(1.8, 1.8, 0.3), V(-3.2, 2.6, 3.7), BLUE, M.Fabric }, { V(1.8, 1.8, 0.3), V(0, 2.6, 3.7), BLUE, M.Fabric }, { V(1.8, 1.8, 0.3), V(3.2, 2.6, 3.7), BLUE, M.Fabric },
        },
    },

    -- Machines -----------------------------------------------------------------------------
    VendingMachine = {
        Icon = "\u{1F964}", Category = "Machine", W = 2, D = 1, UnlockLevel = 4, Max = 2,
        Cost = 350, CostGrowth = 1.6, Effects = { EmployeeOutput = { Bonus = 0.02 } }, Light = V(-0.4, 3.8, -0.92),
        Parts = {
            { V(3.6, 6.6, 1.8), V(0, 3.3, 0), RED }, { V(2.4, 4.4, 0.1), V(-0.4, 3.8, -0.92), RGB(170, 225, 255), M.Glass },
            { V(0.8, 2, 0.1), V(1.3, 3.8, -0.92), BLACK }, { V(2.4, 0.6, 0.1), V(-0.4, 1, -0.92), BLACK },
            { V(3.6, 0.6, 0.1), V(0, 6.2, -0.92), WHITE, M.Neon },
        },
    },
    Kitchenette = {
        Icon = "\u{1F37D}\u{FE0F}", Category = "Machine", W = 4, D = 1, UnlockLevel = 8, Max = 1,
        Cost = 800, CostGrowth = 1, Effects = { EmployeeOutput = { Bonus = 0.03 } },
        Parts = {
            { V(7.8, 3, 1.8), V(0, 1.5, 0), WHITE }, { V(8, 0.25, 2), V(0, 3.1, 0), DARK, M.Slate },
            { V(1.8, 0.1, 1.2), V(-1.8, 3.25, 0), METAL, M.Metal }, { V(0.2, 0.8, 0.2), V(-1.8, 3.6, 0.6), METAL, M.Metal },
            { V(1.8, 1.1, 1.2), V(1.8, 3.8, 0.1), DARK }, { V(1.1, 0.7, 0.05), V(1.6, 3.8, -0.52), SCREEN, M.Glass },
            { V(7.8, 2, 1.2), V(0, 7, 0.4), WHITE }, { V(0.6, 0.7, 0.6), V(0.2, 3.6, 0), RED },
        },
    },
    ScannerDock = {
        Icon = "\u{1F4F2}", Category = "Machine", W = 1, D = 1, UnlockLevel = 9, Max = 2,
        Cost = 700, CostGrowth = 1.8, Effects = { ScanDistance = { Add = 3 } },
        Parts = {
            { V(1.8, 2.6, 1.6), V(0, 1.3, 0), DARK }, { V(1.8, 0.15, 1.6), V(0, 2.68, 0), METAL },
            { V(0.4, 0.8, 0.25), V(-0.55, 3.1, 0), YELLOW }, { V(0.4, 0.8, 0.25), V(0, 3.1, 0), YELLOW }, { V(0.4, 0.8, 0.25), V(0.55, 3.1, 0), YELLOW },
            { V(0.3, 0.08, 0.05), V(-0.55, 2.4, -0.82), GREEN, M.Neon }, { V(0.3, 0.08, 0.05), V(0, 2.4, -0.82), GREEN, M.Neon }, { V(0.3, 0.08, 0.05), V(0.55, 2.4, -0.82), GREEN, M.Neon },
        },
    },
    EvidenceLocker = {
        Icon = "\u{1F5C3}\u{FE0F}", Category = "Machine", W = 2, D = 1, UnlockLevel = 10, Max = 2,
        Cost = 900, CostGrowth = 1.8, Effects = { PenaltyFactor = { Bonus = -0.03 } },
        Parts = {
            { V(3.8, 6, 1.8), V(0, 3, 0), RGB(110, 116, 126), M.Metal },
            { V(3.6, 0.08, 0.05), V(0, 1.6, -0.92), DARK }, { V(3.6, 0.08, 0.05), V(0, 3, -0.92), DARK }, { V(3.6, 0.08, 0.05), V(0, 4.4, -0.92), DARK },
            { V(0.8, 0.2, 0.15), V(0, 2.3, -0.95), METAL }, { V(0.8, 0.2, 0.15), V(0, 3.7, -0.95), METAL }, { V(0.8, 0.2, 0.15), V(0, 0.9, -0.95), METAL },
            { V(1.6, 0.5, 0.05), V(0, 5.3, -0.92), YELLOW },
        },
    },
    ArcadeMachine = {
        Icon = "\u{1F579}\u{FE0F}", Category = "Machine", W = 1, D = 1, UnlockLevel = 15, Max = 2,
        Cost = 1200, CostGrowth = 1.6, Effects = { XpGain = { Bonus = 0.02 } },
        Parts = {
            { V(1.8, 5.8, 1.6), V(0, 2.9, 0.15), RGB(60, 30, 120) }, { V(1.4, 1.2, 0.05), V(0, 4.2, -0.67), RGB(255, 80, 200), M.Neon },
            { V(1.8, 0.3, 0.6), V(0, 3.1, -0.85), BLACK }, { V(0.3, 0.3, 0.3), V(-0.4, 3.4, -0.85), RED, M.Neon, "Ball" },
            { V(0.25, 0.25, 0.25), V(0.4, 3.35, -0.85), YELLOW, M.Neon, "Ball" }, { V(1.8, 0.6, 0.1), V(0, 5.4, -0.68), YELLOW, M.Neon },
        },
    },

    -- Furniture ----------------------------------------------------------------------------
    Armchair = {
        Icon = "\u{1F4BA}", Category = "Furniture", W = 2, D = 2, UnlockLevel = 5, Max = 10, Cost = 90, CostGrowth = 1,
        Parts = {
            { V(3.2, 1.2, 3), V(0, 0.9, 0), LEATHER, M.Fabric }, { V(3.2, 2.4, 0.7), V(0, 2.4, 1.3), LEATHER, M.Fabric },
            { V(0.6, 1.8, 3), V(-1.6, 1.4, 0), LEATHER, M.Fabric }, { V(0.6, 1.8, 3), V(1.6, 1.4, 0), LEATHER, M.Fabric },
            { V(2, 0.3, 2), V(0, 1.6, -0.2), RGB(120, 74, 54), M.Fabric },
        },
    },
    BeanBag = {
        Icon = "\u{1F7E0}", Category = "Furniture", W = 1, D = 1, UnlockLevel = 3, Max = 12, Cost = 45, CostGrowth = 1,
        Parts = { { V(1.9, 1.9, 1.9), V(0, 0.7, 0), ORANGE, M.Fabric, "Ball" }, { V(1.4, 1.4, 1.4), V(0, 1.2, 0.35), ORANGE, M.Fabric, "Ball" } },
    },
    CoffeeTable = {
        Icon = "\u{2615}", Category = "Furniture", W = 2, D = 1, UnlockLevel = 3, Max = 8, Cost = 60, CostGrowth = 1,
        Parts = {
            { V(3.6, 0.25, 1.6), V(0, 1.4, 0), LIGHTWOOD, M.WoodPlanks }, { V(0.3, 1.3, 1.2), V(-1.5, 0.65, 0), DARK }, { V(0.3, 1.3, 1.2), V(1.5, 0.65, 0), DARK },
            { V(0.8, 0.06, 0.6), V(0.6, 1.56, 0), RED },
        },
    },
    FilingCabinet = {
        Icon = "\u{1F5C4}\u{FE0F}", Category = "Furniture", W = 1, D = 1, UnlockLevel = 2, Max = 12, Cost = 50, CostGrowth = 1,
        Parts = {
            { V(1.8, 4.4, 1.7), V(0, 2.2, 0), METAL, M.Metal },
            { V(1.6, 0.08, 0.05), V(0, 1.3, -0.87), DARK }, { V(1.6, 0.08, 0.05), V(0, 2.6, -0.87), DARK }, { V(1.6, 0.08, 0.05), V(0, 3.9, -0.87), DARK },
        },
    },
    TVStand = {
        Icon = "\u{1F4FA}", Category = "Furniture", W = 3, D = 1, UnlockLevel = 9, Max = 4, Cost = 220, CostGrowth = 1,
        Parts = {
            { V(5.6, 1.8, 1.6), V(0, 0.9, 0), DARK }, { V(0.5, 1.1, 0.3), V(0, 2.3, 0.3), DARK },
            { V(5, 2.9, 0.2), V(0, 4.2, 0.3), BLACK }, { V(4.7, 2.6, 0.05), V(0, 4.2, 0.17), SCREEN, M.Neon },
        },
    },
    Fridge = {
        Icon = "\u{1F9CA}", Category = "Furniture", W = 1, D = 1, UnlockLevel = 6, Max = 3, Cost = 160, CostGrowth = 1,
        Parts = {
            { V(1.8, 6.4, 1.8), V(0, 3.2, 0), WHITE }, { V(1.7, 0.08, 0.05), V(0, 4.2, -0.92), METAL },
            { V(0.15, 1.4, 0.15), V(0.6, 5.2, -0.97), METAL }, { V(0.15, 1.6, 0.15), V(0.6, 2.8, -0.97), METAL },
        },
    },
    Divider = {
        Icon = "\u{1F9F1}", Category = "Furniture", W = 4, D = 1, UnlockLevel = 4, Max = 30, Cost = 40, CostGrowth = 1,
        Parts = { { V(7.9, 9, 0.5), V(0, 4.6, 0), WHITE }, { V(8, 0.3, 0.7), V(0, 9.2, 0), DARK }, { V(8, 0.4, 0.7), V(0, 0.2, 0), DARK } },
    },
    Rug = {
        Icon = "\u{1F7E5}", Category = "Furniture", W = 4, D = 3, UnlockLevel = 3, Max = 12, Cost = 80, CostGrowth = 1, Flat = true,
        Parts = {
            { V(7.6, 0.06, 5.6), V(0, 0.05, 0), RGB(150, 50, 60), M.Fabric }, { V(6.6, 0.07, 4.6), V(0, 0.06, 0), RGB(220, 190, 120), M.Fabric },
            { V(6, 0.08, 4), V(0, 0.07, 0), RGB(150, 50, 60), M.Fabric },
        },
    },
    PoolTable = {
        Icon = "\u{1F3B1}", Category = "Furniture", W = 4, D = 2, UnlockLevel = 21, Max = 1, Cost = 1800, CostGrowth = 1,
        Parts = {
            { V(7.6, 2.4, 3.6), V(0, 1.6, 0), WOOD, M.Wood }, { V(7, 0.1, 3), V(0, 2.85, 0), RGB(40, 130, 70), M.Fabric },
            { V(0.4, 0.4, 0.4), V(1, 3.1, 0.3), RED, M.SmoothPlastic, "Ball" }, { V(0.4, 0.4, 0.4), V(1.5, 3.1, -0.4), YELLOW, M.SmoothPlastic, "Ball" },
            { V(0.4, 0.4, 0.4), V(-1.6, 3.1, -0.2), WHITE, M.SmoothPlastic, "Ball" }, { V(5, 0.12, 0.12), V(0, 2.98, 1.2), LIGHTWOOD },
        },
    },

    -- Decor --------------------------------------------------------------------------------
    BigPlant = {
        Icon = "\u{1F334}", Category = "Decor", W = 1, D = 1, UnlockLevel = 6, Max = 15, Cost = 70, CostGrowth = 1,
        Parts = {
            { V(1.6, 1.6, 1.6), V(0, 0.8, 0), DARK, M.Concrete, "Cyl" }, { V(0.3, 3, 0.3), V(0, 3, 0), TRUNK, M.Wood, "Cyl" },
            { V(2.6, 2.6, 2.6), V(0, 5.2, 0), LEAF, M.Grass, "Ball" }, { V(1.8, 1.8, 1.8), V(0.4, 6.4, -0.2), LEAF2, M.Grass, "Ball" },
        },
    },
    Cactus = {
        Icon = "\u{1F335}", Category = "Decor", W = 1, D = 1, UnlockLevel = 4, Max = 15, Cost = 35, CostGrowth = 1,
        Parts = {
            { V(1.4, 1.2, 1.4), V(0, 0.6, 0), ORANGE, M.Concrete, "Cyl" }, { V(0.8, 2.6, 0.8), V(0, 2.4, 0), GREEN, M.Grass, "Cyl" },
            { V(0.5, 1, 0.5), V(0.55, 2.6, 0), GREEN, M.Grass, "Cyl" }, { V(0.8, 0.8, 0.8), V(0, 3.7, 0), GREEN, M.Grass, "Ball" },
        },
    },
    ConeStack = {
        Icon = "\u{1F6A7}", Category = "Decor", W = 1, D = 1, UnlockLevel = 1, Max = 12, Cost = 25, CostGrowth = 1,
        Parts = {
            { V(0.9, 0.15, 0.9), V(-0.45, 0.08, 0), ORANGE }, { V(0.6, 1.6, 0.6), V(-0.45, 0.9, 0), ORANGE, M.SmoothPlastic, "Cyl" },
            { V(0.64, 0.25, 0.64), V(-0.45, 1.1, 0), WHITE, M.Neon, "Cyl" },
            { V(0.9, 0.15, 0.9), V(0.45, 0.08, 0), ORANGE }, { V(0.6, 1.6, 0.6), V(0.45, 0.9, 0), ORANGE, M.SmoothPlastic, "Cyl" },
            { V(0.64, 0.25, 0.64), V(0.45, 1.1, 0), WHITE, M.Neon, "Cyl" },
        },
    },
    Barrier = {
        Icon = "\u{1F6A7}", Category = "Decor", W = 3, D = 1, UnlockLevel = 2, Max = 10, Cost = 40, CostGrowth = 1,
        Parts = {
            { V(0.4, 2.6, 0.4), V(-2.6, 1.3, 0), DARK }, { V(0.4, 2.6, 0.4), V(2.6, 1.3, 0), DARK }, { V(5.6, 0.5, 0.25), V(0, 2.2, 0), RED },
            { V(0.8, 0.52, 0.27), V(-1.6, 2.2, 0), WHITE }, { V(0.8, 0.52, 0.27), V(0, 2.2, 0), WHITE }, { V(0.8, 0.52, 0.27), V(1.6, 2.2, 0), WHITE },
        },
    },
    Globe = {
        Icon = "\u{1F30D}", Category = "Decor", W = 1, D = 1, UnlockLevel = 12, Max = 4, Cost = 150, CostGrowth = 1,
        Parts = { { V(0.8, 2.6, 0.8), V(0, 1.3, 0), WOOD, M.Wood, "Cyl" }, { V(1.6, 1.6, 1.6), V(0, 3.4, 0), RGB(60, 130, 200), M.SmoothPlastic, "Ball" }, { V(0.9, 0.9, 0.9), V(0.3, 3.7, -0.4), GREEN, M.SmoothPlastic, "Ball" } },
    },
    FloorClock = {
        Icon = "\u{1F570}\u{FE0F}", Category = "Decor", W = 1, D = 1, UnlockLevel = 17, Max = 3, Cost = 260, CostGrowth = 1,
        Parts = { { V(1.6, 6.4, 1.2), V(0, 3.2, 0.2), RGB(90, 56, 36), M.Wood }, { V(1.2, 1.2, 0.05), V(0, 5.2, -0.42), WHITE }, { V(0.2, 1.6, 0.05), V(0, 2.8, -0.42), GOLD, M.Metal } },
    },
    CityMap = {
        Icon = "\u{1F5FA}\u{FE0F}", Category = "Decor", W = 3, D = 1, UnlockLevel = 10, Max = 3, Cost = 240, CostGrowth = 1,
        Parts = {
            { V(5.6, 3.6, 0.25), V(0, 4.6, 0.2), WHITE }, { V(0.25, 6.4, 0.25), V(-2.6, 3.2, 0.35), METAL }, { V(0.25, 6.4, 0.25), V(2.6, 3.2, 0.35), METAL },
            { V(2.5, 1.5, 0.05), V(-1.3, 5.3, 0.05), RGB(110, 180, 110) }, { V(2.5, 1.5, 0.05), V(1.3, 5.3, 0.05), RGB(150, 180, 230) },
            { V(2.5, 1.5, 0.05), V(-1.3, 3.8, 0.05), RGB(240, 200, 120) }, { V(2.5, 1.5, 0.05), V(1.3, 3.8, 0.05), RGB(230, 140, 140) },
            { V(0.35, 0.35, 0.35), V(0.4, 4.4, 0), RED, M.Neon, "Ball" },
        },
    },
    NeonSign = {
        Icon = "\u{1F17F}\u{FE0F}", Category = "Decor", W = 2, D = 1, UnlockLevel = 18, Max = 3, Cost = 400, CostGrowth = 1, Light = V(-0.7, 4.2, 0.05),
        Parts = {
            { V(3.6, 3.6, 0.4), V(0, 4.2, 0.3), BLACK }, { V(0.4, 2.6, 0.1), V(-0.7, 4.2, 0.05), "Accent", M.Neon },
            { V(1.4, 0.4, 0.1), V(-0.1, 5.3, 0.05), "Accent", M.Neon }, { V(0.4, 1.1, 0.1), V(0.5, 4.75, 0.05), "Accent", M.Neon },
            { V(1.4, 0.4, 0.1), V(-0.1, 4.2, 0.05), "Accent", M.Neon }, { V(0.4, 2.4, 0.4), V(0, 1.2, 0.3), DARK }, { V(2, 0.3, 1.4), V(0, 0.15, 0), DARK },
        },
    },

    -- Yard ---------------------------------------------------------------------------------
    Lawn = {
        Icon = "\u{1F7E9}", Category = "Yard", Yard = true, Flat = true, W = 3, D = 3, UnlockLevel = 1, Max = 40, Cost = 15, CostGrowth = 1,
        Parts = { { V(5.9, 0.12, 5.9), V(0, 0.07, 0), LEAF, M.Grass } },
    },
    Paving = {
        Icon = "\u{2B1C}", Category = "Yard", Yard = true, Flat = true, W = 2, D = 2, UnlockLevel = 1, Max = 60, Cost = 10, CostGrowth = 1,
        Parts = { { V(3.9, 0.14, 3.9), V(0, 0.08, 0), STONE, M.Pavement } },
    },
    Bench = {
        Icon = "\u{1FA91}", Category = "Yard", Yard = true, W = 3, D = 1, UnlockLevel = 1, Max = 12, Cost = 50, CostGrowth = 1,
        Parts = {
            { V(5.4, 0.25, 1.4), V(0, 1.6, 0), WOOD, M.WoodPlanks }, { V(5.4, 1.3, 0.25), V(0, 2.4, 0.6), WOOD, M.WoodPlanks },
            { V(0.3, 1.5, 1.2), V(-2.2, 0.75, 0), DARK, M.Metal }, { V(0.3, 1.5, 1.2), V(2.2, 0.75, 0), DARK, M.Metal },
        },
    },
    Planter = {
        Icon = "\u{1FAB4}", Category = "Yard", Yard = true, W = 2, D = 1, UnlockLevel = 2, Max = 16, Cost = 40, CostGrowth = 1,
        Parts = {
            { V(3.6, 1.4, 1.6), V(0, 0.7, 0), RGB(120, 124, 132), M.Concrete }, { V(3.2, 0.1, 1.2), V(0, 1.42, 0), RGB(80, 56, 40), M.Ground },
            { V(1.5, 1.5, 1.5), V(-0.8, 2, 0), LEAF, M.Grass, "Ball" }, { V(1.5, 1.5, 1.5), V(0.8, 2, 0), LEAF2, M.Grass, "Ball" },
        },
    },
    FlowerBed = {
        Icon = "\u{1F337}", Category = "Yard", Yard = true, W = 3, D = 1, UnlockLevel = 3, Max = 16, Cost = 60, CostGrowth = 1,
        Parts = {
            { V(5.6, 0.8, 1.6), V(0, 0.4, 0), WOOD, M.WoodPlanks }, { V(5.2, 0.1, 1.2), V(0, 0.82, 0), RGB(80, 56, 40), M.Ground },
            { V(1.1, 1.1, 1.1), V(-2, 1, 0), LEAF, M.Grass, "Ball" }, { V(1.1, 1.1, 1.1), V(-0.7, 1, 0), LEAF, M.Grass, "Ball" },
            { V(1.1, 1.1, 1.1), V(0.7, 1, 0), LEAF, M.Grass, "Ball" }, { V(1.1, 1.1, 1.1), V(2, 1, 0), LEAF, M.Grass, "Ball" },
            { V(0.7, 0.7, 0.7), V(-2, 1.5, -0.1), RGB(255, 90, 140), M.SmoothPlastic, "Ball" }, { V(0.7, 0.7, 0.7), V(-0.7, 1.5, -0.1), RGB(255, 220, 70), M.SmoothPlastic, "Ball" },
            { V(0.7, 0.7, 0.7), V(0.7, 1.5, -0.1), RGB(170, 110, 255), M.SmoothPlastic, "Ball" }, { V(0.7, 0.7, 0.7), V(2, 1.5, -0.1), WHITE, M.SmoothPlastic, "Ball" },
        },
    },
    Hedge = {
        Icon = "\u{1F33F}", Category = "Yard", Yard = true, W = 4, D = 1, UnlockLevel = 4, Max = 20, Cost = 70, CostGrowth = 1,
        Parts = { { V(7.8, 2.6, 1.8), V(0, 1.3, 0), LEAF2, M.Grass }, { V(7.4, 0.5, 1.4), V(0, 2.8, 0), LEAF, M.Grass } },
    },
    Tree = {
        Icon = "\u{1F333}", Category = "Yard", Yard = true, W = 2, D = 2, UnlockLevel = 2, Max = 14, Cost = 90, CostGrowth = 1,
        Parts = {
            { V(0.8, 5, 0.8), V(0, 2.5, 0), TRUNK, M.Wood, "Cyl" }, { V(4.6, 4.6, 4.6), V(0, 6.2, 0), LEAF, M.Grass, "Ball" },
            { V(3.2, 3.2, 3.2), V(0.8, 7.8, -0.4), LEAF2, M.Grass, "Ball" },
        },
    },
    Palm = {
        Icon = "\u{1F334}", Category = "Yard", Yard = true, W = 2, D = 2, UnlockLevel = 14, Max = 10, Cost = 160, CostGrowth = 1,
        Parts = {
            { V(0.7, 8, 0.7), V(0, 4, 0), TRUNK, M.Wood, "Cyl" }, { V(4.6, 0.3, 1), V(-1.9, 8, 0), LEAF, M.Grass }, { V(4.6, 0.3, 1), V(1.9, 8, 0), LEAF, M.Grass },
            { V(1, 0.3, 4.6), V(0, 8, -1.9), LEAF, M.Grass }, { V(1, 0.3, 4.6), V(0, 8, 1.9), LEAF, M.Grass }, { V(1.2, 1.2, 1.2), V(0, 8.2, 0), LEAF2, M.Grass, "Ball" },
        },
    },
    LampPost = {
        Icon = "\u{1F4A1}", Category = "Yard", Yard = true, W = 1, D = 1, UnlockLevel = 5, Max = 12, Cost = 80, CostGrowth = 1, Light = V(0, 8.4, 0),
        Parts = { { V(1, 0.4, 1), V(0, 0.2, 0), DARK, M.Metal }, { V(0.35, 8, 0.35), V(0, 4, 0), DARK, M.Metal, "Cyl" }, { V(1.3, 1.3, 1.3), V(0, 8.4, 0), RGB(255, 236, 190), M.Neon, "Ball" } },
    },
    YardBins = {
        Icon = "\u{1F5D1}\u{FE0F}", Category = "Yard", Yard = true, W = 2, D = 1, UnlockLevel = 6, Max = 6, Cost = 45, CostGrowth = 1,
        Parts = {
            { V(1.1, 2.2, 1.4), V(-1.2, 1.1, 0), RGB(40, 140, 60) }, { V(1.1, 2.2, 1.4), V(0, 1.1, 0), RGB(40, 90, 200) }, { V(1.1, 2.2, 1.4), V(1.2, 1.1, 0), RGB(220, 180, 40) },
            { V(3.7, 0.2, 1.5), V(0, 2.3, 0), DARK },
        },
    },
    Bollard = {
        Icon = "\u{1F7E8}", Category = "Yard", Yard = true, W = 1, D = 1, UnlockLevel = 7, Max = 24, Cost = 25, CostGrowth = 1,
        Parts = { { V(0.7, 1.8, 0.7), V(0, 0.9, 0), DARK, M.Metal, "Cyl" }, { V(0.75, 0.2, 0.75), V(0, 1.4, 0), YELLOW, M.Neon, "Cyl" } },
    },
    BikeRack = {
        Icon = "\u{1F6B2}", Category = "Yard", Yard = true, W = 3, D = 1, UnlockLevel = 9, Max = 4, Cost = 90, CostGrowth = 1,
        Parts = {
            { V(5.4, 0.2, 0.2), V(0, 0.1, 0), METAL, M.Metal },
            { V(0.15, 1.8, 0.15), V(-1.8, 0.9, -0.5), METAL, M.Metal }, { V(0.15, 1.8, 0.15), V(-1.8, 0.9, 0.5), METAL, M.Metal }, { V(0.15, 0.15, 1.15), V(-1.8, 1.8, 0), METAL, M.Metal },
            { V(0.15, 1.8, 0.15), V(-0.6, 0.9, -0.5), METAL, M.Metal }, { V(0.15, 1.8, 0.15), V(-0.6, 0.9, 0.5), METAL, M.Metal }, { V(0.15, 0.15, 1.15), V(-0.6, 1.8, 0), METAL, M.Metal },
            { V(0.15, 1.8, 0.15), V(0.6, 0.9, -0.5), METAL, M.Metal }, { V(0.15, 1.8, 0.15), V(0.6, 0.9, 0.5), METAL, M.Metal }, { V(0.15, 0.15, 1.15), V(0.6, 1.8, 0), METAL, M.Metal },
            { V(0.15, 1.8, 0.15), V(1.8, 0.9, -0.5), METAL, M.Metal }, { V(0.15, 1.8, 0.15), V(1.8, 0.9, 0.5), METAL, M.Metal }, { V(0.15, 0.15, 1.15), V(1.8, 1.8, 0), METAL, M.Metal },
        },
    },
    Flagpole = {
        Icon = "\u{1F6A9}", Category = "Yard", Yard = true, W = 1, D = 1, UnlockLevel = 11, Max = 6, Cost = 120, CostGrowth = 1,
        Parts = {
            { V(1.2, 0.6, 1.2), V(0, 0.3, 0), STONE, M.Concrete }, { V(0.3, 13, 0.3), V(0, 6.5, 0), WHITE, M.Metal, "Cyl" },
            { V(0.6, 0.6, 0.6), V(0, 13.2, 0), GOLD, M.Metal, "Ball" }, { V(3.2, 2, 0.1), V(1.75, 11.8, 0), "Accent", M.Fabric },
        },
    },
    PicnicTable = {
        Icon = "\u{26F1}\u{FE0F}", Category = "Yard", Yard = true, W = 3, D = 2, UnlockLevel = 13, Max = 6, Cost = 140, CostGrowth = 1,
        Parts = {
            { V(5, 0.25, 2.8), V(0, 2.6, 0), WOOD, M.WoodPlanks }, { V(5, 0.2, 0.9), V(0, 1.5, -1.6), RGB(130, 90, 56), M.WoodPlanks },
            { V(5, 0.2, 0.9), V(0, 1.5, 1.6), RGB(130, 90, 56), M.WoodPlanks }, { V(0.4, 2.5, 0.4), V(-1.8, 1.25, 0), DARK, M.Metal },
            { V(0.4, 2.5, 0.4), V(1.8, 1.25, 0), DARK, M.Metal }, { V(0.2, 6, 0.2), V(0, 5.6, 0), WHITE, M.Metal, "Cyl" },
            { V(6, 0.3, 6), V(0, 8.6, 0), "Accent", M.Fabric, "Cyl" },
        },
    },
    EvCharger = {
        Icon = "\u{1F50C}", Category = "Yard", Yard = true, W = 1, D = 1, UnlockLevel = 19, Max = 2,
        Cost = 1500, CostGrowth = 1.6, Effects = { EmployeeOutput = { Bonus = 0.02 } },
        Parts = {
            { V(1.6, 0.2, 1.6), V(0, 0.1, 0), DARK }, { V(1.2, 4.6, 0.9), V(0, 2.3, 0.2), WHITE },
            { V(0.8, 0.8, 0.05), V(0, 3.6, -0.27), GREEN, M.Neon }, { V(0.25, 1.8, 0.25), V(0.5, 2.2, -0.35), BLACK },
        },
    },
    MonumentSign = {
        Icon = "\u{1FAA7}", Category = "Yard", Yard = true, W = 4, D = 1, UnlockLevel = 8, Max = 2, Cost = 300, CostGrowth = 1,
        Parts = { { V(7.6, 1, 1.6), V(0, 0.5, 0), STONE, M.Concrete }, { V(7, 3.2, 1), V(0, 2.6, 0), BLACK, M.SmoothPlastic, "Sign" }, { V(7.4, 0.3, 1.2), V(0, 4.35, 0), "Accent" } },
    },
    Pond = {
        Icon = "\u{1F41F}", Category = "Yard", Yard = true, W = 4, D = 3, UnlockLevel = 17, Max = 3, Cost = 450, CostGrowth = 1,
        Parts = {
            { V(7.6, 0.5, 5.6), V(0, 0.25, 0), STONE, M.Slate }, { V(7, 0.2, 5), V(0, 0.45, 0), WATER, M.Glass },
            { V(0.9, 0.9, 0.9), V(-3, 0.5, -2), RGB(130, 130, 136), M.Slate, "Ball" }, { V(1.1, 1.1, 1.1), V(3, 0.5, 1.8), RGB(130, 130, 136), M.Slate, "Ball" },
            { V(0.9, 0.06, 0.9), V(1.4, 0.58, 0.8), LEAF, M.Grass, "Cyl" }, { V(0.5, 0.2, 0.3), V(-1, 0.56, -0.5), ORANGE, M.Neon },
        },
    },
    Fountain = {
        Icon = "\u{26F2}", Category = "Yard", Yard = true, W = 4, D = 4, UnlockLevel = 10, Max = 1,
        Cost = 3000, CostGrowth = 1, Effects = { Luck = { Bonus = 0.03 } }, Light = V(0, 1.35, 0), Jet = V(0, 5, 0),
        Parts = {
            { V(7.6, 1.4, 7.6), V(0, 0.7, 0), STONE, M.Marble, "Cyl" }, { V(6.8, 0.2, 6.8), V(0, 1.35, 0), WATER, M.Glass, "Cyl" },
            { V(1, 3.4, 1), V(0, 2.4, 0), STONE, M.Marble, "Cyl" }, { V(3, 0.6, 3), V(0, 4.2, 0), STONE, M.Marble, "Cyl" },
            { V(2.4, 0.15, 2.4), V(0, 4.5, 0), WATER, M.Glass, "Cyl" }, { V(0.8, 0.8, 0.8), V(0, 5, 0), STONE, M.Marble, "Ball" },
        },
    },
    Gazebo = {
        Icon = "\u{26FA}", Category = "Yard", Yard = true, W = 4, D = 4, UnlockLevel = 24, Max = 2, Cost = 900, CostGrowth = 1,
        Parts = {
            { V(7.6, 0.4, 7.6), V(0, 0.2, 0), WOOD, M.WoodPlanks },
            { V(0.5, 7, 0.5), V(-3.4, 3.9, -3.4), WHITE }, { V(0.5, 7, 0.5), V(3.4, 3.9, -3.4), WHITE },
            { V(0.5, 7, 0.5), V(-3.4, 3.9, 3.4), WHITE }, { V(0.5, 7, 0.5), V(3.4, 3.9, 3.4), WHITE },
            { V(8.4, 0.5, 8.4), V(0, 7.6, 0), "Accent" }, { V(5, 0.6, 5), V(0, 8.1, 0), "Accent" }, { V(2, 0.6, 2), V(0, 8.6, 0), WHITE },
            { V(4, 0.25, 1.2), V(0, 1.6, 2.6), WOOD, M.WoodPlanks },
        },
    },
    YardStatue = {
        Icon = "\u{1F5FF}", Category = "Yard", Yard = true, W = 2, D = 2, UnlockLevel = 32, Max = 1, Cost = 6000, CostGrowth = 1,
        Parts = {
            { V(3.4, 2, 3.4), V(0, 1, 0), STONE, M.Marble }, { V(1.4, 2, 0.8), V(0, 3, 0), GOLD, M.Metal }, { V(1.8, 2, 1), V(0, 5, 0), GOLD, M.Metal },
            { V(1.2, 1.2, 1.2), V(0, 6.7, 0), GOLD, M.Metal, "Ball" }, { V(1.4, 0.4, 1.4), V(0, 7.4, 0), GOLD, M.Metal },
            { V(0.9, 0.6, 0.1), V(1.3, 5.8, -0.6), RGB(255, 236, 120), M.Neon },
        },
    },
}

-- Default floor of an item: 0 = the yard, 1 = the ground floor.
function HQCatalog.defaultFloor(itemId: string): number
    local item = HQCatalog.Items[itemId]
    return if item and item.Yard then 0 else 1
end

return HQCatalog
