--!nonstrict
--[[
    DriverService - drivers who come back to their car while the warden is at work, so a
    ticket is sometimes a little scene instead of a button press (Config.Drivers). The
    client draws the driver and the panels (DriverController); everything that pays is
    decided here.

      Runner   rolled when a car is first inspected. The driver sprints back: decide within
               Runner.Seconds and the ticket pays + Runner.Bonus ("Caught in the act!").
               Too slow and the driver gets away: the car drives off, nothing is paid.
      Excuse   rolled after a correct ticket. The driver turns up with a story and one clue
               that shows whether it is true:
                 a lie about the clue that was red ("I paid!" - Payment: none found), or
                 an emergency ("I'm a doctor!") with a fact that backs it up or gives it away.
               The warden answers Stand (the ticket stands) or LetGo (a warning). The fine is
               already paid; the outcome changes it by Factor x the fine (Busted / Fooled /
               Thanks / Complaint). No answer in time = Stand.

    ViolationService calls in: onInspect (the inspect view's Driver field), escaped
    (QuickDecide after the deadline), rewardFactor + afterTicket (onTicket). Only
    EconomyService changes money.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Locale = require(Shared.Locale)
local Onboarding = require(Shared.Onboarding)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)

local DriverService = {}

local D = Config.Drivers
local K = Locale.token
local random = Random.new()
local notify = Remotes.get("Notify")

-- Emergencies: a claim, and the fact that proves it (true) or gives it away (false).
local EMERGENCIES = {
    { Id = "Doctor", Icon = "\u{1FA7A}", LieIcon = "\u{1F6CD}\u{FE0F}" },
    { Id = "Vet", Icon = "\u{1F436}", LieIcon = "\u{1F3AE}" },
    { Id = "Baby", Icon = "\u{1F37C}", LieIcon = "\u{1F3B3}" },
    { Id = "Fire", Icon = "\u{1F9EF}", LieIcon = "\u{1F366}" },
}
-- Lies about the clue that was red: two stories each.
local LIE_STORIES = 2

local pending = {} -- [player] = { Plate, True, Reward, Expires, Serial }
local serials = {} -- [player] = number

local function progression()
    return require(script.Parent.ProgressionService)
end

local function levelOf(player)
    local data = DataService.get(player)
    return data and data.Level or 1
end

-- Past the guide's first cars (or a save from before the guide)?
local function guideAllows(player)
    local data = DataService.get(player)
    local tutorial = data and data.Tutorial
    return tutorial == nil or (tutorial.Step or 1) >= (Onboarding.INDEX[D.MinGuideStep] or Onboarding.DONE)
end

-- Guide step Patrol: the first runner is scripted, so every new player sees one early.
local function scriptedRunner(player)
    local ok, due = pcall(function()
        return require(script.Parent.TutorialService).runnerDue(player)
    end)
    return ok and due == true
end

-- Studio-only test hook: the Player attribute DevDriver = "Runner" / "Excuse" makes every
-- car do that (skipping the level and chance checks - never during the guide, though).
local function forced(player, kind)
    return game:GetService("RunService"):IsStudio() and player:GetAttribute("DevDriver") == kind and guideAllows(player)
end

local function applyDelta(player, amount)
    if amount > 0 then
        EconomyService.addMoney(player, amount)
        return amount
    elseif amount < 0 then
        -- never below zero: take what is there
        local take = math.min(-amount, math.max(EconomyService.getMoney(player), 0))
        if take > 0 then
            EconomyService.spend(player, take)
        end
        return -take
    end
    return 0
end

local function addXp(player, amount)
    if amount and amount > 0 then
        pcall(function()
            progression().addXp(player, amount)
        end)
    end
end

-- The car drives away (the runner got there first). Server side, so it is the same for all.
function DriverService.driveOff(case)
    local car = case.Car
    if not car or not car.Parent then
        return
    end
    case.Despawning = true
    if case.Prompt then
        case.Prompt.Enabled = false
    end
    car:SetAttribute("Handled", true)
    car:SetAttribute("DrivingOff", true)
    task.spawn(function()
        task.wait(0.8) -- the driver gets in
        local from = car:GetPivot()
        local forward = (case.GroundCF and case.GroundCF.LookVector) or from.LookVector
        local started = os.clock()
        local duration = 3
        while car.Parent do
            local t = math.clamp((os.clock() - started) / duration, 0, 1)
            car:PivotTo(from + forward * (60 * t * t)) -- pulls away, faster and faster
            if t >= 1 then
                break
            end
            task.wait()
        end
        car:Destroy()
    end)
end

-- Runner ----------------------------------------------------------------------------------

-- The inspect view's Driver field: { Kind = "Runner", Seconds = left } or nil.
function DriverService.onInspect(player, case)
    if not case.DriverRolled then
        case.DriverRolled = true
        local runner = D.Runner
        local scripted = case.Violation and not case.Vip and scriptedRunner(player)
        if scripted then
            require(script.Parent.TutorialService).runnerShown(player)
        end
        if case.Violation and not case.Vip and (scripted or forced(player, "Runner") or (guideAllows(player) and levelOf(player) >= runner.UnlockLevel
            and random:NextNumber() < runner.Chance)) then
            case.Runner = { UserId = player.UserId, Deadline = os.clock() + runner.Seconds }
            -- not decided in time: the driver drives off, even with the panel closed
            task.delay(runner.Seconds + runner.GraceSeconds, function()
                if case.Runner and not case.Ticketed and not case.Despawning
                    and not case.Cleared[player.UserId] and not case.Failed[player.UserId] then
                    case.Failed[player.UserId] = true
                    DriverService.driveOff(case)
                    if player.Parent then
                        notify:FireClient(player, K("driver.escaped"))
                    end
                end
            end)
        end
    end
    local runner = case.Runner
    if runner and runner.UserId == player.UserId then
        return { Kind = "Runner", Seconds = math.max(runner.Deadline - os.clock(), 0), Total = D.Runner.Seconds }
    end
    return nil
end

-- QuickDecide after the runner reached the car: too late.
function DriverService.escaped(player, case)
    local runner = case.Runner
    return runner ~= nil and runner.UserId == player.UserId and os.clock() > runner.Deadline + D.Runner.GraceSeconds
end

-- The ticket's money multiplier from a driver (1 + Bonus when the runner was beaten).
function DriverService.rewardFactor(player, case)
    local runner = case.Runner
    if runner and runner.UserId == player.UserId and os.clock() <= runner.Deadline + D.Runner.GraceSeconds then
        return 1 + D.Runner.Bonus
    end
    return 1
end

-- The runner was beaten (rewardFactor > 1): the XP on top.
function DriverService.caught(player)
    addXp(player, D.Runner.Xp)
end

-- Excuse ----------------------------------------------------------------------------------

local function resolve(player, choice)
    local entry = pending[player]
    if not entry then
        return nil
    end
    pending[player] = nil
    local E = D.Excuse
    local outcome
    if entry.True then
        outcome = if choice == "LetGo" then "Thanks" else "Complaint"
    else
        outcome = if choice == "LetGo" then "Fooled" else "Busted"
    end
    local rule = E[outcome]
    local amount = applyDelta(player, math.floor(entry.Reward * rule.Factor + 0.5))
    addXp(player, rule.Xp)
    return { ok = true, Outcome = outcome, Amount = amount, Xp = rule.Xp, True = entry.True }
end

-- After a correct ticket: maybe the driver turns up. fact = { Icon, Title, Text } of the clue
-- that was red (tokens). Returns the client's Excuse view or nil.
function DriverService.afterTicket(player, case, reward, fact)
    local E = D.Excuse
    if case.Runner or case.Vip or reward <= 0 or pending[player] then
        return nil
    end
    if not forced(player, "Excuse") and (not guideAllows(player) or levelOf(player) < E.UnlockLevel or random:NextNumber() >= E.Chance) then
        return nil
    end
    local isTrue = random:NextNumber() < E.TrueChance
    local claim, factView
    if not isTrue and fact and random:NextNumber() < 0.5 then
        -- a lie about the very clue that was wrong
        claim = K("excuse.lie." .. fact.Clue .. "." .. random:NextInteger(1, LIE_STORIES))
        factView = { Icon = fact.Icon, Text = Locale.format("{title}: {text}", { title = fact.Title, text = fact.Text }) }
    else
        local story = EMERGENCIES[random:NextInteger(1, #EMERGENCIES)]
        claim = K("excuse.claim." .. story.Id)
        factView = {
            Icon = if isTrue then story.Icon else story.LieIcon,
            Text = K("excuse.fact." .. story.Id .. (if isTrue then ".true" else ".false")),
        }
    end
    serials[player] = (serials[player] or 0) + 1
    local serial = serials[player]
    -- the client counts down E.Seconds (+3 for the inspect result and the driver walking up);
    -- GRACE more lets a click in the last moment arrive in time
    local GRACE = 1.5
    -- the Studio test hook also gives time to look at the bubble
    local seconds = if forced(player, "Excuse") then 45 else E.Seconds
    pending[player] = { Plate = case.Plate, True = isTrue, Reward = reward, Expires = os.clock() + seconds + 3 + GRACE }
    -- no answer: the ticket stands
    task.delay(seconds + 3 + GRACE + 1, function()
        if serials[player] == serial and pending[player] and player.Parent then
            local result = resolve(player, "Stand")
            if result then
                notify:FireClient(player, K("excuse.result." .. result.Outcome, { amount = Format.money(math.abs(result.Amount)) }))
            end
        end
    end)
    return {
        Plate = case.Plate,
        Claim = claim,
        Fact = factView,
        Seconds = seconds,
        -- what each answer would do, so the buttons can say it
        Fine = reward,
    }
end

function DriverService.start()
    Remotes.getFunction("DriverResponse").OnServerInvoke = function(player, plate, choice)
        local entry = pending[player]
        if type(plate) ~= "string" or (choice ~= "Stand" and choice ~= "LetGo") or not entry or entry.Plate ~= plate then
            return { ok = false }
        end
        if os.clock() > entry.Expires then
            choice = "Stand" -- answered too late
        end
        return resolve(player, choice)
    end
    Players.PlayerRemoving:Connect(function(player)
        pending[player] = nil
        serials[player] = nil
    end)
end

return DriverService
