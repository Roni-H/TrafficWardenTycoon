--!nonstrict
--[[
    Monetization - everything sold for Robux (the Store window, MonetizationService).
    The Store is one long scroll in this order; the tabs jump to a section:

      Featured   bundles (developer products): cash + a money boost + a car / levels
      Passes     game passes, bought once, forever: money / luck / speed / quest perks,
                 offline earnings, exclusive cosmetics (Gear items with Pass = <pass id>)
      Boosts     developer products: timed boosts (counted in play time)
      Server     developer products that help everyone on the server
      Extras     Legendary cars and level skips
      Cash       developer products: minutes of income, plus a free claim on a cooldown

    "Income" = what the warden earns per minute at their level plus their staff's income
    (Monetization.incomePerMinute), so a pack is worth the same play time at every level.

    Boost kinds: Money (EconomyService.addBoost), Staff (EmployeeOutput), Walk (WalkSpeed),
    Luck (Luck), Xp (XpGain). Multiplier 2 = twice as much while it runs.

    Put the real ids here once the passes / products exist on the Creator Hub (Monetization).
    While an id is 0, buying it in Studio grants it for free (testing); in a live server the
    item says "coming soon". Texts: store.<Id>.name / .desc, generated ones in StoreController.
]]

local Locale = require(script.Parent:WaitForChild("Locale"))
local S = require(script.Parent:WaitForChild("GameSettings")) -- the easy knobs

local RGB = Color3.fromRGB
local K = Locale.token

local Monetization = {}

-- Pets = Robux pets and auras (Gear items with Exclusive = "Store"); Codes = the redeem code
-- box (CodeService), not a product.
Monetization.Sections = { "Featured", "Pets", "Passes", "Boosts", "Server", "Extras", "Cash", "Codes" }
-- tab -> the section it scrolls to
Monetization.Tabs = { "Featured", "Pets", "Passes", "Boosts", "Cash", "Codes" }

-- Game passes. Style: how the card looks (Hero = big gold card, Vip = card with the car,
-- Wide = big coloured row, Row = list row with a FOREVER tag).
Monetization.Passes = {
    { Id = "DoubleMoney", PassId = 2105260831, Robux = 399, Icon = "2x", Color = RGB(255, 196, 61), Style = "Hero",
        Money = 2 }, -- tickets, staff and offline pay
    { Id = "VIP", PassId = 2107474419, Robux = 299, Icon = "\u{1F451}", Color = RGB(150, 110, 255), Style = "Vip",
        Money = 1.2, Luck = 0.25, Car = "VipViper" }, -- + gold VIP chat tag, VIP tag, clothes, trail, theme
    { Id = "FastWarden", PassId = 2107792368, Robux = 99, Icon = "\u{1F45F}", Color = RGB(90, 140, 255), Style = "Wide",
        WalkSpeed = 1 },
    { Id = "DoubleLuck", PassId = 2104042876, Robux = 99, Icon = "\u{1F340}", Color = RGB(255, 205, 60), Style = "Row",
        Luck = 0.8 }, -- Rare cars 1 % -> 1.8 %
    { Id = "ChiefOffice", PassId = 2105260832, Robux = 129, Icon = "\u{1F4BC}", Color = RGB(170, 110, 255), Style = "Row",
        Quests = 4, SkipSeconds = 30 }, -- normally 3 quick tasks and a skip a minute (GoalService)
    { Id = "OfflineEarnings", PassId = 2104066856, Robux = 1999, Icon = "\u{1F319}", Color = RGB(60, 200, 230), Style = "Row",
        Offline = true },
    { Id = "TycoonStyle", PassId = 2105362850, Robux = 299, Icon = "\u{1F3A8}", Color = RGB(170, 110, 255), Style = "Row" }, -- cosmetics only
}

