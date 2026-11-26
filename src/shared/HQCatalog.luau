--!nonstrict
--[[
    HQCatalog - everything the office can be made of: building stages, floor plans, styles
    and placeable items. Data only; the rules are in HQLayout, the look in Client/HQ.

    Grid: 1 cell = CellSize studs. Cell x grows to world +X from the building's centre line,
    cell z grows from the back wall towards the street (world -Z). Cells never move when the
    building grows, so expanding keeps every item where it is.

    Item.Parts: { size, offset from the item's floor centre, colour, material? }. The item's
    front faces the street at rotation 0.

    Names are texts: hq.item.<id> and hq.effect.<id> (items with Effects), hq.category.<Id>,
    hq.layout.<Id>, hq.style.<key> and hq.look.<Id>.
]]

local V, RGB, M = Vector3.new, Color3.fromRGB, Enum.Material

local WOOD, DARK, METAL, WHITE = RGB(150, 104, 66), RGB(38, 42, 52), RGB(150, 156, 166), RGB(236, 238, 242)
local BLUE, YELLOW, GREEN, SCREEN = RGB(46, 98, 190), RGB(250, 200, 40), RGB(70, 150, 70), RGB(90, 190, 255)

local HQCatalog = {}

HQCatalog.Origin = V(1245, 284.3, -1400) -- floor level at the middle of the back wall
HQCatalog.CellSize = 2
HQCatalog.WallHeight = 14
HQCatalog.MaxItems = 150
HQCatalog.SellRate = 0.5
HQCatalog.DoorCells = 2 -- half width of the front door, in cells

-- One stage per 10 levels. Width x Depth in studs.
HQCatalog.Stages = {
    { UnlockLevel = 1, Width = 30, Depth = 36 },
    { UnlockLevel = 10, Width = 42, Depth = 46 },
    { UnlockLevel = 20, Width = 54, Depth = 58 },
    { UnlockLevel = 30, Width = 66, Depth = 72 },
    { UnlockLevel = 40, Width = 78, Depth = 88 },
    { UnlockLevel = 50, Width = 84, Depth = 100 },
}

-- The desk with the company computer (Workspace.CompanyOffice) keeps its place.
HQCatalog.ComputerZone = { X = -4, Z = 9, W = 8, D = 7 }

-- Garage bays are not built inside: they stand in these 8 fixed slots on the parking lot
-- left of the office (seen from the street, Map.Landmarks.HQBlock.ParkingLot). Grid cells
-- like the items; rotation 1 = the open end faces the office.
HQCatalog.GarageSlots = {}
for index = 0, 7 do
    table.insert(HQCatalog.GarageSlots, { X = 28, Z = 2 + index * 6, R = 1 })
end
-- The parking lot surface is a little above the office floor.
HQCatalog.GarageLift = 0.17

-- Floor plans: which partition lines are built (see HQLayout.isPartition).
HQCatalog.Layouts = {
    { Id = "Open", UnlockLevel = 1 },
    { Id = "BackRoom", UnlockLevel = 3, Back = true },
    { Id = "Wings", UnlockLevel = 10, Wings = true },
    { Id = "Suite", UnlockLevel = 20, Back = true, Wings = true },
}

HQCatalog.StyleOrder = { "Walls", "Floor", "Roof", "Facade" }
HQCatalog.Styles = {
    Walls = {
        { Id = "White", Color = RGB(232, 234, 238), Material = M.SmoothPlastic, UnlockLevel = 1 },
        { Id = "Concrete", Color = RGB(160, 162, 168), Material = M.Concrete, UnlockLevel = 1 },
        { Id = "Brick", Color = RGB(168, 92, 74), Material = M.Brick, UnlockLevel = 9 },
        { Id = "Blue", Color = RGB(52, 84, 140), Material = M.SmoothPlastic, UnlockLevel = 9 },
        { Id = "Yellow", Color = RGB(236, 196, 84), Material = M.SmoothPlastic, UnlockLevel = 14 },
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
        { Id = "Midnight", UnlockLevel = 5, Front = "Glass", Side = "Glass", GlassColor = RGB(34, 40, 58), GlassTransparency = 0.15,
            Mullion = 0.5, MullionColor = RGB(20, 22, 28), Spacing = 5, Band = { 1, 11.8 }, Trim = RGB(255, 196, 61) },
        { Id = "Neon", UnlockLevel = 12, Front = "Glass", Side = "Glass", GlassColor = RGB(70, 110, 160), GlassTransparency = 0.25,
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

HQCatalog.Categories = {
    { Id = "Work" },
    { Id = "Machine" },
    { Id = "Decor" },
}

-- Max = how many may be placed; MaxFrom = limited by Progression.capacity(MaxFrom) instead.
-- Cost of the n-th one = Cost * CostGrowth ^ (n - 1). Effects work only while placed.
HQCatalog.ItemOrder = {
    "Workstation", "GarageBay",
    "Coffee", "Locker", "Printer", "ServerRack", "TrainingDesk", "LawLibrary", "ControlRoom", "Safe",
    "Plant", "Lamp", "Chair", "Table", "Sofa", "Bookshelf", "WaterCooler", "Whiteboard", "Trophy", "Aquarium",
}
HQCatalog.Items = {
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
        Icon = "\u{1FA91}", Category = "Decor", W = 1, D = 1, UnlockLevel = 2, Max = 20, Cost = 30, CostGrowth = 1,
        Parts = { { V(1.6, 0.3, 1.6), V(0, 1.7, 0), BLUE, M.Fabric }, { V(1.6, 1.9, 0.3), V(0, 2.7, 0.7), BLUE, M.Fabric }, { V(0.4, 1.6, 0.4), V(0, 0.8, 0), METAL } },
    },
    Table = {
        Icon = "\u{1F6CB}\u{FE0F}", Category = "Decor", W = 4, D = 2, UnlockLevel = 4, Max = 6, Cost = 120, CostGrowth = 1,
        Parts = { { V(7.4, 0.3, 3.6), V(0, 2.8, 0), WOOD, M.WoodPlanks }, { V(0.6, 2.7, 2.4), V(-2.6, 1.35, 0), DARK }, { V(0.6, 2.7, 2.4), V(2.6, 1.35, 0), DARK } },
    },
    Sofa = {
        Icon = "\u{1F6CB}\u{FE0F}", Category = "Decor", W = 3, D = 2, UnlockLevel = 7, Max = 6, Cost = 160, CostGrowth = 1,
        Parts = { { V(5.6, 1.6, 2.8), V(0, 0.8, 0), BLUE, M.Fabric }, { V(5.6, 2, 0.8), V(0, 2.4, 1), BLUE, M.Fabric }, { V(0.7, 2.4, 2.8), V(-2.6, 1.2, 0), DARK, M.Fabric }, { V(0.7, 2.4, 2.8), V(2.6, 1.2, 0), DARK, M.Fabric } },
    },
    Bookshelf = {
        Icon = "\u{1F4DA}", Category = "Decor", W = 3, D = 1, UnlockLevel = 11, Max = 8, Cost = 180, CostGrowth = 1,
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
}

return HQCatalog
