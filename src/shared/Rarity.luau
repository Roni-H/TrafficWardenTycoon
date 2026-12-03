--!nonstrict
--[[
    Rarity - how rare a parked violation car is: "1 in N".

    Every car rolls once when it spawns (ViolationService). The rarer the car, the more its
    ticket pays, the more XP it gives and the fancier it looks: Rare cars get trim, Ultra
    Rare and Legendary get the muscle body with neon, Exotic and up are supercars with glow,
    particles and (from Impossible) rainbow paint. Tag above the car: name + "1 in 10,000".

        Rarity.roll(luck, random) -> tier       luck = the Luck stat (1 = normal odds)
        Rarity.byId[id] -> tier
        Rarity.chanceText(tier.Chance) -> "1 in 10,000"

    Chance: tier-or-better appears with probability luck / Chance.
    Names are texts rarity.<Id>. Studio test hook: Player attribute DevRarity = "<Id>".
]]

local RGB = Color3.fromRGB

local Rarity = {}

-- Reward / Xp multiply the ticket. Clear = bonus money for correctly clearing such a car
-- when it is parked legally (rare cars should never feel wasted).
-- Look: nil (normal car), "Trim", "Neon", "Gold", "Super". Rainbow: paint cycles colours.
-- Odds: big "1 in N" numbers feel better than small ones, so even Rare is 1 in 100 (a
-- quarter of all cars are Common, everything above that is a real find). The rewards climb
-- with it, but the rare tiers are so rare that the expected pay per car stays ~1.25x a
-- Basic: a Mythic is a great find, not a jackpot that breaks the economy.
Rarity.Tiers = {
    { Id = "Basic", Chance = 1, Reward = 1, Xp = 1, Color = RGB(200, 204, 212) },
    { Id = "Common", Chance = 4, Reward = 1.8, Xp = 1.1, Clear = 10, Color = RGB(214, 220, 230), Color2 = RGB(150, 160, 176), Distance = 45 },
    { Id = "Rare", Chance = 100, Reward = 4, Xp = 1.4, Clear = 40, Color = RGB(70, 160, 255), Color2 = RGB(40, 90, 220), Look = "Trim", Distance = 90 },
    { Id = "UltraRare", Chance = 500, Reward = 7, Xp = 1.7, Clear = 80, Color = RGB(186, 100, 255), Color2 = RGB(110, 40, 230), Look = "Neon", Distance = 160 },
    { Id = "Legendary", Chance = 2500, Reward = 12, Xp = 2.2, Clear = 150, Color = RGB(255, 206, 60), Color2 = RGB(255, 130, 20), Look = "Gold", Distance = 320 },
    { Id = "Exotic", Chance = 10000, Reward = 25, Xp = 2.8, Clear = 300, Color = RGB(60, 255, 170), Color2 = RGB(0, 180, 255), Look = "Super", Distance = 600, Announce = true },
    { Id = "Impossible", Chance = 50000, Reward = 50, Xp = 3.5, Clear = 600, Color = RGB(255, 60, 90), Color2 = RGB(160, 0, 255), Look = "Super", Rainbow = true, Distance = 900, Announce = true },
    { Id = "Mythic", Chance = 250000, Reward = 100, Xp = 4.5, Clear = 1200, Color = RGB(255, 90, 220), Color2 = RGB(90, 60, 255), Look = "Super", Rainbow = true, Distance = 1200, Announce = true },
    { Id = "Divine", Chance = 1000000, Reward = 200, Xp = 6, Clear = 2400, Color = RGB(255, 250, 210), Color2 = RGB(255, 200, 80), Look = "Super", Rainbow = true, Distance = 1500, Announce = true },
    { Id = "Celestial", Chance = 5000000, Reward = 400, Xp = 8, Clear = 4500, Color = RGB(140, 230, 255), Color2 = RGB(80, 90, 255), Look = "Super", Rainbow = true, Distance = 2000, Announce = true },
    { Id = "Cosmic", Chance = 25000000, Reward = 800, Xp = 10, Clear = 9000, Color = RGB(120, 60, 255), Color2 = RGB(255, 60, 200), Look = "Super", Rainbow = true, Distance = 2500, Announce = true },
    { Id = "Eternal", Chance = 100000000, Reward = 1500, Xp = 12, Clear = 18000, Color = RGB(255, 255, 255), Color2 = RGB(255, 215, 0), Look = "Super", Rainbow = true, Distance = 3000, Announce = true },
    { Id = "Infinity", Chance = 1000000000, Reward = 3000, Xp = 15, Clear = 40000, Color = RGB(0, 0, 0), Color2 = RGB(255, 255, 255), Look = "Super", Rainbow = true, Distance = 4000, Announce = true },
}

Rarity.byId = {}
for index, tier in Rarity.Tiers do
    tier.Index = index
    Rarity.byId[tier.Id] = tier
end
Rarity.Basic = Rarity.Tiers[1]

function Rarity.roll(luck: number?, random: Random?)
    local u = (random or Random.new()):NextNumber()
    if u <= 0 then
        u = 1e-15
    end
    local value = math.max(luck or 1, 0.01) / u
    for index = #Rarity.Tiers, 1, -1 do
        local tier = Rarity.Tiers[index]
        if value >= tier.Chance then
            return tier
        end
    end
    return Rarity.Basic
end

local SUFFIXES = { { 1e12, "T" }, { 1e9, "B" }, { 1e6, "M" }, { 1e3, "K" } }

-- 10 -> "10", 10000 -> "10K", 1000000 -> "1M"
function Rarity.shortNumber(n: number): string
    for _, entry in SUFFIXES do
        if n >= entry[1] then
            local value = n / entry[1]
            return (if value % 1 == 0 then tostring(math.floor(value)) else string.format("%.1f", value)) .. entry[2]
        end
    end
    return tostring(math.floor(n))
end

-- 2500 -> "2,500": every digit shows (a long number looks as rare as it is)
local function withCommas(n: number): string
    local text = tostring(math.floor(n))
    local result = string.reverse((string.gsub(string.reverse(text), "(%d%d%d)", "%1,")))
    return (string.gsub(result, "^,", ""))
end

-- "1 in 2,500", "1 in 1,000,000"; beyond ten million the short form ("1 in 25M") so the
-- tag above the car stays readable
function Rarity.chanceText(chance: number): string
    if chance >= 1e7 then
        return "1 in " .. Rarity.shortNumber(chance)
    end
    return "1 in " .. withCommas(chance)
end

-- Gradient for tags and UI: Color -> Color2.
function Rarity.gradient(tier)
    return ColorSequence.new(tier.Color, tier.Color2 or tier.Color)
end

return Rarity