-- Developer products. Cash = minutes of income. Boosts = timed boosts. Car = an exclusive
-- Gear car. Levels = instant level-ups. Legendary = the next N cars near you are Legendary.
-- Server = a money boost for everyone (OwnMinutes for the buyer). Rain = minutes of income
-- for everyone (OwnMinutes for the buyer). Free = a free claim every FreeCooldownMinutes.
-- Tag: a badge (store.tag.<Tag>). Theme: the colours of a Featured pack card.
Monetization.Products = {
    -- Featured
    { Id = "ProPack", Section = "Featured", ProductId = 3738251309, Robux = 199, Tag = "best", Theme = "Blue", Art = "\u{1F4B5}",
        Cash = 120, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 60 } } },
    { Id = "UltraPack", Section = "Featured", ProductId = 3738251698, Robux = 799, Tag = "exclusive", Theme = "Red", Art = "\u{1F3CE}\u{FE0F}",
        Cash = 360, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 180 } }, Car = "UltraGT" },
    { Id = "PromotionPack", Section = "Featured", ProductId = 3738251785, Robux = 199, Tag = "new", Theme = "Gold", Art = "\u{1F4BC}",
        Cash = 60, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 120 } }, Levels = 2 },
    { Id = "LegendPetPack", Section = "Featured", ProductId = 3738251869, Robux = 399, Tag = "new", Theme = "Purple", Art = "\u{1F984}",
        Cash = 120, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 60 } }, Items = { "PetUnicorn", "AuraGalaxy" } },

    -- Pets and auras. Items = Gear ids given once; a product that is only Items can't be
    -- bought again once they are all owned.
    { Id = "PetDragon", Section = "Pets", ProductId = 3738251956, Robux = 149, Tag = "bestseller", Items = { "PetDragon" } },
    { Id = "PetUnicorn", Section = "Pets", ProductId = 3738252038, Robux = 249, Items = { "PetUnicorn" } },
    { Id = "PetPhoenix", Section = "Pets", ProductId = 3738252110, Robux = 449, Tag = "exclusive", Items = { "PetPhoenix" } },
    { Id = "AuraMoney", Section = "Pets", ProductId = 3738252183, Robux = 99, Items = { "AuraMoney" } },
    { Id = "AuraGalaxy", Section = "Pets", ProductId = 3738252500, Robux = 149, Items = { "AuraGalaxy" } },

    -- Boosts
    { Id = "PatrolPack", Section = "Boosts", ProductId = 3738252569, Robux = 49, Tag = "bestseller", Icon = "\u{26A1}", Color = RGB(255, 205, 60),
        Boosts = {
            { Kind = "Money", Multiplier = 2, Minutes = 20 },
            { Kind = "Staff", Multiplier = 2, Minutes = 20 },
            { Kind = "Walk", Multiplier = 2, Minutes = 20 },
        } },
    { Id = "TycoonPack", Section = "Boosts", ProductId = 3738252652, Robux = 149, Tag = "all5", Icon = "\u{26A1}", Color = RGB(170, 110, 255),
        Boosts = {
            { Kind = "Money", Multiplier = 2, Minutes = 60 },
            { Kind = "Staff", Multiplier = 2, Minutes = 60 },
            { Kind = "Walk", Multiplier = 2, Minutes = 60 },
            { Kind = "Luck", Multiplier = 2, Minutes = 60 },
            { Kind = "Xp", Multiplier = 2, Minutes = 60 },
        } },
    { Id = "Money5", Section = "Boosts", ProductId = 3738252735, Robux = 5, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 5 } } },
    { Id = "Money60", Section = "Boosts", ProductId = 3738252845, Robux = 25, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 60 } } },
    { Id = "Money360", Section = "Boosts", ProductId = 3738252928, Robux = 79, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 360 } } },
    { Id = "Money1440", Section = "Boosts", ProductId = 3738253033, Robux = 129, Boosts = { { Kind = "Money", Multiplier = 2, Minutes = 1440 } } },
    { Id = "Walk5", Section = "Boosts", ProductId = 3738253399, Robux = 19, Boosts = { { Kind = "Walk", Multiplier = 2, Minutes = 5 } } },
    { Id = "Staff5", Section = "Boosts", ProductId = 3738253487, Robux = 19, Boosts = { { Kind = "Staff", Multiplier = 2, Minutes = 5 } } },
    { Id = "Xp10", Section = "Boosts", ProductId = 3738253531, Robux = 19, Boosts = { { Kind = "Xp", Multiplier = 2, Minutes = 10 } } },

    -- For the whole server
    { Id = "Payday", Section = "Server", ProductId = 3738253575, Robux = 49, Icon = "\u{26A1}", Color = RGB(255, 205, 60),
        Server = { Kind = "Money", Multiplier = 2, Minutes = 10, OwnMinutes = 30 } },
    { Id = "MoneyRain", Section = "Server", ProductId = 3738253630, Robux = 99, Icon = "\u{1F4B8}", Color = RGB(62, 218, 134),
        Rain = { Minutes = 5, OwnMinutes = 15 } },

    -- Extras
    { Id = "LegendaryCar", Section = "Extras", ProductId = 3738253692, Robux = 49, Icon = "\u{1F31F}", Color = RGB(255, 170, 40), Legendary = 1 },
    { Id = "Level1", Section = "Extras", ProductId = 3738253749, Robux = 39, Icon = "\u{2B06}\u{FE0F}", Color = RGB(60, 200, 230), Levels = 1 },
    { Id = "Level4", Section = "Extras", ProductId = 3738254023, Robux = 99, Icon = "\u{23EB}", Color = RGB(60, 200, 230), Levels = 4 },

    -- Cash packs (the save % is worked out against the first pack)
    { Id = "Cash30", Section = "Cash", ProductId = 3738254083, Robux = 59, Cash = 30 },
    { Id = "Cash60", Section = "Cash", ProductId = 3738254146, Robux = 99, Cash = 60 },
    { Id = "Cash180", Section = "Cash", ProductId = 3738254205, Robux = 249, Cash = 180 },
    { Id = "Cash360", Section = "Cash", ProductId = 3738254281, Robux = 499, Cash = 360 },
    { Id = "Cash720", Section = "Cash", ProductId = 3738254351, Robux = 999, Cash = 720 },
    { Id = "FreeCash", Section = "Cash", ProductId = 0, Robux = 0, Cash = 0.5, Free = true },
}

