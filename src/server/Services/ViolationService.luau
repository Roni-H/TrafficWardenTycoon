--!nonstrict
--[[
    ViolationService - the core gameplay loop.

    Parked cars appear at "violation spots". Most are parked illegally, but some are
    parked legally (valid payment or permit), so the warden has to check every car with
    the work phone before writing a ticket.

    Phone flow (the client only ASKS - everything is validated here):
      "Tarkasta" prompt at a car -> PhoneOpenCase opens that car in the phone
      PhoneScan / PhoneLookup    -> vehicle record (plate, payment, permit, location)
      PhonePhoto                 -> evidence photo, warden must stand near the car
      PhoneTicket                -> needs RequiredPhotos (stat) photos and the
                                    correct violation; a legal car costs ComplaintPenalty

    Map makers: tag any Part with the CollectionService tag "ViolationSpot" (see
    Config.Violations.SpotTag). The car appears on top of that Part, facing along its
    front/back (Z) axis. With no tagged parts, a ring of fallback spots is used so the
    loop works on an empty baseplate.

    Cars are placeholder models built from Parts - replace buildCar() with a real model
    from ReplicatedStorage.Assets when the art exists.
]]

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Remotes = require(Shared.Remotes)

local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)

local ViolationService = {}

local PHONE = Config.Phone
local PLATE_LETTERS = "ABCDEFGHIJKLMNOPRSTUVXYZ"
local CALLS_PER_SECOND = 8 -- per phone remote, per player (the UI can fire a few at once)

local random = Random.new()
local notify = Remotes.get("Notify")
local openCase = Remotes.get("PhoneOpenCase")

local violationsFolder
local occupied = {} -- [spotKey] = true
local activeCount = 0
local cases = {} -- [plate] = case (see spawnViolation)
local ticketCounter = 0
local callWindows = {} -- [player] = { [remoteName] = { Start = os.clock(), Count = n } }

local violationsById = {}
for _, violation in Config.Violations.Types do
    violationsById[violation.Id] = violation
end

-- Fallback spots: a ring around the origin, standing on a baseplate at Y = 0.
local fallbackSpots = {}
for i = 1, Config.Violations.FallbackSpotCount do
    local angle = (i / Config.Violations.FallbackSpotCount) * math.pi * 2
    local radius = Config.Violations.FallbackSpotRadius
    table.insert(fallbackSpots, {
        Key = "fallback" .. i,
        CFrame = CFrame.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
            * CFrame.Angles(0, -angle, 0),
    })
end

local function collectSpots()
    local spots = {}
    for _, instance in CollectionService:GetTagged(Config.Violations.SpotTag) do
        if instance:IsA("BasePart") then
            table.insert(spots, {
                Key = instance,
                CFrame = instance.CFrame * CFrame.new(0, instance.Size.Y / 2, 0),
            })
        end
    end
    if #spots == 0 then
        return fallbackSpots
    end
    return spots
end

local function pickViolationType()
    local types = Config.Violations.Types
    local total = 0
    for _, violation in types do
        total += violation.Weight
    end
    local roll = random:NextNumber(0, total)
    for _, violation in types do
        roll -= violation.Weight
        if roll <= 0 then
            return violation
        end
    end
    return types[1]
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

local function addPart(model, name, size, cframe, color, shape)
    local part = Instance.new("Part")
    part.Name = name
    part.Size = size
    part.CFrame = cframe
    part.Color = color
    part.Material = Enum.Material.SmoothPlastic
    part.TopSurface = Enum.SurfaceType.Smooth
    part.BottomSurface = Enum.SurfaceType.Smooth
    part.Anchored = true
    if shape then
        part.Shape = shape
    end
    part.Parent = model
    return part
end

