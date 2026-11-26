--!nonstrict
--[[
    ComputerUi - the phone's Ui helpers plus desktop pieces for the office computer:
    section headers, stat tiles, tables, small inline buttons, progress bars, toggles.
    Same theme as the work phone, so both feel like one company system.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local Ui = require(script.Parent.Parent:WaitForChild("Phone"):WaitForChild("Ui"))
local Anim = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("Anim"))

local L, K = Locale.get, Locale.token
local CUi = setmetatable({}, { __index = Ui })
local T = Ui.Theme

CUi.Accent = Color3.fromRGB(64, 140, 255)

-- Like the phone's scroll area but without padding: desktop sections add their own.
function CUi.scroll(parent, props)
    local scroll = Ui.scroll(parent, props)
    local padding = scroll:FindFirstChildOfClass("UIPadding")
    if padding then
        padding:Destroy()
    end
    scroll.ScrollBarThickness = 6
    return scroll
end

-- Remove everything except layouts / padding (for lists that are rebuilt on render).
function CUi.clear(container)
    for _, child in container:GetChildren() do
        if not child:IsA("UIComponent") then
            child:Destroy()
        end
    end
end

function CUi.header(parent, title, subtitle, order)
    local frame = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, subtitle and 46 or 28),
        LayoutOrder = order or 0,
        Parent = parent,
    })
    Ui.text(frame, title, 22, { Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 28) })
    if subtitle then
        Ui.text(frame, subtitle, 12, {
            Position = UDim2.fromOffset(0, 28),
            Size = UDim2.new(1, 0, 0, 16),
            TextColor3 = T.SubText,
        })
    end
    return frame
end

function CUi.sectionTitle(parent, text, order)
    return Ui.text(parent, text, 11, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        LayoutOrder = order or 0,
    })
end

-- Stat tile: big value + caption, optional icon (top right) and accent colour (top strip).
-- Returns tile, valueLabel, captionLabel.
function CUi.stat(parent, caption, value, onClick, icon, accent)
    local tile = Ui.new(if onClick then "TextButton" else "Frame", {
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = parent,
    })
    if onClick then
        tile.Text = ""
        tile.AutoButtonColor = true
        tile.Activated:Connect(onClick)
    end
    Ui.corner(tile, 12)
    Ui.stroke(tile)
    Ui.new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(Color3.fromRGB(255, 255, 255), Color3.fromRGB(200, 204, 214)),
        Parent = tile,
    })
    if accent then
        local strip = Ui.new("Frame", {
            Size = UDim2.new(1, 0, 0, 3),
            BackgroundColor3 = accent,
            BorderSizePixel = 0,
            Parent = tile,
        })
        Ui.new("UIGradient", {
            Transparency = NumberSequence.new(0, 0.85),
            Parent = strip,
        })
    end
    if icon then
        local badge = Ui.new("TextLabel", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -12, 0, 12),
            Size = UDim2.fromOffset(30, 30),
            BackgroundColor3 = accent or T.Tile,
            BackgroundTransparency = 0.75,
            Font = Enum.Font.GothamBold,
            Text = icon,
            TextSize = 16,
            Parent = tile,
        })
        Ui.corner(badge, 9)
    end
    local valueLabel = Ui.text(tile, value or "-", 24, {
        Position = UDim2.fromOffset(14, 12),
        Size = UDim2.new(1, -28, 0, 30),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local captionLabel = Ui.fit(Ui.text(tile, caption, 12, {
        Position = UDim2.new(0, 14, 1, -28),
        Size = UDim2.new(1, -28, 0, 16),
        TextColor3 = T.SubText,
    }))
    return tile, valueLabel, captionLabel
end

function CUi.smallButton(parent, text, tone, onClick, props)
    local fg, bg = Ui.tone(tone or "none")
    local button = Ui.new("TextButton", {
        BackgroundColor3 = if tone then bg else T.Tile,
        BorderSizePixel = 0,
        AutoButtonColor = true,
        Font = Enum.Font.GothamBold,
        Text = text,
        TextSize = 12,
        TextColor3 = if tone then fg else T.Text,
        Size = UDim2.fromOffset(0, 26),
        AutomaticSize = Enum.AutomaticSize.X,
    })
    Ui.corner(button, 8)
    Ui.padding(button, 0, 10)
    for key, value in props or {} do
        button[key] = value
    end
    button.Parent = parent
    if onClick then
        button.Activated:Connect(onClick)
    end
    return button
end

-- Horizontal progress bar (0..1).
function CUi.bar(parent, fraction, color, props)
    local bar = Ui.new("Frame", {
        BackgroundColor3 = T.Tile,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 8),
    })
    Ui.corner(bar, 4)
    local fill = Ui.new("Frame", {
        BackgroundColor3 = color or T.Green,
        BorderSizePixel = 0,
        Size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1),
        Parent = bar,
    })
    Ui.corner(fill, 4)
    for key, value in props or {} do
        bar[key] = value
    end
    bar.Parent = parent
    return bar, fill
