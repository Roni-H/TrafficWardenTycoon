--!nonstrict
--[[
    AdminService - test commands typed in the chat (Config.Admin.Commands):
        /money      adds Config.Admin.MoneyAmount
        /maxlevel   raises the player to the highest level

    Only for the place owner, Config.Admin.UserIds and everyone in Studio. The check is on the
    server; the chat client is never trusted.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Format = require(Shared.Format)
local Locale = require(Shared.Locale)
local Remotes = require(Shared.Remotes)

local EconomyService = require(script.Parent.EconomyService)
local ProgressionService = require(script.Parent.ProgressionService)

local A = Config.Admin

local AdminService = {}

local lastUse = {} -- [player] = os.clock()

local function isAdmin(player): boolean
    return RunService:IsStudio()
        or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
        or table.find(A.UserIds, player.UserId) ~= nil
end

local HANDLERS = {}

function HANDLERS.Money(player)
    if EconomyService.addMoney(player, A.MoneyAmount) then
        return Locale.token("admin.money", { amount = Format.money(A.MoneyAmount) })
    end
    return nil
end

function HANDLERS.MaxLevel(player)
    if ProgressionService.setMaxLevel(player) then
        return Locale.token("admin.max_level")
    end
    return Locale.token("reason.top_level")
end

local function run(name, source)
    local player = Players:GetPlayerByUserId(source.UserId)
    if not player or not isAdmin(player) then
        return
    end
    local now = os.clock()
    if lastUse[player] and now - lastUse[player] < A.CooldownSeconds then
        return
    end
    lastUse[player] = now
    local message = HANDLERS[name](player)
    if message then
        print(string.format("[AdminService] %s used %s", player.Name, name))
        Remotes.get("Notify"):FireClient(player, message)
    end
end

function AdminService.start()
    for name, alias in A.Commands do
        local command = Instance.new("TextChatCommand")
        command.Name = "Admin" .. name
        command.PrimaryAlias = alias
        command.AutocompleteVisible = false
        command.Triggered:Connect(function(source)
            run(name, source)
        end)
        command.Parent = TextChatService
    end
    Players.PlayerRemoving:Connect(function(player)
        lastUse[player] = nil
    end)
end

return AdminService
