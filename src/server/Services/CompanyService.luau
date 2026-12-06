--!nonstrict
--[[
    CompanyService - the player's parking company, run from the office computer.

    Every player owns one company, saved in their profile as data.Company. The company
    balance IS the player's Money (EconomyService), so tickets the player writes with the
    phone and the income of hired NPC wardens end up in the same place.

    Every company hour (DayLengthMinutes * 60 / 24 seconds) for each online player:
      - employees on shift are paid and write tickets in their assigned area
      - company vehicles wear down and cost upkeep
      - open tickets get paid, some get complaints (wrong tickets much more often)
      - complaints rejected wrongly are overturned in court (refund + CourtFee)

    The computer UI talks to this service only through two remotes:
      CompanyGet()                  -> snapshot (hidden fields such as Ticket.Valid removed)
      CompanyAction(action, args)   -> { ok, reason?, snapshot? }, see ACTIONS below
    Both require the player to stand next to a part tagged Config.Company.ComputerTag.

    Offline: MonetizationService (on join, from data.LastSeen) calls payOffline with the time
    away and the share; the staff's expected net income per company hour is paid for it.
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local GameClock = require(Shared.GameClock)
local Locale = require(Shared.Locale)
local Progression = require(Shared.Progression)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)
local StatService = require(script.Parent.StatService)
local UpgradeService = require(script.Parent.UpgradeService)
local GearService = require(script.Parent.GearService)

local K = Locale.token
local C = Config.Company
local HOUR_SECONDS = C.DayLengthMinutes * 60 / 24 -- one tick = one company hour
local CompanyService = {}
local companyActor -- defined below

local random = Random.new()
local notify = Remotes.get("Notify")
local openEvent = Remotes.get("CompanyOpen")

local versions = {} -- [player] = number, bumped on every change so the UI can skip redraws
local lastAction = {} -- [player] = os.clock()

local areasById, vehicleTypesById, shiftsById = {}, {}, {}
for _, area in C.Areas do
    areasById[area.Id] = area
end
for _, vehicleType in C.VehicleTypes do
    vehicleTypesById[vehicleType.Id] = vehicleType
end
for _, shift in C.Shifts do
    shiftsById[shift.Id] = shift
end

local SETTING_KEYS = {
    SupervisorComplaints = true,
    EmployeesUseVehicles = true,
    NotifyComplaints = true,
    NotifyVehicles = true,
    NotifyDailyReport = true,
}

-- What the warden's own mistakes do to the reputation (GameEvents "TicketRejected").
local REJECT_REPUTATION = { legal = -2, reason = -1 }

-- Customer messages. Wrong tickets use the message matching their real flaw; correct
-- tickets get a random one, so the evidence - not the message - tells the truth.
local COMPLAINT_TEXT = {
    photos = K("complaint.photos"),
    payment = K("complaint.payment"),
    permit = K("complaint.permit"),
    generic = {
        K("complaint.generic1"),
        K("complaint.generic2"),
        K("complaint.generic3"),
    },
}

local function defaultCompany()
    return {
        Name = C.DefaultName,
        LogoIcon = 1,
        LogoColor = 1,
        Reputation = C.StartReputation,
        NextId = 1,
        NextTicket = 1,
        Employees = {},
        Candidates = {},
        Vehicles = {},
        Areas = { CityCenter = { Unlocked = true, Tickets = 0, Income = 0 } },
        Tickets = {}, -- newest first
        Complaints = {}, -- newest first
        Transactions = {}, -- newest first
        Ledger = { Income = 0, Salaries = 0, Vehicles = 0, Purchases = 0, Refunds = 0 },
        Today = { Day = -1, Tickets = 0, Income = 0 },
        -- Hourly history for the computer's charts: { Weekday, Hour, Income, Costs, Tickets }, oldest first.
        History = {},
        LastLedger = { Income = 0, Costs = 0, Tickets = 0 },
        TicketTotal = 0,
        Settings = {
            SupervisorComplaints = false,
            EmployeesUseVehicles = true,
            NotifyComplaints = true,
            NotifyVehicles = true,
            NotifyDailyReport = true,
        },
    }
end

local function reconcile(target, template)
    for key, value in template do
        if target[key] == nil then
            target[key] = if type(value) == "table" then table.clone(value) else value
        elseif type(value) == "table" and type(target[key]) == "table" and next(value) ~= nil and #value == 0 then
            reconcile(target[key], value)
        end
    end
end

local function getCompany(player)
    local data = DataService.get(player)
    return data and data.Company
end

local function levelOf(player)
    local data = DataService.get(player)
    return data and data.Level or 1
end

local function lockedReason(player, unlockLevel)
    return if levelOf(player) < unlockLevel then K("level.unlocks_at", { level = unlockLevel }) else nil
end

local function noMoney(amount)
    return K("reason.no_money", { amount = Format.money(amount) })
end

local function changed(player)
    versions[player] = (versions[player] or 0) + 1
    GameEvents.fire("CompanyChanged", player)
end

local function newId(company)
    local id = company.NextId
    company.NextId += 1
    return id
end

local function findById(list, id)
    for index, item in list do
        if item.Id == id then
            return item, index
        end
    end
    return nil
end

local function trim(list, max, keep)
    local index = #list
    while #list > max and index > 0 do
        if not keep or not keep(list[index]) then
            table.remove(list, index)
        end
        index -= 1
    end
end

local clock = GameClock.now

local function isOnShift(employee, now)
    -- Simple mode: everyone hired works all the time at their desk.
    if C.AlwaysOnDuty then
        return true
    end
    if employee.DaysOff[now.Weekday] then
        return false
    end
    local shift = shiftsById[employee.Shift] or C.Shifts[1]
    if shift.Start < shift.End then
        return now.Hour >= shift.Start and now.Hour < shift.End
    end
    return now.Hour >= shift.Start or now.Hour < shift.End
end

local function reputationMultiplier(company)
    return 0.75 + company.Reputation / 200
end

local function changeReputation(company, delta)
    company.Reputation = math.clamp(company.Reputation + delta, 0, 100)
end

-- `text` is a Locale token, here and below.
local function addTransaction(company, text, amount)
    table.insert(company.Transactions, 1, {
        Text = text,
        Amount = amount,
        At = os.time(),
    })
    trim(company.Transactions, C.MaxTransactions)
end

-- Money in from tickets.
local function earn(player, company, amount, text)
    amount = math.floor(amount + 0.5)
    if amount <= 0 then
        return
    end
    EconomyService.addMoney(player, amount)
    company.Ledger.Income += amount
    if text then
        addTransaction(company, text, amount)
    end
end

-- Money out. `mustAfford` = purchase (fails if not enough money); otherwise a running
-- cost that may push the balance negative.
local function pay(player, company, amount, ledgerKey, text, mustAfford)
    amount = math.floor(amount + 0.5)
    if amount <= 0 then
        return true
    end
    if mustAfford then
        if not EconomyService.spend(player, amount) then
            return false
        end
    else
        EconomyService.charge(player, amount)
    end
    company.Ledger[ledgerKey] += amount
    addTransaction(company, text, -amount)
    return true
end

local function employeesInArea(company, areaId)
    local count = 0
    for _, employee in company.Employees do
        if employee.AreaId == areaId then
            count += 1
        end
    end
    return count
end

local function vehicleOf(company, employeeId)
    for _, vehicle in company.Vehicles do
        if vehicle.AssignedTo == employeeId then
            return vehicle
        end
    end
    return nil
end

local function randomName()
    return C.FirstNames[random:NextInteger(1, #C.FirstNames)] .. " " .. C.LastNames[random:NextInteger(1, #C.LastNames)]
end

local function randomPlate()
    local letters = ""
    for _ = 1, 3 do
        letters ..= string.char(random:NextInteger(65, 90))
    end
    return letters .. "-" .. random:NextInteger(1, 999)
end

local function refreshCandidates(company)
    table.clear(company.Candidates)
    for _ = 1, C.CandidateCount do
        table.insert(company.Candidates, {
            Id = newId(company),
            Name = randomName(),
            Level = if random:NextNumber() < 0.3 then 2 else 1,
        })
    end
end

local function ticketNumber(company)
    local number = string.format("PC-%05d", company.NextTicket)
    company.NextTicket += 1
    return number
end

local function addTicket(company, ticket)
    table.insert(company.Tickets, 1, ticket)
    -- Never drop a ticket that still has an open complaint or a court case.
    trim(company.Tickets, C.MaxTickets, function(old)
        return old.CourtAt ~= nil or old.HasOpenComplaint
    end)

    local areaStats = company.Areas[ticket.AreaId]
    if areaStats then
        areaStats.Tickets += 1
        areaStats.Income += ticket.Amount
    end
    company.Today.Tickets += 1
    company.Today.Income += ticket.Amount
    company.TicketTotal += 1
end

local function cancelTicket(player, company, ticket, textKey, extraCost)
    if ticket.Status == "Cancelled" then
        return
    end
    ticket.Status = "Cancelled"
    ticket.CourtAt = nil
    pay(player, company, ticket.Amount + (extraCost or 0), "Refunds", K(textKey, { plate = ticket.Plate }), false)
end

local function message(player, company, settingKey, text)
    if company.Settings[settingKey] then
        notify:FireClient(player, text)
    end
end

-- Books a ticket the player wrote with the work phone (EconomyService pays it).
-- Returns the company ticket number (printed on the slip).
local function recordPlayerTicket(player, info)
    local company = getCompany(player)
    if not company then
        return nil
    end
    local number = ticketNumber(company)
    company.Ledger.Income += info.Reward
    addTicket(company, {
        Id = number,
        Plate = info.Plate,
        Amount = info.Reward,
        ViolationName = K("violation." .. info.Violation.Id),
        Location = info.Location,
        AreaId = if info.AreaId and company.Areas[info.AreaId] then info.AreaId else "CityCenter",
        Issuer = K("ticket.issuer_you", { name = player.DisplayName }),
        IssuedAt = os.time(),
        Status = "Open",
        Valid = true,
        Evidence = { Photos = info.Photos or 3, Payment = info.Payment or "-", Permit = info.Permit or "-" },
    })
    addTransaction(company, K("tx.ticket", { plate = info.Plate, name = player.DisplayName }), info.Reward)
    changed(player)
    return number
end

-- An NPC employee writes a ticket. Some are wrong, depending on level and area.
local function employeeTicket(player, company, employee, area)
    -- Same weights as the cars the player meets, limited to what the player has unlocked,
    -- so an employee earns about what the player would on the same streets.
    local level = levelOf(player)
    local total = 0
    for _, candidate in Config.Violations.Types do
        if candidate.UnlockLevel <= level then
            total += candidate.Weight
        end
    end
    local roll = random:NextNumber(0, total)
    local violation = Config.Violations.Types[1]
    for _, candidate in Config.Violations.Types do
        if candidate.UnlockLevel <= level then
            roll -= candidate.Weight
            if roll <= 0 then
                violation = candidate
                break
            end
        end
    end
    local errorChance = math.max(
        C.BaseErrorChance + 0.03 * (area.Difficulty - 1) - 0.025 * (employee.Level - 1),
        0.02
    )
    local valid = random:NextNumber() >= errorChance

    local evidence = {
        Photos = 3,
        Payment = if violation.Id == "ExpiredMeter"
            then K("payment.expired_before", { n = random:NextInteger(3, 40) })
            else K("payment.none"),
        Permit = K("permit.none"),
    }
    local flaw = nil
    if not valid then
        local roll = random:NextInteger(1, 3)
        if roll == 1 then
            flaw = "photos"
            evidence.Photos = random:NextInteger(0, 2)
        elseif roll == 2 then
            flaw = "payment"
            evidence.Payment = K("payment.valid_then")
            evidence.PaymentValid = true
        else
            flaw = "permit"
            evidence.Permit = K("permit.resident")
            evidence.PermitValid = true
        end
    end

    local amount = math.floor(violation.Reward * area.IncomeMultiplier * reputationMultiplier(company) + 0.5)
    employee.Tickets += 1
    if not valid then
        employee.Errors += 1
    end
    addTicket(company, {
        Id = ticketNumber(company),
        Plate = randomPlate(),
        Amount = amount,
        ViolationName = K("violation." .. violation.Id),
        Location = K("area." .. area.Id),
        AreaId = area.Id,
        Issuer = employee.Name,
        IssuerId = employee.Id,
        IssuedAt = os.time(),
        Status = "Open",
        Valid = valid,
        Flaw = flaw,
        Evidence = evidence,
    })
    return amount
end

local function createComplaint(player, company, ticket)
    ticket.HasOpenComplaint = true
    local text = if ticket.Flaw
        then COMPLAINT_TEXT[ticket.Flaw]
        else COMPLAINT_TEXT.generic[random:NextInteger(1, #COMPLAINT_TEXT.generic)]
    if not ticket.Flaw and random:NextNumber() < 0.5 then
        -- Correct tickets sometimes claim a flaw that the evidence disproves.
        local fake = ({ "photos", "payment", "permit" })[random:NextInteger(1, 3)]
        text = COMPLAINT_TEXT[fake]
    end
    table.insert(company.Complaints, 1, {
        Id = newId(company),
        TicketId = ticket.Id,
        Customer = randomName(),
        Message = text,
        CreatedAt = os.time(),
        Status = "Open",
        -- Copy of the ticket so the complaint stays readable after the ticket list is trimmed.
        Ticket = {
            Id = ticket.Id,
            Plate = ticket.Plate,
            Amount = ticket.Amount,
            ViolationName = ticket.ViolationName,
            Location = ticket.Location,
            Issuer = ticket.Issuer,
            IssuedAt = ticket.IssuedAt,
            Evidence = table.clone(ticket.Evidence),
        },
        Valid = ticket.Valid,
    })
    trim(company.Complaints, C.MaxComplaints, function(old)
        return old.Status == "Open"
    end)
    message(player, company, "NotifyComplaints", K("notify.complaint", { plate = ticket.Plate }))
end

-- decision: "approve" (customer is right, cancel the ticket) or "reject" (keep it).
local function resolveComplaint(player, company, complaint, decision, by)
    complaint.Status = "Resolved"
    complaint.Decision = decision
    complaint.ResolvedBy = by
    complaint.ResolvedAt = os.time()
    local ticket = findById(company.Tickets, complaint.TicketId)
    if ticket then
        ticket.HasOpenComplaint = nil
    end

    if decision == "approve" then
        complaint.Outcome = if complaint.Valid then K("outcome.cancelled_wrongly") else K("outcome.cancelled_rightly")
        changeReputation(company, if complaint.Valid then -1 else 2)
        if ticket then
            cancelTicket(player, company, ticket, "tx.refund")
        else
            pay(player, company, complaint.Ticket.Amount, "Refunds", K("tx.refund", { plate = complaint.Ticket.Plate }), false)
        end
    else
        if complaint.Valid then
            complaint.Outcome = K("outcome.kept_rightly")
            changeReputation(company, 1)
        else
            -- The customer appeals; the court will cancel the ticket later.
            complaint.Outcome = K("outcome.appealed")
            changeReputation(company, -5)
            if ticket then
                ticket.CourtAt = os.time() + C.CourtDelaySeconds
            end
        end
    end
end

-- One company hour --------------------------------------------------------------------

local function roleOf(employee)
    return if employee.Role == "Field" then "Field" else "Office"
end

-- Tickets per company hour for one employee, and the area they work (nil = not working:
-- no area or a locked one). Vehicle wear is the tick's business, not this function's.
-- `stats` = StatService.getAll(player), passed in so a loop over the staff reads it once.
local function employeeRate(player, company, employee, stats)
    local area = employee.AreaId and areasById[employee.AreaId]
    local areaState = area and company.Areas[area.Id]
    if not area or not areaState or not areaState.Unlocked then
        return 0, nil, nil
    end
    local bonus = 0
    local vehicle = vehicleOf(company, employee.Id)
    if vehicle and company.Settings.EmployeesUseVehicles and vehicle.Condition > 0 then
        local vehicleType = vehicleTypesById[vehicle.TypeId]
        bonus = vehicleType.Bonus * (if vehicle.Condition < C.LowConditionWarning then 0.5 else 1)
    end
    -- the early boost: EarlyBoost at level 1 down to 1 at EarlyBoostUntil
    local level = levelOf(player)
    local untilLevel = C.EarlyBoostUntil or 1
    local early = 1 + ((C.EarlyBoost or 1) - 1) * math.clamp((untilLevel - level) / math.max(untilLevel - 1, 1), 0, 1)
    stats = stats or StatService.getAll(player)
    -- Field wardens walk faster through the bays (FieldOutput) and get the cars first; desk
    -- wardens get the office's machines instead (OfficeOutput: coffee, control room, ...).
    local roleOutput = if roleOf(employee) == "Field" then C.FieldOutput or 1 else stats.OfficeOutput or 1
    local rate = C.BaseTicketsPerHour
        * early
        * C.Levels[employee.Level].Productivity
        * roleOutput
        * (1 + bonus)
        * (1 - 0.06 * (area.Difficulty - 1))
        * stats.EmployeeOutput
    return rate, area, vehicle
end

-- What a ticket pays on average at this level (the weights employeeTicket picks with).
local function averageReward(player)
    local level = levelOf(player)
    local total, weighted = 0, 0
    for _, violation in Config.Violations.Types do
        if violation.UnlockLevel <= level then
            total += violation.Weight
            weighted += violation.Weight * violation.Reward
        end
    end
    return if total > 0 then weighted / total else 0
end

-- Expected money per company hour from one employee: what their tickets bring in on average
-- (before money boosts) and their salary. `reward` = averageReward x reputation. The tick,
-- offline pay, the HUD's income and the "+$" pops over the staff all use this, so what the
-- player sees is what the server pays.
local function expectedHourly(player, company, employee, stats, reward)
    local rate, area = employeeRate(player, company, employee, stats)
    local gross = if area then rate * reward * area.IncomeMultiplier else 0
    return gross, C.Levels[employee.Level].Salary, area ~= nil
end

-- Net income per real minute of the whole staff, without timed boosts or passes (cash packs
-- are priced from this, so it must not jump while a boost runs). Never below 0.
function CompanyService.incomePerMinute(player): number
    local company = getCompany(player)
    if not company or #company.Employees == 0 then
        return 0
    end
    local stats = StatService.getAll(player)
    local reward = averageReward(player) * reputationMultiplier(company)
    local now = clock()
    local net = 0
    for _, employee in company.Employees do
        if isOnShift(employee, now) then
            local gross, salary = expectedHourly(player, company, employee, stats, reward)
            net += gross - salary
        end
    end
    return math.max(math.floor(net * 60 / HOUR_SECONDS + 0.5), 0)
end

-- Offline earnings (MonetizationService decides how long and what share) ------------------

-- Pays the staff's expected net income (tickets minus wages, no tickets / complaints / wear
-- simulated) for `seconds` away at `share` of normal. Returns amount, staff working.
function CompanyService.payOffline(player, seconds, share)
    local company = getCompany(player)
    if not company or #company.Employees == 0 or seconds <= 0 then
        return 0, 0
    end
    local stats = StatService.getAll(player)
    local reward = averageReward(player) * reputationMultiplier(company)
    local multiplier = EconomyService.moneyMultiplier(player)
    local net, staff = 0, 0
    for _, employee in company.Employees do
        local gross, salary, working = expectedHourly(player, company, employee, stats, reward)
        if working then
            staff += 1
        end
        -- boosts multiply the tickets, not the wages (as in the tick)
        net += gross * multiplier - salary
    end
    local hours = seconds / HOUR_SECONDS
    local amount = math.floor(math.max(net, 0) * hours * share + 0.5)
    if amount <= 0 or staff == 0 then
        return 0, staff
    end
    earn(player, company, amount, K("tx.offline", { n = staff }))
    changed(player)
    return amount, staff
end

local function tick(player)
    local company = getCompany(player)
    if not company then
        return
    end
    local now = clock()

    -- New day: daily report + fresh candidates.
    if company.Today.Day ~= now.Day then
        if company.Today.Day ~= -1 and company.Today.Tickets > 0 then
            message(player, company, "NotifyDailyReport", K("notify.daily_report", {
                n = company.Today.Tickets,
                amount = Format.money(company.Today.Income),
            }))
        end
        company.Today = { Day = now.Day, Tickets = 0, Income = 0 }
        refreshCandidates(company)
    end

    local salaries, upkeep, income, written = 0, 0, 0, 0
    local stats = StatService.getAll(player)
    for _, employee in company.Employees do
        employee.OnShift = isOnShift(employee, now)
        if not employee.OnShift then
            continue
        end
        salaries += C.Levels[employee.Level].Salary

        local rate, area, vehicle = employeeRate(player, company, employee, stats)
        if not area then
            continue
        end

        if vehicle and company.Settings.EmployeesUseVehicles and vehicle.Condition > 0 then
            local vehicleType = vehicleTypesById[vehicle.TypeId]
            upkeep += vehicleType.Upkeep
            local before = vehicle.Condition
            vehicle.Condition = math.max(vehicle.Condition - C.VehicleWearPerHour, 0)
            if before >= C.LowConditionWarning and vehicle.Condition < C.LowConditionWarning then
                message(player, company, "NotifyVehicles", K("notify.vehicle", { plate = vehicle.Plate }))
            end
        end

        local count = math.floor(rate) + (if random:NextNumber() < rate % 1 then 1 else 0)
        for _ = 1, count do
            income += employeeTicket(player, company, employee, area)
            written += 1
        end
    end

    if income > 0 then
        -- 2x Money pass, VIP and money boosts double the staff's tickets too ("every dollar")
        income *= EconomyService.moneyMultiplier(player)
        earn(player, company, income, K("tx.employee_tickets", { n = written }))
        GameEvents.fire("EmployeeTickets", player, written)
    end
    -- never let wages push the player into debt (the office should feel like it earns)
    local wallet = DataService.get(player)
    salaries = math.min(salaries, math.max(wallet and wallet.Money or 0, 0))
    if salaries > 0 then
        pay(player, company, salaries, "Salaries", K("tx.salaries", { hour = now.Hour }), false)
    end
    if upkeep > 0 then
        pay(player, company, upkeep, "Vehicles", K("tx.upkeep"), false)
    end

    -- Tickets: payments, complaints, court cases.
    -- Complaints are throttled so Support never floods: a level gate, a cap on open ones,
    -- at most one new per hour and a pause after each (NextComplaintAt, real seconds).
    local openComplaints = 0
    for _, complaint in company.Complaints do
        if complaint.Status == "Open" then
            openComplaints += 1
        end
    end
    local clockNow = os.time()
    local complaintsAllowed = levelOf(player) >= (C.ComplaintUnlockLevel or 1)
        and openComplaints < (C.MaxOpenComplaints or 8)
        and clockNow >= (company.NextComplaintAt or 0)
    for _, ticket in company.Tickets do
        if ticket.CourtAt and clockNow >= ticket.CourtAt then
            cancelTicket(player, company, ticket, "tx.court", math.floor(C.CourtFee * StatService.get(player, "PenaltyFactor") + 0.5))
            message(player, company, "NotifyComplaints", K("notify.court", { plate = ticket.Plate }))
        elseif ticket.Status ~= "Cancelled" and not ticket.HasOpenComplaint and not ticket.Complained then
            local chance = if ticket.Valid then C.ComplaintChance else C.InvalidComplaintChance
            local inWindow = clockNow - ticket.IssuedAt < C.ComplaintWindowHours * HOUR_SECONDS
            if inWindow and complaintsAllowed and random:NextNumber() < chance then
                ticket.Complained = true
                createComplaint(player, company, ticket)
                openComplaints += 1
                complaintsAllowed = false
                company.NextComplaintAt = clockNow + (C.ComplaintCooldownHours or 0) * HOUR_SECONDS
            elseif ticket.Status == "Open" and ticket.Valid and random:NextNumber() < C.PaidChance then
                ticket.Status = "Paid"
            end
        end
    end

    -- Supervisor handles one complaint per hour if allowed.
    if company.Settings.SupervisorComplaints then
        local supervisor = nil
        for _, employee in company.Employees do
            if employee.Level >= C.SupervisorLevel then
                supervisor = employee
                break
            end
        end
        if supervisor then
            for index = #company.Complaints, 1, -1 do
                local complaint = company.Complaints[index]
                if complaint.Status == "Open" then
                    local correct = random:NextNumber() < C.SupervisorAccuracy
                    local right = if complaint.Valid then "reject" else "approve"
                    local wrong = if right == "reject" then "approve" else "reject"
                    resolveComplaint(player, company, complaint, if correct then right else wrong, supervisor.Name)
                    break
                end
            end
        end
    end

    -- Hourly history for the charts (last 24 company hours).
    local ledger = company.Ledger
    local costs = ledger.Salaries + ledger.Vehicles + ledger.Purchases + ledger.Refunds
    local last = company.LastLedger
    table.insert(company.History, {
        Weekday = now.Weekday,
        Hour = now.Hour,
        Income = math.max(ledger.Income - last.Income, 0),
        Costs = math.max(costs - last.Costs, 0),
        Tickets = math.max(company.TicketTotal - last.Tickets, 0),
    })
    while #company.History > 24 do
        table.remove(company.History, 1)
    end
    company.LastLedger = { Income = ledger.Income, Costs = costs, Tickets = company.TicketTotal }

    changed(player)
end

-- Actions from the computer ------------------------------------------------------------

local function cycleArea(company, employee)
    -- Next unlocked area with room, or unassigned.
    local order = { false }
    for _, area in C.Areas do
        if company.Areas[area.Id] and company.Areas[area.Id].Unlocked then
            table.insert(order, area.Id)
        end
    end
    local current = table.find(order, employee.AreaId or false) or 1
    for step = 1, #order do
        local candidate = order[(current + step - 1) % #order + 1]
        if candidate == false then
            employee.AreaId = nil
            return true
        end
        if employeesInArea(company, candidate) < areasById[candidate].Capacity then
            employee.AreaId = candidate
            return true
        end
    end
    return false
end

-- Staff without a district earn nothing but are still paid. Put each of them in the first
-- unlocked district with room (a hire when every district was full, a district unlocked
-- later, an old save). Returns true if anyone moved.
local function assignIdle(company)
    local moved = false
    for _, employee in company.Employees do
        if not employee.AreaId then
            for _, area in C.Areas do
                local state = company.Areas[area.Id]
                if state and state.Unlocked and employeesInArea(company, area.Id) < area.Capacity then
                    employee.AreaId = area.Id
                    moved = true
                    break
                end
            end
        end
    end
    return moved
end

local ACTIONS = {}

-- "Office" (at a desk) or "Field" (walks the streets). Old saves have no Role = Office.

local function countRole(company, role)
    local count = 0
    for _, employee in company.Employees do
        if roleOf(employee) == role then
            count += 1
        end
    end
    return count
end

local function fieldSlots(player)
    return Progression.capacity("Field", levelOf(player))
end

-- nil if one more of `role` fits, else the reason (a token)
local function roleFull(player, company, role)
    if role == "Field" then
        return if countRole(company, "Field") >= fieldSlots(player) then K("reason.no_field_slot") else nil
    end
    return if countRole(company, "Office") >= StatService.get(player, "EmployeeSlots") then K("reason.no_workstation") else nil
end

function ACTIONS.hire(player, company, args, free)
    local candidate, index = findById(company.Candidates, args.id)
    if not candidate then
        return false, K("reason.no_candidate")
    end
    local level = C.Levels[candidate.Level]
    local locked = lockedReason(player, math.max(level.UnlockLevel, Progression.firstCapacityLevel("Employees")))
    if locked then
        return false, locked
    end
    local role = if args.role == "Field" then "Field" else "Office"
    local full = roleFull(player, company, role)
    if full then
        return false, full
    end
    -- the very first warden is free (server-only flag from quickHire), so the office starts at once
    local fee = Progression.hireFee(candidate.Level, #company.Employees)
    if not free and not pay(player, company, fee, "Purchases", K("tx.hire", { name = candidate.Name }), true) then
        return false, noMoney(fee)
    end
    table.remove(company.Candidates, index)

    -- Put the new hire on the least staffed shift.
    local perShift = {}
    for _, employee in company.Employees do
        perShift[employee.Shift] = (perShift[employee.Shift] or 0) + 1
    end
    local shift = C.Shifts[1].Id
    for _, option in C.Shifts do
        if (perShift[option.Id] or 0) < (perShift[shift] or 0) then
            shift = option.Id
        end
    end

    -- Two days off in a row, staggered per hire so someone works every day.
    local daysOff = { false, false, false, false, false, false, false }
    local firstOff = (#company.Employees * 2 + 5) % 7 + 1 -- 1st hire: Sat+Sun, 2nd: Mon+Tue, ...
    daysOff[firstOff] = true
    daysOff[firstOff % 7 + 1] = true

    local employee = {
        Id = candidate.Id,
        Name = candidate.Name,
        Level = candidate.Level,
        Shift = shift,
        DaysOff = daysOff,
        Tickets = 0,
        Errors = 0,
        HiredAt = os.time(),
        Role = role,
    }
    cycleArea(company, employee)
    table.insert(company.Employees, employee)
    return true, K("done.hired", { name = candidate.Name })
end

-- Move a warden between the office and the streets.
function ACTIONS.setRole(player, company, args)
    local employee = findById(company.Employees, args.id)
    local role = if args.role == "Field" or args.role == "Office" then args.role else nil
    if not employee or not role then
        return false, K("reason.invalid")
    end
    if roleOf(employee) == role then
        return true
    end
    local full = roleFull(player, company, role)
    if full then
        return false, full
    end
    employee.Role = role
    return true, K("done.role_" .. string.lower(role), { name = employee.Name })
end

function ACTIONS.fire(player, company, args)
    local employee, index = findById(company.Employees, args.id)
    if not employee then
        return false, K("reason.no_employee")
    end
    table.remove(company.Employees, index)
    local vehicle = vehicleOf(company, employee.Id)
    if vehicle then
        vehicle.AssignedTo = nil
    end
    return true, K("done.fired", { name = employee.Name })
end

function ACTIONS.promote(player, company, args)
    local employee = findById(company.Employees, args.id)
    if not employee then
        return false, K("reason.no_employee")
    end
    local nextLevel = C.Levels[employee.Level + 1]
    if not nextLevel then
        return false, K("reason.top_level")
    end
    local locked = lockedReason(player, nextLevel.UnlockLevel)
    if locked then
        return false, locked
    end
    if not pay(player, company, nextLevel.PromoteCost, "Purchases", K("tx.promotion", { name = employee.Name }), true) then
        return false, noMoney(nextLevel.PromoteCost)
    end
    employee.Level += 1
    return true, Locale.format("{name}: {level}", { name = employee.Name, level = K("staff." .. employee.Level) })
end

function ACTIONS.cycleArea(player, company, args)
    local employee = findById(company.Employees, args.id)
    if not employee then
        return false, K("reason.no_employee")
    end
    cycleArea(company, employee)
    return true
end

function ACTIONS.setShift(player, company, args)
    local employee = findById(company.Employees, args.id)
    if not employee or not shiftsById[args.shift] then
        return false, K("reason.invalid")
    end
    employee.Shift = args.shift
    employee.OnShift = isOnShift(employee, clock())
    return true
end

function ACTIONS.toggleDayOff(player, company, args)
    local employee = findById(company.Employees, args.id)
    local day = tonumber(args.day)
    if not employee or not day or day < 1 or day > 7 or day % 1 ~= 0 then
        return false, K("reason.invalid")
    end
    employee.DaysOff[day] = not employee.DaysOff[day]
    employee.OnShift = isOnShift(employee, clock())
    return true
end

function ACTIONS.swapShifts(player, company, args)
    local a = findById(company.Employees, args.a)
    local b = findById(company.Employees, args.b)
    if not a or not b or a == b then
        return false, K("reason.pick_two")
    end
    a.Shift, b.Shift = b.Shift, a.Shift
    local now = clock()
    a.OnShift, b.OnShift = isOnShift(a, now), isOnShift(b, now)
    return true, K("done.swapped", { a = a.Name, b = b.Name })
end

function ACTIONS.refreshCandidates(player, company)
    refreshCandidates(company)
    return true
end

function ACTIONS.unlockArea(player, company, args)
    local area = areasById[args.id]
    if not area then
        return false, K("reason.invalid")
    end
    local state = company.Areas[area.Id]
    if state and state.Unlocked then
        return false, K("reason.area_open")
    end
    local locked = lockedReason(player, area.UnlockLevel)
    if locked then
        return false, locked
    end
    if not pay(player, company, area.UnlockCost, "Purchases", K("tx.area", { name = K("area." .. area.Id) }), true) then
        return false, noMoney(area.UnlockCost)
    end
    company.Areas[area.Id] = { Unlocked = true, Tickets = 0, Income = 0 }
    assignIdle(company) -- whoever waited for room starts here at once
    return true, K("done.area", { name = K("area." .. area.Id) })
end

function ACTIONS.buyVehicle(player, company, args)
    local vehicleType = vehicleTypesById[args.typeId]
    if not vehicleType then
        return false, K("reason.no_vehicle")
    end
    local locked = lockedReason(player, vehicleType.UnlockLevel)
    if locked then
        return false, locked
    end
    if #company.Vehicles >= StatService.get(player, "VehicleSlots") then
        return false, K("reason.no_garage")
    end
    if not pay(player, company, vehicleType.Cost, "Purchases", K("tx.vehicle", { name = vehicleType.Name }), true) then
        return false, noMoney(vehicleType.Cost)
    end
    local vehicle = {
        Id = newId(company),
        TypeId = vehicleType.Id,
        Plate = randomPlate(),
        Condition = 100,
        BoughtAt = os.time(),
        Services = 0,
    }
    table.insert(company.Vehicles, vehicle)
    -- A car standing in the garage earns nothing: give it straight to a warden without one,
    -- field wardens first (they patrol), then the most productive. Reassign on the computer.
    local driver = nil
    for _, employee in company.Employees do
        if not vehicleOf(company, employee.Id) then
            local better = not driver
                or (roleOf(employee) == "Field" and roleOf(driver) ~= "Field")
                or (roleOf(employee) == roleOf(driver) and employee.Level > driver.Level)
            if better then
                driver = employee
            end
        end
    end
    if driver then
        vehicle.AssignedTo = driver.Id
        return true, K("done.bought_assigned", {
            name = vehicleType.Name,
            driver = driver.Name,
            bonus = math.round(vehicleType.Bonus * 100),
        })
    end
    return true, K("done.bought", { name = vehicleType.Name })
end

function ACTIONS.buyUpgrade(player, company, args)
    local offer, reason = UpgradeService.getOffer(player, args.id)
    if not offer then
        return false, reason
    end
    if not pay(player, company, offer.Cost, "Purchases", K("tx.upgrade", { name = offer.Name }), true) then
        return false, noMoney(offer.Cost)
    end
    UpgradeService.grant(player, args.id)
    return true, K("done.upgraded", { name = offer.Name })
end

-- Patrol cars and uniforms (GearService). Buying puts the item into use.
function ACTIONS.buyGear(player, company, args)
    local offer, reason = GearService.getOffer(player, args.id)
    if not offer then
        return false, reason
    end
    if not pay(player, company, offer.Cost, "Purchases", K("tx.gear", { name = offer.Name }), true) then
        return false, noMoney(offer.Cost)
    end
    GearService.grant(player, args.id)
    return true, K("done.bought", { name = offer.Name })
end

function ACTIONS.equipGear(player, company, args)
    return GearService.equip(player, args.id)
end

-- One click hire for the office pads: the cheapest starting-level candidate.
function ACTIONS.quickHire(player, company, args)
    if #company.Candidates == 0 then
        refreshCandidates(company)
    end
    local pick = nil
    for _, candidate in company.Candidates do
        if not pick or candidate.Level < pick.Level then
            pick = candidate
        end
    end
    if not pick then
        refreshCandidates(company)
        pick = company.Candidates[1]
    end
    if not pick then
        return false, K("reason.no_candidate")
    end
    pick.Level = 1 -- the pads always hire a junior warden
    local role = if type(args) == "table" and args.role == "Field" then "Field" else "Office"
    return ACTIONS.hire(player, company, { id = pick.Id, role = role }, #company.Employees == 0)
end

function ACTIONS.serviceVehicle(player, company, args)
    local vehicle = findById(company.Vehicles, args.id)
    if not vehicle then
        return false, K("reason.no_vehicle")
    end
    local cost = (100 - vehicle.Condition) * C.ServiceCostPerPoint
    if cost <= 0 then
        return false, K("reason.full_condition")
    end
    if not pay(player, company, cost, "Vehicles", K("tx.service", { plate = vehicle.Plate }), true) then
        return false, noMoney(cost)
    end
    vehicle.Condition = 100
    vehicle.Services += 1
    vehicle.LastService = os.time()
    return true, K("done.serviced", { plate = vehicle.Plate })
end

function ACTIONS.sellVehicle(player, company, args)
    local vehicle, index = findById(company.Vehicles, args.id)
    if not vehicle then
        return false, K("reason.no_vehicle")
    end
    local vehicleType = vehicleTypesById[vehicle.TypeId]
    local price = math.floor(vehicleType.Cost * C.SellBackRate * vehicle.Condition / 100)
    table.remove(company.Vehicles, index)
    earn(player, company, price, nil)
    company.Ledger.Income -= price -- a sale is not ticket income
    company.Ledger.Purchases -= price
    addTransaction(company, K("tx.sold", { name = vehicle.Plate }), price)
    return true, K("done.sold", { name = vehicle.Plate, amount = Format.money(price) })
end

function ACTIONS.assignVehicle(player, company, args)
    local vehicle = findById(company.Vehicles, args.id)
    if not vehicle then
        return false, K("reason.no_vehicle")
    end
    -- Cycle: nobody -> each employee without a vehicle -> nobody.
    local order = { false }
    for _, employee in company.Employees do
        local owned = vehicleOf(company, employee.Id)
        if not owned or owned == vehicle then
            table.insert(order, employee.Id)
        end
    end
    local current = table.find(order, vehicle.AssignedTo or false) or 1
    local nextId = order[current % #order + 1]
    vehicle.AssignedTo = if nextId == false then nil else nextId
    return true
end

function ACTIONS.resolveComplaint(player, company, args)
    local complaint = findById(company.Complaints, args.id)
    if not complaint or complaint.Status ~= "Open" then
        return false, K("reason.no_complaint")
    end
    if args.decision ~= "approve" and args.decision ~= "reject" then
        return false, K("reason.invalid")
    end
    resolveComplaint(player, company, complaint, args.decision, player.DisplayName)
    return true, if args.decision == "approve" then K("done.complaint_approved") else K("done.complaint_rejected")
end

function ACTIONS.cancelTicket(player, company, args)
    local ticket = findById(company.Tickets, args.id)
    if not ticket or ticket.Status == "Cancelled" then
        return false, K("reason.no_ticket")
    end
    cancelTicket(player, company, ticket, "tx.cancelled")
    changeReputation(company, if ticket.Valid then -1 else 1)
    return true, K("done.ticket_cancelled", { plate = ticket.Plate })
end

function ACTIONS.rename(player, company, args)
    local name = type(args.name) == "string" and string.gsub(args.name, "^%s*(.-)%s*$", "%1") or ""
    if #name < 3 or #name > 28 then
        return false, K("reason.name_length")
    end
    local ok, filtered = pcall(function()
        local result = TextService:FilterStringAsync(name, player.UserId, Enum.TextFilterContext.PublicChat)
        return result:GetNonChatStringForBroadcastAsync()
    end)
    if not ok then
        return false, K("reason.name_check")
    end
    if filtered ~= name then
        return false, K("reason.name_bad")
    end
    company.Name = name
    return true, K("done.name_saved")
end

function ACTIONS.setLogo(player, company, args)
    local icon, color = tonumber(args.icon), tonumber(args.color)
    if not icon or not C.LogoIcons[icon] or not color or not C.LogoColors[color] then
        return false, K("reason.invalid")
    end
    company.LogoIcon, company.LogoColor = icon, color
    return true
end

function ACTIONS.setSetting(player, company, args)
    if not SETTING_KEYS[args.key] or type(args.value) ~= "boolean" then
        return false, K("reason.invalid")
    end
    company.Settings[args.key] = args.value
    return true
end

-- Snapshot -----------------------------------------------------------------------------

local HIDDEN_TICKET_FIELDS = { Valid = true, Flaw = true, CourtAt = false, Complained = true }

local function snapshot(player)
    local data = DataService.get(player)
    local company = data and data.Company
    if not company then
        return nil
    end
    local now = clock()

    local tickets = table.create(#company.Tickets)
    for _, ticket in company.Tickets do
        local copy = {}
        for key, value in ticket do
            if not HIDDEN_TICKET_FIELDS[key] then
                copy[key] = value
            end
        end
        copy.InCourt = ticket.CourtAt ~= nil
        copy.CourtAt = nil
        table.insert(tickets, copy)
    end

    local complaints = table.create(#company.Complaints)
    for _, complaint in company.Complaints do
        local copy = table.clone(complaint)
        copy.Valid = nil
        table.insert(complaints, copy)
    end

    local employees = table.create(#company.Employees)
    for _, employee in company.Employees do
        local copy = table.clone(employee)
        copy.Role = roleOf(employee)
        copy.OnShift = isOnShift(employee, now)
        local vehicle = vehicleOf(company, employee.Id)
        copy.VehiclePlate = vehicle and vehicle.Plate
        table.insert(employees, copy)
    end

    return {
        Version = versions[player] or 0,
        Balance = data.Money,
        Level = data.Level,
        XP = data.XP,
        Upgrades = data.Upgrades,
        EmployeeSlots = StatService.get(player, "EmployeeSlots"),
        FieldSlots = fieldSlots(player),
        OfficeCount = countRole(company, "Office"),
        FieldCount = countRole(company, "Field"),
        VehicleSlots = StatService.get(player, "VehicleSlots"),
        Clock = now,
        Name = company.Name,
        LogoIcon = company.LogoIcon,
        LogoColor = company.LogoColor,
        Reputation = company.Reputation,
        Today = company.Today,
        Ledger = company.Ledger,
        Transactions = company.Transactions,
        History = company.History,
        Employees = employees,
        Candidates = company.Candidates,
        Vehicles = company.Vehicles,
        Areas = company.Areas,
        Tickets = tickets,
        Complaints = complaints,
        Settings = company.Settings,
    }
end

-- The player whose company this player runs (the party owner for a co-owner).
companyActor = function(player)
    local ok, owner = pcall(function()
        return require(script.Parent.PartyService).hqOwner(player)
    end)
    return if ok and owner and owner.Parent and DataService.get(owner) then owner else player
end

local function nearComputer(player)
    -- The company can be run from anywhere now (HUD buttons); the desk computer still works.
    if true then
        return player.Character ~= nil
    end
    local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
    if not root then
        return false
    end
    for _, part in CollectionService:GetTagged(C.ComputerTag) do
        if part:IsA("BasePart") and (part.Position - root.Position).Magnitude <= C.UseDistance + 6 then
            return true
        end
    end
    return false
end

local function setupComputer(part)
    if not part:IsA("BasePart") or part:FindFirstChild("UsePrompt") then
        return
    end
    local prompt = Instance.new("ProximityPrompt")
    prompt.Name = "UsePrompt"
    Locale.tagPrompt(prompt, "prompt.computer", "prompt.computer_object")
    prompt.HoldDuration = 0
    prompt.MaxActivationDistance = C.UseDistance
    prompt.RequiresLineOfSight = false
    prompt.Parent = part
    prompt.Triggered:Connect(function(player)
        if getCompany(player) then
            GameEvents.fire("ComputerOpened", player)
            openEvent:FireClient(player)
        end
    end)
end

-- Lifecycle ----------------------------------------------------------------------------

-- Call once after the player's data has loaded.
function CompanyService.setup(player)
    local data = DataService.get(player)
    if not data then
        return
    end
    if type(data.Company) ~= "table" then
        data.Company = defaultCompany()
    else
        reconcile(data.Company, defaultCompany())
    end
    -- Old area ids (before the map districts) -> the new ones. Employees follow.
    local areas = data.Company.Areas
    for oldId, newId in C.AreaRenames or {} do
        if areas[oldId] then
            areas[newId] = areas[newId] or areas[oldId]
            areas[oldId] = nil
        end
        for _, employee in data.Company.Employees do
            if employee.AreaId == oldId then
                employee.AreaId = newId
            end
        end
    end
    for id in areas do
        if not areasById[id] then
            areas[id] = nil
        end
    end
    if data.Company.Today.Day == -1 then
        data.Company.Today.Day = clock().Day -- or the first tick would wipe today's tickets
    end
    -- Staff names are English now: rename people from the old Finnish name list.
    local oldNames = {}
    for _, name in C.OldFirstNames or {} do
        oldNames[name] = true
    end
    for _, list in { data.Company.Employees, data.Company.Candidates } do
        for _, person in list do
            local first = type(person.Name) == "string" and string.match(person.Name, "^(%S+)")
            if first and oldNames[first] then
                person.Name = randomName()
            end
        end
    end
    if #data.Company.Candidates == 0 then
        refreshCandidates(data.Company)
    end
    -- saves from before the bigger districts (or with a district unlocked while full)
    assignIdle(data.Company)
    changed(player)
end

-- Promotion (RebirthService): the company starts over (only City Center open, no staff,
-- vehicles or history) but keeps its name, logo and settings.
function CompanyService.resetForRebirth(player)
    local data = DataService.get(player)
    if not data or type(data.Company) ~= "table" then
        return
    end
    local old = data.Company
    local company = defaultCompany()
    company.Name = old.Name or company.Name
    company.LogoIcon = old.LogoIcon or company.LogoIcon
    company.LogoColor = old.LogoColor or company.LogoColor
    if type(old.Settings) == "table" then
        company.Settings = old.Settings
        reconcile(company.Settings, defaultCompany().Settings)
    end
    company.Today.Day = clock().Day
    refreshCandidates(company)
    data.Company = company
    changed(player)
end

-- For HQService: buying and selling office items goes through the company's books.
function CompanyService.purchase(player, amount, text): boolean
    local company = getCompany(player)
    if not company or not pay(player, company, amount, "Purchases", text, true) then
        return false
    end
    changed(player)
    return true
end

function CompanyService.refundPurchase(player, amount, text)
    local company = getCompany(player)
    if company and amount > 0 then
        EconomyService.addMoney(player, amount)
        company.Ledger.Purchases -= amount
        addTransaction(company, text, amount)
        changed(player)
    end
end

-- Area ids this player's company has opened (violation cars only appear there).
function CompanyService.unlockedAreas(player): { [string]: boolean }
    -- party members work in the areas of the company they are bound to
    local ok, owner = pcall(function()
        return require(script.Parent.PartyService).areaOwner(player)
    end)
    if ok and owner and owner ~= player and owner.Parent and DataService.get(owner) then
        player = owner
    end
    local company = getCompany(player)
    local result = {}
    if company then
        for id, state in company.Areas do
            if state.Unlocked and areasById[id] then
                result[id] = true
            end
        end
    end
    if next(result) == nil then
        result.CityCenter = true
    end
    return result
end

function CompanyService.employeeCount(player): number
    local company = getCompany(player)
    return company and #company.Employees or 0
end

function CompanyService.vehicleCount(player): number
    local company = getCompany(player)
    return company and #company.Vehicles or 0
end

-- What the client needs to know without opening the computer (see StateService).
function CompanyService.summary(player)
    local company = getCompany(player)
    if not company then
        return nil
    end
    local open = 0
    for _, complaint in company.Complaints do
        if complaint.Status == "Open" then
            open += 1
        end
    end
    -- Who works for the company, for the wardens walking in the city and the desks (client).
    -- Rate = what this one earns per real second after wages, boosts included: the "+$" pops
    -- over each warden show exactly this, so an office and a field warden compare honestly.
    local staff = {}
    local now = clock()
    local stats = StatService.getAll(player)
    local reward = averageReward(player) * reputationMultiplier(company)
    local multiplier = EconomyService.moneyMultiplier(player)
    for _, employee in company.Employees do
        local onDuty = isOnShift(employee, now)
        local gross, salary = expectedHourly(player, company, employee, stats, reward)
        local rate = if onDuty then math.max(gross * multiplier - salary, 0) / HOUR_SECONDS else 0
        table.insert(staff, {
            Name = employee.Name,
            AreaId = employee.AreaId,
            OnDuty = onDuty,
            Role = roleOf(employee),
            Rate = math.floor(rate * 100 + 0.5) / 100,
        })
    end
    return {
        Version = versions[player] or 0,
        Name = company.Name,
        OpenComplaints = open,
        Staff = staff,
        FieldSlots = fieldSlots(player),
        UnlockedAreas = CompanyService.unlockedAreas(player), -- the maps grey out the rest
        Balance = EconomyService.getMoney(player), -- co-owners spend this shared money
    }
end

function CompanyService.start()
    GameEvents.on("TicketIssued", function(event)
        event.TicketNo = recordPlayerTicket(event.Player, event)
    end)
    -- Balance and level are part of the snapshot.
    GameEvents.on("MoneyChanged", changed)
    GameEvents.on("ProgressChanged", changed)
    GameEvents.on("HQChanged", changed)
    GameEvents.on("TicketRejected", function(player, _, kind)
        local company = getCompany(player)
        if company and REJECT_REPUTATION[kind] then
            changeReputation(company, REJECT_REPUTATION[kind])
            changed(player)
        end
    end)
    StatService.addProvider(function(player)
        local company = getCompany(player)
        return { TicketReward = { Bonus = if company then reputationMultiplier(company) - 1 else 0 } }
    end)

    for _, part in CollectionService:GetTagged(C.ComputerTag) do
        setupComputer(part)
    end
    CollectionService:GetInstanceAddedSignal(C.ComputerTag):Connect(setupComputer)

    Remotes.getFunction("CompanyGet").OnServerInvoke = function(player)
        return snapshot(companyActor(player))
    end

    Remotes.getFunction("CompanyAction").OnServerInvoke = function(player, action, args)
        local now = os.clock()
        if lastAction[player] and now - lastAction[player] < 0.15 then
            return { ok = false, reason = K("reason.wait") }
        end
        lastAction[player] = now

        local handler = type(action) == "string" and ACTIONS[action]
        -- a co-owner runs the party owner's company
        local actor = companyActor(player)
        local company = getCompany(actor)
        if not handler or not company then
            return { ok = false, reason = K("reason.invalid") }
        end
        if not nearComputer(player) then
            return { ok = false, reason = K("reason.go_to_computer") }
        end
        if type(args) ~= "table" then
            args = {}
        end
        local ok, result, reason = pcall(handler, actor, company, args)
        if not ok then
            warn("[CompanyService] " .. action .. " failed: " .. tostring(result))
            return { ok = false, reason = K("reason.error") }
        end
        if result then
            changed(actor)
        end
        return { ok = result, reason = reason, snapshot = snapshot(actor) }
    end

    Players.PlayerRemoving:Connect(function(player)
        versions[player] = nil
        lastAction[player] = nil
    end)

    task.spawn(function()
        while true do
            task.wait(HOUR_SECONDS)
            for _, player in Players:GetPlayers() do
                task.spawn(function()
                    local ok, err = pcall(tick, player)
                    if not ok then
                        warn("[CompanyService] tick failed for " .. player.Name .. ": " .. tostring(err))
                    end
                end)
            end
        end
    end)
end

return CompanyService
