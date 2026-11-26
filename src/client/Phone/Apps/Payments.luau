--!nonstrict
-- Payments: real-time check of the selected vehicle's parking payment.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "Payments",
    Name = K("app.Payments.name"),
    Icon = "\u{1F4B3}",
    Color = Color3.fromRGB(240, 146, 60),
    Title = K("app.Payments.title"),
}

local STATUS_BADGE = {
    Valid = { "payment.badge.Valid", "good" },
    Expired = { "payment.badge.Expired", "bad" },
    None = { "payment.badge.None", "warn" },
}

function App.build(page, ctx)
    local Ui, State = ctx.Ui, ctx.State
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local empty = Ui.emptyState(scroll, "\u{1F4B3}", K("phone.select_hint"), K("phone.scan_nearest"), function()
        if not State.scan() then
            ctx.toast(K("phone.none_in_range", { n = ctx.stat("ScanDistance") }), "bad")
        end
    end)
    empty.LayoutOrder = 1

    local card = Ui.card(scroll, { LayoutOrder = 2 })
    local plateLabel = Ui.text(card, "", 22, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 28) })
    local badgeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), Parent = card })
    local statusBadge = Ui.badge(badgeRow, "", "good", { TextSize = 13, Size = UDim2.fromOffset(0, 24) })
    local detail = Ui.text(card, "", 13, { Font = Enum.Font.GothamBold })
    Ui.new("Frame", { BackgroundColor3 = T.CardStroke, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Parent = card })
    local locationValue = Ui.row(card, K("label.location"), "")
    Ui.row(card, K("payments.zone"), Locale.format("1 \u{b7} {zone}", { zone = K("zone.name") }))
    Ui.row(card, K("payments.rate"), "3.60 \u{20AC} / h")
    local methodValue = Ui.row(card, K("payments.method"), "")

    local tips = Ui.card(scroll, { LayoutOrder = 3 })
    Ui.text(tips, K("phone.remember"), 10, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    Ui.text(tips, K("payments.tips", { unpaid = K("violation.Unpaid"), expired = K("violation.ExpiredMeter") }), 11, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })

    Ui.button(scroll, K("payments.refresh"), function()
        if State.refresh() then
            ctx.toast(K("payments.refreshed"), "info")
        end
    end, { LayoutOrder = 4 })

    local function refresh()
        local record = State.Record
        empty.Visible = record == nil
        card.Visible = record ~= nil
        if not record then
            return
        end
        plateLabel.Text = record.Plate
        local badge = STATUS_BADGE[record.PaymentStatus] or STATUS_BADGE.None
        statusBadge.Text = L(badge[1])
        Ui.setTone(statusBadge, badge[2])
        detail.Text = Locale.resolve(record.PaymentText)
        detail.TextColor3 = (Ui.tone(badge[2]))
        locationValue.Text = Locale.resolve(record.Location)
        methodValue.Text = if record.PaymentStatus == "None" then "-" else L("payments.mobile")
    end

    State.Changed:Connect(refresh)
    refresh()
    return {
        onShow = function()
            refresh()
            State.refresh()
        end,
    }
end

return App
