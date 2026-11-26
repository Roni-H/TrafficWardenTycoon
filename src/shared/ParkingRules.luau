--!nonstrict
--[[
    ParkingRules - the ONE place that decides whether a parked car breaks a rule.

    A violation spot (Part tagged "ViolationSpot") carries the rules of its place as
    attributes; a parked car carries what can be seen on/at it. evaluate() turns both into
    the violation id (Config.Violations.Types) or nil for a legally parked car. The server
    spawns cars, checks tickets and books the result with the same function, so the sign
    next to the car, the disc on the dashboard, the phone's records and the ticket check
    can never disagree.

    Spot attributes (set by ServerStorage.Tools.SpotTool):
        Zone        "Paid" | "Disc" | "Resident" | "Disabled" | "Loading" | "TimedNoParking"
                    | "NoParking" | "Hydrant"
        AreaId      Config.Company.Areas id
        ActiveFrom  hour 0-23 the rule starts (Paid, Disc, Loading, TimedNoParking)
        ActiveTo    hour 0-24 the rule ends
        MaxMinutes  longest stay with a parking disc (Disc)
        CurbDir     Vector3 pointing from the road to the pavement
        Bay         true when the spot is a marked bay (OutsideLines is possible)
        NoPoses     true where a car can't stand wrongly (e.g. a car park)

    Car state (server only):
        Pose        "Normal" | "OutsideLines" | "Sidewalk" | "DoubleParked"
        Payment     "Valid" | "Expired" | "None"   (+ PaymentMinutes)
        Permit      "None" | "Resident" | "Disabled" | "Delivery"
        Disc        minute of day shown on the dashboard disc, or nil (no disc)
        Observed    minute of day when the car was observed. Truth is frozen to this
                    moment, so the clock moving on during the inspection changes nothing.
]]

local ParkingRules = {}

-- Level at which each kind of place starts to get cars (players below it never see one).
ParkingRules.ZoneUnlock = {
    Paid = 1,
    NoParking = 1,
    Disc = 3,
    Hydrant = 4,
    Disabled = 6,
    TimedNoParking = 7,
    Resident = 12,
    Loading = 18,
}

-- Level at which a wrongly parked pose starts to appear.
ParkingRules.PoseUnlock = {
    Sidewalk = 5,
    DoubleParked = 8,
    OutsideLines = 22,
}

