--!nonstrict
-- Employees: staff list (level, salary, role, area, performance), promotions, firing,
-- and job applicants to hire. Every hire is an Office warden (at a desk) or a Field warden
-- (walks the streets in uniform, no desk needed); the role can be switched later.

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
    Ui.padding(scroll, 22, 26)
    local header = Ui.header(scroll, K("section.Employees"), "", 1)
    local subtitle = header:GetChildren()[2]

    -- One card per employee (2 per row): fixed-size buttons, so nothing squeezes or clips.
    local ROLE_ICON = { Office = "\u{1F5A5}\u{FE0F}", Field = "\u{1F6B6}" }
    local list = Ui.grid(scroll, 2, 186, 12, { LayoutOrder = 3 })

    -- A row of buttons that share the width equally. specs = { { Text, Tone?, OnClick }, ... }
    local function buttonRow(parent, specs, order)
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 38), LayoutOrder = order, Parent = parent })
        local gap = 8
        for index, spec in specs do
            local fg, bg = Ui.tone(spec.Tone or "none")
            local button = Ui.new("TextButton", {
                Position = UDim2.new((index - 1) / #specs, if index > 1 then gap / 2 else 0, 0, 0),
                Size = UDim2.new(1 / #specs, -(if #specs > 1 then gap / 2 else 0), 1, 0),
                BackgroundColor3 = if spec.Tone then bg else T.Tile,
                BorderSizePixel = 0,
                AutoButtonColor = true,
                Font = Enum.Font.GothamBold,
                Text = spec.Text,
                TextSize = 13,
                TextColor3 = if spec.Tone then fg else T.Text,
                Parent = row,
            })
            Ui.corner(button, 10)
            Ui.stroke(button, if spec.Tone then fg:Lerp(bg, 0.6) else T.CardStroke)
            Ui.new("UIPadding", { PaddingLeft = UDim.new(0, 6), PaddingRight = UDim.new(0, 6), Parent = button })
            Ui.fit(button)
            button.Activated:Connect(spec.OnClick)
        end
        return row
    end

    local applicantsHeader = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 40), LayoutOrder = 4, Parent = scroll })
    Ui.text(applicantsHeader, K("employees.applicants"), 11, {
        Size = UDim2.new(0.5, 0, 1, 0),
        Font = Enum.Font.GothamBold,
        TextColor3 = T.SubText,
    })
    Ui.smallButton(applicantsHeader, K("employees.refresh"), nil, function()
        ctx.action("refreshCandidates")
    end, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.fromScale(1, 0.5) })
    local candidates = Ui.grid(scroll, 4, 196, 12, { LayoutOrder = 5 })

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
            local fieldSlots = s.FieldSlots or Progression.capacity("Field", s.Level)
            subtitle.Text = L("employees.subtitle_roles", {
                office = s.OfficeCount or 0, slots = s.EmployeeSlots,
                field = s.FieldCount or 0, fieldSlots = fieldSlots,
            })
            Ui.clear(list)
            if #s.Employees == 0 then
                Ui.text(list, L("employees.empty"), 13, { TextColor3 = T.SubText })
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
                local role = if employee.Role == "Field" then "Field" else "Office"
                local otherRole = if role == "Field" then "Office" else "Field"
                local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = index, Parent = list })
                Ui.corner(card, 16)
                Ui.stroke(card, if employee.OnShift then T.Green:Lerp(T.Card, 0.6) else T.CardStroke)
                Ui.padding(card, 12, 14)
                Ui.list(card, 6)
                local top = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 22), LayoutOrder = 1, Parent = card })
                Ui.text(top, ROLE_ICON[role] .. "  " .. employee.Name, 16, {
                    Size = UDim2.new(1, -110, 1, 0),
                    Font = Enum.Font.GothamBold,
                    TextWrapped = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                })
                Ui.badge(top, if employee.OnShift then L("employees.on_shift") else L("employees.off"), if employee.OnShift then "good" else "none", {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.fromScale(1, 0),
                })
                Ui.text(card, string.format("%d. %s  \u{b7}  %s / h  \u{b7}  %s", employee.Level, L("staff." .. employee.Level), Format.money(level.Salary), L("role." .. role)), 12, {
                    TextColor3 = T.SubText,
                    TextWrapped = false,
                    TextTruncate = Enum.TextTruncate.AtEnd,
                    LayoutOrder = 2,
                })
                Ui.text(card, L("employees.tickets", { n = employee.Tickets }) .. (if accuracy then "  \u{b7}  " .. L("common.percent", { n = accuracy }) else ""), 12, {
                    TextColor3 = if accuracy and accuracy < 85 then T.Amber else T.Text,
                    Font = Enum.Font.GothamBold,
                    TextWrapped = false,
                    LayoutOrder = 3,
                })
                buttonRow(card, {
                    {
                        Text = "\u{21C4} " .. L("role." .. otherRole),
                        OnClick = function()
                            ctx.action("setRole", { id = employee.Id, role = otherRole })
                        end,
                    },
                    {
                        Text = "\u{1F4CD} " .. (if employee.AreaId then L("area." .. employee.AreaId) else L("employees.no_area")) .. " \u{203A}",
                        OnClick = function()
                            ctx.action("cycleArea", { id = employee.Id })
                        end,
                    },
                }, 4)
                buttonRow(card, buttons, 5)
            end

            Ui.clear(candidates)
            if #s.Candidates == 0 then
                Ui.text(candidates, L("employees.no_applicants"), 12, { TextColor3 = T.SubText })
            end
            for _, candidate in s.Candidates do
                local level = C.Levels[candidate.Level]
                local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Parent = candidates })
                Ui.corner(card, 16)
                Ui.stroke(card)
                Ui.padding(card, 12)
                Ui.list(card, 4)
                Ui.text(card, "\u{1F464}  " .. candidate.Name, 14, { Font = Enum.Font.GothamBold, LayoutOrder = 1, TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
                Ui.text(card, L("staff." .. candidate.Level) .. "  \u{b7}  " .. Format.money(level.Salary) .. " / h", 11, {
                    TextColor3 = T.SubText,
                    LayoutOrder = 2,
                })
                Ui.text(card, L("employees.hire_fee", { amount = Format.money(Progression.hireFee(candidate.Level, (s.OfficeCount or 0) + (s.FieldCount or 0))) }), 11, { TextColor3 = T.SubText, LayoutOrder = 3 })
                local unlockLevel = math.max(level.UnlockLevel, Progression.firstCapacityLevel("Employees"))
                local open = s.Level >= unlockLevel
                -- one button per role: office (needs a free desk) or field (own limit)
                for order, role in { "Office", "Field" } do
                    local free = if role == "Office" then (s.OfficeCount or 0) < s.EmployeeSlots else (s.FieldCount or 0) < fieldSlots
                    local canHire = open and free
                    Ui.button(card, if open then ROLE_ICON[role] .. " " .. L("employees.hire_as", { role = L("role." .. role) }) else "\u{1F512} " .. L("level.n", { level = unlockLevel }), function()
                        ctx.action("hire", { id = candidate.Id, role = role })
                    end, {
                        LayoutOrder = 3 + order,
                        Size = UDim2.new(1, 0, 0, 30),
                        TextSize = 13,
                        BackgroundColor3 = if canHire then T.GreenBg else T.Tile,
                        TextColor3 = if canHire then T.Green else T.Muted,
                    })
                end
            end
        end,
    }
end

return Section
