--!nonstrict
--[[
    Gear - patrol cars and uniforms (phase 5). Shared so the shop shows exactly what the
    server sells. Names and descriptions are locale keys gear.<Id>.

    Cars: the warden's own drivable car. MaxSpeed (studs/s) and Torque go to the car's
    Drive script; Kit is the look on top of the warden body (see GearService).
    Uniforms: worn on the character; XpBonus is added to the XpGain stat while worn.
]]

local Gear = {}

Gear.PoolCarSpeed = 45 -- the shared cars on the office lot

Gear.Cars = {
    -- the first car is the guide's big "save up for it" goal (step PatrolCar, HUD NextGoal bar)
    { Id = "Patrol1", Icon = "\u{1F697}", Level = 5, Cost = 1500, MaxSpeed = 60, Torque = 8000, Kit = 1 },
    { Id = "Patrol2", Icon = "\u{1F693}", Level = 15, Cost = 5000, MaxSpeed = 70, Torque = 9500, Kit = 2 },
    { Id = "Patrol3", Icon = "\u{1F6A8}", Level = 25, Cost = 15000, MaxSpeed = 82, Torque = 11000, Kit = 3 },
    { Id = "Patrol4", Icon = "\u{1F699}", Level = 34, Cost = 35000, MaxSpeed = 95, Torque = 12500, Kit = 4 },
    { Id = "Patrol5", Icon = "\u{26A1}", Level = 42, Cost = 75000, MaxSpeed = 110, Torque = 14500, Kit = 5 },
    -- Super = a supercar body (ServerStorage.CityKit.Super_*) instead of the sedan.
    { Id = "Patrol6", Icon = "\u{1F3CE}\u{FE0F}", Level = 47, Cost = 250000, MaxSpeed = 125, Torque = 16500, Kit = 3, Super = "Super_Shadow" },
    { Id = "Patrol7", Icon = "\u{1F525}", Level = 50, Cost = 600000, MaxSpeed = 140, Torque = 18500, Kit = 5, Super = "Super_Orange" },
    -- Exclusive cars: not sold for money. StarterRacer comes with the Starter Pack, GoldPatrol
    -- is the 7th-day reward of the daily login streak.
    { Id = "StarterRacer", Icon = "\u{1F3CE}\u{FE0F}", Level = 1, Cost = 0, MaxSpeed = 88, Torque = 12000, Kit = 4, Exclusive = "StarterPack" },
    { Id = "GoldPatrol", Icon = "\u{1F451}", Level = 1, Cost = 0, MaxSpeed = 100, Torque = 13500, Kit = 5, Exclusive = "Daily" },
    -- Store cars (Shared/Monetization): VipViper comes with the VIP pass, UltraGT with the Ultra Pack.
    { Id = "VipViper", Icon = "\u{1F451}", Level = 1, Cost = 0, MaxSpeed = 105, Torque = 14000, Kit = 5, Super = "Super_Lime", Pass = "VIP" },
    { Id = "UltraGT", Icon = "\u{1F48E}", Level = 1, Cost = 0, MaxSpeed = 120, Torque = 16000, Kit = 5, Super = "Super_Orange", Exclusive = "UltraPack" },
}

-- VIP work clothes come with the VIP game pass (the same pass as Monetization.Passes "VIP";
-- keep the two ids equal). Set to 0 only for testing: then the VIP clothes can be bought
-- with in-game money for VipCashPrice.
Gear.VipGamePassId = 2107474419
Gear.VipCashPrice = 25000