function ParkingRules.minuteText(minute: number): string
    minute = math.floor(minute) % (24 * 60)
    return string.format("%02d:%02d", minute // 60, minute % 60)
end

function ParkingRules.hoursText(from: number?, to: number?): string
    if not from or not to then
        return ""
    end
    return string.format("%d\u{2013}%d", from, to)
end

-- Is the hourly rule [from, to) in force at `minute` (minute of day)? Wraps midnight.
function ParkingRules.isActive(from: number?, to: number?, minute: number): boolean
    if not from or not to then
        return true
    end
    local h = (minute / 60) % 24
    if from < to then
        return h >= from and h < to
    end
    return h >= from or h < to
end

local function getter(spot)
    if typeof(spot) == "Instance" then
        return function(name)
            return spot:GetAttribute(name)
        end
    end
    return function(name)
        return spot[name]
    end
end

-- spot: the spot Part (or a table of its attributes). car: car state. -> violationId | nil
function ParkingRules.evaluate(spot, car): string?
    local attr = getter(spot)

    -- How the car stands beats everything on the sign.
    if car.Pose == "Sidewalk" then
        return "Sidewalk"
    elseif car.Pose == "DoubleParked" then
        return "DoubleParked"
    elseif car.Pose == "OutsideLines" then
        return "OutsideLines"
    end

    local zone = attr("Zone")
    local active = ParkingRules.isActive(attr("ActiveFrom"), attr("ActiveTo"), car.Observed)

    if zone == "NoParking" then
        return "NoParking"
    elseif zone == "Hydrant" then
        return "Hydrant"
    elseif zone == "Disabled" then
        return if car.Permit == "Disabled" then nil else "DisabledBay"
    elseif zone == "Resident" then
        return if car.Permit == "Resident" then nil else "WrongPermit"
    elseif zone == "TimedNoParking" then
        return if active then "WrongHours" else nil
    elseif zone == "Loading" then
        if active and car.Permit ~= "Delivery" then
            return "LoadingZone"
        end
        return nil
    elseif zone == "Paid" then
        if not active or car.Permit == "Disabled" then
            return nil
        end
        if car.Payment == "Valid" then
            return nil
        end
        return if car.Payment == "Expired" then "ExpiredMeter" else "Unpaid"
    elseif zone == "Disc" then
        if not active or car.Permit == "Disabled" then
            return nil
        end
        if car.Disc == nil then
            return "NoDisc"
        end
        -- Minutes since the time on the disc (wraps midnight). A disc may show up to an
        -- hour ahead: discs are set to the next half hour.
        local elapsed = (car.Observed - car.Disc) % (24 * 60)
        if elapsed > 23 * 60 then
            elapsed = 0
        end
        return if elapsed > (attr("MaxMinutes") or 120) then "DiscExpired" else nil
    end
    return nil
end

--[[
    Builds a car state for `spot` that comes out as `wanted` (a violation id, or false for
    a legal car). Returns nil when that outcome is impossible at this spot / time.
    `random` is a Random.
]]
function ParkingRules.makeCar(spot, wanted, observed: number, random)
    local attr = getter(spot)
    local zone = attr("Zone")
    local car = {
        Pose = "Normal",
        Payment = "None",
        PaymentMinutes = 0,
        Permit = "None",
        Disc = nil,
        Observed = observed,
    }
    local active = ParkingRules.isActive(attr("ActiveFrom"), attr("ActiveTo"), observed)

    -- A legal-looking setup for the place, used as the base of every outcome.
    local function legalBase(): boolean
        if zone == "NoParking" or zone == "Hydrant" then
            return false
        elseif zone == "Disabled" then
            car.Permit = "Disabled"
        elseif zone == "Resident" then
            car.Permit = "Resident"
        elseif zone == "TimedNoParking" then
            if active then
                return false
            end
        elseif zone == "Loading" then
            if active then
                car.Permit = "Delivery"
            end
        elseif zone == "Paid" then
            if active then
                car.Payment = "Valid"
                car.PaymentMinutes = random:NextInteger(5, 90)
            elseif random:NextNumber() < 0.4 then
                car.Payment = "Expired"
                car.PaymentMinutes = random:NextInteger(10, 120)
            end
        elseif zone == "Disc" then
            if active then
                local max = attr("MaxMinutes") or 120
                -- set within the allowed time; discs are set to the next half hour
                local start = observed - random:NextInteger(0, math.max(max - 31, 0))
                car.Disc = (math.ceil(start / 30) * 30) % (24 * 60)
            elseif random:NextNumber() < 0.5 then
                car.Disc = math.ceil((observed - random:NextInteger(30, 300)) / 30) * 30 % (24 * 60)
            end
        end
        return true
    end

    if wanted == false or wanted == nil then
        if not legalBase() then
            return nil
        end
    elseif wanted == "Sidewalk" or wanted == "DoubleParked" or wanted == "OutsideLines" then
        if attr("NoPoses") or (wanted == "OutsideLines" and not attr("Bay")) then
            return nil
        end
        legalBase()
        car.Pose = wanted
    elseif wanted == "NoParking" then
        if zone ~= "NoParking" then
            return nil
        end
    elseif wanted == "Hydrant" then
        if zone ~= "Hydrant" then
            return nil
        end
    elseif wanted == "DisabledBay" then
        if zone ~= "Disabled" then
            return nil
        end
        car.Permit = if random:NextNumber() < 0.5 then "Resident" else "None"
    elseif wanted == "WrongPermit" then
        if zone ~= "Resident" then
            return nil
        end
        car.Permit = if random:NextNumber() < 0.35 then "Delivery" else "None"
    elseif wanted == "WrongHours" then
        if zone ~= "TimedNoParking" or not active then
            return nil
        end
    elseif wanted == "LoadingZone" then
        if zone ~= "Loading" or not active then
            return nil
        end
        car.Permit = if random:NextNumber() < 0.3 then "Resident" else "None"
    elseif wanted == "Unpaid" then
        if zone ~= "Paid" or not active then
            return nil
        end
    elseif wanted == "ExpiredMeter" then
        if zone ~= "Paid" or not active then
            return nil
        end
        car.Payment = "Expired"
        car.PaymentMinutes = random:NextInteger(3, 60)
    elseif wanted == "NoDisc" then
        if zone ~= "Disc" or not active then
            return nil
        end
    elseif wanted == "DiscExpired" then
        if zone ~= "Disc" or not active then
            return nil
        end
        local max = attr("MaxMinutes") or 120
        car.Disc = math.floor((observed - max - random:NextInteger(20, 150)) / 30) * 30 % (24 * 60)
    else
        return nil
    end

    -- The truth is always computed, never assumed.
    if ParkingRules.evaluate(spot, car) ~= (if wanted then wanted else nil) then
        return nil
    end
    return car
end

return ParkingRules
