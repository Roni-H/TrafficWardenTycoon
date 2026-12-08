--!strict
--[[
    Central game configuration.

    Tweak numbers here instead of hard-coding them inside services, so balancing
    never requires touching game logic. Safe to require from server and client.

    The most common knobs (money, XP, car counts, staff, offline pay, ...) live in
    Shared/GameSettings: the values written as S.<Name> below come from there.
]]

local S = require(script.Parent.GameSettings)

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
        WalkSpeed = S.WalkSpeed,
        TicketReward = S.TicketMoney, -- multiplier
        XpGain = S.XpMultiplier, -- multiplier
        ScanDistance = 25, -- ANPR scan reaches the nearest car within this many studs
        ActionDistance = 20, -- photos and tickets need the warden this close to the car
        RequiredPhotos = 3, -- evidence photos needed before a ticket can be written
        EmployeeOutput = S.StaffOutput, -- multiplier on employees' tickets per hour
        -- extra multiplier for desk (Office) staff only: the office's machines raise it
        -- (HQCatalog Effects), the way patrol cars raise field wardens'
        OfficeOutput = 1,
        EmployeeSlots = 0, -- workstations placed in the office
        VehicleSlots = 0, -- garage bays placed in the office
        PenaltyFactor = 1, -- multiplier on the warden's own penalties and court fees
        Luck = 1, -- multiplier on the odds of rare violation cars (Shared/Rarity)
    },

    -- Test commands (AdminService). The place owner is always an admin.
    Admin = {
        UserIds = {}, -- other admins, e.g. { 123456 }
        -- /codes opens the code tool, "/level 20" sets the level (for testing the HQ stages)
        Commands = { Money = "/money", MaxLevel = "/maxlevel", Level = "/level", Codes = "/codes" },
        MoneyAmount = 500000,
        CooldownSeconds = 0.5,
    },

    -- Sky Runner parkour on the Midtown towers (ParkourService). The course is in Studio:
    -- Workspace.Map.Landmarks.SkyRunner, parts tagged ParkourStart / ParkourCheckpoint
    -- (attribute Index) / ParkourFinish.
    Parkour = {
        Checkpoints = 7, -- the finish counts only after the last one
        MinSeconds = 45, -- faster than this is not a real climb
        BadgeId = 0, -- a Roblox badge for the first climb (0 = none yet)
        -- the first climb: income minutes + exclusive items (an achievement in TaskService too)
        FirstReward = { Cash = 15, Items = { "PetEagle", "TagSkyRunner", "TrailSky", "AuraSky" } },
        RepeatCash = 3, -- income minutes for climbing it again...
        RepeatCooldownMinutes = 30, -- ...at most this often
        TeleportCooldown = 1.5,
    },

    -- Redeem codes (CodeService). Admins make them in the /codes tool.
    Codes = {
        StoreName = "RedeemCodes_v1",
        MinLength = 3,
        MaxLength = 24,
        RedeemCooldown = 2, -- seconds between tries
        MaxFailsPerMinute = 8,
        -- what one code may give at most (the admin tool is checked on the server too)
        MaxMoney = 100000000,
        MaxMinutes = 1440, -- income minutes / boost minutes
        MaxLegendary = 20,
        MaxUses = 1000000,
        MaxHours = 8760, -- one year
    },

    -- The server's check on where players say they are (MovementGuard). A character is moved by
    -- its own client, so a cheat could teleport to every car; every CheckSeconds the horizontal
    -- move is compared with the fastest the player can go (walking / a ride / any patrol car).
    AntiCheat = {
        CheckSeconds = 0.5,
        SpeedSlack = 1.4, -- x the fastest possible speed (lag, being pushed, a jump off a ramp)
        FreeStuds = 16, -- per check on top: the client's own small moves (unstuck, out of the car)
        MaxGapSeconds = 2, -- a lagging client's catch-up counts as at most this long
        SuspectSeconds = 6, -- after a too-far move: anything that needs being near refuses
        GraceSeconds = 1.5, -- after a server teleport (MovementGuard.allow)
    },

    -- Personal rides (RideService / RideController): the skateboard and the e-scooter. Speeds
    -- in studs/s (walking is Stats.WalkSpeed = 16, the patrol car tops out near 80). A ride is
    -- never slower than walking + MinOverWalk, so walk-speed upgrades keep paying off.
    -- Lift = how far the board raises the warden (HipHeight), studs. Driven like the car:
    -- W throttle, S brake / reverse (up to ReverseSpeed), A / D steer. Accel / Coast / Brake in
    -- studs/s^2; TurnSlow / TurnFast = steering in radians/s at low / top speed.
    Ride = {
        ToggleKey = Enum.KeyCode.Z, -- on / off with the board chosen last
        Order = { "Skateboard", "Scooter" },
        MinOverWalk = 6,
        CooldownSeconds = 0.6,
        SwitchMaxSpeed = 3, -- studs/s: changing to the other board only (almost) standing still
        StandTurn = 0.45, -- standing still the board pivots at this fraction of TurnSlow
        CameraFollow = 2.5, -- how fast the camera swings in behind a board rolling forward
        -- Riding animations (Client/Ride/RideAnimator). Leans in radians.
        Anim = {
            Range = 180, -- studs: riders further away are not animated
            PushSeconds = 0.7, -- one skate push / scooter kick
            PushAccel = 2.5, -- other players: speeding up faster than this (studs/s^2) = pushing
            ScooterKickBelow = 12, -- the scooter kicks only to get going (studs/s)
            LeanPerTurn = 0.008, -- lean = turn rate x speed x this (a bit more than real physics)
            SkateMaxLean = 0.28,
            ScooterMaxLean = 0.36,
        },
        -- Skateboard tricks: every Every-th jump on the board is a trick (a random one of
        -- Kinds), animated on every client (RideAnimator); the server only relays it.
        Tricks = {
            Every = 3,
            Kinds = { "Kickflip", "Heelflip", "ShoveIt" },
            Seconds = 0.55, -- about one jump's airtime
            Lift = 0.9, -- studs the board pops up mid-trick
            MinSeconds = 0.8, -- server: at most one trick per player this often
        },
        Kinds = {
            Skateboard = {
                Icon = "\u{1F6F9}", UnlockLevel = 1, MaxSpeed = 34, Accel = 20, Coast = 5, Brake = 40,
                ReverseSpeed = 6, TurnSlow = 3.2, TurnFast = 1.6, Lift = 0.68, JumpBoost = 1.15,
            },
            Scooter = {
                Icon = "\u{1F6F4}", UnlockLevel = 4, MaxSpeed = 46, Accel = 28, Coast = 9, Brake = 55,
                ReverseSpeed = 5, TurnSlow = 2.8, TurnFast = 1.3, Lift = 0.79, JumpBoost = 0.8,
            },
        },
    },

    -- Drivable patrol car (Server/CarBuilder builds it, VehicleService seats people, the
    -- driver's VehicleController drives it). Lengths in studs, speeds in studs/s. Top speed
    -- and acceleration come from the car (Gear.Cars MaxSpeed / Torque).
    Vehicle = {
        -- raycast suspension: the ray starts SuspensionLength above the wheel's resting
        -- centre; at rest the spring is squeezed by Sag (the car's own weight)
        SuspensionLength = 1.0,
        Sag = 0.45,
        Damping = 0.75, -- 1 = critically damped
        AccelPerTorque = 1 / 230, -- studs/s^2 of acceleration per Torque point
        ReverseSpeed = 26,
        BrakeDecel = 115, -- pressing against the direction of travel
        CoastDecel = 9, -- no throttle
        HandbrakeDecel = 55,
        SteerAngle = 34, -- degrees at walking speed...
        SteerAngleAtTop = 16, -- ...narrowing to this at top speed (9 was too wide for city blocks)
        SteerSpeed = 5, -- how fast the wheels turn towards the stick (1/s)
        SteerReturn = 9, -- and back to straight
        GripRate = 38, -- 1/s: how fast sideways sliding is stopped (higher = more grip)
        HandbrakeGrip = 0.22, -- rear grip with the handbrake on (drift)
        FrictionLimit = 1.9, -- most sideways force a tyre gives, x its load
        YawDamping = 2.2, -- calms spinning when not steering
        AirDamping = 1.5, -- angular damping with no wheel on the ground
        SteeringWheelTurn = 220, -- degrees the steering wheel turns at full lock
        EnterDistance = 11, -- prompt range around the car
        VisualRange = 260, -- other cars' wheels / sounds animate within this
        ParkSeconds = 3, -- after the driver leaves, the car settles this long, then is anchored
        FlipSeconds = 2.5, -- upside down this long (and slow) -> put back on its wheels
    },

    -- Promotion / rebirth (RebirthService, Shared/Rebirth). Needs the top level
    -- (Progression.MaxLevel) and the next rank's Cost. Starts over: money, level, XP, gear
    -- upgrades and the company (districts, employees, vehicles, candidates). Kept: the office,
    -- cosmetics and patrol cars, Robux purchases, achievements, parkour, codes.
    -- Multiplier = permanent x on ticket and employee money, on top of passes and boosts.
    Rebirth = {
        Ranks = {
            { Id = "Rookie", Icon = "\u{1F530}", Multiplier = 1 },
            { Id = "Officer", Icon = "\u{1F46E}", Multiplier = 1.5, Cost = 250000 },
            { Id = "Sergeant", Icon = "\u{1F396}\u{FE0F}", Multiplier = 2, Cost = 750000 },
            { Id = "Chief", Icon = "\u{2B50}", Multiplier = 3, Cost = 2000000 },
        },
        ShowLevel = 40, -- the top bar button shows from this level (always after a first rebirth)
        CooldownSeconds = 3,
    },

    HQ = {
        ActionRange = 130, -- how far from the lot's centre building actions work
        SpawnPosition = Vector3.new(1440, 284.4, -1850), -- HQ Park street (PlotService then moves each player to their own plot)
    },

    Progression = {
        MaxLevel = S.MaxLevel,
        XpBase = S.LevelXpBase, -- XP to the next level = XpBase + XpPerLevel * level
        XpPerLevel = S.LevelXpPerLevel,
        -- The first levels come fast so a new player feels the game moving at once:
        -- XP from level n to n + 1 for n = 1..#EarlyXp (a ticket gives ~20 XP).
        -- Paced with the guide (Shared/Onboarding): level 2 after the first ticket, ~5 at the
        -- 6th minute, 10 at ~15-20 minutes. Faster made a new player level 8 in 3 minutes, with
        -- nothing left to look forward to.
        EarlyXp = { 40, 70, 100, 120, 140, 160, 180, 200, 220 },
        LegalCarXp = 5, -- correctly marking a legal car as fine
        EmployeeTicketXp = 4,
        -- Most workstations / garage bays the office may have at a level.
        Capacity = {
            Employees = {
                { Level = 1, Count = 1 },
                { Level = 4, Count = 2 },
                { Level = 10, Count = 3 },
                { Level = 20, Count = 5 },
                { Level = 30, Count = 8 },
                { Level = 40, Count = 10 },
                { Level = 50, Count = 12 },
            },
            -- Field wardens walk the streets and need no desk (CompanyService, StaffController).
            Field = {
                { Level = 1, Count = 1 },
                { Level = 6, Count = 2 },
                { Level = 12, Count = 3 },
                { Level = 20, Count = 4 },
                { Level = 30, Count = 6 },
                { Level = 40, Count = 8 },
                { Level = 50, Count = 10 },
            },
            -- Garage bays stand in the 8 parking slots outside the office (HQCatalog.GarageSlots).
            Vehicles = {
                { Level = 19, Count = 1 },
                { Level = 20, Count = 3 },
                { Level = 30, Count = 5 },
                { Level = 40, Count = 7 }, -- 7 of the 8 garage slots: one is the warden's own car's
            },
        },
    },

    Economy = {
        StartingMoney = S.StartingMoney,
    },

    -- New-player guide (TutorialService). Every finished step pays a little, so the first
    -- minutes are a run of rewards and level-ups.
    Tutorial = {
        -- Small on purpose: the tickets themselves are the reward, the steps only add a pop.
        StepXp = {
            Inspect = 10, Decide = 20, Repair = 20, Patrol = 40, Desk = 20, Hire = 30, Fixup = 30,
            Property = 30, Upgrade = 30, Level5 = 30, PatrolCar = 50, Level10 = 60,
        },
        StepMoney = {
            Inspect = 10, Decide = 40, Repair = 20, Patrol = 60, Desk = 20, Hire = 30, Fixup = 40,
            Property = 40, Upgrade = 40, Level5 = 100, PatrolCar = 150, Level10 = 500,
        },
    },

    -- Parking signs in the map, made readable on the client (SignController).
    Signs = {
        BoardScale = 1.45,
        MaxTextSize = 120,
    },

    -- Opening cinematic and welcome (IntroController on the client).
    Intro = {
        SkipHoldSeconds = 0.6, -- hold Space (or the skip button) this long to skip
        Long = S.LongIntro, -- the longer cinematic: a car parking by the office first (IntroController)
        -- The first repair (Shared/Onboarding): the new company sign. The first ticket always
        -- pays more than this (guide steps Inspect + Decide alone pay 70), so it is
        -- affordable right after the first car even after a wrong answer.
        RepairCost = S.RepairCost,
        -- Guide step Patrol: tickets to write before going into the office. The ticket number
        -- PatrolRunnerAt always has a driver running back (the first runner is scripted).
        PatrolTickets = S.GuideFieldTickets,
        PatrolRunnerAt = 3,
        -- The inspect view outlines the right answer in red only for this many first tickets;
        -- after that the red clue says what is wrong and the player picks the answer.
        AnswerHintTickets = S.AnswerHintTickets,
        -- The uncle's office, fixed piece by piece with the toolbox by the door (Shared/Onboarding,
        -- TutorialService RepairSign). In this order; each one opens at Level and costs Cost.
        -- Reaching HQCatalog's Cleanup level (10) fixes whatever is left for free.
        -- Id = what the office renderer stops drawing (HQRendererCore):
        --   Junk  the boxes, bags and tyre by the door
        --   Wreck boards, broken window, graffiti, ivy, the skip, the hanging ceiling panel
        --   Wear  streaks, cracks, stains, cobwebs, the hanging gutter
        --   Grime dirty walls, brown windows and bare bulbs (the office looks "Unpainted" after it)
        Fixups = {
            { Id = "Junk", Level = 1, Cost = S.FixupCosts[1] },
            { Id = "Wreck", Level = 3, Cost = S.FixupCosts[2] },
            { Id = "Wear", Level = 5, Cost = S.FixupCosts[3] },
            { Id = "Grime", Level = 7, Cost = S.FixupCosts[4] },
        },
    },

    -- Uncle's secrets: three milestones at the own office (Shared/Secrets, SecretService,
    -- Client SecretController). Each needs the one before it and its Level. Inside: Money,
    -- an optional timed money boost and an optional exclusive item (Gear, Exclusive "Secret").
    -- Opened secrets stay open for good (also after a promotion).
    -- Ticket feel: the combo bonus (ViolationService, right calls in a row), the coin burst
    -- (InspectController) and lifetime-ticket milestones (MilestoneService).
    Juice = {
        ComboBonusPerStep = S.ComboBonusPerStep,
        ComboMaxSteps = S.ComboMaxSteps,
        CoinBurst = S.TicketCoinBurst,
        Milestones = S.TicketMilestones, -- lifetime tickets ...
        MilestoneMoney = S.MilestoneMoney, -- ... and the cash each one pays
        SafeCountdownGoal = S.SafeCountdownGoal, -- GoalService: levels 5+ count down to the safe
        SafeCountdownFrom = 5,
    },

    Secrets = {
        List = {
            { Id = "Safe", Level = S.SecretLevels[1], Money = S.SecretMoney[1], Boost = { Multiplier = 2, Minutes = 10 } },
            { Id = "Dig", Level = S.SecretLevels[2], Money = S.SecretMoney[2], Gear = "TagTreasure", Digs = S.SecretDigs },
            { Id = "Vault", Level = S.SecretLevels[3], Money = S.SecretMoney[3], Gear = "AuraGold", Boost = { Multiplier = 2, Minutes = 20 } },
        },
        Distance = 14, -- studs from the object the server accepts
        DigCooldown = 0.5, -- seconds between two digs
        -- extras (GameSettings): false = off
        SafeScale = S.SecretSafeScale,
        ShowProgress = S.SecretShowProgress,
        MaxTeaser = S.SecretMaxTeaser,
        Goal = S.SecretGoal,
        OpenSounds = S.SecretOpenSounds,
        Announce = S.SecretAnnounce,
        MaxTeaserDistance = 16, -- studs from the safe where Max starts talking about it
    },

    Violations = {
        -- Parts with this CollectionService tag mark where cars park (Map.ViolationSpots,
        -- made by ServerStorage.Tools.SpotTool). Their attributes are the rules of the place;
        -- Shared/ParkingRules turns place + car into the violation. Without tagged parts a
        -- ring of fallback spots around the origin is used.
        SpotTag = "ViolationSpot",
        FallbackSpotCount = 8,
        FallbackSpotRadius = 45,

        -- Cars on the server: BaseCount + PerPlayer per player, spread over the players and
        -- only in areas their company has opened, MinDistance..SpawnRadius studs from them.
        BaseCount = S.CarsBase,
        PerPlayer = S.CarsPerPlayer,
        -- Hard ceiling, also during Rush/Concert events (CarMultiplier). Today's worst case is
        -- (24 + 10 x 6 plots) x 1.25 = 105, so capped; raise this with care if PlotLayout.Count grows,
        -- every car is server parts plus replication to every player.
        MaxCount = S.CarsMax,
        SpawnIntervalSeconds = 1,
        MinDistance = 14,
        -- Big enough to reach the whole City Center from the HQ park, so the cars cover the
        -- area instead of one corner round the player.
        SpawnRadius = 550,
        DespawnDistance = 800, -- no player this close -> the car drives off
        -- Each new car tries SpreadSamples random spots, the emptiest first (furthest from
        -- other parked cars; anything past SpreadDistance studs counts as empty).
        SpreadSamples = 12,
        SpreadDistance = 150,
        -- ...but a warden always has work close by: while fewer than NearCount of their cars
        -- park within NearRadius studs of them, the next ones park there (up to NearPerTick
        -- a second). This is also what fills the street round a new player's HQ at the start.
        NearCount = S.CarsNearPlayer,
        NearRadius = 150,
        NearPerTick = 3,
        -- At MaxCount that still holds: the untouched car furthest from every player (past
        -- RecycleDistance studs, idle RecycleIdleSeconds) leaves to make room. Without this,
        -- players who drive around leave full streets behind them and the next street is empty.
        RecycleDistance = 300,
        RecycleIdleSeconds = 30,
        ExpireSeconds = S.CarLifetimeSeconds, -- an untouched car drives off after this long
        TicketHoldSeconds = 1.5,
        DecidedDespawnSeconds = 2, -- a car judged legal / judged wrong drives off this fast
        PromptDistance = 15, -- measured from the car's centre; cars are ~14 studs long
        CarScale = 0.75, -- of the CityKit car models

        -- Same order as CarColorIds: the phone shows the text color.<id>.
        CarColors = {
            Color3.fromRGB(196, 40, 28),
            Color3.fromRGB(13, 105, 172),
            Color3.fromRGB(75, 151, 75),
            Color3.fromRGB(245, 205, 48),
            Color3.fromRGB(105, 102, 92),
            Color3.fromRGB(218, 133, 65),
            Color3.fromRGB(163, 162, 165),
        },
        CarColorIds = { "Red", "Blue", "Green", "Yellow", "Gray", "Orange", "Silver" },
        -- CityKit model -> colour id the phone shows for it.
        ModelColors = {
            Car_Medium = "Blue", Car_Small = "Blue", Car_Muscle = "Blue", Car_Taxi = "Yellow",
            Var_Medium_Red = "Red", Var_Medium_White = "Silver", Var_Medium_Black = "Gray", Var_Medium_Green = "Green",
            Var_Small_Yellow = "Yellow", Var_Small_White = "Silver", Var_Small_Silver = "Silver", Var_Small_Orange = "Orange",
            Var_Muscle_Black = "Gray", Var_Muscle_Green = "Green", Var_Muscle_Red = "Red", Var_Muscle_Purple = "Blue",
        },

        -- Share of cars that are parked LEGALLY. Ticketing one costs ComplaintPenalty and
        -- reputation; marking an illegal car as OK costs nothing but the ticket.
        LegalCarChance = S.LegalCarChance,
        ComplaintPenalty = S.MistakePenalty,
        WrongReasonPenalty = 10, -- right car, wrong violation

        -- Weight = relative spawn chance. Reward = base money per ticket. UnlockLevel = the
        -- player level from which such cars appear and the phone offers the reason.
        -- Name: text violation.<Id>. Clue = where the warden sees it (text clue.<Clue>).
        Types = {
            { Id = "Unpaid", UnlockLevel = 1, Clue = "Phone", Reward = 27, Weight = 30, Xp = 20 },
            { Id = "ExpiredMeter", UnlockLevel = 1, Clue = "Phone", Reward = 24, Weight = 30, Xp = 20 },
            { Id = "NoParking", UnlockLevel = 1, Clue = "Sign", Reward = 36, Weight = 22, Xp = 22 },
            { Id = "NoDisc", UnlockLevel = 3, Clue = "Dashboard", Reward = 55, Weight = 18, Xp = 22 },
            { Id = "DiscExpired", UnlockLevel = 3, Clue = "Dashboard", Reward = 55, Weight = 18, Xp = 24 },
            { Id = "Hydrant", UnlockLevel = 4, Clue = "Sign", Reward = 135, Weight = 8, Xp = 30 },
            { Id = "Sidewalk", UnlockLevel = 5, Clue = "Position", Reward = 70, Weight = 10, Xp = 25 },
            { Id = "DisabledBay", UnlockLevel = 6, Clue = "Sign", Reward = 225, Weight = 5, Xp = 40 },
            { Id = "WrongHours", UnlockLevel = 7, Clue = "Sign", Reward = 85, Weight = 14, Xp = 28 },
            { Id = "DoubleParked", UnlockLevel = 8, Clue = "Position", Reward = 90, Weight = 8, Xp = 28 },
            { Id = "WrongPermit", UnlockLevel = 12, Clue = "Phone", Reward = 105, Weight = 14, Xp = 32 },
            { Id = "LoadingZone", UnlockLevel = 18, Clue = "Sign", Reward = 120, Weight = 12, Xp = 35 },
            { Id = "OutsideLines", UnlockLevel = 22, Clue = "Position", Reward = 75, Weight = 8, Xp = 30 },
        },
    },

    -- Late-game content (phase 7). Unlock levels follow the plan's level table.
    -- VIP cars: rare, bigger rewards, but a wrong ticket costs more (they have lawyers).
    Vip = { UnlockLevel = 35, Chance = 0.06, RewardMultiplier = 3, XpMultiplier = 1.5, PenaltyMultiplier = 3 },
    -- Extra actions on a car you just ticketed (prompts on the car).
    Extras = {
        Clamp = { UnlockLevel = 28, Reward = 90, Xp = 10, MinPrevious = 3 }, -- repeat offenders
        Tow = {
            UnlockLevel = 31, Reward = 180, Xp = 15,
            Violations = { Hydrant = true, DisabledBay = true, NoParking = true, DoubleParked = true, LoadingZone = true },
            -- The tow, in seconds and studs. The server only waits this long; every client moves
            -- the truck and the car itself (Client/Traffic/Departures), so nothing is sent per frame.
            InSeconds = 3, -- the truck backs up to the car from InDistance away
            InDistance = 60,
            PauseSeconds = 0.4,
            LiftSeconds = 1.6, -- the car goes up onto the bed
            LiftHeight = 1.5,
            RestSeconds = 0.3,
            AwaySeconds = 4, -- and both leave, AwayDistance along the street
            AwayDistance = 90,
        },
        LingerSeconds = 25, -- how long a ticketed car waits for an extra action
    },
    -- Drivers who come back to their car (DriverService / DriverController). Never during the
    -- new-player guide: only once it has reached MinGuideStep.
    Drivers = {
        -- Guide step (Shared/Onboarding.STEPS id) from which drivers may come back: Patrol, where
        -- the first runner is scripted (Config.Intro.PatrolRunnerAt). The first cars stay calm.
        MinGuideStep = "Patrol",
        -- Runner: the driver sprints back while you inspect. Decide before they reach the
        -- car: "Caught in the act!" pays the ticket + RunnerBonus. Too slow: the car drives off.
        Runner = { UnlockLevel = 2, Chance = S.RunnerChance, Seconds = S.RunnerSeconds, GraceSeconds = 0.6, Bonus = 0.5, Xp = 15 },
        -- A car whose driver got away: they get in (DelaySeconds), then it pulls away Distance
        -- studs in Seconds. Moved on every client (Client/Traffic/Departures), not the server.
        DriveOff = { DelaySeconds = 0.8, Seconds = 3, Distance = 60 },
        -- Excuse: after a ticket the driver turns up with a story. One clue shows whether it
        -- is true. Each outcome changes the (already paid) fine by Factor x the fine.
        Excuse = {
            UnlockLevel = 3,
            Chance = S.ExcuseChance,
            Seconds = 14, -- time to answer; no answer = the ticket stands
            Busted = { Factor = 0.5, Xp = 20 }, -- a lie, and the ticket stands
            Fooled = { Factor = -1, Xp = 0 }, -- a lie, and you let it go (fine cancelled)
            Thanks = { Factor = 0.6, Xp = 30 }, -- a real emergency, let go: grateful tip
            Complaint = { Factor = -0.5, Xp = 0 }, -- a real emergency, ticket stands: complaint
            TrueChance = 0.4, -- share of excuses that are true
        },
    },
    -- City events: every IntervalSeconds one runs for DurationSeconds in one area, around a
    -- hotspot (a busy street of that area, HotspotRadius studs): most new cars park there,
    -- and they are seen driving in (Client/Traffic). Icon = the banner's and the beacon's.
    Events = {
        FirstDelaySeconds = S.EventFirstAfterSeconds,
        IntervalSeconds = S.EventEverySeconds,
        DurationSeconds = S.EventLastsSeconds,
        HotspotRadius = 110,
        HotspotShare = 0.75, -- share of an event player's new cars that go to the hotspot
        HotspotAwayFromHQ = 60, -- studs: never a hotspot in (or this close to) the HQ Park
        Types = {
            { Id = "Market", UnlockLevel = 3, RewardMultiplier = 1.3, CarMultiplier = 1.15, VipChance = 0, Icon = "🛍️",
              Areas = { "CityCenter", "Downtown" } },
            { Id = "Festival", UnlockLevel = 7, RewardMultiplier = 1.5, CarMultiplier = 1.2, VipChance = 0, Icon = "🎪",
              Areas = { "CityCenter", "Northside", "Downtown" } },
            { Id = "Rush", UnlockLevel = 12, RewardMultiplier = 1.5, CarMultiplier = 1.25, VipChance = 0, Icon = "🚦",
              Areas = { "CityCenter", "Downtown", "Northside", "Westside" } },
            { Id = "Football", UnlockLevel = 20, RewardMultiplier = 1.8, CarMultiplier = 1.25, VipChance = 0.1, Icon = "⚽",
              Areas = { "CityCenter", "ArenaDistrict" } },
            { Id = "Concert", UnlockLevel = 30, RewardMultiplier = 2, CarMultiplier = 1.25, VipChance = 0.3, Icon = "🎶",
              Areas = { "ArenaDistrict" } },
        },
    },

    -- Life in the city (Client/Traffic: drawn on each client only). Counts are the most at
    -- once around the player; far ones are taken away and new ones start out of sight.
    Life = {
        Cars = S.TrafficCars,
        CarsPhone = S.TrafficCarsPhone,
        CarRadius = 320, -- cars live within this many studs of the camera
        CarSpawnMin = 110, -- ... and start at least this far away (no popping in)
        CarSpeed = 30, -- studs per second on a straight street
        TurnSpeed = 13, -- through a crossing
        EventCars = 3, -- extra cars near a running event's hotspot
        ArriveSeconds = S.ParkArriveSeconds, -- a new parked car drives into its bay first
        ArriveSeeDistance = 220, -- only players this close see it drive in (others: parked)
        ArriveAtOnce = 4, -- at most this many seen driving in at the same time (the rest: parked)
    },

    -- Daily login streak (DailyService). One claim per UTC day; missing a day starts the
    -- streak again from day 1. Money scales with the level: Money * (1 + level * LevelScale).
    Daily = {
        LevelScale = 0.15,
        Rewards = {
            { Money = 400 },
            { Money = 750, Xp = 40 },
            { Money = 1350 },
            { Money = 900, Boost = { Multiplier = 2, Minutes = 15 } },
            { Money = 3000, Xp = 120 },
            { Money = 5250, Boost = { Multiplier = 2, Minutes = 30 } },
            { Money = 15000, Car = "GoldPatrol", Boost = { Multiplier = 3, Minutes = 30 }, Big = true },
        },
    },

    -- Pop-ups that open by themselves wait this many seconds of play after the intro (and
    -- for nothing else to be open, Client/Util/PopupGate): let the player play first.
    Popups = {
        DailyAfterSeconds = S.DailyRewardAfterSeconds,
        StarterPackAfterSeconds = S.StarterPackAfterSeconds,
    },

    -- Starter Pack (StarterPackService): sold for Robux with a game pass. Put the pass id
    -- here once it is made on the Creator Hub (Monetization > Passes). While it is 0 the
    -- pack can only be "bought" in Studio, for testing.
    StarterPack = {
        GamePassId = 0,
        PriceRobux = 99, -- shown on the offer; the real price is set on the pass
        Money = 5000,
        Car = "StarterRacer",
        Boost = { Multiplier = 4, Minutes = 60 }, -- 4x money for 60 minutes of play time
    },

    -- Company parties (PartyService): invite friends to work in your company.
    Party = {
        MaxMembers = 3, -- besides the owner
        WorkerShare = 0.3, -- part of a worker's ticket money they keep (the rest goes to the owner)
        InviteSeconds = 60,
        -- Invites to friends on another server of this game (PartyCrossServer). They travel
        -- over MessagingService, which is best effort: an invite can simply never arrive.
        CrossServer = {
            Topic = "PartyInviteCrossServer",
            PlayerCooldown = 8, -- seconds between cross-server invites from one player
            -- Per-server publish budget per minute. Roblox allows far more per server, but
            -- every message is received by EVERY server of the game, so the game-wide
            -- receive limit is the real ceiling - stay well below it.
            PublishPerMinute = 20,
            ArrivalGraceSeconds = 45, -- extra time after the invite expires for the teleport to land
            -- Max seconds to wait for an arriving player's data before auto-joining. Covers the
            -- old server's save lock (DataStore.LockRetries * LockRetrySeconds = 40 s).
            ArrivalDataWait = 60,
            FriendsRefreshSeconds = 30, -- client: how often the online-friends list is re-read (Roblox caches 30 s)
            MaxFriendsShown = 10,
        },
    },

    -- The warden's work phone (PhoneController on the client, phone remotes in ViolationService).
    Phone = {
        ToggleKey = Enum.KeyCode.P,
        PhotoTargets = { "Vehicle", "Plate", "Sign" }, -- texts photo.<id>
        DailyGoal = 10, -- tickets per shift shown in the Shift app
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
        DayLengthMinutes = S.GameDayMinutes,
        StartReputation = 50, -- 0-100, scales ticket income (50 = x1.0)
        CandidateCount = 4,
        MaxTickets = 150,
        MaxComplaints = 30,
        MaxTransactions = 40,

        AlwaysOnDuty = true, -- staff work at their desks all the time (no shifts / days off)
        BaseTicketsPerHour = S.StaffTicketsPerHour, -- per employee on shift, before level / vehicle / area
        -- A new office should feel like it earns: staff write EarlyBoost x more tickets at
        -- level 1, fading linearly to x1 at EarlyBoostUntil (the balance after that is as before).
        EarlyBoost = S.StaffEarlyBoost,
        EarlyBoostUntil = S.StaffEarlyBoostUntilLevel,
        -- Role of a hire: "Office" sits at a desk (needs a workstation), "Field" walks the
        -- streets in uniform (no desk, own limit Progression.Capacity.Field) and writes more.
        Roles = { "Office", "Field" },
        FieldOutput = 1.3, -- tickets per hour multiplier for field wardens
        BaseErrorChance = 0.14, -- chance an employee's ticket is wrong
        ComplaintChance = 0.008, -- per company hour, for a correct ticket
        ComplaintWindowHours = 4, -- complaints only come in this many hours after the ticket
        InvalidComplaintChance = 0.1, -- per company hour, for a wrong ticket
        -- Keep Support calm: at most this many open at once, one new per tick, and a pause
        -- (in company hours) between two new ones. No complaints before ComplaintUnlockLevel.
        MaxOpenComplaints = 3,
        ComplaintCooldownHours = 4,
        ComplaintUnlockLevel = 8,
        PaidChance = 0.15, -- per company hour, an open ticket gets paid
        CourtFee = 25, -- extra cost when a rejected complaint about a wrong ticket wins in court
        CourtDelaySeconds = 90,
        SupervisorAccuracy = 0.75,

        VehicleWearPerHour = 3, -- condition points lost per hour of use
        ServiceCostPerPoint = 4,
        SellBackRate = 0.4,
        LowConditionWarning = 30,

        -- Names are texts (shift.<Id>, staff.<level>, area.<Id>, vehicle.kind.<Kind>). The shift
        -- ids are in old saves, so they stay as they are.
        Shifts = {
            { Id = "Aamu", Start = 6, End = 14 },
            { Id = "Ilta", Start = 14, End = 22 },
            { Id = "Yo", Start = 22, End = 6 },
        },

        -- Hiring: HireCost for a warden, HireCostGrowth x more for each one already working
        -- (Progression.hireFee); a higher-level candidate costs HireFeeScale x that.
        HireCost = S.HireCost,
        HireCostGrowth = S.HireCostGrowth,
        -- Index = level. Salary is paid per company hour on shift.
        Levels = {
            { UnlockLevel = 1, Salary = S.JuniorSalary, HireFeeScale = 1, PromoteCost = 0, Productivity = 1 },
            { UnlockLevel = 14, Salary = 13, HireFeeScale = 1.5, PromoteCost = 300, Productivity = 1.3 },
            { UnlockLevel = 18, Salary = 19, HireFeeScale = 2, PromoteCost = 700, Productivity = 1.6 },
            { UnlockLevel = 26, Salary = 27, HireFeeScale = 2.5, PromoteCost = 1500, Productivity = 1.9 },
            { UnlockLevel = 41, Salary = 36, HireFeeScale = 3, PromoteCost = 3000, Productivity = 2.3 },
        },
        SupervisorLevel = 4, -- this staff level and up can handle complaints (see Settings)

        -- Map districts (Shared/CityAreas draws their borders). Capacity = staff working there;
        -- together they hold the most staff a company can have (12 desk + 10 field at level 50),
        -- and City Center alone the 4 of levels 6-9, or hires sit idle on full pay.
        -- Old saves used Mall / Residential / Harbour / Airport: CompanyService renames them
        -- (AreaRenames).
        Areas = {
            { Id = "CityCenter", UnlockLevel = 1, Difficulty = 1, UnlockCost = 0, Capacity = 4, IncomeMultiplier = 1, ParkingSpots = 146, TicketMultiplier = 1 },
            { Id = "Downtown", UnlockLevel = 10, Difficulty = 2, UnlockCost = 1500, Capacity = 4, IncomeMultiplier = 1.25, ParkingSpots = 111, TicketMultiplier = 1.6 },
            { Id = "Northside", UnlockLevel = 20, Difficulty = 3, UnlockCost = 3500, Capacity = 4, IncomeMultiplier = 1.5, ParkingSpots = 116, TicketMultiplier = 2.4 },
            { Id = "ArenaDistrict", UnlockLevel = 30, Difficulty = 4, UnlockCost = 7000, Capacity = 5, IncomeMultiplier = 1.8, ParkingSpots = 160, TicketMultiplier = 3.4 },
            { Id = "Westside", UnlockLevel = 40, Difficulty = 5, UnlockCost = 14000, Capacity = 5, IncomeMultiplier = 2.3, ParkingSpots = 132, TicketMultiplier = 4.8 },
        },
        AreaRenames = { Mall = "Downtown", Residential = "Northside", Harbour = "ArenaDistrict", Airport = "Westside" },

        VehicleTypes = {
            { Id = "Compact", UnlockLevel = 19, Name = "Lumi Compact", Kind = "Car", Cost = 600, Upkeep = 2, Bonus = 0.2 },
            { Id = "Sedan", UnlockLevel = 22, Name = "Volta Sedan", Kind = "Car", Cost = 1100, Upkeep = 3, Bonus = 0.3 },
            { Id = "Van", UnlockLevel = 28, Name = "Saimaa Van", Kind = "Van", Cost = 1800, Upkeep = 4, Bonus = 0.45 },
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

        FirstNames = {
            "Emma", "Jack", "Olivia", "Liam", "Sophie", "Noah", "Grace", "Ethan", "Chloe", "Mason",
            "Lily", "Ryan", "Ava", "Tyler", "Mia", "Dylan", "Zoe", "Logan", "Ella", "Owen",
        },
        LastNames = {
            "Smith", "Johnson", "Brown", "Taylor", "Miller", "Wilson", "Davis", "Clark", "Walker",
            "Turner", "Parker", "Hughes", "Carter", "Morgan", "Bennett", "Cooper",
        },
        -- Names from before the English lists: CompanyService renames these staff on load.
        OldFirstNames = { "Aino", "Eetu", "Helmi", "Juho", "Kaisa", "Lauri", "Mikko", "Noora", "Oskari", "Pia", "Sami", "Tiina", "Ville", "Elina", "Antti", "Sanna" },
    },

    -- Player settings (phone Settings app). Saved in the player's data by SettingsService.
    -- Boolean settings take true/false; settings with Options take an integer 1..Options.
    PlayerSettings = {
        -- Index in Locale.Languages. Burst changes are free, then Cooldown seconds must pass.
        Language = { Default = 1, Options = 8, Burst = 3, Cooldown = 10 },
        Wallpaper = { Default = 1, Options = 6 },
        PhoneSize = { Default = 2, Options = 3 }, -- small / normal / large
        Sounds = { Default = true },
        Animations = { Default = true },
        Banners = { Default = true }, -- notification banners on the phone
        Minimap = { Default = true },
        MinimapZoom = { Default = 2, Options = 3 }, -- near / normal / far
        -- Volume sliders: value 1..11 = 0 % .. 100 % in steps of 10 (AudioController, Sfx).
        MusicVolume = { Default = 4, Options = 11 },
        EffectsVolume = { Default = 8, Options = 11 },
        AmbienceVolume = { Default = 6, Options = 11 },
        -- The Settings window (SettingsController):
        Graphics = { Default = 1, Options = 3 }, -- auto / performance / quality (Util/Graphics)
        ShowFps = { Default = false }, -- a frame counter in the corner
    },

    -- Short UI sound effects (Roblox's own GUI sounds, usable in any experience).
    -- Background music (APM tracks, free to use) and ambience (see AudioController).
    -- Light, upbeat tracks that sit under the gameplay (APM / DistroKid, free in experiences).
    Music = {
        "rbxassetid://82074170178180", -- Happy Lofi Pulse
        "rbxassetid://9048728489", -- Stay Golden
        "rbxassetid://1842189158", -- Drifting Sky (b)
        "rbxassetid://112203877551912", -- Happy Street Glide
        "rbxassetid://9041854870", -- Coastal Cruising D
        "rbxassetid://106329087901743", -- Lofi Hip Hop Swing
    },
    StadiumSoundRange = 36, -- studs around the stadium where the crowd is heard (about 10 m)
    MusicVolume = 0.5, -- at 100 % on the phone's music slider (the default slider is 30 %)
    StadiumCrowd = "rbxassetid://9119562636",

    Sounds = {
        Cash = "rbxassetid://101396758527961",
        LevelUp = "rbxassetid://85188102085028",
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
    -- Texts: upgrade.<id>.name / .desc / .effect.
    -- Group: "Player" (default, the warden) or "Building" (the office: each tier also adds to
    -- the look of the building, see Client/HQ/HQExterior). Both are in the Upgrades menu.
    UpgradeOrder = {
        "Sneakers", "BetterPen", "Training", "Luck", "Reach", "Radio", "Lawyer", "Anpr", "Camera", "CctvNetwork", "Drone",
        "Signage", "StaffParking", "Garden", "SolarRoof", "Security", "Fountain", "Billboard", "Statue",
    },
    Upgrades = {
        Sneakers = {
            Icon = "\u{1F45F}",
            Stat = "WalkSpeed", Kind = "Add", PerLevel = 2,
            MaxLevel = 10, BaseCost = 100, CostGrowth = 1.5, UnlockLevel = 2, LevelStep = 4,
        },
        BetterPen = {
            Icon = "\u{1F58A}\u{FE0F}",
            Stat = "TicketReward", Kind = "Bonus", PerLevel = 0.1,
            MaxLevel = 24, BaseCost = 150, CostGrowth = 1.45, UnlockLevel = 4, LevelStep = 2,
        },
        Training = {
            Icon = "\u{1F393}",
            Stat = "XpGain", Kind = "Bonus", PerLevel = 0.05,
            MaxLevel = 15, BaseCost = 120, CostGrowth = 1.5, UnlockLevel = 3, LevelStep = 3,
        },
        Reach = {
            Icon = "\u{1F4CF}",
            Stat = "ActionDistance", Kind = "Add", PerLevel = 2,
            MaxLevel = 6, BaseCost = 180, CostGrowth = 1.8, UnlockLevel = 5, LevelStep = 7,
        },
        Radio = {
            Icon = "\u{1F4FB}",
            Stat = "EmployeeOutput", Kind = "Bonus", PerLevel = 0.05,
            MaxLevel = 11, BaseCost = 300, CostGrowth = 1.55, UnlockLevel = 7, LevelStep = 4,
        },
        Lawyer = {
            Icon = "\u{2696}\u{FE0F}",
            Stat = "PenaltyFactor", Kind = "Bonus", PerLevel = -0.06,
            MaxLevel = 11, BaseCost = 250, CostGrowth = 1.5, UnlockLevel = 9, LevelStep = 4,
        },
        Anpr = {
            Icon = "\u{1F4E1}",
            Stat = "ScanDistance", Kind = "Add", PerLevel = 5,
            MaxLevel = 8, BaseCost = 350, CostGrowth = 1.6, UnlockLevel = 11, LevelStep = 5,
        },
        CctvNetwork = {
            Icon = "\u{1F4F9}",
            Stat = "EmployeeOutput", Kind = "Bonus", PerLevel = 0.08,
            MaxLevel = 3, BaseCost = 3000, CostGrowth = 1.8, UnlockLevel = 32, LevelStep = 4,
        },
        Drone = {
            Icon = "\u{1F6F8}",
            Stat = "ScanDistance", Kind = "Add", PerLevel = 12,
            MaxLevel = 3, BaseCost = 8000, CostGrowth = 1.7, UnlockLevel = 44, LevelStep = 2,
        },
        Camera = {
            Icon = "\u{1F4F7}",
            Stat = "RequiredPhotos", Kind = "Add", PerLevel = -1,
            MaxLevel = 2, BaseCost = 900, CostGrowth = 8, UnlockLevel = 13, LevelStep = 20,
        },
        Luck = {
            Icon = "\u{1F340}",
            Stat = "Luck", Kind = "Bonus", PerLevel = 0.1,
            MaxLevel = 20, BaseCost = 400, CostGrowth = 1.42, UnlockLevel = 6, LevelStep = 2,
        },

        -- Building upgrades ------------------------------------------------------------
        Signage = {
            Icon = "\u{1FAA7}", Group = "Building",
            Stat = "TicketReward", Kind = "Bonus", PerLevel = 0.03,
            MaxLevel = 5, BaseCost = 300, CostGrowth = 1.75, UnlockLevel = 2, LevelStep = 6,
        },
        StaffParking = {
            Icon = "\u{1F17F}\u{FE0F}", Group = "Building",
            Stat = "EmployeeOutput", Kind = "Bonus", PerLevel = 0.04,
            MaxLevel = 5, BaseCost = 500, CostGrowth = 1.7, UnlockLevel = 5, LevelStep = 6,
        },
        Garden = {
            Icon = "\u{1F333}", Group = "Building",
            Stat = "XpGain", Kind = "Bonus", PerLevel = 0.03,
            MaxLevel = 5, BaseCost = 450, CostGrowth = 1.7, UnlockLevel = 8, LevelStep = 6,
        },
        SolarRoof = {
            Icon = "\u{2600}\u{FE0F}", Group = "Building",
            Stat = "EmployeeOutput", Kind = "Bonus", PerLevel = 0.05,
            MaxLevel = 4, BaseCost = 2500, CostGrowth = 1.8, UnlockLevel = 12, LevelStep = 9,
        },
        Security = {
            Icon = "\u{1F6E1}\u{FE0F}", Group = "Building",
            Stat = "PenaltyFactor", Kind = "Bonus", PerLevel = -0.04,
            MaxLevel = 4, BaseCost = 1500, CostGrowth = 1.75, UnlockLevel = 15, LevelStep = 8,
        },
        Fountain = {
            Icon = "\u{26F2}", Group = "Building",
            Stat = "Luck", Kind = "Bonus", PerLevel = 0.08,
            MaxLevel = 3, BaseCost = 6000, CostGrowth = 2, UnlockLevel = 23, LevelStep = 9,
        },
        Billboard = {
            Icon = "\u{1F4E2}", Group = "Building",
            Stat = "TicketReward", Kind = "Bonus", PerLevel = 0.05,
            MaxLevel = 3, BaseCost = 9000, CostGrowth = 2, UnlockLevel = 29, LevelStep = 7,
        },
        Statue = {
            Icon = "\u{1F5FD}", Group = "Building",
            Stat = "XpGain", Kind = "Bonus", PerLevel = 0.06,
            MaxLevel = 3, BaseCost = 25000, CostGrowth = 2.2, UnlockLevel = 39, LevelStep = 5,
        },
    },
}

return Config
