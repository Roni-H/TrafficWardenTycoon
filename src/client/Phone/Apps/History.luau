--!nonstrict
-- History: every inspection and ticket of this shift, newest first. Tap to reopen a car.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local App = {
    Id = "History",
    Name = K("app.History.name"),
    Icon = "\u{1F4CB}",
    Color = Color3.fromRGB(22, 150, 136),
    Title = K("app.History.title"),
}

local KINDS = {
    check = { "history.check", "info" },
    ticket = { "history.ticket", "good" },
    rejected = { "status.rejected", "bad" },
}

function App.build(page, ctx)
    local Ui, State = ctx.Ui, ctx.State
    local T = Ui.Theme
    local scroll = Ui.scroll(page)

    local empty = Ui.emptyState(scroll, "\u{1F4CB}", K("history.empty"))
    empty.LayoutOrder = 0
    local rows = {}

    local function rebuild()
        for _, row in rows do
            row:Destroy()
        end
        table.clear(rows)
        empty.Visible = #State.History == 0

        for index, entry in State.History do
            local kind = KINDS[entry.Kind] or KINDS.check
            local fg = Ui.tone(kind[2])
            local row = Ui.new("TextButton", {
                BackgroundColor3 = T.Card,
                BorderSizePixel = 0,
                AutoButtonColor = true,
                Text = "",
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
                LayoutOrder = index,
                Parent = scroll,
            })
            Ui.corner(row, 10)
            Ui.stroke(row, fg:Lerp(T.Card, 0.55))
            Ui.padding(row, 9, 12)
            Ui.list(row, 3)

            local top = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 20), Parent = row })
            Ui.text(top, entry.Time .. "   " .. entry.Plate, 14, {
                Size = UDim2.new(0.62, 0, 1, 0),
                Font = Enum.Font.GothamBold,
                TextWrapped = false,
            })
            Ui.badge(top, L(kind[1]), kind[2], {
                AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.fromScale(1, 0.5),
            })
            Ui.text(row, Locale.resolve(entry.Text), 11, {
                TextColor3 = T.SubText,
                Size = UDim2.new(1, 0, 0, 0),
                AutomaticSize = Enum.AutomaticSize.Y,
            })
            row.Activated:Connect(function()
                if State.lookup(entry.Plate) then
                    ctx.openApp("ParkingControl")
                else
                    ctx.toast(K("phone.car_gone"), "bad")
                end
            end)
            table.insert(rows, row)
        end
    end

    State.Changed:Connect(function()
        if page.Visible then
            rebuild()
        end
    end)
    rebuild()

    return { onShow = rebuild }
end

return App
