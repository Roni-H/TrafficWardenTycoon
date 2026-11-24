--!strict
--[[
    Shared type definitions. Usage:
        local Types = require(ReplicatedStorage.Shared.Types)
        local data: Types.PlayerData = ...
]]

export type PlayerData = {
    Version: number,
    Money: number,
    TotalTickets: number,
    Upgrades: { [string]: number }, -- upgradeId -> level
}

return {}