local RGB = Color3.fromRGB
Gear.Uniforms = {
    -- every new warden gets this on day one
    {
        Id = "Uniform0", Icon = "\u{1F9BA}", Level = 1, Cost = 0, XpBonus = 0, Starter = true,
        Vest = RGB(255, 222, 40), Trim = RGB(210, 214, 222), Hat = "Cap", HatColor = RGB(30, 40, 66),
    },
    {
        Id = "Uniform1", Icon = "\u{1F9BA}", Level = 8, Cost = 500, XpBonus = 0.02,
        Vest = RGB(214, 236, 40), Trim = RGB(220, 224, 230), Hat = "Cap", HatColor = RGB(30, 40, 66),
    },
    {
        Id = "Uniform2", Icon = "\u{1F9E2}", Level = 17, Cost = 2500, XpBonus = 0.04,
        Vest = RGB(255, 150, 30), Trim = RGB(230, 232, 236), Hat = "Cap", HatColor = RGB(24, 30, 52), Radio = true,
    },
    {
        Id = "Uniform3", Icon = "\u{1F46E}", Level = 27, Cost = 8000, XpBonus = 0.06,
        Vest = RGB(32, 44, 78), Trim = RGB(214, 236, 40), Hat = "Peaked", HatColor = RGB(28, 36, 62), Radio = true, Epaulettes = true,
    },
    {
        Id = "Uniform4", Icon = "\u{1F396}\u{FE0F}", Level = 36, Cost = 20000, XpBonus = 0.08,
        Vest = RGB(26, 28, 34), Trim = RGB(236, 190, 60), Hat = "Peaked", HatColor = RGB(22, 24, 30), Radio = true, Epaulettes = true, Gold = true,
    },
    {
        Id = "Uniform5", Icon = "\u{1F451}", Level = 45, Cost = 45000, XpBonus = 0.10,
        Vest = RGB(245, 246, 250), Trim = RGB(236, 190, 60), Hat = "Peaked", HatColor = RGB(245, 246, 250), Radio = true, Epaulettes = true, Gold = true, Shades = true,
    },
}

-- VIP clothes: best XP bonus, flashy looks
Gear.VipUniforms = {
    {
        Id = "VipGold", Icon = "\u{1F31F}", Level = 1, Cost = Gear.VipCashPrice, XpBonus = 0.15, Vip = true,
        Vest = RGB(20, 20, 24), Trim = RGB(255, 200, 50), Hat = "Peaked", HatColor = RGB(20, 20, 24), Radio = true, Epaulettes = true, Gold = true, Shades = true,
    },
    {
        Id = "VipNeon", Icon = "\u{1F48E}", Level = 1, Cost = Gear.VipCashPrice, XpBonus = 0.15, Vip = true,
        Vest = RGB(255, 60, 190), Trim = RGB(60, 240, 255), Hat = "Cap", HatColor = RGB(40, 20, 70), Radio = true, Shades = true, Neon = true,
    },
}
for _, uniform in Gear.VipUniforms do
    table.insert(Gear.Uniforms, uniform)
end

--[[
    Cosmetics. Bought once like the gear above (data.Owned[id]) and one of each slot in use
    (data.Equipped[Slot]). Items with Cost 0 are free for everyone (no purchase needed).
      Nametag  the tag in front of the player's name over their head (Client/Util/Nametag)
      Theme    colours of the whole UI (ThemeController)
      Trail    a light trail behind the warden (GearService)
      Paint / Glow / Rims  the patrol car (GearService.dressCar)
    Names are texts gear.<Id>, except nametags: their Text is the tag itself.
]]

