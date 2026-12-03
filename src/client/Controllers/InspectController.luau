--!nonstrict
--[[
    InspectController - the simple ticket screen. Press E at a parked car and this opens:
      * the car (plate, model, area, time)
      * five clue tiles that say in plain words what the sign, the payment, the parking
        disc, the permit and the car's position are (the wrong one is always shown in red,
        on every car and rarity, and the answers read from it get a red outline)
      * 3-4 big answers: the violations that fit, and "Parked legally". They always come in
        the clue tiles' order with "Parked legally" last, so they never jump around; each
        answer carries the icon of the clue it is read from, and pointing at an answer
        lights up that clue.
    One click (or keys 1-4) decides. Esc, X or the close button closes. Photos are taken
    automatically. The result says what it really was and why, so the player learns the
    rules while playing.
]]

local GuiService = game:GetService("GuiService")

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))
local Rarity = require(Shared:WaitForChild("Rarity"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Computer"):WaitForChild("ComputerUi"))
local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Sfx = require(Util:WaitForChild("Sfx"))
local SafeArea = require(Util:WaitForChild("SafeArea"))
local UiBus = require(Util:WaitForChild("UiBus"))

local L, K = Locale.get, Locale.token

local PANEL_WIDTH = 760
local PHONE_MAX_WIDTH = 1150 -- phones: the panel widens up to this (before its scale)
local FINGER_ROOM = 186 -- phones: from the screen's real left edge, the guide's finger + its text
local CLOSE_DISTANCE = 28
-- How long the result stays before the panel closes (a click closes it at once).
local RESULT_SECONDS_RIGHT = 1.1
local RESULT_SECONDS_WRONG = 1.4

local Config = require(Shared:WaitForChild("Config"))

local InspectController = {}

-- Whether the answer read from the red clue still gets a red outline: only while the player
-- has written fewer than Config.Intro.AnswerHintTickets tickets (leaderstats Tickets).
local function answerHint(): boolean
    local stats = Players.LocalPlayer:FindFirstChild("leaderstats")
    local tickets = stats and stats:FindFirstChild("Tickets")
    return tickets == nil or tickets.Value < Config.Intro.AnswerHintTickets
end

function InspectController.start()
    local player = Players.LocalPlayer
    local T = Ui.Theme
    local inspectRemote = Remotes.getFunction("InspectCar")
    local decideRemote = Remotes.getFunction("QuickDecide")

    local gui = Ui.new("ScreenGui", {
        Name = "Inspect",
        ResetOnSpawn = false,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 10,
        Enabled = false,
        Parent = player:WaitForChild("PlayerGui"),
    })
    local panel = Ui.new("Frame", {
        Name = "Panel",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -18),
        Size = UDim2.fromOffset(PANEL_WIDTH, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 0.02,
        Parent = gui,
    })
    Kit.surface(panel, T.Accent, 22, 0.86).Color = T.Accent:Lerp(T.Card, 0.15)
    local scale = Ui.new("UIScale", { Parent = panel })
    -- content in its own frame, so the result overlay can sit on top of it
    local content = Ui.new("Frame", {
        Name = "Content",
        Size = UDim2.new(1, 0, 0, 0),
        AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundTransparency = 1,
        Parent = panel,
    })
    Ui.padding(content, 16, 18)
    Ui.list(content, 12)

    -- Header: plate, car, area + time, close
    local header = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 48), BackgroundTransparency = 1, LayoutOrder = 1, Parent = content })
    local plate = Ui.plate(header, 44, { Position = UDim2.fromOffset(0, 2) })
    plate.Parent = header
    local carLabel = Ui.text(header, "", 20, {
        Position = UDim2.fromOffset(170, 1),
        Size = UDim2.new(1, -240, 0, 24),
        Font = Kit.Font.Display,
        TextWrapped = false,
        TextTruncate = Enum.TextTruncate.AtEnd,
    })
    local whereLabel = Ui.text(header, "", 14, {
        Position = UDim2.fromOffset(170, 27),
        Size = UDim2.new(1, -240, 0, 18),
        TextColor3 = Kit.Ink.Caption,
        TextWrapped = false,
    })
    local vipBadge = Ui.badge(header, "VIP", "warn", { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -60, 0.5, 0) })
    local close = Kit.closeButton(header, nil, { AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0) })

    -- Clues
    local clueRow = Ui.new("Frame", { Size = UDim2.new(1, 0, 0, 108), BackgroundTransparency = 1, LayoutOrder = 2, Parent = content })
    local clueLayout = Ui.list(clueRow, 8, Enum.FillDirection.Horizontal)
    clueLayout.VerticalAlignment = Enum.VerticalAlignment.Top
    local clueTiles = {}
    for index = 1, 5 do
        local tile = Ui.new("Frame", {
            Size = UDim2.new(0.2, -7, 1, 0),
            BackgroundColor3 = T.Card,
            BorderSizePixel = 0,
            LayoutOrder = index,
            Parent = clueRow,
        })
        Ui.corner(tile, 14)
        local stroke = Ui.stroke(tile)
        local icon = Ui.text(tile, "", 26, { Position = UDim2.fromOffset(0, 6), Size = UDim2.new(1, 0, 0, 30), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        local title = Ui.text(tile, "", 13, { Position = UDim2.fromOffset(6, 37), Size = UDim2.new(1, -12, 0, 16), Font = Kit.Font.Display, TextColor3 = Kit.Ink.Caption, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        Ui.fit(title)
        local value = Ui.text(tile, "", 16, { Position = UDim2.fromOffset(6, 54), Size = UDim2.new(1, -12, 0, 48), Font = Enum.Font.GothamBold, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top })
        Ui.fit(value)
        -- verdict chip in the corner for new players: what this clue says at a glance
        local verdict = Ui.text(tile, "", 15, {
            AnchorPoint = Vector2.new(1, 0),
            Position = UDim2.new(1, -6, 0, 5),
            Size = UDim2.fromOffset(24, 24),
            Font = Enum.Font.GothamBlack,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        clueTiles[index] = { Frame = tile, Stroke = stroke, Icon = icon, Title = title, Value = value, Verdict = verdict, Id = nil, BaseStroke = T.CardStroke, BaseThickness = 1 }
    end

    local question = Ui.text(content, K("inspect.question"), 18, { Size = UDim2.new(1, 0, 0, 22), Font = Kit.Font.Display, TextWrapped = false, LayoutOrder = 3, TextXAlignment = Enum.TextXAlignment.Center })

    -- Answers (2 x 2)
    local answerGrid = Ui.new("Frame", { Name = "Answers", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, LayoutOrder = 4, Parent = content })
    local grid = Ui.new("UIGridLayout", { CellSize = UDim2.new(0.5, -6, 0, 74), CellPadding = UDim2.fromOffset(12, 10), SortOrder = Enum.SortOrder.LayoutOrder, Parent = answerGrid })
    _ = grid
    local answerButtons = {}
    -- Pointing at an answer lights up the clue it is read from.
    local function highlightClue(clueId)
        for _, tile in clueTiles do
            local on = clueId ~= nil and tile.Id == clueId
            tile.Stroke.Color = if on then T.Accent else tile.BaseStroke
            tile.Stroke.Thickness = if on then 3 else tile.BaseThickness
        end
    end
    for index = 1, 4 do
        local button = Ui.new("TextButton", {
            BackgroundColor3 = T.Tile,
            AutoButtonColor = false,
            Text = "",
            LayoutOrder = index,
            Parent = answerGrid,
        })
        Ui.corner(button, 16)
        local stroke = Ui.stroke(button, T.CardStroke, 2)
        Anim.press(button, false)
        local icon = Ui.text(button, "", 26, { Position = UDim2.fromOffset(14, 4), Size = UDim2.new(0, 36, 1, 0), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false })
        local name = Ui.text(button, "", 18, { Position = UDim2.fromOffset(56, 9), Size = UDim2.new(1, -150, 0, 22), Font = Kit.Font.Display, TextWrapped = false })
        Ui.fit(name)
        local desc = Ui.text(button, "", 14, { Position = UDim2.fromOffset(56, 33), Size = UDim2.new(1, -66, 0, 34), TextColor3 = Kit.Ink.Caption, TextYAlignment = Enum.TextYAlignment.Top })
        Ui.new("UITextSizeConstraint", { MaxTextSize = 14, MinTextSize = 11, Parent = desc })
        desc.TextScaled = true
        local reward = Ui.text(button, "", 18, { AnchorPoint = Vector2.new(1, 0), Position = UDim2.new(1, -12, 0, 9), Size = UDim2.fromOffset(86, 22), Font = Kit.Font.Display, TextColor3 = T.Green, TextXAlignment = Enum.TextXAlignment.Right, TextWrapped = false })
        -- the number key that picks this answer
        local keyChip = Ui.text(button, tostring(index), 13, {
            Position = UDim2.fromOffset(6, 6),
            Size = UDim2.fromOffset(20, 20),
            BackgroundColor3 = T.Card,
            BackgroundTransparency = 0,
            Font = Enum.Font.GothamBlack,
            TextColor3 = T.SubText,
            TextXAlignment = Enum.TextXAlignment.Center,
            TextWrapped = false,
        })
        Ui.corner(keyChip, 7)
        keyChip.Visible = UserInputService.KeyboardEnabled
        button.MouseEnter:Connect(function()
            Anim.tween(button, 0.1, { BackgroundColor3 = T.TileHover })
            stroke.Color = T.Accent
            stroke.Thickness = 3
            highlightClue(button:GetAttribute("Clue"))
        end)
        button.MouseLeave:Connect(function()
            Anim.tween(button, 0.1, { BackgroundColor3 = T.Tile })
            -- the answer read from the red clue keeps its red outline
            stroke.Color = if button:GetAttribute("Bad") then T.Red else T.CardStroke
            stroke.Thickness = 2
            highlightClue(nil)
        end)
        answerButtons[index] = { Button = button, Stroke = stroke, Icon = icon, Name = name, Desc = desc, Reward = reward }
    end

    -- Result overlay
    local result = Ui.new("Frame", {
        Name = "Result",
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = T.Background,
        BackgroundTransparency = 0.02,
        Visible = false,
        ZIndex = 20,
        Parent = panel,
    })
    Ui.corner(result, 22)
    local resultIcon = Ui.text(result, "", 64, { Position = UDim2.fromScale(0, 0.06), Size = UDim2.new(1, 0, 0, 76), TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 21 })
    local resultTitle = Ui.text(result, "", 34, { Position = UDim2.new(0, 0, 0.06, 78), Size = UDim2.new(1, 0, 0, 40), Font = Kit.Font.Display, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 21 })
    local resultMoney = Ui.text(result, "", 30, { Position = UDim2.new(0, 0, 0.06, 120), Size = UDim2.new(1, 0, 0, 34), Font = Kit.Font.Display, TextColor3 = T.Green, TextXAlignment = Enum.TextXAlignment.Center, TextWrapped = false, ZIndex = 21 })
    local resultWhy = Ui.text(result, "", 16, { Position = UDim2.new(0.08, 0, 0.06, 160), Size = UDim2.new(0.84, 0, 0, 60), TextColor3 = Kit.Ink.Caption, TextXAlignment = Enum.TextXAlignment.Center, TextYAlignment = Enum.TextYAlignment.Top, ZIndex = 21 })

    for _, label in { resultTitle, resultMoney } do
        Ui.new("UIStroke", { Color = Kit.Ink.Outline, Thickness = 2, Transparency = 0.2, Parent = label })
    end

    -- Rarity reveal: after every decision a short "roll" lands on how rare the car was.
    local reveal = Ui.new("Frame", {
        Name = "RarityReveal",
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -16),
        Size = UDim2.new(0.86, 0, 0, 104),
        BackgroundColor3 = Color3.fromRGB(20, 22, 32),
        Visible = false,
        ZIndex = 22,
        Parent = result,
    })
    Ui.corner(reveal, 18)
    local revealStroke = Ui.stroke(reveal, Color3.new(1, 1, 1), 3)
    local revealStrokeGradient = Ui.new("UIGradient", { Rotation = 0, Parent = revealStroke })
    local revealCaption = Ui.text(reveal, K("rarity.reveal_caption"), 14, {
        Position = UDim2.fromOffset(0, 7),
        Size = UDim2.new(1, 0, 0, 18),
        Font = Kit.Font.Display,
        TextColor3 = Kit.Ink.Caption,
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 23,
    })
    _ = revealCaption
    local revealName = Ui.text(reveal, "", 38, {
        Position = UDim2.fromOffset(0, 23),
        Size = UDim2.new(1, 0, 0, 44),
        Font = Kit.Font.Display,
        TextColor3 = Color3.new(1, 1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 23,
    })
    local revealNameGradient = Ui.new("UIGradient", { Rotation = 90, Parent = revealName })
    Ui.new("UIStroke", { Color = Color3.fromRGB(10, 10, 16), Thickness = 2.5, Parent = revealName })
    local revealInfo = Ui.text(reveal, "", 16, {
        Position = UDim2.fromOffset(0, 68),
        Size = UDim2.new(1, 0, 0, 22),
        Font = Enum.Font.GothamBold,
        TextColor3 = Color3.fromRGB(220, 224, 235),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 23,
    })
    local revealId = 0
    local confettiAt -- set below (needs the confetti colours)

    local function paintTier(tier)
        Locale.bind(revealName, "Text", K("rarity." .. tier.Id))
        revealNameGradient.Color = Rarity.gradient(tier)
        revealStrokeGradient.Color = Rarity.gradient(tier)
        reveal.BackgroundColor3 = tier.Color:Lerp(Color3.fromRGB(16, 18, 26), 0.82)
    end

    -- Rolls through tiers (faster first, slowing down) and stops on the car's tier.
    -- Returns how long the roll takes.
    local function playReveal(answer)
        local tier = Rarity.byId[answer.RarityId or "Basic"] or Rarity.Basic
        revealId += 1
        local myId = revealId
        reveal.Visible = true
        revealInfo.Text = ""
        local steps = 6 + math.min(tier.Index, 6) * 2
        local maxIndex = math.min(math.max(tier.Index + 1, 3), #Rarity.Tiers)
        local delays = {}
        local total = 0
        for i = 1, steps do
            local d = 0.035 + (i / steps) ^ 2.2 * 0.16
            delays[i] = d
            total += d
        end
        task.spawn(function()
            for i = 1, steps do
                if revealId ~= myId then
                    return
                end
                local shown = if i == steps then tier else Rarity.Tiers[math.random(1, maxIndex)]
                paintTier(shown)
                Sfx.playPitched("Click", 0.9 + i / steps * 0.6)
                task.wait(delays[i])
            end
            if revealId ~= myId then
                return
            end
            paintTier(tier)
            revealInfo.Text = if tier.Index <= 1
                then L("rarity.reveal_basic")
                else L("rarity.reveal_info", { chance = Rarity.chanceText(tier.Chance), x = Rarity.shortNumber(tier.Reward) })
            local scaleObject = reveal:FindFirstChildOfClass("UIScale") or Ui.new("UIScale", { Parent = reveal })
            scaleObject.Scale = 1.18
            Anim.tween(scaleObject, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
            if tier.Index >= 3 then
                Sfx.play("LevelUp")
                confettiAt(reveal, 30 + tier.Index * 8)
            elseif tier.Index == 2 then
                Sfx.play("Success")
            end
        end)
        return total + (if tier.Index >= 3 then 1.6 else 0.9)
    end

    local currentPlate, currentCar, busy, openId = nil, nil, false, 0
    local streak = 0

    -- Confetti burst over the result card (pure UI, no assets).
    confettiAt = function(parent, amount)
        local colors = { Color3.fromRGB(255, 214, 60), Color3.fromRGB(80, 230, 120), Color3.fromRGB(90, 170, 255), Color3.fromRGB(255, 110, 170), Color3.fromRGB(255, 150, 60) }
        for _ = 1, amount do
            local bit = Ui.new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.5),
                Size = UDim2.fromOffset(math.random(8, 14), math.random(5, 9)),
                Rotation = math.random(0, 360),
                BackgroundColor3 = colors[math.random(#colors)],
                BorderSizePixel = 0,
                ZIndex = 40,
                Parent = parent,
            })
            local angle = math.random() * math.pi * 2
            local power = 0.5 + math.random() * 0.8
            Anim.tween(bit, 0.9 + math.random() * 0.5, {
                Position = UDim2.fromScale(0.5 + math.cos(angle) * power, 0.5 + math.sin(angle) * power * 1.6),
                Rotation = bit.Rotation + math.random(-360, 360),
                BackgroundTransparency = 1,
            }, Enum.EasingStyle.Quad)
            task.delay(1.5, function()
                bit:Destroy()
            end)
        end
    end
    local CONFETTI = { Color3.fromRGB(255, 214, 60), Color3.fromRGB(80, 230, 120), Color3.fromRGB(90, 170, 255), Color3.fromRGB(255, 110, 170), Color3.fromRGB(255, 150, 60) }
    local function confetti(amount)
        for _ = 1, amount do
            local bit = Ui.new("Frame", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromScale(0.5, 0.3),
                Size = UDim2.fromOffset(math.random(8, 14), math.random(5, 9)),
                Rotation = math.random(0, 360),
                BackgroundColor3 = CONFETTI[math.random(#CONFETTI)],
                BorderSizePixel = 0,
                ZIndex = 30,
                Parent = result,
            })
            local angle = math.random() * math.pi * 2
            local power = 0.25 + math.random() * 0.35
            Anim.tween(bit, 0.9 + math.random() * 0.4, {
                Position = UDim2.fromScale(0.5 + math.cos(angle) * power, 0.3 + math.sin(angle) * power * 0.9 + 0.25),
                Rotation = bit.Rotation + math.random(-360, 360),
                BackgroundTransparency = 1,
            }, Enum.EasingStyle.Quad)
            task.delay(1.4, function()
                bit:Destroy()
            end)
        end
    end

    -- Coins fly from the result card into the money counter on the HUD (Config.Juice.CoinBurst).
    -- The counter is found by name (HudController's "Money" labels: the card on a computer,
    -- the pill on a phone), so the HUD needs no hook for it.
    local moneyTarget = nil
    local function findMoneyLabel()
        if moneyTarget and moneyTarget.Parent and moneyTarget.Visible and moneyTarget.AbsoluteSize.X > 0 then
            return moneyTarget
        end
        moneyTarget = nil
        local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
        for _, object in if playerGui then playerGui:GetDescendants() else {} do
            if object.Name == "Money" and object:IsA("TextLabel") and object.Visible and object.AbsoluteSize.X > 0 then
                local layer = object:FindFirstAncestorWhichIsA("LayerCollector")
                if layer and layer.Enabled then
                    moneyTarget = object
                    break
                end
            end
        end
        return moneyTarget
    end
    local coinGui = nil
    -- the centre of a GuiObject in screen pixels (the top bar inset counts unless its gui ignores it)
    local function screenCentre(object)
        local layer = object:FindFirstAncestorWhichIsA("ScreenGui")
        local inset = if layer and not layer.IgnoreGuiInset then GuiService:GetGuiInset() else Vector2.zero
        return object.AbsolutePosition + object.AbsoluteSize / 2 + inset
    end
    local function coinBurst(amount)
        local target = findMoneyLabel()
        if not Config.Juice.CoinBurst or not target or not Anim.enabled() then
            return
        end
        if not coinGui or not coinGui.Parent then
            coinGui = Ui.new("ScreenGui", {
                Name = "CoinBurst",
                ResetOnSpawn = false,
                IgnoreGuiInset = true,
                ScreenInsets = Enum.ScreenInsets.None,
                DisplayOrder = 120,
                Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui"),
            })
        end
        local from, to = screenCentre(resultMoney), screenCentre(target)
        for index = 1, amount do
            -- a drawn gold coin with a "$" (the coin emoji has no glyph in Roblox fonts)
            local coin = Ui.new("TextLabel", {
                AnchorPoint = Vector2.new(0.5, 0.5),
                Position = UDim2.fromOffset(from.X, from.Y),
                Size = UDim2.fromOffset(30, 30),
                BackgroundColor3 = Color3.fromRGB(255, 200, 40),
                BorderSizePixel = 0,
                Text = "$",
                Font = Enum.Font.FredokaOne,
                TextScaled = true,
                TextColor3 = Color3.fromRGB(170, 110, 10),
                Parent = coinGui,
            })
            Ui.new("UICorner", { CornerRadius = UDim.new(1, 0), Parent = coin })
            Ui.new("UIStroke", { Color = Color3.fromRGB(200, 130, 20), Thickness = 2, Parent = coin })
            -- first a small pop outwards, then a curve into the counter, one after another
            local spread = Vector2.new(math.random(-90, 90), math.random(-70, 10))
            task.delay((index - 1) * 0.045, function()
                Anim.tween(coin, 0.22, { Position = UDim2.fromOffset(from.X + spread.X, from.Y + spread.Y) }, Enum.EasingStyle.Quad)
                task.wait(0.22)
                Anim.tween(coin, 0.5, { Position = UDim2.fromOffset(to.X, to.Y), Size = UDim2.fromOffset(18, 18) }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
                task.wait(0.5)
                coin:Destroy()
                if index % 3 == 1 then
                    Sfx.playPitched("Click", 1.3 + math.random() * 0.3)
                end
            end)
        end
    end

    local panelX = 0 -- the panel's centre x (fit)
    local function fit()
        local camera = Workspace.CurrentCamera
        local viewport = camera and camera.ViewportSize or Vector2.new(1280, 720)
        local value = math.clamp(math.min((viewport.X - 24) / PANEL_WIDTH, (viewport.Y * 0.62) / 440), 0.5, 1.2)
        scale.Scale = value
        local width, room, left = PANEL_WIDTH, viewport.X - 24, 12
        if UiBus.get("HudPhone") == true then
            -- phones: the height limits the scale, so the panel gets wider instead (bigger
            -- answer buttons), up to the side buttons; the guide's pointing finger keeps its
            -- room at the left (TutorialController puts it left of the answers)
            left = math.max(FINGER_ROOM - SafeArea.leftExtra(), 12)
            room = viewport.X - (UiBus.get("HudRightWidth") or 0) - 12 - left
            width = math.min(math.floor(room / value), PHONE_MAX_WIDTH)
        end
        panel.Size = UDim2.fromOffset(width, 0)
        panelX = math.floor(left + room / 2)
        panel.Position = UDim2.new(0, panelX, 1, panel.Position.Y.Offset)
    end

    local function closePanel()
        openId += 1
        currentPlate, currentCar = nil, nil
        gui.Enabled = false
        UiBus.set("InspectOpen", false)
    end

    local function decide(choice)
        if busy or not currentPlate then
            return
        end
        busy = true
        Sfx.play("Click")
        local decidedPlate = currentPlate
        local ok, answer = pcall(decideRemote.InvokeServer, decideRemote, currentPlate, choice)
        busy = false
        -- a driver running back / turning up with an excuse (DriverController)
        if ok and type(answer) == "table" then
            UiBus.call("DriverDecided", decidedPlate, answer)
        end
        if not ok or type(answer) ~= "table" or answer.Handled or answer.Correct == nil then
            -- already decided / car gone: no second result, no second streak
            closePanel()
            return
        end
        -- this car is done for us: hide its Inspect prompt here (the car drives off soon)
        if currentCar then
            for _, prompt in currentCar:GetDescendants() do
                -- only the Inspect prompt: clamp / tow prompts on a ticketed car stay usable
                if prompt:IsA("ProximityPrompt") and prompt:GetAttribute("ActionKey") == "prompt.inspect" then
                    prompt.Enabled = false
                end
            end
        end
        local myId = openId
        result.Visible = true
        -- the phone's History app lists every decision of the shift
        pcall(function()
            local PhoneState = require(script.Parent.Parent:WaitForChild("Phone"):WaitForChild("PhoneState"))
            if answer.Correct and answer.Truth then
                PhoneState.log(currentPlate, "ticket", answer.TruthName or answer.Truth)
            elseif answer.Correct then
                PhoneState.log(currentPlate, "check", K("history.ok"))
            else
                PhoneState.log(currentPlate, "rejected", if type(answer.reason) == "table" then answer.reason else (answer.TruthName or K("inspect.wrong")))
            end
        end)
        if answer.Correct then
            resultIcon.Text = "\u{2705}"
            Locale.bind(resultTitle, "Text", K("inspect.correct"))
            resultTitle.TextColor3 = T.Green
            resultMoney.Text = if answer.Reward then "+" .. Format.money(answer.Reward) elseif answer.xp then "+" .. answer.xp .. " XP" else ""
            if answer.Reward then
                -- the reward counts up from zero (and the combo bonus shows after it)
                local suffix = if answer.ComboBonus then "  \u{1F525}+" .. answer.ComboBonus .. "%" else ""
                resultMoney:SetAttribute("CountValue", 0)
                resultMoney.Text = "+" .. Format.money(0) .. suffix
                Anim.countTo(resultMoney, answer.Reward, function(number)
                    return "+" .. Format.money(number) .. suffix
                end, 0.55)
                coinBurst(math.clamp(math.floor(answer.Reward / 25), 4, 12))
            end
            streak += 1
            if streak >= 2 then
                resultIcon.Text = "\u{1F525}"
                Locale.bind(resultTitle, "Text", K("inspect.combo", { n = streak }))
                resultTitle.TextColor3 = Color3.fromRGB(255, 170, 40)
            end
            if answer.Caught then
                -- beat the driver who ran back to the car (DriverService)
                resultIcon.Text = "\u{1F6A8}"
                Locale.bind(resultTitle, "Text", K("driver.caught"))
                resultTitle.TextColor3 = Color3.fromRGB(80, 230, 120)
            end
            Sfx.play("Cash")
            Sfx.playPitched("Success", 1 + math.min(streak - 1, 8) * 0.07)
            confetti(18 + math.min(streak, 6) * 4)
        elseif answer.Escaped then
            resultIcon.Text = "\u{1F3C3}"
            Locale.bind(resultTitle, "Text", K("driver.escaped_title"))
            resultTitle.TextColor3 = T.Red
            resultMoney.Text = ""
            streak = 0
            Sfx.play("Error")
        else
            resultIcon.Text = "\u{274C}"
            Locale.bind(resultTitle, "Text", K("inspect.wrong"))
            resultTitle.TextColor3 = T.Red
            resultMoney.Text = if answer.penalty and answer.penalty > 0 then "-" .. Format.money(answer.penalty) else ""
            resultMoney.TextColor3 = T.Red
            streak = 0
            Sfx.play("Error")
        end
        if answer.Correct then
            resultMoney.TextColor3 = T.Green
        end
        if answer.TruthName then
            Locale.bind(resultWhy, "Text", K("inspect.truth", { name = answer.TruthName, desc = answer.TruthDesc }))
        else
            if type(answer.reason) == "table" then
                Locale.bind(resultWhy, "Text", answer.reason)
            else
                resultWhy.Text = ""
            end
        end
        local s = Anim.scaleOf and Anim.scaleOf(result)
        if s then
            s.Scale = 0.85
            Anim.tween(s, 0.3, { Scale = 1 }, Enum.EasingStyle.Back)
        end
        -- the rarity is only revealed for a right decision
        local revealSeconds = 0
        if answer.Correct and answer.RarityId then
            revealSeconds = playReveal(answer)
        else
            revealId += 1 -- stops a roll still running from the previous car
            reveal.Visible = false
        end
        task.delay(math.max(if answer.Correct then RESULT_SECONDS_RIGHT else RESULT_SECONDS_WRONG, revealSeconds + 0.4), function()
            if openId == myId then
                closePanel()
            end
        end)
    end
    -- clicking the result closes it straight away
    result.Active = true
    result.InputBegan:Connect(function(input)
        if result.Visible and (input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch) then
            closePanel()
        end
    end)

    for index, entry in answerButtons do
        entry.Button.Activated:Connect(function()
            local id = entry.Button:GetAttribute("Choice")
            if id then
                decide(id)
            end
        end)
        _ = index
    end
    close.Activated:Connect(closePanel)

    local function open(plateText)
        if busy then
            return
        end
        local ok, view = pcall(inspectRemote.InvokeServer, inspectRemote, plateText)
        if not ok or type(view) ~= "table" then
            return
        end
        openId += 1
        currentPlate = view.Plate
        currentCar = nil
        local folder = Workspace:FindFirstChild("Violations")
        if folder then
            for _, car in folder:GetChildren() do
                if car:GetAttribute("Plate") == view.Plate then
                    currentCar = car
                end
            end
        end
        Ui.setPlate(plate, view.Plate)
        carLabel.Text = view.Make
        Locale.bind(whereLabel, "Text", K("inspect.where", { area = view.Area, color = view.Color, time = view.Time }))
        vipBadge.Visible = view.Vip == true
        for index, tile in clueTiles do
            local clue = view.Clues[index]
            tile.Frame.Visible = clue ~= nil
            tile.Id = clue and clue.Id
            if clue then
                tile.Icon.Text = clue.Icon
                Locale.bind(tile.Title, "Text", clue.Title)
                if type(clue.Text) == "table" then
                    Locale.bind(tile.Value, "Text", clue.Text)
                else
                    tile.Value.Text = tostring(clue.Text)
                end
                local fg, bg = Ui.tone(if clue.Tone == "none" then nil else clue.Tone)
                tile.Frame.BackgroundColor3 = if clue.Tone == "none" then T.Card else bg
                tile.BaseStroke = if clue.Tone == "none" then T.CardStroke else fg
                -- the wrong clue stands out at a glance: thick red frame
                -- red clues stand out most; any other tinted clue gets a thicker outline too
                tile.BaseThickness = if clue.Tone == "bad" then 3 elseif clue.Tone ~= "none" then 2 else 1
                tile.Value.TextColor3 = if clue.Tone == "none" then T.Text else fg
                tile.Verdict.Text = if clue.Tone == "bad" then "\u{26A0}\u{FE0F}" elseif clue.Tone == "good" then "\u{2714}\u{FE0F}" else ""
            end
        end
        local badClue = nil
        for _, clue in view.Clues do
            if clue.Tone == "bad" then
                badClue = clue.Id
            end
        end
        highlightClue(nil)
        for index, entry in answerButtons do
            local answer = view.Answers[index]
            entry.Button.Visible = answer ~= nil
            if answer then
                entry.Button:SetAttribute("Choice", answer.Id)
                entry.Button:SetAttribute("Clue", answer.Clue)
                -- the red outline on the answer is training wheels: only for the first tickets,
                -- then the red clue alone tells what is wrong (Config.Intro.AnswerHintTickets)
                local bad = badClue ~= nil and answer.Clue == badClue and answerHint()
                entry.Button:SetAttribute("Bad", bad)
                entry.Stroke.Color = if bad then T.Red else T.CardStroke
                entry.Icon.Text = answer.Icon or "\u{1F9FE}"
                Locale.bind(entry.Name, "Text", answer.Name)
                Locale.bind(entry.Desc, "Text", answer.Desc)
                entry.Reward.Text = if answer.Reward then "+" .. Format.money(answer.Reward) else ""
            end
        end
        result.Visible = false
        fit()
        gui.Enabled = true
        UiBus.set("InspectOpen", true)
        UiBus.call("DriverInspect", view.Plate, view.Driver, currentCar)
        panel.Position = UDim2.new(0, panelX, 1, 40)
        Anim.tween(panel, 0.3, { Position = UDim2.new(0, panelX, 1, -18) }, Enum.EasingStyle.Back)
        Sfx.play("Swipe")
    end

    Remotes.get("InspectOpen").OnClientEvent:Connect(open)
    UiBus.register("OpenInspect", open)

    -- Number keys pick an answer; Escape or X closes. Escape is checked before `processed`
    -- because Roblox marks it as handled (it also opens the Roblox menu).
    local KEYS = { [Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4 }
    UserInputService.InputBegan:Connect(function(input, processed)
        if not gui.Enabled then
            return
        end
        if input.KeyCode == Enum.KeyCode.Escape or input.KeyCode == Enum.KeyCode.ButtonB then
            closePanel()
            return
        end
        if processed or UserInputService:GetFocusedTextBox() then
            return
        end
        local index = KEYS[input.KeyCode]
        if index and answerButtons[index].Button.Visible and not result.Visible then
            decide(answerButtons[index].Button:GetAttribute("Choice"))
        elseif input.KeyCode == Enum.KeyCode.X then
            closePanel()
        end
    end)
    -- If Escape opened the Roblox menu instead, close the panel as well.
    GuiService.MenuOpened:Connect(function()
        if gui.Enabled then
            closePanel()
        end
    end)

    -- Walking away closes it.
    task.spawn(function()
        while true do
            task.wait(0.5)
            if gui.Enabled and currentCar and not result.Visible then
                local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
                local body = currentCar.PrimaryPart
                if not body or not currentCar.Parent or (root and (root.Position - body.Position).Magnitude > CLOSE_DISTANCE) then
                    closePanel()
                end
            end
        end
    end)
    Workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(fit)

    -- In a car the warden can't inspect (ViolationService refuses too): while seated, hide
    -- the parked cars' prompts here and bring back exactly the ones that were showing.
    local hiddenInCar = {}
    local inVehicle = false
    local function hideIfSeated(prompt)
        if inVehicle and prompt:IsA("ProximityPrompt") and prompt.Enabled then
            prompt.Enabled = false
            hiddenInCar[prompt] = true
        end
    end
    UiBus.observe("InVehicle", function(value)
        inVehicle = value == true
        local folder = Workspace:FindFirstChild("Violations")
        if inVehicle then
            if gui.Enabled then
                closePanel()
            end
            for _, descendant in if folder then folder:GetDescendants() else {} do
                hideIfSeated(descendant)
            end
        else
            for prompt in hiddenInCar do
                if prompt.Parent then
                    prompt.Enabled = true
                end
            end
            table.clear(hiddenInCar)
        end
    end)
    task.spawn(function()
        local folder = Workspace:WaitForChild("Violations", 60)
        if folder then
            folder.DescendantAdded:Connect(hideIfSeated)
        end
    end)
end

return InspectController