-- Placeholder car. `groundCFrame` is the point on the ground where the car sits.
local function buildCar(groundCFrame, color)
    local car = Instance.new("Model")
    car.Name = "ParkedCar"

    local body = addPart(car, "Body", Vector3.new(6, 2, 12), groundCFrame * CFrame.new(0, 2, 0), color)
    addPart(
        car,
        "Cabin",
        Vector3.new(5.2, 1.6, 6),
        groundCFrame * CFrame.new(0, 3.8, 0.5),
        color:Lerp(Color3.new(0, 0, 0), 0.25)
    )

    local wheelColor = Color3.fromRGB(30, 30, 30)
    for _, x in { -3, 3 } do
        for _, z in { -4, 4 } do
            local wheel = addPart(
                car,
                "Wheel",
                Vector3.new(0.8, 2.2, 2.2),
                groundCFrame * CFrame.new(x, 1.1, z),
                wheelColor,
                Enum.PartType.Cylinder
            )
            wheel.CanCollide = false
        end
    end

    car.PrimaryPart = body
    return car, body
end

-- Finnish-style licence plate on one end of the car, readable in the world.
local function addPlate(car, body, plate, zOffset, face)
    local part = addPart(
        car,
        "Plate",
        Vector3.new(2.6, 0.7, 0.1),
        body.CFrame * CFrame.new(0, -0.1, zOffset),
        Color3.new(1, 1, 1)
    )
    part.CanCollide = false

    local gui = Instance.new("SurfaceGui")
    gui.Face = face
    gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
    gui.PixelsPerStud = 100
    gui.LightInfluence = 0.3
    gui.Parent = part

    local strip = Instance.new("Frame")
    strip.BackgroundColor3 = Color3.fromRGB(0, 51, 153)
    strip.BorderSizePixel = 0
    strip.Size = UDim2.new(0.13, 0, 1, 0)
    strip.Parent = gui

    local country = Instance.new("TextLabel")
    country.BackgroundTransparency = 1
    country.Size = UDim2.new(1, 0, 0.4, 0)
    country.Position = UDim2.fromScale(0, 0.55)
    country.Font = Enum.Font.GothamBold
    country.Text = "FIN"
    country.TextScaled = true
    country.TextColor3 = Color3.new(1, 1, 1)
    country.Parent = strip

    local label = Instance.new("TextLabel")
    label.BackgroundTransparency = 1
    label.Position = UDim2.fromScale(0.15, 0.05)
    label.Size = UDim2.fromScale(0.83, 0.9)
    label.Font = Enum.Font.GothamBlack
    label.Text = plate
    label.TextScaled = true
    label.TextColor3 = Color3.new(0, 0, 0)
    label.Parent = gui
end

local function addTicketSlip(car, body)
    local slip = addPart(
        car,
        "TicketSlip",
        Vector3.new(1.4, 0.1, 1.8),
        body.CFrame * CFrame.new(0, 1.06, -3),
        Color3.fromRGB(255, 221, 51)
    )
    slip.CanCollide = false
end

local function paymentText(status, minutes)
    if status == "Valid" then
        return string.format("Voimassa, %d min j\u{e4}ljell\u{e4}", minutes)
    elseif status == "Expired" then
        return string.format("P\u{e4}\u{e4}ttyi %d min sitten", minutes)
    end
    return "Ei maksutapahtumaa"
end

local PERMIT_TEXT = {
    None = "Ei voimassa olevaa lupaa",
    Resident = "Asukaspys\u{e4}k\u{f6}intitunnus voimassa",
    Disabled = "Invapys\u{e4}k\u{f6}intilupa voimassa",
}

