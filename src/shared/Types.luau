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
    HQ: { Layout: number, Style: { [string]: number }, Items: { any }, NextId: number, Computer: { X: number, Z: number, R: number }?, Fixups: { [string]: boolean }? },
    Secrets: { [string]: boolean }?, -- uncle's secrets opened (Shared/Secrets)
}

return {}
