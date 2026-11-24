--!nonstrict
--[[
    EconomyService - the ONLY place that changes a player's money / ticket count.
    Mirrors values into `leaderstats` so the default leaderboard and the HUD can show them.
]]

local DataService = require(script.Parent.DataService)
local GameEvents = require(script.Parent.Parent.GameEvents)

local EconomyService = {}

local function setStat(player, statName, value)
    local leaderstats = player:FindFirstChild("leaderstats")
    local stat = leaderstats and leaderstats:FindFirstChild(statName)
    if stat then
        stat.Value = value
    end
end

-- Call once after the player's data has loaded.
function EconomyService.setup(player, data)
    local leaderstats = Instance.new("Folder")
    leaderstats.Name = "leaderstats"

    local money = Instance.new("NumberValue") -- IntValue would overflow at 2^31
    money.Name = "Money"
    money.Value = data.Money
    money.Parent = leaderstats

    local tickets = Instance.new("IntValue")
    tickets.Name = "Tickets"
    tickets.Value = data.TotalTickets
    tickets.Parent = leaderstats

    leaderstats.Parent = player
end

function EconomyService.getMoney(player): number
    local data = DataService.get(player)
    return data and data.Money or 0
end

function EconomyService.addMoney(player, amount: number): boolean
    local data = DataService.get(player)
    amount = math.floor(amount)
    if not data or amount <= 0 then
        return false
    end
    data.Money += amount
    setStat(player, "Money", data.Money)
    GameEvents.fire("MoneyChanged", player)
    return true
end

-- Returns true and deducts the amount if the player can afford it.
function EconomyService.spend(player, amount: number): boolean
    local data = DataService.get(player)
    amount = math.floor(amount)
    if not data or amount < 0 or data.Money < amount then
        return false
    end
    data.Money -= amount
    setStat(player, "Money", data.Money)
    GameEvents.fire("MoneyChanged", player)
    return true
end

-- Running costs (salaries, upkeep, refunds) that must be paid even when the player can't
-- afford them: the balance may go negative (company debt). Purchases use spend() instead.
function EconomyService.charge(player, amount: number): boolean
    local data = DataService.get(player)
    amount = math.floor(amount)
    if not data or amount <= 0 then
        return false
    end
    data.Money -= amount
    setStat(player, "Money", data.Money)
    GameEvents.fire("MoneyChanged", player)
    return true
end

function EconomyService.recordTicket(player, reward: number)
    local data = DataService.get(player)
    if not data then
        return
    end
    data.TotalTickets += 1
    setStat(player, "Tickets", data.TotalTickets)
    GameEvents.fire("TicketsChanged", player)
    EconomyService.addMoney(player, reward)
end

function EconomyService.start()
    GameEvents.on("TicketIssued", function(event)
        EconomyService.recordTicket(event.Player, event.Reward)
    end)
end

return EconomyService
