--!nonstrict
--[[
    AdminService - test commands typed in the chat (Config.Admin.Commands):
        /money      adds Config.Admin.MoneyAmount
        /maxlevel   raises the player to the highest level
        /level n    sets the level to n (testing the HQ stages)
        /codes      opens the redeem code tool (Client AdminCodesController, CodeService)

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

local groupRank = {} -- [player] = rank in the owning group (looked up once)

function AdminService.isAdmin(player): boolean
    if RunService:IsStudio()
        or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
        or table.find(A.UserIds, player.UserId) ~= nil
    then
        return true
    end
    -- a group game: the group's owner and admins (rank 254+)
    if game.CreatorType == Enum.CreatorType.Group then
        if groupRank[player] == nil then
            local ok, rank = pcall(player.GetRankInGroup, player, game.CreatorId)
            groupRank[player] = if ok then rank else 0
        end
        return groupRank[player] >= 254
    end
    return false
end

local HANDLERS = {}

local isAdmin = AdminService.isAdmin

function HANDLERS.Codes(player)
    Remotes.get("AdminCodesOpen"):FireClient(player)
    return nil
end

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

-- "/level 20": the number after the command, checked here (the chat text is the player's).
function HANDLERS.Level(player, text)
    local level = tonumber(string.match(text or "", "^%S+%s+(%d+)"))
    if not level or not ProgressionService.setLevel(player, level) then
        return Locale.token("reason.invalid")
    end
    return Locale.token("admin.level", { level = math.clamp(level, 1, Config.Progression.MaxLevel) })
end

local function run(name, source, text)
    local player = Players:GetPlayerByUserId(source.UserId)
    if not player or not isAdmin(player) then
        return
    end
    local now = os.clock()
    if lastUse[player] and now - lastUse[player] < A.CooldownSeconds then
        return
    end
    lastUse[player] = now
    local message = HANDLERS[name](player, text)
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
        command.Triggered:Connect(function(source, text)
            run(name, source, text)
        end)
        command.Parent = TextChatService
    end
    -- the client shows admin tools only with this; the server checks again on every call
    local function mark(player)
        player:SetAttribute("IsAdmin", isAdmin(player) or nil)
    end
    Players.PlayerAdded:Connect(mark)
    for _, player in Players:GetPlayers() do
        mark(player)
    end
    Players.PlayerRemoving:Connect(function(player)
        lastUse[player] = nil
        groupRank[player] = nil
    end)
end

return AdminService
