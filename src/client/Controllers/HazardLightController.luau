--!strict
--[[
    HazardLightController - blinks the warning lights on each client:

      HazardLight   hazard lights of parked cars and the tow truck beacon (ViolationService)
      PatrolBeacon  light bar of a patrol car, flashing while someone sits in its DriveSeat;
                    attribute Blink = 1 or 2 says which half of the bar (GearService)

    The servers tag those parts and never touch them again. The blink is a local change, so
    the server no longer replicates Transparency/PointLight changes to every player a few
    times a second. The phase comes from the server clock, so every player sees the same
    lights blink at the same moment.
]]

local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local HazardLightController = {}

local HAZARD_TAG = "HazardLight" -- same string as HAZARD_TAG in ViolationService
local HAZARD_HALF_PERIOD = 0.45 -- seconds on, then seconds off
local HAZARD_ON, HAZARD_OFF = 0, 0.7

local BEACON_TAG = "PatrolBeacon" -- set in GearService.lightBar
local BEACON_HALF_PERIOD = 0.35
local BEACON_ON, BEACON_DIM, BEACON_IDLE = 0, 0.75, 0.15 -- flash on / flash off / parked

local function phase(halfPeriod: number): boolean
    return math.floor(Workspace:GetServerTimeNow() / halfPeriod) % 2 == 0
end

local function applyHazard(part: Instance, on: boolean)
    if part:IsA("BasePart") then
        part.Transparency = if on then HAZARD_ON else HAZARD_OFF
    end
end

local function applyBeacon(lamp: Instance, first: boolean)
    if not lamp:IsA("BasePart") then
        return
    end
    local car = lamp.Parent
    local seat = car and car:FindFirstChild("DriveSeat")
    local active = false
    if seat and (seat:IsA("VehicleSeat") or seat:IsA("Seat")) then
        active = (seat :: any).Occupant ~= nil
    end
    local on = active and ((lamp:GetAttribute("Blink") == 1) == first)
    lamp.Transparency = if on then BEACON_ON elseif active then BEACON_DIM else BEACON_IDLE
    local light = lamp:FindFirstChildOfClass("PointLight")
    if light then
        light.Enabled = on
    end
end

-- Runs apply on every tagged part at each phase change, and at once on parts that stream in.
local function blink(tag: string, halfPeriod: number, apply: (Instance, boolean) -> ())
    CollectionService:GetInstanceAddedSignal(tag):Connect(function(part)
        apply(part, phase(halfPeriod))
    end)
    task.spawn(function()
        while true do
            -- sleep to the next phase boundary instead of a fixed wait, so it cannot drift
            local now = Workspace:GetServerTimeNow()
            task.wait(halfPeriod - now % halfPeriod + 0.01)
            local on = phase(halfPeriod)
            for _, part in CollectionService:GetTagged(tag) do
                apply(part, on)
            end
        end
    end)
end

function HazardLightController.start()
    blink(HAZARD_TAG, HAZARD_HALF_PERIOD, applyHazard)
    blink(BEACON_TAG, BEACON_HALF_PERIOD, applyBeacon)
end

return HazardLightController
