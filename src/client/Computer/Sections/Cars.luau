--!nonstrict
--[[
    Cars: the warden's own patrol cars. Buy one, put it in use, and make it yours with paint,
    underglow and rims (Shared/Gear Paints / Glows / Rims; GearService puts them on the car
    the next time it is called, or at once if it is out). The HUD's Cars button opens this.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))
local Gear = require(Shared:WaitForChild("Gear"))

local Client = script.Parent.Parent.Parent
local ClientState = require(Client:WaitForChild("Util"):WaitForChild("ClientState"))
local UiBus = require(Client:WaitForChild("Util"):WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

local Section = { Id = "Cars", Name = K("section.Cars"), Icon = "\u{1F3CE}\u{FE0F}" }

local TOP_SPEED = 140

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 22, 26) -- the window's title bar shows the name

    -- The car in use ---------------------------------------------------------------------
    local current = Ui.card(scroll, { LayoutOrder = 2 })
    Ui.text(current, K("cars.current"), 12, { Font = Enum.Font.GothamBold, TextColor3 = T.Muted, LayoutOrder = 1 })
    local currentName = Ui.text(current, "", 22, { Font = Enum.Font.GothamBlack, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = 2 })
    local currentStats = Ui.text(current, "", 13, { TextColor3 = T.SubText, LayoutOrder = 3 })
    local _, speedFill = Ui.bar(current, 0, T.Accent, { Size = UDim2.new(1, 0, 0, 8), LayoutOrder = 4 })
    local callButton = Ui.button(current, K("cars.call"), function()
        UiBus.call("CallCar")
    end, { Variant = "primary", LayoutOrder = 5, Size = UDim2.new(0, 260, 0, 44) })
    Ui.text(current, K("cars.custom_hint"), 12, { TextColor3 = T.Muted, LayoutOrder = 6 })

    local cards = {}
    local function itemButton(frame, item, order)
        local button = Ui.button(frame, "", function()
            local owned = ClientState.get("Owned") or {}
            if Gear.isOwned(owned, item.Id) then
                ctx.action("equipGear", { id = item.Id })
            elseif item.Pass then
                UiBus.call("OpenStore", "Passes") -- comes with a game pass
            elseif item.Exclusive == "UltraPack" then
                UiBus.call("OpenStore", "Featured") -- comes with the Ultra Pack
            else
                ctx.action("buyGear", { id = item.Id })
            end
        end, { LayoutOrder = order, Size = UDim2.new(1, 0, 0, 42), TextSize = 14 })
        return button
    end

    -- Patrol cars --------------------------------------------------------------------------
    Ui.sectionTitle(scroll, K("cars.patrol"), 3)
    local carGrid = Ui.grid(scroll, 3, 214, 12, { LayoutOrder = 4 })
    for index, car in Gear.Cars do
        local frame = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = index, Parent = carGrid })
        Ui.corner(frame, 16)
        local stroke = Ui.stroke(frame)
        Ui.padding(frame, 14)
        Ui.list(frame, 5)
        Ui.fit(Ui.text(frame, Locale.format("{icon}  {name}", { icon = car.Icon, name = K("gear." .. car.Id) }), 17, {
            Font = Enum.Font.GothamBold,
            TextWrapped = false,
            LayoutOrder = 1,
        }))
        if car.Super then
            Ui.badge(frame, "\u{2728} " .. L("cars.super"), "warn", { LayoutOrder = 2 })
        else
            Ui.text(frame, string.rep("\u{2605}", car.Kit) .. string.rep("\u{2606}", 5 - car.Kit), 14, { TextColor3 = T.Accent, LayoutOrder = 2 })
        end
        local speed = Ui.row(frame, K("gear.speed"), tostring(car.MaxSpeed), { LayoutOrder = 3 })
        speed.TextColor3 = T.Green
        Ui.bar(frame, car.MaxSpeed / TOP_SPEED, T.Green, { Size = UDim2.new(1, 0, 0, 6), LayoutOrder = 4 })
        cards[car.Id] = { Item = car, Stroke = stroke, Button = itemButton(frame, car, 6) }
    end

    -- Looks: paint, underglow, rims -----------------------------------------------------------
    local function looks(title, order, list, swatch)
        Ui.sectionTitle(scroll, title, order)
        local grid = Ui.grid(scroll, 4, 170, 10, { LayoutOrder = order + 1 })
        for index, item in list do
            local frame = Ui.new("Frame", { BackgroundColor3 = T.Card, BorderSizePixel = 0, LayoutOrder = index, Parent = grid })
            Ui.corner(frame, 14)
            local stroke = Ui.stroke(frame)
            Ui.padding(frame, 10)
            Ui.list(frame, 5)
            swatch(frame, item)
            Ui.fit(Ui.text(frame, K("gear." .. item.Id), 14, { Font = Enum.Font.GothamBold, TextWrapped = false, LayoutOrder = 2 }))
            cards[item.Id] = { Item = item, Stroke = stroke, Button = itemButton(frame, item, 3) }
        end
    end
    local function colorSwatch(frame, item, shape)
        local box = Ui.new("Frame", { BackgroundColor3 = Color3.fromRGB(12, 13, 18), BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 54), LayoutOrder = 1, Parent = frame })
        Ui.corner(box, 10)
        local fill = Ui.new("Frame", {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = if shape == "bar" then UDim2.new(0.8, 0, 0, 10) elseif shape == "ring" then UDim2.fromOffset(38, 38) else UDim2.new(0.7, 0, 0, 30),
            BackgroundColor3 = item.Color or Color3.fromRGB(255, 214, 40),
            BorderSizePixel = 0,
            Parent = box,
        })
        Ui.corner(fill, if shape == "ring" then 19 else 8)
        if shape == "ring" then
            Ui.stroke(fill, Color3.fromRGB(20, 20, 24), 6)
        end
        if item.Rainbow then
            local points = {}
            for i = 0, 6 do
                table.insert(points, ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(i / 7, 0.8, 1)))
            end
            fill.BackgroundColor3 = Color3.new(1, 1, 1)
            Ui.new("UIGradient", { Color = ColorSequence.new(points), Parent = fill })
        elseif item.Stock or item.None then
            fill.BackgroundColor3 = if item.None then T.Tile else (if shape == "ring" then Color3.fromRGB(60, 62, 70) else Color3.fromRGB(255, 214, 40))
            if item.None then
                Ui.text(fill, "\u{2014}", 14, { Size = UDim2.fromScale(1, 1), TextColor3 = T.Muted, TextXAlignment = Enum.TextXAlignment.Center })
            end
        end
        if item.Material == "Metal" or item.Material == "Foil" then
            Ui.sheen(fill, 0.45)
        end
        if shape == "bar" and not item.None then
            local glow = Ui.stroke(fill, item.Color or Color3.new(1, 1, 1), 3)
            glow.Transparency = 0.5
        end
    end
    looks(K("cars.paint"), 10, Gear.Paints, function(frame, item)
        colorSwatch(frame, item, "body")
    end)
    looks(K("cars.glow"), 20, Gear.Glows, function(frame, item)
        colorSwatch(frame, item, "bar")
    end)
    looks(K("cars.rims"), 30, Gear.Rims, function(frame, item)
        colorSwatch(frame, item, "ring")
    end)

    local function paint(s)
        local owned = ClientState.get("Owned") or {}
        local equipped = ClientState.get("Equipped") or {}
        for id, card in cards do
            local item = card.Item
            local inUse = if item.Slot == "Car" then (equipped.Car and Gear.byId[equipped.Car]) else Gear.equippedIn(equipped, item.Slot)
            local isEquipped = inUse ~= nil and inUse.Id == id
            local has = Gear.isOwned(owned, id)
            local background, color = T.Tile, T.Muted
            if isEquipped then
                card.Button.Text = "\u{2713} " .. L("shop.in_use")
                color = T.Green
            elseif s.Level < (item.Level or 1) then
                card.Button.Text = "\u{1F512} " .. L("level.n", { level = item.Level })
            elseif has then
                card.Button.Text = L("shop.use")
                background, color = T.BlueBg, T.Blue
            elseif item.Pass then
                card.Button.Text = "\u{1F6D2} " .. L("store." .. item.Pass .. ".name")
                background, color = Color3.fromRGB(70, 52, 10), Color3.fromRGB(255, 205, 60)
            elseif item.Exclusive then
                -- not sold for money: say where it comes from
                card.Button.Text = "\u{1F512} " .. L("gear.exclusive_" .. string.lower(item.Exclusive))
            else
                card.Button.Text = L("shop.buy") .. "  \u{b7}  " .. Format.money(item.Cost)
                if s.Balance >= item.Cost then
                    background, color = T.GreenBg, T.Green
                end
            end
            card.Button.BackgroundColor3 = background
            card.Button.TextColor3 = color
            card.Stroke.Color = if isEquipped then T.Green else T.CardStroke
        end
        local car = equipped.Car and Gear.byId[equipped.Car]
        if car then
            currentName.Text = car.Icon .. "  " .. L("gear." .. car.Id)
            local paintItem, glowItem, rimsItem = Gear.equippedIn(equipped, "Paint"), Gear.equippedIn(equipped, "Glow"), Gear.equippedIn(equipped, "Rims")
            currentStats.Text = string.format("%s %d  \u{b7}  %s  \u{b7}  %s  \u{b7}  %s", L("gear.speed"), car.MaxSpeed, L("gear." .. paintItem.Id), L("gear." .. glowItem.Id), L("gear." .. rimsItem.Id))
            speedFill.Size = UDim2.fromScale(car.MaxSpeed / TOP_SPEED, 1)
            callButton.Visible = true
        else
            currentName.Text = "\u{1F6B6}  " .. L("cars.none")
            currentStats.Text = ""
            speedFill.Size = UDim2.fromScale(0, 1)
            callButton.Visible = false
        end
    end

    local lastSnapshot
    for _, key in { "Owned", "Equipped" } do
        ClientState.observe(key, function()
            if lastSnapshot then
                paint(lastSnapshot)
            end
        end)
    end
    return {
        render = function(s)
            lastSnapshot = s
            paint(s)
        end,
    }
end

return Section
