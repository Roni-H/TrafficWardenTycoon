--!nonstrict
-- Ty\u{f6}vuorot: today's roster per shift, each employee's shift, days off and area,
-- and swapping two employees' shifts.

local Section = { Id = "Shifts", Name = "Ty\u{f6}vuorot", Icon = "\u{1F4C5}" }

function Section.build(page, ctx)
    local Ui, Config = ctx.Ui, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    local header = Ui.header(scroll, "Ty\u{f6}vuorot", "", 1)
    local subtitle = header:GetChildren()[2]

    local areaNames = {}
    for _, area in C.Areas do
        areaNames[area.Id] = area.Name
    end
    local shiftIndex = {}
    for index, shift in C.Shifts do
        shiftIndex[shift.Id] = index
    end

    Ui.sectionTitle(scroll, "P\u{c4}IVITT\u{c4}INEN TY\u{d6}VUOROLISTA", 2)
    local roster = Ui.grid(scroll, 3, 150, 12, { LayoutOrder = 3 })

    Ui.sectionTitle(scroll, "TY\u{d6}NTEKIJ\u{c4}T  \u{b7}  vapaap\u{e4}iv\u{e4}t punaisella, napauta vaihtaaksesi", 4)
    local columns = {
        { Text = "NIMI", Width = 0.18 },
        { Text = "VUORO", Width = 0.15 },
    }
    for _, day in C.Weekdays do
        table.insert(columns, { Text = day, Width = 0.05, Align = "Center" })
    end
    table.insert(columns, { Text = "ALUE", Width = 0.17 })
    table.insert(columns, { Text = "VAIHDA", Width = 0.15 })
    Ui.tableHeader(scroll, columns, 5)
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
            subtitle.Text = string.format(
                "Pelikello %s  \u{b7}  Nyt: %s  \u{b7}  Yksi p\u{e4}iv\u{e4} = %d min",
                ctx.clockText(clock),
                currentShift and currentShift.Name or "-",
                C.DayLengthMinutes
            )

            Ui.clear(roster)
            for _, shift in C.Shifts do
                local active = currentShift == shift
                local card = Ui.new("Frame", { BackgroundColor3 = if active then T.BlueBg else T.Card, BorderSizePixel = 0, Parent = roster })
                Ui.corner(card, 12)
                Ui.stroke(card, if active then T.Blue else T.CardStroke)
                Ui.padding(card, 12)
                Ui.list(card, 4)
                Ui.text(card, string.format("%s  %02d-%02d", shift.Name, shift.Start, shift.End), 14, {
                    Font = Enum.Font.GothamBold,
                    LayoutOrder = 0,
                    TextColor3 = if active then T.Blue else T.Text,
                })
                local count = 0
                for _, employee in s.Employees do
                    if employee.Shift == shift.Id then
                        count += 1
                        local off = employee.DaysOff[clock.Weekday]
                        Ui.text(card, (if off then "\u{25CB} " else "\u{25CF} ") .. employee.Name .. (if off then "  (vapaa)" else ""), 12, {
                            TextColor3 = if off then T.Muted elseif active then T.Green else T.Text,
                            LayoutOrder = count,
                        })
                    end
                end
                if count == 0 then
                    Ui.text(card, "Ei ty\u{f6}ntekij\u{f6}it\u{e4}", 12, { TextColor3 = T.Muted, LayoutOrder = 1 })
                end
            end

            Ui.clear(list)
            if #s.Employees == 0 then
                Ui.text(list, "Ei ty\u{f6}ntekij\u{f6}it\u{e4}. Palkkaa heit\u{e4} Ty\u{f6}ntekij\u{e4}t-osiossa.", 13, {
                    TextColor3 = T.SubText,
                    Size = UDim2.new(1, 0, 0, 30),
                })
            end
            for index, employee in s.Employees do
                local shift = C.Shifts[shiftIndex[employee.Shift] or 1]
                local nextShift = C.Shifts[(shiftIndex[employee.Shift] or 1) % #C.Shifts + 1]
                local row = {
                    { Text = employee.Name, Width = 0.18, Bold = true },
                    {
                        Width = 0.15,
                        Buttons = { {
                            Text = shift.Name .. " \u{203A}",
                            Tone = "info",
                            OnClick = function()
                                ctx.action("setShift", { id = employee.Id, shift = nextShift.Id })
                            end,
                        } },
                    },
                }
                for day = 1, 7 do
                    local off = employee.DaysOff[day]
                    table.insert(row, {
                        Width = 0.05,
                        Buttons = { {
                            Text = if off then "V" else "\u{2713}",
                            Tone = if off then "bad" else "good",
                            OnClick = function()
                                ctx.action("toggleDayOff", { id = employee.Id, day = day })
                            end,
                        } },
                    })
                end
                table.insert(row, {
                    Width = 0.17,
                    Buttons = { {
                        Text = (if employee.AreaId then areaNames[employee.AreaId] else "Ei aluetta") .. " \u{203A}",
                        OnClick = function()
                            ctx.action("cycleArea", { id = employee.Id })
                        end,
                    } },
                })
                local swapText = "Vaihda"
                local swapTone = nil
                if swapFrom == employee.Id then
                    swapText, swapTone = "Valittu", "warn"
                elseif swapFrom then
                    swapText, swapTone = "Vaihda t\u{e4}h\u{e4}n", "info"
                end
                table.insert(row, {
                    Width = 0.15,
                    Buttons = { {
                        Text = swapText,
                        Tone = swapTone,
                        OnClick = function()
                            if swapFrom == nil then
                                swapFrom = employee.Id
                                ctx.toast("Valitse ty\u{f6}ntekij\u{e4}, jonka kanssa vuoro vaihdetaan", "info")
                                ctx.rerender()
                            elseif swapFrom == employee.Id then
                                swapFrom = nil
                                ctx.rerender()
                            else
                                local from = swapFrom
                                swapFrom = nil
                                ctx.action("swapShifts", { a = from, b = employee.Id })
                            end
                        end,
                    } },
                })
                Ui.tableRow(list, row, nil, { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 38) })
            end
        end,
    }
end

return Section
