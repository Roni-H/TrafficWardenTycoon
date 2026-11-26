--!nonstrict
-- Control: the parking-control dashboard - the current vehicle and the four main actions.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "ParkingControl",
    Name = K("app.ParkingControl.name"),
    Icon = "\u{1F17F}\u{FE0F}",
    Color = Color3.fromRGB(34, 34, 40),
    Title = K("app.ParkingControl.title"),
    Badge = { Text = K("badge.on_duty"), Tone = "good" },
}

local CLEAR_TEXT = Locale.format("\u{2713}  {text}", { text = K("control.car_ok") })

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
    Ui.text(zone, Locale.format("\u{1F4CD} {text}", { text = K("control.zone", { zone = K("zone.name") }) }), 10, {
        Size = UDim2.new(0.72, 0, 1, 0),
        TextColor3 = T.SubText,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    Ui.text(zone, K("control.gps"), 10, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.28, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Green,
        TextXAlignment = Enum.TextXAlignment.Right,
    })

    -- Vehicle card
    local card = Ui.card(scroll, { LayoutOrder = 2 })
    Ui.text(card, K("control.plate"), 10, {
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
    local ticketBadge = Ui.badge(plateRow, "", "good", {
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
    local paymentValue = Ui.row(card, K("control.parking_state"), "-", { LayoutOrder = 5 })
    local permitValue = Ui.row(card, K("label.permits"), "-", { LayoutOrder = 6 })
    local docsValue = Ui.row(card, K("control.documentation"), "-", { LayoutOrder = 7 })
    local hint = Ui.text(card, "", 11, {
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 8,
    })

    local quick = Ui.grid(scroll, 2, 38, 8, { LayoutOrder = 3 })
    Ui.button(quick, Locale.format("\u{1F4E1}  {text}", { text = K("control.scan") }), function()
        local record = State.scan()
        if record then
            ctx.toast(K("phone.plate_read", { plate = record.Plate }), "good")
        else
            ctx.toast(K("phone.none_in_range", { n = ctx.stat("ScanDistance") }), "bad")
        end
    end, {
        TextSize = 13,
        BackgroundColor3 = T.BlueBg,
        TextColor3 = T.Blue,
    })
    -- Waypoint to the selected car, shown in the Map app.
    Ui.button(quick, Locale.format("\u{1F9ED}  {text}", { text = K("control.navigate") }), function()
        if not State.Record then
            ctx.toast(K("reason.select_vehicle"), "warn")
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
            Locale.bind(clearButton, "Text", K("control.confirm_ok"))
            task.delay(4, function()
                if os.clock() - clearArmedAt >= 4 then
                    Locale.bind(clearButton, "Text", CLEAR_TEXT)
                end
            end)
            return
        end
        clearArmedAt = 0
        Locale.bind(clearButton, "Text", CLEAR_TEXT)
        local result = State.markLegal()
        if result.ok then
            ctx.toast(K("control.ok_right", { xp = result.xp }), "good")
        else
            ctx.toast(result.reason, "bad")
        end
    end, { TextSize = 13, LayoutOrder = 4 })

    local grid = Ui.grid(scroll, 2, 80, 8, { LayoutOrder = 5 })
    Ui.tile(grid, "\u{1F4F7}", K("control.photos"), K("control.photos_sub"), function()
        ctx.openApp("Camera")
    end)
    Ui.tile(grid, "\u{1F50D}", K("control.check"), K("control.check_sub"), function()
        ctx.openApp("PlateLookup")
    end)
    Ui.tile(grid, "\u{1F5FA}\u{FE0F}", K("app.Map.name"), K("control.map_sub"), function()
        ctx.openApp("Map")
    end)
    Ui.tile(grid, "\u{1F9FE}", K("ticket.write"), K("control.ticket_sub"), function()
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
            hint.Text = L("control.hint_none")
            hint.Visible = true
            return
        end

        plateLabel.Text = record.Plate
        plateLabel.TextColor3 = T.Text
        badgeRow.Visible = true
        locationBadge.Text = Locale.upper(record.Location)
        local handled = record.Ticketed or record.Rejected or record.Cleared
        clearButton.Visible = not handled
        ticketBadge.Visible = handled
        ticketBadge.Text = L(if record.Ticketed then "status.ticketed" elseif record.Cleared then "status.ok" else "status.rejected")
        Ui.setTone(ticketBadge, if record.Ticketed then "good" elseif record.Cleared then "info" else "bad")

        local paymentText, paymentTone = State.paymentSummary(record)
        paymentValue.Text = paymentText
        paymentValue.TextColor3 = (Ui.tone(paymentTone))
        local permitText, permitTone = State.permitSummary(record)
        permitValue.Text = permitText
        permitValue.TextColor3 = if permitTone == "none" then T.Text else (Ui.tone(permitTone))

        docsValue.Text = L("control.photo_count", { n = record.Photos, max = record.RequiredPhotos })
        docsValue.TextColor3 = if record.Photos >= record.RequiredPhotos then T.Green else T.Text

        if record.Ticketed then
            hint.Text = L("control.hint_ticketed")
        elseif record.Cleared then
            hint.Text = L("control.hint_ok")
        elseif record.Rejected then
            hint.Text = L("control.hint_closed")
        elseif record.Photos < record.RequiredPhotos then
            hint.Text = L("control.hint_work")
        else
            hint.Text = L("control.hint_ready")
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
