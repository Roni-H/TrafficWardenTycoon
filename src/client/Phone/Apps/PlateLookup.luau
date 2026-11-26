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
    Ui.text(searchCard, K("lookup.plate"), 10, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    local searchRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 40),
        Parent = searchCard,
    })
    local box = Ui.new("TextBox", {
        Size = UDim2.new(1, -72, 1, 0),
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        ClearTextOnFocus = false,
        Font = Enum.Font.GothamBold,
        PlaceholderText = "ABC-123",
        PlaceholderColor3 = T.Muted,
        Text = "",
        TextSize = 18,
        TextColor3 = T.Text,
        Parent = searchRow,
    })
    Ui.corner(box, 10)
    Ui.stroke(box)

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
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0, 64, 1, 0),
        BackgroundColor3 = Color3.fromRGB(52, 120, 246),
    })
    box.FocusLost:Connect(function(enterPressed)
        if enterPressed then
            search()
        end
    end)

    Ui.button(scroll, Locale.format("\u{1F4F7}  {text}", { text = K("lookup.scan") }), function()
        local record = State.scan()
        if record then
            box.Text = record.Plate
            ctx.toast(K("phone.plate_read", { plate = record.Plate }), "good")
        else
            ctx.toast(K("phone.none_in_range", { n = ctx.stat("ScanDistance") }), "bad")
        end
    end, { LayoutOrder = 2, BackgroundColor3 = T.BlueBg, TextColor3 = T.Blue })

    resultCard = Ui.card(scroll, { LayoutOrder = 3, Visible = false })
    local plateRow = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 30),
        LayoutOrder = 1,
        Parent = resultCard,
    })
    local plateLabel = Ui.text(plateRow, "", 24, {
        Size = UDim2.new(0.65, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    })
    local stateBadge = Ui.badge(plateRow, "", "good", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
    })
    local makeValue = Ui.row(resultCard, K("lookup.make"), "", { LayoutOrder = 2 })
    local yearValue = Ui.row(resultCard, K("lookup.year"), "", { LayoutOrder = 3 })
    local colorValue = Ui.row(resultCard, K("lookup.color"), "", { LayoutOrder = 4 })
    local locationValue = Ui.row(resultCard, K("label.location"), "", { LayoutOrder = 5 })
    local paymentValue = Ui.row(resultCard, K("lookup.payment"), "", { LayoutOrder = 6 })
    local permitValue = Ui.row(resultCard, K("label.permit"), "", { LayoutOrder = 7 })
    local previousValue = Ui.row(resultCard, K("lookup.previous"), "", { LayoutOrder = 8 })
    local distanceValue = Ui.row(resultCard, K("label.distance"), "", { LayoutOrder = 9 })

    local actions = Ui.grid(scroll, 2, 38, 8, { LayoutOrder = 4, Visible = false })
    Ui.button(actions, Locale.format("{text} \u{2192}", { text = K("control.photos") }), function()
        ctx.openApp("Camera")
    end)
    Ui.button(actions, Locale.format("{text} \u{2192}", { text = K("app.Ticket.name") }), function()
        ctx.openApp("Ticket")
    end, { BackgroundColor3 = Color3.fromRGB(150, 40, 40) })

    local function refresh()
        local record = State.Record
        resultCard.Visible = record ~= nil
        actions.Visible = record ~= nil and not record.Ticketed
        if not record then
            return
        end
        plateLabel.Text = record.Plate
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
        locationValue.Text = Locale.resolve(record.Location)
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
