--!nonstrict
-- Sakko: pick the violation and write the parking fine. The server checks distance,
-- photos and whether the reason is right; on success the printer app prints the slip.

local App = {
    Id = "Ticket",
    Name = "Sakko",
    Icon = "\u{1F9FE}",
    Color = Color3.fromRGB(214, 64, 64),
    Title = "VIRHEMAKSU",
}

local CONFIRM_WINDOW = 4 -- seconds the "Vahvista" step stays armed

function App.build(page, ctx)
    local Ui, State, Config = ctx.Ui, ctx.State, ctx.Config
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local empty = Ui.emptyState(scroll, "\u{1F9FE}", "Valitse ensin ajoneuvo: paina autolla Tarkasta tai skannaa kilpi.", "Skannaa l\u{e4}hin kilpi", function()
        if not State.scan() then
            ctx.toast("Ei ajoneuvoa " .. ctx.stat("ScanDistance") .. " m s\u{e4}teell\u{e4}", "bad")
        end
    end)
    empty.LayoutOrder = 1

    local content = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
        Parent = scroll,
    })
    Ui.list(content, 10)

    local summary = Ui.card(content, { LayoutOrder = 1 })
    local plateRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), Parent = summary })
    local plateLabel = Ui.text(plateRow, "", 22, { Font = Enum.Font.GothamBold, Size = UDim2.new(0.6, 0, 1, 0) })
    local stateBadge = Ui.badge(plateRow, "", "info", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
    })
    local locationValue = Ui.text(summary, "", 12, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Blue,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
    })
    local paymentValue = Ui.row(summary, "Maksu / lupa", "")
    local photosValue = Ui.row(summary, "Todistekuvat", "")
    local distanceValue = Ui.row(summary, "Et\u{e4}isyys", "")

    local chooseLabel = Ui.text(content, "VALITSE RIKKOMUS", 10, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        LayoutOrder = 2,
    })

    local options = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        Parent = content,
    })
    Ui.list(options, 6)

    local selectedId = nil
    local confirmArmedAt = 0
    local optionButtons = {}
    local confirmButton
    local messageLabel

    local function paintOptions()
        for id, entry in optionButtons do
            local selected = id == selectedId
            entry.Button.BackgroundColor3 = if selected then T.RedBg else T.Tile
            entry.Stroke.Color = if selected then T.Red else T.CardStroke
            entry.Radio.Text = if selected then "\u{25C9}" else "\u{25CB}"
            entry.Radio.TextColor3 = if selected then T.Red else T.Muted
        end
    end

    for index, violation in Config.Violations.Types do
        local button = Ui.new("TextButton", {
            BackgroundColor3 = T.Tile,
            BorderSizePixel = 0,
            AutoButtonColor = true,
            Text = "",
            Size = UDim2.new(1, 0, 0, 38),
            LayoutOrder = index,
            Parent = options,
        })
        Ui.corner(button, 10)
        local stroke = Ui.stroke(button)
        local radio = Ui.text(button, "\u{25CB}", 16, {
            Position = UDim2.fromOffset(10, 0),
            Size = UDim2.new(0, 20, 1, 0),
        })
        Ui.text(button, violation.PhoneName, 13, {
            Position = UDim2.fromOffset(36, 0),
            Size = UDim2.new(1, -44, 1, 0),
            Font = Enum.Font.GothamMedium,
        })
        optionButtons[violation.Id] = { Button = button, Stroke = stroke, Radio = radio }
        button.Activated:Connect(function()
            selectedId = violation.Id
            confirmArmedAt = 0
            confirmButton.Text = "Kirjoita sakko"
            paintOptions()
        end)
    end

    messageLabel = Ui.text(content, "", 12, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Red,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        Visible = false,
        LayoutOrder = 4,
    })

    confirmButton = Ui.button(content, "Kirjoita sakko", nil, {
        BackgroundColor3 = Color3.fromRGB(176, 38, 38),
        Size = UDim2.new(1, 0, 0, 42),
        LayoutOrder = 5,
    })

    local function refresh()
        local record = State.Record
        empty.Visible = record == nil
        content.Visible = record ~= nil
        if not record then
            return
        end
        plateLabel.Text = record.Plate
        locationValue.Text = "\u{1F4CD} " .. record.Location
        local paymentText, paymentTone = State.paymentSummary(record)
        local permitText, permitTone = State.permitSummary(record)
        if permitTone == "good" then
            paymentValue.Text = permitText
            paymentValue.TextColor3 = T.Green
        else
            paymentValue.Text = paymentText
            paymentValue.TextColor3 = (Ui.tone(paymentTone))
        end

        local photosOk = record.Photos >= record.RequiredPhotos
        photosValue.Text = string.format("%s %d / %d", if photosOk then "\u{2713}" else "\u{D7}", record.Photos, record.RequiredPhotos)
        photosValue.TextColor3 = if photosOk then T.Green else T.Amber

        local near = record.Distance >= 0 and record.Distance <= ctx.stat("ActionDistance")
        distanceValue.Text = if record.Distance < 0 then "-" else ("~" .. record.Distance .. " m")
        distanceValue.TextColor3 = if near then T.Green else T.Amber

        local locked = record.Ticketed or record.Rejected or record.Cleared
        options.Visible = not locked
        chooseLabel.Visible = not locked
        confirmButton.Visible = not locked
        if record.Ticketed then
            stateBadge.Text = "SAKOTETTU"
            Ui.setTone(stateBadge, "good")
            messageLabel.Text = "Sakko on kirjattu. Maksulappu tulostettu."
            messageLabel.TextColor3 = T.Green
            messageLabel.Visible = true
        elseif record.Cleared then
            stateBadge.Text = "KUNNOSSA"
            Ui.setTone(stateBadge, "info")
            messageLabel.Text = "Auto on merkitty laillisesti pysäköidyksi."
            messageLabel.TextColor3 = T.Blue
            messageLabel.Visible = true
        elseif record.Rejected then
            stateBadge.Text = "HYL\u{c4}TTY"
            Ui.setTone(stateBadge, "bad")
            messageLabel.TextColor3 = T.Red
            messageLabel.Visible = true
            if messageLabel.Text == "" then
                messageLabel.Text = "Sakko t\u{e4}st\u{e4} ajoneuvosta on hyl\u{e4}tty."
            end
        else
            stateBadge.Text = if photosOk then "VALMIS" else "KESKEN"
            Ui.setTone(stateBadge, if photosOk then "good" else "warn")
            if not photosOk then
                messageLabel.Text = "Ota ensin todistekuvat (Kamera)."
                messageLabel.TextColor3 = T.Amber
                messageLabel.Visible = true
            else
                messageLabel.Visible = false
            end
        end
    end

    confirmButton.Activated:Connect(function()
        local record = State.Record
        if not record then
            return
        end
        if not selectedId then
            ctx.toast("Valitse rikkomus", "warn")
            return
        end
        if record.Photos < record.RequiredPhotos then
            ctx.toast("Dokumentointi puuttuu - ota kuvat", "warn")
            ctx.openApp("Camera")
            return
        end
        -- Two taps: the first arms, the second sends.
        if os.clock() - confirmArmedAt > CONFIRM_WINDOW then
            confirmArmedAt = os.clock()
            confirmButton.Text = "Vahvista ja tulosta?"
            task.delay(CONFIRM_WINDOW, function()
                if os.clock() - confirmArmedAt >= CONFIRM_WINDOW then
                    confirmButton.Text = "Kirjoita sakko"
                end
            end)
            return
        end
        confirmArmedAt = 0
        confirmButton.Text = "L\u{e4}hetet\u{e4}\u{e4}n..."
        local result = State.ticket(selectedId)
        confirmButton.Text = "Kirjoita sakko"
        if result.ok then
            ctx.Sfx.play("Success")
            ctx.notify("Sakko kirjattu  +" .. ctx.Format.money(result.Reward), "good", "Sakko", "\u{1F9FE}", Color3.fromRGB(214, 64, 64), true)
            ctx.openApp("Printer", { print = true })
        else
            messageLabel.Text = result.reason
            messageLabel.TextColor3 = T.Red
            messageLabel.Visible = true
            ctx.toast(result.reason, "bad")
        end
    end)

    local lastPlate = nil
    State.Changed:Connect(function()
        local plate = State.Record and State.Record.Plate
        if plate ~= lastPlate then
            lastPlate = plate
            selectedId = nil
            confirmArmedAt = 0
            confirmButton.Text = "Kirjoita sakko"
            messageLabel.Text = ""
            paintOptions()
        end
        refresh()
    end)
    refresh()

    return {
        onShow = function()
            refresh()
            State.refresh()
        end,
    }
end

return App
