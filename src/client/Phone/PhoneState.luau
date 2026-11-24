--!nonstrict
--[[
    PhoneState - the case the warden is working on plus this shift's history.
    Apps read State.Record and call the actions below; every action asks the server
    (ViolationService) and fires State.Changed when something changes.

    State.Record is the server's vehicle record:
      Plate, Make, Year, Color, Location, PaymentStatus, PaymentText, PermitStatus,
      PermitText, PreviousInspections, Photos, RequiredPhotos, Ticketed, Rejected, Distance
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Remotes"))

local MAX_HISTORY = 40

local changedEvent = Instance.new("BindableEvent")

local State = {
    Record = nil,
    LastTicket = nil, -- last accepted ticket (for the printer app)
    History = {}, -- newest first: { Time, Plate, Kind = "check" | "ticket" | "rejected", Text }
    Session = {
        StartedAt = os.time(),
        Inspections = 0,
        Tickets = 0,
        Rejected = 0,
        Earned = 0,
    },
    Changed = changedEvent.Event,
}

local inspected = {} -- [plate] = true, so re-checking a car isn't counted twice

local function changed()
    changedEvent:Fire()
end

local function invoke(name, ...)
    local remote = Remotes.getFunction(name)
    local ok, result = pcall(remote.InvokeServer, remote, ...)
    if not ok then
        warn("[Phone] " .. name .. " failed: " .. tostring(result))
        return nil
    end
    return result
end

local function addHistory(plate, kind, text)
    table.insert(State.History, 1, {
        Time = os.date("%H:%M"),
        Plate = plate,
        Kind = kind,
        Text = text,
    })
    if #State.History > MAX_HISTORY then
        table.remove(State.History)
    end
end

local function setRecord(record, logIt)
    State.Record = record
    if record and logIt and not inspected[record.Plate] then
        inspected[record.Plate] = true
        State.Session.Inspections += 1
        addHistory(record.Plate, "check", record.Location .. " \u{b7} " .. record.PaymentText)
    end
    changed()
end

-- ANPR: read the plate of the nearest car.
function State.scan()
    local record = invoke("PhoneScan")
    if record then
        setRecord(record, true)
    end
    return record
end

function State.lookup(plate)
    local record = invoke("PhoneLookup", plate)
    if record then
        setRecord(record, true)
    end
    return record
end

-- Re-fetch the current car (distance, photos) without logging it again.
-- If the car has driven off (expired or ticketed and removed), the case is cleared.
function State.refresh()
    if not State.Record then
        return nil
    end
    local plate = State.Record.Plate
    local record = invoke("PhoneLookup", plate)
    -- Another car may have been selected while this call was in flight.
    if not State.Record or State.Record.Plate ~= plate then
        return nil
    end
    if record then
        setRecord(record, false)
    elseif not State.Record.Ticketed then
        setRecord(nil, false)
    end
    return record
end

function State.clear()
    setRecord(nil, false)
end

function State.photo()
    if not State.Record then
        return { ok = false, reason = "Valitse ensin ajoneuvo" }
    end
    local result = invoke("PhonePhoto", State.Record.Plate) or { ok = false, reason = "Yhteysvirhe" }
    if result.ok then
        State.Record.Photos = result.photos
        changed()
    end
    return result
end

function State.ticket(violationId)
    local record = State.Record
    if not record then
        return { ok = false, reason = "Valitse ensin ajoneuvo" }
    end
    local result = invoke("PhoneTicket", record.Plate, violationId) or { ok = false, reason = "Yhteysvirhe" }
    if result.ok then
        record.Ticketed = true
        State.LastTicket = result
        State.Session.Tickets += 1
        State.Session.Earned += result.Reward
        addHistory(record.Plate, "ticket", result.ViolationName)
    elseif result.reason ~= "Odota hetki" then
        if result.penalty or string.find(result.reason, "hyl\u{e4}ttiin") then
            record.Rejected = true
            State.Session.Rejected += 1
            addHistory(record.Plate, "rejected", result.reason)
        end
    end
    changed()
    return result
end

-- Short labels + tone (see Ui.tone) for the vehicle's payment and permit status.
local PAYMENT_SUMMARY = {
    Valid = { "Maksu voimassa", "good" },
    Expired = { "Maksu päättynyt", "bad" },
    None = { "Ei maksua", "warn" },
}
local PERMIT_SUMMARY = {
    Resident = { "Asukastunnus", "good" },
    Disabled = { "Invapysäköintilupa", "good" },
    None = { "Ei lupaa", "none" },
}

function State.paymentSummary(record)
    local entry = PAYMENT_SUMMARY[record.PaymentStatus] or PAYMENT_SUMMARY.None
    return entry[1], entry[2]
end

function State.permitSummary(record)
    local entry = PERMIT_SUMMARY[record.PermitStatus] or PERMIT_SUMMARY.None
    return entry[1], entry[2]
end

return State
