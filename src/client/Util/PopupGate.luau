--!nonstrict
--[[
    PopupGate - when an offer / reward pop-up may open by itself (Starter Pack, daily reward).
    A player who just joined wants to play first, so a pop-up waits until the intro is over,
    the new-player guide is past the office and property steps, `afterSeconds` of play have
    gone by (Config.Popups) and nothing else is open (a car inspection, the phone, driving ...).

        PopupGate.wait(Config.Popups.StarterPackAfterSeconds, { "DailyOpen" })  -- yields

    A pop-up can still be up when play starts again (it opened while the player walked to the
    next car, then they pressed E). PopupGate.show opens it through the gate and, while it is up,
    steps aside for play: an inspection, an excuse or a drive closes it, and it comes back later.

        PopupGate.show(Config.Popups.DailyAfterSeconds, { "StarterOpen" }, open, close, isOpen)
]]

local ClientState = require(script.Parent:WaitForChild("ClientState"))
local UiBus = require(script.Parent:WaitForChild("UiBus"))

local PopupGate = {}

local BUSY = {
    "IntroPlaying", "WelcomeShowing", "TabletOpen", "UpgradesOpen", "CarsOpen", "PhoneOpen", "SettingsOpen", "ComputerOpen",
    "InspectOpen", "MapOpen", "PartyOpen", "LeaderboardOpen", "Driving",
    "AssistantTalking", -- Sgt. Max is saying something (AssistantController)
    "ExcuseOpen", -- a driver's excuse is waiting for an answer (DriverController)
    "OfflineOpen", -- the "while you were away" card (OfflineController)
    "StayOfferOpen", -- the "don't go yet" offer (StayOfferController)
}
-- guide steps up to Property (Shared/Onboarding.STEPS): no pop-ups, the player is learning
local GUIDE_QUIET_UNTIL = require(game:GetService("ReplicatedStorage"):WaitForChild("Shared"):WaitForChild("Onboarding")).INDEX.Property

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
    while true do
        if busy(extra) then
            calm = 0
        else
            calm += 0.5
        end
        if calm >= 2 then
            return -- right after a calm check: no gap where an inspection could start unseen
        end
        task.wait(0.5)
    end
end

-- play that a pop-up must never cover; when one of these starts, an open pop-up closes
local PLAY = { "InspectOpen", "ExcuseOpen", "Driving" }
local watchers = {}
for _, key in PLAY do
    UiBus.observe(key, function(value)
        if value then
            for _, watcher in table.clone(watchers) do
                task.spawn(watcher)
            end
        end
    end)
end

-- Opens a pop-up through the gate; if play starts while it is up, closes it and opens it again
-- once the gate lets it (it comes back at most 3 times, then waits for the next request).
function PopupGate.show(afterSeconds: number, extra: { string }?, open: () -> (), close: () -> (), isOpen: () -> boolean, stillWanted: (() -> boolean)?)
    for _ = 1, 3 do
        PopupGate.wait(afterSeconds, extra)
        if stillWanted and not stillWanted() then
            return
        end
        open()
        if not isOpen() then
            return
        end
        local interrupted = false
        local function watcher()
            if isOpen() then
                interrupted = true
                close()
            end
        end
        table.insert(watchers, watcher)
        while isOpen() do
            task.wait(0.25)
        end
        table.remove(watchers, table.find(watchers, watcher))
        if not interrupted then
            return -- the player closed it (or bought / claimed): done
        end
        afterSeconds = 0
    end
end

return PopupGate
