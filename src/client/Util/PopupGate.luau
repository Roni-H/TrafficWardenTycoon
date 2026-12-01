--!nonstrict
--[[
    PopupGate - when an offer / reward pop-up may open by itself (Starter Pack, daily reward).
    A player who just joined wants to play first, so a pop-up waits until the intro is over,
    the new-player guide is past the office and property steps, `afterSeconds` of play have
    gone by (Config.Popups) and nothing else is open (a car inspection, the phone, driving ...).

        PopupGate.wait(Config.Popups.StarterPackAfterSeconds, { "DailyOpen" })  -- yields
]]

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local UiBus = require(script.Parent:WaitForChild("UiBus"))

local PopupGate = {}

local BUSY = {
    "IntroPlaying", "WelcomeShowing", "TabletOpen", "UpgradesOpen", "CarsOpen", "PhoneOpen", "ComputerOpen",
    "InspectOpen", "MapOpen", "PartyOpen", "LeaderboardOpen", "Driving",
    "AssistantTalking", -- Sgt. Max is saying something (AssistantController)
    "ExcuseOpen", -- a driver's excuse is waiting for an answer (DriverController)
    "OfflineOpen", -- the "while you were away" card (OfflineController)
    "StayOfferOpen", -- the "don't go yet" offer (StayOfferController)
}
local GUIDE_QUIET_UNTIL = 6 -- tutorial steps 1..6 (up to Property, TutorialService.STEPS): no pop-ups

local function busy(extra)
    for _, list in { BUSY, extra or {} } do
        for _, key in list do
            if UiBus.get(key) then
                return true
            end
        end
    end
    local tutorial = ClientState.get("Tutorial")
    return tutorial ~= nil and tutorial.Step ~= nil and tutorial.Step <= GUIDE_QUIET_UNTIL
end

-- Yields until a pop-up may open. extra: more UiBus flags that must be off.
function PopupGate.wait(afterSeconds: number, extra: { string }?)
    while UiBus.get("IntroPlaying") do
        task.wait(0.5)
    end
    -- play time counts from the end of the intro (or the join, when there was none)
    local from = os.clock()
    while os.clock() - from < afterSeconds do
        task.wait(1)
    end
    -- calm for a moment, not just between two windows
    local calm = 0
    while calm < 2 do
        if busy(extra) then
            calm = 0
        else
            calm += 0.5
        end
        task.wait(0.5)
    end
end

return PopupGate
