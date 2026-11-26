--!nonstrict
-- Register: look up a vehicle by plate (typed or ANPR scan) and show its record.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "PlateLookup",
    Name = K("app.PlateLookup.name"),
    Icon = "\u{1F50D}",
    Color = Color3.fromRGB(52, 120, 246),
    Title = K("app.PlateLookup.title"),
}

function App.build(page, ctx)
    local Ui, State = ctx.Ui, ctx.State
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local searchCard = Ui.card(scroll, { LayoutOrder = 1 })
    Ui.label(searchCard, K("lookup.plate"), 1)
    local searchRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 46),
        LayoutOrder = 2,
        Parent = searchCard,
    })
    local box = Ui.new("TextBox", {
        Size = UDim2.new(1, -92, 1, 0),
        BackgroundColor3 = T.Background,
        BorderSizePixel = 0,
        ClearTextOnFocus = false,
        Font = Enum.Font.GothamBold,
        PlaceholderText = "ABC-123",
        PlaceholderColor3 = T.Muted,
        Text = "",
        TextSize = 20,
        TextColor3 = T.Text,
        Parent = searchRow,
    })
    Ui.corner(box, Ui.Radius.Control)
    local boxStroke = Ui.stroke(box)
    box.Focused:Connect(function()
        boxStroke.Color = T.Accent
    end)

    local resultCard
    local function search()
        local text = box.Text
        if string.gsub(text, "%s", "") == "" then
            ctx.toast(K("lookup.type_plate"), "warn")
            return
        end
        local record = State.lookup(text)
        if record then
            box.Text = record.Plate
        else
            ctx.toast(K("lookup.not_found"), "bad")
        end
    end

    Ui.button(searchRow, K("lookup.search"), search, {
        Variant = "primary",
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 84, 1, 0),
    })
    box.FocusLost:Connect(function(enterPressed)
        boxStroke.Color = T.CardStroke
        if enterPressed then
            search()
        end
    end)

    Ui.button(searchCard, Locale.format("\u{1F4E1}  {text}", { text = K("lookup.scan") }), function()
        local record = State.scan()
        if record then
            box.Text = record.Plate
            ctx.toast(K("phone.plate_read", { plate = record.Plate }), "good")
        else
            ctx.toast(K("phone.none_in_range", { n = ctx.stat("ScanDistance") }), "bad")
        end
    end, { Variant = "info", LayoutOrder = 3 })

    resultCard = Ui.card(scroll, { LayoutOrder = 3, Visible = false })
    local plateRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 44),
        LayoutOrder = 1,
        Parent = resultCard,
    })
    local plate = Ui.plate(plateRow, 42, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
    local stateBadge = Ui.badge(plateRow, "", "good", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
    })
    Ui.divider(resultCard, 2)
    local makeValue = Ui.row(resultCard, K("lookup.make"), "", { LayoutOrder = 3 })
    local yearValue = Ui.row(resultCard, K("lookup.year"), "", { LayoutOrder = 4 })
    local colorValue = Ui.row(resultCard, K("lookup.color"), "", { LayoutOrder = 5 })
    local locationValue = Ui.row(resultCard, K("label.location"), "", { LayoutOrder = 6 })
    Ui.divider(resultCard, 7)
    local paymentValue = Ui.row(resultCard, K("lookup.payment"), "", { LayoutOrder = 8 })
    local permitValue = Ui.row(resultCard, K("label.permit"), "", { LayoutOrder = 9 })
    local previousValue = Ui.row(resultCard, K("lookup.previous"), "", { LayoutOrder = 10 })
    local distanceValue = Ui.row(resultCard, K("label.distance"), "", { LayoutOrder = 11 })
    local observedValue = Ui.row(resultCard, K("label.observed"), "", { LayoutOrder = 12 })
    -- "Paid parking spot · Downtown" when the record says which area the car is in.
    local function placeText(record)
        local text = Locale.resolve(record.Location)
        if record.AreaId and Locale.has("area." .. record.AreaId) then
            text ..= "  \u{b7}  " .. L("area." .. record.AreaId)
        end
        return text
    end


    local actions = Ui.grid(scroll, 2, 44, 8, { LayoutOrder = 4, Visible = false })
    Ui.button(actions, Locale.format("\u{1F4F7}  {text}", { text = K("control.photos") }), function()
        ctx.openApp("Camera")
    end, { LayoutOrder = 1 })
    Ui.button(actions, Locale.format("\u{1F9FE}  {text}", { text = K("app.Ticket.name") }), function()
        ctx.openApp("Ticket")
    end, { Variant = "danger", LayoutOrder = 2 })

    local hint = Ui.emptyState(scroll, "\u{1F50D}", K("phone.select_hint"))
    hint.LayoutOrder = 5

    local function refresh()
        local record = State.Record
        resultCard.Visible = record ~= nil
        hint.Visible = record == nil
        actions.Visible = record ~= nil and not record.Ticketed
        if not record then
            return
        end
        Ui.setPlate(plate, record.Plate)
        if record.Ticketed then
            stateBadge.Text = L("status.ticketed")
            Ui.setTone(stateBadge, "good")
        elseif record.Rejected then
            stateBadge.Text = L("status.rejected")
            Ui.setTone(stateBadge, "bad")
        else
            stateBadge.Text = L("status.found")
            Ui.setTone(stateBadge, "info")
        end
        makeValue.Text = record.Make
        yearValue.Text = tostring(record.Year)
        colorValue.Text = Locale.resolve(record.Color)
        locationValue.Text = placeText(record)
        observedValue.Parent.Visible = record.ObservedAt ~= nil
        observedValue.Text = tostring(record.ObservedAt or "-")
        paymentValue.Text = Locale.resolve(record.PaymentText)
        local _, paymentTone = State.paymentSummary(record)
        paymentValue.TextColor3 = (Ui.tone(paymentTone))
        permitValue.Text = Locale.resolve(record.PermitText)
        local _, permitTone = State.permitSummary(record)
        permitValue.TextColor3 = if permitTone == "none" then T.Text else (Ui.tone(permitTone))
        previousValue.Text = tostring(record.PreviousInspections)
        distanceValue.Text = if record.Distance < 0 then "-" else ("~" .. record.Distance .. " m")
        distanceValue.TextColor3 = if record.Distance >= 0 and record.Distance <= ctx.stat("ActionDistance")
            then T.Green
            else T.Amber
    end

    State.Changed:Connect(refresh)
    refresh()

    return {
        onShow = function()
            if State.Record then
                box.Text = State.Record.Plate
                State.refresh()
            end
            refresh()
        end,
    }
end

return App
