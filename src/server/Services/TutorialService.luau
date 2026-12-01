--!nonstrict
--[[
    TutorialService - the new-player guide. Short and fast: the player writes tickets within
    seconds and has a working office within a couple of minutes. The steps follow what the
    player actually does, so the guide can never get out of step with the game:

      1 Inspect    walk to the car the arrow shows, press E (CarInspected)
      2 Decide     pick the right answer (the first car is always a Rare one: big reveal)
      3 Repair     hold E at the toolbox by the door: the uncle's run-down office gets its
                   new company sign (RepairSign, Config.Intro.RepairCost, Shared/Onboarding)
      4 Desk       walk onto the green desk pad in your office (first desk is free)
      5 Hire       hold E on the blue pad: hire your first office warden (free)
      6 Property   open the property tablet and build something / change the look
      7 Upgrade    buy a first upgrade
      8 Level5     reach level 5
      9 PatrolCar  buy a patrol car (GearChanged)
     10 Level10    reach level 10 -> done

    Progress is saved in data.Tutorial = { Step, Count, V, Graduated }; Step > #STEPS means
    finished. Graduated: after the guide Sgt. Max called the player back to the HQ, said his
    goodbye and left (AssistantController); skipping the guide sends him off as well.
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
local Format = require(ReplicatedStorage.Shared.Format)
local Gear = require(ReplicatedStorage.Shared.Gear)
local Locale = require(ReplicatedStorage.Shared.Locale)
local Onboarding = require(ReplicatedStorage.Shared.Onboarding)
local PlotLayout = require(ReplicatedStorage.Shared.PlotLayout)
local Remotes = require(ReplicatedStorage.Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local ProgressionService = require(script.Parent.ProgressionService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local TutorialService = {}

local VERSION = 4
local STEPS = { "Inspect", "Decide", "Repair", "Desk", "Hire", "Property", "Upgrade", "Level5", "PatrolCar", "Level10" }
TutorialService.STEPS = STEPS
local INDEX = {}
for index, id in STEPS do
    INDEX[id] = index
end
assert(INDEX.Repair == Onboarding.REPAIR_STEP, "Onboarding.REPAIR_STEP must match TutorialService.STEPS")

-- Saves from older guides: step index there -> step index now. v2 -> v3, then v3 -> v4.
-- v2: Inspect, Decide, Three, Desk, Hire, Upgrade, Level5, PatrolCar, Level10
-- v3: Inspect, Decide, Desk, Hire, Property, Upgrade, Level5, PatrolCar, Level10
local MIGRATE = {
    [2] = { 1, 2, 3, 3, 4, 6, 7, 8, 9 },
    -- a v3 save past Decide has its office already: it skips Repair (never run-down)
    [3] = { 1, 2, 4, 5, 6, 7, 8, 9, 10 },
}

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
            -- the first ticket is in: on to the repair (TicketsChanged can come before
            -- TicketIssued, so this must not jump past Repair)
            setStep(player, INDEX.Repair)
        elseif step == "Repair" and PlotLayout.hqPlotOf(player) ~= PlotLayout.plotOf(player) then
            -- works in a party owner's office: that office is not theirs to repair
            setStep(player, INDEX.Desk, true)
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
    -- saves from an older guide: restart at the closest step now, catchUp skips the rest
    while tutorial and (tutorial.V or 2) < VERSION do
        local from = tutorial.V or 2
        local map = MIGRATE[from]
        if map then
            if tutorial.Step > #map then
                tutorial.Step = #STEPS + 1 -- finished there, finished here
            else
                tutorial.Step = map[tutorial.Step] or tutorial.Step
            end
            tutorial.Count = 0
        end
        tutorial.V = from + 1
    end
    catchUp(player)
    paying[player] = nil
    -- Studio-only test hook: the Player attribute DevGuideStep = n puts the guide on step n
    -- (11 = finished, Max waiting to say goodbye); nothing is paid
    if game:GetService("RunService"):IsStudio() then
        player:GetAttributeChangedSignal("DevGuideStep"):Connect(function()
            local step = tonumber(player:GetAttribute("DevGuideStep"))
            local current = state(player)
            if step and current then
                current.Step = math.clamp(math.floor(step), 1, #STEPS + 1)
                current.Count = 0
                current.Graduated = false
                GameEvents.fire("TutorialChanged", player)
            end
        end)
    end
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
        tutorial.Graduated = true -- skipped: no goodbye scene either
        GameEvents.fire("TutorialChanged", player)
        return true
    end
    Remotes.getFunction("AssistantGraduate").OnServerInvoke = function(player)
        local tutorial = state(player)
        if not tutorial or tutorial.Step <= #STEPS then
            return false
        end
        if not tutorial.Graduated then
            tutorial.Graduated = true
            GameEvents.fire("TutorialChanged", player)
        end
        return true
    end

    -- Guide step Repair: the new company sign for the uncle's run-down office.
    local repairing = {} -- [player] = true while a repair is being paid (no double charge)
    Remotes.getFunction("RepairSign").OnServerInvoke = function(player)
        if current(player) ~= "Repair" or repairing[player] then
            return { ok = false }
        end
        local _, data = state(player)
        local plot = PlotLayout.plotOf(player)
        local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
        if not data or not plot or not root then
            return { ok = false }
        end
        local kit = PlotLayout.point(plot, Onboarding.kitPoint(data.Level or 1))
        local offset = root.Position - kit
        if Vector2.new(offset.X, offset.Z).Magnitude > Onboarding.REPAIR_DISTANCE then
            return { ok = false, reason = Locale.token("repair.too_far") }
        end
        local cost = Config.Intro.RepairCost
        repairing[player] = true
        local paid = EconomyService.spend(player, cost)
        if paid then
            advanceFrom(player, "Repair")
        end
        repairing[player] = nil
        if not paid then
            return { ok = false, reason = Locale.token("repair.need_money", { amount = Format.money(cost) }) }
        end
        return { ok = true }
    end
    game:GetService("Players").PlayerRemoving:Connect(function(player)
        visits[player] = nil
        paying[player] = nil
    end)
end

return TutorialService
