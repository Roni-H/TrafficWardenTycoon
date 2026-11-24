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

        -- Weight = relative spawn chance. Reward = base money per ticket.
        -- PhoneName = reason shown in the phone's ticket app. Location / Payment / Permit =
        -- what the vehicle lookup shows, i.e. the clues the warden uses to pick the reason.
        -- Payment: "Valid" | "Expired" | "None".  Permit: "Resident" | "Disabled" | "None".
        Types = {
            { Id = "ExpiredMeter", DisplayName = "Expired meter", PhoneName = "Pysäköintiajan ylitys", Location = "Maksullinen pysäköintipaikka", Payment = "Expired", Permit = "None", Reward = 25, Weight = 40 },
            { Id = "Unpaid", DisplayName = "No payment", PhoneName = "Pysäköinti ilman maksua", Location = "Maksullinen pysäköintipaikka", Payment = "None", Permit = "None", Reward = 30, Weight = 25 },
            { Id = "NoParking", DisplayName = "No parking zone", PhoneName = "Pysäköinti kielletty", Location = "Pysäköintikieltoalue", Payment = "None", Permit = "None", Reward = 40, Weight = 25 },
            { Id = "Sidewalk", DisplayName = "Parked on sidewalk", PhoneName = "Pysäköinti jalkakäytävällä", Location = "Jalkakäytävä", Payment = "None", Permit = "None", Reward = 45, Weight = 15 },
            { Id = "DoubleParked", DisplayName = "Double parked", PhoneName = "Rinnakkaispysäköinti", Location = "Ajorata, toisen auton vieressä", Payment = "None", Permit = "None", Reward = 60, Weight = 12 },
            { Id = "Hydrant", DisplayName = "Blocking a hydrant", PhoneName = "Paloposti tukittu", Location = "Alle 5 m palopostista", Payment = "None", Permit = "None", Reward = 90, Weight = 6 },
            { Id = "DisabledBay", DisplayName = "Disabled bay", PhoneName = "Invapaikka ilman lupaa", Location = "Invapysäköintipaikka", Payment = "None", Permit = "None", Reward = 150, Weight = 2 },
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
        RequiredPhotos = 3, -- evidence photos needed before a ticket can be written
        PhotoTargets = { "Ajoneuvo", "Rekisterikilpi", "Liikennemerkki / ympäristö" },
        ScanDistance = 25, -- ANPR scan reaches the nearest car within this many studs
        ActionDistance = 20, -- photos and tickets need the warden this close to the car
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
        MaxEmployees = 12,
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
            { Name = "Harjoittelija", Salary = 8, HireFee = 100, PromoteCost = 0, Productivity = 1 },
            { Name = "Valvoja", Salary = 13, HireFee = 220, PromoteCost = 300, Productivity = 1.3 },
            { Name = "Kokenut valvoja", Salary = 19, HireFee = 0, PromoteCost = 700, Productivity = 1.6 },
            { Name = "Esimies", Salary = 27, HireFee = 0, PromoteCost = 1500, Productivity = 1.9 },
            { Name = "Päävalvoja", Salary = 36, HireFee = 0, PromoteCost = 3000, Productivity = 2.3 },
        },
        SupervisorLevel = 4, -- Esimies and up can handle complaints (see Settings)

        Areas = {
            { Id = "CityCenter", Name = "City Center", Difficulty = 1, UnlockCost = 0, Capacity = 3, IncomeMultiplier = 1, ParkingSpots = 40 },
            { Id = "Mall", Name = "Kauppakeskus", Difficulty = 2, UnlockCost = 1500, Capacity = 3, IncomeMultiplier = 1.25, ParkingSpots = 120 },
            { Id = "Residential", Name = "Asuinalue", Difficulty = 3, UnlockCost = 3500, Capacity = 4, IncomeMultiplier = 1.5, ParkingSpots = 80 },
            { Id = "Harbour", Name = "Satama", Difficulty = 4, UnlockCost = 7000, Capacity = 4, IncomeMultiplier = 1.8, ParkingSpots = 60 },
            { Id = "Airport", Name = "Lentokenttä", Difficulty = 5, UnlockCost = 14000, Capacity = 5, IncomeMultiplier = 2.3, ParkingSpots = 300 },
        },

        VehicleTypes = {
            { Id = "Compact", Name = "Lumi Compact", Kind = "Henkilöauto", Cost = 600, Upkeep = 2, Bonus = 0.2 },
            { Id = "Sedan", Name = "Volta Sedan", Kind = "Henkilöauto", Cost = 1100, Upkeep = 3, Bonus = 0.3 },
            { Id = "Van", Name = "Saimaa Van", Kind = "Pakettiauto", Cost = 1800, Upkeep = 4, Bonus = 0.45 },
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

    -- Upgrade cost for level L (0-based current level) = floor(BaseCost * CostGrowth ^ L).
    -- PerLevel meaning depends on the upgrade (see UpgradeService).
    Upgrades = {
        Sneakers = {
            DisplayName = "Comfy Sneakers",
            Description = "Walk faster between cars.",
            MaxLevel = 10,
            BaseCost = 50,
            CostGrowth = 1.5,
            PerLevel = 2, -- +2 WalkSpeed per level
        },
        BetterPen = {
            DisplayName = "Better Pen",
            Description = "Earn more money per ticket.",
            MaxLevel = 20,
            BaseCost = 100,
            CostGrowth = 1.6,
            PerLevel = 0.1, -- +10% reward per level
        },
    },
}

return Config
