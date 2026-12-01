--!strict
--[[
    GameSettings - THE EASY KNOBS. Start here when you want to change how the game feels.

    Change a number, save, playtest. Every value here is used by Config.luau (and
    Monetization.luau), so this file is the only place you need to edit for these;
    everything more detailed (single violation types, upgrade lists, office capacity, ...)
    is in Config.luau.

    Rules of thumb
      * Multipliers: 1 = normal, 2 = double, 0.5 = half.
      * Chances: 0 = never, 1 = always (0.15 = 15 %).
      * Times are in seconds unless the name says Minutes / Hours.
      * Money is in game dollars.

    Studio-only test hooks (set them on your Player in Explorer > Players > you >
    Attributes while playtesting; they do nothing in a live game):
      DevLevel = 30          play as if you were level 30 (all areas open)
      DevGuideStep = 11      jump the new-player guide to a step (11 = done, Max says goodbye)
      DevDriver = "Runner"   every car's driver runs back ("Excuse" = every driver argues)
      DevRarity = "Mythic"   every new car is this rarity
      DevGear = "id1,id2"    get these gear items
      DevOfflineHours = 3    pay 3 hours of offline earnings now (shows the card)
      Workspace attribute DevEvent = "Rush"   start a city event
]]

local GameSettings = {
    -- PLAYER ---------------------------------------------------------------------------
    StartingMoney = 0, -- money a brand-new player starts with
    WalkSpeed = 16, -- base walking speed (Roblox default 16); sneakers upgrades add to it

    -- TICKETS (what the player earns) ---------------------------------------------------
    TicketMoney = 1, -- multiplier on the money of every ticket the player writes
    XpMultiplier = 1, -- multiplier on all XP
    LegalCarChance = 0.4, -- share of cars parked legally (ticketing one is a mistake)
    MistakePenalty = 15, -- money lost for ticketing a legal car

    -- LEVELS ----------------------------------------------------------------------------
    MaxLevel = 50,
    -- XP needed for the next level = LevelXpBase + LevelXpPerLevel x level
    -- (levels 1-9 have their own, faster list: Config.Progression.EarlyXp)
    LevelXpBase = 40,
    LevelXpPerLevel = 15,

    -- PARKED CARS IN THE CITY ------------------------------------------------------------
    -- Every parked car is drawn on every player's device (the map shows them all), so the
    -- total matters more than it seems: 6 players = 24 + 10 x 6 = 84 cars.
    CarsBase = 24, -- cars on the server: CarsBase + CarsPerPlayer x players ...
    CarsPerPlayer = 10,
    CarsMax = 90, -- ... but never more than this (performance on every device!)
    CarsNearPlayer = 6, -- each player always has at least this many cars close by
    CarLifetimeSeconds = 240, -- an untouched car drives off after this long

    -- OFFICE STAFF (hired wardens) -------------------------------------------------------
    StaffOutput = 1, -- multiplier on how many tickets the staff write
    StaffTicketsPerHour = 1.25, -- tickets per company hour for one junior warden
    -- real minutes in one game day (the in-game clock); staff work and are paid every game
    -- hour = 1/24 of it (12 min -> every 30 s). Changes the clock too!
    GameDayMinutes = 12,
    StaffEarlyBoost = 1.8, -- staff write this many x tickets at level 1 ...
    StaffEarlyBoostUntilLevel = 15, -- ... fading to x1 at this level
    JuniorSalary = 6, -- wage per company hour of a level-1 warden

    -- OFFLINE EARNINGS (staff work while the player is away) -----------------------------
    OfflineShare = 0.3, -- share of normal staff income while away (0.3 = -70 %)
    OfflineHours = 4, -- paid for at most this many hours away
    PassOfflineShare = 1, -- with the Night Shift Crew game pass
    PassOfflineHours = 8,

    -- DRIVERS WHO COME BACK TO THEIR CAR -------------------------------------------------
    RunnerChance = 0.12, -- chance the driver runs back while you inspect (level 2+)
    RunnerSeconds = 9, -- time to decide before the runner reaches the car
    ExcuseChance = 0.15, -- chance the driver argues after a ticket (level 3+)

    -- LIFE IN THE CITY (drawn on each player's own device: no cost for the server) ------
    TrafficCars = 8, -- cars driving the streets around the player (computer)
    TrafficCarsPhone = 4, -- ... on a phone
    ParkArriveSeconds = 6, -- a new parked car first drives into its bay; it can be ticketed after this

    -- CITY EVENTS ------------------------------------------------------------------------
    EventEverySeconds = 360, -- a new city event this often ...
    EventLastsSeconds = 180, -- ... lasting this long
    EventFirstAfterSeconds = 120, -- the first one this long after the server starts

    -- POP-UPS (they wait this long after joining, so the player plays first) -------------
    DailyRewardAfterSeconds = 45,
    StarterPackAfterSeconds = 240,

    -- "DON'T GO YET" OFFER (pressing Esc opens it once a day: a free money boost) ----------
    StayOfferMultiplier = 2, -- the free boost: 2x money ...
    StayOfferMinutes = 15, -- ... for this many minutes of play
    StayOfferMinPlayMinutes = 3, -- not before the player has played this long (this visit)

    -- NEW-PLAYER GUIDE -------------------------------------------------------------------
    RepairCost = 50, -- the first repair (new company sign), right after the first ticket
}

return GameSettings
