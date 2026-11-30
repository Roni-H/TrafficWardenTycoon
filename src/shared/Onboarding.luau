--!strict
--[[
    Onboarding - the facts the new-player opening shares between server and client.

    Story: "Your uncle left you this place." A new player's office starts run-down (broken
    sign, dirty windows, junk in the yard) for the first three guide steps:
    Inspect -> Decide (the first ticket) -> Repair. The Repair step is a toolbox by the front
    door: hold E, pay Config.Intro.RepairCost, and the office gets its new company sign at
    once. There is no extra save field: "run-down" simply means the guide is not past
    Repair yet, so every save that is further along (and every old save) looks normal.

        Onboarding.REPAIR_STEP              guide step index of Repair (TutorialService.STEPS)
        Onboarding.isRundown(step)          true while the office should look run-down
        Onboarding.kitPoint(level)          the toolbox, as an offset from HQCatalog.Origin
        Onboarding.signPoint(level)         the front sign, as an offset from HQCatalog.Origin

    Offsets go through PlotLayout.point / myPoint to land on a plot.
]]

local HQCatalog = require(script.Parent.HQCatalog)
local HQLayout = require(script.Parent.HQLayout)

local Onboarding = {}

-- Must match TutorialService.STEPS: Inspect, Decide, Repair, Desk, ...
Onboarding.REPAIR_STEP = 3
-- How close (studs) the warden must stand to the toolbox to repair (server check).
Onboarding.REPAIR_DISTANCE = 22

function Onboarding.isRundown(step: number?): boolean
    return step ~= nil and step <= Onboarding.REPAIR_STEP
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
