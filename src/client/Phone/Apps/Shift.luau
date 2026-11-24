--!nonstrict
-- Vuoro: today's shift - inspections, tickets, earnings and the daily goal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GameClock = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("GameClock"))
local ClientState = require(script.Parent.Parent.Parent:WaitForChild("Util"):WaitForChild("ClientState"))

local App = {
    Id = "Shift",
    Name = "Vuoro",
    Icon = "\u{23F1}\u{FE0F}",
    Color = Color3.fromRGB(70, 86, 200),
    Title = "TY\u{d6}VUORO",
    Badge = { Text = "ON DUTY", Tone = "good" },
}

function App.build(page, ctx)
    local Ui, State, Config, Format = ctx.Ui, ctx.State, ctx.Config, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local shiftCard = Ui.card(scroll, { LayoutOrder = 1 })
    Ui.text(shiftCard, ctx.Player.DisplayName, 16, { Font = Enum.Font.GothamBold })
    local startedValue = Ui.row(shiftCard, "Vuoro alkoi", "")
    local durationValue = Ui.row(shiftCard, "Kesto", "")
    Ui.row(shiftCard, "Alue", Config.Phone.ZoneName)

    local grid = Ui.grid(scroll, 2, 64, 8, { LayoutOrder = 2 })
    local function stat(title)
        local tile = Ui.new("Frame", { BackgroundColor3 = T.Tile, BorderSizePixel = 0, Parent = grid })
        Ui.corner(tile, 12)
        Ui.stroke(tile)
        local value = Ui.text(tile, "0", 22, {
            Position = UDim2.fromOffset(12, 10),
            Size = UDim2.new(1, -24, 0, 26),
            Font = Enum.Font.GothamBold,
        })
        Ui.text(tile, title, 11, {
            Position = UDim2.fromOffset(12, 38),
            Size = UDim2.new(1, -24, 0, 14),
            TextColor3 = T.SubText,
        })
        return value
    end
    local inspectionsValue = stat("Tarkastukset")
    local ticketsValue = stat("Sakot")
    local rejectedValue = stat("Hyl\u{e4}tyt")
    local earnedValue = stat("Ansiot")
    earnedValue.TextColor3 = T.Green

    local goalCard = Ui.card(scroll, { LayoutOrder = 3 })
    local goalValue = Ui.row(goalCard, "P\u{e4}iv\u{e4}n tavoite", "")
    local bar = Ui.new("Frame", { BackgroundColor3 = T.Tile, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 8), Parent = goalCard })
    Ui.corner(bar, 4)
    local fill = Ui.new("Frame", { BackgroundColor3 = T.Green, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
    Ui.corner(fill, 4)
    local accuracyValue = Ui.row(goalCard, "Osumatarkkuus", "-")

    local totals = Ui.card(scroll, { LayoutOrder = 4 })
    Ui.text(totals, "KAIKKI VUOROT", 10, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    local moneyValue = Ui.row(totals, "Rahat", "-")
    local totalTicketsValue = Ui.row(totals, "Sakkoja yhteens\u{e4}", "-")

    local function refresh()
        local session = State.Session
        startedValue.Text = "klo " .. GameClock.text(session.StartedAt)
        local minutes = math.floor(math.max(GameClock.unix() - session.StartedAt, 0) / 60)
        durationValue.Text = string.format("%d h %02d min", minutes // 60, minutes % 60)
        inspectionsValue.Text = tostring(session.Inspections)
        ticketsValue.Text = tostring(session.Tickets)
        rejectedValue.Text = tostring(session.Rejected)
        earnedValue.Text = Format.money(session.Earned)

        local goal = Config.Phone.DailyGoal
        goalValue.Text = string.format("%d / %d sakkoa", math.min(session.Tickets, goal), goal)
        fill.Size = UDim2.fromScale(math.clamp(session.Tickets / goal, 0, 1), 1)
        local attempts = session.Tickets + session.Rejected
        accuracyValue.Text = if attempts == 0 then "-" else string.format("%d %%", math.floor(session.Tickets / attempts * 100 + 0.5))

        local money, tickets = ClientState.get("Money"), ClientState.get("TotalTickets")
        moneyValue.Text = if money then Format.money(money) else "-"
        totalTicketsValue.Text = if tickets then tostring(tickets) else "-"
    end

    State.Changed:Connect(refresh)
    ClientState.observe("Money", refresh)
    refresh()

    local loopId = 0
    return {
        onShow = function()
            loopId += 1
            local myId = loopId
            while myId == loopId and page.Visible and ctx.isOpen() do
                refresh()
                task.wait(1)
            end
        end,
    }
end

return App
