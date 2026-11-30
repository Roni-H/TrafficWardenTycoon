--!nonstrict
--[[
    Cars: the warden's own patrol cars. Buy one, put it in use, and make it yours with paint,
    underglow and rims (Shared/Gear Paints / Glows / Rims; GearService puts them on the car
    the next time it is called, or at once if it is out). The HUD's Cars button opens this.

    Layout (Computer/ShopKit): a garage panel with a picture of the car in use, its stats and
    the Call button, then pill tabs: Patrol cars (rarity-framed cards with a still picture of
    each car, top speed, power and one price button) and Paint / Underglow / Rims swatches.
    The pictures are ViewportFrames of ReplicatedStorage.Assets.CarPreviews (nothing turns).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Locale = require(Shared:WaitForChild("Locale"))
local Gear = require(Shared:WaitForChild("Gear"))

local Client = script.Parent.Parent.Parent
local ClientState = require(Client:WaitForChild("Util"):WaitForChild("ClientState"))
local UiBus = require(Client:WaitForChild("Util"):WaitForChild("UiBus"))
local CosmeticArt = require(Client:WaitForChild("Util"):WaitForChild("CosmeticArt")) -- drawn previews of the looks

local L, K = Locale.get, Locale.token
local RGB = Color3.fromRGB

local Section = { Id = "Cars", Name = K("section.Cars"), Icon = "\u{1F3CE}\u{FE0F}" }

local TOP_SPEED = 140
local TOP_TORQUE = 18500
local TABS = { "Cars", "Paint", "Glow", "Rims" }
local TAB_TEXT = { Cars = "cars.patrol", Paint = "cars.paint", Glow = "cars.glow", Rims = "cars.rims" }
local MATERIALS = { SmoothPlastic = Enum.Material.SmoothPlastic, Metal = Enum.Material.Metal, Foil = Enum.Material.Foil, Glass = Enum.Material.Glass, Neon = Enum.Material.Neon }

-- Rarity frame of a car: by top speed; cars that are never sold for money are at least Legendary.
local function rarityOf(car)
    local speed = car.MaxSpeed
    local id = if speed >= 135 then "Mythic" elseif speed >= 115 then "Legendary" elseif speed >= 90 then "UltraRare" elseif speed >= 68 then "Rare" else "Common"
    if (car.Exclusive or car.Pass) and id ~= "Mythic" then
        id = "Legendary"
    end
    return id
end

function Section.build(page, ctx)
    local Ui, Format = ctx.Ui, ctx.Format
    local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
    local T = Ui.Theme
    local scroll = Ui.scroll(page)
    Ui.padding(scroll, 20, 24) -- the window's title bar shows the name

    -- The car in use: the garage panel --------------------------------------------------------
    -- bright shop look (Computer/ShopKit "Bright theme")
    local B = Kit.Bright
    local WHITE = Color3.new(1, 1, 1)
    -- the light backdrop of a car picture in the rarity's colour
    local function stageColors(color)
        color = Kit.vivid(color)
        return ColorSequence.new(color:Lerp(WHITE, 0.4), color:Lerp(Color3.new(0, 0, 0), 0.18))
    end
    local garage, garageStroke = Kit.card(scroll, T.Accent, { Name = "Garage", Size = UDim2.new(1, 0, 0, 224), LayoutOrder = 1 })
    local stage = Ui.new("Frame", { Name = "Stage", Position = UDim2.fromOffset(14, 14), Size = UDim2.new(0.42, -14, 1, -28), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ClipsDescendants = true, Parent = garage })
    Ui.corner(stage, 12)
    local stageGradient = Ui.new("UIGradient", { Rotation = 90, Parent = stage })
    local stageStroke = Kit.ink(stage, 3)
    Kit.sunburst(stage, { Size = UDim2.fromScale(1.3, 1.3), Strength = 0.22 })
    local stageIcon = Ui.text(stage, "\u{1F6B6}", 64, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
    local info = Ui.new("Frame", { Name = "Info", BackgroundTransparency = 1, Position = UDim2.new(0.42, 18, 0, 14), Size = UDim2.new(0.58, -32, 1, -28), Parent = garage })
    Kit.note(info, K("cars.current"), 14, { TextColor3 = B.Soft, Size = UDim2.new(1, 0, 0, 16), TextWrapped = false })
    local currentName = Kit.fitText(Kit.title(info, "", 28, { Position = UDim2.fromOffset(0, 18), Size = UDim2.new(1, 0, 0, 36) }), 16)
    local currentTag = Ui.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(0, 58), Size = UDim2.new(1, 0, 0, 24), Parent = info })
    local currentLooks = Kit.fitText(Kit.note(info, "", 15, { Position = UDim2.fromOffset(0, 88), Size = UDim2.new(1, 0, 0, 20), TextWrapped = false }), 12)
    local speedRow, speedFill, speedValue = Kit.statBar(info, K("gear.speed"), "", 0, B.Yellow, { Position = UDim2.fromOffset(0, 110), Size = UDim2.new(0.48, 0, 0, 36) })
    local powerRow, powerFill, powerValue = Kit.statBar(info, K("cars.stat.power"), "", 0, B.Cyan, { Position = UDim2.new(0.52, 0, 0, 110), Size = UDim2.new(0.48, 0, 0, 36) })
    local callButton = Kit.chunky(info, K("cars.call"), B.Blue, function()
        UiBus.call("CallCar")
    end, { Name = "Call", AnchorPoint = Vector2.new(0, 1), Position = UDim2.fromScale(0, 1), Size = UDim2.new(0, 250, 0, 48), TextSize = 20 })
    local hint = Kit.caption(info, K("cars.custom_hint"), { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 264, 1, 0), Size = UDim2.new(1, -264, 0, 46), AutomaticSize = Enum.AutomaticSize.None, TextYAlignment = Enum.TextYAlignment.Center })
    local emptyText = Kit.title(info, K("cars.none"), 22, { Position = UDim2.fromOffset(0, 22), Size = UDim2.new(1, 0, 0, 90), TextWrapped = true, TextYAlignment = Enum.TextYAlignment.Top, Visible = false })

    local stageView, stageModel, stageCarId
    local function showCar(car, equipped)
        local tier = Kit.rarity(if car then rarityOf(car) else "Common")
        stageGradient.Color = stageColors(tier.Color)
        Kit.fill(garage, Kit.vivid(tier.Color))
        local id = car and car.Id or nil
        if id ~= stageCarId then
            stageCarId = id
            if stageView then
                stageView:Destroy()
                stageView, stageModel = nil, nil
            end
            Ui.clear(currentTag)
            if car then
                stageView, stageModel = Kit.carView(stage, car.Id)
                Kit.rarityTag(currentTag, rarityOf(car))
            end
            stageIcon.Text = if car then car.Icon else "\u{1F6B6}"
            stageIcon.Visible = stageView == nil
        end
        if not (car and stageModel) then
            return
        end
        -- the owner's paint and rims on the picture
        local paint, rims = Gear.equippedIn(equipped, "Paint"), Gear.equippedIn(equipped, "Rims")
        for _, part in stageModel:GetDescendants() do
            if part:IsA("BasePart") then
                local kind = part:GetAttribute("Paint")
                if kind == "Main" or kind == "Rim" then
                    if part:GetAttribute("StockColor") == nil then
                        part:SetAttribute("StockColor", part.Color)
                        part:SetAttribute("StockMaterial", part.Material.Name)
                    end
                    local item = if kind == "Main" then paint else rims
                    if item and not item.Stock and item.Color then
                        -- as GearService.customizeCar does it on the real car
                        local spoke = kind == "Rim" and part.Name == "Spoke"
                        part.Color = if spoke and item.Spoke then item.Spoke else item.Color
                        part.Material = MATERIALS[(if spoke then item.SpokeMaterial else nil) or item.Material or ""] or (if kind == "Rim" then Enum.Material.Metal else Enum.Material.SmoothPlastic)
                        part.Reflectance = item.Reflectance or 0
                    else
                        part.Color = part:GetAttribute("StockColor")
                        part.Material = Enum.Material[part:GetAttribute("StockMaterial")]
                        part.Reflectance = 0
                    end
                end
            end
        end
    end

    -- Tabs ------------------------------------------------------------------------------------
    local pages = {}
    local tabs = Kit.tabs(scroll, {
        Ids = TABS,
        Accent = T.Accent,
        Order = 2,
        Text = function(id)
            return K(TAB_TEXT[id])
        end,
        OnSelect = function(id)
            for tabId, tabPage in pages do
                tabPage.Visible = tabId == id
            end
            Kit.slideIn(pages[id])
        end,
    })
    for _, id in TABS do
        local tabPage = Ui.new("Frame", { Name = "Page_" .. id, BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, LayoutOrder = 3, Visible = false, Parent = scroll })
        Ui.list(tabPage, 12)
        pages[id] = tabPage
    end

    local cards = {}
    local function itemButton(frame, item, props)
        local button
        button = Kit.priceButton(frame, function()
            local owned = ClientState.get("Owned") or {}
            if Gear.isOwned(owned, item.Id) then
                ctx.action("equipGear", { id = item.Id })
            elseif item.Pass then
                UiBus.call("OpenStore", "Passes") -- comes with a game pass
            elseif item.Exclusive == "UltraPack" then
                UiBus.call("OpenStore", "Featured") -- comes with the Ultra Pack
            else
                local result = ctx.action("buyGear", { id = item.Id })
                if result and result.ok then
                    Kit.success(frame)
                end
            end
        end, props)
        return button
    end

    -- Patrol cars --------------------------------------------------------------------------
    local carGrid = Ui.grid(pages.Cars, 3, 326, 14, { LayoutOrder = 1 })
    for index, car in Gear.Cars do
        local rarityId = rarityOf(car)
        local tier = Kit.rarity(rarityId)
        local frame, stroke = Kit.card(carGrid, tier.Color, { LayoutOrder = index, Name = "Car_" .. car.Id })
        local picture = Ui.new("Frame", { Name = "Stage", Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 0, 132), BackgroundColor3 = Color3.new(1, 1, 1), BorderSizePixel = 0, ClipsDescendants = true, Parent = frame })
        Ui.corner(picture, 12)
        Ui.new("UIGradient", { Rotation = 90, Color = stageColors(tier.Color), Parent = picture })
        Kit.ink(picture, 2.5)
        Kit.sunburst(picture, { Size = UDim2.fromScale(1.3, 1.3), Strength = 0.22 })
        local view = Kit.carView(picture, car.Id)
        if not view then
            Ui.text(picture, car.Icon, 60, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        end
        Kit.rarityTag(picture, rarityId, { Position = UDim2.fromOffset(8, 8), ZIndex = 2 })
        if car.Super then
            Kit.ribbon(picture, Locale.format("\u{2728} {t}", { t = K("cars.super") }), B.Gold, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -8, 0, 8) })
        end
        local ownedTag = Kit.ribbon(picture, K("cars.owned"), B.Green, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 1, -8), Rotation = -4, Visible = false })
        Kit.fitText(Kit.title(frame, K("gear." .. car.Id), 20, { Position = UDim2.fromOffset(14, 146), Size = UDim2.new(1, -28, 0, 26), TextXAlignment = Enum.TextXAlignment.Center }), 13)
        Kit.statBar(frame, K("gear.speed"), tostring(car.MaxSpeed), car.MaxSpeed / TOP_SPEED, B.Yellow, { Position = UDim2.fromOffset(14, 176), Size = UDim2.new(1, -28, 0, 36) })
        Kit.statBar(frame, K("cars.stat.power"), tostring(math.floor(car.Torque / 100 + 0.5)), car.Torque / TOP_TORQUE, B.Cyan, { Position = UDim2.fromOffset(14, 216), Size = UDim2.new(1, -28, 0, 36) })
        local button = itemButton(frame, car, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 12, 1, -12), Size = UDim2.new(1, -24, 0, 50), TextSize = 22 })
        cards[car.Id] = { Item = car, Stroke = stroke, Button = button, Color = tier.Color, Owned = ownedTag, Tab = "Cars" }
    end

    -- Looks: paint, underglow, rims -----------------------------------------------------------
    -- a little drawn car / wheel in the item's own colours (Util/CosmeticArt)
    local function colorSwatch(frame, item, shape)
        local draw = if shape == "bar" then CosmeticArt.glow elseif shape == "ring" then CosmeticArt.rims else CosmeticArt.paint
        draw(frame, item, { Position = UDim2.fromOffset(10, 10), Size = UDim2.new(1, -20, 0, 74) })
    end
    local function looks(tabId, list, shape)
        local grid = Ui.grid(pages[tabId], 4, 190, 12, { LayoutOrder = 1 })
        for index, item in list do
            local tint = if item.Rainbow then Kit.rarity("Mythic").Color elseif item.Color then item.Color else B.Grey
            local frame, stroke = Kit.card(grid, tint, { LayoutOrder = index })
            colorSwatch(frame, item, shape)
            Kit.fitText(Kit.title(frame, K("gear." .. item.Id), 17, { Position = UDim2.fromOffset(10, 90), Size = UDim2.new(1, -20, 0, 26), TextXAlignment = Enum.TextXAlignment.Center }), 12)
            local button = itemButton(frame, item, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 10, 1, -10), Size = UDim2.new(1, -20, 0, 48), TextSize = 19 })
            cards[item.Id] = { Item = item, Stroke = stroke, Button = button, Color = tint, Tab = tabId }
        end
    end
    looks("Paint", Gear.Paints, "body")
    looks("Glow", Gear.Glows, "bar")
    looks("Rims", Gear.Rims, "ring")

    local function paint(s)
        local owned = ClientState.get("Owned") or {}
        local equipped = ClientState.get("Equipped") or {}
        local affordable = {}
        for id, card in cards do
            local item = card.Item
            local inUse = if item.Slot == "Car" then (equipped.Car and Gear.byId[equipped.Car]) else Gear.equippedIn(equipped, item.Slot)
            local isEquipped = inUse ~= nil and inUse.Id == id
            local has = Gear.isOwned(owned, id)
            if isEquipped then
                Kit.setPrice(card.Button, "equipped", "\u{2713} " .. L("shop.in_use"))
            elseif s.Level < (item.Level or 1) then
                Kit.setPrice(card.Button, "locked", "\u{1F512} " .. L("level.unlocks_at", { level = item.Level }))
            elseif has then
                Kit.setPrice(card.Button, "use", L("shop.use"))
            elseif item.Pass then
                Kit.setPrice(card.Button, "premium", "\u{1F6D2} " .. L("store." .. item.Pass .. ".name"))
            elseif item.Exclusive then
                -- not sold for money: say where it comes from
                Kit.setPrice(card.Button, "locked", "\u{1F512} " .. L("gear.exclusive_" .. string.lower(item.Exclusive)))
            elseif s.Balance >= item.Cost then
                Kit.setPrice(card.Button, "buy", Format.money(item.Cost))
                affordable[card.Tab] = true
            else
                Kit.setPrice(card.Button, "need", L("shop.need", { amount = Format.money(item.Cost) }), s.Balance / math.max(item.Cost, 1))
            end
            card.Stroke.Color = if isEquipped then WHITE else B.Ink
            if card.Owned then
                card.Owned.Visible = has and not isEquipped
            end
        end
        for _, id in TABS do
            tabs.setBadge(id, affordable[id] == true)
        end
        local car = equipped.Car and Gear.byId[equipped.Car]
        showCar(car, equipped)
        local has = car ~= nil
        currentName.Visible, currentTag.Visible, currentLooks.Visible = has, has, has
        speedRow.Visible, powerRow.Visible, callButton.Visible, hint.Visible = has, has, has, has
        emptyText.Visible = not has
        garage.Size = UDim2.new(1, 0, 0, if has then 224 else 132)
        if car then
            currentName.Text = L("gear." .. car.Id)
            local paintItem, glowItem, rimsItem = Gear.equippedIn(equipped, "Paint"), Gear.equippedIn(equipped, "Glow"), Gear.equippedIn(equipped, "Rims")
            currentLooks.Text = string.format("%s  \u{b7}  %s  \u{b7}  %s", L("gear." .. paintItem.Id), L("gear." .. glowItem.Id), L("gear." .. rimsItem.Id))
            speedValue.Text = tostring(car.MaxSpeed)
            speedFill.Size = UDim2.fromScale(car.MaxSpeed / TOP_SPEED, 1)
            powerValue.Text = tostring(math.floor(car.Torque / 100 + 0.5))
            powerFill.Size = UDim2.fromScale(car.Torque / TOP_TORQUE, 1)
        end
    end

    tabs.select("Cars")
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
