--!nonstrict
--[[
    TutorialService - the new-player guide. Short and fast: the player writes tickets within
    seconds and has a working office within a couple of minutes. The steps follow what the
    player actually does, so the guide can never get out of step with the game:

      1 Inspect    walk to the car the arrow shows, press E (CarInspected)
      2 Decide     pick the right answer (the first car is always a Rare one: big reveal)
      3 Desk       walk onto the green desk pad in your office (first desk is free)
      4 Hire       hold E on the blue pad: hire your first office warden (free)
      5 Property   open the property tablet and build something / change the look
      6 Upgrade    buy a first upgrade
      7 Level5     reach level 5
      8 PatrolCar  buy a patrol car (GearChanged)
      9 Level10    reach level 10 -> done

    Progress is saved in data.Tutorial = { Step, Count, V }; Step > #STEPS means finished.
    The client (TutorialController) draws the card, the world arrow and the UI spotlight.

    Every step the player really finishes pays Config.Tutorial.StepXp / StepMoney, so the
    first minutes are a quick run of rewards and level-ups. data.Tutorial.Reward tells the
    client what was just paid (Serial changes each time). Steps skipped on join (old saves)
    or with the Skip button pay nothing.

    Also counts visits (data.Visits): StateService key "Visit" = { New, Count } lets the
    client say "Welcome" or "Welcome back" after the intro.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local ProgressionService = require(script.Parent.ProgressionService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local TutorialService = {}

local VERSION = 3
local STEPS = { "Inspect", "Decide", "Desk", "Hire", "Property", "Upgrade", "Level5", "PatrolCar", "Level10" }
TutorialService.STEPS = STEPS
local INDEX = {}
for index, id in STEPS do
    INDEX[id] = index
end

local function state(player)
    local data = DataService.get(player)
    return data and data.Tutorial, data
end

local function current(player)
    local tutorial = state(player)
    return tutorial and STEPS[tutorial.Step]
end

local visits = {} -- [player] = { New, Count }
local paying = {} -- [player] = true while setStep pays (no rewards during setup / skip)

local function setStep(player, step, noReward)
    local tutorial = state(player)
    if not tutorial or step <= tutorial.Step then
        return
    end
    local from = tutorial.Step
    tutorial.Step = step
    tutorial.Count = 0
    -- pay for every step finished on the way (the state is set first: paying XP can level
    -- up, which runs catchUp again)
    local xp, money = 0, 0
    if not noReward and paying[player] ~= false then
        for index = from, math.min(step - 1, #STEPS) do
            local id = STEPS[index]
            xp += Config.Tutorial.StepXp[id] or 0
            money += Config.Tutorial.StepMoney[id] or 0
        end
    end
    if xp > 0 or money > 0 then
        tutorial.Reward = { Step = STEPS[step - 1] or "", Xp = xp, Money = money, Serial = ((tutorial.Reward and tutorial.Reward.Serial) or 0) + 1 }
    end
    GameEvents.fire("TutorialChanged", player)
    if money > 0 then
        EconomyService.addMoney(player, money)
    end
    if xp > 0 then
        ProgressionService.addXp(player, xp)
    end
end

local function hasDesk(data)
    for _, item in (data.HQ and data.HQ.Items) or {} do
        if item.Item == "Workstation" then
            return true
        end
    end
    return false
end

-- The office has been made one's own: something besides desks / garages, or a new look.
local function customised(data)
    local hq = data.HQ
    if not hq then
        return false
    end
    local desks = 0
    for _, item in hq.Items or {} do
        if item.Item == "Workstation" then
            desks += 1
        elseif item.Item ~= "GarageBay" then
            return true
        end
    end
    if desks >= 2 then
        return true -- the guide's free desk + one more built from the tablet
    end
    return (hq.Layout or 1) ~= 1 or next(hq.Style or {}) ~= nil
end

local function hasStaff(data)
    return data.Company ~= nil and data.Company.Employees ~= nil and #data.Company.Employees > 0
end

-- Skips steps that the player has already done some other way (older saves, or a
-- level gained before the step came up). Loops until nothing more can be skipped.
local function catchUp(player)
    local tutorial, data = state(player)
    if not tutorial then
        return
    end
    for _ = 1, #STEPS do
        local step = STEPS[tutorial.Step]
        if not step then
            return
        end
        local ownsCar = false
        for _, car in Gear.Cars do
            if data.Owned and data.Owned[car.Id] then
                ownsCar = true
            end
        end
        local before = tutorial.Step
        if data.Level >= 10 then
            setStep(player, #STEPS + 1)
        elseif tutorial.Step <= INDEX.Decide and (data.TotalTickets or 0) >= 1 then
            setStep(player, INDEX.Desk)
        elseif step == "Desk" and hasDesk(data) then
            setStep(player, INDEX.Hire)
        elseif step == "Hire" and hasStaff(data) then
            setStep(player, INDEX.Property)
        elseif step == "Property" and customised(data) then
            setStep(player, INDEX.Upgrade)
        elseif step == "Upgrade" and next(data.Upgrades) ~= nil then
            setStep(player, INDEX.Level5)
        elseif step == "Level5" and data.Level >= 5 then
            setStep(player, INDEX.PatrolCar)
        elseif step == "PatrolCar" and ownsCar then
            setStep(player, INDEX.Level10)
        end
        if tutorial.Step == before then
            return
        end
    end
end

local function advanceFrom(player, id)
    if current(player) == id then
        setStep(player, INDEX[id] + 1)
        catchUp(player)
    end
end

local function decided(player, correct)
    local step = current(player)
    if step == "Inspect" then
        -- decided straight from the world prompt: count it as both steps
        advanceFrom(player, "Inspect")
        step = current(player)
    end
    -- one decision is enough: straight on to the office (a wrong one teaches as well)
    if step == "Decide" then
        advanceFrom(player, "Decide")
    end
    local _ = correct
end

function TutorialService.visitInfo(player)
    return visits[player] or { New = false, Count = 1 }
end

function TutorialService.setup(player)
    local tutorial, data = state(player)
    if data then
        -- an old save without Visits that has played already is not new
        local new = (data.Visits or 0) == 0 and (data.TotalTickets or 0) == 0 and data.Level <= 1 and (data.XP or 0) == 0
        data.Visits = (data.Visits or 0) + 1
        visits[player] = { New = new, Count = data.Visits }
    end
    -- skipping steps of an old save on join pays nothing
    paying[player] = false
    if tutorial and tutorial.V ~= VERSION then
        -- saves from the old 9-step guide: restart at the closest new step, catchUp skips the rest
        -- v2 order: Inspect, Decide, Three, Desk, Hire, Upgrade, Level5, PatrolCar, Level10
        local fromV2 = { 1, 2, 3, 3, 4, 6, 7, 8, 9 }
        tutorial.V = VERSION
        if tutorial.Step <= #STEPS then
            tutorial.Step = fromV2[tutorial.Step] or tutorial.Step
            tutorial.Count = 0
        end
    end
    catchUp(player)
    paying[player] = nil
end

function TutorialService.start()
    GameEvents.on("CarInspected", function(player)
        advanceFrom(player, "Inspect")
    end)
    GameEvents.on("TicketIssued", function(event)
        decided(event.Player, true)
    end)
    GameEvents.on("LegalCarCleared", function(player)
        decided(player, true)
    end)
    GameEvents.on("TicketRejected", function(player)
        decided(player, false)
    end)
    for _, name in { "HQChanged", "CompanyChanged", "UpgradesChanged", "GearChanged", "ProgressChanged", "TicketsChanged" } do
        GameEvents.on(name, function(player)
            if typeof(player) == "Instance" then
                catchUp(player)
            end
        end)
    end

    Remotes.getFunction("TutorialSkip").OnServerInvoke = function(player)
        local tutorial = state(player)
        if not tutorial then
            return false
        end
        setStep(player, #STEPS + 1, true)
        return true
    end
    game:GetService("Players").PlayerRemoving:Connect(function(player)
        visits[player] = nil
        paying[player] = nil
    end)
end

return TutorialService
