--!nonstrict
-- Talous: balance, ticket income, salary / vehicle / purchase costs, refunds and profit.

local Anim = require(script.Parent.Parent.Parent:WaitForChild("Util"):WaitForChild("Anim"))

local Section = { Id = "Finance", Name = "Talous", Icon = "\u{1F4B0}" }

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    Ui.header(scroll, "Talous", "Yrityksen rahat, tulot ja menot (kaikki vuorot yhteens\u{e4})", 1)

    local grid = Ui.grid(scroll, 4, 86, 12, { LayoutOrder = 2 })
    local function tile(caption, icon, accent)
        local _, value = Ui.stat(grid, caption, "-", nil, icon, accent)
        return value
    end
    local balance = tile("Yrityksen saldo", "\u{1F3E6}", T.Blue)
    local income = tile("Sakkojen tuotot", "\u{1F4C8}", T.Green)
    local profit = tile("Yrityksen voitto", "\u{1F4B0}", T.Green)
    local today = tile("Tuotot t\u{e4}n\u{e4}\u{e4}n", "\u{1F4C5}", T.Green)
    local salaries = tile("Palkkakulut", "\u{1F465}", T.Red)
    local vehicles = tile("Ajoneuvojen kulut", "\u{1F697}", T.Red)
    local purchases = tile("Muut hankinnat", "\u{1F6D2}", T.Red)
    local refunds = tile("Hyvitykset ja oikeus", "\u{2696}\u{FE0F}", T.Red)

    local hourly = Ui.barChart(scroll, "TULOT JA MENOT \u{2013} 24 PELITUNTIA", {
        { Name = "Tulot", Color = T.Green },
        { Name = "Menot", Color = T.Red },
    }, 150, 3, Format.money)
    for _, label in { income, today } do
        label.TextColor3 = T.Green
    end
    for _, label in { salaries, vehicles, purchases, refunds } do
        label.TextColor3 = T.Red
    end

    local chart = Ui.card(scroll, { LayoutOrder = 4 })
    Ui.sectionTitle(chart, "TULOT JA MENOT", 0)
    local bars = {}
    for index, name in { "Sakkojen tuotot", "Palkkakulut", "Ajoneuvojen kulut", "Muut hankinnat", "Hyvitykset" } do
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = index, Parent = chart })
        Ui.text(row, name, 12, { Size = UDim2.new(0, 150, 1, 0), TextColor3 = T.SubText })
        local _, fill = Ui.bar(row, 0, if index == 1 then T.Green else T.Red, {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 160, 0.5, 0),
            Size = UDim2.new(1, -260, 0, 10),
        })
        local value = Ui.text(row, "", 12, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.new(0, 90, 1, 0),
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Right,
        })
        bars[index] = { Fill = fill, Value = value }
    end

    Ui.sectionTitle(scroll, "VIIMEISIMM\u{c4}T TAPAHTUMAT", 5)
    local list = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 6,
        Parent = scroll,
    })
    Ui.list(list, 4)

    return {
        render = function(s)
            local ledger = s.Ledger
            local costs = ledger.Salaries + ledger.Vehicles + ledger.Purchases + ledger.Refunds
            local net = ledger.Income - costs
            Anim.countTo(balance, s.Balance, Format.money)
            local entries = {}
            for _, hour in s.History or {} do
                table.insert(entries, { Label = hour.Label, Values = { hour.Income, hour.Costs } })
            end
            hourly:set(entries)
            balance.TextColor3 = if s.Balance < 0 then T.Red else T.Text
            Anim.countTo(income, ledger.Income, Format.money)
            Anim.countTo(profit, net, Format.money)
            profit.TextColor3 = if net >= 0 then T.Green else T.Red
            Anim.countTo(today, s.Today.Income, Format.money)
            Anim.countTo(salaries, ledger.Salaries, Format.money)
            Anim.countTo(vehicles, ledger.Vehicles, Format.money)
            Anim.countTo(purchases, ledger.Purchases, Format.money)
            Anim.countTo(refunds, ledger.Refunds, Format.money)

            local values = { ledger.Income, ledger.Salaries, ledger.Vehicles, ledger.Purchases, ledger.Refunds }
            local biggest = 1
            for _, value in values do
                biggest = math.max(biggest, value)
            end
            for index, value in values do
                bars[index].Fill.Size = UDim2.fromScale(math.max(value, 0) / biggest, 1)
                bars[index].Value.Text = Format.money(value)
            end

            Ui.clear(list)
            if #s.Transactions == 0 then
                Ui.text(list, "Ei tapahtumia.", 13, { TextColor3 = T.SubText })
            end
            for index, entry in s.Transactions do
                Ui.tableRow(list, {
                    { Text = entry.Clock, Width = 0.14, Color = T.Muted },
                    { Text = entry.Text, Width = 0.66 },
                    {
                        Text = (if entry.Amount >= 0 then "+" else "") .. Format.money(entry.Amount),
                        Width = 0.2,
                        Align = "Right",
                        Bold = true,
                        Color = if entry.Amount >= 0 then T.Green else T.Red,
                    },
                }, nil, { LayoutOrder = index })
            end
        end,
    }
end

return Section
