--!nonstrict
--[[
    GameEvents - the server's internal event bus. Services announce what happened and
    don't need to know who cares. Listeners run synchronously in registration order; one
    failing listener never stops the others. Listeners must not yield.

    Events:
      TicketIssued(event)   { Player, Plate, Violation, Reward, Photos, Location, Payment,
                              Permit, TicketNo } - CompanyService fills in TicketNo
      TicketRejected(player, plate, kind)   kind: "legal" | "reason" | "cleared"
      CarInspected(player, plate), LegalCarCleared(player, plate)
      EmployeeTickets(player, count), LevelUp(player, level), ProgressChanged(player)
      MoneyChanged(player), TicketsChanged(player), UpgradesChanged(player)
      StatsChanged(player), CompanyChanged(player), ShiftChanged(player), HQChanged(player)
      ParkourFinished(player, seconds), CodeRedeemed(player, code)
      SecretsChanged(player)   one of uncle's secrets was opened (SecretService)
      Rebirth(player, count)   promotion done, count = new data.Rebirths (RebirthService)
]]

local GameEvents = {}

local listeners = {} -- [eventName] = { callback }

function GameEvents.on(name: string, callback)
    listeners[name] = listeners[name] or {}
    table.insert(listeners[name], callback)
end

function GameEvents.fire(name: string, ...)
    for _, callback in listeners[name] or {} do
        local ok, err = pcall(callback, ...)
        if not ok then
            warn("[GameEvents] " .. name .. " listener failed: " .. tostring(err))
        end
    end
end

return GameEvents
