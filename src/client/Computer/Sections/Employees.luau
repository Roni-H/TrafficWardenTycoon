--!nonstrict
-- Employees: staff list (level, salary, area, performance), promotions, firing,
-- and job applicants to hire.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local Progression = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Progression"))

local L, K = Locale.get, Locale.token

local Section = { Id = "Employees", Name = K("section.Employees"), Icon = "\u{1F465}" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    local header = Ui.header(scroll, K("section.Employees"), "", 1)
    local subtitle = header:GetChildren()[2]

    local COLUMNS = {
        { Text = K("column.name"), Width = 0.16 },
        { Text = K("column.level"), Width = 0.13 },
        { Text = K("column.salary"), Width = 0.08 },
        { Text = K("column.area"), Width = 0.15 },
        { Text = K("column.performance"), Width = 0.13 },
        { Text = K("column.status"), Width = 0.1 },
        { Text = "", Width = 0.25 },
    }
    Ui.tableHeader(scroll, COLUMNS, 2)
    local list = Ui.new("Frame", {
        BackgroundTransparency = 1,
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = 3,
        Parent = scroll,
    })
    Ui.list(list, 4)

    local applicantsHeader = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 4, Parent = scroll })
    Ui.text(applicantsHeader, K("employees.applicants"), 11, {
        Size = UDim2.new(0.5, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
    })
    Ui.smallButton(applicantsHeader, K("employees.refresh"), nil, function()
        ctx.action("refreshCandidates")
    end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
    local candidates = Ui.grid(scroll, 4, 120, 10, { LayoutOrder = 5 })

    local levelTable = Ui.card(scroll, { LayoutOrder = 6 })
    Ui.sectionTitle(levelTable, K("employees.levels"), 0)
    for index, level in C.Levels do
        local args = {
            salary = Format.money(level.Salary),
            x = string.format("%.1f", level.Productivity),
            cost = Format.money(level.PromoteCost),
        }
        Ui.row(
            levelTable,
            Locale.format("{n}. {name}", { n = index, name = K("staff." .. index) }),
            K(if level.PromoteCost > 0 then "employees.level_promo" else "employees.level_info", args),
            { LayoutOrder = index }
        )
    end

    local confirmFire = nil

    return {
        render = function(s)
            subtitle.Text = L("employees.subtitle", { slots = s.EmployeeSlots, n = #s.Employees })
            Ui.clear(list)
            if #s.Employees == 0 then
                Ui.text(list, L("employees.empty"), 13, {
                    TextColor3 = T.SubText,
                    Size = UDim2.new(1, 0, 0, 30),
                })
            end
            for index, employee in s.Employees do
                local level = C.Levels[employee.Level]
                local nextLevel = C.Levels[employee.Level + 1]
                local accuracy = if employee.Tickets > 0
                    then math.floor((1 - employee.Errors / employee.Tickets) * 100 + 0.5)
                    else nil
                local buttons = {}
                if nextLevel then
                    table.insert(buttons, {
                        Text = if s.Level < nextLevel.UnlockLevel
                            then "\u{1F512} " .. L("level.n", { level = nextLevel.UnlockLevel })
                            else L("employees.promote", { amount = Format.money(nextLevel.PromoteCost) }),
                        Tone = if s.Level < nextLevel.UnlockLevel then nil else "info",
                        OnClick = function()
                            ctx.action("promote", { id = employee.Id })
                        end,
                    })
                end
                table.insert(buttons, {
                    Text = if confirmFire == employee.Id then L("common.confirm") else L("employees.fire"),
                    Tone = "bad",
                    OnClick = function()
                        if confirmFire == employee.Id then
                            confirmFire = nil
                            ctx.action("fire", { id = employee.Id })
                        else
                            confirmFire = employee.Id
                            ctx.rerender()
                        end
                    end,
                })
                Ui.tableRow(list, {
                    { Text = employee.Name, Width = 0.16, Bold = true },
                    { Text = employee.Level .. ". " .. L("staff." .. employee.Level), Width = 0.13, Color = T.SubText },
                    { Text = Format.money(level.Salary), Width = 0.08 },
                    {
                        Width = 0.15,
                        Buttons = { {
                            Text = (if employee.AreaId then L("area." .. employee.AreaId) else L("employees.no_area")) .. " \u{203A}",
                            OnClick = function()
                                ctx.action("cycleArea", { id = employee.Id })
                            end,
                        } },
                    },
                    {
                        Text = L("employees.tickets", { n = employee.Tickets }) .. (if accuracy then " \u{b7} " .. L("common.percent", { n = accuracy }) else ""),
                        Width = 0.13,
                        Color = if accuracy and accuracy < 85 then T.Amber else T.Text,
                    },
                    {
                        Width = 0.1,
                        Badge = if employee.OnShift
                            then { Text = L("employees.on_shift"), Tone = "good" }
                            else { Text = L("employees.off"), Tone = "none" },
                    },
                    { Width = 0.25, Buttons = buttons },
                }, nil, { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 40) })
            end

            Ui.clear(candidates)
            if #s.Candidates == 0 then
                Ui.text(candidates, L("employees.no_applicants"), 12, { TextColor3 = T.SubText })
            end
            for _, candidate in s.Candidates do
                local level = C.Levels[candidate.Level]
                local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Parent = candidates })
                Ui.corner(card, 12)
                Ui.stroke(card)
                Ui.padding(card, 10)
                Ui.list(card, 4)
                Ui.text(card, "\u{1F464}  " .. candidate.Name, 13, { Font = Enum.Font.GothamBold, LayoutOrder = 1 })
                Ui.text(card, L("staff." .. candidate.Level) .. "  \u{b7}  " .. Format.money(level.Salary) .. " / h", 11, {
                    TextColor3 = T.SubText,
                    LayoutOrder = 2,
                })
                Ui.text(card, L("employees.hire_fee", { amount = Format.money(level.HireFee) }), 11, { TextColor3 = T.SubText, LayoutOrder = 3 })
                local unlockLevel = math.max(level.UnlockLevel, Progression.firstCapacityLevel("Employees"))
                local open = s.Level >= unlockLevel
                Ui.button(card, if open then L("employees.hire") else "\u{1F512} " .. L("level.n", { level = unlockLevel }), function()
                    ctx.action("hire", { id = candidate.Id })
                end, {
                    LayoutOrder = 4,
                    Size = UDim2.new(1, 0, 0, 30),
                    TextSize = 13,
                    BackgroundColor3 = if open then T.GreenBg else T.Tile,
                    TextColor3 = if open then T.Green else T.Muted,
                })
            end
        end,
    }
end

return Section
