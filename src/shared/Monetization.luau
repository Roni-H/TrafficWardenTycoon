--!nonstrict
--[[
    Monetization - everything sold for Robux (the Store window, MonetizationService).

      Passes    game passes, bought once, forever: money / luck / speed multipliers, offline
                earnings, exclusive cosmetics (Gear items with Pass = <pass id>)
      Cash      developer products: a pile of money that grows with the player's level
      Boosts    developer products: x money or x luck for some minutes of play time, or a
                guaranteed rare car next to you

    Put the real ids here once the passes / products exist on the Creator Hub (Monetization).
    While an id is 0, buying it in Studio grants it for free (testing); in a live server the
    item says "coming soon".
    Names / descriptions are texts store.<Id>.name / .desc.
]]

local Monetization = {}

Monetization.Passes = {
    { Id = "VIP", PassId = 0, Robux = 399, Icon = "\u{1F451}", Color = Color3.fromRGB(255, 205, 60),
        Money = 1.25, Luck = 0.25, DailyBonus = 0.5 }, -- + VIP tag, VIP clothes, VIP trail
    { Id = "DoubleMoney", PassId = 0, Robux = 499, Icon = "\u{1F4B8}", Color = Color3.fromRGB(62, 218, 134), Money = 2 },
    { Id = "DoubleLuck", PassId = 0, Robux = 349, Icon = "\u{1F340}", Color = Color3.fromRGB(120, 230, 120), Luck = 1 },
    { Id = "OfflineEarnings", PassId = 0, Robux = 299, Icon = "\u{1F4A4}", Color = Color3.fromRGB(110, 160, 255), Offline = true },
    { Id = "FastWarden", PassId = 0, Robux = 149, Icon = "\u{26A1}", Color = Color3.fromRGB(255, 220, 80), WalkSpeed = 0.3 },
    { Id = "TycoonStyle", PassId = 0, Robux = 249, Icon = "\u{1F308}", Color = Color3.fromRGB(255, 110, 200) }, -- cosmetics only
}

-- Money = base amount at level 1; at level L you get Money * (1 + (L - 1) * LevelScale).
Monetization.LevelScale = 0.25
Monetization.Cash = {
    { Id = "CashSmall", ProductId = 0, Robux = 25, Icon = "\u{1F4B5}", Money = 1500 },
    { Id = "CashMedium", ProductId = 0, Robux = 99, Icon = "\u{1F4B0}", Money = 7500, Tag = "popular" },
    { Id = "CashLarge", ProductId = 0, Robux = 249, Icon = "\u{1F3E6}", Money = 22000 },
    { Id = "CashHuge", ProductId = 0, Robux = 699, Icon = "\u{1F48E}", Money = 75000, Tag = "best" },
}

Monetization.Boosts = {
    { Id = "BoostMoney", ProductId = 0, Robux = 49, Icon = "\u{1F4B8}", Kind = "Money", Multiplier = 2, Minutes = 15 },
    { Id = "BoostLuck", ProductId = 0, Robux = 79, Icon = "\u{1F340}", Kind = "Luck", Multiplier = 3, Minutes = 15 },
    { Id = "RareSpawn", ProductId = 0, Robux = 149, Icon = "\u{1F31F}", Kind = "Rare", Rarity = "Legendary" },
}

-- Offline earnings: what the staff earn while you are away (GoalService income per minute).
Monetization.Offline = {
    FreeShare = 0.25, FreeHours = 2, -- everyone
    PassShare = 1, PassHours = 8, -- with the OfflineEarnings pass
    MinMinutes = 5,
}

Monetization.byId = {}
for _, list in { Monetization.Passes, Monetization.Cash, Monetization.Boosts } do
    for _, item in list do
        Monetization.byId[item.Id] = item
        item.IsPass = list == Monetization.Passes
    end
end

function Monetization.cashFor(item, level)
    return math.floor(item.Money * (1 + ((level or 1) - 1) * Monetization.LevelScale) / 100 + 0.5) * 100
end

return Monetization
