--!nonstrict
-- Dashboard: company overview - money, today's tickets and income, staff, vehicles, complaints.

local Anim = require(script.Parent.Parent.Parent:WaitForChild("Util"):WaitForChild("Anim"))

local Section = { Id = "Dashboard", Name = "Dashboard", Icon = "\u{1F4CA}" }

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)

    local header = Ui.header(scroll, "Dashboard", "", 1)
    local subtitleLabel = header:GetChildren()[2]

    local grid = Ui.grid(scroll, 4, 86, 12, { LayoutOrder = 2 })
    local function tile(caption, section, icon, accent)
        local _, value = Ui.stat(grid, caption, "-", function()
            ctx.open(section)
        end, icon, accent)
        return value
    end
    local money = tile("Yrityksen rahat", "Finance", "\u{1F4B0}", T.Green)
    local ticketsToday = tile("Sakot t\u{e4}n\u{e4}\u{e4}n", "Tickets", "\u{1F9FE}", T.Red)
    local incomeToday = tile("Ansaittu t\u{e4}n\u{e4}\u{e4}n", "Finance", "\u{1F4C8}", T.Green)
    local employees = tile("Ty\u{f6}ntekij\u{e4}t", "Employees", "\u{1F465}", T.Blue)
    local onShift = tile("Vuorossa nyt", "Shifts", "\u{1F4C5}", T.Blue)
    local vehicles = tile("Yrityksen autot", "Vehicles", "\u{1F697}", T.Amber)
    local complaints = tile("Avoimet valitukset", "Support", "\u{1F4E8}", T.Amber)
    local reputation = tile("Maine", "Support", "\u{2B50}", Color3.fromRGB(170, 120, 255))

    local chart = Ui.barChart(scroll, "TULOT JA SAKOT \u{2013} 24 PELITUNTIA", {
        { Name = "Tulot", Color = T.Green },
        { Name = "Sakot (kpl)", Color = T.Blue },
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
    local latestTickets = panel("VIIMEISIMM\u{c4}T SAKOT")
    local latestEvents = panel("TAPAHTUMAT")

    return {
        render = function(s)
            subtitleLabel.Text = s.Name .. "  \u{b7}  Pelikello " .. ctx.clockText(s.Clock)
            Anim.countTo(money, s.Balance, Format.money)
            money.TextColor3 = if s.Balance < 0 then T.Red else T.Green
            Anim.countTo(ticketsToday, s.Today.Tickets)
            Anim.countTo(incomeToday, s.Today.Income, Format.money)
            Anim.countTo(employees, #s.Employees)

            local entries = {}
            for _, hour in s.History or {} do
                table.insert(entries, { Label = hour.Label, Values = { hour.Income, hour.Tickets } })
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
                Ui.text(latestTickets, "Ei viel\u{e4} sakkoja. Kirjoita sakko puhelimella tai palkkaa ty\u{f6}ntekij\u{e4}.", 12, {
                    TextColor3 = T.SubText,
                    Size = UDim2.new(1, 0, 0, 34),
                })
            end
            for index = 1, math.min(#s.Tickets, 7) do
                local ticket = s.Tickets[index]
                local status, tone = Ui.ticketStatus(ticket)
                Ui.tableRow(latestTickets, {
                    { Text = ticket.Plate, Width = 0.24, Bold = true },
                    { Text = ticket.Issuer, Width = 0.34, Color = T.SubText },
                    { Text = Format.money(ticket.Amount), Width = 0.16, Align = "Right" },
                    { Width = 0.26, Badge = { Text = status, Tone = tone } },
                }, function()
                    ctx.open("Tickets", { select = ticket.Id })
                end, { LayoutOrder = index, BackgroundColor3 = T.Tile })
            end

            Ui.clear(latestEvents)
            if #s.Transactions == 0 then
                Ui.text(latestEvents, "Ei tapahtumia.", 12, { TextColor3 = T.SubText })
            end
            for index = 1, math.min(#s.Transactions, 7) do
                local entry = s.Transactions[index]
                Ui.tableRow(latestEvents, {
                    { Text = entry.Clock, Width = 0.2, Color = T.Muted },
                    { Text = entry.Text, Width = 0.56 },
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