-- Effect: "None" | "Shine" (a light sweeps over) | "Pulse" | "Wave" (colours flow) | "Rainbow"
Gear.Nametags = {
    { Id = "TagNone", Icon = "\u{1F6AB}", Level = 1, Cost = 0, Text = "", None = true },
    { Id = "TagWarden", Icon = "\u{1F9BA}", Level = 1, Cost = 0, Text = "WARDEN", Colors = { RGB(255, 214, 70), RGB(255, 160, 30) }, Effect = "None" },
    { Id = "TagRookie", Icon = "\u{1F530}", Level = 3, Cost = 250, Text = "ROOKIE", Colors = { RGB(120, 240, 140), RGB(40, 170, 90) }, Effect = "Shine" },
    { Id = "TagPro", Icon = "\u{1F537}", Level = 6, Cost = 900, Text = "PRO", Colors = { RGB(110, 190, 255), RGB(40, 100, 240) }, Effect = "Shine" },
    { Id = "TagElite", Icon = "\u{1F49C}", Level = 12, Cost = 3500, Text = "ELITE", Colors = { RGB(200, 130, 255), RGB(120, 50, 230) }, Effect = "Shine", Glow = true },
    { Id = "TagAce", Icon = "\u{2660}\u{FE0F}", Level = 18, Cost = 9000, Text = "ACE", Colors = { RGB(255, 120, 80), RGB(220, 30, 60) }, Effect = "Pulse", Glow = true },
    { Id = "TagLegend", Icon = "\u{1F451}", Level = 25, Cost = 30000, Text = "LEGENDARY", Colors = { RGB(255, 236, 120), RGB(255, 150, 20) }, Effect = "Wave", Glow = true },
    { Id = "TagMythic", Icon = "\u{1F52E}", Level = 32, Cost = 80000, Text = "MYTHIC", Colors = { RGB(255, 110, 220), RGB(110, 70, 255) }, Effect = "Wave", Glow = true, Pulse = true },
    { Id = "TagTitan", Icon = "\u{26A1}", Level = 38, Cost = 160000, Text = "TITAN", Colors = { RGB(90, 255, 230), RGB(0, 120, 255) }, Effect = "Wave", Glow = true, Pulse = true },
    { Id = "TagGodlike", Icon = "\u{1F308}", Level = 45, Cost = 400000, Text = "GODLIKE", Effect = "Rainbow", Glow = true, Pulse = true },
    { Id = "TagInfinity", Icon = "\u{267E}\u{FE0F}", Level = 50, Cost = 1000000, Text = "\u{267E}\u{FE0F} INFINITY", Colors = { RGB(255, 255, 255), RGB(30, 30, 40) }, Effect = "Rainbow", Glow = true, Pulse = true, Sparkle = true },
}

-- Colours replace Shared Ui.Theme keys (the rest of the theme stays as it is).
Gear.Themes = {
    { Id = "ThemeClassic", Icon = "\u{1F7E1}", Level = 1, Cost = 0, Colors = {} },
    -- deep sea blue with a bright aqua accent
    { Id = "ThemeOcean", Icon = "\u{1F30A}", Level = 4, Cost = 500, Colors = {
        Accent = RGB(64, 196, 255), AccentDeep = RGB(20, 120, 236), OnAccent = RGB(2, 22, 44),
        Background = RGB(5, 14, 28), Surface = RGB(8, 22, 40), Card = RGB(12, 32, 56), CardStroke = RGB(34, 84, 130), Tile = RGB(20, 48, 80), TileHover = RGB(28, 64, 104) } },
    -- pine green with a fresh leaf accent
    { Id = "ThemeForest", Icon = "\u{1F332}", Level = 8, Cost = 1200, Colors = {
        Accent = RGB(120, 232, 110), AccentDeep = RGB(38, 168, 84), OnAccent = RGB(6, 32, 10),
        Background = RGB(7, 16, 10), Surface = RGB(10, 24, 15), Card = RGB(15, 36, 22), CardStroke = RGB(44, 92, 56), Tile = RGB(24, 52, 32), TileHover = RGB(32, 68, 42) } },
    -- dusk plum with orange and pink
    { Id = "ThemeSunset", Icon = "\u{1F305}", Level = 14, Cost = 3000, Colors = {
        Accent = RGB(255, 150, 70), AccentDeep = RGB(244, 72, 128), OnAccent = RGB(44, 12, 4),
        Background = RGB(20, 9, 22), Surface = RGB(30, 13, 32), Card = RGB(44, 20, 44), CardStroke = RGB(112, 52, 88), Tile = RGB(62, 28, 58), TileHover = RGB(80, 36, 72) } },
    -- near black with cyan and magenta
    { Id = "ThemeNeon", Icon = "\u{1F4A0}", Level = 20, Cost = 7500, Colors = {
        Accent = RGB(0, 240, 255), AccentDeep = RGB(255, 40, 200), OnAccent = RGB(0, 22, 30),
        Background = RGB(4, 4, 12), Surface = RGB(8, 8, 20), Card = RGB(14, 12, 32), CardStroke = RGB(96, 40, 170), Tile = RGB(26, 20, 52), TileHover = RGB(38, 28, 74) } },
    -- royal indigo with lavender
    { Id = "ThemeRoyal", Icon = "\u{1F49C}", Level = 28, Cost = 15000, Colors = {
        Accent = RGB(196, 150, 255), AccentDeep = RGB(130, 76, 244), OnAccent = RGB(22, 8, 44),
        Background = RGB(11, 8, 26), Surface = RGB(17, 12, 38), Card = RGB(27, 19, 58), CardStroke = RGB(78, 56, 140), Tile = RGB(40, 29, 82), TileHover = RGB(52, 38, 104) } },
    -- black and gold
    { Id = "ThemeGold", Icon = "\u{1F3C6}", Level = 36, Cost = 40000, Colors = {
        Accent = RGB(255, 212, 84), AccentDeep = RGB(224, 158, 24), OnAccent = RGB(32, 22, 0),
        Background = RGB(9, 8, 6), Surface = RGB(16, 14, 9), Card = RGB(26, 22, 13), CardStroke = RGB(128, 100, 36), Tile = RGB(40, 34, 20), TileHover = RGB(54, 46, 26) } },
    -- dark wine with ruby red
    { Id = "ThemeRuby", Icon = "\u{1F534}", Level = 44, Cost = 90000, Colors = {
        Accent = RGB(255, 84, 110), AccentDeep = RGB(206, 22, 66), OnAccent = RGB(44, 2, 10),
        Background = RGB(18, 5, 9), Surface = RGB(27, 8, 14), Card = RGB(40, 12, 20), CardStroke = RGB(116, 36, 54), Tile = RGB(58, 18, 30), TileHover = RGB(74, 24, 40) } },
}

