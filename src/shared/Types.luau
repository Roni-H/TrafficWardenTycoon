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
    Level: number,
    XP: number,
    Owned: { [string]: number }, -- itemId -> count
    Equipped: { [string]: string }, -- slot -> itemId
    HQ: { Stage: number, Layout: number, Style: { [string]: any }, Items: { any } },
}

return {}
