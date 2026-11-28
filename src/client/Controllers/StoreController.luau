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
local TITLE_FONT = Font.new(FAMILY, Enum.FontWeight.Heavy, Enum.FontStyle.Italic)
local BOLD_FONT = Font.new(FAMILY, Enum.FontWeight.Bold)
local HEAVY_FONT = Font.new(FAMILY, Enum.FontWeight.Heavy)

local SECTION_COLOR = RGB(100, 160, 255)
local ROW_BG = RGB(24, 28, 38)
local ROW_STROKE = RGB(46, 53, 68)

local PACK_THEMES = {
    Blue = { Top = RGB(34, 74, 156), Bottom = RGB(10, 22, 58), Stroke = RGB(96, 156, 255), Circle = RGB(70, 120, 210), Dark = RGB(10, 24, 60) },
    Red = { Top = RGB(150, 28, 40), Bottom = RGB(58, 8, 14), Stroke = RGB(255, 96, 106), Circle = RGB(200, 50, 60), Dark = RGB(60, 8, 14) },
    Gold = { Top = RGB(150, 106, 22), Bottom = RGB(58, 38, 6), Stroke = RGB(255, 205, 80), Circle = RGB(200, 150, 50), Dark = RGB(50, 34, 6) },
    Purple = { Top = RGB(110, 50, 170), Bottom = RGB(36, 14, 66), Stroke = RGB(220, 150, 255), Circle = RGB(160, 90, 220), Dark = RGB(40, 14, 70) },
}

local BUTTON_STYLES = {
    green = { Bg = RGB(36, 170, 86), Stroke = RGB(120, 230, 150), Text = WHITE },
    gold = { Bg = RGB(255, 200, 70), Stroke = RGB(255, 236, 160), Text = RGB(70, 45, 0) },
    blue = { Bg = RGB(86, 126, 250), Stroke = RGB(150, 180, 255), Text = WHITE },
    row = { Bg = RGB(40, 210, 120), Stroke = RGB(40, 210, 120), Text = RGB(8, 30, 16) },
}