-- Colors: the trail fades from the first to the last colour. Flair (looks only): 1 = a soft
-- ribbon with a hot core, 2 = + sparkles, 3 = longer and wider with more sparkles.
Gear.Trails = {
    { Id = "TrailNone", Icon = "\u{1F6AB}", Level = 1, Cost = 0, None = true },
    { Id = "TrailSpark", Icon = "\u{2728}", Level = 3, Cost = 400, Colors = { RGB(255, 244, 150), RGB(255, 190, 40), RGB(255, 120, 20) }, Flair = 2 },
    { Id = "TrailAqua", Icon = "\u{1F4A7}", Level = 9, Cost = 1500, Colors = { RGB(170, 250, 255), RGB(40, 190, 255), RGB(30, 90, 255) } },
    { Id = "TrailFire", Icon = "\u{1F525}", Level = 16, Cost = 5000, Colors = { RGB(255, 240, 110), RGB(255, 130, 20), RGB(230, 30, 20) }, Flair = 2 },
    { Id = "TrailToxic", Icon = "\u{2622}\u{FE0F}", Level = 22, Cost = 11000, Colors = { RGB(220, 255, 70), RGB(90, 240, 50), RGB(20, 170, 70) }, Flair = 2 },
    { Id = "TrailGalaxy", Icon = "\u{1F30C}", Level = 30, Cost = 25000, Colors = { RGB(255, 130, 240), RGB(150, 80, 255), RGB(50, 90, 255), RGB(40, 220, 255) }, Flair = 3 },
    { Id = "TrailRainbow", Icon = "\u{1F308}", Level = 42, Cost = 100000, Colors = { RGB(255, 60, 60), RGB(255, 170, 40), RGB(255, 240, 60), RGB(60, 220, 90), RGB(60, 140, 255), RGB(170, 80, 255) }, Flair = 3 },
}

