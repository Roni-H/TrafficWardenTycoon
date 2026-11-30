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

CUi.Accent = T.Accent
-- Shop design system (tokens, tabs, price button, item cards): see Computer/ShopKit.
CUi.Kit = require(script.Parent:WaitForChild("ShopKit"))

-- Desktop buttons are never smaller than 42 px / 15 pt, whatever a section asks for.
function CUi.button(parent, text, onClick, props)
    props = table.clone(props or {})
    local size = props.Size
    if size and size.Y.Scale == 0 and size.Y.Offset < 42 then
        props.Size = UDim2.new(size.X.Scale, size.X.Offset, 0, 42)
    end
    props.TextSize = math.max(props.TextSize or 15, 15)
    return Ui.button(parent, text, onClick, props)
end

-- Like the phone's scroll area but without padding: desktop sections add their own.
function CUi.scroll(parent, props)
    local scroll = Ui.scroll(parent, props)
    local padding = scroll:FindFirstChildOfClass("UIPadding")
    if padding then
        padding:Destroy()
    end
    scroll:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 14)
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

-- Page header: big title + muted subtitle. Children: [1] title, [2] subtitle.
function CUi.header(parent, title, subtitle, order)
    local frame = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, subtitle and 54 or 32),
        LayoutOrder = order or 0,
        Parent = parent,
    })
    Ui.text(frame, title, 26, { Name = "Title", Font = Enum.Font.GothamBold, Size = UDim2.new(1, 0, 0, 32), TextWrapped = false })
    if subtitle then
        Ui.text(frame, subtitle, 13, {
            Name = "Subtitle",
            Position = UDim2.fromOffset(0, 34),
            Size = UDim2.new(1, 0, 0, 18),
            TextColor3 = T.SubText,
            TextWrapped = false,
            TextTruncate = Enum.TextTruncate.AtEnd,
        })
    end
    return frame
end

function CUi.sectionTitle(parent, text, order)
    return Ui.text(parent, text, 13, {
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
        Size = UDim2.new(1, 0, 0, 20),
        TextWrapped = false,
        LayoutOrder = order or 0,
    })
end

-- Stat tile: caption, big value, optional icon chip (top right) and accent colour (left edge).
-- Returns tile, valueLabel, captionLabel.
function CUi.stat(parent, caption, value, onClick, icon, accent)
    local tile = Ui.new(if onClick then "TextButton" else "Frame", {
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        ClipsDescendants = true,
        Parent = parent,
    })
    Ui.corner(tile, Ui.Radius.Card)
    local stroke = Ui.stroke(tile)
    if onClick then
        tile.Text = ""
        tile.AutoButtonColor = false
        tile.Activated:Connect(onClick)
        tile.MouseEnter:Connect(function()
            Anim.tween(tile, 0.12, { BackgroundColor3 = T.Tile })
            stroke.Color = (accent or T.Accent):Lerp(T.Card, 0.45)
        end)
        tile.MouseLeave:Connect(function()
            Anim.tween(tile, 0.12, { BackgroundColor3 = T.Card })
            stroke.Color = T.CardStroke
        end)
    end
    if accent then
        local edge = Ui.new("Frame", {
            Name = "Accent",
            AnchorPoint = Vector2.new(0, 0.5),
            Position = UDim2.new(0, 0, 0.5, 0),
            Size = UDim2.new(0, 3, 1, -28),
            BackgroundColor3 = accent,
            BorderSizePixel = 0,
            Parent = tile,
        })
        Ui.corner(edge, 2)
    end
    if icon then
        Ui.chip(tile, icon, 32, (accent or T.Muted):Lerp(T.Card, 0.8), {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -12, 0, 12),
        })
    end
    local captionLabel = Ui.fit(Ui.text(tile, caption, 12, {
        Name = "Caption",
        Position = UDim2.fromOffset(16, 13),
        Size = UDim2.new(1, -66, 0, 16),
        TextColor3 = T.SubText,
        TextWrapped = false,
    }))
    local valueLabel = Ui.text(tile, value or "-", 26, {
        Name = "Value",
        Position = UDim2.new(0, 16, 1, -44),
        Size = UDim2.new(1, -28, 0, 32),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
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
        TextSize = 14,
        TextColor3 = if tone then fg else T.Text,
        Size = UDim2.fromOffset(0, 40),
        AutomaticSize = Enum.AutomaticSize.X,
    })
    Ui.corner(button, 10)
    Ui.padding(button, 0, 16)
    local stroke = Ui.stroke(button, if tone then fg:Lerp(bg, 0.6) else T.CardStroke)
    -- Sections recolour filter buttons; keep the outline in step.
    button:GetPropertyChangedSignal("TextColor3"):Connect(function()
        local color = button.TextColor3
        stroke.Color = if color == T.Text or color == T.SubText then T.CardStroke else color:Lerp(button.BackgroundColor3, 0.6)
    end)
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
    local bar, fill = Ui.progress(nil, fraction, color or T.Green)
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
    Returns the row (a TextButton when onClick is given). Rows are striped by LayoutOrder
    (zebra) unless props sets a BackgroundColor3; clickable rows light up on hover.
]]
local ROW_ODD = T.Card
local ROW_EVEN = T.Card:Lerp(T.Background, 0.45)

