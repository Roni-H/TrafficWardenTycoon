--!nonstrict
--[[
    ViolationService - the core gameplay loop.

    Cars appear in the parking spots of the city (CollectionService tag
    Config.Violations.SpotTag, placed and described by ServerStorage.Tools.SpotTool).
    Every spot knows its area (AreaId), its zone (Paid, Disc, Resident, Disabled,
    Loading, TimedNoParking, NoParking, Hydrant), the hours the rule is active and the
    side of the curb (CurbDir). The sign next to the spot shows the same rule.

    Each car is generated for one player, near that player, only in areas the player's
    company has unlocked and only with rules the player's level has unlocked. About
    Config.Violations.LegalCarChance of the cars are parked legally.

    The truth is computed by ParkingRules.evaluate and frozen at the moment the car was
    observed (record.ObservedAt), because a game hour is only 30 real seconds.

    Phone flow (the client only ASKS - everything is validated here):
      "Inspect" prompt at a car -> PhoneOpenCase opens that car in the phone
      PhoneScan / PhoneLookup    -> vehicle record (registry: payment, permit, observed time)
      PhonePhoto                 -> evidence photo, warden must stand near the car
      PhoneClear                 -> "car is OK"
      PhoneTicket                -> needs RequiredPhotos photos and the correct violation;
                                    a legal car costs ComplaintPenalty, a wrong reason
                                    WrongReasonPenalty (+ reputation through TicketRejected)

    What the warden must look at on the car itself: the sign (zone + hours), the parking
    disc and permit card behind the windscreen, and how the car stands (on the pavement,
    double parked with hazard lights, outside the bay lines).
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local GameClock = require(Shared.GameClock)
local Locale = require(Shared.Locale)
local ParkingRules = require(Shared.ParkingRules)
local Rarity = require(Shared.Rarity)
local Remotes = require(Shared.Remotes)

local EconomyService = require(script.Parent.EconomyService)
local DataService = require(script.Parent.DataService)
local MovementGuard = require(script.Parent.MovementGuard)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)
local EventService = require(script.Parent.EventService)
local DriverService = require(script.Parent.DriverService)

local ViolationService = {}

local K = Locale.token
local V = Config.Violations
local PHONE = Config.Phone
local PLATE_LETTERS = "ABCDEFGHIJKLMNOPRSTUVXYZ"
local CALLS_PER_SECOND = 8 -- per phone remote, per player (the UI can fire a few at once)

local random = Random.new()
local notify = Remotes.get("Notify")
local openInspect = Remotes.get("InspectOpen")

local violationsFolder
local occupied = {} -- [spot] = case
local cases = {} -- [plate] = case
local ticketCounter = 0
local callWindows = {} -- [player] = { [remoteName] = { Start = os.clock(), Count = n } }
-- [player] = right calls in a row in the inspect panel (QuickDecide). A ticket pays
-- Config.Juice.ComboBonusPerStep more for each, up to ComboMaxSteps; a wrong call or a
-- driver who got away starts it again. This session only.
local combo = {}

local function comboFactor(player)
    local J = Config.Juice
    local steps = math.min(combo[player] or 0, J.ComboMaxSteps or 0)
    return 1 + steps * (J.ComboBonusPerStep or 0)
end

-- A warden sitting in a car (driving or riding along) has to get out to inspect: the prompt
-- reaches through the car window otherwise. Map cars use a VehicleSeat; the patrol car is a
-- Model tagged DrivableCar (VehicleService) with plain Seats for the passengers.
local function inVehicle(player)
    local character = player.Character
    local humanoid = character and character:FindFirstChildOfClass("Humanoid")
    local seat = humanoid and humanoid.SeatPart
    if not seat then
        return false
    end
    if seat:IsA("VehicleSeat") then
        return true
    end
    local model = seat:FindFirstAncestorWhichIsA("Model")
    while model do
        if CollectionService:HasTag(model, "DrivableCar") then
            return true
        end
        model = model:FindFirstAncestorWhichIsA("Model")
    end
    return false
end
-- Blinking indicator lights get this tag; client HazardLightController blinks them so
-- the server does not replicate a Transparency change to everyone twice a second.
local HAZARD_TAG = "HazardLight"

local violationsById = {}
for _, violation in V.Types do
    violationsById[violation.Id] = violation
end

local offerExtras -- defined with the extras below
local CLUE_OF, CLUE_ICON, clueText -- defined with the inspection panel below (onTicket uses them)

-- Zone a violation needs (nil = any zone, decided by the pose).
local ZONE_FOR = {
    Unpaid = "Paid",
    ExpiredMeter = "Paid",
    NoParking = "NoParking",
    Hydrant = "Hydrant",
    DisabledBay = "Disabled",
    NoDisc = "Disc",
    DiscExpired = "Disc",
    WrongHours = "TimedNoParking",
    WrongPermit = "Resident",
    LoadingZone = "Loading",
}

local PERMIT_TEXT = {
    None = K("permit.none"),
    Resident = K("permit.resident"),
    Disabled = K("permit.disabled"),
    Delivery = K("permit.delivery"),
}

local PERMIT_CARD = {
    Resident = { Color = Color3.fromRGB(46, 160, 87), Key = "permit.short.Resident", Mark = "A" },
    Disabled = { Color = Color3.fromRGB(0, 92, 185), Key = "permit.short.Disabled", Mark = "♿" },
    Delivery = { Color = Color3.fromRGB(245, 190, 40), Key = "permit.short.Delivery", Mark = "L" },
}

-- Lazy: these services require this one indirectly.
local function progression()
    return require(script.Parent.ProgressionService)
end
local function company()
    return require(script.Parent.CompanyService)
end

local carModels = {}
do
    local kit = ServerStorage:FindFirstChild("CityKit")
    for name in V.ModelColors do
        local source = kit and kit:FindFirstChild(name)
        if source and source:IsA("BasePart") then
            table.insert(carModels, source)
        end
    end
    table.sort(carModels, function(a, b)
        return a.Name < b.Name
    end)
end

-- Supercar bodies (ServerStorage.CityKit.Super_*) for Exotic and rarer cars. Attributes:
-- ColorId (the colour the phone shows) and FacesPlusZ (front at local +Z, like Var_*).
local superModels = {}
do
    local kit = ServerStorage:FindFirstChild("CityKit")
    for _, source in (if kit then kit:GetChildren() else {}) do
        if source:IsA("BasePart") and string.sub(source.Name, 1, 6) == "Super_" then
            table.insert(superModels, source)
        end
    end
end

-- Money multiplier of a car: VIP and rarity (Shared/Rarity).
local function rewardBonus(case)
    return (if case.Vip then Config.Vip.RewardMultiplier else 1) * (if case.Rarity then case.Rarity.Reward else 1)
end

local function playerLevel(player)
    -- Studio-only test hook: set the attribute DevLevel on a Player to try later content.
    local dev = player:GetAttribute("DevLevel")
    if dev and game:GetService("RunService"):IsStudio() then
        return dev
    end
    local ok, level = pcall(function()
        return progression().getLevel(player)
    end)
    return if ok and type(level) == "number" then level else 1
end

local function unlockedAreas(player)
    if player:GetAttribute("DevLevel") and game:GetService("RunService"):IsStudio() then
        local all = {}
        for _, area in Config.Company.Areas do
            all[area.Id] = true
        end
        return all
    end
    local ok, areas = pcall(function()
        return company().unlockedAreas(player)
    end)
    return if ok and type(areas) == "table" then areas else { CityCenter = true }
end

local function rootOf(player)
    local character = player.Character
    return character and character:FindFirstChild("HumanoidRootPart")
end

local function nowMinute()
    local clock = GameClock.now()
    return clock.Hour * 60 + clock.Minute
end

local function makePlate()
    local plate
    repeat
        local letters = ""
        for _ = 1, 3 do
            local i = random:NextInteger(1, #PLATE_LETTERS)
            letters ..= string.sub(PLATE_LETTERS, i, i)
        end
        plate = string.format("%s-%d", letters, random:NextInteger(1, 999))
    until not cases[plate]
    return plate
end

-- Accepts "abc123", "ABC 123", "abc-123" -> "ABC-123". Returns nil for junk.
local function normalizePlate(value)
    if type(value) ~= "string" or #value > 12 then
        return nil
    end
    local cleaned = string.upper(string.gsub(value, "[%s%-]", ""))
    local letters, digits = string.match(cleaned, "^(%a+)(%d+)$")
    if not letters then
        return nil
    end
    return letters .. "-" .. digits
end

-- Outcomes ------------------------------------------------------------------------------

local function zoneUnlocked(zone, level)
    local need = ParkingRules.ZoneUnlock[zone]
    return need ~= nil and need <= level
end

-- Weighted pick among the violation types the player has unlocked.
local function pickViolation(level, exclude)
    local total, pool = 0, {}
    for _, violation in V.Types do
        if violation.UnlockLevel <= level and not exclude[violation.Id] then
            table.insert(pool, violation)
            total += violation.Weight
        end
    end
    if total <= 0 then
        return nil
    end
    local roll = random:NextNumber(0, total)
    for _, violation in pool do
        roll -= violation.Weight
        if roll <= 0 then
            return violation
        end
    end
    return pool[#pool]
end

-- Can `spot` take a car with this wanted outcome (false = legal)?
local function spotFits(spot, wanted)
    local zone = spot:GetAttribute("Zone")
    if wanted == false then
        return true
    end
    local needZone = ZONE_FOR[wanted]
    if needZone then
        return zone == needZone
    end
    if wanted == "Sidewalk" then
        return spot:GetAttribute("CanSidewalk") == true and not spot:GetAttribute("NoPoses")
    elseif wanted == "DoubleParked" then
        return spot:GetAttribute("CanDouble") ~= false and not spot:GetAttribute("NoPoses")
    elseif wanted == "OutsideLines" then
        return spot:GetAttribute("Bay") == true and not spot:GetAttribute("NoPoses")
    end
    return false
end

-- A player's own patrol car may be parked in the bay.
local function nearPatrolCar(position)
    local folder = Workspace:FindFirstChild("PatrolCars")
    if folder then
        for _, car in folder:GetChildren() do
            local pivot = car:GetPivot().Position
            if (pivot - position).Magnitude < 10 then
                return true
            end
        end
    end
    return false
end

-- Where every player stands now (a new car must not appear on top of anyone).
local function playerPositions()
    local list = {}
    for _, other in Players:GetPlayers() do
        local root = other.Character and other.Character:FindFirstChild("HumanoidRootPart")
        if root then
            table.insert(list, root.Position)
        end
    end
    return list
end

-- Is anyone standing on (or right next to) this spot? 7 studs covers half a car plus a
-- player; it must stay <= the guide's own 7 studs (steps 1-4 put the car right by the player).
local ON_SPOT = 7
local function someoneOn(position, players)
    for _, at in players do
        local offset = at - position
        if Vector2.new(offset.X, offset.Z).Magnitude < ON_SPOT then
            return true
        end
    end
    return false
end

-- Spots near the player that this player may get a car in. Spots where any player stands
-- are skipped too: a car that appears without driving in would land on them.
local function candidateSpots(player, level, origin, minOverride)
    local areas = unlockedAreas(player)
    local minD, maxD = minOverride or V.MinDistance, V.SpawnRadius
    local standing = playerPositions()
    local list = {}
    for _, spot in CollectionService:GetTagged(V.SpotTag) do
        if spot:IsA("BasePart") and not occupied[spot] and not spot:GetAttribute("Blocked") and not nearPatrolCar(spot.Position)
            and not someoneOn(spot.Position, standing) then
            local zone = spot:GetAttribute("Zone")
            local area = spot:GetAttribute("AreaId") or "CityCenter"
            if areas[area] and zone and zoneUnlocked(zone, level) then
                local offset = spot.Position - origin
                local distance = Vector2.new(offset.X, offset.Z).Magnitude
                if distance >= minD and distance <= maxD then
                    table.insert(list, spot)
                end
            end
        end
    end
    return list
end

-- Distance on the ground from a spot to the nearest parked car (capped: far enough is
-- far enough, so the cap keeps the choice random among the empty parts of the map).
local function roomAround(spot)
    local best = V.SpreadDistance
    local position = spot.Position
    for other in occupied do
        local offset = other.Position - position
        local distance = Vector2.new(offset.X, offset.Z).Magnitude
        if distance < best then
            best = distance
        end
    end
    return best
end

-- Chooses spot + car facts for one new car. Returns spot, carData, truth (nil = legal).
local function chooseCar(player, origin, near)
    local level = playerLevel(player)
    -- New players (guide steps 1-4: Inspect, Decide, Repair, Patrol - Shared/Onboarding) get
    -- easy cars right next to them, even across the street.
    local data = DataService.get(player)
    local step = data and data.Tutorial and data.Tutorial.Step or 99
    local spots = candidateSpots(player, level, origin, if step <= 4 then 7 else nil)
    if #spots == 0 then
        return nil
    end
    -- a car for the street round the player (spawnTick: too few of theirs close by)
    if near then
        local close = {}
        for _, spot in spots do
            local offset = spot.Position - origin
            if Vector2.new(offset.X, offset.Z).Magnitude <= V.NearRadius then
                table.insert(close, spot)
            end
        end
        if #close == 0 then
            return nil
        end
        spots = close
    end
    -- During a city event most new cars go to the event's hotspot (else its area), if it is
    -- near enough: the street fills up and the cars are seen driving in.
    local event = EventService.forPlayer(player)
    if event and not near and random:NextNumber() < (Config.Events.HotspotShare or 0.65) then
        local hot, inArea = {}, {}
        local radius = Config.Events.HotspotRadius or 110
        for _, spot in spots do
            if (spot:GetAttribute("AreaId") or "CityCenter") == event.Area then
                table.insert(inArea, spot)
                if event.Center and (spot.Position - event.Center).Magnitude <= radius then
                    table.insert(hot, spot)
                end
            end
        end
        if #hot > 0 then
            spots = hot
        elseif #inArea > 0 then
            spots = inArea
        end
    end
    local observed = nowMinute()

    if step <= 4 then
        table.sort(spots, function(x, y)
            return (x.Position - origin).Magnitude < (y.Position - origin).Magnitude
        end)
        local near = {}
        for index = 1, math.min(#spots, 8) do
            table.insert(near, spots[index])
        end
        -- the very first cars are the clearest case there is: parked under a No parking sign
        local easy = if step <= 2 then "NoParking"
            elseif random:NextNumber() < 0.25 then false
            elseif random:NextNumber() < 0.5 then "NoParking" else "Unpaid"
        for _, spot in near do
            if spotFits(spot, easy) then
                local car = ParkingRules.makeCar(spot, easy, observed, random)
                if car and ParkingRules.evaluate(spot, car) == (if easy == false then nil else easy) then
                    return spot, car, ParkingRules.evaluate(spot, car)
                end
            end
        end
    end

    local tried = {}
    for _ = 1, 5 do
        local wanted
        if random:NextNumber() < V.LegalCarChance then
            wanted = false
        else
            local violation = pickViolation(level, tried)
            wanted = if violation then violation.Id else false
        end
        if wanted then
            tried[wanted] = true
        end

        local fitting = {}
        for _, spot in spots do
            if spotFits(spot, wanted) then
                table.insert(fitting, spot)
            end
        end
        -- Best-candidate sampling: of a few random spots, try first the ones furthest from
        -- the cars already parked, so the cars spread over the whole area instead of piling
        -- up round the player.
        local sample = {}
        for _ = 1, math.min(#fitting, V.SpreadSamples) do
            local index = random:NextInteger(1, #fitting)
            table.insert(sample, { Spot = fitting[index], Room = roomAround(fitting[index]) })
            table.remove(fitting, index)
        end
        table.sort(sample, function(x, y)
            return x.Room > y.Room
        end)
        for _, candidate in sample do
            local spot = candidate.Spot
            local car = ParkingRules.makeCar(spot, wanted, observed, random)
            if car then
                local truth = ParkingRules.evaluate(spot, car)
                local expected = if wanted == false then nil else wanted
                if truth == expected then
                    return spot, car, truth
                end
            end
        end
    end
    return nil
end

-- Car model -----------------------------------------------------------------------------

local function decorPart(model, name, size, cframe, color, material)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cframe
    part.Color = color
    part.Material = material or Enum.Material.SmoothPlastic
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.Anchored = true
    part.CanCollide = false
    part.CanTouch = false
    part.CanQuery = false
    part.CastShadow = false
    part.Parent = model
    return part
end

local function label(parent, props)
    local text = Instance.new("TextLabel")
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamBlack
    text.TextScaled = true
    text.TextColor3 = Color3.new(1, 1, 1)
    for key, value in props do
        text[key] = value
    end
    text.Parent = parent
    return text
end

local function localize(text, key)
    text:SetAttribute("LocaleKey", key)
    CollectionService:AddTag(text, Locale.TEXT_TAG)
    text.Text = Locale.get(key)
end

-- Plates, discs and permit cards: with up to Violations.MaxCount cars (all streamed to every
-- client, for the map) these are the cars' biggest cost, so each one is drawn only close up
-- (the inspection and the phone camera look from a few studs) and at a modest resolution.
local CAR_TEXT_DISTANCE = 45
local CAR_TEXT_PPS = 60

local function surfaceGui(part, face, ppu)
    local gui = Instance.new("SurfaceGui")
    gui.Face = face or Enum.NormalId.Front
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = math.min(ppu or 100, CAR_TEXT_PPS)
    gui.MaxDistance = CAR_TEXT_DISTANCE
    gui.LightInfluence = 0.25
    gui.Parent = part
    return gui
end

-- Ray helpers against the car body only (local car space -> world).
local function bodyParams(body)
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Include
    params.FilterDescendantsInstances = { body }
    return params
end

-- Height of the body's top surface at local (x, z), or nil.
local function topAt(groundCF, params, x, z, height)
    local origin = groundCF * Vector3.new(x, height + 6, z)
    local hit = Workspace:Raycast(origin, groundCF:VectorToWorldSpace(Vector3.new(0, -(height + 12), 0)), params)
    if hit then
        return groundCF:PointToObjectSpace(hit.Position).Y
    end
    return nil
end

-- Where the body's front (-Z) or back (+Z) surface is at local (x, y).
local function endAt(groundCF, params, x, y, length, front)
    local sign = if front then -1 else 1
    local origin = groundCF * Vector3.new(x, y, sign * (length / 2 + 4))
    local hit = Workspace:Raycast(origin, groundCF:VectorToWorldSpace(Vector3.new(0, 0, -sign * (length / 2 + 4))), params)
    if hit then
        return groundCF:PointToObjectSpace(hit.Position).Z
    end
    return sign * length / 2
end

-- Finds the windscreen at local x: returns a local CFrame on the glass (facing out)
-- `along` 0..1 from the bottom of the glass to the top.
local function windscreenAt(groundCF, params, x, size, along)
    -- Height profile from the front bumper back to the middle of the roof.
    local samples = {}
    for i = 0, 40 do
        local z = -size.Z * 0.45 + i * size.Z * 0.015
        local y = topAt(groundCF, params, x, z, size.Y)
        if y then
            table.insert(samples, Vector2.new(z, y))
        end
    end
    local hoodY = topAt(groundCF, params, x, -size.Z * 0.3, size.Y)
    if not hoodY or #samples < 10 then
        return nil
    end
    local roofY = hoodY
    for _, sample in samples do
        roofY = math.max(roofY, sample.Y)
    end
    local rise = roofY - hoodY
    if rise < size.Y * 0.12 then
        return nil
    end
    -- The glass runs from just above the hood to just below the roof.
    local bottom, top
    for _, sample in samples do
        if sample.X > -size.Z * 0.3 and sample.Y > hoodY - rise * 0.2 then
            if not bottom and sample.Y >= hoodY + rise * 0.12 then
                bottom = sample
            end
            if bottom and sample.Y >= roofY - rise * 0.1 then
                top = sample
                break
            end
        end
    end
    if not bottom or not top or (top - bottom).Magnitude < 0.5 then
        return nil
    end
    local point = bottom:Lerp(top, along)
    local dir = (top - bottom).Unit -- along the glass, up and back
    local outward = Vector3.new(0, dir.X, -dir.Y) -- up and forward
    local position = Vector3.new(x, point.Y, point.X) + outward * 0.06
    return CFrame.lookAt(position, position + outward, Vector3.new(0, dir.Y, dir.X))
end

-- Height of the plate printed in each kit model's texture (fraction of the car height),
-- measured from screenshots: our plate covers it exactly.
local PLATE_HEIGHT = {
    Medium = { Front = 0.28, Back = 0.51 },
    Small = { Front = 0.275, Back = 0.59 },
    Taxi = { Front = 0.29, Back = 0.56 },
    Muscle = { Front = 0.25, Back = 0.32 },
}

local function addPlate(car, groundCF, params, size, plate, front)
    -- Over the plate printed in the kit texture, so only our number shows.
    local heights = PLATE_HEIGHT[car:GetAttribute("Base") or "Medium"] or PLATE_HEIGHT.Medium
    local y = size.Y * (if front then heights.Front else heights.Back)
    local z = endAt(groundCF, params, 0, y, size.Z, front)
    local sign = if front then -1 else 1
    local part = decorPart(
        car,
        "Plate",
        Vector3.new(1.95, 0.55, 0.06),
        groundCF * CFrame.new(0, y, z + sign * 0.05),
        Color3.new(1, 1, 1)
    )
    local gui = surfaceGui(part, if front then Enum.NormalId.Front else Enum.NormalId.Back, 120)
    label(gui, {
        Position = UDim2.fromScale(0.04, 0.05),
        Size = UDim2.fromScale(0.92, 0.9),
        Text = plate,
        TextColor3 = Color3.new(0, 0, 0),
    })
end

-- Blue parking disc behind the windscreen, showing the arrival time.
local function addDisc(car, groundCF, params, size, minute)
    local spot = windscreenAt(groundCF, params, size.X * 0.24, size, 0.18)
    if not spot then
        return
    end
    local part = decorPart(car, "ParkingDisc", Vector3.new(1.5, 1.5, 0.04), groundCF * spot, Color3.fromRGB(20, 80, 170))
    local gui = surfaceGui(part, Enum.NormalId.Front, 120)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(20, 80, 170)
    frame.BorderSizePixel = 0
    frame.Parent = gui
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.12, 0)
    corner.Parent = frame
    label(frame, { Size = UDim2.fromScale(1, 0.38), Position = UDim2.fromScale(0, 0.04), Text = "P" })
    local face = Instance.new("Frame")
    face.Size = UDim2.fromScale(0.86, 0.46)
    face.Position = UDim2.fromScale(0.07, 0.46)
    face.BackgroundColor3 = Color3.new(1, 1, 1)
    face.BorderSizePixel = 0
    face.Parent = frame
    label(face, {
        Size = UDim2.fromScale(0.94, 0.9),
        Position = UDim2.fromScale(0.03, 0.05),
        Text = ParkingRules.minuteText(minute),
        TextColor3 = Color3.fromRGB(20, 40, 80),
    })
end

-- Permit card on the driver's side of the windscreen.
local function addPermitCard(car, groundCF, params, size, permit)
    local style = PERMIT_CARD[permit]
    if not style then
        return
    end
    local spot = windscreenAt(groundCF, params, -size.X * 0.24, size, 0.18)
    if not spot then
        return
    end
    local part = decorPart(car, "PermitCard", Vector3.new(1.5, 1.0, 0.04), groundCF * spot, style.Color)
    local gui = surfaceGui(part, Enum.NormalId.Front, 120)
    local frame = Instance.new("Frame")
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = style.Color
    frame.BorderSizePixel = 0
    frame.Parent = gui
    local stroke = Instance.new("UIStroke")
    stroke.Color = Color3.new(1, 1, 1)
    stroke.Thickness = 5
    stroke.Parent = frame
    label(frame, { Size = UDim2.fromScale(0.34, 0.8), Position = UDim2.fromScale(0.04, 0.1), Text = style.Mark })
    local name = label(frame, { Size = UDim2.fromScale(0.58, 0.6), Position = UDim2.fromScale(0.4, 0.2), Font = Enum.Font.GothamBold })
    localize(name, style.Key)
end

local function addHazards(car, groundCF, params, size)
    local y = size.Y * 0.36
    for _, front in { true, false } do
        for _, side in { -1, 1 } do
            local x = side * size.X * 0.36
            local z = endAt(groundCF, params, x, y, size.Z, front)
            local sign = if front then -1 else 1
            local light = decorPart(
                car,
                "Hazard",
                Vector3.new(0.6, 0.3, 0.12),
                groundCF * CFrame.new(x, y, z + sign * 0.04),
                Color3.fromRGB(255, 150, 20),
                Enum.Material.Neon
            )
            light.Transparency = 0.6
            CollectionService:AddTag(light, HAZARD_TAG)
        end
    end
end

local function addTicketSlip(case)
    local slip = windscreenAt(case.GroundCF, case.Params, 0, case.Size, 0.12)
    local cframe = if slip then case.GroundCF * slip else case.GroundCF * CFrame.new(0, case.Size.Y * 0.7, -case.Size.Z * 0.2)
    decorPart(case.Car, "TicketSlip", Vector3.new(1.0, 1.4, 0.05), cframe, Color3.fromRGB(255, 221, 51))
end

-- Where the car stands for this pose.
local function groundFor(spot, pose)
    local top = spot.Position.Y + spot.Size.Y / 2
    local center = Vector3.new(spot.Position.X, top, spot.Position.Z)
    local look = spot.CFrame.LookVector
    look = Vector3.new(look.X, 0, look.Z).Unit
    local curb = spot:GetAttribute("CurbDir") or Vector3.zero
    local base = CFrame.lookAt(center, center + look)
    if pose == "Sidewalk" then
        local offset = spot:GetAttribute("SidewalkOffset") or 6
        local shift = spot:GetAttribute("SidewalkShift") or 0
        local y = spot:GetAttribute("SidewalkY") or top
        local p = center + curb * offset + look * shift
        return CFrame.lookAt(Vector3.new(p.X, y, p.Z), Vector3.new(p.X, y, p.Z) + look)
    elseif pose == "DoubleParked" then
        return base - curb * 7.5
    elseif pose == "OutsideLines" then
        local along = (if random:NextNumber() < 0.5 then -1 else 1) * random:NextNumber(2.5, 4)
        local yaw = math.rad((if random:NextNumber() < 0.5 then -1 else 1) * random:NextNumber(7, 11))
        return (base + look * along - curb * 1.6) * CFrame.Angles(0, yaw, 0)
    end
    -- small natural variation inside the bay
    return (base + look * random:NextNumber(-0.8, 0.8) + curb * random:NextNumber(0, 0.4))
        * CFrame.Angles(0, math.rad(random:NextNumber(-1.5, 1.5)), 0)
end

local function buildCar(spot, carData, plate, vip, rarity)
    local source = carModels[random:NextInteger(1, #carModels)]
    local look = rarity and rarity.Look
    if look == "Super" and #superModels > 0 then
        source = superModels[random:NextInteger(1, #superModels)]
    elseif vip or look == "Neon" or look == "Gold" then
        -- VIPs drive the muscle cars
        local muscles = {}
        for _, model in carModels do
            if string.find(model.Name, "Muscle") then
                table.insert(muscles, model)
            end
        end
        if #muscles > 0 then
            source = muscles[random:NextInteger(1, #muscles)]
        end
    end
    local model = Instance.new("Model")
    model.Name = "ParkedCar_" .. plate
    -- Always streamed to every client, so the phone's map and camera see far-away cars.
    model.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

    local scale = V.CarScale * random:NextNumber(0.97, 1.03)
    local body = source:Clone()
    body.Name = "Body"
    body.Anchored = true
    body.CanCollide = true
    body.CanTouch = false
    body.Size = source.Size * scale
    -- The kit's base meshes (Car_*) have their front at local -Z, the colour variants
    -- (Var_*) at +Z. Turn the variants around so every car faces along groundCF.
    local rotation = if string.match(source.Name, "^Var_") or source:GetAttribute("FacesPlusZ") then CFrame.Angles(0, math.pi, 0) else CFrame.identity
    local size = body.Size
    local groundCF = groundFor(spot, carData.Pose)
    body.CFrame = groundCF * CFrame.new(0, size.Y / 2, 0) * rotation
    body.Parent = model
    model.PrimaryPart = body

    model:SetAttribute("Base", string.match(source.Name, "Medium") and "Medium" or string.match(source.Name, "Small") and "Small"
        or string.match(source.Name, "Taxi") and "Taxi" or "Muscle")
    local colorId = V.ModelColors[source.Name] or source:GetAttribute("ColorId") or "Gray"
    return model, body, groundCF, size, colorId
end

-- Gold trim and plates for VIP cars.
local VIP_GOLD = Color3.fromRGB(236, 190, 60)
local function addVipTrim(car, groundCF, params, size)
    for _, side in { -1, 1 } do
        local x = side * (size.X / 2 + 0.02)
        decorPart(car, "VipStripe", Vector3.new(0.06, 0.16, size.Z * 0.7), groundCF * CFrame.new(x, size.Y * 0.42, 0), VIP_GOLD, Enum.Material.Neon)
    end
    for _, plate in car:GetChildren() do
        if plate.Name == "Plate" then
            plate.Color = VIP_GOLD
        end
    end
    local tag = Instance.new("BillboardGui")
    tag.Size = UDim2.fromOffset(60, 24)
    tag.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.75, 0)
    tag.MaxDistance = 60
    tag.LightInfluence = 0
    tag.Parent = car.PrimaryPart
    local text = Instance.new("TextLabel")
    text.BackgroundColor3 = Color3.fromRGB(24, 22, 16)
    text.Size = UDim2.fromScale(1, 1)
    text.Font = Enum.Font.GothamBlack
    text.Text = "VIP"
    text.TextScaled = true
    text.TextColor3 = VIP_GOLD
    text.Parent = tag
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.3, 0)
    corner.Parent = text
end

-- Rare cars: a tag above the car ("LEGENDARY / 1 in 10K") and, the rarer, the more bling:
-- neon trim, underglow, sparkles, a pillar of light. The client (CosmeticsController)
-- animates the tags (CollectionService RarityTag) and the rainbow paint (RarityRainbow).
-- The tag stays hidden until the car gets a correct ticket (showRarityTag in onTicket):
-- the rarity is the prize for the right call, not a hint over every parked car.
local function addRarityLook(car, groundCF, params, size, tier)
    local body = car.PrimaryPart
    local look = tier.Look
    if look == "Trim" or look == "Neon" or look == "Gold" then
        local color = if look == "Gold" then Color3.fromRGB(255, 200, 50) else tier.Color
        for _, side in { -1, 1 } do
            decorPart(car, "RarityStripe", Vector3.new(0.06, if look == "Trim" then 0.12 else 0.22, size.Z * 0.72),
                groundCF * CFrame.new(side * (size.X / 2 + 0.03), size.Y * 0.36, 0), color, Enum.Material.Neon)
        end
    end
    if look == "Neon" or look == "Gold" or look == "Super" then
        local glow = decorPart(car, "Underglow", Vector3.new(size.X * 0.82, 0.08, size.Z * 0.82), groundCF * CFrame.new(0, 0.14, 0), tier.Color, Enum.Material.Neon)
        glow.Transparency = 0.2
        local light = Instance.new("PointLight")
        light.Color = tier.Color
        light.Range = if look == "Super" then 18 else 12
        light.Brightness = 3
        light.Parent = glow
        if tier.Rainbow then
            CollectionService:AddTag(glow, "RarityRainbow")
        end
    end
    if look == "Gold" or look == "Super" then
        local sparkles = Instance.new("ParticleEmitter")
        sparkles.Name = "RaritySparkles"
        sparkles.Texture = "rbxasset://textures/particles/sparkles_main.dds"
        sparkles.Color = Rarity.gradient(tier)
        sparkles.LightEmission = 1
        sparkles.Rate = if tier.Rainbow then 22 else 10
        sparkles.Lifetime = NumberRange.new(0.8, 1.6)
        sparkles.Speed = NumberRange.new(0.5, 2)
        sparkles.SpreadAngle = Vector2.new(180, 180)
        sparkles.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 0) })
        sparkles.Transparency = NumberSequence.new(0.1)
        sparkles.Parent = body
        -- pillar of light so the lucky warden finds the car from far away
        local base = Instance.new("Attachment")
        base.Name = "BeamBase"
        base.Parent = body -- parent first: WorldPosition is only world space on a parented attachment
        base.WorldPosition = groundCF.Position + Vector3.new(0, size.Y, 0)
        local top = Instance.new("Attachment")
        top.Name = "BeamTop"
        top.Parent = body
        top.WorldPosition = groundCF.Position + Vector3.new(0, size.Y + 70, 0)
        local beam = Instance.new("Beam")
        beam.Name = "RarityBeam"
        beam.Attachment0 = base
        beam.Attachment1 = top
        beam.Color = Rarity.gradient(tier)
        beam.LightEmission = 1
        beam.LightInfluence = 0
        beam.Width0 = if look == "Super" then 3 else 2
        beam.Width1 = 0.4
        beam.FaceCamera = true
        beam.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.25), NumberSequenceKeypoint.new(1, 1) })
        beam.Parent = body
    end

    local tag = Instance.new("BillboardGui")
    tag.Name = "RarityTag"
    local big = tier.Index >= 5
    tag.Size = UDim2.fromOffset(if big then 230 else 170, if big then 62 else 46)
    tag.StudsOffsetWorldSpace = Vector3.new(0, size.Y * 0.75 + (if car:GetAttribute("Vip") then 3.2 else 1.6), 0)
    tag.MaxDistance = tier.Distance or 60
    tag.AlwaysOnTop = big
    tag.Enabled = false
    tag.LightInfluence = 0
    tag:SetAttribute("Rarity", tier.Id)
    local frame = Instance.new("Frame")
    frame.Name = "Card"
    frame.Size = UDim2.fromScale(1, 1)
    frame.BackgroundColor3 = Color3.fromRGB(12, 14, 20)
    frame.BackgroundTransparency = 0.12
    frame.Parent = tag
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0.3, 0)
    corner.Parent = frame
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = if big then 3 else 2
    stroke.Color = Color3.new(1, 1, 1)
    stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    stroke.Parent = frame
    local strokeGradient = Instance.new("UIGradient")
    strokeGradient.Name = "StrokeGradient"
    strokeGradient.Color = Rarity.gradient(tier)
    strokeGradient.Parent = stroke
    local name = label(frame, { Name = "RarityName", Size = UDim2.fromScale(0.92, 0.58), Position = UDim2.fromScale(0.04, 0.05) })
    localize(name, "rarity." .. tier.Id)
    local textStroke = Instance.new("UIStroke")
    textStroke.Thickness = 1.5
    textStroke.Color = Color3.fromRGB(10, 10, 14)
    textStroke.Parent = name
    local nameGradient = Instance.new("UIGradient")
    nameGradient.Name = "NameGradient"
    nameGradient.Color = Rarity.gradient(tier)
    nameGradient.Rotation = 90
    nameGradient.Parent = name
    label(frame, {
        Name = "Chance",
        Size = UDim2.fromScale(0.92, 0.3),
        Position = UDim2.fromScale(0.04, 0.64),
        Font = Enum.Font.GothamBold,
        TextColor3 = Color3.fromRGB(230, 234, 242),
        Text = Rarity.chanceText(tier.Chance) .. "  \u{b7}  x" .. Rarity.shortNumber(tier.Reward),
    })
    tag.Parent = body
    CollectionService:AddTag(tag, "RarityTag")
end

local function showRarityTag(case)
    local body = case.Car and case.Car.PrimaryPart
    local tag = body and body:FindFirstChild("RarityTag")
    if tag then
        tag.Enabled = true
    end
end

-- Spawning ------------------------------------------------------------------------------

local function paymentText(status, minutes)
    if status == "Valid" then
        return K("payment.valid", { n = minutes })
    elseif status == "Expired" then
        return K("payment.expired", { n = minutes })
    end
    return K("payment.none")
end

local function despawn(case, delay)
    if case.Despawning then
        return
    end
    case.Despawning = true
    if case.Prompt then
        case.Prompt.Enabled = false
    end
    Debris:AddItem(case.Car, delay or 0)
end

local function spawnFor(player, near)
    local root = rootOf(player)
    if not root or #carModels == 0 then
        return false
    end
    local spot, carData, truth = chooseCar(player, root.Position, near)
    if not spot then
        return false
    end

    local plate = makePlate()
    local vip = false
    if playerLevel(player) >= Config.Vip.UnlockLevel then
        local event = EventService.forPlayer(player)
        local chance = Config.Vip.Chance
        if event and event.Area == (spot:GetAttribute("AreaId") or "CityCenter") then
            chance = math.max(chance, event.Type.VipChance or 0)
        end
        vip = random:NextNumber() < chance
    end
    local rarity = Rarity.roll(StatService.get(player, "Luck"), random)
    local devRarity = player:GetAttribute("DevRarity") -- Studio-only test hook
    if devRarity and game:GetService("RunService"):IsStudio() and Rarity.byId[devRarity] then
        rarity = Rarity.byId[devRarity]
    end
    -- a bought Rare Spawn (MonetizationService): the next car is at least that rare
    local forced = Rarity.byId[player:GetAttribute("ForceRarity") or ""]
    if forced then
        player:SetAttribute("ForceRarity", nil)
        if forced.Index > rarity.Index then
            rarity = forced
        end
    end
    -- a new player's very first car is a Rare one: the first ticket ends in a big reveal
    local playerData = DataService.get(player)
    -- (only ONE car per session: otherwise every car around a new player would be Rare)
    if playerData and (playerData.TotalTickets or 0) == 0 and playerData.Tutorial and playerData.Tutorial.Step <= 2
        and rarity.Index < Rarity.byId.Rare.Index and not player:GetAttribute("FirstRareGiven") then
        rarity = Rarity.byId.Rare
        player:SetAttribute("FirstRareGiven", true)
    end
    local car, body, groundCF, size, colorId = buildCar(spot, carData, plate, vip, rarity)
    car:SetAttribute("Plate", plate) -- only the plate is public; the truth stays here
    car:SetAttribute("OwnerId", player.UserId) -- the warden this car was spawned for (tutorial arrow)
    car:SetAttribute("RarityId", rarity.Id) -- every car has a rarity (Basic = the common one)
    -- It drives into its bay first (Client/Traffic/Arrivals draws that): no inspecting before
    -- ArriveUntil. Ground = where the car stands, its front along LookVector.
    local arriveSeconds = Config.Life.ArriveSeconds or 0
    car:SetAttribute("Ground", groundCF)
    if arriveSeconds > 0 then
        car:SetAttribute("ArriveUntil", Workspace:GetServerTimeNow() + arriveSeconds)
    end
    local params = bodyParams(body)
    -- The details are placed with rays against the body, so it must be in the world.
    car.Parent = violationsFolder

    addPlate(car, groundCF, params, size, plate, true)
    addPlate(car, groundCF, params, size, plate, false)
    if carData.Disc then
        addDisc(car, groundCF, params, size, carData.Disc)
    end
    if carData.Permit ~= "None" then
        addPermitCard(car, groundCF, params, size, carData.Permit)
    end
    if carData.Pose == "DoubleParked" then
        addHazards(car, groundCF, params, size)
    end
    if vip then
        addVipTrim(car, groundCF, params, size)
        car:SetAttribute("Vip", true)
    end
    if rarity.Index > 1 then
        car:SetAttribute("Rarity", rarity.Id)
        addRarityLook(car, groundCF, params, size, rarity)
    end

    local areaId = spot:GetAttribute("AreaId") or "CityCenter"
    local case = {
        Plate = plate,
        Car = car,
        Body = body,
        GroundCF = groundCF,
        Params = params,
        Size = size,
        Spot = spot,
        Owner = player,
        AreaId = areaId,
        Data = carData,
        Vip = vip,
        Rarity = rarity,
        Violation = if truth then violationsById[truth] else nil,
        Ticketed = false,
        Born = os.clock(),
        LastTouch = 0,
        Photos = {}, -- [userId] = count
        Cleared = {}, -- [userId] = true after the player correctly marked it as legal
        Failed = {}, -- [userId] = true after a rejected ticket (no brute-forcing reasons)
        Record = {
            Plate = plate,
            Make = PHONE.Makes[random:NextInteger(1, #PHONE.Makes)],
            Year = random:NextInteger(2006, 2025),
            Color = K("color." .. colorId),
            Location = K("area." .. areaId),
            AreaId = areaId,
            ObservedAt = ParkingRules.minuteText(carData.Observed),
            ObservedMinute = carData.Observed,
            PaymentStatus = carData.Payment,
            PaymentText = paymentText(carData.Payment, carData.PaymentMinutes),
            PermitStatus = carData.Permit,
            PermitText = PERMIT_TEXT[carData.Permit] or PERMIT_TEXT.None,
            PreviousInspections = random:NextInteger(0, 4),
        },
    }

    local prompt = Instance.new("ProximityPrompt")
    Locale.tagPrompt(prompt, "prompt.inspect")
    prompt.ObjectText = plate
    prompt.HoldDuration = 0
    prompt.MaxActivationDistance = V.PromptDistance
    prompt.RequiresLineOfSight = false
    prompt.Parent = body
    case.Prompt = prompt
    if arriveSeconds > 0 then
        case.ArriveUntil = car:GetAttribute("ArriveUntil")
        prompt.Enabled = false
        task.delay(arriveSeconds, function()
            if not case.Despawning and prompt.Parent then
                prompt.Enabled = true
            end
        end)
    end
    prompt.Triggered:Connect(function(who)
        if not case.Ticketed and not inVehicle(who) then
            case.LastTouch = os.clock()
            GameEvents.fire("CarInspected", who, plate)
            openInspect:FireClient(who, plate)
        end
    end)

    cases[plate] = case
    occupied[spot] = case
    if rarity.Announce then
        -- everyone hears about an Impossible or rarer car (the notification bar)
        local message = K("rarity.spotted", { rarity = K("rarity." .. rarity.Id), chance = Rarity.chanceText(rarity.Chance), area = K("area." .. areaId) })
        for _, other in Players:GetPlayers() do
            notify:FireClient(other, message)
        end
    end
    car.Destroying:Once(function()
        cases[plate] = nil
        if occupied[spot] == case then
            occupied[spot] = nil
        end
    end)
    return true
end

local function maxCars()
    local multiplier = 1
    for _, player in Players:GetPlayers() do
        multiplier = math.max(multiplier, EventService.carMultiplier(player))
    end
    local wanted = math.floor((V.BaseCount + V.PerPlayer * #Players:GetPlayers()) * multiplier)
    return math.min(wanted, V.MaxCount or wanted)
end

local function countFor(player)
    local n = 0
    for _, case in cases do
        if case.Owner == player and not case.Despawning then
            n += 1
        end
    end
    return n
end

local function activeCount()
    local n = 0
    for _, case in cases do
        if not case.Despawning then
            n += 1
        end
    end
    return n
end

-- How many of the player's open cars are parked within NearRadius of them.
local function nearCountFor(player)
    local root = rootOf(player)
    if not root then
        return math.huge
    end
    local n = 0
    for _, case in cases do
        if case.Owner == player and not case.Despawning and not case.Ticketed then
            local offset = case.GroundCF.Position - root.Position
            if Vector2.new(offset.X, offset.Z).Magnitude <= V.NearRadius then
                n += 1
            end
        end
    end
    return n
end

local function nearestPlayerDistance(case)
    local best = math.huge
    local position = case.Body.Position
    for _, player in Players:GetPlayers() do
        local root = rootOf(player)
        if root then
            best = math.min(best, (root.Position - position).Magnitude)
        end
    end
    return best
end

-- At the cap: the parked car nobody is near or busy with (furthest from every player), or nil.
local function recyclable()
    local now = os.clock()
    local best, bestDistance = nil, V.RecycleDistance
    for _, case in cases do
        if not case.Despawning and not case.Ticketed and not case.Runner
            and now - case.Born > V.RecycleIdleSeconds and now - case.LastTouch > V.RecycleIdleSeconds then
            local distance = nearestPlayerDistance(case)
            if distance > bestDistance then
                best, bestDistance = case, distance
            end
        end
    end
    return best
end

-- First work close by for anyone with too little of it (a new player at their HQ, someone
-- who just drove across town; at the cap a far-away car makes room); otherwise a new car
-- for the player who has the fewest.
local function spawnTick()
    local players = Players:GetPlayers()
    if #players == 0 then
        return
    end
    local spawnedNear = false
    for _, player in players do
        local missing = V.NearCount - nearCountFor(player)
        for _ = 1, math.min(missing, V.NearPerTick) do
            local victim = nil
            if activeCount() >= maxCars() then
                victim = recyclable()
                if not victim then
                    break
                end
            end
            -- the far car only goes once the new one has a spot (no churn where none fits)
            if not spawnFor(player, true) then
                break
            end
            if victim then
                despawn(victim)
            end
            spawnedNear = true
        end
    end
    if spawnedNear or activeCount() >= maxCars() then
        return
    end
    local share = math.ceil(maxCars() / #players)
    table.sort(players, function(a, b)
        return countFor(a) < countFor(b)
    end)
    for _, player in players do
        if countFor(player) < share and spawnFor(player) then
            return
        end
    end
end

local function cleanupTick()
    local now = os.clock()
    for _, case in cases do
        if not case.Despawning and not case.Ticketed then
            local distance = nearestPlayerDistance(case)
            local owner = case.Owner
            local ownerGone = not owner or owner.Parent ~= Players
            local handledByOwner = owner and (case.Cleared[owner.UserId] or case.Failed[owner.UserId])
            local busy = now - case.LastTouch < 30
            if distance > V.DespawnDistance then
                despawn(case)
            elseif ownerGone and distance > 60 then
                despawn(case)
            elseif handledByOwner and distance > 40 and not busy then
                despawn(case)
            elseif now - case.Born > V.ExpireSeconds and distance > 60 and not busy then
                despawn(case)
            end
        end
    end
end

-- Extras after a ticket: wheel clamp and tow truck ----------------------------------------

local EX = Config.Extras

local function payExtra(player, kind, case)
    local extra = EX[kind]
    local multiplier = EventService.rewardMultiplier(player, case.AreaId) * rewardBonus(case)
    local amount = math.floor(extra.Reward * StatService.get(player, "TicketReward") * multiplier + 0.5)
    EconomyService.addMoney(player, amount)
    pcall(function()
        progression().addXp(player, extra.Xp)
    end)
    notify:FireClient(player, K("notify.extra_" .. string.lower(kind), { amount = Format.money(amount) }))
end

-- Yellow wheel clamp on the front wheel on the street side.
local function addClamp(case)
    local size, groundCF = case.Size, case.GroundCF
    local curb = case.Spot:GetAttribute("CurbDir") or Vector3.new(1, 0, 0)
    local local_ = groundCF:VectorToObjectSpace(curb)
    local side = if local_.X > 0 then -1 else 1 -- street side
    local x = side * (size.X / 2 + 0.15)
    local wheel = groundCF * CFrame.new(x, size.Y * 0.16, -size.Z * 0.31)
    local yellow = Color3.fromRGB(255, 205, 30)
    decorPart(case.Car, "ClampPlate", Vector3.new(0.25, 1.6, 1.6), wheel, yellow, Enum.Material.Metal)
    decorPart(case.Car, "ClampArm", Vector3.new(0.3, 0.3, 2.6), wheel * CFrame.new(side * 0.2, 0.75, 0), yellow, Enum.Material.Metal)
    decorPart(case.Car, "ClampArm", Vector3.new(0.3, 1.9, 0.3), wheel * CFrame.new(side * 0.2, 0, 1.2), yellow, Enum.Material.Metal)
    local lock = decorPart(case.Car, "ClampLock", Vector3.new(0.4, 0.5, 0.5), wheel * CFrame.new(side * 0.32, 0, 0), Color3.fromRGB(40, 40, 44), Enum.Material.Metal)
    lock.Shape = Enum.PartType.Cylinder
end

local function buildTowTruck(cframe)
    local truck = Instance.new("Model")
    truck.Name = "TowTruck"
    local orange = Color3.fromRGB(240, 140, 30)
    local cab = decorPart(truck, "Cab", Vector3.new(6.2, 5.2, 6), cframe * CFrame.new(0, 3.4, -7), orange)
    decorPart(truck, "Hood", Vector3.new(6.2, 2.8, 3), cframe * CFrame.new(0, 2.3, -11.4), orange)
    decorPart(truck, "Windscreen", Vector3.new(5.4, 2.2, 0.2), cframe * CFrame.new(0, 4.6, -10.05), Color3.fromRGB(30, 40, 56), Enum.Material.Glass)
    decorPart(truck, "Bed", Vector3.new(6.4, 0.6, 15), cframe * CFrame.new(0, 2.1, 3.5), Color3.fromRGB(70, 74, 82), Enum.Material.DiamondPlate)
    decorPart(truck, "Chassis", Vector3.new(5, 1.2, 24), cframe * CFrame.new(0, 1.3, -1.5), Color3.fromRGB(30, 30, 34))
    for _, z in { -11, -6.5, 4, 8.5 } do
        for _, x in { -2.9, 2.9 } do
            local wheel = decorPart(truck, "Wheel", Vector3.new(1.1, 2.6, 2.6), cframe * CFrame.new(x, 1.3, z), Color3.fromRGB(22, 22, 24))
            wheel.Shape = Enum.PartType.Cylinder
        end
    end
    local beacon = decorPart(truck, "Beacon", Vector3.new(3, 0.5, 0.8), cframe * CFrame.new(0, 6.25, -7), Color3.fromRGB(255, 160, 20), Enum.Material.Neon)
    CollectionService:AddTag(beacon, HAZARD_TAG)
    for _, face in { Enum.NormalId.Left, Enum.NormalId.Right } do
        local gui = surfaceGui(cab, face, 40)
        gui.MaxDistance = 150 -- the tow truck's sign is read from across the street
        local text = label(gui, { Size = UDim2.fromScale(0.9, 0.4), Position = UDim2.fromScale(0.05, 0.3), TextColor3 = Color3.fromRGB(30, 30, 34) })
        localize(text, "tow.truck_text")
    end
    truck.PrimaryPart = truck.Chassis
    return truck
end

-- The truck backs up to the car, lifts it onto its bed and both leave. On the server the
-- truck just stands where it stops and the car stays in its bay: every client plays the
-- moves itself from TowAt (server time) and the attributes (Client/Traffic/Departures).
local function towAway(case)
    local car, groundCF, size = case.Car, case.GroundCF, case.Size
    local tow = EX.Tow
    local look = groundCF.LookVector
    -- the truck stops right in front of the car, coming from further up the street
    local stop = groundCF * CFrame.new(0, 0, -(size.Z / 2 + 3 + 12))
    local truck = buildTowTruck(stop)
    truck.ModelStreamingMode = Enum.ModelStreamingMode.Atomic -- the client moves it whole
    local truckAt = truck:GetPivot()
    -- where the car sits on the bed
    local carFrom = car:GetPivot()
    local bedCF = truckAt * CFrame.new(0, 2.4 - 1.3 + (carFrom.Position.Y - groundCF.Position.Y), 3.5)
    local carTo = CFrame.new(bedCF.Position) * (carFrom - carFrom.Position)
    local startAt = Workspace:GetServerTimeNow() + 0.2 -- a moment for the truck to replicate
    truck:SetAttribute("TowStop", truckAt)
    truck:SetAttribute("TowLook", look)
    truck:SetAttribute("TowAt", startAt)
    truck.Parent = violationsFolder
    car:SetAttribute("TowBed", carTo)
    car:SetAttribute("TowLook", look)
    car:SetAttribute("TowAt", startAt)
    task.wait(0.2 + tow.InSeconds + tow.PauseSeconds + tow.LiftSeconds + tow.RestSeconds + tow.AwaySeconds + 0.1)
    truck:Destroy()
    car:Destroy()
end

-- The clamp / tow prompts pay money: the warden has to be at the car, and trusted there
-- (a prompt can be fired by a cheat from anywhere).
local function nearExtra(player, case)
    return case.Body.Parent ~= nil and MovementGuard.near(player, case.Body.Position, V.PromptDistance + 6)
end

-- Adds the extra-action prompts after a ticket. Returns true if any was offered.
offerExtras = function(case, player, violation)
    local level = playerLevel(player)
    local canClamp = level >= EX.Clamp.UnlockLevel and (case.Record.PreviousInspections or 0) >= EX.Clamp.MinPrevious
    local canTow = level >= EX.Tow.UnlockLevel and EX.Tow.Violations[violation.Id] == true
    if not canClamp and not canTow then
        return false
    end
    case.Despawning = true
    local body = case.Body
    local prompts = {}
    local function makePrompt(key, keyCode, offset)
        local prompt = Instance.new("ProximityPrompt")
        Locale.tagPrompt(prompt, key)
        prompt.ObjectText = case.Plate
        prompt.KeyboardKeyCode = keyCode
        prompt.HoldDuration = 0.6
        prompt.MaxActivationDistance = V.PromptDistance
        prompt.RequiresLineOfSight = false
        prompt.UIOffset = offset
        prompt.Parent = body
        table.insert(prompts, prompt)
        return prompt
    end
    if canClamp then
        local prompt = makePrompt("prompt.clamp", Enum.KeyCode.E, Vector2.zero)
        prompt.Triggered:Connect(function(who)
            if who ~= player or case.Clamped or case.Towing or not nearExtra(who, case) then
                return
            end
            case.Clamped = true
            prompt:Destroy()
            addClamp(case)
            payExtra(player, "Clamp", case)
        end)
    end
    if canTow then
        local prompt = makePrompt("prompt.tow", Enum.KeyCode.F, Vector2.new(0, if canClamp then 80 else 0))
        prompt.Triggered:Connect(function(who)
            if who ~= player or case.Towing or not nearExtra(who, case) then
                return
            end
            case.Towing = true
            for _, other in prompts do
                other:Destroy()
            end
            payExtra(player, "Tow", case)
            task.spawn(towAway, case)
        end)
    end
    task.delay(EX.LingerSeconds, function()
        if not case.Towing and case.Car.Parent then
            case.Car:Destroy()
        end
    end)
    return true
end

-- Phone ---------------------------------------------------------------------------------

-- How far the player is from the car; "infinitely" far while MovementGuard doesn't trust
-- where their client says they are (they just teleported or raced), so nothing pays then.
local function distanceTo(player, case)
    local root = rootOf(player)
    if not root or not case.Body.Parent or not MovementGuard.trusted(player) then
        return math.huge
    end
    return (root.Position - case.Body.Position).Magnitude
end

-- Simple rate limit: at most CALLS_PER_SECOND calls per remote per one-second window.
local function throttled(player, name)
    local now = os.clock()
    local windows = callWindows[player]
    if not windows then
        windows = {}
        callWindows[player] = windows
    end
    local window = windows[name]
    if not window or now - window.Start >= 1 then
        windows[name] = { Start = now, Count = 1 }
        return false
    end
    window.Count += 1
    return window.Count > CALLS_PER_SECOND
end

-- What the phone may know about a car. Never includes the actual violation.
local function recordFor(player, case)
    local record = table.clone(case.Record)
    record.Photos = case.Photos[player.UserId] or 0
    record.RequiredPhotos = StatService.get(player, "RequiredPhotos")
    record.Cleared = case.Cleared[player.UserId] == true
    record.Ticketed = case.Ticketed
    record.Rejected = case.Failed[player.UserId] == true
    local distance = distanceTo(player, case)
    record.Distance = if distance == math.huge then -1 else math.floor(distance)
    return record
end

local function getCase(plateArg)
    local plate = normalizePlate(plateArg)
    local case = plate and cases[plate]
    if case and case.Despawning and not case.Ticketed then
        return nil
    end
    if case and case.ArriveUntil and Workspace:GetServerTimeNow() < case.ArriveUntil then
        return nil -- still driving into its bay
    end
    return case
end

local function onScan(player)
    if throttled(player, "Scan") then
        return nil
    end
    local best, bestDistance = nil, StatService.get(player, "ScanDistance")
    for _, case in cases do
        local finished = case.Ticketed or case.Despawning or case.Cleared[player.UserId] or case.Failed[player.UserId]
            or (case.ArriveUntil and Workspace:GetServerTimeNow() < case.ArriveUntil)
        if not finished then
            local distance = distanceTo(player, case)
            if distance <= bestDistance then
                best, bestDistance = case, distance
            end
        end
    end
    if not best then
        return nil
    end
    best.LastTouch = os.clock()
    GameEvents.fire("CarInspected", player, best.Plate)
    return recordFor(player, best)
end

local function onLookup(player, plateArg)
    if throttled(player, "Lookup") then
        return nil
    end
    local case = getCase(plateArg)
    if not case then
        return nil
    end
    case.LastTouch = os.clock()
    GameEvents.fire("CarInspected", player, case.Plate)
    return recordFor(player, case)
end

local function onPhoto(player, plateArg)
    if throttled(player, "Photo") then
        return { ok = false, reason = K("reason.wait") }
    end
    local case = getCase(plateArg)
    if not case then
        return { ok = false, reason = K("reason.no_vehicle") }
    end
    if case.Ticketed then
        return { ok = false, reason = K("reason.already_ticketed") }
    end
    if distanceTo(player, case) > StatService.get(player, "ActionDistance") then
        return { ok = false, reason = K("reason.too_far") }
    end
    case.LastTouch = os.clock()
    local count = math.min((case.Photos[player.UserId] or 0) + 1, StatService.get(player, "RequiredPhotos"))
    case.Photos[player.UserId] = count
    GameEvents.fire("PhotoTaken", player, case.Plate, count, StatService.get(player, "RequiredPhotos"))
    return { ok = true, photos = count }
end

-- Mistakes cost money, but never push the balance below zero.
local function chargePenalty(player, amount)
    local penalty = math.floor(amount * StatService.get(player, "PenaltyFactor") + 0.5)
    penalty = math.clamp(penalty, 0, math.max(EconomyService.getMoney(player), 0))
    if penalty > 0 then
        EconomyService.spend(player, penalty)
    end
    return penalty
end

-- "Car is OK": the warden says the car is parked legally. One try per car.
local function onClear(player, plateArg)
    if throttled(player, "Clear") then
        return { ok = false, reason = K("reason.wait") }
    end
    local case = getCase(plateArg)
    if not case then
        return { ok = false, reason = K("reason.no_vehicle") }
    end
    if case.Ticketed or case.Failed[player.UserId] or case.Cleared[player.UserId] then
        return { ok = false, reason = K("reason.already_handled") }
    end
    if distanceTo(player, case) > StatService.get(player, "ActionDistance") then
        return { ok = false, reason = K("reason.too_far") }
    end
    case.LastTouch = os.clock()
    if case.Violation then
        case.Failed[player.UserId] = true
        GameEvents.fire("TicketRejected", player, case.Plate, "cleared")
        return { ok = false, wrong = true, reason = K("reason.was_illegal") }
    end
    case.Cleared[player.UserId] = true
    GameEvents.fire("LegalCarCleared", player, case.Plate)
    -- a rare car parked legally still pays a finder's bonus
    local bonus = 0
    if case.Rarity and case.Rarity.Clear then
        bonus = math.floor(case.Rarity.Clear * StatService.get(player, "TicketReward") + 0.5)
        EconomyService.addMoney(player, bonus)
        notify:FireClient(player, K("rarity.clear_bonus", { rarity = K("rarity." .. case.Rarity.Id), amount = Format.money(bonus) }))
    end
    return { ok = true, xp = Config.Progression.LegalCarXp, bonus = bonus }
end

local function onTicket(player, plateArg, violationId)
    if throttled(player, "Ticket") then
        return { ok = false, reason = K("reason.wait") }
    end
    local case = getCase(plateArg)
    if not case then
        return { ok = false, reason = K("reason.no_vehicle") }
    end
    if case.Ticketed then
        return { ok = false, reason = K("reason.already_ticketed") }
    end
    if type(violationId) ~= "string" or not violationsById[violationId] then
        return { ok = false, reason = K("reason.pick_violation") }
    end
    if case.Cleared[player.UserId] then
        return { ok = false, reason = K("reason.already_cleared") }
    end
    if case.Failed[player.UserId] then
        return { ok = false, reason = K("reason.already_rejected") }
    end
    if distanceTo(player, case) > StatService.get(player, "ActionDistance") then
        return { ok = false, reason = K("reason.too_far") }
    end
    local photos = case.Photos[player.UserId] or 0
    local requiredPhotos = StatService.get(player, "RequiredPhotos")
    if photos < requiredPhotos then
        return {
            ok = false,
            reason = K("reason.photos_missing", { n = photos, max = requiredPhotos }),
        }
    end
    case.LastTouch = os.clock()

    local violation = case.Violation
    if not violation then
        -- Legally parked: the owner complains and wins.
        case.Failed[player.UserId] = true
        GameEvents.fire("TicketRejected", player, case.Plate, "legal")
        local penalty = chargePenalty(player, V.ComplaintPenalty * (if case.Vip then Config.Vip.PenaltyMultiplier else 1))
        notify:FireClient(player, K("notify.unfounded", { amount = Format.money(penalty) }))
        return {
            ok = false,
            reason = K("reason.was_legal"),
            penalty = penalty,
        }
    end
    if violation.Id ~= violationId then
        case.Failed[player.UserId] = true
        GameEvents.fire("TicketRejected", player, case.Plate, "reason")
        local penalty = chargePenalty(player, V.WrongReasonPenalty * (if case.Vip then Config.Vip.PenaltyMultiplier else 1))
        return {
            ok = false,
            reason = K("reason.wrong_violation", { amount = Format.money(penalty) }),
            penalty = penalty,
        }
    end

    case.Ticketed = true
    case.Prompt.Enabled = false
    case.Car:SetAttribute("Ticketed", true)
    showRarityTag(case)

    -- a driver who ran back and was beaten to it pays extra (DriverService)
    local driverFactor = DriverService.rewardFactor(player, case)
    local comboBonus = comboFactor(player)
    local multiplier = EventService.rewardMultiplier(player, case.AreaId) * rewardBonus(case) * driverFactor * comboBonus
    local reward = math.floor(violation.Reward * StatService.get(player, "TicketReward") * multiplier + 0.5)
    notify:FireClient(
        player,
        if case.Rarity and case.Rarity.Index > 1
            then Locale.format("{rarity}  \u{b7}  {name}  +{amount}", { rarity = K("rarity." .. case.Rarity.Id), name = K("violation." .. violation.Id), amount = Format.money(reward) })
            else Locale.format("{name}  +{amount}", { name = K("violation." .. violation.Id), amount = Format.money(reward) })
    )

    addTicketSlip(case)
    if not offerExtras(case, player, violation) then
        despawn(case, 4)
    end

    -- Economy pays, the company books it (and numbers the slip), the shift counts it.
    local event = {
        Player = player,
        Plate = case.Plate,
        Violation = violation,
        Reward = reward,
        Photos = photos,
        AreaId = case.AreaId,
        Location = case.Record.Location,
        Payment = case.Record.PaymentText,
        Permit = case.Record.PermitText,
        ObservedAt = case.Record.ObservedAt,
        XpMultiplier = (if case.Vip then Config.Vip.XpMultiplier else 1) * (if case.Rarity then case.Rarity.Xp else 1),
        Rarity = if case.Rarity then case.Rarity.Index else 1, -- Shared/Rarity tier index (TaskService)
        TicketNo = nil,
    }
    GameEvents.fire("TicketIssued", event)
    local ticketNo = event.TicketNo
    if not ticketNo then
        ticketCounter += 1
        ticketNo = string.format("PV-%05d", ticketCounter)
    end
    local caught = driverFactor > 1
    if caught then
        DriverService.caught(player)
    end
    -- the driver may turn up with an excuse about the clue that was wrong
    local clue = CLUE_OF[violation.Id]
    local excuse = DriverService.afterTicket(player, case, reward, clue and {
        Clue = clue,
        Icon = CLUE_ICON[clue],
        Title = K("clue.title." .. clue),
        Text = clueText(case, clue),
    })
    return {
        ok = true,
        TicketNo = ticketNo,
        Plate = case.Plate,
        ViolationName = K("violation." .. violation.Id),
        Location = case.Record.Location,
        Reward = reward,
        IssuedAt = os.time(),
        Caught = caught,
        Excuse = excuse,
        ComboBonus = if comboBonus > 1 then math.floor((comboBonus - 1) * 100 + 0.5) else nil, -- percent
    }
end

-- Simple inspection panel ---------------------------------------------------------------
-- InspectCar(plate) -> everything the warden needs, as short texts, plus 3-4 answers.
-- QuickDecide(plate, choice) -> photos are taken automatically, then ticket / clear.

-- Which clue shows each violation.
CLUE_OF = {
    Unpaid = "Payment", ExpiredMeter = "Payment",
    NoParking = "Sign", Hydrant = "Sign", WrongHours = "Sign",
    NoDisc = "Disc", DiscExpired = "Disc",
    WrongPermit = "Permit", DisabledBay = "Permit", LoadingZone = "Permit",
    Sidewalk = "Position", DoubleParked = "Position", OutsideLines = "Position",
}
-- Answers are always listed in the clue tiles' order (and "Parked legally" last), so a
-- violation keeps its place on screen from car to car instead of jumping around.
local CLUE_ORDER = { Sign = 1, Payment = 2, Disc = 3, Permit = 4, Position = 5 }
CLUE_ICON = { Sign = "\u{1F6A6}", Payment = "\u{1F4B3}", Disc = "\u{1F552}", Permit = "\u{1F3AB}", Position = "\u{1F697}" }
local TYPE_ORDER = {}
for index, violation in V.Types do
    TYPE_ORDER[violation.Id] = index
end

local function signText(spot)
    local zone = spot:GetAttribute("Zone") or "Paid"
    local hours = ParkingRules.hoursText(spot:GetAttribute("ActiveFrom"), spot:GetAttribute("ActiveTo"))
    local max = spot:GetAttribute("MaxMinutes")
    local maxText = if max then (if max % 60 == 0 then (max // 60) .. " h" else max .. " min") else ""
    return K("clue.sign." .. zone, { hours = hours, max = maxText })
end

-- What a clue tile says about a car (the same texts as the inspection panel's tiles).
clueText = function(case, clueId)
    local data = case.Data
    if clueId == "Sign" then
        return signText(case.Spot)
    elseif clueId == "Payment" then
        return case.Record.PaymentText
    elseif clueId == "Disc" then
        return if data.Disc then K("clue.disc.time", { time = ParkingRules.minuteText(data.Disc) }) else K("clue.disc.none")
    elseif clueId == "Permit" then
        return case.Record.PermitText
    end
    return K("clue.pose." .. (data.Pose or "Normal"))
end

local function inspectView(player, plateArg)
    if throttled(player, "Inspect") or inVehicle(player) then
        return nil
    end
    local case = getCase(plateArg)
    -- one decision per car: a car this warden already judged can't be opened again
    if not case or case.Ticketed or case.Cleared[player.UserId] or case.Failed[player.UserId] then
        return nil
    end
    -- opened from the car's own prompt: only at the car (not a list of every car's clues)
    if distanceTo(player, case) > math.max(V.PromptDistance, StatService.get(player, "ActionDistance")) + 10 then
        return nil
    end
    case.LastTouch = os.clock()
    local data = case.Data
    local level = playerLevel(player)
    local truth = case.Violation and case.Violation.Id
    local reason = truth and CLUE_OF[truth]
    -- Every car, every level and every rarity: the clue that is wrong is shown in red (and a
    -- legal car shows all green), so ticketing is about reading the car, not guessing.
    local hint = true
    local function tone(category)
        if reason == category then
            return "bad"
        end
        return if truth then "none" else "good"
    end
    local clues = {
        { Id = "Sign", Icon = "\u{1F6A6}", Title = K("clue.title.Sign"), Text = signText(case.Spot), Tone = tone("Sign") },
        { Id = "Payment", Icon = "\u{1F4B3}", Title = K("clue.title.Payment"), Text = case.Record.PaymentText, Tone = tone("Payment") },
        { Id = "Disc", Icon = "\u{1F552}", Title = K("clue.title.Disc"),
            Text = if data.Disc then K("clue.disc.time", { time = ParkingRules.minuteText(data.Disc) }) else K("clue.disc.none"), Tone = tone("Disc") },
        { Id = "Permit", Icon = "\u{1F3AB}", Title = K("clue.title.Permit"), Text = case.Record.PermitText, Tone = tone("Permit") },
        { Id = "Position", Icon = "\u{1F697}", Title = K("clue.title.Position"), Text = K("clue.pose." .. (data.Pose or "Normal")), Tone = tone("Position") },
    }
    -- answers: the truth (or "OK"), two believable wrong ones, and "OK"
    local unlocked = {}
    for _, violation in V.Types do
        if violation.UnlockLevel <= level then
            table.insert(unlocked, violation)
        end
    end
    local choices = {}
    local used = {}
    local function add(id)
        if not used[id] then
            used[id] = true
            table.insert(choices, id)
        end
    end
    if truth then
        add(truth)
    end
    add("Legal")
    -- prefer wrong answers from other clue categories
    local shuffled = table.clone(unlocked)
    for i = #shuffled, 2, -1 do
        local j = random:NextInteger(1, i)
        shuffled[i], shuffled[j] = shuffled[j], shuffled[i]
    end
    for _, violation in shuffled do
        if #choices >= 4 then
            break
        end
        if CLUE_OF[violation.Id] ~= reason then
            add(violation.Id)
        end
    end
    for _, violation in shuffled do
        if #choices >= 4 then
            break
        end
        add(violation.Id)
    end
    table.sort(choices, function(a, b)
        if a == "Legal" or b == "Legal" then
            return b == "Legal" and a ~= "Legal"
        end
        local ca, cb = CLUE_ORDER[CLUE_OF[a]] or 9, CLUE_ORDER[CLUE_OF[b]] or 9
        if ca ~= cb then
            return ca < cb
        end
        return (TYPE_ORDER[a] or 99) < (TYPE_ORDER[b] or 99)
    end)
    local answers = {}
    for _, id in choices do
        if id == "Legal" then
            table.insert(answers, { Id = "Legal", Name = K("inspect.legal"), Desc = K("inspect.legal_desc"), Icon = "\u{2705}" })
        else
            local violation = violationsById[id]
            table.insert(answers, { Id = id, Clue = CLUE_OF[id], Icon = CLUE_ICON[CLUE_OF[id]], Name = K("violation." .. id), Desc = K("violation." .. id .. ".desc"),
                Reward = math.floor(violation.Reward * StatService.get(player, "TicketReward") * EventService.rewardMultiplier(player, case.AreaId) * rewardBonus(case) + 0.5) })
        end
    end
    return {
        Plate = case.Plate,
        Make = case.Record.Make,
        Color = case.Record.Color,
        Area = case.Record.Location,
        Time = case.Record.ObservedAt,
        Vip = case.Vip,
        Rarity = if case.Rarity and case.Rarity.Index > 1 then case.Rarity.Id else nil,
        Clues = clues,
        Answers = answers,
        Hint = hint,
        Driver = DriverService.onInspect(player, case), -- a driver running back? (DriverService)
    }
end

local function quickDecide(player, plateArg, choice)
    if throttled(player, "Decide") then
        return { ok = false, reason = K("reason.wait") }
    end
    if inVehicle(player) then
        return { ok = false, reason = K("reason.in_vehicle") }
    end
    local case = getCase(plateArg)
    if not case then
        return { ok = false, reason = K("reason.no_vehicle") }
    end
    if type(choice) ~= "string" then
        return { ok = false, reason = K("reason.invalid") }
    end
    -- already decided (double click, or the panel opened again): nothing to pay or score
    if case.Ticketed or case.Cleared[player.UserId] or case.Failed[player.UserId] then
        return { ok = false, Handled = true, reason = K("reason.already_handled") }
    end
    -- the driver ran back and got there first: the car drives off, nothing to pay or score
    if DriverService.escaped(player, case) then
        case.Failed[player.UserId] = true
        DriverService.driveOff(case)
        combo[player] = 0
        return { ok = false, Escaped = true, Correct = false, reason = K("driver.escaped") }
    end
    -- the photos are taken for the warden
    case.Photos[player.UserId] = StatService.get(player, "RequiredPhotos")
    -- QuickDecide has its own limit above; only free the two windows it calls through,
    -- so spamming it cannot reset the limits of the other phone remotes.
    local windows = callWindows[player]
    if windows then
        windows.Clear = nil
        windows.Ticket = nil
    end
    local result
    if choice == "Legal" then
        result = onClear(player, plateArg)
    else
        result = onTicket(player, plateArg, choice)
    end
    -- tell what it really was, so the player learns
    local truth = case.Violation and case.Violation.Id
    result.Truth = truth or "Legal"
    result.TruthName = if truth then K("violation." .. truth) else K("inspect.legal")
    result.TruthDesc = if truth then K("violation." .. truth .. ".desc") else K("inspect.legal_desc")
    result.Correct = (truth == nil and choice == "Legal") or (truth ~= nil and truth == choice)
    combo[player] = if result.Correct then (combo[player] or 0) + 1 else 0
    -- the rarity reveal is the prize for a right decision: a wrong one learns nothing about it
    if result.Correct then
        local tier = case.Rarity or Rarity.Basic
        result.RarityId = tier.Id
        result.RarityIndex = tier.Index
        result.RarityChance = tier.Chance
        result.RarityReward = tier.Reward
    end
    if case.Car then
        case.Car:SetAttribute("Handled", true)
    end
    -- a judged car drives off right away (ticketed ones wait for extras in onTicket)
    if not case.Ticketed and (case.Cleared[player.UserId] or case.Failed[player.UserId]) then
        despawn(case, V.DecidedDespawnSeconds or 2)
    end
    return result
end

function ViolationService.start()
    violationsFolder = Instance.new("Folder")
    violationsFolder.Name = "Violations"
    violationsFolder.Parent = Workspace

    Remotes.getFunction("PhoneScan").OnServerInvoke = onScan
    Remotes.getFunction("PhoneLookup").OnServerInvoke = onLookup
    Remotes.getFunction("PhonePhoto").OnServerInvoke = onPhoto
    Remotes.getFunction("PhoneClear").OnServerInvoke = onClear
    Remotes.getFunction("PhoneTicket").OnServerInvoke = onTicket
    Remotes.getFunction("InspectCar").OnServerInvoke = inspectView
    Remotes.getFunction("QuickDecide").OnServerInvoke = quickDecide
    Players.PlayerRemoving:Connect(function(player)
        callWindows[player] = nil
        combo[player] = nil
    end)

    if #carModels == 0 then
        warn("[ViolationService] no car models found in ServerStorage.CityKit")
    end

    task.spawn(function()
        while true do
            task.wait(V.SpawnIntervalSeconds)
            local ok, err = pcall(spawnTick)
            if not ok then
                warn("[ViolationService] spawn failed: " .. tostring(err))
            end
        end
    end)

    task.spawn(function()
        while true do
            task.wait(3)
            pcall(cleanupTick)
        end
    end)
    -- Hazard lights blink on the clients (HazardLightController, tag HAZARD_TAG).
end

return ViolationService