-- Patrol car looks. Paint: Texture = a CityKit car whose texture is used, else a solid colour.
-- Looks only: Color, Material, Reflectance (gloss), Accent (the second colour of a two-tone paint).
Gear.Paints = {
    { Id = "PaintStock", Icon = "\u{1F7E8}", Level = 1, Cost = 0, Stock = true },
    { Id = "PaintWhite", Icon = "\u{26AA}", Level = 5, Cost = 300, Texture = "Var_Medium_White", Color = RGB(242, 244, 248), Reflectance = 0.1 }, -- pearl
    { Id = "PaintBlack", Icon = "\u{26AB}", Level = 5, Cost = 300, Texture = "Var_Medium_Black", Color = RGB(20, 22, 28), Reflectance = 0.14 }, -- piano black
    { Id = "PaintRed", Icon = "\u{1F534}", Level = 8, Cost = 600, Texture = "Var_Medium_Red", Color = RGB(216, 28, 44), Reflectance = 0.1 }, -- candy red
    { Id = "PaintBlue", Icon = "\u{1F535}", Level = 8, Cost = 600, Texture = "Car_Medium", Color = RGB(24, 96, 226), Reflectance = 0.1 }, -- electric blue
    { Id = "PaintGreen", Icon = "\u{1F7E2}", Level = 12, Cost = 900, Texture = "Var_Medium_Green", Color = RGB(18, 132, 78), Reflectance = 0.1 }, -- racing green
    { Id = "PaintPink", Icon = "\u{1F338}", Level = 15, Cost = 1500, Color = RGB(255, 96, 176), Material = "SmoothPlastic", Reflectance = 0.08, Accent = RGB(255, 255, 255) },
    { Id = "PaintMidnight", Icon = "\u{1F30C}", Level = 22, Cost = 6000, Color = RGB(44, 30, 110), Material = "Glass", Reflectance = 0.12, Accent = RGB(150, 110, 255) },
    { Id = "PaintGold", Icon = "\u{1F947}", Level = 30, Cost = 15000, Color = RGB(255, 196, 40), Material = "SmoothPlastic", Reflectance = 0.32, Accent = RGB(24, 24, 30) },
    { Id = "PaintChrome", Icon = "\u{1FA9E}", Level = 40, Cost = 40000, Color = RGB(206, 212, 222), Material = "Foil", Reflectance = 0.45, Accent = RGB(40, 44, 56) },
    { Id = "PaintRainbow", Icon = "\u{1F308}", Level = 48, Cost = 150000, Color = RGB(255, 80, 80), Material = "SmoothPlastic", Reflectance = 0.12, Rainbow = true },
}

Gear.Glows = {
    { Id = "GlowNone", Icon = "\u{1F6AB}", Level = 1, Cost = 0, None = true },
    { Id = "GlowBlue", Icon = "\u{1F499}", Level = 10, Cost = 1000, Color = RGB(40, 150, 255) },
    { Id = "GlowRed", Icon = "\u{2764}\u{FE0F}", Level = 10, Cost = 1000, Color = RGB(255, 36, 60) },
    { Id = "GlowGreen", Icon = "\u{1F49A}", Level = 14, Cost = 1800, Color = RGB(50, 255, 130) },
    { Id = "GlowPurple", Icon = "\u{1F49C}", Level = 18, Cost = 2500, Color = RGB(176, 70, 255) },
    { Id = "GlowGold", Icon = "\u{1F49B}", Level = 30, Cost = 10000, Color = RGB(255, 196, 40) },
    { Id = "GlowRainbow", Icon = "\u{1F308}", Level = 45, Cost = 60000, Color = RGB(255, 80, 80), Rainbow = true },
}

-- Looks only: Color / Material = the rim, Spoke / SpokeMaterial = the spokes, Hub = the hub cap,
-- Lip = a ring of light round the rim. Every set is a design of its own.
Gear.Rims = {
    { Id = "RimsStock", Icon = "\u{2699}\u{FE0F}", Level = 1, Cost = 0, Stock = true },
    -- stealth: matt black with a red hub cap
    { Id = "RimsBlack", Icon = "\u{26AB}", Level = 6, Cost = 250, Color = RGB(20, 20, 24), Material = "SmoothPlastic", Spoke = RGB(46, 48, 56), SpokeMaterial = "Metal", Hub = RGB(226, 36, 48) },
    -- chrome: mirror rim and spokes
    { Id = "RimsChrome", Icon = "\u{1FA9E}", Level = 12, Cost = 900, Color = RGB(214, 218, 226), Material = "Foil", Reflectance = 0.35, Spoke = RGB(236, 240, 246), SpokeMaterial = "Foil", Hub = RGB(60, 64, 76) },
    -- gold: black rim, golden spokes and hub
    { Id = "RimsGold", Icon = "\u{1F947}", Level = 25, Cost = 6000, Color = RGB(26, 24, 22), Material = "Metal", Reflectance = 0.2, Spoke = RGB(246, 194, 56), SpokeMaterial = "Metal", Hub = RGB(246, 194, 56) },
    -- neon: dark rim, glowing spokes and a ring of light
    { Id = "RimsNeon", Icon = "\u{1F4A0}", Level = 35, Cost = 20000, Color = RGB(16, 22, 34), Material = "SmoothPlastic", Spoke = RGB(0, 226, 255), SpokeMaterial = "Neon", Hub = RGB(16, 22, 34), Lip = RGB(0, 226, 255) },
}

