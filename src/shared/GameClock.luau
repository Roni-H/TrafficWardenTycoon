--!nonstrict
--[[
    GameClock - the one clock of the game, the same on every server and client.
    A game day lasts Config.Company.DayLengthMinutes of real time. Timestamps stored in
    data are unix seconds; format them with GameClock.text(timestamp).
]]

local Workspace = game:GetService("Workspace")

local Config = require(script.Parent.Config)
local Locale = require(script.Parent.Locale)

local DAY_SECONDS = Config.Company.DayLengthMinutes * 60

local GameClock = {}

-- Unix seconds. Synchronised with the server, unlike os.time() on a client.
function GameClock.unix(): number
    return Workspace:GetServerTimeNow()
end

function GameClock.at(unix: number)
    local day = unix // DAY_SECONDS
    local hours = (unix % DAY_SECONDS) / DAY_SECONDS * 24
    return {
        Day = day,
        Weekday = day % 7 + 1, -- 1 = Monday ... 7 = Sunday
        Hour = math.floor(hours),
        Minute = math.floor((hours % 1) * 60),
        Hours = hours, -- 0-24 with decimals, for Lighting.ClockTime
    }
end

function GameClock.now()
    return GameClock.at(GameClock.unix())
end

-- "14:05"
function GameClock.time(clock): string
    return string.format("%02d:%02d", clock.Hour, clock.Minute)
end

-- "Mon 14:05" in the current language, for a stored timestamp (or now).
function GameClock.text(unix: number?): string
    local clock = GameClock.at(unix or GameClock.unix())
    return Locale.get("weekday.short." .. clock.Weekday) .. " " .. GameClock.time(clock)
end

return GameClock
