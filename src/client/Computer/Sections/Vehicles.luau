--!nonstrict
-- Vehicles: company cars and vans - condition, servicing, drivers, buying and selling.
-- A car makes its driver write more tickets but wears down and costs upkeep.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Locale = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Locale"))
local L, K = Locale.get, Locale.token

local Section = { Id = "Vehicles", Name = K("section.Vehicles"), Icon = "\u{1F697}" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    Ui.header(scroll, K("section.Vehicles"), K("vehicles.subtitle"), 1)

    local typesById = {}
    for _, vehicleType in C.VehicleTypes do
        typesById[vehicleType.Id] = vehicleType
    end

    local COLUMNS = {
        { Text = K("column.vehicle"), Width = 0.2 },
        { Text = K("column.plate"), Width = 0.1 },
        { Text = K("column.condition"), Width = 0.18 },
        { Text = K("column.driver"), Width = 0.2 },
        { Text = K("column.services"), Width = 0.08 },
        { Text = "", Width = 0.24 },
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

    Ui.sectionTitle(scroll, K("vehicles.buy_title"), 4)
    local shop = Ui.grid(scroll, 3, 150, 12, { LayoutOrder = 5 })
    local buyButtons = {}
    for _, vehicleType in C.VehicleTypes do
        local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Parent = shop })
        Ui.corner(card, 12)
        Ui.stroke(card)
        Ui.padding(card, 12)
        Ui.list(card, 4)
        Ui.text(card, (if vehicleType.Kind == "Van" then "\u{1F690}  " else "\u{1F697}  ") .. vehicleType.Name, 15, {
            Font = Enum.Font.GothamBold,
            LayoutOrder = 1,
        })
        Ui.row(card, K("vehicles.type"), K("vehicle.kind." .. vehicleType.Kind), { LayoutOrder = 2 })
        Ui.row(card, K("vehicles.efficiency"), K("common.percent", { n = string.format("+%d", math.round(vehicleType.Bonus * 100)) }), { LayoutOrder = 3 }).TextColor3 = T.Green
        Ui.row(card, K("vehicles.upkeep"), Format.money(vehicleType.Upkeep) .. " / h", { LayoutOrder = 4 })
        buyButtons[vehicleType] = Ui.button(card, "", function()
            ctx.action("buyVehicle", { typeId = vehicleType.Id })
        end, { LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 30), TextSize = 13, BackgroundColor3 = T.BlueBg, TextColor3 = T.Blue })
    end

    local confirmSell = nil

    return {
        render = function(s)
            for vehicleType, button in buyButtons do
                local open = s.Level >= vehicleType.UnlockLevel
                button.Text = if open then L("shop.buy") .. "  \u{b7}  " .. Format.money(vehicleType.Cost) else "\u{1F512} " .. L("level.unlocks_at", { level = vehicleType.UnlockLevel })
                button.TextColor3 = if open then T.Blue else T.Muted
                button.BackgroundColor3 = if open then T.BlueBg else T.Tile
            end
            local employeeNames = {}
            for _, employee in s.Employees do
                employeeNames[employee.Id] = employee.Name
            end
            Ui.clear(list)
            if #s.Vehicles == 0 then
                Ui.text(list, L("vehicles.empty"), 13, {
                    TextColor3 = T.SubText,
                    Size = UDim2.new(1, 0, 0, 30),
                })
            end
            for index, vehicle in s.Vehicles do
                local vehicleType = typesById[vehicle.TypeId]
                local serviceCost = (100 - vehicle.Condition) * C.ServiceCostPerPoint
                local sellPrice = math.floor(vehicleType.Cost * C.SellBackRate * vehicle.Condition / 100)
                local row = Ui.tableRow(list, {
                    { Text = vehicleType.Name, Width = 0.2, Bold = true },
                    { Text = vehicle.Plate, Width = 0.1 },
                    { Text = "", Width = 0.18 },
                    {
                        Width = 0.2,
                        Buttons = { {
                            Text = (if vehicle.AssignedTo then employeeNames[vehicle.AssignedTo] or "?" else L("vehicles.no_driver")) .. " \u{203A}",
                            OnClick = function()
                                ctx.action("assignVehicle", { id = vehicle.Id })
                            end,
                        } },
                    },
                    { Text = tostring(vehicle.Services), Width = 0.08, Color = T.SubText },
                    {
                        Width = 0.24,
                        Buttons = {
                            {
                                Text = if serviceCost > 0 then L("vehicles.service", { amount = Format.money(serviceCost) }) else L("vehicles.ok"),
                                Tone = if serviceCost > 0 then "info" else nil,
                                OnClick = function()
                                    ctx.action("serviceVehicle", { id = vehicle.Id })
                                end,
                            },
                            {
                                Text = if confirmSell == vehicle.Id then L("common.sell_for", { amount = Format.money(sellPrice) }) .. "?" else L("common.sell"),
                                Tone = "bad",
                                OnClick = function()
                                    if confirmSell == vehicle.Id then
                                        confirmSell = nil
                                        ctx.action("sellVehicle", { id = vehicle.Id })
                                    else
                                        confirmSell = vehicle.Id
                                        ctx.rerender()
                                    end
                                end,
                            },
                        },
                    },
                }, nil, { LayoutOrder = index, Size = UDim2.new(1, 0, 0, 40) })
                -- Condition bar in the third column.
                local cell = row.Cell3
                local color = if vehicle.Condition < C.LowConditionWarning then T.Red
                    elseif vehicle.Condition < 60 then T.Amber
                    else T.Green
                Ui.bar(cell, vehicle.Condition / 100, color, {
                    AnchorPoint = Vector2.new(0, 0.5),
                    Position = UDim2.fromScale(0, 0.5),
                    Size = UDim2.new(1, -44, 0, 8),
                })
                Ui.text(cell, L("common.percent", { n = vehicle.Condition }), 11, {
                    AnchorPoint = Vector2.new(1, 0),
                    Position = UDim2.fromScale(1, 0),
                    Size = UDim2.new(0, 40, 1, 0),
                    Font = Enum.Font.GothamBold,
                    TextColor3 = color,
                    TextXAlignment = Enum.TextXAlignment.Right,
                })
            end
        end,
    }
end

return Section
