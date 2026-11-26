--!nonstrict
-- Areas: enforcement areas - open new ones, see difficulty, tickets and income per area
-- and which employees work there (assign them in Employees or Shifts).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local Section = { Id = "Areas", Name = K("section.Areas"), Icon = "\u{1F5FA}\u{FE0F}" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 22, 26)
    Ui.header(scroll, K("section.Areas"), K("areas.subtitle"), 1)
    local grid = Ui.grid(scroll, 2, 228, 12, { LayoutOrder = 2 })

    return {
        render = function(s)
            Ui.clear(grid)
            for _, area in C.Areas do
                local state = s.Areas[area.Id]
                local unlocked = state and state.Unlocked
                local names = {}
                for _, employee in s.Employees do
                    if employee.AreaId == area.Id then
                        table.insert(names, employee.Name)
                    end
                end

                local card = Ui.new("Frame", {
                    BackgroundColor3 = if unlocked then T.Card else Color3.fromRGB(20, 20, 23),
                    BorderSizePixel = 0,
                    Parent = grid,
                })
                Ui.corner(card, 16)
                Ui.stroke(card, if unlocked then T.CardStroke else Color3.fromRGB(40, 40, 44))
                Ui.padding(card, 12)
                Ui.list(card, 4)

                local top = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = 1, Parent = card })
                Ui.text(top, L("area." .. area.Id), 17, { Font = Enum.Font.GothamBold, Size = UDim2.new(0.6, 0, 1, 0) })
                Ui.badge(top, if unlocked then L("areas.open") else L("areas.locked"), if unlocked then "good" else "none", {
                    AnchorPoint = Vector2.new(1, 0.5),
                    Position = UDim2.fromScale(1, 0.5),
                })
                Ui.row(card, L("areas.difficulty"), Ui.stars(area.Difficulty), { LayoutOrder = 2 }).TextColor3 = T.Amber
                Ui.row(card, L("areas.spots"), tostring(area.ParkingSpots), { LayoutOrder = 3 })
                Ui.row(card, L("areas.multiplier"), string.format("x%.2f", area.IncomeMultiplier), { LayoutOrder = 4 })
                if unlocked then
                    Ui.row(card, L("areas.results"), string.format("%d  \u{b7}  %s", state.Tickets, Format.money(state.Income)), { LayoutOrder = 5 })
                    Ui.row(card, L("section.Employees"), string.format("%d / %d", #names, area.Capacity), { LayoutOrder = 6 })
                    Ui.text(card, if #names > 0 then table.concat(names, ", ") else L("areas.nobody"), 11, {
                        TextColor3 = T.SubText,
                        Size = UDim2.new(1, 0, 0, 28),
                        LayoutOrder = 7,
                    })
                else
                    Ui.row(card, L("areas.capacity"), tostring(area.Capacity), { LayoutOrder = 5 })
                    local levelOk = s.Level >= area.UnlockLevel
                    local canBuy = levelOk and s.Balance >= area.UnlockCost
                    local label = if levelOk then L("areas.unlock") else "\u{1F512} " .. L("level.n", { level = area.UnlockLevel })
                    Ui.button(card, label .. "  \u{b7}  " .. Format.money(area.UnlockCost), function()
                        ctx.action("unlockArea", { id = area.Id })
                    end, {
                        LayoutOrder = 6,
                        Size = UDim2.new(1, 0, 0, 34),
                        BackgroundColor3 = if canBuy then T.BlueBg else T.Tile,
                        TextColor3 = if canBuy then T.Blue else T.Muted,
                    })
                end
            end
        end,
    }
end

return Section
