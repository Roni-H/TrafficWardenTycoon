--!nonstrict
-- Luvat: resident / disabled and other parking permits of the selected vehicle.

local App = {
    Id = "Permits",
    Name = "Luvat",
    Icon = "\u{1F3AB}",
    Color = Color3.fromRGB(142, 84, 200),
    Title = "PYS\u{c4}K\u{d6}INTILUVAT",
}

local PERMIT_TYPES = {
    { Id = "Resident", Name = "Asukaspys\u{e4}k\u{f6}intitunnus" },
    { Id = "Disabled", Name = "Invapys\u{e4}k\u{f6}intilupa" },
    { Id = "Business", Name = "Yrityspys\u{e4}k\u{f6}intitunnus" },
    { Id = "Service", Name = "Huoltoajolupa" },
}

function App.build(page, ctx)
    local Ui, State, Config = ctx.Ui, ctx.State, ctx.Config
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local empty = Ui.emptyState(scroll, "\u{1F3AB}", "Valitse ensin ajoneuvo: paina autolla Tarkasta tai skannaa kilpi.", "Skannaa l\u{e4}hin kilpi", function()
        if not State.scan() then
            ctx.toast("Ei ajoneuvoa " .. Config.Phone.ScanDistance .. " m s\u{e4}teell\u{e4}", "bad")
        end
    end)
    empty.LayoutOrder = 1

    local card = Ui.card(scroll, { LayoutOrder = 2 })
    local plateLabel = Ui.text(card, "", 22, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 28) })
    local badgeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), Parent = card })
    local statusBadge = Ui.badge(badgeRow, "", "good", { TextSize = 13, Size = UDim2.fromOffset(0, 24) })
    local locationValue = Ui.row(card, "Sijainti", "")
    Ui.new("Frame", { BackgroundColor3 = T.CardStroke, BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 1), Parent = card })
    local permitRows = {}
    for _, permit in PERMIT_TYPES do
        permitRows[permit.Id] = Ui.row(card, permit.Name, "")
    end

    local tips = Ui.card(scroll, { LayoutOrder = 3 })
    Ui.text(tips, "MUISTA", 10, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    Ui.text(tips, "\u{2022} Asukasalueella asukastunnus = ei sakkoa\n\u{2022} Invapaikalla ilman lupaa \u{2192} Invapaikka ilman lupaa\n\u{2022} Lupa ei salli pys\u{e4}k\u{f6}inti\u{e4} kieltoalueella", 11, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })

    local function refresh()
        local record = State.Record
        empty.Visible = record == nil
        card.Visible = record ~= nil
        if not record then
            return
        end
        plateLabel.Text = record.Plate
        local hasPermit = record.PermitStatus ~= "None"
        statusBadge.Text = if hasPermit then "LUPA VOIMASSA" else "EI VOIMASSA OLEVAA LUPAA"
        Ui.setTone(statusBadge, if hasPermit then "good" else "none")
        locationValue.Text = record.Location
        for id, value in permitRows do
            local valid = record.PermitStatus == id
            value.Text = if valid then "\u{2713} Voimassa" else "\u{D7} Ei"
            value.TextColor3 = if valid then T.Green else T.Muted
        end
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