-- the icon and colour of a row by what it gives
local KIND_LOOK = {
    Money = { Icon = "\u{1F4B5}", Color = RGB(255, 205, 60) },
    Staff = { Icon = "\u{1F465}", Color = RGB(170, 110, 255) },
    Walk = { Icon = "\u{1F3C3}", Color = RGB(255, 140, 50) },
    Luck = { Icon = "\u{1F340}", Color = RGB(62, 218, 134) },
    Xp = { Icon = "\u{2B50}", Color = RGB(60, 200, 230) },
}
local CASH_LOOK = { Icon = "$", Color = RGB(40, 210, 120) }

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
        Accent = SECTION_COLOR,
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
    local tabBar = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 68), Parent = window.Content })
    Ui.padding(tabBar, 12, 24)
    Ui.list(tabBar, 10, Enum.FillDirection.Horizontal).VerticalAlignment = Enum.VerticalAlignment.Center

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
    local function pill(parent, text, bg, fg, stroke, props)
        local badge = Ui.new("TextLabel", {
            BackgroundColor3 = bg,
            BorderSizePixel = 0,
            Size = UDim2.fromOffset(0, 26),
            AutomaticSize = Enum.AutomaticSize.X,
            TextSize = 12,
            TextColor3 = fg,
            Text = "",
            ZIndex = 3,
            Parent = parent,
        })
        badge.FontFace = HEAVY_FONT
        Ui.corner(badge, 13)
        Ui.padding(badge, 0, 14)
        if stroke then
            Ui.stroke(badge, stroke, 2)
        end
        for key, value in props or {} do
            badge[key] = value
        end
        live(function()
            badge.Text = U(if type(text) == "function" then text() else L(text))
        end)
        return badge
    end

    -- sections and tabs
    local sectionHeaders = {}
    local function sectionHeader(id)
        local frame = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 34), LayoutOrder = nextOrder(), Parent = scroll })
        label(frame, function()
            return U(L("store.section." .. id))
        end, 17, { FontFace = TITLE_FONT, TextColor3 = SECTION_COLOR, Size = UDim2.new(1, 0, 0, 26), TextWrapped = false })
        Ui.new("Frame", { Position = UDim2.new(0, 0, 1, -2), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = SECTION_COLOR, BackgroundTransparency = 0.6, BorderSizePixel = 0, Parent = frame })
        sectionHeaders[id] = frame
    end

    -- buttons -------------------------------------------------------------------------------
    local buyRemote = Remotes.getFunction("StoreBuy")
    local busy = false
    local function buy(id)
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
        end)
    end

    local function buyButton(parent, item, styleId, wide, props)
        local style = BUTTON_STYLES[styleId]
        local button = Ui.new("TextButton", {
            BackgroundColor3 = style.Bg,
            BorderSizePixel = 0,
            AutoButtonColor = true,
            Text = "",
            TextSize = if wide then 20 else 18,
            TextColor3 = style.Text,
            ZIndex = 2,
            Parent = parent,
        })
        button.FontFace = HEAVY_FONT
        Ui.corner(button, 14)
        local stroke = Ui.stroke(button, style.Stroke, 2)
        for key, value in props or {} do
            button[key] = value
        end
        button.Activated:Connect(function()
            Anim.pop(button)
            buy(item.Id)
        end)
        live(function()
            local owned = (item.IsPass and store.Passes and store.Passes[item.Id] == true)
                or Monetization.itemsOwned(item, ClientState.get("Owned"))
            local text
            if owned then
                text = "\u{2713}  " .. L("store.owned_short")
            elseif item.Free then
                local left = (store.FreeIn or 0) - elapsed()
                text = if left > 0 then clock(left) else L("store.free")
            elseif wide then
                text = L("store.buy") .. "    R$ " .. item.Robux
            else
                text = "R$ " .. item.Robux
            end
            button.Text = U(text)
            button.BackgroundColor3 = if owned then T.Tile else style.Bg
            button.TextColor3 = if owned then T.Green else style.Text
            stroke.Color = if owned then T.Green else style.Stroke
        end)
        return button
    end

    -- the round icon and text of one thing in a pack / the VIP card
    local function perkRow(parent, icon, text, theme, index)
        local row = Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 50), LayoutOrder = index, Parent = parent })
        local ring = circle(row, 50, theme.Dark)
        Ui.stroke(ring, theme.Stroke, 2.5)
        local glyph = label(ring, icon, if #icon > 3 then 22 else 13, { FontFace = HEAVY_FONT, Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        glyph.TextColor3 = WHITE
        outline(label(row, text, 19, {
            Position = UDim2.fromOffset(64, 0),
            Size = UDim2.new(1, -64, 1, 0),
            TextWrapped = false,
            FontFace = HEAVY_FONT,
        }), RGB(10, 12, 20), 2).TextYAlignment = Enum.TextYAlignment.Center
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

    local function packCard(item)
        local theme = PACK_THEMES[item.Theme] or PACK_THEMES.Blue
        local packPerks = perksOf(item)
        local extra = math.max(#packPerks - 3, 0) * 58 -- more than three perks: a taller card
        local frame = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 290 + extra), BorderSizePixel = 0, ClipsDescendants = true, LayoutOrder = nextOrder(), Parent = scroll })
        gradient(frame, theme.Top, theme.Bottom)
        Ui.corner(frame, 24)
        Ui.stroke(frame, theme.Stroke, 3)
        circle(frame, 440, theme.Circle, { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -150, 0.5, 0), BackgroundTransparency = 0.45 })
        outline(label(frame, function()
            return U(L(itemName(item)))
        end, 44, { FontFace = TITLE_FONT, Position = UDim2.fromOffset(28, 22), Size = UDim2.new(0.62, 0, 0, 54), TextWrapped = false }), RGB(10, 12, 24), 3)
        local perks = Ui.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(28, 92), Size = UDim2.new(0.56, 0, 0, 180 + extra), Parent = frame })
        Ui.list(perks, 8)
        for index, perk in packPerks do
            perkRow(perks, perk.Icon, perk.Text, theme, index)
        end
        if item.Tag then
            pill(frame, "store.tag." .. item.Tag, theme.Dark, WHITE, theme.Stroke, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -24, 0, 22), TextSize = 13 })
        end
        local art = label(frame, item.Art or "\u{1F4B5}", 110, {
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(1, -170, 0.43, 0),
            Size = UDim2.fromOffset(200, 150),
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        art.Rotation = -8
        buyButton(frame, item, "green", true, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -24, 1, -22), Size = UDim2.fromOffset(220, 62) })
    end

    local function heroCard(pass)
        local frame = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 160), BorderSizePixel = 0, LayoutOrder = nextOrder(), Parent = scroll })
        gradient(frame, RGB(124, 88, 12), RGB(56, 38, 6))
        Ui.corner(frame, 22)
        Ui.stroke(frame, RGB(255, 205, 80), 3)
        local coin = circle(frame, 112, RGB(228, 168, 36), { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 26, 0.5, 0) })
        Ui.stroke(coin, RGB(255, 222, 120), 5)
        label(coin, pass.Icon, 40, { FontFace = TITLE_FONT, Size = UDim2.fromScale(1, 1), TextColor3 = RGB(96, 62, 0), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        outline(label(frame, function()
            return U(L(itemName(pass)))
        end, 32, { FontFace = TITLE_FONT, TextColor3 = RGB(255, 226, 150), Position = UDim2.fromOffset(162, 30), Size = UDim2.new(1, -420, 0, 40), TextWrapped = false }), RGB(40, 26, 0), 2)
        label(frame, function()
            return L(itemDesc(pass))
        end, 14, { Position = UDim2.fromOffset(162, 76), Size = UDim2.new(1, -420, 0, 56), TextYAlignment = Enum.TextYAlignment.Top })
        buyButton(frame, pass, "gold", true, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -24, 0.5, 0), Size = UDim2.fromOffset(210, 62) })
    end

    -- the VIP car: a model from ReplicatedStorage.StorePreviews, or its icon
    local spinners = {}
    local function carPreview(parent, car)
        local previews = ReplicatedStorage:FindFirstChild("StorePreviews")
        local source = previews and (previews:FindFirstChild(car.Super or "") or previews:FindFirstChild(car.Id))
        if not source or not source:IsA("Model") then
            label(parent, "\u{1F3CE}\u{FE0F}", 130, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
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
        end, 12, { FontFace = HEAVY_FONT, TextColor3 = RGB(255, 220, 140), AnchorPoint = Vector2.new(0.5, 1), Position = UDim2.new(0.5, 0, 1, 0), Size = UDim2.new(1, 0, 0, 18), TextXAlignment = Enum.TextXAlignment.Center })
    end

    local function vipCard(pass)
        local theme = { Dark = RGB(30, 22, 64), Stroke = RGB(255, 205, 80) }
        local frame = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 340), BorderSizePixel = 0, ClipsDescendants = true, LayoutOrder = nextOrder(), Parent = scroll })
        gradient(frame, RGB(74, 54, 146), RGB(28, 22, 70))
        Ui.corner(frame, 24)
        Ui.stroke(frame, theme.Stroke, 3)
        circle(frame, 460, RGB(130, 100, 180), { AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(1, -170, 0.5, 0), BackgroundTransparency = 0.6 })
        outline(label(frame, function()
            return U(L(itemName(pass)))
        end, 44, { FontFace = TITLE_FONT, TextColor3 = RGB(255, 236, 190), Position = UDim2.fromOffset(28, 22), Size = UDim2.new(0, 290, 0, 54), TextWrapped = false }), RGB(20, 12, 40), 3)
        pill(frame, "store.tag.forever", theme.Dark, RGB(255, 220, 120), theme.Stroke, { Position = UDim2.fromOffset(330, 36) })
        local perks = Ui.new("Frame", { BackgroundTransparency = 1, Position = UDim2.fromOffset(28, 92), Size = UDim2.new(0.5, 0, 0, 170), Parent = frame })
        Ui.list(perks, 8)
        local car = Gear.byId[pass.Car]
        perkRow(perks, "CAR", function()
            return U(L("gear." .. pass.Car))
        end, theme, 1)
        perkRow(perks, "\u{1F4B5}", function()
            return U(L("store.VIP.perk_income", { n = math.floor((pass.Money - 1) * 100 + 0.5) }))
        end, theme, 2)
        perkRow(perks, "VIP", function()
            return U(L("store.VIP.perk_tag"))
        end, theme, 3)
        buyButton(frame, pass, "gold", true, { AnchorPoint = Vector2.new(0, 1), Position = UDim2.new(0, 28, 1, -22), Size = UDim2.fromOffset(240, 62) })
        local holder = Ui.new("Frame", { BackgroundTransparency = 1, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 6), Size = UDim2.new(0.48, 0, 0, 260), Parent = frame })
        if car then
            carPreview(holder, car)
        end
    end

    local function wideCard(pass)
        local frame = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 118), BorderSizePixel = 0, LayoutOrder = nextOrder(), Parent = scroll })
        gradient(frame, RGB(42, 74, 156), RGB(14, 28, 70))
        Ui.corner(frame, 22)
        Ui.stroke(frame, RGB(100, 150, 255), 2)
        local chip = Ui.chip(frame, pass.Icon, 76, pass.Color, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 22, 0.5, 0) })
        chip.BackgroundColor3 = pass.Color
        outline(label(frame, function()
            return U(L(itemName(pass)))
        end, 26, { FontFace = TITLE_FONT, Position = UDim2.fromOffset(118, 26), Size = UDim2.new(1, -340, 0, 32), TextWrapped = false }), RGB(8, 16, 40), 2)
        label(frame, function()
            return L(itemDesc(pass))
        end, 15, { TextColor3 = RGB(220, 228, 245), Position = UDim2.fromOffset(118, 64), Size = UDim2.new(1, -340, 0, 36), TextYAlignment = Enum.TextYAlignment.Top })
        buyButton(frame, pass, "blue", true, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -22, 0.5, 0), Size = UDim2.fromOffset(190, 58) })
    end

    -- a list row: icon chip, name, description (or the running boost), price, optional tag
    local function row(item, look, name, desc, tag)
        local frame = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 98), BackgroundColor3 = ROW_BG, BorderSizePixel = 0, LayoutOrder = nextOrder(), Parent = scroll })
        Ui.corner(frame, 18)
        Ui.stroke(frame, ROW_STROKE, 1)
        local chip, glyph = Ui.chip(frame, look.Icon, 62, look.Color, { AnchorPoint = Vector2.new(0, 0.5), Position = UDim2.new(0, 18, 0.5, 0) })
        chip.BackgroundColor3 = look.Color
        if look.Icon == "$" then
            glyph.TextColor3 = RGB(8, 30, 16)
            glyph.FontFace = HEAVY_FONT
            glyph.TextSize = 34
        end
        label(frame, name, 19, { FontFace = HEAVY_FONT, Position = UDim2.fromOffset(96, 22), Size = UDim2.new(1, -310, 0, 26), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
        local descLabel = label(frame, "", 14, { TextColor3 = T.SubText, Position = UDim2.fromOffset(96, 52), Size = UDim2.new(1, -310, 0, 36), TextYAlignment = Enum.TextYAlignment.Top })
        live(function()
            local text, active = desc()
            descLabel.Text = text
            descLabel.TextColor3 = if active then T.Green else T.SubText
        end)
        local button = buyButton(frame, item, "row", false, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -18, 0.5, 6), Size = UDim2.fromOffset(170, 50) })
        if tag then
            local gold = tag == "store.tag.forever"
            local badge = pill(button, tag, if gold then RGB(255, 200, 60) else RGB(255, 84, 104), if gold then RGB(50, 32, 0) else WHITE, nil, {
                AnchorPoint = Vector2.new(1, 1),
                Position = UDim2.new(1, -8, 0, 8),
                Size = UDim2.fromOffset(0, 22),
                TextSize = 11,
            })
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
        local isPet = gear.Slot == "Pet"
        local tierColor = if isPet then Gear.PetTiers[gear.Tier] or SECTION_COLOR else gear.Colors[1]
        local frame = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 150), BorderSizePixel = 0, ClipsDescendants = true, LayoutOrder = nextOrder(), Parent = scroll })
        gradient(frame, tierColor:Lerp(RGB(12, 14, 22), 0.62), RGB(14, 16, 26), 0)
        Ui.corner(frame, 22)
        Ui.stroke(frame, tierColor, 2)
        local stage = Ui.new("Frame", { Position = UDim2.fromOffset(14, 14), Size = UDim2.fromOffset(122, 122), BackgroundColor3 = tierColor:Lerp(RGB(0, 0, 0), 0.55), BorderSizePixel = 0, Parent = frame })
        Ui.corner(stage, 18)
        Ui.stroke(stage, tierColor:Lerp(WHITE, 0.2), 2)
        if isPet then
            PetPreview.new(stage, gear.Id)
        else
            label(stage, gear.Icon, 64, { Size = UDim2.fromScale(1, 1), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        end
        outline(label(frame, function()
            return U(L("gear." .. gear.Id))
        end, 26, { FontFace = TITLE_FONT, Position = UDim2.fromOffset(154, 20), Size = UDim2.new(1, -400, 0, 32), TextWrapped = false }), RGB(8, 10, 20), 2)
        pill(frame, function()
            return if isPet then L("pet.tier." .. gear.Tier) else L("pet.aura")
        end, tierColor:Lerp(RGB(0, 0, 0), 0.4), WHITE, tierColor, { Position = UDim2.fromOffset(154, 58), TextSize = 12 })
        label(frame, function()
            if isPet and gear.Bonus then
                return L("pet.bonus", { n = math.floor(gear.Bonus.Value * 100 + 0.5), stat = K("pet.stat." .. gear.Bonus.Stat) })
                    .. "  \u{b7}  " .. L(if gear.Flying then "pet.flies" else "pet.walks")
            end
            return L("pet.aura_desc")
        end, 15, { FontFace = HEAVY_FONT, TextColor3 = T.Green, Position = UDim2.fromOffset(154, 92), Size = UDim2.new(1, -400, 0, 22), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
        label(frame, function()
            return L("store." .. item.Id .. ".desc")
        end, 13, { TextColor3 = T.SubText, Position = UDim2.fromOffset(154, 116), Size = UDim2.new(1, -400, 0, 22), TextWrapped = false, TextTruncate = Enum.TextTruncate.AtEnd })
        local button = buyButton(frame, item, "row", false, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -20, 0.5, 0), Size = UDim2.fromOffset(190, 58) })
        if item.Tag then
            pill(button, "store.tag." .. item.Tag, RGB(255, 84, 104), WHITE, nil, { AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -8, 0, 8), Size = UDim2.fromOffset(0, 22), TextSize = 11 })
        end
    end

    -- the redeem code box
    local redeemRemote = Remotes.getFunction("RedeemCode")
    local function codesCard()
        local frame = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 176), BorderSizePixel = 0, LayoutOrder = nextOrder(), Parent = scroll })
        gradient(frame, RGB(20, 92, 84), RGB(10, 30, 40))
        Ui.corner(frame, 22)
        Ui.stroke(frame, RGB(90, 240, 200), 2)
        local chip = Ui.chip(frame, "\u{1F39F}\u{FE0F}", 70, RGB(40, 200, 160), { Position = UDim2.fromOffset(22, 22) })
        chip.BackgroundColor3 = RGB(40, 200, 160)
        outline(label(frame, function()
            return U(L("code.title"))
        end, 26, { FontFace = TITLE_FONT, Position = UDim2.fromOffset(110, 24), Size = UDim2.new(1, -130, 0, 32), TextWrapped = false }), RGB(4, 20, 20), 2)
        label(frame, function()
            return L("code.desc")
        end, 14, { TextColor3 = RGB(200, 236, 228), Position = UDim2.fromOffset(110, 58), Size = UDim2.new(1, -130, 0, 36), TextYAlignment = Enum.TextYAlignment.Top })
        local box = Ui.new("TextBox", {
            Position = UDim2.fromOffset(22, 106),
            Size = UDim2.new(1, -250, 0, 52),
            BackgroundColor3 = RGB(8, 22, 26),
            BorderSizePixel = 0,
            ClearTextOnFocus = false,
            Text = "",
            PlaceholderColor3 = RGB(110, 150, 150),
            TextColor3 = WHITE,
            TextSize = 20,
            TextXAlignment = Enum.TextXAlignment.Left,
            Parent = frame,
        })
        box.FontFace = HEAVY_FONT
        Ui.corner(box, 14)
        Ui.stroke(box, RGB(60, 160, 140), 1.5)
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
        local button = Ui.new("TextButton", {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -22, 0, 106),
            Size = UDim2.fromOffset(206, 52),
            BackgroundColor3 = RGB(40, 210, 160),
            AutoButtonColor = true,
            Text = "",
            TextSize = 20,
            TextColor3 = RGB(4, 30, 24),
            Parent = frame,
        })
        button.FontFace = HEAVY_FONT
        Ui.corner(button, 14)
        Ui.stroke(button, RGB(150, 255, 220), 2)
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
                    end, tag)
                end
            end
        end
    end
    -- room at the bottom so the last section can scroll to the top
    Ui.new("Frame", { BackgroundTransparency = 1, Size = UDim2.new(1, 0, 0, 24), LayoutOrder = nextOrder(), Parent = scroll })

    -- tabs ----------------------------------------------------------------------------------
    local tabButtons = {}
    local TAB_OF = { Featured = "Featured", Pets = "Pets", Passes = "Passes", Boosts = "Boosts", Server = "Boosts", Extras = "Boosts", Cash = "Cash", Codes = "Codes" }
    local activeTab = nil
    local function lightTab(id)
        if activeTab == id then
            return
        end
        activeTab = id
        for tabId, button in tabButtons do
            local active = tabId == id
            Anim.tween(button, 0.15, {
                BackgroundColor3 = if active then RGB(90, 150, 255) else RGB(22, 28, 42),
                TextColor3 = if active then WHITE else T.SubText,
            })
        end
    end
    -- a section's top in canvas pixels (CanvasPosition is in screen pixels, after the window's UIScale)
    local function sectionTop(id)
        local header = sectionHeaders[id]
        return header.AbsolutePosition.Y - scroll.AbsolutePosition.Y + scroll.CanvasPosition.Y - 6
    end
    local function jumpTo(id)
        if not sectionHeaders[id] then
            return
        end
        local maxY = math.max(scroll.AbsoluteCanvasSize.Y - scroll.AbsoluteSize.Y, 0)
        local target = math.clamp(sectionTop(id), 0, maxY)
        Anim.tween(scroll, 0.35, { CanvasPosition = Vector2.new(0, target) })
        lightTab(TAB_OF[id])
    end
    for index, id in Monetization.Tabs do
        local button = Ui.new("TextButton", {
            BackgroundColor3 = RGB(22, 28, 42),
            AutoButtonColor = true,
            Size = UDim2.fromOffset(128, 44),
            Text = "",
            TextSize = 14,
            TextColor3 = T.SubText,
            LayoutOrder = index,
            Parent = tabBar,
        })
        button.FontFace = HEAVY_FONT
        Ui.corner(button, 22)
        Ui.stroke(button, RGB(46, 60, 90), 1.5)
        live(function()
            button.Text = U(L("store.tab." .. id))
        end)
        button.Activated:Connect(function()
            jumpTo(id)
        end)
        tabButtons[id] = button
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
