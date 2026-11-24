--!nonstrict
-- Maksut: real-time check of the selected vehicle's parking payment.

local App = {
    Id = "Payments",
    Name = "Maksut",
    Icon = "\u{1F4B3}",
    Color = Color3.fromRGB(240, 146, 60),
    Title = "PYS\u{c4}K\u{d6}INTIMAKSUT",
}

local STATUS_BADGE = {
    Valid = { "MAKSU VOIMASSA", "good" },
    Expired = { "MAKSU P\u{c4}\u{c4}TTYNYT", "bad" },
    None = { "EI MAKSUA", "warn" },
}

function App.build(page, ctx)
    local Ui, State, Config = ctx.Ui, ctx.State, ctx.Config
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local empty = Ui.emptyState(scroll, "\u{1F4B3}", "Valitse ensin ajoneuvo: paina autolla Tarkasta tai skannaa kilpi.", "Skannaa l\u{e4}hin kilpi", function()
        if not State.scan() then
            ctx.toast("Ei ajoneuvoa " .. Config.Phone.ScanDistance .. " m s\u{e4}teell\u{e4}", "bad")
        end
    end)
    empty.LayoutOrder = 1

    local card = Ui.card(scroll, { LayoutOrder = 2 })
    local plateLabel = Ui.text(card, "", 22, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 28) })
    local badgeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), Parent = card })
    local statusBadge = Ui.badge(badgeRow, "", "good", { TextSize = 13, Size = UDim2.fromOffset(0, 24) })
    local detail = Ui.text(card, "", 13, { Font = Enum.Font.GothamBold })
    Ui.new("Frame", { BackgroundColor3 = T.CardStroke, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Parent = card })
    local locationValue = Ui.row(card, "Sijainti", "")
    Ui.row(card, "Maksuvy\u{f6}hyke", "1 \u{b7} " .. Config.Phone.ZoneName)
    Ui.row(card, "Taksa", "3,60 \u{20AC} / h")
    local methodValue = Ui.row(card, "Maksutapa", "")

    local tips = Ui.card(scroll, { LayoutOrder = 3 })
    Ui.text(tips, "MUISTA", 10, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    Ui.text(tips, "\u{2022} Maksullinen paikka + ei maksua \u{2192} Pys\u{e4}k\u{f6}inti ilman maksua\n\u{2022} Maksu p\u{e4}\u{e4}ttynyt \u{2192} Pys\u{e4}k\u{f6}intiajan ylitys\n\u{2022} Maksu voimassa \u{2192} ei sakkoa", 11, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })

    Ui.button(scroll, "P\u{e4}ivit\u{e4} maksutiedot", function()
        if State.refresh() then
            ctx.toast("Maksutiedot p\u{e4}ivitetty", "info")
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
        statusBadge.Text = badge[1]
        Ui.setTone(statusBadge, badge[2])
        detail.Text = record.PaymentText
        detail.TextColor3 = (Ui.tone(badge[2]))
        locationValue.Text = record.Location
        methodValue.Text = if record.PaymentStatus == "None" then "-" else "Mobiilimaksu"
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
