--!nonstrict
-- Ticket: pick the violation and write the parking fine. The server checks distance,
-- photos and whether the reason is right; on success the printer app prints the slip.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "Ticket",
    Name = K("app.Ticket.name"),
    Icon = "\u{1F9FE}",
    Color = Color3.fromRGB(214, 64, 64),
    Title = K("app.Ticket.title"),
}

local CONFIRM_WINDOW = 4 -- seconds the confirm step stays armed

function App.build(page, ctx)
    local Ui, State, Config = ctx.Ui, ctx.State, ctx.Config
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local empty = Ui.emptyState(scroll, "\u{1F9FE}", K("phone.select_hint"), K("phone.scan_nearest"), function()
        if not State.scan() then
            ctx.toast(K("phone.none_in_range", { n = ctx.stat("ScanDistance") }), "bad")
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
    local paymentValue = Ui.row(summary, K("ticket.payment_permit"), "")
    local photosValue = Ui.row(summary, K("label.photos"), "")
    local distanceValue = Ui.row(summary, K("label.distance"), "")

    local chooseLabel = Ui.text(content, K("ticket.choose"), 10, {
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
        Ui.text(button, K("violation." .. violation.Id), 13, {
            Position = UDim2.fromOffset(36, 0),
            Size = UDim2.new(1, -44, 1, 0),
            Font = Enum.Font.GothamMedium,
        })
        optionButtons[violation.Id] = { Button = button, Stroke = stroke, Radio = radio }
        button.Activated:Connect(function()
            selectedId = violation.Id
            confirmArmedAt = 0
            Locale.bind(confirmButton, "Text", K("ticket.write"))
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

    confirmButton = Ui.button(content, K("ticket.write"), nil, {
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
        locationValue.Text = "\u{1F4CD} " .. Locale.resolve(record.Location)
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
            stateBadge.Text = L("status.ticketed")
            Ui.setTone(stateBadge, "good")
            Locale.bind(messageLabel, "Text", K("ticket.msg_done"))
            messageLabel.TextColor3 = T.Green
            messageLabel.Visible = true
        elseif record.Cleared then
            stateBadge.Text = L("status.ok")
            Ui.setTone(stateBadge, "info")
            Locale.bind(messageLabel, "Text", K("ticket.msg_legal"))
            messageLabel.TextColor3 = T.Blue
            messageLabel.Visible = true
        elseif record.Rejected then
            stateBadge.Text = L("status.rejected")
            Ui.setTone(stateBadge, "bad")
            messageLabel.TextColor3 = T.Red
            messageLabel.Visible = true
            if messageLabel.Text == "" then
                Locale.bind(messageLabel, "Text", K("ticket.msg_rejected"))
            end
        else
            stateBadge.Text = if photosOk then L("status.ready") else L("status.pending")
            Ui.setTone(stateBadge, if photosOk then "good" else "warn")
            if not photosOk then
                Locale.bind(messageLabel, "Text", K("ticket.msg_photos"))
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
            ctx.toast(K("reason.pick_violation"), "warn")
            return
        end
        if record.Photos < record.RequiredPhotos then
            ctx.toast(K("ticket.need_photos"), "warn")
            ctx.openApp("Camera")
            return
        end
        -- Two taps: the first arms, the second sends.
        if os.clock() - confirmArmedAt > CONFIRM_WINDOW then
            confirmArmedAt = os.clock()
            Locale.bind(confirmButton, "Text", K("ticket.confirm"))
            task.delay(CONFIRM_WINDOW, function()
                if os.clock() - confirmArmedAt >= CONFIRM_WINDOW then
                    Locale.bind(confirmButton, "Text", K("ticket.write"))
                end
            end)
            return
        end
        confirmArmedAt = 0
        Locale.bind(confirmButton, "Text", K("ticket.sending"))
        local result = State.ticket(selectedId)
        Locale.bind(confirmButton, "Text", K("ticket.write"))
        if result.ok then
            ctx.Sfx.play("Success")
            ctx.notify(K("ticket.written", { amount = ctx.Format.money(result.Reward) }), "good", App.Name, "\u{1F9FE}", Color3.fromRGB(214, 64, 64), true)
            ctx.openApp("Printer", { print = true })
        else
            Locale.bind(messageLabel, "Text", result.reason)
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
            Locale.bind(confirmButton, "Text", K("ticket.write"))
            Locale.bind(messageLabel, "Text", "")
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
