--!nonstrict
-- Control: the parking-control dashboard - the current vehicle, where the case stands
-- (check -> photos -> ticket) and the main actions.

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

    -- Zone strip
    local zone = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 22),
        LayoutOrder = 1,
        Parent = scroll,
    })
    Ui.fit(Ui.text(zone, Locale.format("\u{1F4CD} {text}", { text = K("control.zone", { zone = K("zone.name") }) }), 12, {
        Size = UDim2.new(0.6, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        TextWrapped = false,
    }))
    Ui.badge(zone, Locale.format("\u{25CF} {text}", { text = K("control.gps") }), "good", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
        TextSize = 10,
        Size = UDim2.fromOffset(0, 20),
    })

    -- Vehicle card
    local card = Ui.card(scroll, { LayoutOrder = 2 })
    Ui.label(card, K("control.plate"), 1)
    local plateRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 46),
        LayoutOrder = 2,
        Parent = card,
    })
    local plate = Ui.plate(plateRow, 44, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
    local ticketBadge = Ui.badge(plateRow, "", "good", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
        Visible = false,
    })
    local locationLabel = Ui.text(card, "", 13, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Amber,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
    })

    -- Where the case stands: 1 check, 2 photos, 3 ticket.
    local stepsRow = Ui.grid(card, 3, 46, 6, { LayoutOrder = 4 })
    local steps = {}
    for index, title in { K("control.check"), K("control.photos"), K("ticket.write") } do
        local cell = Ui.new("Frame", { BackgroundColor3 = T.Tile, BorderSizePixel = 0, LayoutOrder = index, Parent = stepsRow })
        Ui.corner(cell, 10)
        local stroke = Ui.stroke(cell)
        local number = Ui.text(cell, tostring(index), 13, {
            Position = UDim2.fromOffset(0, 5),
            Size = UDim2.new(1, 0, 0, 18),
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Center,
        })
        local caption = Ui.fit(Ui.text(cell, title, 11, {
            Position = UDim2.fromOffset(4, 25),
            Size = UDim2.new(1, -8, 0, 14),
            Font = Enum.Font.GothamBold,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        }))
        steps[index] = { Cell = cell, Stroke = stroke, Number = number, Caption = caption }
    end
    local function paintStep(index, state) -- "done" | "now" | "todo"
        local step = steps[index]
        local fg, bg = T.Muted, T.Tile
        if state == "done" then
            fg, bg = T.Green, T.GreenBg
        elseif state == "now" then
            fg, bg = T.Amber, T.AmberBg
        end
        step.Cell.BackgroundColor3 = bg
        step.Stroke.Color = if state == "todo" then T.CardStroke else fg:Lerp(bg, 0.6)
        step.Number.Text = if state == "done" then "\u{2713}" else tostring(index)
        step.Number.TextColor3 = fg
        step.Caption.TextColor3 = if state == "todo" then T.Muted else fg
    end

    Ui.divider(card, 5)
    local paymentValue = Ui.row(card, K("control.parking_state"), "-", { LayoutOrder = 6 })
    local permitValue = Ui.row(card, K("label.permits"), "-", { LayoutOrder = 7 })
    local docsValue = Ui.row(card, K("control.documentation"), "-", { LayoutOrder = 8 })
    local observedValue = Ui.row(card, K("label.observed"), "-", { LayoutOrder = 8 })
    -- "Paid parking spot · Downtown" when the record says which area the car is in.
    local function placeText(record)
        local text = Locale.resolve(record.Location)
        if record.AreaId and Locale.has("area." .. record.AreaId) then
            text ..= "  \u{b7}  " .. L("area." .. record.AreaId)
        end
        return text
    end

    local hintBox, hint = Ui.alert(card, "", "info", { LayoutOrder = 9 })

    local quick = Ui.grid(scroll, 2, 44, 8, { LayoutOrder = 3 })
    Ui.button(quick, Locale.format("\u{1F4E1}  {text}", { text = K("control.scan") }), function()
        local record = State.scan()
        if record then
            ctx.toast(K("phone.plate_read", { plate = record.Plate }), "good")
        else
            ctx.toast(K("phone.none_in_range", { n = ctx.stat("ScanDistance") }), "bad")
        end
    end, { Variant = "primary" })
    -- Waypoint to the selected car, shown in the Map app.
    Ui.button(quick, Locale.format("\u{1F9ED}  {text}", { text = K("control.navigate") }), function()
        if not State.Record then
            ctx.toast(K("reason.select_vehicle"), "warn")
            return
        end
        ctx.openApp("Map", { navigate = State.Record.Plate })
    end, { Variant = "info" })

    -- Two taps, like writing a ticket: a wrong answer can't be taken back.
    local clearArmedAt = 0
    local clearButton
    clearButton = Ui.button(scroll, CLEAR_TEXT, function()
        if os.clock() - clearArmedAt > 4 then
            clearArmedAt = os.clock()
            Locale.bind(clearButton, "Text", K("control.confirm_ok"))
            clearButton.BackgroundColor3 = T.Green
            clearButton.TextColor3 = T.OnAccent
            task.delay(4, function()
                if os.clock() - clearArmedAt >= 4 then
                    Locale.bind(clearButton, "Text", CLEAR_TEXT)
                    clearButton.BackgroundColor3 = T.GreenBg
                    clearButton.TextColor3 = T.Green
                end
            end)
            return
        end
        clearArmedAt = 0
        Locale.bind(clearButton, "Text", CLEAR_TEXT)
        clearButton.BackgroundColor3 = T.GreenBg
        clearButton.TextColor3 = T.Green
        local result = State.markLegal()
        if result.ok then
            ctx.toast(K("control.ok_right", { xp = result.xp }), "good")
        else
            ctx.toast(result.reason, "bad")
        end
    end, { Variant = "success", LayoutOrder = 4 })

    local grid = Ui.grid(scroll, 2, 92, 8, { LayoutOrder = 5 })
    Ui.tile(grid, "\u{1F50D}", K("control.check"), K("control.check_sub"), function()
        ctx.openApp("PlateLookup")
    end, T.Blue).LayoutOrder = 1
    Ui.tile(grid, "\u{1F4F7}", K("control.photos"), K("control.photos_sub"), function()
        ctx.openApp("Camera")
    end, T.Amber).LayoutOrder = 2
    Ui.tile(grid, "\u{1F9FE}", K("ticket.write"), K("control.ticket_sub"), function()
        ctx.openApp("Ticket")
    end, T.Red).LayoutOrder = 3
    Ui.tile(grid, "\u{1F5FA}\u{FE0F}", K("app.Map.name"), K("control.map_sub"), function()
        ctx.openApp("Map")
    end, T.Green).LayoutOrder = 4

    local function refresh()
        local record = State.Record
        if not record then
            Ui.setPlate(plate, nil)
            locationLabel.Visible = false
            ticketBadge.Visible = false
            clearButton.Visible = false
            paymentValue.Text = "-"
            paymentValue.TextColor3 = T.Text
            permitValue.Text = "-"
            permitValue.TextColor3 = T.Text
            docsValue.Text = "-"
            docsValue.TextColor3 = T.Text
            observedValue.Parent.Visible = false
            hint.Text = L("control.hint_none")
            Ui.setAlert(hintBox, "info")
            paintStep(1, "now")
            paintStep(2, "todo")
            paintStep(3, "todo")
            return
        end

        Ui.setPlate(plate, record.Plate)
        locationLabel.Visible = true
        locationLabel.Text = "\u{1F4CD} " .. placeText(record)
        observedValue.Parent.Visible = record.ObservedAt ~= nil
        observedValue.Text = tostring(record.ObservedAt or "-")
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

        local photosDone = record.Photos >= record.RequiredPhotos
        docsValue.Text = L("control.photo_count", { n = record.Photos, max = record.RequiredPhotos })
        docsValue.TextColor3 = if photosDone then T.Green else T.Amber

        paintStep(1, "done")
        paintStep(2, if photosDone then "done" elseif handled then "todo" else "now")
        paintStep(3, if record.Ticketed then "done" elseif photosDone and not handled then "now" else "todo")

        if record.Ticketed then
            hint.Text = L("control.hint_ticketed")
            Ui.setAlert(hintBox, "good")
        elseif record.Cleared then
            hint.Text = L("control.hint_ok")
            Ui.setAlert(hintBox, "info")
        elseif record.Rejected then
            hint.Text = L("control.hint_closed")
            Ui.setAlert(hintBox, "bad")
        elseif not photosDone then
            hint.Text = L("control.hint_work")
            Ui.setAlert(hintBox, "warn")
        else
            hint.Text = L("control.hint_ready")
            Ui.setAlert(hintBox, "good")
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