-- Pass-only cosmetics (Shared/Monetization): Pass = the game pass that gives them. They
-- can't be bought with game money; MonetizationService puts them in data.Owned.
table.insert(Gear.Nametags, { Id = "TagVip", Icon = "\u{1F451}", Level = 1, Cost = 0, Pass = "VIP", Text = "\u{1F451} VIP", Colors = { RGB(255, 236, 120), RGB(255, 160, 20) }, Effect = "Shine", Glow = true, Pulse = true })
table.insert(Gear.Nametags, { Id = "TagTycoon", Icon = "\u{1F308}", Level = 1, Cost = 0, Pass = "TycoonStyle", Text = "\u{1F4B0} TYCOON", Effect = "Rainbow", Glow = true, Pulse = true, Sparkle = true })
table.insert(Gear.Trails, { Id = "TrailVip", Icon = "\u{1F451}", Level = 1, Cost = 0, Pass = "VIP", Colors = { RGB(255, 246, 170), RGB(255, 196, 40), RGB(230, 130, 0) }, Flair = 3 })
table.insert(Gear.Trails, { Id = "TrailTycoon", Icon = "\u{1F4AB}", Level = 1, Cost = 0, Pass = "TycoonStyle", Colors = { RGB(255, 80, 220), RGB(120, 90, 255), RGB(0, 220, 255), RGB(120, 255, 160) }, Flair = 3 })
table.insert(Gear.Paints, { Id = "PaintDiamond", Icon = "\u{1F48E}", Level = 1, Cost = 0, Pass = "TycoonStyle", Color = RGB(150, 230, 255), Material = "Foil", Reflectance = 0.45, Rainbow = true })
table.insert(Gear.Glows, { Id = "GlowTycoon", Icon = "\u{1F4AB}", Level = 1, Cost = 0, Pass = "TycoonStyle", Color = RGB(255, 80, 220), Rainbow = true })
table.insert(Gear.Themes, { Id = "ThemeVip", Icon = "\u{1F451}", Level = 1, Cost = 0, Pass = "VIP", Colors = {
    Accent = RGB(255, 208, 64), AccentDeep = RGB(190, 120, 255), OnAccent = RGB(32, 18, 0),
    Background = RGB(10, 6, 18), Surface = RGB(17, 10, 30), Card = RGB(28, 16, 48), CardStroke = RGB(140, 104, 44), Tile = RGB(42, 26, 68), TileHover = RGB(56, 34, 88) } })
for _, uniform in Gear.VipUniforms do
    uniform.Pass = "VIP"
end

