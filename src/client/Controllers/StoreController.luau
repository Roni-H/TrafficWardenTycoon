--!nonstrict
--[[
    StoreController - the Robux store window (Util/Window), one long scroll in the order of
    Shared/Monetization.Sections; the tabs at the top jump to a section and light up while
    you scroll through it.

      Featured   big pack cards (cash + money boost + car / levels / pets)
      Pets       Robux pets (a turning 3D preview, tier and bonus) and auras
      Passes     2x Money (gold hero card), VIP (card with its car), 2x Walk Speed (wide
                 card) and list rows with a FOREVER tag
      Boosts / Server / Extras / Cash   list rows with the price, tags and live countdowns
      Codes      the redeem code box (RedeemCode, CodeService)

    Buying asks the server (StoreBuy), which opens Roblox's purchase prompt; in Studio, items
    without a real id are granted for free to test. Also gives VIP owners their gold chat tag.

    VIP car preview: if ReplicatedStorage.StorePreviews holds a model named like the car's
    Super body (e.g. "Super_Lime") it spins in a ViewportFrame (drag to turn it); without it
    the card shows the car's icon.

    UiBus: "ToggleStore", "OpenStore" (tab / section id), state "StoreOpen".
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TextChatService = game:GetService("TextChatService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Gear = require(Shared:WaitForChild("Gear"))
local Locale = require(Shared:WaitForChild("Locale"))
local Monetization = require(Shared:WaitForChild("Monetization"))
local Rarity = require(Shared:WaitForChild("Rarity"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Config = require(Shared:WaitForChild("Config"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local ClientState = require(Util:WaitForChild("ClientState"))
local UiBus = require(Util:WaitForChild("UiBus"))
local Window = require(Util:WaitForChild("Window"))
local PetPreview = require(Util:WaitForChild("PetPreview"))
local FrameBudget = require(script.Parent.Parent:WaitForChild("Util"):WaitForChild("FrameBudget"))

local L, K = Locale.get, Locale.token
local RGB = Color3.fromRGB
local WHITE = Color3.new(1, 1, 1)

local FAMILY = "rbxasset://fonts/families/GothamSSm.json"
local Kit = require(script.Parent.Parent:WaitForChild("Computer"):WaitForChild("ShopKit"))
local TITLE_FONT = Font.fromEnum(Enum.Font.FredokaOne) -- the display font of every shop (Computer/ShopKit)
local BOLD_FONT = Font.new(FAMILY, Enum.FontWeight.Bold)
local HEAVY_FONT = Font.new(FAMILY, Enum.FontWeight.Heavy)

-- Bright shop look (Computer/ShopKit "Bright theme")
local B = Kit.Bright
local SECTION_COLOR = B.Cyan
local PACK_COLORS = { Blue = B.Cyan, Red = B.Red, Gold = B.Orange, Purple = B.Purple }
local TAG_COLORS = { best = B.Red, exclusive = B.Purple, new = B.Green, bestseller = B.Orange, all5 = B.Pink, forever = B.Gold }
local GOOD_TEXT = RGB(196, 255, 150) -- "running now" on a coloured card

-- the icon and colour of a row by what it gives (Art = an icon drawn by Kit.icon)
local KIND_LOOK = {
    Money = { Icon = "\u{1F4B5}", Art = "cash", Color = B.Orange },
    Staff = { Icon = "\u{1F465}", Color = B.Pink },
    Walk = { Icon = "\u{1F3C3}", Color = B.Red },
    Luck = { Icon = "\u{1F340}", Art = "clover", Color = B.Purple },
    Xp = { Icon = "\u{2B50}", Color = B.Gold },
}
local CASH_LOOK = { Icon = "$", Art = "cash", Color = B.Cyan }
-- drawn art for icons that are words or common emoji
local ART_OF = { CAR = "car", LVL = "arrow", VIP = "crown", ["\u{1F4B5}"] = "cash", ["\u{1F3CE}\u{FE0F}"] = "car", ["\u{1F451}"] = "crown", ["\u{1F340}"] = "clover", ["\u{2B06}\u{FE0F}"] = "arrow", ["\u{26A1}"] = "bolt" }

local StoreController = {}

local function clock(seconds)
    seconds = math.max(0, math.floor(seconds))
    if seconds >= 3600 then
        return string.format("%d:%02d:%02d", seconds // 3600, seconds // 60 % 60, seconds % 60)
    end
    return string.format("%d:%02d", seconds // 60, seconds % 60)
end

local function U(text)
    return Locale.upper(text)
end

-- VIP owners get a gold tag in front of their chat messages.
local function setupChatTag()
    if TextChatService.ChatVersion ~= Enum.ChatVersion.TextChatService then
        return
    end
    TextChatService.OnIncomingMessage = function(message)
        local properties = Instance.new("TextChatMessageProperties")
        local source = message.TextSource
        local speaker = source and Players:GetPlayerByUserId(source.UserId)
        if speaker and speaker:GetAttribute("Pass_VIP") then
            properties.PrefixText = string.format('<font color="#FFC83D"><b>[\u{1F451} %s]</b></font> %s', L("store.chat_tag"), message.PrefixText)
        end
        return properties
    end
end

function StoreController.start()
    local T = Ui.Theme
    local player = Players.LocalPlayer
    pcall(setupChatTag)

    local window = Window.new({
        Name = "StoreMenu",
        Title = K("store.title"),
        Subtitle = K("store.subtitle"),
        Icon = "\u{1F6D2}",
        Art = "bag",
        Accent = SECTION_COLOR,
        Header = B.Orange,
        Size = Vector2.new(900, 820),
        OpenKey = "StoreOpen",
    })

    -- state -----------------------------------------------------------------------------
    local store, receivedAt = {}, os.clock()
    local function elapsed()
        return os.clock() - receivedAt
    end
    local function income()
        return store.Income or Monetization.incomePerMinute(ClientState.get("Level") or 1, 0)
    end
    local function cashText(minutes)
        return Format.money(Monetization.cashFor(minutes, income()))
    end
    -- seconds left of a boost kind (Money is EconomyService's, sent as player attributes)
    local function boostLeft(kind)
        if kind == "Money" then
            local ends = player:GetAttribute("MoneyBoostEnds") -- server clock, see EconomyService
            local left = if type(ends) == "number" then math.max(ends - workspace:GetServerTimeNow(), 0) else 0
            return left, player:GetAttribute("MoneyBoost") or 1
        end
        local boost = store.Boosts and store.Boosts[kind]
        if type(boost) == "table" then
            return math.max((boost.Seconds or 0) - elapsed(), 0), boost.Multiplier or 1
        end
        return 0, 1
    end

    local updaters = {} -- functions run on every render (texts, buttons)
    local function live(fn)
        table.insert(updaters, fn)
        return fn
    end

    -- layout ------------------------------------------------------------------------------
    local tabBar = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 72), Parent = window.Content })
    Ui.padding(tabBar, 10, 22)

    local scroll = Ui.scroll(window.Content, { Position = UDim2.fromOffset(0, 68), Size = UDim2.new(1, 0, 1, -68) })
    Ui.padding(scroll, 8, 24)
    scroll:FindFirstChildOfClass("UIListLayout").Padding = UDim.new(0, 14)
    local order = 0
    local function nextOrder()
        order += 1
        return order
    end

    local function label(parent, text, size, props)
        local textLabel = Ui.text(parent, "", size, props)
        textLabel.FontFace = (props and props.FontFace) or BOLD_FONT
        if type(text) == "function" then
            live(function()
                textLabel.Text = text()
            end)
        else
            textLabel.Text = text
        end
        return textLabel
    end
    local function outline(textLabel, color, thickness)
        Ui.new("UIStroke", { Color = color or RGB(10, 12, 20), Thickness = thickness or 2, ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual, Parent = textLabel })
        return textLabel
    end
    local function gradient(frame, top, bottom, rotation)
        frame.BackgroundColor3 = WHITE
        Ui.new("UIGradient", { Rotation = rotation or 90, Color = ColorSequence.new(top, bottom), Parent = frame })
    end
    local function circle(parent, size, color, props)
        local frame = Ui.new("Frame", { Size = UDim2.fromOffset(size, size), BackgroundColor3 = color, BorderSizePixel = 0, Parent = parent })
        Ui.corner(frame, math.floor(size / 2))
        for key, value in props or {} do
            frame[key] = value
        end
        return frame
    end
    -- tilted tag ("BEST VALUE"); text: a locale key or a function
    local function ribbon(parent, text, color, props)
        local tag, tagLabel = Kit.ribbon(parent, "", color, props)
        live(function()
            tagLabel.Text = U(if type(text) == "function" then text() else L(text))
        end)
        return tag
    end
    local function fitText(textLabel, min)
        Ui.new("UITextSizeConstraint", { MaxTextSize = textLabel.TextSize, MinTextSize = min or 12, Parent = textLabel })
        textLabel.TextScaled = true
        return textLabel
    end
    -- item art: a drawn icon, a word on a gold seal ("2x") or an emoji; `rays` adds a sunburst
    local function artBox(parent, icon, art, size, rays, props)
        local holder = Ui.new("Frame", { Name = "Art", BackgroundTransparency = 1, Size = UDim2.fromOffset(size, size), Parent = parent })
        for key, value in props or {} do
            holder[key] = value
        end
        if rays then
            Kit.sunburst(holder, { Size = UDim2.fromScale(1.9, 1.9), Strength = 0.24, Spin = if rays == "spin" then 36 else nil })
        end
        local name = art or ART_OF[icon or ""]
        if name then
            Kit.icon(holder, name, size, { Size = UDim2.fromScale(1, 1), Rotation = -6 })
        elseif icon and #icon <= 3 then
            Kit.icon(holder, "seal", size, { Size = UDim2.fromScale(1, 1) })
            Kit.title(holder, icon, math.floor(size * 0.36), { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, Rotation = -6, ZIndex = 6 })
        else
            Ui.text(holder, icon or "", math.floor(size * 0.7), { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, Rotation = -6 })
        end
        return holder
    end

    -- sections and tabs
    local rowParent -- the two-column grid the next row card goes into
    local sectionHeaders = {}
    local function sectionHeader(id)
        rowParent = nil
        local frame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = nextOrder(), Parent = scroll })
        local text = Kit.title(frame, "", 22, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center })
        live(function()
            text.Text = "\u{2013}  " .. U(L("store.section." .. id)) .. "  \u{2013}"
        end)
        sectionHeaders[id] = frame
    end

    -- buttons -------------------------------------------------------------------------------
    local buyRemote = Remotes.getFunction("StoreBuy")
    local busy = false
    local function buy(id, source)
        if busy then
            return
        end
        busy = true
        task.spawn(function()
            local ok, result = pcall(buyRemote.InvokeServer, buyRemote, id)
            busy = false
            if not ok or type(result) ~= "table" then
                window.toast(K("reason.connection"), "bad")
            elseif result.reason then
                window.toast(result.reason, if result.ok then "good" else "bad")
            end
            if ok and type(result) == "table" and result.ok and not result.prompted and source then
                Ui.Kit.success(source)
            end
        end)
    end

    -- the green price button: "R$ 199", the free claim's countdown or "OWNED"
    local function buyButton(parent, item, styleId, wide, props)
        local button = Kit.chunky(parent, "", B.Green, nil, { TextSize = if wide then 26 else 22, ZIndex = 2 })
        for key, value in props or {} do
            button[key] = value
        end
        button.Activated:Connect(function()
            Anim.pop(button)
            buy(item.Id, button)
        end)
        live(function()
            local owned = (item.IsPass and store.Passes and store.Passes[item.Id] == true)
                or Monetization.itemsOwned(item, ClientState.get("Owned"))
            local text
            if owned then
                text = "\u{2713} " .. L("store.owned_short")
            elseif item.Free then
                local left = (store.FreeIn or 0) - elapsed()
                text = if left > 0 then clock(left) else L("store.free")
            else
                text = "R$ " .. item.Robux
            end
            button.Text = U(text)
            if owned then
                Kit.chunkyColor(button, WHITE, B.GreenDeep)
                button.Edge.PriceStroke.Color = B.GreenDeep
            else
                Kit.chunkyColor(button, B.Green)
            end
        end)
        return button
    end

    -- one thing in a pack / the VIP card: its art with a short text under it
    local function perkTile(parent, icon, text, count, index)
        local tile = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1 / count, -6, 1, 0), LayoutOrder = index, Parent = parent })
        Ui.new("UISizeConstraint", { MaxSize = Vector2.new(180, math.huge), Parent = tile })
        artBox(tile, icon, nil, 66, false, { AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.fromScale(0.5, 0) })
        local caption = fitText(Kit.title(tile, "", 16, {
            Position = UDim2.fromOffset(0, 68),
            Size = UDim2.new(1, 0, 0, 38),
            TextWrapped = true,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextYAlignment = Enum.TextYAlignment.Top,
        }), 11)
        live(function()
            caption.Text = text()
        end)
    end
    local function perkStrip(parent, perks, props)
        local strip = Ui.new("Frame", { Name = "Perks", BackgroundTransparency = 1, Parent = parent })
        for key, value in props do
            strip[key] = value
        end
        Ui.list(strip, 6, Enum.FillDirection.Horizontal)
        for index, perk in perks do
            perkTile(strip, perk.Icon, perk.Text, math.max(#perks, 3), index)
        end
        return strip
    end

    local function perksOf(item)
        local perks = {}
        if item.Cash then
            table.insert(perks, { Icon = "\u{1F4B5}", Text = function()
                return U(L("store.perk.cash", { amount = cashText(item.Cash) }))
            end })
        end
        for _, boost in item.Boosts or {} do
            table.insert(perks, { Icon = "2x", Text = function()
                return U(L("store.perk.boost", { time = Monetization.timeToken(boost.Minutes), kind = K("store.kind." .. boost.Kind) }))
            end })
        end
        if item.Car then
            table.insert(perks, { Icon = "CAR", Text = function()
                return U(L("gear." .. item.Car))
            end })
        end
        if item.Levels then
            table.insert(perks, { Icon = "LVL", Text = function()
                return U(L("store.levels_name", { n = item.Levels }))
            end })
        end
        for _, id in item.Items or {} do
            local gear = Gear.byId[id]
            table.insert(perks, { Icon = gear and gear.Icon or "?", Text = function()
                return U(L("gear." .. id))
            end })
        end
        return perks
    end

    -- locale keys (Locale.get takes a key, Locale.format a token)
    local function itemName(item)
        return "store." .. item.Id .. ".name"
    end
    local function itemDesc(item)
        return "store." .. item.Id .. ".desc"
    end

    -- cards ---------------------------------------------------------------------------------

    local featuredDone = false
    local function packCard(item)
        rowParent = nil
        local first = not featuredDone -- the first pack is the featured offer: it moves a little
        featuredDone = true
        local frame = Kit.brightCard(scroll, PACK_COLORS[item.Theme] or B.Cyan, { Name = "Pack_" .. item.Id, Size = UDim2.new(1, 0, 0, 178), LayoutOrder = nextOrder() })
        local title = fitText(Kit.title(frame, "", 32, { Position = UDim2.fromOffset(20, 8), Size = UDim2.new(1, -280, 0, 40) }), 18)
        live(function()
            title.Text = U(L(itemName(item)))
        end)
        perkStrip(frame, perksOf(item), { Position = UDim2.fromOffset(12, 58), Size = UDim2.new(1, -264, 0, 104) })
        local art = artBox(frame, item.Art or "\u{1F4B5}", nil, 92, if first then "spin" else true, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -128, 0, 58) })
        if first then
            Kit.pulse(art, 0.07, 0.8)
        end
        if item.Tag then
            ribbon(frame, "store.tag." .. item.Tag, TAG_COLORS[item.Tag], { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -10, 0, 8) })
        end
        buyButton(frame, item, "green", true, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -14), Size = UDim2.fromOffset(226, 56) })
    end

    -- a game pass as a wide card: art, name, what it does, the price
    local function passCard(pass, color)
        rowParent = nil
        local frame = Kit.brightCard(scroll, color, { Name = "Pass_" .. pass.Id, Size = UDim2.new(1, 0, 0, 132), LayoutOrder = nextOrder() })
        artBox(frame, pass.Icon, nil, 96, true, { Position = UDim2.fromOffset(16, 18) })
        local title = fitText(Kit.title(frame, "", 28, { Position = UDim2.fromOffset(128, 10), Size = UDim2.new(1, -370, 0, 36) }), 16)
        live(function()
            title.Text = U(L(itemName(pass)))
        end)
        local desc = fitText(Kit.note(frame, "", 15, { Position = UDim2.fromOffset(128, 50), Size = UDim2.new(1, -370, 0, 70), TextYAlignment = Enum.TextYAlignment.Top }), 12)
        live(function()
            desc.Text = L(itemDesc(pass))
        end)
        ribbon(frame, "store.tag.forever", B.Gold, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8) })
        buyButton(frame, pass, "gold", true, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -14), Size = UDim2.fromOffset(210, 56) })
    end
    local function heroCard(pass)
        passCard(pass, B.Gold)
    end

    -- the VIP car: a model from ReplicatedStorage.StorePreviews, or its icon
    local spinners = {}
    local function carPreview(parent, car)
        local previews = ReplicatedStorage:FindFirstChild("StorePreviews")
        local source = previews and (previews:FindFirstChild(car.Super or "") or previews:FindFirstChild(car.Id))
        if not source or not source:IsA("Model") then
            -- no turning model: the still picture of the car (Assets.CarPreviews), or an icon
            if not Kit.carView(parent, car.Id) then
                label(parent, "\u{1F3CE}\u{FE0F}", 130, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
            end
            return
        end
        local viewport = Ui.new("ViewportFrame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 1, -24), Ambient = RGB(170, 170, 190), LightColor = WHITE, Parent = parent })
        local model = source:Clone()
        model.Parent = viewport
        local camera = Instance.new("Camera")
        camera.FieldOfView = 40
        camera.Parent = viewport
        viewport.CurrentCamera = camera
        local cframe, size = model:GetBoundingBox()
        local distance = size.Magnitude * 1.15
        local angle, dragging, lastX = math.rad(35), false, 0
        local function place()
            local offset = CFrame.Angles(0, angle, 0) * CFrame.Angles(math.rad(-14), 0, 0) * Vector3.new(0, 0, distance)
            camera.CFrame = CFrame.lookAt(cframe.Position + offset, cframe.Position)
        end
        place()
        viewport.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging, lastX = true, input.Position.X
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
                angle -= math.rad((input.Position.X - lastX) * 0.6)
                lastX = input.Position.X
                place()
            end
        end)
        UserInputService.InputEnded:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = false
            end
        end)
        table.insert(spinners, function(dt)
            if not dragging then
                angle += dt * 0.5
                place()
            end
        end)
        label(parent, function()
            return U(L("store.drag"))
        end, 13, { FontFace = HEAVY_FONT, TextColor3 = RGB(255, 220, 140), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center })
    end

    local function vipCard(pass)
        rowParent = nil
        local frame = Kit.brightCard(scroll, B.Purple, { Name = "Pass_" .. pass.Id, Size = UDim2.new(1, 0, 0, 236), LayoutOrder = nextOrder() })
        Kit.sunburst(frame, { Position = UDim2.new(0.78, 0, 0.5, 0), Size = UDim2.fromOffset(460, 460), SizeConstraint = Enum.SizeConstraint.RelativeXY, Strength = 0.22 })
        local title = fitText(Kit.title(frame, "", 34, { Position = UDim2.fromOffset(20, 8), Size = UDim2.new(0.5, -20, 0, 42) }), 18)
        live(function()
            title.Text = U(L(itemName(pass)))
        end)
        ribbon(frame, "store.tag.forever", B.Gold, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 8) })
        local car = Gear.byId[pass.Car]
        perkStrip(frame, {
            { Icon = "CAR", Text = function()
                return U(L("gear." .. pass.Car))
            end },
            { Icon = "\u{1F4B5}", Text = function()
                return U(L("store.VIP.perk_income", { n = math.floor((pass.Money - 1) * 100 + 0.5) }))
            end },
            { Icon = "VIP", Text = function()
                return U(L("store.VIP.perk_tag"))
            end },
        }, { Position = UDim2.fromOffset(12, 58), Size = UDim2.new(0.56, -12, 0, 104) })
        buyButton(frame, pass, "gold", true, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 16, 1, -14), Size = UDim2.fromOffset(240, 54) })
        local holder = Ui.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -14, 0.5, 12), Size = UDim2.new(0.42, 0, 0, 190), Parent = frame })
        if car then
            carPreview(holder, car)
        end
    end

    local function wideCard(pass)
        passCard(pass, pass.Color)
    end

    -- a card in the two-column grid: name, art, description (or the running boost), price, tag
    local function row(item, look, name, desc, tag, worth)
        rowParent = rowParent or Ui.grid(scroll, 2, 150, 12, { LayoutOrder = nextOrder() })
        local frame = Kit.brightCard(rowParent, look.Color, { Name = "Item_" .. item.Id, LayoutOrder = nextOrder() })
        local title = fitText(Kit.title(frame, "", 20, { Position = UDim2.fromOffset(12, 6), Size = UDim2.new(1, -24, 0, 28), TextXAlignment = Enum.TextXAlignment.Center }), 13)
        live(function()
            title.Text = name()
        end)
        artBox(frame, look.Icon, look.Art, 86, true, { Position = UDim2.fromOffset(12, 44) })
        local descLabel = fitText(Kit.note(frame, "", 15, { Position = UDim2.fromOffset(108, 38), Size = UDim2.new(1, -120, 0, if worth then 30 else 48), TextYAlignment = Enum.TextYAlignment.Top }), 12)
        live(function()
            local text, active = desc()
            descLabel.Text = text
            descLabel.TextColor3 = if active then GOOD_TEXT else WHITE
        end)
        if worth then
            -- what the same cash costs in the smallest pack, crossed out
            local worthLabel = Kit.note(frame, "", 14, { Name = "Worth", Position = UDim2.fromOffset(108, 68), Size = UDim2.new(1, -120, 0, 18), RichText = true, TextColor3 = RGB(255, 236, 150), TextWrapped = false })
            live(function()
                worthLabel.Text = L("store.worth", { amount = "<s>R$ " .. worth .. "</s>" })
            end)
        end
        buyButton(frame, item, "row", false, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 108, 1, -10), Size = UDim2.new(1, -120, 0, 50) })
        if tag then
            local badge = ribbon(frame, tag, TAG_COLORS[string.match(if type(tag) == "string" then tag else "", "store%.tag%.(%w+)") or ""] or B.Red, { Position = UDim2.fromOffset(6, 114), Rotation = -6 })
            if type(tag) == "function" then
                live(function()
                    badge.Visible = tag() ~= ""
                end)
            end
        end
    end

    -- text helpers for the rows
    local function boostDesc(kind, fallback)
        return function()
            local left, multiplier = boostLeft(kind)
            if left > 0 then
                return L("store.active", { x = multiplier, time = clock(left) }), true
            end
            return L(fallback), false
        end
    end
    local function luckText()
        local rare = Rarity.byId.Rare.Chance
        local function percent(luck)
            return (string.gsub(string.format("%.1f", luck / rare * 100), "%.0$", "")) .. "%"
        end
        return L("store.DoubleLuck.desc", { a = percent(1), b = percent(1 + Monetization.byId.DoubleLuck.Luck) })
    end

    -- pets and auras: a turning 3D pet (or the aura icon), tier, bonus, price
    local function petCard(item)
        local gear = Gear.byId[item.Items[1]]
        if not gear then
            return
        end
        rowParent = nil
        local isPet = gear.Slot == "Pet"
        local tierColor = Kit.vivid(if isPet then Gear.PetTiers[gear.Tier] or SECTION_COLOR else gear.Colors[1])
        local frame = Kit.brightCard(scroll, tierColor, { Name = "Pet_" .. item.Id, Size = UDim2.new(1, 0, 0, 144), LayoutOrder = nextOrder() })
        local stage = Ui.new("Frame", { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(116, 116), BackgroundColor3 = WHITE, BorderSizePixel = 0, ClipsDescendants = true, Parent = frame })
        Ui.corner(stage, 16)
        Kit.fill(stage, tierColor:Lerp(WHITE, 0.2), true)
        Kit.ink(stage, 2.5)
        Kit.sunburst(stage, { Strength = 0.3 })
        if isPet then
            PetPreview.new(stage, gear.Id)
        else
            -- the aura drawn in its own colours round a warden (Util/CosmeticArt)
            require(Util:WaitForChild("CosmeticArt")).aura(stage, gear, { Size = UDim2.fromScale(1, 1) })
        end
        local title = fitText(Kit.title(frame, "", 26, { Position = UDim2.fromOffset(146, 8), Size = UDim2.new(1, -380, 0, 34) }), 16)
        live(function()
            title.Text = U(L("gear." .. gear.Id))
        end)
        ribbon(frame, function()
            return if isPet then L("pet.tier." .. gear.Tier) else L("pet.aura")
        end, tierColor:Lerp(Color3.new(0, 0, 0), 0.25), { Position = UDim2.fromOffset(146, 46), Rotation = 0 })
        local bonus = fitText(Kit.note(frame, "", 15, { TextColor3 = GOOD_TEXT, Position = UDim2.fromOffset(146, 80), Size = UDim2.new(1, -380, 0, 22), TextWrapped = false }), 12)
        live(function()
            if isPet and gear.Bonus then
                bonus.Text = L("pet.bonus", { n = math.floor(gear.Bonus.Value * 100 + 0.5), stat = K("pet.stat." .. gear.Bonus.Stat) })
                    .. "  \u{b7}  " .. L(if gear.Flying then "pet.flies" else "pet.walks")
            else
                bonus.Text = L("pet.aura_desc")
            end
        end)
        local desc = fitText(Kit.note(frame, "", 14, { Position = UDim2.fromOffset(146, 106), Size = UDim2.new(1, -380, 0, 24), TextWrapped = false }), 12)
        live(function()
            desc.Text = L("store." .. item.Id .. ".desc")
        end)
        buyButton(frame, item, "row", false, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -14), Size = UDim2.fromOffset(200, 56) })
        if item.Tag then
            ribbon(frame, "store.tag." .. item.Tag, TAG_COLORS[item.Tag], { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 10) })
        end
    end

    -- the redeem code box
    local redeemRemote = Remotes.getFunction("RedeemCode")
    local function codesCard()
        rowParent = nil
        local frame = Kit.brightCard(scroll, RGB(26, 196, 170), { Name = "Codes", Size = UDim2.new(1, 0, 0, 176), LayoutOrder = nextOrder() })
        artBox(frame, nil, "gift", 78, true, { Position = UDim2.fromOffset(18, 12) })
        local codeTitle = Kit.title(frame, "", 26, { Position = UDim2.fromOffset(110, 12), Size = UDim2.new(1, -130, 0, 34) })
        live(function()
            codeTitle.Text = U(L("code.title"))
        end)
        local codeDesc = fitText(Kit.note(frame, "", 15, { Position = UDim2.fromOffset(110, 48), Size = UDim2.new(1, -130, 0, 44), TextYAlignment = Enum.TextYAlignment.Top }), 12)
        live(function()
            codeDesc.Text = L("code.desc")
        end)
        local box = Ui.new("TextBox", {
            Position = UDim2.fromOffset(18, 106),
            Size = UDim2.new(1, -250, 0, 54),
            BackgroundColor3 = WHITE,
            BorderSizePixel = 0,
            ClearTextOnFocus = false,
            Text = "",
            PlaceholderColor3 = RGB(128, 146, 170),
            TextColor3 = B.PanelInk,
            TextSize = 20,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = frame,
        })
        box.FontFace = HEAVY_FONT
        Ui.corner(box, 12)
        Kit.ink(box, 3)
        Ui.padding(box, 0, 16)
        live(function()
            box.PlaceholderText = L("code.placeholder")
        end)
        box:GetPropertyChangedSignal("Text"):Connect(function()
            -- codes are A-Z, 0-9, - and _: tidy what is typed or pasted
            local clean = string.sub(string.upper((string.gsub(box.Text, "[^%w_%-]", ""))), 1, Config.Codes.MaxLength)
            if clean ~= box.Text then
                box.Text = clean
            end
        end)
        local button = Kit.chunky(frame, "", B.Green, nil, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -18, 0, 106), Size = UDim2.fromOffset(206, 54), TextSize = 22 })
        live(function()
            button.Text = U(L("code.redeem"))
        end)
        local redeeming = false
        local function redeem()
            local code = box.Text
            if redeeming then
                return
            end
            if #code < Config.Codes.MinLength then
                window.toast(K("code.not_found"), "bad")
                return
            end
            redeeming = true
            Anim.pop(button)
            task.spawn(function()
                local ok, result = pcall(redeemRemote.InvokeServer, redeemRemote, code)
                redeeming = false
                if not ok or type(result) ~= "table" then
                    window.toast(K("reason.connection"), "bad")
                    return
                end
                window.toast(result.reason or K("code.done", { code = code }), if result.ok then "good" else "bad")
                if result.ok then
                    box.Text = ""
                end
            end)
        end
        button.Activated:Connect(redeem)
        box.FocusLost:Connect(function(enterPressed)
            if enterPressed then
                redeem()
            end
        end)
    end

    -- build ---------------------------------------------------------------------------------
    local testBanner = Ui.alert(scroll, K("store.test_mode"), "warn", { LayoutOrder = nextOrder(), Visible = false })
    testBanner.BackgroundColor3 = B.Yellow
    testBanner.ToneStroke.Color = B.Ink
    testBanner.ToneStroke.Thickness = 2.5
    testBanner.Message.TextColor3 = B.PanelInk
    testBanner.Message.Font = Enum.Font.GothamBold
    testBanner.Message.TextSize = 14

    local productsIn = {}
    for _, item in Monetization.Products do
        productsIn[item.Section] = productsIn[item.Section] or {}
        table.insert(productsIn[item.Section], item)
    end

    for _, section in Monetization.Sections do
        sectionHeader(section)
        if section == "Featured" then
            for _, item in productsIn.Featured do
                packCard(item)
            end
        elseif section == "Pets" then
            for _, item in productsIn.Pets or {} do
                petCard(item)
            end
        elseif section == "Codes" then
            codesCard()
        elseif section == "Passes" then
            for _, pass in Monetization.Passes do
                if pass.Style == "Hero" then
                    heroCard(pass)
                elseif pass.Style == "Vip" then
                    vipCard(pass)
                elseif pass.Style == "Wide" then
                    wideCard(pass)
                else
                    row(pass, pass, function()
                        return U(L(itemName(pass)))
                    end, function()
                        return if pass.Id == "DoubleLuck" then luckText() else L(itemDesc(pass)), false
                    end, "store.tag.forever")
                end
            end
        else
            for _, item in productsIn[section] or {} do
                local boosts = item.Boosts
                if boosts and #boosts == 1 then
                    -- one boost: "2X MONEY · 1 HOUR"
                    local kind = boosts[1].Kind
                    row(item, KIND_LOOK[kind], function()
                        return U(Locale.resolve(Locale.format("{kind} \u{b7} {time}", { kind = K("store.kind." .. kind), time = Monetization.timeToken(boosts[1].Minutes) })))
                    end, boostDesc(kind, "store.kind." .. kind .. ".desc"), item.Tag and "store.tag." .. item.Tag)
                elseif boosts then
                    -- boost packs: "PATROL BOOST PACK · 20 MIN", "2x Money + 2x Staff Speed + ..."
                    row(item, item, function()
                        return U(Locale.resolve(Locale.format("{name} \u{b7} {time}", { name = K(itemName(item)), time = Monetization.timeToken(boosts[1].Minutes) })))
                    end, function()
                        local parts = {}
                        for _, boost in boosts do
                            table.insert(parts, L("store.kind." .. boost.Kind))
                        end
                        return table.concat(parts, " + "), false
                    end, item.Tag and "store.tag." .. item.Tag)
                elseif item.Server or item.Rain then
                    local info = item.Server or item.Rain
                    row(item, item, function()
                        return U(L(itemName(item)))
                    end, function()
                        return L(itemDesc(item), { n = info.Minutes, own = info.OwnMinutes }), false
                    end)
                elseif item.Legendary then
                    row(item, item, function()
                        return U(L(itemName(item)))
                    end, function()
                        return L(itemDesc(item), { n = store.LegendaryCars or 0 }), (store.LegendaryCars or 0) > 0
                    end)
                elseif item.Levels then
                    row(item, item, function()
                        return U(if item.Levels == 1 then L("store.level_one") else L("store.levels_name", { n = item.Levels }))
                    end, function()
                        local level = ClientState.get("Level") or 1
                        local max = require(Shared:WaitForChild("Progression")).MaxLevel
                        if level >= max then
                            return L("store.max_level"), false
                        end
                        return L("store.levels_desc", { level = math.min(level + item.Levels, max) }), false
                    end)
                elseif item.Cash then
                    local saving = Monetization.saving(item)
                    local tag = if saving >= 0.05 then function()
                        return L("store.tag.save", { n = math.floor(saving * 100 + 0.5) })
                    end else nil
                    row(item, CASH_LOOK, function()
                        return U(L("store.cash_name", { amount = cashText(item.Cash) }))
                    end, function()
                        return L("store.cash_desc", { time = Monetization.timeToken(item.Cash) }), false
                    end, tag, if saving >= 0.05 then math.floor(item.Cash * Monetization.byId.Cash30.Robux / Monetization.byId.Cash30.Cash + 0.5) else nil)
                end
            end
        end
    end
    -- room at the bottom so the last section can scroll to the top
    Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = nextOrder(), Parent = scroll })

    -- tabs ----------------------------------------------------------------------------------
    local TAB_OF = { Featured = "Featured", Pets = "Pets", Passes = "Passes", Boosts = "Boosts", Server = "Boosts", Extras = "Boosts", Cash = "Cash", Codes = "Codes" }
    local TAB_ICON = { Featured = "\u{1F525}", Pets = "\u{1F436}", Passes = "\u{1F3AB}", Boosts = "\u{26A1}", Cash = "\u{1F4B5}", Codes = "\u{1F381}" }
    local jumpTo -- defined below
    -- the same pill tabs as every shop (Kit.tabs): icon + name, "!" dot for something new
    local tabs = Kit.tabs(tabBar, {
        Ids = Monetization.Tabs,
        Text = function(id)
            return Locale.format("{icon}  {name}", { icon = TAB_ICON[id] or "", name = Locale.token("store.tab." .. id) })
        end,
        OnSelect = function(id)
            jumpTo(id)
        end,
    })
    tabs.select("Featured", true)
    local function lightTab(id)
        if tabs.Current ~= id then
            tabs.select(id, true)
        end
    end
    -- "!" on Featured while the one-time Starter Pack is still on offer
    local function badgeFeatured()
        local pack = ClientState.get("StarterPack")
        tabs.setBadge("Featured", type(pack) == "table" and not pack.Owned)
    end
    ClientState.observe("StarterPack", badgeFeatured)
    badgeFeatured()
    -- a section's top in canvas pixels (CanvasPosition is in screen pixels, after the window's UIScale)
    local function sectionTop(id)
        local header = sectionHeaders[id]
        return header.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - 6
    end
    function jumpTo(id)
        if not sectionHeaders[id] then
            return
        end
        local maxY = math.max(scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteSize.Y, 0)
        local target = math.clamp(sectionTop(id), 0, maxY)
        Anim.tween(scroll, 0.35, { CanvasPosition = Vector2.new(0, target) })
        lightTab(TAB_OF[id])
    end
    scroll:GetPropertyChangedSignal("CanvasPosition"):Connect(function()
        local y = scroll.CanvasPosition.Y + 40
        local current = "Featured"
        for _, id in Monetization.Sections do
            if sectionTop(id) <= y then
                current = id
            end
        end
        if scroll.CanvasPosition.Y >= scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteSize.Y - 4 then
            current = Monetization.Sections[#Monetization.Sections]
        end
        lightTab(TAB_OF[current])
    end)

    -- render ----------------------------------------------------------------------------------
    local function render()
        testBanner.Visible = store.TestMode == true
        for _, update in updaters do
            update()
        end
    end
    ClientState.observe("Store", function(value)
        store = if type(value) == "table" then value else {}
        receivedAt = os.clock()
        render()
    end)
    ClientState.observe("Level", render)
    ClientState.observe("Owned", render) -- bought pets / auras show "Owned"
    Locale.Changed:Connect(render)
    window.Opened:Connect(render)
    task.spawn(function()
        while true do
            task.wait(1)
            if window.isOpen() then
                render()
            end
        end
    end)
    RunService.RenderStepped:Connect(FrameBudget.wrap("Store", function(dt)
        if #spinners > 0 and window.isOpen() then
            for _, spin in spinners do
                spin(dt)
            end
        end
    end))
    lightTab("Featured")
    render()

    UiBus.register("ToggleStore", window.toggle)
    UiBus.register("OpenStore", function(tab)
        window.open()
        if tab and sectionHeaders[tab] then
            task.defer(jumpTo, tab)
        end
    end)
end

return StoreController