Monetization.FreeCooldownMinutes = 15

-- What one minute of play is worth: the warden's own tickets (grows with the level) plus the
-- staff on duty (GoalService.income).
Monetization.BaseIncome = 120 -- $ per minute at level 1
Monetization.LevelScale = 0.25 -- +25 % of BaseIncome per level

-- Offline earnings: hired staff keep working while you are away, at a share of their normal
-- net income (CompanyService.payOffline), shown on the "while you were away" card.
Monetization.Offline = {
    FreeShare = S.OfflineShare, FreeHours = S.OfflineHours, -- everyone: -70 %
    PassShare = S.PassOfflineShare, PassHours = S.PassOfflineHours, -- with the OfflineEarnings pass
    MinMinutes = 5,
}

-- Quick tasks (GoalService) without / with the ChiefOffice pass.
Monetization.Quests = { Count = 3, SkipSeconds = 60 }

-- "Don't go yet!": Esc (the Roblox menu) opens a free money boost once per UTC day
-- (StayOfferController, MonetizationService). Its worth = income per minute x the extra.
Monetization.StayOffer = {
    Multiplier = S.StayOfferMultiplier,
    Minutes = S.StayOfferMinutes,
    MinPlayMinutes = S.StayOfferMinPlayMinutes,
}

Monetization.BoostKinds = { "Money", "Staff", "Walk", "Luck", "Xp" }
-- the stat each StoreBoosts kind adds to (Money is EconomyService's own boost)
Monetization.BoostStat = { Staff = "EmployeeOutput", Walk = "WalkSpeed", Luck = "Luck", Xp = "XpGain" }

Monetization.byId = {}
for _, pass in Monetization.Passes do
    pass.IsPass = true
    pass.Section = "Passes"
    Monetization.byId[pass.Id] = pass
end
for _, product in Monetization.Products do
    Monetization.byId[product.Id] = product
end

function Monetization.incomePerMinute(level, staffIncome)
    local own = Monetization.BaseIncome * (1 + ((level or 1) - 1) * Monetization.LevelScale)
    return math.floor(own + math.max(staffIncome or 0, 0) + 0.5)
end

-- Cash for `minutes` of income, rounded to a tidy number.
function Monetization.cashFor(minutes, perMinute)
    local amount = (minutes or 0) * (perMinute or Monetization.BaseIncome)
    if amount >= 10000 then
        return math.floor(amount / 100 + 0.5) * 100
    elseif amount >= 1000 then
        return math.floor(amount / 10 + 0.5) * 10
    end
    return math.floor(amount + 0.5)
end

-- "30 seconds", "20 min", "1 hour", "6 hours", "1 day" (a Locale token).
function Monetization.timeToken(minutes)
    if minutes < 1 then
        return K("store.time.sec", { n = math.floor(minutes * 60 + 0.5) })
    elseif minutes < 60 then
        return K("store.time.min", { n = minutes })
    elseif minutes < 1440 then
        return if minutes == 60 then K("store.time.hour") else K("store.time.hours", { n = math.floor(minutes / 60) })
    end
    return if minutes == 1440 then K("store.time.day") else K("store.time.days", { n = math.floor(minutes / 1440) })
end

-- A product that gives nothing but Items, and the player already has them all.
function Monetization.itemsOwned(item, owned)
    if not item.Items or item.Cash or item.Boosts or item.Levels or item.Legendary or item.Car then
        return false
    end
    for _, id in item.Items do
        if not (owned and owned[id]) then
            return false
        end
    end
    return true
end

-- How much cheaper per minute a cash pack is than the first one (0..1).
function Monetization.saving(item)
    local base = Monetization.byId.Cash30
    if not item.Cash or item.Free or item == base then
        return 0
    end
    return math.max(1 - (item.Robux / item.Cash) / (base.Robux / base.Cash), 0)
end

return Monetization
