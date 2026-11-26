--!nonstrict
-- Permits: resident / disabled and other parking permits of the selected vehicle.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "Permits",
    Name = K("app.Permits.name"),
    Icon = "\u{1F3AB}",
    Color = Color3.fromRGB(142, 84, 200),
    Title = K("app.Permits.title"),
}

local PERMIT_TYPES = { "Resident", "Disabled", "Delivery", "Business", "Service" } -- texts permit.type.<id>

function App.build(page, ctx)
    local Ui, State = ctx.Ui, ctx.State
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local empty = Ui.emptyState(scroll, "\u{1F3AB}", K("phone.select_hint"), K("phone.scan_nearest"), function()
        if not State.scan() then
            ctx.toast(K("phone.none_in_range", { n = ctx.stat("ScanDistance") }), "bad")
        end
    end)
    empty.LayoutOrder = 1

    local card = Ui.card(scroll, { LayoutOrder = 2 })
    local plateHolder = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 42), Parent = card })
    local plateLabel = Ui.plate(plateHolder, 40)
    local badgeRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), Parent = card })
    local statusBadge = Ui.badge(badgeRow, "", "good", { TextSize = 13, Size = UDim2.fromOffset(0, 24) })
    local locationValue = Ui.row(card, K("label.location"), "")
    Ui.divider(card)
    local permitRows = {}
    for _, id in PERMIT_TYPES do
        permitRows[id] = Ui.row(card, K("permit.type." .. id), "")
    end

    local tips = Ui.card(scroll, { LayoutOrder = 3 })
    Ui.text(tips, K("phone.remember"), 11, { Font = Enum.Font.GothamBold, TextColor3 = T.SubText })
    Ui.text(tips, K("permits.tips", { disabled = K("violation.DisabledBay") }), 13, {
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
        Ui.setPlate(plateLabel, record.Plate)
        local hasPermit = record.PermitStatus ~= "None"
        statusBadge.Text = if hasPermit then L("permit.badge.valid") else L("permit.badge.none")
        Ui.setTone(statusBadge, if hasPermit then "good" else "none")
        locationValue.Text = Locale.resolve(record.Location)
        for id, value in permitRows do
            local valid = record.PermitStatus == id
            value.Text = if valid then "\u{2713} " .. L("permits.valid") else "\u{D7} " .. L("permits.no")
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
