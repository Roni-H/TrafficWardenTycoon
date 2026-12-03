--!nonstrict
--[[
    MilestoneService - surprise rewards for lifetime tickets (Config.Juice.Milestones:
    25, 75, 150, ... tickets). Reaching one pays Config.Juice.MilestoneMoney and tells the
    client (remote "Milestone"), which shows a banner with the next one.

    Nothing new is saved: a milestone is paid when data.TotalTickets (EconomyService counts
    it) passes the number during this session, so an old save already past one does not get
    a pile of back pay, and a milestone can never be paid twice (the count only goes up).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Remotes = require(Shared.Remotes)

local DataService = require(script.Parent.DataService)
local EconomyService = require(script.Parent.EconomyService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local MilestoneService = {}

local lastCount = {} -- [player] = data.TotalTickets at the last check

local function check(player)
    local data = DataService.get(player)
    local list = Config.Juice.Milestones
    if not data or type(list) ~= "table" or #list == 0 then
        return
    end
    local count = data.TotalTickets or 0
    -- the first check of the session: only this ticket can have crossed a milestone
    local before = lastCount[player] or (count - 1)
    lastCount[player] = count
    for index, tickets in list do
        if before < tickets and tickets <= count then
            local money = Config.Juice.MilestoneMoney[index] or 0
            EconomyService.addMoney(player, money)
            Remotes.get("Milestone"):FireClient(player, { Tickets = tickets, Money = money, Next = list[index + 1] })
        end
    end
end

function MilestoneService.start()
    -- EconomyService.recordTicket fires it right after counting the ticket
    GameEvents.on("TicketsChanged", check)
    Players.PlayerRemoving:Connect(function(player)
        lastCount[player] = nil
    end)
end

return MilestoneService