function CUi.tableRow(parent, columns, onClick, props)
    local row = Ui.new(if onClick then "TextButton" else "Frame", {
        BackgroundColor3 = ROW_ODD,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 50),
    })
    Ui.corner(row, 10)
    local x = 0
    for index, column in columns do
        local cell = Ui.new("Frame", {
            Name = "Cell" .. index, -- row.Cell3 = third column, for custom content
            BackgroundTransparency = 1,
            Position = UDim2.new(x, 12, 0, 0),
            Size = UDim2.new(column.Width, -14, 1, 0),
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
                Position = UDim2.new(0, 1, 0.5, 0),
                Size = UDim2.fromOffset(0, 20),
            })
            badge.TextSize = 10
        else
            Ui.text(cell, column.Text or "", 14, {
                Size = UDim2.fromScale(1, 1),
                Font = if column.Bold then Enum.Font.GothamBold else Enum.Font.GothamMedium,
                TextColor3 = column.Color or T.Text,
                TextWrapped = false,
                TextTruncate = Enum.TextTruncate.AtEnd,
                TextXAlignment = Enum.TextXAlignment[column.Align or "Left"],
            })
        end
        x += column.Width
    end
    local ownColor = false
    for key, value in props or {} do
        row[key] = value
        if key == "BackgroundColor3" or key == "BackgroundTransparency" then
            ownColor = true
        end
    end
    if not ownColor and row.LayoutOrder % 2 == 0 then
        row.BackgroundColor3 = ROW_EVEN
    end
    if onClick then
        row.Text = ""
        row.AutoButtonColor = false
        row.Activated:Connect(onClick)
        local stroke = Ui.stroke(row, T.Accent:Lerp(T.Card, 0.4))
        stroke.Enabled = false
        row.MouseEnter:Connect(function()
            stroke.Enabled = true
        end)
        row.MouseLeave:Connect(function()
            stroke.Enabled = false
        end)
    end
    row.Parent = parent
    return row
end

-- Header row for CUi.tableRow tables (same widths, muted caps text, hairline below).
function CUi.tableHeader(parent, columns, order)
    local header = CUi.tableRow(parent, columns, nil, { LayoutOrder = order or 0, BackgroundTransparency = 1 })
    for _, label in header:GetDescendants() do
        if label:IsA("TextLabel") then
            label.TextColor3 = T.Muted
            label.Font = Enum.Font.GothamBold
            label.TextSize = 11
        end
    end
    header.Size = UDim2.new(1, 0, 0, 26)
    Ui.new("Frame", {
        Name = "Line",
        AnchorPoint = Vector2.new(0, 1),
        Position = UDim2.fromScale(0, 1),
        Size = UDim2.new(1, 0, 0, 1),
        BackgroundColor3 = T.CardStroke,
        BackgroundTransparency = 0.4,
        BorderSizePixel = 0,
        Parent = header,
    })
    return header
end

-- On/off switch row. Returns a function(value) that updates the visuals.
function CUi.toggle(parent, title, description, onChange, order)
    local row = Ui.new("Frame", {
        BackgroundColor3 = T.Card,
        BorderSizePixel = 0,
        Size = UDim2.new(1, 0, 0, 64),
        LayoutOrder = order or 0,
        Parent = parent,
    })
    Ui.corner(row, 14)
    Ui.stroke(row)
    Ui.text(row, title, 15, {
        Position = UDim2.fromOffset(16, 12),
        Size = UDim2.new(1, -140, 0, 20),
        Font = Enum.Font.GothamBold,
        TextWrapped = false,
    })
    Ui.fit(Ui.text(row, description, 12, {
        Position = UDim2.fromOffset(16, 34),
        Size = UDim2.new(1, -140, 0, 18),
        TextColor3 = T.SubText,
    }))
    local stateLabel = Ui.text(row, "", 11, {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -76, 0.5, 0),
        Size = UDim2.fromOffset(48, 16),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        TextWrapped = false,
    })
    local switch = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(1, 0.5),
        Position = UDim2.new(1, -16, 0.5, 0),
        Size = UDim2.fromOffset(52, 30),
        BorderSizePixel = 0,
        AutoButtonColor = false,
        Text = "",
        Parent = row,
    })
    Ui.corner(switch, 15)
    local knob = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0, 0.5),
        Position = UDim2.new(0, 3, 0.5, 0),
        Size = UDim2.fromOffset(24, 24),
        BackgroundColor3 = Color3.new(1, 1, 1),
        BorderSizePixel = 0,
        Parent = switch,
    })
    Ui.corner(knob, 12)
    local value = false
    local function set(newValue)
        value = newValue
        Locale.bind(stateLabel, "Text", K(if value then "common.on" else "common.off"))
        stateLabel.TextColor3 = if value then T.Green else T.Muted
        Anim.tween(switch, 0.18, { BackgroundColor3 = if value then T.Green else T.Tile:Lerp(T.Muted, 0.35) })
        Anim.tween(knob, 0.18, { Position = if value then UDim2.new(1, -27, 0.5, 0) else UDim2.new(0, 3, 0.5, 0) })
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
        TextColor3 = T.Muted,
        TextWrapped = false,
    })
    local readout = Ui.text(top, "", 13, {
        AnchorPoint = Vector2.new(1, 0),
        Position = UDim2.fromScale(1, 0),
        Size = UDim2.new(0.5, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextXAlignment = Enum.TextXAlignment.Right,
        RichText = true,
    })
    local legend = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 16), LayoutOrder = 2, Parent = card })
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
        Ui.text(item, entry.Name, 12, { Position = UDim2.fromOffset(16, 0), Size = UDim2.new(1, -16, 1, 0), TextColor3 = T.SubText, TextWrapped = false })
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
    local empty = Ui.text(area, K("chart.empty"), 13, {
        Size = UDim2.new(1, 0, 1, -16),
        TextColor3 = T.Muted,
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    local maxLabel = Ui.text(area, "", 11, {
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
                local label = Ui.text(area, "", 10, {
                    AnchorPoint = Vector2.new(0.5, 1),
                    Size = UDim2.fromOffset(48, 12),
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
        Ui.corner(tile, 12)
        Ui.stroke(tile, fg:Lerp(bg, 0.65))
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
