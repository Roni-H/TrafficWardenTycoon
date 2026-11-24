--!nonstrict
-- Ty\u{f6}ntekij\u{e4}t: staff list (level, salary, area, performance), promotions, firing,
-- and job applicants to hire.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Progression = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Progression"))

local Section = { Id = "Employees", Name = "Ty\u{f6}ntekij\u{e4}t", Icon = "\u{1F465}" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    local header = Ui.header(scroll, "Ty\u{f6}ntekij\u{e4}t", "", 1)
    local subtitle = header:GetChildren()[2]

    local areaNames = {}
    for _, area in C.Areas do
        areaNames[area.Id] = area.Name
    end
    local shiftNames = {}
    for _, shift in C.Shifts do
        shiftNames[shift.Id] = shift.Name
    end

    local COLUMNS = {
        { Text = "NIMI", Width = 0.16 },
        { Text = "TASO", Width = 0.13 },
        { Text = "PALKKA / H", Width = 0.08 },
        { Text = "TY\u{d6}ALUE", Width = 0.15 },
        { Text = "SUORITUS", Width = 0.13 },
        { Text = "TILA", Width = 0.1 },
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
    Ui.text(applicantsHeader, "TY\u{d6}NHAKIJAT", 11, {
        Size = UDim2.new(0.5, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
    })
    Ui.smallButton(applicantsHeader, "Uudet hakijat", nil, function()
        ctx.action("refreshCandidates")
    end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
    local candidates = Ui.grid(scroll, 4, 120, 10, { LayoutOrder = 5 })

    local levelTable = Ui.card(scroll, { LayoutOrder = 6 })
    Ui.sectionTitle(levelTable, "TASOT JA PALKAT", 0)
    for index, level in C.Levels do
        Ui.row(levelTable, index .. ". " .. level.Name, string.format(
            "%s / h  \u{b7}  tehokkuus x%.1f%s",
            Format.money(level.Salary),
            level.Productivity,
            if level.PromoteCost > 0 then "  \u{b7}  ylennys " .. Format.money(level.PromoteCost) else ""
        ), { LayoutOrder = index })
    end

    local confirmFire = nil

    return {
        render = function(s)
            subtitle.Text = string.format("Enint\u{e4}\u{e4}n %d ty\u{f6}ntekij\u{e4}\u{e4}, nyt %d  \u{b7}  Palkat maksetaan jokaiselta vuorotunnilta", Progression.capacity("Employees", s.Level), #s.Employees)
            Ui.clear(list)
            if #s.Employees == 0 then
                Ui.text(list, "Ei ty\u{f6}ntekij\u{f6}it\u{e4}. Palkkaa ensimm\u{e4}inen valvoja alta.", 13, {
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
                            then "\u{1F512} Taso " .. nextLevel.UnlockLevel
                            else "Ylenn\u{e4} " .. Format.money(nextLevel.PromoteCost),
                        Tone = if s.Level < nextLevel.UnlockLevel then nil else "info",
                        OnClick = function()
                            ctx.action("promote", { id = employee.Id })
                        end,
                    })
                end
                table.insert(buttons, {
                    Text = if confirmFire == employee.Id then "Varmista?" else "Irtisano",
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
                    { Text = employee.Level .. ". " .. level.Name, Width = 0.13, Color = T.SubText },
                    { Text = Format.money(level.Salary), Width = 0.08 },
                    {
                        Width = 0.15,
                        Buttons = { {
                            Text = (if employee.AreaId then areaNames[employee.AreaId] else "Ei aluetta") .. " \u{203A}",
                            OnClick = function()
                                ctx.action("cycleArea", { id = employee.Id })
                            end,
                        } },
                    },
                    {
                        Text = employee.Tickets .. " sakkoa" .. (if accuracy then " \u{b7} " .. accuracy .. " %" else ""),
                        Width = 0.13,
                        Color = if accuracy and accuracy < 85 then T.Amber else T.Text,
                    },
                    {
                        Width = 0.1,
                        Badge = if employee.OnShift
                            then { Text = "VUOROSSA", Tone = "good" }
                            else { Text = "VAPAALLA", Tone = "none" },
                    },
                    { Width = 0.25, Buttons = buttons },
                }, nil, { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 40) })
            end

            Ui.clear(candidates)
            if #s.Candidates == 0 then
                Ui.text(candidates, "Ei hakijoita.", 12, { TextColor3 = T.SubText })
            end
            for _, candidate in s.Candidates do
                local level = C.Levels[candidate.Level]
                local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Parent = candidates })
                Ui.corner(card, 12)
                Ui.stroke(card)
                Ui.padding(card, 10)
                Ui.list(card, 4)
                Ui.text(card, "\u{1F464}  " .. candidate.Name, 13, { Font = Enum.Font.GothamBold, LayoutOrder = 1 })
                Ui.text(card, level.Name .. "  \u{b7}  " .. Format.money(level.Salary) .. " / h", 11, {
                    TextColor3 = T.SubText,
                    LayoutOrder = 2,
                })
                Ui.text(card, "Rekrytointi " .. Format.money(level.HireFee), 11, { TextColor3 = T.SubText, LayoutOrder = 3 })
                local unlockLevel = math.max(level.UnlockLevel, Progression.firstCapacityLevel("Employees"))
                local open = s.Level >= unlockLevel
                Ui.button(card, if open then "Palkkaa" else "\u{1F512} Taso " .. unlockLevel, function()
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
