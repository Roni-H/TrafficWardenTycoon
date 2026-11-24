--!nonstrict
-- ClockService - keeps the sky in step with GameClock.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameClock = require(ReplicatedStorage.Shared.GameClock)

local UPDATE_SECONDS = 1

local ClockService = {}

function ClockService.start()
    task.spawn(function()
        while true do
            Lighting.ClockTime = GameClock.now().Hours
            task.wait(UPDATE_SECONDS)
        end
    end)
end

return ClockService