--[[
    Pets follow the warden around (Client/Controllers/PetController draws every player's pet
    from the player attribute Pet, set by CosmeticService). Look = a builder in Shared/PetModels.
    While the pet is out, Bonus.Value is added to the Bonus.Stat stat (CosmeticService).
    Tier only colours the card. Flying pets hover at shoulder height.
    Exclusive: "Store" = a Robux product (Shared/Monetization, Items), "Parkour" = the Sky
    Runner reward (ParkourService), "Code" = only from redeem codes (CodeService).
]]
Gear.PetTiers = {
    Common = RGB(170, 180, 196),
    Rare = RGB(80, 170, 255),
    Epic = RGB(185, 105, 255),
    Legendary = RGB(255, 190, 40),
    Mythic = RGB(255, 80, 150),
}
Gear.Pets = {
    { Id = "PetNone", Icon = "\u{1F6AB}", Level = 1, Cost = 0, None = true },
    { Id = "PetCone", Icon = "\u{1F6A7}", Level = 2, Cost = 600, Look = "Cone", Tier = "Common", Bonus = { Stat = "XpGain", Value = 0.03 } },
    { Id = "PetPigeon", Icon = "\u{1F426}", Level = 6, Cost = 2500, Look = "Pigeon", Tier = "Common", Flying = true, Bonus = { Stat = "WalkSpeed", Value = 0.03 } },
    { Id = "PetPup", Icon = "\u{1F436}", Level = 12, Cost = 9000, Look = "Pup", Tier = "Rare", Bonus = { Stat = "Luck", Value = 0.06 } },
    { Id = "PetCat", Icon = "\u{1F431}", Level = 20, Cost = 30000, Look = "Cat", Tier = "Rare", Bonus = { Stat = "XpGain", Value = 0.08 } },
    { Id = "PetBot", Icon = "\u{1F916}", Level = 30, Cost = 120000, Look = "Bot", Tier = "Epic", Flying = true, Bonus = { Stat = "TicketReward", Value = 0.05 } },
    -- Robux pets: the store's Pets section
    { Id = "PetDragon", Icon = "\u{1F409}", Level = 1, Cost = 0, Exclusive = "Store", Look = "Dragon", Tier = "Legendary", Flying = true, Bonus = { Stat = "TicketReward", Value = 0.10 } },
    { Id = "PetUnicorn", Icon = "\u{1F984}", Level = 1, Cost = 0, Exclusive = "Store", Look = "Unicorn", Tier = "Legendary", Bonus = { Stat = "Luck", Value = 0.25 } },
    { Id = "PetPhoenix", Icon = "\u{1F525}", Level = 1, Cost = 0, Exclusive = "Store", Look = "Phoenix", Tier = "Mythic", Flying = true, Bonus = { Stat = "TicketReward", Value = 0.15 } },
    -- earned, never sold
    { Id = "PetEagle", Icon = "\u{1F985}", Level = 1, Cost = 0, Exclusive = "Parkour", Look = "Eagle", Tier = "Epic", Flying = true, Bonus = { Stat = "WalkSpeed", Value = 0.08 } },
    { Id = "PetGhost", Icon = "\u{1F47B}", Level = 1, Cost = 0, Exclusive = "Code", Look = "Ghost", Tier = "Epic", Flying = true, Bonus = { Stat = "XpGain", Value = 0.10 } },
}

-- Auras: particles around the warden (CosmeticService). Style picks the effect.
Gear.Auras = {
    { Id = "AuraNone", Icon = "\u{1F6AB}", Level = 1, Cost = 0, None = true },
    { Id = "AuraSparkle", Icon = "\u{2728}", Level = 4, Cost = 1500, Style = "Sparkle", Colors = { RGB(255, 240, 150), RGB(255, 190, 60) } },
    { Id = "AuraBubbles", Icon = "\u{1FAE7}", Level = 10, Cost = 6000, Style = "Bubbles", Colors = { RGB(150, 230, 255), RGB(90, 150, 255) } },
    { Id = "AuraFire", Icon = "\u{1F525}", Level = 18, Cost = 20000, Style = "Fire", Colors = { RGB(255, 220, 80), RGB(255, 80, 20) } },
    { Id = "AuraLightning", Icon = "\u{26A1}", Level = 28, Cost = 70000, Style = "Lightning", Colors = { RGB(200, 240, 255), RGB(80, 140, 255) } },
    { Id = "AuraMoney", Icon = "\u{1F4B8}", Level = 1, Cost = 0, Exclusive = "Store", Style = "Money", Colors = { RGB(90, 255, 140), RGB(255, 215, 70) } },
    { Id = "AuraGalaxy", Icon = "\u{1F30C}", Level = 1, Cost = 0, Exclusive = "Store", Style = "Galaxy", Colors = { RGB(255, 110, 230), RGB(120, 80, 255), RGB(60, 200, 255) } },
    { Id = "AuraSky", Icon = "\u{2601}\u{FE0F}", Level = 1, Cost = 0, Exclusive = "Parkour", Style = "Sky", Colors = { RGB(255, 255, 255), RGB(170, 220, 255) } },
}

