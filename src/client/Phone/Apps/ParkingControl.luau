--!nonstrict
-- Valvonta: the parking-control dashboard - the current vehicle and the four main actions.

local App = {
    Id = "ParkingControl",
    Name = "Valvonta",
    Icon = "\u{1F17F}\u{FE0F}",
    Color = Color3.fromRGB(34, 34, 40),
    Title = "PARKING CONTROL",
    Badge = { Text = "ON DUTY", Tone = "good" },
}

local CLEAR_TEXT = "\u{2713}  Auto on kunnossa"

function App.build(page, ctx)
    local Ui, State, Config = ctx.Ui, ctx.State, ctx.Config
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local zone = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 14),
        LayoutOrder = 1,
        Parent = scroll,
    })
    Ui.text(zone, "\u{1F4CD} VALVONTA-ALUE: " .. Config.Phone.ZoneName, 10, {
        Size = UDim2.new(0.72, 0, 1, 0),
        TextColor3 = T.SubText,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Ui.text(zone, "GPS ACTIVE", 10, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.28, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Green,
        TextXAlignment = Enum.TextXAlignment.Right,
    })

    -- Vehicle card
    local card = Ui.card(scroll, { LayoutOrder = 2 })
    Ui.text(card, "AJONEUVON REKISTERINUMERO", 10, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        LayoutOrder = 1,
    })
    local plateRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 32),
        LayoutOrder = 2,
        Parent = card,
    })
    local plateLabel = Ui.text(plateRow, "\u{2014}", 28, {
        Size = UDim2.new(0.7, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    })
    local ticketBadge = Ui.badge(plateRow, "SAKOTETTU", "good", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
        Visible = false,
    })
    local badgeRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 20),
        LayoutOrder = 3,
        Parent = card,
    })
    local locationBadge = Ui.badge(badgeRow, "", "bad")
    Ui.new("Frame", {
        BackgroundColor3 = T.CardStroke,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 1),
        LayoutOrder = 4,
        Parent = card,
    })
    local paymentValue = Ui.row(card, "Pys\u{e4}k\u{f6}innin tila", "-", { LayoutOrder = 5 })
    local permitValue = Ui.row(card, "Luvat", "-", { LayoutOrder = 6 })
    local docsValue = Ui.row(card, "Dokumentointi", "-", { LayoutOrder = 7 })
    local hint = Ui.text(card, "", 11, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 8,
    })

    local quick = Ui.grid(scroll, 2, 38, 8, { LayoutOrder = 3 })
    Ui.button(quick, "\u{1F4E1}  Skannaa (ANPR)", function()
        local record = State.scan()
        if record then
            ctx.toast("Kilpi tunnistettu: " .. record.Plate, "good")
        else
            ctx.toast("Ei ajoneuvoa " .. ctx.stat("ScanDistance") .. " m s\u{e4}teell\u{e4}", "bad")
        end
    end, {
        TextSize = 13,
        BackgroundColor3 = T.BlueBg,
        TextColor3 = T.Blue,
    })
    -- Waypoint to the selected car, shown in the Kartta app.
    Ui.button(quick, "\u{1F9ED}  Navigoi", function()
        if not State.Record then
            ctx.toast("Valitse ensin ajoneuvo", "warn")
            return
        end
        ctx.openApp("Map", { navigate = State.Record.Plate })
    end, {
        TextSize = 13,
        BackgroundColor3 = T.GreenBg,
        TextColor3 = T.Green,
    })

    -- Two taps, like writing a ticket: a wrong answer can't be taken back.
    local clearArmedAt = 0
    local clearButton
    clearButton = Ui.button(scroll, CLEAR_TEXT, function()
        if os.clock() - clearArmedAt > 4 then
            clearArmedAt = os.clock()
            clearButton.Text = "Varmista: ei rikkomusta?"
            task.delay(4, function()
                if os.clock() - clearArmedAt >= 4 then
                    clearButton.Text = CLEAR_TEXT
                end
            end)
            return
        end
        clearArmedAt = 0
        clearButton.Text = CLEAR_TEXT
        local result = State.markLegal()
        if result.ok then
            ctx.toast("Oikein, auto on kunnossa  +" .. result.xp .. " XP", "good")
        else
            ctx.toast(result.reason, "bad")
        end
    end, { TextSize = 13, LayoutOrder = 4 })

    local grid = Ui.grid(scroll, 2, 80, 8, { LayoutOrder = 5 })
    Ui.tile(grid, "\u{1F4F7}", "Ota kuvat", "Dokumentoi rikkomus", function()
        ctx.openApp("Camera")
    end)
    Ui.tile(grid, "\u{1F50D}", "Tarkista auto", "Hae ajoneuvon tiedot", function()
        ctx.openApp("PlateLookup")
    end)
    Ui.tile(grid, "\u{1F5FA}\u{FE0F}", "Kartta", "N\u{e4}yt\u{e4} valvonta-alue", function()
        ctx.openApp("Map")
    end)
    Ui.tile(grid, "\u{1F9FE}", "Kirjoita sakko", "Luo virhemaksu", function()
        ctx.openApp("Ticket")
    end)

    local function refresh()
        local record = State.Record
        if not record then
            plateLabel.Text = "\u{2014}  \u{2014}  \u{2014}"
            plateLabel.TextColor3 = T.Muted
            badgeRow.Visible = false
            ticketBadge.Visible = false
            clearButton.Visible = false
            paymentValue.Text = "-"
            paymentValue.TextColor3 = T.Text
            permitValue.Text = "-"
            permitValue.TextColor3 = T.Text
            docsValue.Text = "-"
            hint.Text = "K\u{e4}vele auton luo ja paina Tarkasta, tai skannaa l\u{e4}hin kilpi."
            hint.Visible = true
            return
        end

        plateLabel.Text = record.Plate
        plateLabel.TextColor3 = T.Text
        badgeRow.Visible = true
        locationBadge.Text = string.upper(record.Location)
        local handled = record.Ticketed or record.Rejected or record.Cleared
        clearButton.Visible = not handled
        ticketBadge.Visible = handled
        ticketBadge.Text = if record.Ticketed then "SAKOTETTU" elseif record.Cleared then "KUNNOSSA" else "HYL\u{c4}TTY"
        Ui.setTone(ticketBadge, if record.Ticketed then "good" elseif record.Cleared then "info" else "bad")

        local paymentText, paymentTone = State.paymentSummary(record)
        paymentValue.Text = paymentText
        paymentValue.TextColor3 = (Ui.tone(paymentTone))
        local permitText, permitTone = State.permitSummary(record)
        permitValue.Text = permitText
        permitValue.TextColor3 = if permitTone == "none" then T.Text else (Ui.tone(permitTone))

        docsValue.Text = string.format("%d / %d kuvaa", record.Photos, record.RequiredPhotos)
        docsValue.TextColor3 = if record.Photos >= record.RequiredPhotos then T.Green else T.Text

        if record.Ticketed then
            hint.Text = "Sakko kirjattu. Etsi seuraava ajoneuvo."
        elseif record.Cleared then
            hint.Text = "Auto on kunnossa. Etsi seuraava ajoneuvo."
        elseif record.Rejected then
            hint.Text = "Tapaus on suljettu. Etsi seuraava ajoneuvo."
        elseif record.Photos < record.RequiredPhotos then
            hint.Text = "Tarkista maksu ja luvat, ota todistekuvat ja kirjoita sakko."
        else
            hint.Text = "Dokumentointi valmis - valitse rikkomus Sakko-sovelluksessa."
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
