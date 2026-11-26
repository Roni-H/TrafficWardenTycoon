--!nonstrict
-- Shift: today's shift - inspections, tickets, earnings and the daily goal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameClock = require(Shared:WaitForChild("GameClock"))
local Locale = require(Shared:WaitForChild("Locale"))
local Progression = require(Shared:WaitForChild("Progression"))
local ClientState = require(script.Parent.Parent.Parent:WaitForChild("Util"):WaitForChild("ClientState"))

local L, K = Locale.get, Locale.token

local App = {
    Id = "Shift",
    Name = K("app.Shift.name"),
    Icon = "\u{23F1}\u{FE0F}",
    Color = Color3.fromRGB(70, 86, 200),
    Title = K("app.Shift.title"),
    Badge = { Text = K("badge.on_duty"), Tone = "good" },
}

function App.build(page, ctx)
    local Ui, State, Config, Format = ctx.Ui, ctx.State, ctx.Config, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local shiftCard = Ui.card(scroll, { LayoutOrder = 1 })
    Ui.text(shiftCard, ctx.Player.DisplayName, 18, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 24) })
    local startedValue = Ui.row(shiftCard, K("shiftapp.started"), "")
    local durationValue = Ui.row(shiftCard, K("shiftapp.duration"), "")
    Ui.row(shiftCard, K("shiftapp.zone"), K("zone.name"))

    local grid = Ui.grid(scroll, 2, 72, 8, { LayoutOrder = 2 })
    local function stat(title)
        local tile = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Parent = grid })
        Ui.corner(tile, 16)
        Ui.stroke(tile)
        local value = Ui.text(tile, "0", 24, {
            Position = UDim2.fromOffset(14, 12),
            Size = UDim2.new(1, -24, 0, 26),
            Font = Enum.Font.GothamBold,
        })
        Ui.text(tile, title, 12, {
            Position = UDim2.fromOffset(14, 44),
            Size = UDim2.new(1, -24, 0, 14),
            TextColor3 = T.SubText,
        })
        return value
    end
    local inspectionsValue = stat(K("shiftapp.inspections"))
    local ticketsValue = stat(K("shiftapp.tickets"))
    local rejectedValue = stat(K("shiftapp.rejected"))
    local earnedValue = stat(K("shiftapp.earned"))
    earnedValue.TextColor3 = T.Green

    local goalCard = Ui.card(scroll, { LayoutOrder = 3 })
    local goalValue = Ui.row(goalCard, K("shiftapp.goal"), "")
    local bar = Ui.new("Frame", { BackgroundColor3 = T.Tile, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 8), Parent = goalCard })
    Ui.corner(bar, 4)
    local fill = Ui.new("Frame", { BackgroundColor3 = T.Accent, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = bar })
    Ui.corner(fill, 4)
    local accuracyValue = Ui.row(goalCard, K("shiftapp.accuracy"), "-")

    local levelCard = Ui.card(scroll, { LayoutOrder = 4 })
    local levelValue = Ui.row(levelCard, K("label.level"), "-")
    local levelBar = Ui.new("Frame", { BackgroundColor3 = T.Tile, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 8), Parent = levelCard })
    Ui.corner(levelBar, 4)
    local levelFill = Ui.new("Frame", { BackgroundColor3 = T.Blue, BorderSizePixel = 0, Size = UDim2.fromScale(0, 1), Parent = levelBar })
    Ui.corner(levelFill, 4)
    local unlockText = Ui.text(levelCard, "", 12, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })

    local totals = Ui.card(scroll, { LayoutOrder = 5 })
    Ui.text(totals, K("shiftapp.all_shifts"), 11, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    local moneyValue = Ui.row(totals, K("shiftapp.money"), "-")
    local totalTicketsValue = Ui.row(totals, K("shiftapp.total_tickets"), "-")

    local function refresh()
        local session = State.Session
        startedValue.Text = GameClock.text(session.StartedAt)
        local minutes = math.floor(math.max(GameClock.unix() - session.StartedAt, 0) / 60)
        durationValue.Text = L("common.duration", { h = minutes // 60, m = string.format("%02d", minutes % 60) })
        inspectionsValue.Text = tostring(session.Inspections)
        ticketsValue.Text = tostring(session.Tickets)
        rejectedValue.Text = tostring(session.Rejected)
        earnedValue.Text = Format.money(session.Earned)

        local goal = Config.Phone.DailyGoal
        goalValue.Text = math.min(session.Tickets, goal) .. " / " .. goal
        fill.Size = UDim2.fromScale(math.clamp(session.Tickets / goal, 0, 1), 1)
        local attempts = session.Tickets + session.Rejected
        accuracyValue.Text = if attempts == 0 then "-" else L("common.percent", { n = math.floor(session.Tickets / attempts * 100 + 0.5) })

        local level, xp = ClientState.get("Level") or 1, ClientState.get("XP") or 0
        local needed = Progression.xpForNext(level)
        levelValue.Text = if needed then string.format("%d  \u{b7}  %d / %d XP", level, xp, needed) else level .. "  \u{b7}  " .. L("level.max")
        levelFill.Size = UDim2.fromScale(if needed then xp / needed else 1, 1)
        unlockText.Text = if needed then L("shiftapp.next", { list = table.concat(Progression.unlocksAt(level + 1), ", ") }) else ""

        local money, tickets = ClientState.get("Money"), ClientState.get("TotalTickets")
        moneyValue.Text = if money then Format.money(money) else "-"
        totalTicketsValue.Text = if tickets then tostring(tickets) else "-"
    end

    State.Changed:Connect(refresh)
    ClientState.observe("Money", refresh)
    ClientState.observe("XP", refresh)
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
