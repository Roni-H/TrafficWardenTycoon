--!nonstrict
--[[
    OfflineController - "While you were away": the card that shows what the hired wardens
    earned while the player was offline (MonetizationService pays it on join: Monetization.Offline,
    30 % for up to 4 h, or 100 % for 8 h with the Night Shift Crew pass). The money is already in the balance;
    Collect just closes the card with a little cash pop.

    The card waits like any pop-up (PopupGate: after the intro, nothing else open) and the
    daily reward waits for it (UiBus "OfflineOpen"). The report is asked once on start and
    again whenever the server sets the player attribute OfflineReport (a new one waits).
    Texts: offline.* (locales/*_locale_offline).
]]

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
local PopupGate = require(Util:WaitForChild("PopupGate"))
local Sfx = require(Util:WaitForChild("Sfx"))
local UiBus = require(Util:WaitForChild("UiBus"))

local K = Locale.token
local B = Kit.Bright

local OfflineController = {}

local player = Players.LocalPlayer
local showing = false

-- "5 h 20 min" / "45 min"
local function durationText(seconds)
    local minutes = math.max(math.floor(seconds / 60), 1)
    local hours = math.floor(minutes / 60)
    if hours > 0 then
        return K("offline.hours", { h = hours, m = minutes % 60 })
    end
    return K("offline.minutes", { m = minutes })
end

local function show(report)
    showing = true
    UiBus.set("OfflineOpen", true)
    local gui = Ui.new("ScreenGui", {
        Name = "OfflineEarnings",
        ResetOnSpawn = false,
        IgnoreGuiInset = true,
        -- the dim reaches every edge, under a phone's notch too (the card is centred)
        ScreenInsets = Enum.ScreenInsets.None,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
        DisplayOrder = 40,
        Parent = player:WaitForChild("PlayerGui"),
    })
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
        Size = UDim2.fromOffset(380, 300),
        BackgroundColor3 = B.Body,
        BorderSizePixel = 0,
        Parent = gui,
    })
    Ui.corner(card, 22)
    Ui.stroke(card, B.BodyDeep, 4)
    Ui.new("UIGradient", {
        Rotation = 90,
        Color = ColorSequence.new(B.Body, B.BodyDeep),
        Parent = card,
    })
    local scale = Ui.new("UIScale", { Scale = 0.6, Parent = card })
    local camera = Workspace.CurrentCamera
    local fit = math.clamp(math.min((camera.ViewportSize.X - 32) / 380, camera.ViewportSize.Y / 420), 0.6, 1.2)

    -- a slowly turning sunburst behind the icon
    local iconHolder = Ui.new("Frame", {
        AnchorPoint = Vector2.new(0.5, 0.5),
        Position = UDim2.new(0.5, 0, 0, 6),
        Size = UDim2.fromOffset(96, 96),
        BackgroundTransparency = 1,
        Parent = card,
    })
    local burst = Kit.sunburst(iconHolder, { Size = UDim2.fromScale(1.9, 1.9) })
    if burst then
        Kit.spin(burst, 14)
    end
    local icon = Ui.text(iconHolder, "\u{1F319}", 58, {
        Size = UDim2.fromScale(1, 1),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = false,
        ZIndex = 3,
    })
    Kit.pulse(icon, 0.06, 1.6)

    local title = Kit.title(card, "", 28, {
        Position = UDim2.fromOffset(16, 56),
        Size = UDim2.new(1, -32, 0, 34),
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    Locale.bind(title, "Text", K("offline.title"))

    local body = Kit.note(card, "", 16, {
        Position = UDim2.fromOffset(20, 92),
        Size = UDim2.new(1, -40, 0, 40),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextWrapped = true,
    })
    local time = durationText(report.Seconds)
    Locale.bind(body, "Text", K(if report.Capped then "offline.body_capped" else "offline.body", {
        n = report.Staff,
        time = time,
        hours = report.Hours,
    }))

    -- the amount counts up
    local amount = Kit.title(card, Format.money(0), 44, {
        Position = UDim2.fromOffset(16, 134),
        Size = UDim2.new(1, -32, 0, 52),
        TextXAlignment = Enum.TextXAlignment.Center,
        TextColor3 = B.Yellow,
    })
    local rate = Kit.note(card, "", 13, {
        Position = UDim2.fromOffset(16, 186),
        Size = UDim2.new(1, -32, 0, 18),
        TextXAlignment = Enum.TextXAlignment.Center,
    })
    -- without the pass: what Night Shift Crew would give
    Locale.bind(rate, "Text", if report.Pass then K("offline.rate", { percent = report.Percent }) else K("offline.rate_hint", { percent = report.Percent }))

    local closed = false
    local collect
    local function close()
        if closed then
            return
        end
        closed = true
        Kit.success(card)
        Anim.tween(dim, 0.25, { BackgroundTransparency = 1 })
        Anim.tween(scale, 0.25, { Scale = 0.01 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
        task.delay(0.3, function()
            gui:Destroy()
            showing = false
            UiBus.set("OfflineOpen", false)
        end)
    end
    collect = Kit.chunky(card, "", B.Green, close, {
        AnchorPoint = Vector2.new(0.5, 1),
        Position = UDim2.new(0.5, 0, 1, -18),
        Size = UDim2.fromOffset(220, 54),
        TextSize = 24,
    })
    Locale.bind(collect, "Text", K("offline.collect"))
    dim.Activated:Connect(close)

    -- in: dim, pop, count up
    Anim.tween(dim, 0.25, { BackgroundTransparency = 0.45 })
    Anim.tween(scale, 0.4, { Scale = fit }, Enum.EasingStyle.Back)
    Sfx.play("Notify")
    task.spawn(function()
        task.wait(0.35)
        local started = os.clock()
        local duration = 1.2
        local last = -1
        while not closed do
            local t = math.clamp((os.clock() - started) / duration, 0, 1)
            local value = math.floor(report.Amount * (1 - (1 - t) ^ 3) + 0.5)
            if value ~= last then
                amount.Text = Format.money(value)
                last = value
            end
            if t >= 1 then
                break
            end
            task.wait()
        end
        if not closed then
            Sfx.play("Cash")
            Kit.pulse(amount, 0.05, 1.2)
        end
    end)
end

local function fetch()
    if showing then
        return
    end
    local ok, report = pcall(function()
        return Remotes.getFunction("OfflineEarnings"):InvokeServer()
    end)
    if not ok or type(report) ~= "table" or type(report.Amount) ~= "number" or report.Amount <= 0 then
        return
    end
    -- like every pop-up: after the intro and with nothing else open
    PopupGate.wait(2, { "DailyOpen", "StarterOpen" })
    show(report)
end

function OfflineController.start()
    player:GetAttributeChangedSignal("OfflineReport"):Connect(function()
        task.spawn(fetch)
    end)
    task.spawn(fetch)
end

return OfflineController
