--!nonstrict
-- Dashboard: company overview - money, today's tickets and income, staff, vehicles, complaints.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local GameClock = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameClock"))
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))

local Anim = require(script.Parent.Parent.Parent:WaitForChild("Util"):WaitForChild("Anim"))

local L, K = Locale.get, Locale.token

local Section = { Id = "Dashboard", Name = K("section.Dashboard"), Icon = "\u{1F4CA}" }

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)

    local header = Ui.header(scroll, K("section.Dashboard"), "", 1)
    local subtitleLabel = header:GetChildren()[2]

    local grid = Ui.grid(scroll, 4, 86, 12, { LayoutOrder = 2 })
    local function tile(caption, section, icon, accent)
        local _, value = Ui.stat(grid, caption, "-", function()
            ctx.open(section)
        end, icon, accent)
        return value
    end
    local money = tile(K("dashboard.money"), "Finance", "\u{1F4B0}", T.Green)
    local ticketsToday = tile(K("dashboard.tickets_today"), "Tickets", "\u{1F9FE}", T.Red)
    local incomeToday = tile(K("dashboard.income_today"), "Finance", "\u{1F4C8}", T.Green)
    local employees = tile(K("section.Employees"), "Employees", "\u{1F465}", T.Blue)
    local onShift = tile(K("dashboard.on_shift"), "Shifts", "\u{1F4C5}", T.Blue)
    local vehicles = tile(K("dashboard.vehicles"), "Vehicles", "\u{1F697}", T.Amber)
    local complaints = tile(K("dashboard.complaints"), "Support", "\u{1F4E8}", T.Amber)
    local reputation = tile(K("label.reputation"), "Support", "\u{2B50}", Color3.fromRGB(170, 120, 255))

    local chart = Ui.barChart(scroll, K("dashboard.chart"), {
        { Name = K("label.income"), Color = T.Green },
        { Name = K("section.Tickets"), Color = T.Blue },
    }, 130, 3, function(value)
        return tostring(value)
    end)

    local columns = Ui.grid(scroll, 2, 300, 12, { LayoutOrder = 4 })
    local function panel(title)
        local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Parent = columns })
        Ui.corner(card, 12)
        Ui.stroke(card)
        Ui.padding(card, 12)
        Ui.list(card, 6)
        Ui.sectionTitle(card, title, 0)
        local list = Ui.new("Frame", {
            BackgroundTransparency = 1,
            Size = UDim2.new(1, 0, 1, -24),
            LayoutOrder = 1,
            Parent = card,
        })
        Ui.list(list, 4)
        return list
    end
    local latestTickets = panel(K("dashboard.latest_tickets"))
    local latestEvents = panel(K("dashboard.events"))

    return {
        render = function(s)
            subtitleLabel.Text = s.Name
            Anim.countTo(money, s.Balance, Format.money)
            money.TextColor3 = if s.Balance < 0 then T.Red else T.Green
            Anim.countTo(ticketsToday, s.Today.Tickets)
            Anim.countTo(incomeToday, s.Today.Income, Format.money)
            Anim.countTo(employees, #s.Employees)

            local entries = {}
            for _, hour in s.History or {} do
                table.insert(entries, { Label = Ui.hourLabel(hour), Values = { hour.Income, hour.Tickets } })
            end
            chart:set(entries)
            local working = 0
            for _, employee in s.Employees do
                if employee.OnShift then
                    working += 1
                end
            end
            Anim.countTo(onShift, working)
            Anim.countTo(vehicles, #s.Vehicles)
            local open = 0
            for _, complaint in s.Complaints do
                if complaint.Status == "Open" then
                    open += 1
                end
            end
            Anim.countTo(complaints, open)
            complaints.TextColor3 = if open > 0 then T.Amber else T.Text
            Anim.countTo(reputation, s.Reputation, function(value)
                return value .. " / 100"
            end)

            Ui.clear(latestTickets)
            if #s.Tickets == 0 then
                Ui.text(latestTickets, L("dashboard.no_tickets"), 12, {
                    TextColor3 = T.SubText,
                    Size = UDim2.new(1, 0, 0, 34),
                })
            end
            for index = 1, math.min(#s.Tickets, 7) do
                local ticket = s.Tickets[index]
                local status, tone = Ui.ticketStatus(ticket)
                Ui.tableRow(latestTickets, {
                    { Text = ticket.Plate, Width = 0.24, Bold = true },
                    { Text = Locale.resolve(ticket.Issuer), Width = 0.34, Color = T.SubText },
                    { Text = Format.money(ticket.Amount), Width = 0.16, Align = "Right" },
                    { Width = 0.26, Badge = { Text = status, Tone = tone } },
                }, function()
                    ctx.open("Tickets", { select = ticket.Id })
                end, { LayoutOrder = index, BackgroundColor3 = T.Tile })
            end

            Ui.clear(latestEvents)
            if #s.Transactions == 0 then
                Ui.text(latestEvents, L("finance.empty"), 12, { TextColor3 = T.SubText })
            end
            for index = 1, math.min(#s.Transactions, 7) do
                local entry = s.Transactions[index]
                Ui.tableRow(latestEvents, {
                    { Text = GameClock.text(entry.At), Width = 0.2, Color = T.Muted },
                    { Text = Locale.resolve(entry.Text), Width = 0.56 },
                    {
                        Text = (if entry.Amount >= 0 then "+" else "") .. Format.money(entry.Amount),
                        Width = 0.24,
                        Align = "Right",
                        Bold = true,
                        Color = if entry.Amount >= 0 then T.Green else T.Red,
                    },
                }, nil, { LayoutOrder = index, BackgroundColor3 = T.Tile })
            end
        end,
    }
end

return Section
