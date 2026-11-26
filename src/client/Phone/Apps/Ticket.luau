--!nonstrict
-- Ticket: pick the violation and write the parking fine. The server checks distance,
-- photos and whether the reason is right; on success the printer app prints the slip.
--
-- The violation list is built from Config.Violations.Types, grouped into cards by the
-- type's Clue (text clue.<Clue>) or, failing that, its Location (text location.<id>), so
-- it stays readable when the list grows. Types with an UnlockLevel above the player's
-- level are not offered yet. The "Write ticket" button sits in a fixed footer below the
-- scrolling list.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local ClientState = require(script.Parent.Parent.Parent:WaitForChild("Util"):WaitForChild("ClientState"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "Ticket",
    Name = K("app.Ticket.name"),
    Icon = "\u{1F9FE}",
    Color = Color3.fromRGB(214, 64, 64),
    Title = K("app.Ticket.title"),
}

local CONFIRM_WINDOW = 4 -- seconds the confirm step stays armed
local FOOTER_HEIGHT = 68
local OPTION_HEIGHT = 46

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
    Ui.list(content, 12)

    -- Case summary
    local summary = Ui.card(content, { LayoutOrder = 1 })
    local plateRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), LayoutOrder = 1, Parent = summary })
    local plate = Ui.plate(plateRow, 40, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.fromScale(0, 0.5) })
    local stateBadge = Ui.badge(plateRow, "", "info", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.fromScale(1, 0.5),
    })
    local locationValue = Ui.text(summary, "", 13, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.Amber,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 2,
    })
    Ui.divider(summary, 3)
    local paymentValue = Ui.row(summary, K("ticket.payment_permit"), "", { LayoutOrder = 4 })
    local photosValue = Ui.row(summary, K("label.photos"), "", { LayoutOrder = 5 })
    local distanceValue = Ui.row(summary, K("label.distance"), "", { LayoutOrder = 6 })
    local observedValue = Ui.row(summary, K("label.observed"), "", { LayoutOrder = 7 })
    local observedHint = Ui.text(summary, K("phone.observed_hint"), 12, {
        TextColor3 = T.Muted,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 8,
    })
    -- "Paid parking spot · Downtown" when the record says which area the car is in.
    local function placeText(record)
        local text = Locale.resolve(record.Location)
        if record.AreaId and Locale.has("area." .. record.AreaId) then
            text ..= "  \u{b7}  " .. L("area." .. record.AreaId)
        end
        return text
    end


    local messageBox, messageLabel = Ui.alert(content, "", "bad", { LayoutOrder = 2, Visible = false })
    messageLabel.Font = Enum.Font.GothamBold
    local function showMessage(text, tone)
        if text ~= nil then
            Locale.bind(messageLabel, "Text", text)
        end
        Ui.setAlert(messageBox, tone)
        messageBox.Visible = true
    end

    local chooseLabel = Ui.label(content, K("ticket.choose"), 3)

    local options = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 4,
        Parent = content,
    })
    Ui.list(options, 10)

    local selectedId = nil
    local confirmArmedAt = 0
    local optionButtons = {}
    local confirmButton

    local function paintOptions()
        for id, entry in optionButtons do
            local selected = id == selectedId
            entry.Button.BackgroundColor3 = if selected then T.RedBg else T.Card
            entry.Button.BackgroundTransparency = if selected then 0 else 1
            entry.Ring.Color = if selected then T.Red else T.Muted
            entry.Dot.Visible = selected
            entry.Name.TextColor3 = if selected then T.Text else T.SubText
            entry.Name.Font = if selected then Enum.Font.GothamBold else Enum.Font.GothamMedium
        end
        if confirmButton then
            confirmButton.BackgroundColor3 = if selectedId then T.Danger else T.Tile
            confirmButton.TextColor3 = if selectedId then T.Text else T.Muted
        end
    end

    -- Group the types, in the order the groups first appear in Config.
    local function headingOf(violation)
        for _, key in { violation.Clue and "clue." .. violation.Clue, violation.Location and "location." .. violation.Location } do
            if key and Locale.has(key) then
                return key
            end
        end
        return ""
    end
    local groups, groupByKey = {}, {}
    for _, violation in Config.Violations.Types do
        local key = headingOf(violation)
        local group = groupByKey[key]
        if not group then
            group = { Key = key, Items = {} }
            groupByKey[key] = group
            table.insert(groups, group)
        end
        table.insert(group.Items, violation)
    end

    for groupIndex, group in groups do
        local card = Ui.card(options, { LayoutOrder = groupIndex })
        card:FindFirstChildOfClass("UIPadding").PaddingTop = UDim.new(0, 10)
        card:FindFirstChildOfClass("UIPadding").PaddingBottom = UDim.new(0, 6)
        card:FindFirstChildOfClass("UIPadding").PaddingLeft = UDim.new(0, 6)
        card:FindFirstChildOfClass("UIPadding").PaddingRight = UDim.new(0, 6)
        card:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 2)
        group.Card = card
        if group.Key ~= "" then
            local heading = Ui.label(card, K(group.Key), 0)
            heading.Size = UDim2.new(1, 0, 0, 18)
            heading.TextColor3 = T.Amber
            Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 10), Parent = heading })
        end
        for index, violation in group.Items do
            local button = Ui.new("TextButton", {
                Name = violation.Id,
                BackgroundColor3 = T.Card,
                BackgroundTransparency = 1,
                BorderSizePixel = 0,
                AutoButtonColor = false,
                Text = "",
                Size = UDim2.new(1, 0, 0, OPTION_HEIGHT),
                LayoutOrder = index,
                Parent = card,
            })
            Ui.corner(button, 10)
            -- Radio: ring + dot
            local radio = Ui.new("Frame", {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.new(0, 10, 0.5, 0),
                Size = UDim2.fromOffset(20, 20),
                BackgroundTransparency = 1,
                Parent = button,
            })
            Ui.corner(radio, 10)
            local ring = Ui.stroke(radio, T.Muted, 2)
            local dot = Ui.new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(10, 10),
                BackgroundColor3 = T.Red,
                BorderSizePixel = 0,
                Visible = false,
                Parent = radio,
            })
            Ui.corner(dot, 5)
            local name = Ui.text(button, K("violation." .. violation.Id), 14, {
                Position = UDim2.fromOffset(42, 0),
                Size = UDim2.new(1, -52, 1, 0),
                TextColor3 = T.SubText,
            })
            Ui.new("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 10, Parent = name })
            name.TextScaled = true
            optionButtons[violation.Id] = { Button = button, Ring = ring, Dot = dot, Name = name, Violation = violation }
            button.Activated:Connect(function()
                selectedId = violation.Id
                confirmArmedAt = 0
                Locale.bind(confirmButton, "Text", K("ticket.write"))
                paintOptions()
            end)
        end
    end

    -- Only offer the reasons the player's level has opened (UnlockLevel in Config).
    local function applyUnlocks()
        local level = ClientState.get("Level") or 1
        for _, group in groups do
            local any = false
            for _, violation in group.Items do
                local open = (violation.UnlockLevel or 1) <= level
                optionButtons[violation.Id].Button.Visible = open
                any = any or open
                if not open and selectedId == violation.Id then
                    selectedId = nil
                end
            end
            group.Card.Visible = any
        end
    end

    -- Fixed footer with the one main action.
    local footer = Ui.new("Frame", {
        Name = "Footer",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, FOOTER_HEIGHT),
        BackgroundColor3 = T.Surface,
        BorderSizePixel = 0,
        Visible = false,
        Parent = page,
    })
    Ui.new("Frame", {
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.CardStroke,
        BackgroundTransparency = 0.3,
        BorderSizePixel = 0,
        Parent = footer,
    })
    confirmButton = Ui.button(footer, K("ticket.write"), nil, {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.new(1, -28, 0, 46),
        TextSize = 15,
        BackgroundColor3 = T.Tile,
        TextColor3 = T.Muted,
    })

    local function setFooter(visible)
        footer.Visible = visible
        scroll.Size = if visible then UDim2.new(1, 0, 1, -FOOTER_HEIGHT) else UDim2.fromScale(1, 1)
    end

    local function refresh()
        local record = State.Record
        empty.Visible = record == nil
        content.Visible = record ~= nil
        if not record then
            setFooter(false)
            return
        end
        Ui.setPlate(plate, record.Plate)
        locationValue.Text = "\u{1F4CD} " .. placeText(record)
        observedValue.Parent.Visible = record.ObservedAt ~= nil
        observedHint.Visible = record.ObservedAt ~= nil
        observedValue.Text = tostring(record.ObservedAt or "-")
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
        setFooter(not locked)
        if record.Ticketed then
            stateBadge.Text = L("status.ticketed")
            Ui.setTone(stateBadge, "good")
            showMessage(K("ticket.msg_done"), "good")
        elseif record.Cleared then
            stateBadge.Text = L("status.ok")
            Ui.setTone(stateBadge, "info")
            showMessage(K("ticket.msg_legal"), "info")
        elseif record.Rejected then
            stateBadge.Text = L("status.rejected")
            Ui.setTone(stateBadge, "bad")
            -- Keep the server's reason when there is one.
            showMessage(if messageLabel.Text == "" then K("ticket.msg_rejected") else nil, "bad")
        else
            stateBadge.Text = if photosOk then L("status.ready") else L("status.pending")
            Ui.setTone(stateBadge, if photosOk then "good" else "warn")
            if not photosOk then
                showMessage(K("ticket.msg_photos"), "warn")
            else
                messageBox.Visible = false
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
            showMessage(result.reason, "bad")
            ctx.toast(result.reason, "bad")
        end
    end)

    local lastPlate = nil
    State.Changed:Connect(function()
        local plateNow = State.Record and State.Record.Plate
        if plateNow ~= lastPlate then
            lastPlate = plateNow
            selectedId = nil
            confirmArmedAt = 0
            Locale.bind(confirmButton, "Text", K("ticket.write"))
            Locale.bind(messageLabel, "Text", "")
            paintOptions()
        end
        refresh()
    end)
    applyUnlocks()
    paintOptions()
    refresh()
    ClientState.observe("Level", function()
        applyUnlocks()
        paintOptions()
    end)

    return {
        onShow = function()
            applyUnlocks()
            refresh()
            State.refresh()
        end,
    }
end

return App
