--!nonstrict
--[[
    StayOfferController - "WAIT! Don't go yet!": when the player opens the Roblox menu (Esc,
    or the Roblox button - the way out of the game), a big offer card appears: a FREE money
    boost (Monetization.StayOffer: 2x for 15 min of play) with what it is worth in this
    player's own income. Once per UTC day (MonetizationService decides and grants it).

    A game cannot stop the Leave button or see it being pressed: the card opens with the menu
    and is right there, with a little bounce and a sound, as soon as the menu is closed again.
    "No thanks" (or letting the 30 s countdown run out) hides it for DISMISS_SECONDS.
    Texts: stay.* (locales/*_locale_stay).
]]

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Format = require(Shared:WaitForChild("Format"))
local Locale = require(Shared:WaitForChild("Locale"))
local Remotes = require(Shared:WaitForChild("Remotes"))

local Client = script.Parent.Parent
local Ui = require(Client:WaitForChild("Phone"):WaitForChild("Ui"))
local Kit = require(Client:WaitForChild("Computer"):WaitForChild("ShopKit"))
local Util = Client:WaitForChild("Util")
local Anim = require(Util:WaitForChild("Anim"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token
local B = Kit.Bright

local OFFER_SECONDS = 30 -- the countdown on the card
local DISMISS_SECONDS = 300 -- after "No thanks": not again for this long

local StayOfferController = {}

local player = Players.LocalPlayer
local current = nil -- the card on screen: { Gui, Card, Scale, Close }
local claimed = false
local quietUntil = 0
local checking = false

local function remote()
    return Remotes.getFunction("StayOffer")
end

local function show(offer)
    local gui = Ui.new("ScreenGui", {
        Name = "StayOffer",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        -- the dim reaches every edge, under a phone's notch too (the card is centred)
        ScreenInsets = Enum.ScreenInsets.None,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 60,
        Parent = player:WaitForChild("PlayerGui"),
    })
    UiBus.set("StayOfferOpen", true)
    local dim = Ui.new("TextButton", {
        Size = UDim2.fromScale(1, 1),
        BackgroundColor3 = Color3.new(0, 0, 0),
        BackgroundTransparency = 1,
        AutoButtonColor = false,
        Text = "",
        Parent = gui,
    })
    local card = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.fromScale(0.5, 0.5),
        Size = UDim2.fromOffset(420, 360),
        BackgroundColor3 = B.Red,
        BorderSizePixel = 0,
        Parent = gui,
    })
    Ui.corner(card, 24)
    Ui.stroke(card, B.Yellow, 5)
    Ui.new("UIGradient", { Rotation = 90, Color = ColorSequence.new(B.Orange, B.RedDeep), Parent = card })
    local scale = Ui.new("UIScale", { Scale = 0.5, Parent = card })
    local camera = Workspace.CurrentCamera
    local fit = math.clamp(math.min((camera.ViewportSize.X - 32) / 420, camera.ViewportSize.Y / 460), 0.6, 1.25)

    -- the gift, bouncing in front of turning rays
    local iconHolder = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 0),
        Size = UDim2.fromOffset(110, 110),
        BackgroundTransparency = 1,
        Parent = card,
    })
    Kit.sunburst(iconHolder, { Size = UDim2.fromScale(2.2, 2.2), Spin = 10 })
    local gift = Ui.text(iconHolder, "\u{1F381}", 76, {
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 3,
    })
    Kit.pulse(gift, 0.12, 0.7)

    local title = Kit.title(card, "", 34, {
        Position = UDim2.fromOffset(12, 62),
        Size = UDim2.new(1, -24, 0, 40),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = B.Yellow,
    })
    Ui.new("UITextSizeConstraint", { MaxTextSize = 34, Parent = title })
    title.TextScaled = true
    Locale.bind(title, "Text", K("stay.title"))
    -- a little shake on the title
    title.Rotation = -3
    Anim.tween(title, 0.4, { Rotation = 3 }, Enum.EasingStyle.Sine)

    local body = Kit.note(card, "", 20, {
        Position = UDim2.fromOffset(20, 106),
        Size = UDim2.new(1, -40, 0, 52),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = true,
    })
    Locale.bind(body, "Text", K("stay.body", { mult = offer.Multiplier, minutes = offer.Minutes }))

    local worth = Kit.title(card, "", 40, {
        Position = UDim2.fromOffset(12, 160),
        Size = UDim2.new(1, -24, 0, 48),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = B.Yellow,
    })
    Locale.bind(worth, "Text", K("stay.worth", { amount = Format.money(offer.Worth or 0) }))
    Kit.pulse(worth, 0.05, 0.9)

    -- the countdown: a shrinking bar and the seconds
    local barBack = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0),
        Position = UDim2.new(0.5, 0, 0, 214),
        Size = UDim2.new(1, -60, 0, 10),
        BackgroundColor3 = B.RedDeep,
        BorderSizePixel = 0,
        Parent = card,
    })
    Ui.corner(barBack, 5)
    local bar = Ui.new("Frame", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = B.Yellow, BorderSizePixel = 0, Parent = barBack })
    Ui.corner(bar, 5)
    local ends = Kit.note(card, "", 13, {
        Position = UDim2.fromOffset(16, 228),
        Size = UDim2.new(1, -32, 0, 18),
        TextXAlignment = Enum.TextXAlignment.Center,
    })

    local closed = false
    local function close(dismissed)
        if closed then
            return
        end
        closed = true
        current = nil
        if dismissed then
            quietUntil = os.clock() + DISMISS_SECONDS
        end
        Anim.tween(dim, 0.25, { BackgroundTransparency = 1 })
        Anim.tween(scale, 0.25, { Scale = 0.01 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
        task.delay(0.3, function()
            gui:Destroy()
            UiBus.set("StayOfferOpen", false)
        end)
    end

    local busy = false
    local claim = Kit.chunky(card, "", B.Green, function()
        if busy or closed then
            return
        end
        busy = true
        local ok, result = pcall(function()
            return remote():InvokeServer("claim")
        end)
        busy = false
        if ok and type(result) == "table" and result.ok then
            claimed = true
            Kit.success(card)
            Sfx.play("LevelUp")
            UiBus.call("Notify", K("stay.claimed", { mult = offer.Multiplier, minutes = offer.Minutes }), { Icon = "\u{1F381}" })
            task.delay(0.35, close, false)
        else
            Sfx.play("Error")
            close(true)
        end
    end, {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -52),
        Size = UDim2.fromOffset(300, 60),
        TextSize = 26,
    })
    Locale.bind(claim, "Text", K("stay.claim"))
    Kit.pulse(claim, 0.06, 0.8)

    local no = Ui.new("TextButton", {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -8),
        Size = UDim2.fromOffset(200, 40), -- big enough to tap, even if it looks small
        BackgroundTransparency = 1,
        Font = Enum.Font.GothamBold,
        TextSize = 14,
        TextColor3 = B.Soft,
        TextTransparency = 0.35,
        Text = "",
        Parent = card,
    })
    Locale.bind(no, "Text", K("stay.no"))
    no.Activated:Connect(function()
        close(true)
    end)

    -- in: dim, pop, sound; then the countdown
    Anim.tween(dim, 0.25, { BackgroundTransparency = 0.35 })
    Anim.tween(scale, 0.45, { Scale = fit }, Enum.EasingStyle.Back)
    Sfx.play("Notify")
    task.spawn(function()
        local started = os.clock()
        local shown = -1
        while not closed do
            local left = OFFER_SECONDS - (os.clock() - started)
            if left <= 0 then
                close(true)
                break
            end
            bar.Size = UDim2.fromScale(left / OFFER_SECONDS, 1)
            local seconds = math.ceil(left)
            if seconds ~= shown then
                shown = seconds
                Locale.bind(ends, "Text", K("stay.ends", { seconds = seconds }))
                title.Rotation = if seconds % 2 == 0 then -3 else 3 -- keeps wiggling
            end
            task.wait(0.1)
        end
    end)

    current = { Gui = gui, Card = card, Scale = scale, Fit = fit }
end

-- The menu opened: ask the server whether there is an offer today.
local function onMenuOpened()
    if claimed or current or checking or os.clock() < quietUntil or UiBus.get("IntroPlaying") then
        return
    end
    checking = true
    local ok, offer = pcall(function()
        return remote():InvokeServer("get")
    end)
    checking = false
    if ok and type(offer) == "table" and offer.Available and not current then
        show(offer)
    end
end

function StayOfferController.start()
    GuiService.MenuOpened:Connect(function()
        task.spawn(onMenuOpened)
    end)
    -- back from the menu: the card says hello again
    GuiService.MenuClosed:Connect(function()
        local card = current
        if card then
            card.Scale.Scale = card.Fit * 0.8
            Anim.tween(card.Scale, 0.4, { Scale = card.Fit }, Enum.EasingStyle.Back)
            Sfx.play("Notify")
        end
    end)
end

return StayOfferController
