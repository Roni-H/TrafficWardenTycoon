--!nonstrict
-- Shifts: today's roster per shift, each employee's shift, days off and area,
-- and swapping two employees' shifts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local Section = { Id = "Shifts", Name = K("section.Shifts"), Icon = "\u{1F4C5}" }

function Section.build(page, ctx)
    local Ui, Config = ctx.Ui, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 22, 26)
    local header = Ui.header(scroll, K("section.Shifts"), "", 1)
    local subtitle = header:GetChildren()[2]

    local shiftIndex = {}
    for index, shift in C.Shifts do
        shiftIndex[shift.Id] = index
    end

    Ui.sectionTitle(scroll, K("shifts.roster"), 2)
    local roster = Ui.grid(scroll, 3, 150, 12, { LayoutOrder = 3 })

    Ui.sectionTitle(scroll, K("shifts.employees_hint"), 4)
    -- Employee rows are laid out in fixed pixels (name, shift, 7 days, area, swap), so the
    -- buttons never squeeze, overflow or clip whatever the window size.
    local NAME_W, SHIFT_W, DAY_W, AREA_W, SWAP_W, GAP = 130, 110, 32, 136, 100, 8 -- 792 px of the ~824 available
    local function cellButton(parent, text, tone, width, order, onClick)
        local fg, bg = Ui.tone(tone or "none")
        local button = Ui.new("TextButton", {
            Size = UDim2.fromOffset(width, 36),
            BackgroundColor3 = if tone then bg else T.Tile,
            BorderSizePixel = 0,
            AutoButtonColor = true,
            Font = Enum.Font.GothamBold,
            Text = text,
            TextSize = 13,
            TextColor3 = if tone then fg else T.Text,
            LayoutOrder = order,
            Parent = parent,
        })
        Ui.corner(button, 9)
        Ui.stroke(button, if tone then fg:Lerp(bg, 0.6) else T.CardStroke)
        Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 4), Parent = button })
        Ui.fit(button)
        button.Activated:Connect(onClick)
        return button
    end
    -- header with the same widths
    local headerRow = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), LayoutOrder = 5, Parent = scroll })
    Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 12), Parent = headerRow })
    local headerList = Ui.list(headerRow, GAP, Enum.FillDirection.Horizontal)
    headerList.VerticalAlignment = Enum.VerticalAlignment.Center
    local function headerCell(text, width, order, center)
        Ui.fit(Ui.text(headerRow, text, 11, {
            Size = UDim2.fromOffset(width, 18),
            Font = Enum.Font.GothamBold,
            TextColor3 = T.Muted,
            TextWrapped = false,
            TextXAlignment = if center then Enum.TextXAlignment.Center else Enum.TextXAlignment.Left,
            LayoutOrder = order,
        }))
    end
    headerCell(K("column.name"), NAME_W, 1)
    headerCell(K("column.shift"), SHIFT_W, 2)
    for day = 1, 7 do
        headerCell(K("weekday.short." .. day), DAY_W, 2 + day, true)
    end
    headerCell(K("column.area"), AREA_W, 10)
    headerCell(K("column.swap"), SWAP_W, 11)
    local list = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 6,
        Parent = scroll,
    })
    Ui.list(list, 4)

    local swapFrom = nil

    return {
        render = function(s)
            local clock = s.Clock
            local currentShift = nil
            for _, shift in C.Shifts do
                local inShift = if shift.Start < shift.End
                    then clock.Hour >= shift.Start and clock.Hour < shift.End
                    else clock.Hour >= shift.Start or clock.Hour < shift.End
                if inShift then
                    currentShift = shift
                end
            end
            subtitle.Text = L("shifts.subtitle", {
                clock = ctx.clockText(clock),
                shift = if currentShift then L("shift." .. currentShift.Id) else "-",
                n = C.DayLengthMinutes,
            })

            Ui.clear(roster)
            for _, shift in C.Shifts do
                local active = currentShift == shift
                local card = Ui.new("Frame", { BackgroundColor3 = if active then T.BlueBg else T.Card, BorderSizePixel = 0, Parent = roster })
                Ui.corner(card, 16)
                Ui.stroke(card, if active then T.Blue else T.CardStroke)
                Ui.padding(card, 12)
                Ui.list(card, 4)
                Ui.text(card, string.format("%s  %02d-%02d", L("shift." .. shift.Id), shift.Start, shift.End), 14, {
                    Font = Enum.Font.GothamBold,
                    LayoutOrder = 0,
                    TextColor3 = if active then T.Blue else T.Text,
                })
                local count = 0
                for _, employee in s.Employees do
                    if employee.Shift == shift.Id then
                        count += 1
                        local off = employee.DaysOff[clock.Weekday]
                        Ui.text(card, (if off then "\u{25CB} " else "\u{25CF} ") .. employee.Name .. (if off then "  (" .. L("shifts.off") .. ")" else ""), 12, {
                            TextColor3 = if off then T.Muted elseif active then T.Green else T.Text,
                            LayoutOrder = count,
                        })
                    end
                end
                if count == 0 then
                    Ui.text(card, L("shifts.nobody"), 12, { TextColor3 = T.Muted, LayoutOrder = 1 })
                end
            end

            Ui.clear(list)
            if #s.Employees == 0 then
                Ui.text(list, L("shifts.empty"), 13, {
                    TextColor3 = T.SubText,
                    Size = UDim2.new(1, 0, 0, 30),
                })
            end
            for index, employee in s.Employees do
                local shift = C.Shifts[shiftIndex[employee.Shift] or 1]
                local nextShift = C.Shifts[(shiftIndex[employee.Shift] or 1) % #C.Shifts + 1]
                local rowFrame = Ui.new("Frame", {
                    BackgroundColor3 = if index % 2 == 0 then T.Card:Lerp(T.Background, 0.45) else T.Card,
                    BorderSizePixel = 0,
                    Size = UDim2.new(1, 0, 0, 50),
                    LayoutOrder = index,
                    Parent = list,
                })
                Ui.corner(rowFrame, 12)
                Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 12), Parent = rowFrame })
                local rowList = Ui.list(rowFrame, GAP, Enum.FillDirection.Horizontal)
                rowList.VerticalAlignment = Enum.VerticalAlignment.Center
                Ui.text(rowFrame, employee.Name, 14, {
                    Size = UDim2.fromOffset(NAME_W, 36),
                    Font = Enum.Font.GothamBold,
                    TextWrapped = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    LayoutOrder = 1,
                })
                cellButton(rowFrame, L("shift." .. shift.Id) .. " \u{203A}", "info", SHIFT_W, 2, function()
                    ctx.action("setShift", { id = employee.Id, shift = nextShift.Id })
                end)
                for day = 1, 7 do
                    local off = employee.DaysOff[day]
                    cellButton(rowFrame, if off then "\u{D7}" else "\u{2713}", if off then "bad" else "good", DAY_W, 2 + day, function()
                        ctx.action("toggleDayOff", { id = employee.Id, day = day })
                    end)
                end
                cellButton(rowFrame, (if employee.AreaId then L("area." .. employee.AreaId) else L("employees.no_area")) .. " \u{203A}", nil, AREA_W, 10, function()
                    ctx.action("cycleArea", { id = employee.Id })
                end)
                local swapText = L("shifts.swap")
                local swapTone = nil
                if swapFrom == employee.Id then
                    swapText, swapTone = L("shifts.selected"), "warn"
                elseif swapFrom then
                    swapText, swapTone = L("shifts.swap_here"), "info"
                end
                cellButton(rowFrame, swapText, swapTone, SWAP_W, 11, function()
                    if swapFrom == nil then
                        swapFrom = employee.Id
                        ctx.toast(K("shifts.swap_hint"), "info")
                        ctx.rerender()
                    elseif swapFrom == employee.Id then
                        swapFrom = nil
                        ctx.rerender()
                    else
                        local from = swapFrom
                        swapFrom = nil
                        ctx.action("swapShifts", { a = from, b = employee.Id })
                    end
                end)
            end
        end,
    }
end

return Section