local function spawnViolation()
    local free = {}
    for _, spot in collectSpots() do
        if not occupied[spot.Key] then
            table.insert(free, spot)
        end
    end
    if #free == 0 then
        return
    end

    local spot = free[random:NextInteger(1, #free)]

    -- `violation` stays nil for a legally parked car.
    local violation, profile
    if random:NextNumber() < Config.Violations.LegalCarChance then
        local profiles = Config.Violations.LegalProfiles
        profile = profiles[random:NextInteger(1, #profiles)]
    else
        violation = pickViolationType()
        profile = violation
    end

    local colors = Config.Violations.CarColors
    local colorIndex = random:NextInteger(1, #colors)
    local car, body = buildCar(spot.CFrame, colors[colorIndex])
    local plate = makePlate()
    car.Name = "ParkedCar_" .. plate
    -- Always streamed to every client, so the phone's map and camera see far-away cars.
    car.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
    -- Only the plate is public. Whether the car is legal stays on the server.
    car:SetAttribute("Plate", plate)
    addPlate(car, body, plate, -6.06, Enum.NormalId.Front)
    addPlate(car, body, plate, 6.06, Enum.NormalId.Back)

    local minutes = if profile.Payment == "Valid" then random:NextInteger(5, 90) else random:NextInteger(3, 45)
    local case = {
        Plate = plate,
        Car = car,
        Body = body,
        Violation = violation,
        Ticketed = false,
        Photos = {}, -- [userId] = count
        Cleared = {}, -- [userId] = true after the player correctly marked it as legal
        Failed = {}, -- [userId] = true after a rejected ticket (no brute-forcing reasons)
        Record = {
            Plate = plate,
            Make = PHONE.Makes[random:NextInteger(1, #PHONE.Makes)],
            Year = random:NextInteger(2006, 2025),
            Color = Config.Violations.CarColorNames[colorIndex] or "-",
            Location = profile.Location,
            PaymentStatus = profile.Payment,
            PaymentText = paymentText(profile.Payment, minutes),
            PermitStatus = profile.Permit,
            PermitText = PERMIT_TEXT[profile.Permit] or PERMIT_TEXT.None,
            PreviousInspections = random:NextInteger(0, 4),
        },
    }

    local prompt = Instance.new("ProximityPrompt")
    prompt.ActionText = "Tarkasta"
    prompt.ObjectText = plate
    prompt.HoldDuration = 0
    prompt.MaxActivationDistance = Config.Violations.PromptDistance
    prompt.RequiresLineOfSight = false
    prompt.Parent = body
    case.Prompt = prompt

    prompt.Triggered:Connect(function(player)
        if not case.Ticketed then
            openCase:FireClient(player, plate)
        end
    end)

    cases[plate] = case
    occupied[spot.Key] = true
    activeCount += 1
    car.Destroying:Once(function()
        cases[plate] = nil
        occupied[spot.Key] = nil
        activeCount -= 1
    end)

    car.Parent = violationsFolder
    Debris:AddItem(car, Config.Violations.ExpireSeconds)
end

-- Phone ---------------------------------------------------------------------------------

local function distanceTo(player, case)
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root or not case.Body.Parent then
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
    return plate and cases[plate]
end

local function onScan(player)
    if throttled(player, "Scan") then
        return nil
    end
    local best, bestDistance = nil, StatService.get(player, "ScanDistance")
    for _, case in cases do
        local finished = case.Ticketed or case.Cleared[player.UserId] or case.Failed[player.UserId]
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
    GameEvents.fire("CarInspected", player, case.Plate)
    return recordFor(player, case)
end

local function onPhoto(player, plateArg)
    if throttled(player, "Photo") then
        return { ok = false, reason = "Odota hetki" }
    end
    local case = getCase(plateArg)
    if not case then
        return { ok = false, reason = "Ajoneuvoa ei l\u{f6}ytynyt" }
    end
    if case.Ticketed then
        return { ok = false, reason = "Ajoneuvo on jo sakotettu" }
    end
    if distanceTo(player, case) > StatService.get(player, "ActionDistance") then
        return { ok = false, reason = "Liian kaukana ajoneuvosta" }
    end
    local count = math.min((case.Photos[player.UserId] or 0) + 1, StatService.get(player, "RequiredPhotos"))
    case.Photos[player.UserId] = count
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

-- "Kunnossa": the warden says the car is parked legally. One try per car.
local function onClear(player, plateArg)
    if throttled(player, "Clear") then
        return { ok = false, reason = "Odota hetki" }
    end
    local case = getCase(plateArg)
    if not case then
        return { ok = false, reason = "Ajoneuvoa ei löytynyt" }
    end
    if case.Ticketed or case.Failed[player.UserId] or case.Cleared[player.UserId] then
        return { ok = false, reason = "Ajoneuvo on jo käsitelty" }
    end
    if distanceTo(player, case) > StatService.get(player, "ActionDistance") then
        return { ok = false, reason = "Liian kaukana ajoneuvosta" }
    end
    if case.Violation then
        case.Failed[player.UserId] = true
        GameEvents.fire("TicketRejected", player, case.Plate, "cleared")
        return { ok = false, wrong = true, reason = "Auto oli väärin pysäköity - rikkomus jäi huomaamatta" }
    end
    case.Cleared[player.UserId] = true
    GameEvents.fire("LegalCarCleared", player, case.Plate)
    return { ok = true, xp = Config.Progression.LegalCarXp }
end

local function onTicket(player, plateArg, violationId)
    if throttled(player, "Ticket") then
        return { ok = false, reason = "Odota hetki" }
    end
    local case = getCase(plateArg)
    if not case then
        return { ok = false, reason = "Ajoneuvoa ei l\u{f6}ytynyt" }
    end
    if case.Ticketed then
        return { ok = false, reason = "Ajoneuvo on jo sakotettu" }
    end
    if type(violationId) ~= "string" or not violationsById[violationId] then
        return { ok = false, reason = "Valitse rikkomus" }
    end
    if case.Cleared[player.UserId] then
        return { ok = false, reason = "Olet jo merkinnyt auton kuntoon" }
    end
    if case.Failed[player.UserId] then
        return { ok = false, reason = "Olet jo tehnyt t\u{e4}st\u{e4} ajoneuvosta hyl\u{e4}tyn sakon" }
    end
    if distanceTo(player, case) > StatService.get(player, "ActionDistance") then
        return { ok = false, reason = "Liian kaukana ajoneuvosta" }
    end
    local photos = case.Photos[player.UserId] or 0
    local requiredPhotos = StatService.get(player, "RequiredPhotos")
    if photos < requiredPhotos then
        return {
            ok = false,
            reason = string.format("Dokumentointi puuttuu (%d / %d kuvaa)", photos, requiredPhotos),
        }
    end

    local violation = case.Violation
    if not violation then
        -- Legally parked: the owner complains and wins.
        case.Failed[player.UserId] = true
        GameEvents.fire("TicketRejected", player, case.Plate, "legal")
        local penalty = chargePenalty(player, Config.Violations.ComplaintPenalty)
        notify:FireClient(player, string.format("Aiheeton sakko!  -%s", Format.money(penalty)))
        return {
            ok = false,
            reason = "Ajoneuvolla oli voimassa oleva maksu tai lupa. Sakko peruttiin.",
            penalty = penalty,
        }
    end
    if violation.Id ~= violationId then
        case.Failed[player.UserId] = true
        GameEvents.fire("TicketRejected", player, case.Plate, "reason")
        local penalty = chargePenalty(player, Config.Violations.WrongReasonPenalty)
        return {
            ok = false,
            reason = string.format("Väärä rikkomusperuste - sakko hylättiin (-%s)", Format.money(penalty)),
            penalty = penalty,
        }
    end

    case.Ticketed = true
    case.Prompt.Enabled = false
    case.Car:SetAttribute("Ticketed", true)

    local reward = math.floor(violation.Reward * StatService.get(player, "TicketReward") + 0.5)
    notify:FireClient(player, string.format("%s  +%s", violation.PhoneName, Format.money(reward)))

    addTicketSlip(case.Car, case.Body)
    Debris:AddItem(case.Car, 3)

    -- Economy pays, the company books it (and numbers the slip), the shift counts it.
    local event = {
        Player = player,
        Plate = case.Plate,
        Violation = violation,
        Reward = reward,
        Photos = photos,
        Location = case.Record.Location,
        Payment = case.Record.PaymentText,
        Permit = case.Record.PermitText,
        TicketNo = nil,
    }
    GameEvents.fire("TicketIssued", event)
    local ticketNo = event.TicketNo
    if not ticketNo then
        ticketCounter += 1
        ticketNo = string.format("PV-%05d", ticketCounter)
    end
    return {
        ok = true,
        TicketNo = ticketNo,
        Plate = case.Plate,
        ViolationName = violation.PhoneName,
        Location = case.Record.Location,
        Reward = reward,
        IssuedAt = os.time(),
    }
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
    Players.PlayerRemoving:Connect(function(player)
        callWindows[player] = nil
    end)

    for _ = 1, Config.Violations.InitialCount do
        spawnViolation()
    end

    task.spawn(function()
        while true do
            task.wait(Config.Violations.SpawnIntervalSeconds)
            if activeCount < Config.Violations.MaxActive and #Players:GetPlayers() > 0 then
                spawnViolation()
            end
        end
    end)
end

return ViolationService
