--!nonstrict
-- Ajoneuvot: company cars and vans - condition, servicing, drivers, buying and selling.
-- A car makes its driver write more tickets but wears down and costs upkeep.

local Section = { Id = "Vehicles", Name = "Ajoneuvot", Icon = "\u{1F697}" }

function Section.build(page, ctx)
    local Ui, Format, Config = ctx.Ui, ctx.Format, ctx.Config
    local C = Config.Company
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 18, 20)
    Ui.header(scroll, "Ajoneuvot", "Yrityksen autot ja pakettiautot. Kuljettaja kirjoittaa enemm\u{e4}n sakkoja.", 1)

    local typesById = {}
    for _, vehicleType in C.VehicleTypes do
        typesById[vehicleType.Id] = vehicleType
    end

    local COLUMNS = {
        { Text = "AJONEUVO", Width = 0.2 },
        { Text = "REKISTERI", Width = 0.1 },
        { Text = "KUNTO", Width = 0.18 },
        { Text = "KULJETTAJA", Width = 0.2 },
        { Text = "HUOLLOT", Width = 0.08 },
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

    Ui.sectionTitle(scroll, "OSTA AJONEUVO", 4)
    local shop = Ui.grid(scroll, 3, 150, 12, { LayoutOrder = 5 })
    local buyButtons = {}
    for _, vehicleType in C.VehicleTypes do
        local card = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, Parent = shop })
        Ui.corner(card, 12)
        Ui.stroke(card)
        Ui.padding(card, 12)
        Ui.list(card, 4)
        Ui.text(card, (if vehicleType.Kind == "Pakettiauto" then "\u{1F690}  " else "\u{1F697}  ") .. vehicleType.Name, 15, {
            Font = Enum.Font.GothamBold,
            LayoutOrder = 1,
        })
        Ui.row(card, "Tyyppi", vehicleType.Kind, { LayoutOrder = 2 })
        Ui.row(card, "Tehokkuus", string.format("+%d %%", vehicleType.Bonus * 100), { LayoutOrder = 3 }).TextColor3 = T.Green
        Ui.row(card, "K\u{e4}ytt\u{f6}kulut", Format.money(vehicleType.Upkeep) .. " / h", { LayoutOrder = 4 })
        buyButtons[vehicleType] = Ui.button(card, "", function()
            ctx.action("buyVehicle", { typeId = vehicleType.Id })
        end, { LayoutOrder = 5, Size = UDim2.new(1, 0, 0, 30), TextSize = 13, BackgroundColor3 = T.BlueBg, TextColor3 = T.Blue })
    end

    local confirmSell = nil

    return {
        render = function(s)
            for vehicleType, button in buyButtons do
                local open = s.Level >= vehicleType.UnlockLevel
                button.Text = if open then "Osta  \u{b7}  " .. Format.money(vehicleType.Cost) else "\u{1F512} Aukeaa tasolla " .. vehicleType.UnlockLevel
                button.TextColor3 = if open then T.Blue else T.Muted
                button.BackgroundColor3 = if open then T.BlueBg else T.Tile
            end
            local employeeNames = {}
            for _, employee in s.Employees do
                employeeNames[employee.Id] = employee.Name
            end
            Ui.clear(list)
            if #s.Vehicles == 0 then
                Ui.text(list, "Yrityksell\u{e4} ei ole viel\u{e4} ajoneuvoja.", 13, {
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
                            Text = (if vehicle.AssignedTo then employeeNames[vehicle.AssignedTo] or "?" else "Ei kuljettajaa") .. " \u{203A}",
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
                                Text = if serviceCost > 0 then "Huolla " .. Format.money(serviceCost) else "Kunnossa",
                                Tone = if serviceCost > 0 then "info" else nil,
                                OnClick = function()
                                    ctx.action("serviceVehicle", { id = vehicle.Id })
                                end,
                            },
                            {
                                Text = if confirmSell == vehicle.Id then "Myy " .. Format.money(sellPrice) .. "?" else "Myy",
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
                Ui.text(cell, vehicle.Condition .. " %", 11, {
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
