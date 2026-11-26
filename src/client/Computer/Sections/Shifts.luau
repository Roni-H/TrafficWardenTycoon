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
    Ui.padding(scroll, 18, 20)
    local header = Ui.header(scroll, K("section.Shifts"), "", 1)
    local subtitle = header:GetChildren()[2]

    local shiftIndex = {}
    for index, shift in C.Shifts do
        shiftIndex[shift.Id] = index
    end

    Ui.sectionTitle(scroll, K("shifts.roster"), 2)
    local roster = Ui.grid(scroll, 3, 150, 12, { LayoutOrder = 3 })

    Ui.sectionTitle(scroll, K("shifts.employees_hint"), 4)
    local columns = {
        { Text = K("column.name"), Width = 0.18 },
        { Text = K("column.shift"), Width = 0.15 },
    }
    for day = 1, 7 do
        table.insert(columns, { Text = K("weekday.short." .. day), Width = 0.05, Align = "Center" })
    end
    table.insert(columns, { Text = K("column.area"), Width = 0.17 })
    table.insert(columns, { Text = K("column.swap"), Width = 0.15 })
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
            subtitle.Text = L("shifts.subtitle", {
                clock = ctx.clockText(clock),
                shift = if currentShift then L("shift." .. currentShift.Id) else "-",
                n = C.DayLengthMinutes,
            })

            Ui.clear(roster)
            for _, shift in C.Shifts do
                local active = currentShift == shift
                local card = Ui.new("Frame", { BackgroundColor3 = if active then T.BlueBg else T.Card, BorderSizePixel = 0, Parent = roster })
                Ui.corner(card, 12)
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
                local row = {
                    { Text = employee.Name, Width = 0.18, Bold = true },
                    {
                        Width = 0.15,
                        Buttons = { {
                            Text = L("shift." .. shift.Id) .. " \u{203A}",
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
                            Text = if off then "\u{D7}" else "\u{2713}",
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
                        Text = (if employee.AreaId then L("area." .. employee.AreaId) else L("employees.no_area")) .. " \u{203A}",
                        OnClick = function()
                            ctx.action("cycleArea", { id = employee.Id })
                        end,
                    } },
                })
                local swapText = L("shifts.swap")
                local swapTone = nil
                if swapFrom == employee.Id then
                    swapText, swapTone = L("shifts.selected"), "warn"
                elseif swapFrom then
                    swapText, swapTone = L("shifts.swap_here"), "info"
                end
                table.insert(row, {
                    Width = 0.15,
                    Buttons = { {
                        Text = swapText,
                        Tone = swapTone,
                        OnClick = function()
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
                        end,
                    } },
                })
                Ui.tableRow(list, row, nil, { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 38) })
            end
        end,
    }
end

return Section
