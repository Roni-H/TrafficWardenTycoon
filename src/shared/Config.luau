--!strict
--[[
    Central game configuration.

    Tweak numbers here instead of hard-coding them inside services, so balancing
    never requires touching game logic. Safe to require from server and client.
]]

local Config = {
    GameName = "Traffic Warden Tycoon",

    Data = {
        StoreName = "PlayerData_v1",
        Version = 2,
        LoadRetries = 3,
        LockTimeoutSeconds = 180, -- keep well above AutosaveSeconds
        LockRetries = 8,
        LockRetrySeconds = 5,
        AutosaveSeconds = 60,
    },

    -- Base values of everything StatService combines.
    Stats = {
        WalkSpeed = 16,
        TicketReward = 1, -- multiplier
        XpGain = 1, -- multiplier
        ScanDistance = 25, -- ANPR scan reaches the nearest car within this many studs
        ActionDistance = 20, -- photos and tickets need the warden this close to the car
        RequiredPhotos = 3, -- evidence photos needed before a ticket can be written
        EmployeeOutput = 1, -- multiplier on employees' tickets per hour
        EmployeeSlots = 0, -- workstations placed in the office
        VehicleSlots = 0, -- garage bays placed in the office
        PenaltyFactor = 1, -- multiplier on the warden's own penalties and court fees
    },

    HQ = {
        ActionRange = 130, -- how far from the lot's centre building actions work
        SpawnPosition = Vector3.new(1245, 284.4, -1508.5), -- pavement in front of the lot
    },

    Progression = {
        MaxLevel = 50,
        XpBase = 40, -- XP to the next level = XpBase + XpPerLevel * level
        XpPerLevel = 15,
        LegalCarXp = 5, -- correctly marking a legal car as fine
        EmployeeTicketXp = 4,
        -- Most workstations / garage bays the office may have at a level.
        Capacity = {
            Employees = {
                { Level = 6, Count = 1 },
                { Level = 10, Count = 3 },
                { Level = 20, Count = 5 },
                { Level = 30, Count = 8 },
                { Level = 40, Count = 10 },
                { Level = 50, Count = 12 },
            },
            Vehicles = {
                { Level = 19, Count = 1 },
                { Level = 20, Count = 3 },
                { Level = 30, Count = 5 },
                { Level = 40, Count = 8 },
                { Level = 50, Count = 12 },
            },
        },
    },

    Economy = {
        StartingMoney = 0,
    },

    Violations = {
        -- Parts with this CollectionService tag mark where illegally parked cars may appear.
        -- If the map has none, a ring of fallback spots around the origin is used.
        SpotTag = "ViolationSpot",
        FallbackSpotCount = 8,
        FallbackSpotRadius = 45,

        InitialCount = 3,
        MaxActive = 8,
        SpawnIntervalSeconds = 5,
        ExpireSeconds = 150, -- an un-ticketed car drives off after this long (phone flow takes ~30-60 s)
        TicketHoldSeconds = 1.5,
        PromptDistance = 12,

        -- Same order as CarColors: the name the work phone shows for each colour.
        CarColors = {
            Color3.fromRGB(196, 40, 28),
            Color3.fromRGB(13, 105, 172),
            Color3.fromRGB(75, 151, 75),
            Color3.fromRGB(245, 205, 48),
            Color3.fromRGB(105, 102, 92),
            Color3.fromRGB(218, 133, 65),
            Color3.fromRGB(163, 162, 165),
        },
        CarColorNames = { "Punainen", "Sininen", "Vihreä", "Keltainen", "Harmaa", "Oranssi", "Hopea" },

        -- Chance that a spawned car is parked LEGALLY (valid payment or permit). The warden
        -- has to check it with the phone - ticketing a legal car costs ComplaintPenalty.
        LegalCarChance = 0.25,
        ComplaintPenalty = 15,
        WrongReasonPenalty = 10, -- right car, wrong violation

        -- Weight = relative spawn chance. Reward = base money per ticket.
        -- PhoneName = reason shown in the phone's ticket app. Location / Payment / Permit =
        -- what the vehicle lookup shows, i.e. the clues the warden uses to pick the reason.
        -- Payment: "Valid" | "Expired" | "None".  Permit: "Resident" | "Disabled" | "None".
        Types = {
            { Id = "ExpiredMeter", DisplayName = "Expired meter", PhoneName = "Pysäköintiajan ylitys", Location = "Maksullinen pysäköintipaikka", Payment = "Expired", Permit = "None", Reward = 25, Weight = 40, Xp = 20 },
            { Id = "Unpaid", DisplayName = "No payment", PhoneName = "Pysäköinti ilman maksua", Location = "Maksullinen pysäköintipaikka", Payment = "None", Permit = "None", Reward = 30, Weight = 25, Xp = 20 },
            { Id = "NoParking", DisplayName = "No parking zone", PhoneName = "Pysäköinti kielletty", Location = "Pysäköintikieltoalue", Payment = "None", Permit = "None", Reward = 40, Weight = 25, Xp = 22 },
            { Id = "Sidewalk", DisplayName = "Parked on sidewalk", PhoneName = "Pysäköinti jalkakäytävällä", Location = "Jalkakäytävä", Payment = "None", Permit = "None", Reward = 45, Weight = 15, Xp = 25 },
            { Id = "DoubleParked", DisplayName = "Double parked", PhoneName = "Rinnakkaispysäköinti", Location = "Ajorata, toisen auton vieressä", Payment = "None", Permit = "None", Reward = 60, Weight = 12, Xp = 28 },
            { Id = "Hydrant", DisplayName = "Blocking a hydrant", PhoneName = "Paloposti tukittu", Location = "Alle 5 m palopostista", Payment = "None", Permit = "None", Reward = 90, Weight = 6, Xp = 35 },
            { Id = "DisabledBay", DisplayName = "Disabled bay", PhoneName = "Invapaikka ilman lupaa", Location = "Invapysäköintipaikka", Payment = "None", Permit = "None", Reward = 150, Weight = 2, Xp = 45 },
        },

        -- Legally parked cars: picked at random when a car rolls LegalCarChance.
        LegalProfiles = {
            { Location = "Maksullinen pysäköintipaikka", Payment = "Valid", Permit = "None" },
            { Location = "Asukaspysäköintialue", Payment = "None", Permit = "Resident" },
            { Location = "Invapysäköintipaikka", Payment = "None", Permit = "Disabled" },
        },
    },

    -- The warden's work phone (PhoneController on the client, phone remotes in ViolationService).
    Phone = {
        ToggleKey = Enum.KeyCode.P,
        ZoneName = "CITY CENTER",
        PhotoTargets = { "Ajoneuvo", "Rekisterikilpi", "Liikennemerkki / ympäristö" },
        DailyGoal = 10, -- tickets per shift shown in the Vuoro app
        -- Fictional makes so no real brand names end up in the game.
        Makes = { "Volta Sedan", "Kaleva Combi", "Nordic Hatch", "Aurora EV", "Saimaa Van", "Polar GT", "Lumi Compact", "Tunturi SUV" },
    },

    -- The player's parking company, run from the office computer (CompanyService /
    -- ComputerController). Money is the player's normal Money = the company balance.
    -- A company day lasts DayLengthMinutes of real time; one company hour (= one tick of
    -- salaries, tickets and wear) is DayLengthMinutes * 60 / 24 seconds.
    Company = {
        DefaultName = "Parking Company",
        ComputerTag = "CompanyComputer", -- tag a Part (the monitor screen) to make it a computer
        UseDistance = 14,
        DayLengthMinutes = 12,
        StartReputation = 50, -- 0-100, scales ticket income (50 = x1.0)
        CandidateCount = 4,
        MaxTickets = 150,
        MaxComplaints = 30,
        MaxTransactions = 40,

        BaseTicketsPerHour = 0.6, -- per employee on shift, before level / vehicle / area
        BaseErrorChance = 0.14, -- chance an employee's ticket is wrong
        ComplaintChance = 0.02, -- per company hour, for a correct ticket
        ComplaintWindowHours = 6, -- complaints only come in this many hours after the ticket
        InvalidComplaintChance = 0.35, -- per company hour, for a wrong ticket
        PaidChance = 0.15, -- per company hour, an open ticket gets paid
        CourtFee = 25, -- extra cost when a rejected complaint about a wrong ticket wins in court
        CourtDelaySeconds = 90,
        SupervisorAccuracy = 0.75,

        VehicleWearPerHour = 3, -- condition points lost per hour of use
        ServiceCostPerPoint = 4,
        SellBackRate = 0.4,
        LowConditionWarning = 30,

        Shifts = {
            { Id = "Aamu", Name = "Aamuvuoro", Start = 6, End = 14 },
            { Id = "Ilta", Name = "Iltavuoro", Start = 14, End = 22 },
            { Id = "Yo", Name = "Yövuoro", Start = 22, End = 6 },
        },
        Weekdays = { "Ma", "Ti", "Ke", "To", "Pe", "La", "Su" },

        -- Index = level. Salary is paid per company hour on shift.
        Levels = {
            { Name = "Harjoittelija", UnlockLevel = 6, Salary = 8, HireFee = 100, PromoteCost = 0, Productivity = 1 },
            { Name = "Valvoja", UnlockLevel = 14, Salary = 13, HireFee = 220, PromoteCost = 300, Productivity = 1.3 },
            { Name = "Kokenut valvoja", UnlockLevel = 18, Salary = 19, HireFee = 0, PromoteCost = 700, Productivity = 1.6 },
            { Name = "Esimies", UnlockLevel = 26, Salary = 27, HireFee = 0, PromoteCost = 1500, Productivity = 1.9 },
            { Name = "Päävalvoja", UnlockLevel = 41, Salary = 36, HireFee = 0, PromoteCost = 3000, Productivity = 2.3 },
        },
        SupervisorLevel = 4, -- Esimies and up can handle complaints (see Settings)

        Areas = {
            { Id = "CityCenter", UnlockLevel = 1, Name = "City Center", Difficulty = 1, UnlockCost = 0, Capacity = 3, IncomeMultiplier = 1, ParkingSpots = 40 },
            { Id = "Mall", UnlockLevel = 10, Name = "Kauppakeskus", Difficulty = 2, UnlockCost = 1500, Capacity = 3, IncomeMultiplier = 1.25, ParkingSpots = 120 },
            { Id = "Residential", UnlockLevel = 20, Name = "Asuinalue", Difficulty = 3, UnlockCost = 3500, Capacity = 4, IncomeMultiplier = 1.5, ParkingSpots = 80 },
            { Id = "Harbour", UnlockLevel = 30, Name = "Satama", Difficulty = 4, UnlockCost = 7000, Capacity = 4, IncomeMultiplier = 1.8, ParkingSpots = 60 },
            { Id = "Airport", UnlockLevel = 40, Name = "Lentokenttä", Difficulty = 5, UnlockCost = 14000, Capacity = 5, IncomeMultiplier = 2.3, ParkingSpots = 300 },
        },

        VehicleTypes = {
            { Id = "Compact", UnlockLevel = 19, Name = "Lumi Compact", Kind = "Henkilöauto", Cost = 600, Upkeep = 2, Bonus = 0.2 },
            { Id = "Sedan", UnlockLevel = 22, Name = "Volta Sedan", Kind = "Henkilöauto", Cost = 1100, Upkeep = 3, Bonus = 0.3 },
            { Id = "Van", UnlockLevel = 28, Name = "Saimaa Van", Kind = "Pakettiauto", Cost = 1800, Upkeep = 4, Bonus = 0.45 },
        },

        LogoIcons = { "🅿️", "🚗", "🛡️", "⭐", "🏙️", "🧾" },
        LogoColors = {
            Color3.fromRGB(52, 120, 246),
            Color3.fromRGB(46, 160, 90),
            Color3.fromRGB(214, 64, 64),
            Color3.fromRGB(240, 146, 60),
            Color3.fromRGB(142, 84, 200),
            Color3.fromRGB(40, 40, 46),
        },

        FirstNames = { "Aino", "Eetu", "Helmi", "Juho", "Kaisa", "Lauri", "Mikko", "Noora", "Oskari", "Pia", "Sami", "Tiina", "Ville", "Elina", "Antti", "Sanna" },
        LastNames = { "Korhonen", "Virtanen", "Mäkinen", "Nieminen", "Heinänen", "Laine", "Koskinen", "Järvinen", "Lehtonen", "Salminen", "Saarinen", "Rantanen" },
    },

    -- Player settings (phone Asetukset app). Saved in the player's data by SettingsService.
    -- Boolean settings take true/false; settings with Options take an integer 1..Options.
    PlayerSettings = {
        Wallpaper = { Default = 1, Options = 6 },
        PhoneSize = { Default = 2, Options = 3 }, -- pieni / normaali / suuri
        Sounds = { Default = true },
        Animations = { Default = true },
        Banners = { Default = true }, -- notification banners on the phone
        Minimap = { Default = true },
        MinimapZoom = { Default = 2, Options = 3 }, -- lähellä / normaali / kaukana
    },

    -- Short UI sound effects (Roblox's own GUI sounds, usable in any experience).
    Sounds = {
        Click = "rbxassetid://15675059323",
        Select = "rbxassetid://17208396156",
        Swipe = "rbxassetid://17208405682",
        Shutter = "rbxassetid://17208312548",
        Notify = "rbxassetid://17208361335",
        Success = "rbxassetid://17208380755",
        Error = "rbxassetid://17208353912",
        Send = "rbxassetid://17208399163",
    },

    -- Cost of tier T (0-based) = floor(BaseCost * CostGrowth ^ T). Tier T needs player level
    -- UnlockLevel + LevelStep * T. The effect is PerLevel of Kind ("Add" / "Bonus") on Stat.
    -- Every level 2-50 must open something: see Progression.unlocksAt.
    UpgradeOrder = { "Sneakers", "BetterPen", "Training", "Reach", "Radio", "Lawyer", "Anpr", "Camera" },
    Upgrades = {
        Sneakers = {
            DisplayName = "Lenkkarit", Icon = "\u{1F45F}", Description = "Kävelet nopeammin autolta toiselle.",
            Stat = "WalkSpeed", Kind = "Add", PerLevel = 2, Effect = "kävelynopeus",
            MaxLevel = 10, BaseCost = 50, CostGrowth = 1.5, UnlockLevel = 2, LevelStep = 4,
        },
        BetterPen = {
            DisplayName = "Parempi kynä", Icon = "\u{1F58A}\u{FE0F}", Description = "Enemmän rahaa jokaisesta omasta sakosta.",
            Stat = "TicketReward", Kind = "Bonus", PerLevel = 0.1, Effect = "palkkio",
            MaxLevel = 24, BaseCost = 100, CostGrowth = 1.45, UnlockLevel = 4, LevelStep = 2,
        },
        Training = {
            DisplayName = "Koulutus", Icon = "\u{1F393}", Description = "Saat enemmän kokemusta kaikesta työstä.",
            Stat = "XpGain", Kind = "Bonus", PerLevel = 0.05, Effect = "XP",
            MaxLevel = 15, BaseCost = 120, CostGrowth = 1.5, UnlockLevel = 3, LevelStep = 3,
        },
        Reach = {
            DisplayName = "Pitkä kantama", Icon = "\u{1F4CF}", Description = "Kuvaat ja sakotat kauempaa.",
            Stat = "ActionDistance", Kind = "Add", PerLevel = 2, Effect = "m etäisyys",
            MaxLevel = 6, BaseCost = 180, CostGrowth = 1.8, UnlockLevel = 5, LevelStep = 7,
        },
        Radio = {
            DisplayName = "Radiokeskus", Icon = "\u{1F4FB}", Description = "Työntekijät kirjoittavat enemmän sakkoja.",
            Stat = "EmployeeOutput", Kind = "Bonus", PerLevel = 0.05, Effect = "työteho",
            MaxLevel = 11, BaseCost = 300, CostGrowth = 1.55, UnlockLevel = 7, LevelStep = 4,
        },
        Lawyer = {
            DisplayName = "Lakimies", Icon = "\u{2696}\u{FE0F}", Description = "Pienemmät maksut virheistä ja oikeudesta.",
            Stat = "PenaltyFactor", Kind = "Bonus", PerLevel = -0.06, Effect = "virhemaksut",
            MaxLevel = 11, BaseCost = 250, CostGrowth = 1.5, UnlockLevel = 9, LevelStep = 4,
        },
        Anpr = {
            DisplayName = "ANPR-antenni", Icon = "\u{1F4E1}", Description = "Puhelin skannaa kilvet kauempaa.",
            Stat = "ScanDistance", Kind = "Add", PerLevel = 5, Effect = "m skannaus",
            MaxLevel = 8, BaseCost = 350, CostGrowth = 1.6, UnlockLevel = 11, LevelStep = 5,
        },
        Camera = {
            DisplayName = "Parempi kamera", Icon = "\u{1F4F7}", Description = "Sakkoon riittää vähemmän todistekuvia.",
            Stat = "RequiredPhotos", Kind = "Add", PerLevel = -1, Effect = "kuvaa per sakko",
            MaxLevel = 2, BaseCost = 900, CostGrowth = 8, UnlockLevel = 13, LevelStep = 20,
        },
    },
}

return Config
