--!nonstrict
--[[
    CarBuilder - builds the drivable patrol car out of parts, so wheels, steering wheel and
    seats are real separate pieces (the old Studio template was one mesh with fake wheels).

        local car = CarBuilder.build("Sedan" | "Sport", { Main = Color3, Accent = Color3? })
        car:PivotTo(groundCF * CFrame.new(0, car:GetAttribute("GroundOffset"), 0))

    Layout (front = -Z, like every Roblox model): Chassis is the invisible collision box and
    the assembly root; everything else is massless and welded to it. Moving pieces hang on a
    Weld whose C0 the clients animate (VehicleController):
      Wheel*          tyre with rim and spokes; attributes MountX/Y/Z (chassis space), Front
      SteeringWheel   rim, spokes and hub; C0 = the column, turned about its X axis
    Seats: DriveSeat (VehicleSeat) + Seat_FR, Seat_RL, Seat_RR. Attribute Exit = where a
    person who leaves that seat is put (chassis space). CanTouch is off: you get in with the
    prompts (VehicleService), not by walking into the car.
    Body panels carry attribute Paint = "Main" | "Accent" | "Trim" for the paint cosmetics.
    Model attributes (chassis space unless said): GroundOffset (chassis centre above the
    ground), WheelRadius, RoofY, FrontZ, RearZ, BottomY, HalfWidth, Style.
    The parts come out anchored; VehicleService unanchors them while someone drives.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Locale = require(ReplicatedStorage.Shared.Locale)

local CarBuilder = {}

local V = Config.Vehicle
local RGB = Color3.fromRGB

-- Ground-space measurements of each body style (y = 0 is the ground, front = -Z).
local STYLES = {
    Sedan = {
        -- Roof / SeatTop: a seated R15 warden with the uniform cap reaches ~4.1 studs above the
        -- seat (measured in a playtest), so the roof must clear SeatTop + 4.1
        HalfWidth = 3.1, Front = -7.0, Rear = 7.0, Bottom = 0.85, Belt = 2.75, Roof = 5.45,
        WheelRadius = 1.2, WheelWidth = 0.9, TrackX = 2.62, AxleFront = -4.45, AxleRear = 4.45,
        ScreenBase = -3.05, ScreenTop = -1.45, RoofRear = 2.45, RearBase = 3.85,
        SeatTop = 1.2, FrontSeatZ = -0.45, RearSeatZ = 1.95, SeatX = 1.25, Band = true,
    },
    Sport = {
        HalfWidth = 3.2, Front = -7.2, Rear = 7.0, Bottom = 0.7, Belt = 2.35, Roof = 5.0,
        WheelRadius = 1.25, WheelWidth = 1.1, TrackX = 2.6, AxleFront = -4.65, AxleRear = 4.35,
        ScreenBase = -2.5, ScreenTop = -0.55, RoofRear = 1.95, RearBase = 4.55,
        SeatTop = 0.8, FrontSeatZ = 0.15, RearSeatZ = 2.4, SeatX = 1.25, Spoiler = true,
    },
}

local TRIM = RGB(24, 25, 30)
local GLASS = RGB(38, 52, 72)
local INTERIOR = RGB(40, 42, 48)
local TYRE = RGB(26, 26, 28)
local RIM = RGB(196, 200, 208)

local function newPart(parent, name, size, cframe, color, material, shape)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cframe
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    if shape then
        part.Shape = shape
    end
    part.Anchored = true
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.Massless = true
    part.CastShadow = false
    part.Parent = parent
    return part
end

-- A flat panel from point a to point b (ground space, same x), `width` wide along X: for
-- windscreens and pillars that lean.
local function slanted(parent, name, x, a, b, width, thickness, color, material)
    local up = (b - a).Unit
    local right = Vector3.xAxis
    local center = (a + b) / 2 + Vector3.new(x, 0, 0)
    local cframe = CFrame.fromMatrix(center, right, up)
    return newPart(parent, name, Vector3.new(width, (b - a).Magnitude, thickness), cframe, color, material)
end

local function paint(part, kind)
    part:SetAttribute("Paint", kind)
    return part
end

local function weldTo(root, part)
    local weld = Instance.new("WeldConstraint")
    weld.Part0 = root
    weld.Part1 = part
    weld.Parent = part
end

local function buildWheel(car, s, x, z, front, chassisY)
    local r, w = s.WheelRadius, s.WheelWidth
    local center = CFrame.new(x, r, z)
    local tyre = newPart(car, "Wheel" .. (if front then "F" else "R") .. (if x < 0 then "L" else "R"), Vector3.new(w, r * 2, r * 2), center, TYRE, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
    local side = math.sign(x)
    local rim = newPart(car, "Rim", Vector3.new(w + 0.04, r * 1.22, r * 1.22), center * CFrame.new(side * 0.02, 0, 0), RIM, Enum.Material.Metal, Enum.PartType.Cylinder)
    rim.Parent = tyre
    paint(rim, "Rim")
    for index = 0, 2 do
        local spoke = newPart(tyre, "Spoke", Vector3.new(w + 0.08, 0.2, r * 1.18), center * CFrame.new(side * 0.03, 0, 0) * CFrame.Angles(index * math.pi / 3, 0, 0), RIM:Lerp(TRIM, 0.35), Enum.Material.Metal)
        paint(spoke, "Rim")
    end
    newPart(tyre, "Hub", Vector3.new(w + 0.12, r * 0.38, r * 0.38), center * CFrame.new(side * 0.04, 0, 0), TRIM, Enum.Material.Metal, Enum.PartType.Cylinder)
    for _, child in tyre:GetChildren() do
        if child:IsA("BasePart") then
            weldTo(tyre, child)
        end
    end
    -- mount = where the suspension ray starts, SuspensionLength above the resting centre
    tyre:SetAttribute("MountX", x)
    tyre:SetAttribute("MountY", r + V.SuspensionLength - chassisY)
    tyre:SetAttribute("MountZ", z)
    tyre:SetAttribute("Front", front)
    tyre:SetAttribute("Side", side)
    CollectionService:AddTag(tyre, "CarWheel")
    return tyre
end

local function buildSteeringWheel(car, s, chassisY)
    -- column leans back towards the driver; the wheel's X axis points along it
    local center = Vector3.new(-s.SeatX, s.Belt + 0.72, s.FrontSeatZ - 1.35)
    local axis = Vector3.new(0, -0.42, 1).Unit -- from the dash towards the driver
    local up = (Vector3.yAxis - axis * axis:Dot(Vector3.yAxis)).Unit
    local cframe = CFrame.fromMatrix(center, axis, up)
    local hub = newPart(car, "SteeringWheel", Vector3.new(0.22, 0.42, 0.42), cframe, TRIM, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
    local radius = 0.62
    for index = 0, 7 do
        local angle = index * math.pi / 4
        local piece = newPart(hub, "Rim", Vector3.new(0.16, 0.16, 2 * radius * math.tan(math.pi / 8) + 0.04), cframe * CFrame.Angles(angle, 0, 0) * CFrame.new(0, radius, 0), TRIM)
        piece.Name = "Rim"
    end
    newPart(hub, "Spoke", Vector3.new(0.12, 0.14, radius * 2), cframe * CFrame.Angles(math.pi / 2, 0, 0), RGB(70, 72, 80))
    newPart(hub, "Spoke", Vector3.new(0.12, radius, 0.14), cframe * CFrame.new(0, -radius / 2, 0), RGB(70, 72, 80))
    for _, child in hub:GetChildren() do
        if child:IsA("BasePart") then
            weldTo(hub, child)
        end
    end
    -- the column itself, fixed to the dash
    newPart(car, "Column", Vector3.new(0.18, 0.18, 1.0), CFrame.lookAt(center - axis * 0.55, center - axis * 1.1), TRIM)
    hub:SetAttribute("Chassis", chassisY)
    return hub
end

local function seat(car, className, name, x, y, z, exitSide, chassisY, s)
    local part = Instance.new(className)
    part.Name = name
    part.Size = Vector3.new(1.8, 0.4, 1.7)
    part.CFrame = CFrame.new(x, y - 0.2, z)
    part.Transparency = 1
    part.Anchored = true
    part.CanCollide = false
    part.CanTouch = false
    part.Massless = true
    if className == "VehicleSeat" then
        part.HeadsUpDisplay = false
        part.MaxSpeed = 0
        part.Torque = 0
        part.TurnSpeed = 0
    end
    part:SetAttribute("Exit", Vector3.new(exitSide * (s.HalfWidth + 2.4), 1.2 - chassisY, z))
    part.Parent = car
    -- backrest + headrest, visible through the windows
    newPart(car, "Backrest", Vector3.new(1.6, 2.0, 0.35), CFrame.new(x, y + 0.9, z + 0.85) * CFrame.Angles(math.rad(-10), 0, 0), INTERIOR)
    newPart(car, "Headrest", Vector3.new(0.9, 0.5, 0.3), CFrame.new(x, y + 2.15, z + 1.02), INTERIOR)
    return part
end

-- Door / roof text ("PARKING WARDEN") on a panel's outer face.
local function doorText(part, face)
    local gui = Instance.new("SurfaceGui")
    gui.Face = face
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 40
    gui.LightInfluence = 1
    gui.Parent = part
    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Size = UDim2.fromScale(1, 1)
    label.Font = Enum.Font.GothamBlack
    label.TextScaled = true
    label.TextColor3 = Color3.new(1, 1, 1)
    label:SetAttribute("LocaleKey", "gear.roof_text")
    CollectionService:AddTag(label, Locale.TEXT_TAG)
    label.Text = Locale.get("gear.roof_text")
    label.Parent = gui
end

function CarBuilder.build(style, colors)
    local s = STYLES[style] or STYLES.Sedan
    colors = colors or {}
    local main = colors.Main or RGB(236, 238, 242)
    local accent = colors.Accent or RGB(28, 48, 98)
    local car = Instance.new("Model")
    car.Name = "Car"

    local hw, r = s.HalfWidth, s.WheelRadius
    local chassisY = (s.Bottom + s.Belt) / 2
    local length = s.Rear - s.Front

    -- collision: the lower body, and the cabin (massless)
    -- centred on z = 0, so ground-space z and chassis-space z are the same number
    local chassis = newPart(car, "Chassis", Vector3.new(hw * 2 - 0.2, s.Belt - s.Bottom, length - 0.3), CFrame.new(0, chassisY, 0), main)
    chassis.Transparency = 1
    chassis.CanCollide = true
    chassis.CanQuery = true
    chassis.Massless = false
    chassis.CustomPhysicalProperties = PhysicalProperties.new(0.9, 0.35, 0, 1, 1)
    car.PrimaryPart = chassis
    local roofHalf = hw - 0.5
    local cabin = newPart(car, "CabinCollider", Vector3.new(roofHalf * 2, s.Roof - s.Belt, s.RearBase - s.ScreenBase), CFrame.new(0, (s.Belt + s.Roof) / 2, (s.ScreenBase + s.RearBase) / 2), main)
    cabin.Transparency = 1
    cabin.CanCollide = true

    -- lower body in pieces around the wheel openings
    local gap = r + 0.18
    local function block(name, z1, z2, y1, y2, color, kind)
        local part = newPart(car, name, Vector3.new(hw * 2, y2 - y1, z2 - z1), CFrame.new(0, (y1 + y2) / 2, (z1 + z2) / 2), color)
        return paint(part, kind or "Main")
    end
    block("Nose", s.Front + 0.2, s.AxleFront - gap, s.Bottom, s.Belt, main)
    block("Middle", s.AxleFront + gap, s.AxleRear - gap, s.Bottom, s.Belt, main)
    block("Tail", s.AxleRear + gap, s.Rear - 0.2, s.Bottom, s.Belt, main)
    local archBottom = r * 2 + 0.1
    local archTop = math.max(s.Belt, archBottom + 0.32)
    for _, axle in { s.AxleFront, s.AxleRear } do
        block("Fender", axle - gap, axle + gap, archBottom, archTop, main)
        -- dark wheel well behind the tyre so the opening looks deep
        local inner = s.TrackX - s.WheelWidth / 2 - 0.08
        newPart(car, "WheelWell", Vector3.new(inner * 2, archBottom - s.Bottom, gap * 2), CFrame.new(0, (s.Bottom + archBottom) / 2, axle), TRIM)
        -- the fender lip over the tyre
        for _, side in { -1, 1 } do
            paint(newPart(car, "Lip", Vector3.new(0.35, 0.18, gap * 2), CFrame.new(side * (hw - 0.1), archBottom + 0.02, axle), main), "Main")
        end
    end
    -- hood and trunk lids sit a little proud of the body
    paint(newPart(car, "Hood", Vector3.new(hw * 2 - 0.3, 0.16, s.ScreenBase - s.Front - 0.35), CFrame.new(0, s.Belt + 0.06, (s.Front + 0.2 + s.ScreenBase) / 2), main), "Main")
    paint(newPart(car, "Trunk", Vector3.new(hw * 2 - 0.3, 0.16, s.Rear - s.RearBase - 0.3), CFrame.new(0, s.Belt + 0.06, (s.RearBase + s.Rear - 0.2) / 2), main), "Main")
    -- rounded-off corners: dark bumpers wrap the ends
    for _, ends in { { s.Front, -1 }, { s.Rear, 1 } } do
        local z, dir = ends[1], ends[2]
        newPart(car, "Bumper", Vector3.new(hw * 2 + 0.12, 0.62, 0.45), CFrame.new(0, s.Bottom + 0.32, z - dir * 0.05), TRIM, Enum.Material.SmoothPlastic)
        newPart(car, "Plate", Vector3.new(1.7, 0.42, 0.06), CFrame.new(0, s.Bottom + 0.95, z + dir * 0.02), RGB(240, 240, 232))
    end
    -- grille, lights
    newPart(car, "Grille", Vector3.new(2.6, 0.5, 0.08), CFrame.new(0, s.Belt - 0.6, s.Front + 0.17), TRIM)
    for _, side in { -1, 1 } do
        local head = newPart(car, "Headlight", Vector3.new(1.05, 0.42, 0.1), CFrame.new(side * (hw - 0.75), s.Belt - 0.42, s.Front + 0.16), RGB(255, 248, 225), Enum.Material.Neon)
        local beam = Instance.new("SpotLight")
        beam.Face = Enum.NormalId.Front
        beam.Range = 45
        beam.Angle = 70
        beam.Brightness = 2
        beam.Shadows = false
        beam.Color = RGB(255, 244, 220)
        beam.Parent = head
        local tail = newPart(car, "BrakeLight", Vector3.new(1.1, 0.4, 0.1), CFrame.new(side * (hw - 0.75), s.Belt - 0.4, s.Rear - 0.16), RGB(150, 20, 24), Enum.Material.Neon)
        CollectionService:AddTag(tail, "CarBrakeLight")
        newPart(car, "ReverseLight", Vector3.new(0.35, 0.3, 0.1), CFrame.new(side * (hw - 1.55), s.Belt - 0.4, s.Rear - 0.16), RGB(230, 230, 230), Enum.Material.Glass)
        -- mirrors
        newPart(car, "Mirror", Vector3.new(0.55, 0.38, 0.22), CFrame.new(side * (roofHalf + 0.5), s.Belt + 0.38, s.ScreenBase + 0.35), TRIM)
        -- door seams and handles
        for _, z in { s.ScreenBase + 0.15, (s.ScreenTop + s.RoofRear) / 2 + 0.1, s.RoofRear + 0.25 } do
            newPart(car, "Seam", Vector3.new(0.04, s.Belt - s.Bottom - 0.2, 0.06), CFrame.new(side * (hw + 0.005), (s.Bottom + s.Belt) / 2, z), TRIM)
        end
        for _, z in { s.ScreenBase + 1.3, (s.ScreenTop + s.RoofRear) / 2 + 1.2 } do
            newPart(car, "Handle", Vector3.new(0.07, 0.12, 0.5), CFrame.new(side * (hw + 0.03), s.Belt - 0.4, z), TRIM, Enum.Material.Metal)
        end
        -- dark rocker panel between the wheels
        newPart(car, "Rocker", Vector3.new(0.06, 0.24, s.AxleRear - s.AxleFront - gap * 2), CFrame.new(side * (hw + 0.02), s.Bottom + 0.12, (s.AxleFront + s.AxleRear) / 2), TRIM)
        -- livery band low on the doors
        if s.Band then
            local band = newPart(car, "Band", Vector3.new(0.04, 0.85, s.AxleRear - s.AxleFront - gap * 2 - 0.1), CFrame.new(side * (hw + 0.02), s.Bottom + 0.72, (s.AxleFront + s.AxleRear) / 2), accent)
            paint(band, "Accent")
            doorText(band, if side < 0 then Enum.NormalId.Left else Enum.NormalId.Right)
        end
    end

    -- cabin: windscreen, rear window, side glass, pillars, roof
    local screenA, screenB = Vector3.new(0, s.Belt, s.ScreenBase), Vector3.new(0, s.Roof, s.ScreenTop)
    local rearA, rearB = Vector3.new(0, s.Belt, s.RearBase), Vector3.new(0, s.Roof, s.RoofRear)
    local glass = slanted(car, "Windscreen", 0, screenA, screenB, roofHalf * 2 - 0.1, 0.1, GLASS, Enum.Material.Glass)
    glass.Transparency = 0.35
    local back = slanted(car, "RearWindow", 0, rearA, rearB, roofHalf * 2 - 0.1, 0.1, GLASS, Enum.Material.Glass)
    back.Transparency = 0.35
    paint(newPart(car, "Roof", Vector3.new(roofHalf * 2 + 0.1, 0.22, s.RoofRear - s.ScreenTop + 0.2), CFrame.new(0, s.Roof + 0.1, (s.ScreenTop + s.RoofRear) / 2), main), "Main")
    local bPillar = (s.ScreenTop + s.RoofRear) / 2 + 0.1
    for _, side in { -1, 1 } do
        local x = side * roofHalf
        slanted(car, "APillar", x, screenA, screenB, 0.22, 0.22, TRIM)
        slanted(car, "CPillar", x, rearA, rearB, 0.22, 0.3, TRIM)
        newPart(car, "BPillar", Vector3.new(0.2, s.Roof - s.Belt, 0.3), CFrame.new(x, (s.Belt + s.Roof) / 2, bPillar), TRIM)
        -- side glass: the rectangle under the roof plus the two leaning corners
        local sideGlass = newPart(car, "SideWindow", Vector3.new(0.08, s.Roof - s.Belt, s.RoofRear - s.ScreenTop), CFrame.new(x, (s.Belt + s.Roof) / 2, (s.ScreenTop + s.RoofRear) / 2), GLASS, Enum.Material.Glass)
        sideGlass.Transparency = 0.4
        for _, corner in { { s.ScreenBase, s.ScreenTop, 1 }, { s.RearBase, s.RoofRear, -1 } } do
            local zLow, zHigh, dir = corner[1], corner[2], corner[3]
            local wedge = Instance.new("WedgePart")
            wedge.Name = "SideWindow"
            local depth = math.abs(zHigh - zLow)
            wedge.Size = Vector3.new(0.08, s.Roof - s.Belt, depth)
            -- a WedgePart is full height at +Z and slopes down to -Z: the front corner's tall
            -- side (zHigh = ScreenTop) is already at +Z, the rear one is turned around
            local spin = if dir > 0 then CFrame.identity else CFrame.Angles(0, math.pi, 0)
            wedge.CFrame = CFrame.new(x, (s.Belt + s.Roof) / 2, (zLow + zHigh) / 2) * spin
            wedge.Color = GLASS
            wedge.Material = Enum.Material.Glass
            wedge.Transparency = 0.4
            wedge.Anchored = true
            wedge.CanCollide = false
            wedge.CanTouch = false
            wedge.CanQuery = false
            wedge.Massless = true
            wedge.CastShadow = false
            wedge.Parent = car
        end
        -- belt-line trim along the window bottoms
        newPart(car, "WindowTrim", Vector3.new(0.12, 0.1, s.RearBase - s.ScreenBase), CFrame.new(x, s.Belt + 0.04, (s.ScreenBase + s.RearBase) / 2), TRIM, Enum.Material.Metal)
    end
    if s.Spoiler then
        paint(newPart(car, "Spoiler", Vector3.new(hw * 2 - 0.5, 0.15, 0.9), CFrame.new(0, s.Belt + 0.75, s.Rear - 0.65), main), "Main")
        for _, side in { -1, 1 } do
            newPart(car, "SpoilerPost", Vector3.new(0.18, 0.62, 0.3), CFrame.new(side * (hw - 0.9), s.Belt + 0.4, s.Rear - 0.65), TRIM)
        end
        -- racing stripes over hood and roof
        for _, side in { -1, 1 } do
            paint(newPart(car, "Stripe", Vector3.new(0.45, 0.02, s.ScreenBase - s.Front - 0.4), CFrame.new(side * 0.45, s.Belt + 0.15, (s.Front + 0.2 + s.ScreenBase) / 2), accent), "Accent")
            paint(newPart(car, "Stripe", Vector3.new(0.45, 0.02, s.RoofRear - s.ScreenTop), CFrame.new(side * 0.45, s.Roof + 0.22, (s.ScreenTop + s.RoofRear) / 2), accent), "Accent")
        end
    end

    -- interior above the belt line: dashboard, seats
    newPart(car, "Dashboard", Vector3.new(roofHalf * 2 - 0.1, 0.4, 0.95), CFrame.new(0, s.Belt + 0.2, s.ScreenBase + 0.7), INTERIOR)
    -- the body's top face would show white inside the cabin
    newPart(car, "Carpet", Vector3.new(roofHalf * 2 - 0.1, 0.04, s.RearBase - s.ScreenBase - 0.4), CFrame.new(0, s.Belt + 0.02, (s.ScreenBase + s.RearBase) / 2), INTERIOR:Lerp(TRIM, 0.5))
    seat(car, "VehicleSeat", "DriveSeat", -s.SeatX, s.SeatTop, s.FrontSeatZ, -1, chassisY, s)
    seat(car, "Seat", "Seat_FR", s.SeatX, s.SeatTop, s.FrontSeatZ, 1, chassisY, s)
    seat(car, "Seat", "Seat_RL", -s.SeatX, s.SeatTop, s.RearSeatZ, -1, chassisY, s)
    seat(car, "Seat", "Seat_RR", s.SeatX, s.SeatTop, s.RearSeatZ, 1, chassisY, s)
    local steering = buildSteeringWheel(car, s, chassisY)

    local wheels = {}
    for _, axle in { { s.AxleFront, true }, { s.AxleRear, false } } do
        for _, side in { -1, 1 } do
            table.insert(wheels, buildWheel(car, s, side * s.TrackX, axle[1], axle[2], chassisY))
        end
    end

    -- weld everything to the chassis; the moving pieces get a Weld the clients animate
    for _, part in car:GetChildren() do
        if part:IsA("BasePart") and part ~= chassis and not table.find(wheels, part) and part ~= steering then
            weldTo(chassis, part)
        end
    end
    for _, moving in { steering, table.unpack(wheels) } do
        local weld = Instance.new("Weld")
        weld.Name = "Joint"
        weld.Part0 = chassis
        weld.Part1 = moving
        weld.C0 = chassis.CFrame:ToObjectSpace(moving.CFrame)
        weld.Parent = moving
        moving:SetAttribute("RestC0", weld.C0)
    end

    car:SetAttribute("Style", style)
    car:SetAttribute("GroundOffset", chassisY)
    car:SetAttribute("WheelRadius", r)
    car:SetAttribute("RoofY", s.Roof + 0.21 - chassisY)
    car:SetAttribute("FrontZ", s.Front)
    car:SetAttribute("RearZ", s.Rear)
    car:SetAttribute("BottomY", s.Bottom - chassisY)
    car:SetAttribute("HalfWidth", hw)
    car:SetAttribute("CabinFrontZ", s.ScreenTop)
    car:SetAttribute("CabinRearZ", s.RoofRear)
    CollectionService:AddTag(car, "DrivableCar")
    return car
end

return CarBuilder