end

--[[
    Table row. columns = array of cells:
      { Text, Width (scale 0-1), Color?, Bold?, Align? ("Right"/"Center") }
      { Width, Buttons = { { Text, Tone?, OnClick }, ... } }
      { Width, Badge = { Text, Tone } }
    Returns the row (a TextButton when onClick is given).
]]
function CUi.tableRow(parent, columns, onClick, props)
    local row = Ui.new(if onClick then "TextButton" else "Frame", {
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 34),
    })
    if onClick then
        row.Text = ""
        row.AutoButtonColor = true
        row.Activated:Connect(onClick)
    end
    Ui.corner(row, 8)
    local x = 0
    for index, column in columns do
        local cell = Ui.new("Frame", {
            Name = "Cell" .. index, -- row.Cell3 = third column, for custom content
            BackgroundTransparency = 1,
            Position = UDim2.new(x, 10, 0, 0),
            Size = UDim2.new(column.Width, -12, 1, 0),
            ClipsDescendants = true,
            Parent = row,
        })
        if column.Buttons then
            local list = Ui.list(cell, 6, Enum.FillDirection.Horizontal, Enum.HorizontalAlignment.Left)
            list.VerticalAlignment = Enum.VerticalAlignment.Center
            for _, spec in column.Buttons do
                CUi.smallButton(cell, spec.Text, spec.Tone, spec.OnClick)
            end
        elseif column.Badge then
            local badge = Ui.badge(cell, column.Badge.Text, column.Badge.Tone, {
                AnchorPoint = Vector2.new(0, 0.5),
                Position = UDim2.fromScale(0, 0.5),
            })
            badge.TextSize = 10
        else
            Ui.text(cell, column.Text or "", 12, {
                Size = UDim2.fromScale(1, 1),
                Font = if column.Bold then Enum.Font.GothamBold else Enum.Font.Gotham,
                TextColor3 = column.Color or T.Text,
                TextWrapped = false,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment[column.Align or "Left"],
            })
        end
        x += column.Width
    end
    for key, value in props or {} do
        row[key] = value
    end
    row.Parent = parent
    return row
end

-- Header row for CUi.tableRow tables (same widths, muted caps text, no background).
function CUi.tableHeader(parent, columns, order)
    local header = CUi.tableRow(parent, columns, nil, { LayoutOrder = order or 0, BackgroundTransparency = 1 })
    for _, label in header:GetDescendants() do
        if label:IsA("TextLabel") then
            label.TextColor3 = T.Muted
            label.Font = Enum.Font.GothamBold
            label.TextSize = 11
        end
    end
    header.Size = UDim2.new(1, 0, 0, 22)
    return header
end

-- On/off switch row. Returns a function(value) that updates the visuals.
function CUi.toggle(parent, title, description, onChange, order)
    local row = Ui.new("Frame", {
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 56),
        LayoutOrder = order or 0,
        Parent = parent,
    })
    Ui.corner(row, 10)
    Ui.stroke(row)
    Ui.text(row, title, 14, {
        Position = UDim2.fromOffset(14, 9),
        Size = UDim2.new(1, -130, 0, 18),
        Font = Enum.Font.GothamBold,
    })
    Ui.fit(Ui.text(row, description, 11, {
        Position = UDim2.fromOffset(14, 29),
        Size = UDim2.new(1, -130, 0, 16),
        TextColor3 = T.SubText,
    }))
    local switch = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -14, 0.5, 0),
        Size = UDim2.fromOffset(90, 28),
        BorderSizePixel = 0,
        Font = Enum.Font.GothamBold,
        TextSize = 12,
        Parent = row,
    })
    Ui.corner(switch, 14)
    local value = false
    local function set(newValue)
        value = newValue
        Locale.bind(switch, "Text", K(if value then "common.on" else "common.off"))
        local fg, bg = Ui.tone(if value then "good" else "none")
        switch.TextColor3 = fg
        switch.BackgroundColor3 = bg
    end
    switch.Activated:Connect(function()
        onChange(not value)
    end)
    set(false)
    return set
