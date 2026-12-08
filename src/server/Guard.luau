--!nonstrict
--[[
    Guard - checks for anything a client hands the server. A client can send any value of
    any type (NaN, huge numbers, tables where a string belongs) and can fire events the game
    never would, so every remote handler checks its arguments with these before using them.

        Guard.finite(value)                 -> number? : a real number (no NaN / inf)
        Guard.int(value, min, max)          -> integer? in [min, max]
        Guard.string(value, maxLength)      -> string? no longer than maxLength
        Guard.ownsPass(player, passId)      -> boolean : asks Roblox (yields). Never trust
            PromptGamePassPurchaseFinished alone: a cheat can fire it with "purchased".

    Where players say they are is checked by MovementGuard (Services).
]]

local MarketplaceService = game:GetService("MarketplaceService")

local Guard = {}

function Guard.finite(value)
    if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
        return nil
    end
    return value
end

function Guard.int(value, min, max)
    local number = Guard.finite(value)
    if not number or number % 1 ~= 0 or (min and number < min) or (max and number > max) then
        return nil
    end
    return number
end

function Guard.string(value, maxLength)
    if type(value) ~= "string" or (maxLength and #value > maxLength) then
        return nil
    end
    return value
end

function Guard.ownsPass(player, passId)
    if type(passId) ~= "number" or passId <= 0 then
        return false
    end
    local ok, owns = pcall(MarketplaceService.UserOwnsGamePassAsync, MarketplaceService, player.UserId, passId)
    return ok and owns == true
end

return Guard
