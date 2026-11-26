--!nonstrict
-- Finance: balance, ticket income, salary / vehicle / purchase costs, refunds and profit.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local GameClock = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameClock"))

local Anim = require(script.Parent.Parent.Parent:WaitForChild("Util"):WaitForChild("Anim"))

local L, K = Locale.get, Locale.token

local Section = { Id = "Finance", Name = K("section.Finance"), Icon = "\u{1F4B0}" }

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 22, 26)
    Ui.header(scroll, K("section.Finance"), K("finance.subtitle"), 1)

    local grid = Ui.grid(scroll, 4, 92, 12, { LayoutOrder = 2 })
    local function tile(caption, icon, accent)
        local _, value = Ui.stat(grid, caption, "-", nil, icon, accent)
        return value
    end
    local balance = tile(K("finance.balance"), "\u{1F3E6}", T.Blue)
    local income = tile(K("finance.income"), "\u{1F4C8}", T.Green)
    local profit = tile(K("finance.profit"), "\u{1F4B0}", T.Green)
    local today = tile(K("finance.today"), "\u{1F4C5}", T.Green)
    local salaries = tile(K("finance.salaries"), "\u{1F465}", T.Red)
    local vehicles = tile(K("finance.vehicles"), "\u{1F697}", T.Red)
    local purchases = tile(K("finance.purchases"), "\u{1F6D2}", T.Red)
    local refunds = tile(K("finance.refunds"), "\u{2696}\u{FE0F}", T.Red)

    local hourly = Ui.barChart(scroll, K("finance.hourly"), {
        { Name = K("label.income"), Color = T.Green },
        { Name = K("label.costs"), Color = T.Red },
    }, 150, 3, Format.money)
    for _, label in { income, today } do
        label.TextColor3 = T.Green
    end
    for _, label in { salaries, vehicles, purchases, refunds } do
        label.TextColor3 = T.Red
    end

    local chart = Ui.card(scroll, { LayoutOrder = 4 })
    Ui.sectionTitle(chart, K("finance.chart"), 0)
    local bars = {}
    for index, id in { "income", "salaries", "vehicles", "purchases", "refunds" } do
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = index, Parent = chart })
        Ui.fit(Ui.text(row, K("finance." .. id), 13, { Size = UDim2.new(0, 150, 1, 0), TextColor3 = T.SubText }))
        local _, fill = Ui.bar(row, 0, if index == 1 then T.Green else T.Red, {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 160, 0.5, 0),
            Size = UDim2.new(1, -260, 0, 10),
        })
        local value = Ui.text(row, "", 13, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.fromScale(1, 0),
            Size = UDim2.new(0, 90, 1, 0),
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Right,
        })
        bars[index] = { Fill = fill, Value = value }
    end

    Ui.sectionTitle(scroll, K("finance.latest"), 5)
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
                table.insert(entries, { Label = Ui.hourLabel(hour), Values = { hour.Income, hour.Costs } })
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
                Ui.text(list, L("finance.empty"), 13, { TextColor3 = T.SubText })
            end
            for index, entry in s.Transactions do
                Ui.tableRow(list, {
                    { Text = GameClock.text(entry.At), Width = 0.14, Color = T.Muted },
                    { Text = Locale.resolve(entry.Text), Width = 0.66 },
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