end

--[[
    Animated bar chart in a card. series = { { Name, Color }, ... } (one bar per series per
    entry). chart:set(entries) with entries = { { Label = "Tue 14", Values = { 120, 40 } }, ... }.
    Hovering a column shows its values in the header.
]]
function CUi.barChart(parent, title, series, height, order, formatter)
    formatter = formatter or tostring
    local card = Ui.card(parent, { LayoutOrder = order or 0 })
    local top = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 18), LayoutOrder = 1, Parent = card })
    Ui.text(top, title, 11, {
        Size = UDim2.new(0.5, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
    })
    local readout = Ui.text(top, "", 12, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.5, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        RichText = true,
    })
    local legend = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = 2, Parent = card })
    Ui.list(legend, 14, Enum.FillDirection.Horizontal)
    for index, entry in series do
        local item = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.fromOffset(120, 14), LayoutOrder = index, Parent = legend })
        local swatch = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.fromScale(0, 0.5),
            Size = UDim2.fromOffset(10, 10),
            BackgroundColor3 = entry.Color,
            BorderSizePixel = 0,
            Parent = item,
        })
        Ui.corner(swatch, 3)
        Ui.text(item, entry.Name, 11, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16, 1, 0), TextColor3 = T.SubText })
    end
    local area = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, height or 140),
        LayoutOrder = 3,
        Parent = card,
    })
    -- Grid lines
    for i = 0, 3 do
        Ui.new("Frame", {
            Position = UDim2.new(0, 0, i / 4, 0),
            Size = UDim2.new(1, 0, 0, 1),
            BackgroundColor3 = T.CardStroke,
            BackgroundTransparency = 0.5,
            BorderSizePixel = 0,
            Parent = area,
        })
    end
    local columns = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -16), Parent = area })
    local empty = Ui.text(area, K("chart.empty"), 12, {
        Size = UDim2.new(1, 0, 1, -16),
        TextColor3 = T.Muted,
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    local maxLabel = Ui.text(area, "", 10, {
        Position = UDim2.fromOffset(0, -2),
        Size = UDim2.fromOffset(120, 12),
        TextColor3 = T.Muted,
    })

    local chart = {}
    local built = {} -- [index] = { Column, Bars, Label }

    local function defaultReadout(entries)
        local totals = {}
        for _, entry in entries do
            for s, value in entry.Values do
                totals[s] = (totals[s] or 0) + value
            end
        end
        local parts = {}
        for s, item in series do
            table.insert(parts, string.format('<font color="#%s">%s</font>', item.Color:ToHex(), formatter(totals[s] or 0)))
        end
        return L("chart.total") .. " " .. table.concat(parts, "  ")
    end

    function chart:set(entries)
        empty.Visible = #entries == 0
        local biggest = 1
        for _, entry in entries do
            for _, value in entry.Values do
                biggest = math.max(biggest, value)
            end
        end
        maxLabel.Text = formatter(biggest)
        readout.Text = defaultReadout(entries)
        local count = #entries
        for index = 1, math.max(count, #built) do
            local entry = entries[index]
            local item = built[index]
            if not entry then
                if item then
                    item.Column.Visible = false
                end
                continue
            end
            if not item then
                local column = Ui.new("TextButton", {
                    BackgroundTransparency = 1,
                    AutoButtonColor = false,
                    Text = "",
                    Parent = columns,
                })
                column:SetAttribute("PressSound", "None")
                local bars = {}
                for s, item2 in series do
                    local bar = Ui.new("Frame", {
                        AnchorPoint = Vector2.new(0, 1),
                        Position = UDim2.new((s - 1) / #series, 1, 1, 0),
                        Size = UDim2.new(1 / #series, -2, 0, 0),
                        BackgroundColor3 = item2.Color,
                        BorderSizePixel = 0,
                        Parent = column,
                    })
                    Ui.corner(bar, 3)
                    bars[s] = bar
                end
                local label = Ui.text(area, "", 9, {
                    AnchorPoint = Vector2.new(0.5, 1),
                    Size = UDim2.fromOffset(40, 12),
                    TextColor3 = T.Muted,
                    TextXAlignment = Enum.TextXAlignment.Center,
                    TextWrapped = false,
                })
                item = { Column = column, Bars = bars, Label = label }
                column.MouseEnter:Connect(function()
                    local current = item.Entry
                    if not current then
                        return
                    end
                    local parts = {}
                    for s, seriesItem in series do
                        table.insert(parts, string.format('<font color="#%s">%s</font>', seriesItem.Color:ToHex(), formatter(current.Values[s] or 0)))
                    end
                    readout.Text = current.Label .. "   " .. table.concat(parts, "  ")
                    column.BackgroundTransparency = 0.9
                end)
                column.MouseLeave:Connect(function()
                    readout.Text = defaultReadout(chart.Entries or {})
                    column.BackgroundTransparency = 1
                end)
                column.BackgroundColor3 = Color3.new(1, 1, 1)
                built[index] = item
            end
            item.Entry = entry
            item.Column.Visible = true
            item.Column.Position = UDim2.new((index - 1) / count, 0, 0, 0)
            item.Column.Size = UDim2.new(1 / count, -3, 1, 0)
            for s, bar in item.Bars do
                local fraction = math.clamp((entry.Values[s] or 0) / biggest, 0, 1)
                Anim.tween(bar, 0.5, { Size = UDim2.new(1 / #series, -2, fraction, 0) }, Enum.EasingStyle.Quart)
            end
            -- Every 4th label so they don't overlap.
            item.Label.Visible = (index - 1) % 4 == 0 or index == count
            item.Label.Text = entry.Label
            item.Label.Position = UDim2.new((index - 0.5) / count, 0, 1, 0)
        end
        chart.Entries = entries
    end

    chart.Card = card
    return chart
end

-- Chart label of a History entry ("Tue 14"). Old saves have a ready Label instead.
function CUi.hourLabel(entry)
    if entry.Weekday then
        return string.format("%s %02d", L("weekday.short." .. entry.Weekday), entry.Hour)
    end
    return entry.Label or ""
end

function CUi.stars(difficulty)
    return string.rep("\u{25CF}", difficulty) .. string.rep("\u{25CB}", 5 - difficulty)
end

-- Ticket status -> badge text, tone.
function CUi.ticketStatus(ticket)
    if ticket.InCourt then
        return L("ticket.status.court"), "bad"
    elseif ticket.HasOpenComplaint then
        return L("ticket.status.complaint"), "info"
    elseif ticket.Status == "Paid" then
        return L("ticket.status.paid"), "good"
    elseif ticket.Status == "Cancelled" then
        return L("ticket.status.cancelled"), "none"
    end
    return L("ticket.status.open"), "warn"
end

-- Three evidence photo tiles (vehicle / plate / sign) for tickets and complaints.
function CUi.evidence(parent, evidence, order)
    local grid = Ui.grid(parent, 3, 64, 8, { LayoutOrder = order or 0 })
    for index, id in { "Vehicle", "Plate", "Sign" } do
        local name = L("evidence." .. id)
        local ok = (evidence.Photos or 0) >= index
        local fg, bg = Ui.tone(if ok then "good" else "bad")
        local tile = Ui.new("Frame", { BackgroundColor3 = bg, BorderSizePixel = 0, Parent = grid })
        Ui.corner(tile, 10)
        Ui.text(tile, if ok then "\u{1F4F7}" else "\u{D7}", 18, {
            Position = UDim2.fromOffset(0, 8),
            Size = UDim2.new(1, 0, 0, 24),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextColor3 = fg,
        })
        local text = if ok then name else L("evidence.missing", { name = name })
        local label = Ui.text(tile, text, 11, {
            Position = UDim2.fromOffset(4, 38),
            Size = UDim2.new(1, -8, 0, 16),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextColor3 = fg,
            Font = Enum.Font.GothamBold,
        })
        Ui.fit(label)
    end
    return grid
end

return CUi