-- Sky Runner (parkour) and code rewards in the older slots
table.insert(Gear.Nametags, { Id = "TagSkyRunner", Icon = "\u{1F3D9}\u{FE0F}", Level = 1, Cost = 0, Exclusive = "Parkour", Text = "\u{2601}\u{FE0F} SKY RUNNER", Colors = { RGB(255, 255, 255), RGB(110, 190, 255) }, Effect = "Wave", Glow = true })
table.insert(Gear.Nametags, { Id = "TagInsider", Icon = "\u{1F39F}\u{FE0F}", Level = 1, Cost = 0, Exclusive = "Code", Text = "INSIDER", Colors = { RGB(120, 255, 200), RGB(30, 160, 120) }, Effect = "Shine", Glow = true })
table.insert(Gear.Trails, { Id = "TrailSky", Icon = "\u{2601}\u{FE0F}", Level = 1, Cost = 0, Exclusive = "Parkour", Colors = { RGB(255, 255, 255), RGB(160, 215, 255), RGB(80, 150, 255) }, Flair = 2 })
table.insert(Gear.Trails, { Id = "TrailCandy", Icon = "\u{1F36C}", Level = 1, Cost = 0, Exclusive = "Code", Colors = { RGB(255, 120, 180), RGB(255, 255, 255), RGB(120, 220, 255) }, Flair = 2 })
-- Uncle's secrets (Config.Secrets, SecretService): only found at the office
table.insert(Gear.Nametags, { Id = "TagTreasure", Icon = "\u{1F5DD}\u{FE0F}", Level = 1, Cost = 0, Exclusive = "Secret", Text = "\u{1F5DD}\u{FE0F} TREASURE HUNTER", Colors = { RGB(255, 226, 120), RGB(200, 130, 30) }, Effect = "Shine", Glow = true })
table.insert(Gear.Auras, { Id = "AuraGold", Icon = "\u{1F4B0}", Level = 1, Cost = 0, Exclusive = "Secret", Style = "Sparkle", Colors = { RGB(255, 236, 140), RGB(255, 170, 30), RGB(255, 255, 255) } })

-- slot -> list, and the free item each slot starts with (nil = nothing in use)
Gear.Cosmetics = {
    { Slot = "Nametag", List = Gear.Nametags, Default = "TagWarden" },
    { Slot = "Theme", List = Gear.Themes, Default = "ThemeClassic" },
    { Slot = "Trail", List = Gear.Trails, Default = "TrailNone" },
    { Slot = "Paint", List = Gear.Paints, Default = "PaintStock" },
    { Slot = "Glow", List = Gear.Glows, Default = "GlowNone" },
    { Slot = "Rims", List = Gear.Rims, Default = "RimsStock" },
    { Slot = "Pet", List = Gear.Pets, Default = "PetNone" },
    { Slot = "Aura", List = Gear.Auras, Default = "AuraNone" },
}
Gear.CarSlots = { Car = true, Paint = true, Glow = true, Rims = true } -- changing one rebuilds the car

Gear.byId = {}
for _, car in Gear.Cars do
    car.Slot = "Car"
    Gear.byId[car.Id] = car
end
for _, uniform in Gear.Uniforms do
    uniform.Slot = "Uniform"
    Gear.byId[uniform.Id] = uniform
end
for _, cosmetic in Gear.Cosmetics do
    for _, item in cosmetic.List do
        item.Slot = cosmetic.Slot
        Gear.byId[item.Id] = item
    end
end

-- Owns it, or it is free for everyone (pass and exclusive items cost 0 but must be given).
function Gear.isOwned(owned, id)
    local item = Gear.byId[id]
    return item ~= nil and ((owned and owned[id] ~= nil) or (item.Cost == 0 and not item.Pass and not item.Exclusive))
end

-- What is in use in a slot (with the slot's free default).
function Gear.equippedIn(equipped, slot)
    local id = equipped and equipped[slot]
    if id and Gear.byId[id] then
        return Gear.byId[id]
    end
    for _, cosmetic in Gear.Cosmetics do
        if cosmetic.Slot == slot then
            return Gear.byId[cosmetic.Default]
        end
    end
    return nil
end

return Gear
