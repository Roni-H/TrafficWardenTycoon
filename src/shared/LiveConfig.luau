--!nonstrict
--[[
    LiveConfig - the GameSettings knobs that can be changed live from Creator Hub > Configs
    (Roblox ConfigService), without publishing the place again.

    GameSettings stays the default and Config.luau stays the one place the code reads:
    LiveConfigService (server) reads ConfigService, checks every value against the
    Min / Max below and writes the good ones straight into the Config tables. A missing
    config, a wrong type or an out-of-range value keeps the GameSettings default.

    Knobs with Client = true are also needed on players' devices (the hire fee shown in the
    shop): the server copies the validated values as attributes onto
    ReplicatedStorage.LiveConfig and the client applies them with LiveConfig.listen(). The
    client copy is display only; the server always charges with its own value.

    The config key in Creator Hub is the GameSettings name (case-sensitive), so
    "TicketMoney" in Creator Hub overrides GameSettings.TicketMoney.

    When a change takes effect (Applies):
      "Live"    - from the next use, on every running server (within ~5 min of publishing)
      "Join"    - for players who join after the change (offline pay is paid on join)
      "Cycle"   - from the next city event (the running one keeps its timing)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(script.Parent.Config)
local Monetization = require(script.Parent.Monetization)
local S = require(script.Parent.GameSettings)

local LiveConfig = {}

LiveConfig.FOLDER_NAME = "LiveConfig"

export type Knob = {
    Key: string, -- GameSettings name = Creator Hub config key
    Min: number,
    Max: number,
    Integer: boolean?,
    Client: boolean?, -- the client needs it too (sent as an attribute)
    Applies: string,
    Target: () -> ({ [string]: any }, string), -- the table and field the value is written to
}

-- Ranges are deliberately generous but stop typos (an extra zero, a negative number) from
-- breaking the economy or the servers.
LiveConfig.Knobs = {
    -- money and XP
    { Key = "TicketMoney", Min = 0.1, Max = 10, Applies = "Live", Target = function() return Config.Stats, "TicketReward" end },
    { Key = "XpMultiplier", Min = 0.1, Max = 10, Applies = "Live", Target = function() return Config.Stats, "XpGain" end },
    { Key = "MistakePenalty", Min = 0, Max = 1000, Integer = true, Applies = "Live", Target = function() return Config.Violations, "ComplaintPenalty" end },
    { Key = "LegalCarChance", Min = 0, Max = 0.8, Applies = "Live", Target = function() return Config.Violations, "LegalCarChance" end },
    -- parked cars (performance: CarsMax is capped well below what a phone can't draw)
    { Key = "CarsBase", Min = 0, Max = 60, Integer = true, Applies = "Live", Target = function() return Config.Violations, "BaseCount" end },
    { Key = "CarsPerPlayer", Min = 0, Max = 20, Integer = true, Applies = "Live", Target = function() return Config.Violations, "PerPlayer" end },
    { Key = "CarsMax", Min = 10, Max = 120, Integer = true, Applies = "Live", Target = function() return Config.Violations, "MaxCount" end },
    { Key = "CarsNearPlayer", Min = 0, Max = 12, Integer = true, Applies = "Live", Target = function() return Config.Violations, "NearCount" end },
    { Key = "CarLifetimeSeconds", Min = 60, Max = 1200, Applies = "Live", Target = function() return Config.Violations, "ExpireSeconds" end },
    -- office staff
    { Key = "StaffOutput", Min = 0.1, Max = 10, Applies = "Live", Target = function() return Config.Stats, "EmployeeOutput" end },
    { Key = "StaffTicketsPerHour", Min = 0.1, Max = 10, Applies = "Live", Target = function() return Config.Company, "BaseTicketsPerHour" end },
    { Key = "HireCost", Min = 0, Max = 1e6, Integer = true, Client = true, Applies = "Live", Target = function() return Config.Company, "HireCost" end },
    { Key = "HireCostGrowth", Min = 1, Max = 5, Client = true, Applies = "Live", Target = function() return Config.Company, "HireCostGrowth" end },
    -- offline earnings
    { Key = "OfflineShare", Min = 0, Max = 1, Applies = "Join", Target = function() return Monetization.Offline, "FreeShare" end },
    { Key = "OfflineHours", Min = 0, Max = 12, Applies = "Join", Target = function() return Monetization.Offline, "FreeHours" end },
    -- drivers
    { Key = "RunnerChance", Min = 0, Max = 0.5, Applies = "Live", Target = function() return Config.Drivers.Runner, "Chance" end },
    { Key = "ExcuseChance", Min = 0, Max = 0.5, Applies = "Live", Target = function() return Config.Drivers.Excuse, "Chance" end },
    -- city events
    { Key = "EventEverySeconds", Min = 120, Max = 3600, Applies = "Cycle", Target = function() return Config.Events, "IntervalSeconds" end },
    { Key = "EventLastsSeconds", Min = 30, Max = 1800, Applies = "Cycle", Target = function() return Config.Events, "DurationSeconds" end },
} :: { Knob }

local byKey = {}
for _, knob in LiveConfig.Knobs do
    byKey[knob.Key] = knob
end

-- The GameSettings value, i.e. what the knob falls back to.
function LiveConfig.default(key: string): number?
    return S[key]
end

-- A clean number for this knob, or nil (then the default is used). Never trusts its input:
-- it is used on values from ConfigService and on attributes the client reads.
function LiveConfig.validate(key: string, value: any): number?
    local knob = byKey[key]
    if not knob or type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
        return nil
    end
    if knob.Integer then
        value = math.floor(value + 0.5)
    end
    if value < knob.Min or value > knob.Max then
        return nil
    end
    return value
end

-- Writes value (or the default when nil) into the Config table. Returns the value in use.
function LiveConfig.apply(key: string, value: number?): number?
    local knob = byKey[key]
    if not knob then
        return nil
    end
    local final = if value ~= nil then value else LiveConfig.default(key)
    local target, field = knob.Target()
    if target and final ~= nil then
        target[field] = final
    end
    return final
end

function LiveConfig.get(key: string)
    return byKey[key]
end

-- Client: apply the server's validated values for the Client knobs and follow changes.
function LiveConfig.listen()
    task.spawn(function()
        local folder = ReplicatedStorage:WaitForChild(LiveConfig.FOLDER_NAME, 30)
        if not folder then
            return
        end
        for _, knob in LiveConfig.Knobs do
            if knob.Client then
                local function update()
                    LiveConfig.apply(knob.Key, LiveConfig.validate(knob.Key, folder:GetAttribute(knob.Key)))
                end
                update()
                folder:GetAttributeChangedSignal(knob.Key):Connect(update)
            end
        end
    end)
end

return LiveConfig
