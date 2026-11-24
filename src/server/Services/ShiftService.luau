--!nonstrict
-- ShiftService - counts the warden's work since joining (phone home screen and Vuoro app).

local Players = game:GetService("Players")

local GameEvents = require(script.Parent.Parent.GameEvents)

local ShiftService = {}

local shifts = {} -- [player] = { StartedAt, Inspections, Tickets, Rejected, Earned }
local inspected = {} -- [player] = { [plate] = true }, so a re-check isn't counted twice

function ShiftService.setup(player)
    shifts[player] = { StartedAt = os.time(), Inspections = 0, Tickets = 0, Rejected = 0, Earned = 0 }
    inspected[player] = {}
end

function ShiftService.get(player)
    return shifts[player]
end

function ShiftService.start()
    GameEvents.on("CarInspected", function(player, plate)
        local shift = shifts[player]
        if shift and not inspected[player][plate] then
            inspected[player][plate] = true
            shift.Inspections += 1
            GameEvents.fire("ShiftChanged", player)
        end
    end)
    GameEvents.on("TicketIssued", function(event)
        local shift = shifts[event.Player]
        if shift then
            shift.Tickets += 1
            shift.Earned += event.Reward
            GameEvents.fire("ShiftChanged", event.Player)
        end
    end)
    GameEvents.on("TicketRejected", function(player)
        local shift = shifts[player]
        if shift then
            shift.Rejected += 1
            GameEvents.fire("ShiftChanged", player)
        end
    end)
    Players.PlayerRemoving:Connect(function(player)
        shifts[player] = nil
        inspected[player] = nil
    end)
end

return ShiftService
