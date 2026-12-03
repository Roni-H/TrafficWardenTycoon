--!strict
--[[
    Onboarding - the facts the new-player opening shares between server and client.

    Story: "Your uncle left you this place." A new player's office starts run-down (broken
    sign, dirty windows, junk in the yard). The guide (TutorialService) is the player's first
    work day, switching between the street and the office so there is always one small goal:

        Inspect -> Decide (the first ticket) -> Repair (the new sign) -> Patrol (write a few
        tickets; one driver runs back) -> Desk -> Hire -> Fixup (clear the junk: the first
        thing to save up for) -> Property -> Upgrade -> Level5 -> PatrolCar -> Level10

    Repair and the fixups use the toolbox by the front door: hold E, pay, and that piece of the
    uncle's mess is gone at once (Config.Intro.RepairCost / Config.Intro.Fixups). The broken
    sign needs no save field: it hangs while the guide is not past Repair. The fixups are saved
    in data.HQ.Fixups; reaching the Cleanup level (HQCatalog.Tower) fixes the rest for free.

        Onboarding.STEPS                    guide step ids in order (TutorialService.STEPS)
        Onboarding.INDEX[id]                step id -> index
        Onboarding.REPAIR_STEP              guide step index of Repair
        Onboarding.isRundown(step)          true while the sign should hang broken
        Onboarding.nextFixup(level, fixups) the next repair the toolbox offers, or nil
        Onboarding.kitPoint(level)          the toolbox, as an offset from HQCatalog.Origin
        Onboarding.signPoint(level)         the front sign, as an offset from HQCatalog.Origin

    Offsets go through PlotLayout.point / myPoint to land on a plot.
]]

local Config = require(script.Parent.Config)
local HQCatalog = require(script.Parent.HQCatalog)
local HQLayout = require(script.Parent.HQLayout)

local Onboarding = {}

Onboarding.STEPS = {
    "Inspect", "Decide", "Repair", "Patrol", "Desk", "Hire", "Fixup", "Property", "Upgrade", "Level5", "PatrolCar", "Level10",
}
Onboarding.INDEX = {} :: { [string]: number }
for index, id in Onboarding.STEPS do
    Onboarding.INDEX[id] = index
end
Onboarding.DONE = #Onboarding.STEPS + 1 -- tutorial.Step at / past this = the guide is finished

Onboarding.REPAIR_STEP = Onboarding.INDEX.Repair
-- How close (studs) the warden must stand to the toolbox to repair (server check).
Onboarding.REPAIR_DISTANCE = 22

function Onboarding.isRundown(step: number?): boolean
    return step ~= nil and step <= Onboarding.REPAIR_STEP
end

-- The next repair the toolbox offers: the first one in Config.Intro.Fixups not bought yet,
-- if the level allows it. nil once all are bought or the Cleanup level fixed the office.
function Onboarding.nextFixup(level: number, fixups: { [string]: boolean }?): any
    if HQCatalog.hasTower(level, "Cleanup") then
        return nil
    end
    for _, fixup in Config.Intro.Fixups do
        if not (fixups and fixups[fixup.Id]) then
            return if level >= fixup.Level then fixup else nil
        end
    end
    return nil
end

-- The first repair not bought yet, even when the level does not allow it yet (NextGoal).
function Onboarding.pendingFixup(level: number, fixups: { [string]: boolean }?): any
    if HQCatalog.hasTower(level, "Cleanup") then
        return nil
    end
    for _, fixup in Config.Intro.Fixups do
        if not (fixups and fixups[fixup.Id]) then
            return fixup
        end
    end
    return nil
end

local function depthFor(level: number): number
    return HQCatalog.Stages[HQLayout.stageFor(level)].Depth
end

-- Beside the front door, on the pavement (the door is the middle 2 * DoorCells cells).
function Onboarding.kitPoint(level: number): Vector3
    return Vector3.new(-8, 0, -(depthFor(level) + 4))
end

-- Matches HQRendererCore's front sign (above the door).
function Onboarding.signPoint(level: number): Vector3
    return Vector3.new(0, 12, -(depthFor(level) + 0.3))
end

return Onboarding
